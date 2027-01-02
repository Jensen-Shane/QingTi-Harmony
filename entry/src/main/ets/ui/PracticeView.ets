import { ChapterSummary, QState, QType, Question, qtypeLabel } from '../data/Models';
import { Db } from '../data/Db';
import { AppEnv } from '../data/AppEnv';
import { Settings } from '../data/Settings';
import { ResumeData, decodeResume, encodeResume, resumeKey } from '../data/Resume';
import {
  Draft, PracticeMode, PracticeRequest, RES_CORRECT, RES_HALF, RES_LEAK, RES_WRONG,
  cloneDraft, draftTouched, formatPoints, gradeChoice, gradeFill, initialDraft, optionLettersOf,
  optionTextsOf, resultLabel, shuffledQuestions
} from '../data/PracticeCore';
import { RichBlocks } from '../render/RichText';
import { Palette, palette, typeColors } from './Theme';
import { Motion, MotionCurve, MotionDuration, MotionPress } from './Motion';

const AUTO_NEXT_DELAY_MS: number = 180;
const SWIPE_DISTANCE_VP: number = 48;

@Component
export struct PracticeView {
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @Link sheetTab: number;
  @Link editing: boolean;
  request: PracticeRequest | null = null;
  onBack: () => void = () => {};

  @State questions: Question[] = [];
  @State index: number = 0;
  @State finished: boolean = false;
  @State draft: Draft = new Draft();
  @State qstate: QState | null = null;
  @State title: string = '';
  @State bankName: string = '';
  @State assetRoot: string = '';
  @State chapters: ChapterSummary[] = [];
  @State answeredCount: number = 0;
  @State answerTick: number = 0;
  @State scratchOpen: boolean = false;
  @State strokeCount: number = 0;
  @State sheetFavs: string[] = [];
  @State sheetWrong: string[] = [];
  @State qNavForward: boolean = true;

  private currentBankId: number = 0;
  private requestMode: PracticeMode = PracticeMode.CHAPTER;
  private requestChapterId: number = 0;
  private resumeShuffled: boolean = false;
  private answers: Map<string, Draft> = new Map();
  private strokes: number[][][] = [];
  private curStroke: number[][] | null = null;
  private lastInputTouchAt: number = 0;
  private canvasW: number = 340;
  private canvasH: number = 240;
  private scroller: Scroller = new Scroller();
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private scratchCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private autoNextTimer: number = -1;
  private autoNextToken: number = 0;

  aboutToAppear(): void {
    if (this.request !== null) {
      this.loadRequest(this.request);
    }
  }

  aboutToDisappear(): void {
    this.cancelAutoNext();
  }

  private cancelAutoNext(): void {
    this.autoNextToken++;
    if (this.autoNextTimer >= 0) {
      clearTimeout(this.autoNextTimer);
      this.autoNextTimer = -1;
    }
  }

  /** 答对后按设置延迟跳下一题；用户手动切题/打开面板时自动取消。 */
  private scheduleAutoNext(): void {
    this.cancelAutoNext();
    if (!Settings.autoNextOnCorrect) {
      return;
    }
    const q = this.currentQuestion();
    if (q === null || this.finished) {
      return;
    }
    const qid = q.qid;
    const token = this.autoNextToken;
    this.autoNextTimer = setTimeout(() => {
      if (token !== this.autoNextToken) {
        return;
      }
      this.autoNextTimer = -1;
      if (!Settings.autoNextOnCorrect || this.finished) {
        return;
      }
      const cur = this.currentQuestion();
      if (cur === null || cur.qid !== qid || this.draft.result !== RES_CORRECT) {
        return;
      }
      this.next();
    }, AUTO_NEXT_DELAY_MS);
  }

  private p(): Palette {
    return palette(this.dark, this.colorTheme);
  }

  private currentQuestion(): Question | null {
    if (this.index < 0 || this.index >= this.questions.length) {
      return null;
    }
    return this.questions[this.index];
  }

  private calcAnswered(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      const d = this.answers.get(this.questions[i].qid);
      if (d !== undefined && d.revealed) {
        n++;
      }
    }
    return n;
  }

  private draftFor(q: Question): Draft {
    let d = this.answers.get(q.qid);
    if (d === undefined) {
      d = initialDraft(q);
      this.answers.set(q.qid, d);
    }
    return cloneDraft(d);
  }

  private reloadQstate(): void {
    const q = this.currentQuestion();
    if (q === null) {
      this.qstate = null;
      return;
    }
    try {
      this.qstate = Db.getState(this.currentBankId, q.qid);
    } catch (e) {
      this.qstate = null;
    }
  }

  private isFavorite(): boolean {
    return this.qstate !== null && this.qstate.favorite;
  }

  private persistResume(): void {
    if (this.requestMode !== PracticeMode.CHAPTER || this.requestChapterId <= 0 || this.questions.length === 0) {
      return;
    }
    try {
      const d = new ResumeData();
      d.order = this.questions.map((q: Question) => q.qid);
      d.index = this.index;
      d.shuffled = this.resumeShuffled;
      Db.putKv(resumeKey(this.currentBankId, this.requestChapterId), encodeResume(d));
    } catch (e) {
      // 忽略续答保存失败
    }
  }

  private clearResume(): void {
    if (this.requestMode !== PracticeMode.CHAPTER || this.requestChapterId <= 0) {
      return;
    }
    try {
      Db.deleteKv(resumeKey(this.currentBankId, this.requestChapterId));
    } catch (e) {
      // 忽略
    }
  }

  private scrollTop(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Top);
    }, 30);
  }

  private loadRequest(req: PracticeRequest): void {
    this.cancelAutoNext();
    this.qNavForward = true;
    this.sheetTab = -1;
    this.editing = false;
    this.currentBankId = req.bankId;
    this.requestMode = req.mode;
    this.requestChapterId = req.mode === PracticeMode.CHAPTER ? req.chapterId : 0;
    this.answers = new Map();
    this.clearStrokes();
    this.scratchOpen = false;
    this.finished = false;
    this.index = 0;
    this.answerTick = 0;
    this.title = req.title;
    let qs: Question[] = [];
    let shuffled = false;
    let startIndex = 0;
    try {
      const bank = Db.getBank(req.bankId);
      this.bankName = bank !== null ? bank.name : '题库';
      this.assetRoot = bank !== null && bank.assetDir.length > 0 ?
        (AppEnv.filesDir + '/banks/' + bank.assetDir) : '';
      if (this.title.length === 0) {
        this.title = this.bankName;
      }
      this.chapters = Db.listChapters(req.bankId);
      if (req.mode === PracticeMode.CHAPTER) {
        const base = Db.questionsOfChapter(req.bankId, req.chapterId);
        qs = base;
        if (req.resume) {
          const decoded = decodeResume(Db.getKv(resumeKey(req.bankId, req.chapterId)));
          if (decoded !== null) {
            const byId = new Map<string, Question>();
            for (let i = 0; i < base.length; i++) {
              byId.set(base[i].qid, base[i]);
            }
            const ordered: Question[] = [];
            for (let i = 0; i < decoded.order.length; i++) {
              const found = byId.get(decoded.order[i]);
              if (found !== undefined) {
                ordered.push(found);
              }
            }
            if (ordered.length > 0) {
              qs = ordered;
              let idx = decoded.index;
              if (idx < 0) {
                idx = 0;
              }
              if (idx >= ordered.length) {
                idx = ordered.length - 1;
              }
              startIndex = idx;
              shuffled = decoded.shuffled;
            }
          }
        } else {
          shuffled = req.shuffle;
          if (shuffled) {
            qs = shuffledQuestions(base);
          }
        }
      } else if (req.mode === PracticeMode.RANDOM) {
        qs = shuffledQuestions(Db.allQuestions(req.bankId));
        if (req.count > 0 && req.count < qs.length) {
          qs = qs.slice(0, req.count);
        }
      } else if (req.mode === PracticeMode.WRONG) {
        qs = Db.wrongQuestions(req.bankId);
      } else {
        qs = Db.favoriteQuestions(req.bankId);
      }
    } catch (e) {
      qs = [];
    }
    this.questions = qs;
    this.resumeShuffled = shuffled;
    this.index = startIndex < qs.length ? startIndex : 0;
    if (qs.length > 0) {
      this.draft = this.draftFor(qs[this.index]);
      this.reloadQstate();
      this.persistResume();
    } else {
      this.draft = new Draft();
      this.qstate = null;
    }
    this.answeredCount = this.calcAnswered();
    this.scrollTop();
  }

  private requestTitle(): string {
    return this.title.length > 0 ? this.title : this.bankName;
  }

  private commitDraft(d: Draft): void {
    const q = this.currentQuestion();
    if (q === null) {
      return;
    }
    this.answers.set(q.qid, d);
    this.draft = cloneDraft(d);
    this.answeredCount = this.calcAnswered();
    this.answerTick++;
  }

  private record(result: string): void {
    const q = this.currentQuestion();
    if (q === null) {
      return;
    }
    try {
      Db.recordAttempt(this.currentBankId, q.qid, result, this.requestMode, Settings.autoRemoveWrong);
    } catch (e) {
      // 记录失败不阻断作答
    }
    this.reloadQstate();
  }

  private goTo(i: number): void {
    if (i < 0 || i >= this.questions.length) {
      return;
    }
    this.cancelAutoNext();
    this.qNavForward = i >= this.index;
    this.index = i;
    this.finished = false;
    this.scratchOpen = false;
    this.editing = false;
    this.clearStrokes();
    const q = this.questions[i];
    this.draft = this.draftFor(q);
    this.reloadQstate();
    this.answeredCount = this.calcAnswered();
    this.persistResume();
    this.scrollTop();
  }

  private next(): void {
    this.cancelAutoNext();
    if (this.finished) {
      return;
    }
    if (this.index < this.questions.length - 1) {
      this.goTo(this.index + 1);
    } else {
      this.finished = true;
      this.editing = false;
      this.answeredCount = this.calcAnswered();
      this.clearResume();
      this.reloadQstate();
    }
  }

  private prev(): void {
    this.cancelAutoNext();
    if (this.finished) {
      this.finished = false;
      this.scrollTop();
      return;
    }
    if (this.index > 0) {
      this.goTo(this.index - 1);
    }
  }

  private restart(): void {
    this.cancelAutoNext();
    this.qNavForward = true;
    if (this.questions.length === 0) {
      return;
    }
    this.answers = new Map();
    this.finished = false;
    this.index = 0;
    this.scratchOpen = false;
    this.clearStrokes();
    this.draft = this.draftFor(this.questions[0]);
    this.reloadQstate();
    this.answeredCount = 0;
    this.answerTick++;
    this.persistResume();
    this.scrollTop();
  }

  private reopen(): void {
    this.finished = false;
    this.scrollTop();
  }

  private leave(): void {
    this.cancelAutoNext();
    this.editing = false;
    this.onBack();
  }

  private clickOption(q: Question, letter: string): void {
    if (this.draft.revealed) {
      return;
    }
    if (q.type === QType.MULTI) {
      const nextSel = this.draft.selected.slice();
      const pos = nextSel.indexOf(letter);
      if (pos >= 0) {
        nextSel.splice(pos, 1);
      } else {
        nextSel.push(letter);
      }
      nextSel.sort();
      const d = cloneDraft(this.draft);
      d.selected = nextSel;
      this.commitDraft(d);
    } else {
      const d = cloneDraft(this.draft);
      d.selected = [letter];
      if (Settings.instantFeedback) {
        const res = gradeChoice(q, d.selected);
        d.revealed = true;
        d.result = res;
        this.commitDraft(d);
        this.record(res);
        if (res === RES_CORRECT) {
          this.scheduleAutoNext();
        }
      } else {
        this.commitDraft(d);
      }
    }
  }

  private allOptionsSelected(q: Question): boolean {
    if (q.type !== QType.MULTI) {
      return false;
    }
    const letters = optionLettersOf(q);
    if (letters.length === 0) {
      return false;
    }
    for (let i = 0; i < letters.length; i++) {
      if (!this.draft.selected.includes(letters[i])) {
        return false;
      }
    }
    return true;
  }

  private toggleAllOptions(q: Question): void {
    if (q.type !== QType.MULTI || this.draft.revealed) {
      return;
    }
    const letters = optionLettersOf(q);
    const nextSel: string[] = this.allOptionsSelected(q) ? [] : letters.slice().sort();
    const d = cloneDraft(this.draft);
    d.selected = nextSel;
    this.commitDraft(d);
  }

  private dismissInputFocus(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (e) {
      // 忽略焦点清理失败
    }
  }

  private canSwipeQuestion(): boolean {
    return !this.finished && this.questions.length > 1 && this.sheetTab < 0 && !this.scratchOpen;
  }

  private onQuestionPanEnd(offsetX: number): void {
    if (!this.canSwipeQuestion() || Date.now() - this.lastInputTouchAt < 400) {
      return;
    }
    if (offsetX <= -SWIPE_DISTANCE_VP) {
      if (this.index < this.questions.length - 1) {
        this.dismissInputFocus();
        this.next();
      }
    } else if (offsetX >= SWIPE_DISTANCE_VP) {
      if (this.index > 0) {
        this.dismissInputFocus();
        this.prev();
      }
    }
  }

  private submitCurrent(): void {
    const q = this.currentQuestion();
    if (q === null || this.draft.revealed) {
      return;
    }
    if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE) {
      if (this.draft.selected.length === 0) {
        return;
      }
      const res = gradeChoice(q, this.draft.selected);
      const d = cloneDraft(this.draft);
      d.revealed = true;
      d.result = res;
      this.commitDraft(d);
      this.record(res);
      if (res === RES_CORRECT) {
        this.scheduleAutoNext();
      }
    } else if (q.type === QType.FILL) {
      if (!this.fillComplete(q)) {
        return;
      }
      const res = gradeFill(q, this.draft.fillInputs);
      const d = cloneDraft(this.draft);
      d.revealed = true;
      d.result = res;
      this.commitDraft(d);
      this.record(res);
      if (res === RES_CORRECT) {
        this.scheduleAutoNext();
      }
    }
  }

  private fillComplete(q: Question): boolean {
    for (let i = 0; i < q.fillAnswers.length; i++) {
      if (i >= this.draft.fillInputs.length || this.draft.fillInputs[i].trim().length === 0) {
        return false;
      }
    }
    return true;
  }

  private updateFill(i: number, value: string): void {
    const q = this.currentQuestion();
    if (q === null || this.draft.revealed) {
      return;
    }
    const d = cloneDraft(this.draft);
    while (d.fillInputs.length < q.fillAnswers.length) {
      d.fillInputs.push('');
    }
    if (i >= 0 && i < d.fillInputs.length) {
      d.fillInputs[i] = value;
    }
    this.commitDraft(d);
  }

  private revealSubjective(): void {
    const q = this.currentQuestion();
    if (q === null || this.draft.revealed) {
      return;
    }
    const d = cloneDraft(this.draft);
    d.revealed = true;
    this.commitDraft(d);
  }

  private selfEval(result: string): void {
    const q = this.currentQuestion();
    if (q === null || !this.draft.revealed || this.draft.result !== null) {
      return;
    }
    const d = cloneDraft(this.draft);
    d.result = result;
    this.commitDraft(d);
    this.record(result);
    if (result === RES_CORRECT) {
      this.scheduleAutoNext();
    }
  }

  private overrideCorrect(): void {
    const q = this.currentQuestion();
    if (q === null || q.type !== QType.FILL || this.draft.result !== RES_WRONG || this.draft.overridden) {
      return;
    }
    try {
      Db.overrideCorrect(this.currentBankId, q.qid, Settings.autoRemoveWrong);
    } catch (e) {
      // 忽略
    }
    const d = cloneDraft(this.draft);
    d.result = RES_CORRECT;
    d.overridden = true;
    this.commitDraft(d);
    this.reloadQstate();
    this.scheduleAutoNext();
  }

  private toggleFavorite(): void {
    const q = this.currentQuestion();
    if (q === null) {
      return;
    }
    try {
      Db.toggleFavorite(this.currentBankId, q.qid);
    } catch (e) {
      // 忽略
    }
    this.reloadQstate();
  }

  private removeWrong(): void {
    const q = this.currentQuestion();
    if (q === null) {
      return;
    }
    try {
      Db.removeWrong(this.currentBankId, q.qid);
    } catch (e) {
      // 忽略
    }
    this.reloadQstate();
  }

  private canPrimary(q: Question): boolean {
    const d = this.draft;
    if (q.type === QType.SINGLE || q.type === QType.JUDGE) {
      if (d.revealed) {
        return true;
      }
      return !Settings.instantFeedback && d.selected.length > 0;
    }
    if (q.type === QType.MULTI) {
      return d.revealed || d.selected.length > 0;
    }
    if (q.type === QType.FILL) {
      return d.revealed || this.fillComplete(q);
    }
    if (d.result !== null) {
      return true;
    }
    return !d.revealed;
  }

  private primaryLabel(q: Question): string {
    const last = this.index >= this.questions.length - 1;
    const nextLabel = last ? '完成' : '下一题';
    if (q.type === QType.SINGLE || q.type === QType.JUDGE) {
      if (this.draft.revealed) {
        return nextLabel;
      }
      return Settings.instantFeedback ? '请选择选项' : '提交';
    }
    if (q.type === QType.MULTI || q.type === QType.FILL) {
      return this.draft.revealed ? nextLabel : '提交';
    }
    if (this.draft.result !== null) {
      return nextLabel;
    }
    if (this.draft.revealed) {
      return '请选择自评';
    }
    return '查看参考答案';
  }

  private primaryAction(): void {
    const q = this.currentQuestion();
    if (q === null || this.finished) {
      return;
    }
    if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE ||
      q.type === QType.FILL) {
      if (this.draft.revealed) {
        this.next();
      } else if (this.canPrimary(q)) {
        this.submitCurrent();
      }
    } else {
      if (this.draft.result !== null) {
        this.next();
      } else if (!this.draft.revealed) {
        this.revealSubjective();
      }
    }
  }

  // ---------- 选项样式 ----------

  private isCorrectLetter(q: Question, letter: string): boolean {
    if (q.type === QType.JUDGE) {
      return letter === (q.judgeAnswer === true ? 'A' : 'B');
    }
    return q.answerLetters.includes(letter.substring(0, 1));
  }

  private isLeakOption(q: Question, letter: string): boolean {
    if (q.type !== QType.MULTI || this.draft.revealed) {
      return false;
    }
    return false;
  }

  private selectedSubsetOfCorrect(q: Question): boolean {
    if (q.type !== QType.MULTI || this.draft.selected.length === 0) {
      return false;
    }
    for (let i = 0; i < this.draft.selected.length; i++) {
      if (!q.answerLetters.includes(this.draft.selected[i])) {
        return false;
      }
    }
    return true;
  }

  private optionBg(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed) {
      if (q.type === QType.MULTI && sel && cor) {
        return p.primaryContainer;
      }
      if (q.type === QType.MULTI && sel && !cor && this.selectedSubsetOfCorrect(q)) {
        return p.tertiaryContainer;
      }
      if (sel && cor) {
        return p.primaryContainer;
      }
      if (sel && !cor) {
        return p.errorContainer;
      }
      if (cor) {
        return p.primaryContainer;
      }
      return p.surfaceAlt;
    }
    if (sel) {
      return p.primaryContainer;
    }
    return p.surfaceAlt;
  }

  private optionBorderColor(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed) {
      if (sel && cor) {
        return p.primary;
      }
      if (q.type === QType.MULTI && sel && !cor && this.selectedSubsetOfCorrect(q)) {
        return p.tertiaryAccent;
      }
      if (sel && !cor) {
        return p.error;
      }
      if (cor) {
        return p.primary;
      }
      return p.border;
    }
    if (sel) {
      return p.primary;
    }
    return p.border;
  }

  private optionBorderWidth(q: Question, letter: string): number {
    const sel = this.draft.selected.includes(letter);
    if (sel) {
      return 1.5;
    }
    if (this.draft.revealed && this.isCorrectLetter(q, letter)) {
      return 1.5;
    }
    if (this.draft.revealed && q.type === QType.MULTI && this.selectedSubsetOfCorrect(q)) {
      return 1.5;
    }
    return 1;
  }

  private optionBadgeBg(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed) {
      if (sel && cor) {
        return p.primary;
      }
      if (q.type === QType.MULTI && sel && !cor && this.selectedSubsetOfCorrect(q)) {
        return p.tertiaryAccent;
      }
      if (sel && !cor) {
        return p.error;
      }
      if (cor) {
        return p.primary;
      }
      return p.chipBg;
    }
    if (sel) {
      return p.primary;
    }
    return p.chipBg;
  }

  private optionBadgeFg(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed) {
      if (sel && cor) {
        return p.onPrimary;
      }
      if (q.type === QType.MULTI && sel && !cor && this.selectedSubsetOfCorrect(q)) {
        return p.onTertiary;
      }
      if (sel && !cor) {
        return p.onError;
      }
      if (cor) {
        return p.onPrimary;
      }
      return p.secondary;
    }
    if (sel) {
      return p.onPrimary;
    }
    return p.secondary;
  }

  private optionTrailing(q: Question, letter: string): string {
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed) {
      if (q.type === QType.MULTI && sel && cor) {
        return '✓ 已选对';
      }
      if (q.type === QType.MULTI && sel && !cor && this.selectedSubsetOfCorrect(q)) {
        return '漏选';
      }
      if (sel && cor) {
        return '✓ 回答正确';
      }
      if (sel && !cor) {
        return '✗ 你的选择';
      }
      if (cor) {
        return '正确答案';
      }
      return '';
    }
    if (sel) {
      return '已选';
    }
    return '';
  }

  private optionTrailingColor(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed) {
      if (q.type === QType.MULTI && sel && !cor && this.selectedSubsetOfCorrect(q)) {
        return p.tertiaryAccent;
      }
      if (sel && !cor) {
        return p.error;
      }
    }
    return p.primary;
  }

  private optionTextColor(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.draft.selected.includes(letter);
    const cor = this.isCorrectLetter(q, letter);
    if (this.draft.revealed && !sel && !cor) {
      return p.secondary;
    }
    return p.text;
  }

  private feedbackBg(): string {
    const r = this.draft.result;
    if (r === RES_CORRECT) {
      return this.p().primaryContainer;
    }
    if (r === RES_HALF || r === RES_LEAK) {
      return this.p().tertiaryContainer;
    }
    return this.p().errorContainer;
  }

  private feedbackFg(): string {
    const r = this.draft.result;
    if (r === RES_CORRECT) {
      return this.p().onPrimaryContainer;
    }
    if (r === RES_HALF || r === RES_LEAK) {
      return this.p().onTertiaryContainer;
    }
    return this.p().onErrorContainer;
  }

  private feedbackTitle(q: Question): string {
    const r = this.draft.result;
    if (this.draft.overridden) {
      return '已手动判对';
    }
    const subj = q.type === QType.ESSAY || q.type === QType.CALC;
    if (r === RES_CORRECT) {
      return subj ? '自评：对' : '回答正确';
    }
    if (r === RES_HALF) {
      return '自评：半对';
    }
    if (r === RES_LEAK) {
      return '回答错误 · 漏选';
    }
    return subj ? '自评：错' : '回答错误';
  }

  private resultColor(r: string | null): string {
    if (r === RES_CORRECT) {
      return this.p().primary;
    }
    if (r === RES_HALF || r === RES_LEAK) {
      return this.p().tertiaryAccent;
    }
    return this.p().error;
  }

  private sessionOk(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      const d = this.answers.get(this.questions[i].qid);
      if (d !== undefined && d.result === RES_CORRECT) {
        n++;
      }
    }
    return n;
  }

  private sessionHalf(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      const d = this.answers.get(this.questions[i].qid);
      if (d !== undefined && d.result === RES_HALF) {
        n++;
      }
    }
    return n;
  }

  private sessionBad(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      const d = this.answers.get(this.questions[i].qid);
      if (d !== undefined && (d.result === RES_WRONG || d.result === RES_LEAK)) {
        n++;
      }
    }
    return n;
  }

  private answeredCountText(): string {
    return '已答 ' + this.answeredCount + ' / ' + this.questions.length;
  }

  private sheetFav(qid: string): boolean {
    return this.sheetFavs.includes(qid);
  }

  private sheetWrongFlag(qid: string): boolean {
    return this.sheetWrong.includes(qid);
  }

  // ---------- 草稿纸 ----------

  private clearStrokes(): void {
    this.strokes = [];
    this.curStroke = null;
    this.strokeCount = 0;
  }

  private redrawScratch(): void {
    const ctx = this.scratchCtx;
    if (ctx === null) {
      return;
    }
    const p = this.p();
    ctx.clearRect(0, 0, this.canvasW, this.canvasH);
    ctx.strokeStyle = p.text;
    ctx.fillStyle = p.text;
    ctx.lineWidth = 2.2;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    for (let s = 0; s < this.strokes.length; s++) {
      const pts = this.strokes[s];
      if (pts.length === 0) {
        continue;
      }
      if (pts.length === 1) {
        ctx.beginPath();
        ctx.arc(pts[0][0], pts[0][1], 1.3, 0, Math.PI * 2);
        ctx.fill();
      } else {
        ctx.beginPath();
        ctx.moveTo(pts[0][0], pts[0][1]);
        for (let i = 1; i < pts.length; i++) {
          ctx.lineTo(pts[i][0], pts[i][1]);
        }
        ctx.stroke();
      }
    }
  }

  private onScratchTouch(ev: TouchEvent): void {
    if (ev.touches.length === 0) {
      if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.curStroke = null;
      }
      return;
    }
    const t = ev.touches[0];
    if (ev.type === TouchType.Down) {
      this.curStroke = [[t.x, t.y]];
      this.strokes.push(this.curStroke);
      this.strokeCount = this.strokes.length;
      this.redrawScratch();
    } else if (ev.type === TouchType.Move) {
      if (this.curStroke === null) {
        return;
      }
      const pts = this.curStroke;
      const last = pts[pts.length - 1];
      const x = t.x;
      const y = t.y;
      pts.push([x, y]);
      const ctx = this.scratchCtx;
      const p = this.p();
      ctx.strokeStyle = p.text;
      ctx.lineWidth = 2.2;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(last[0], last[1]);
      ctx.lineTo(x, y);
      ctx.stroke();
    } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
      this.curStroke = null;
    }
  }

  private undoStroke(): void {
    if (this.strokes.length > 0) {
      this.strokes.pop();
    }
    this.curStroke = null;
    this.strokeCount = this.strokes.length;
    this.redrawScratch();
  }

  private clearScratch(): void {
    this.clearStrokes();
    this.redrawScratch();
  }

  // ---------- 面板 / 章节 ----------

  private refreshSheetInfo(): void {
    try {
      const favs: string[] = [];
      Db.favoriteQids(this.currentBankId).forEach((x: string) => {
        favs.push(x);
      });
      this.sheetFavs = favs;
      const wrongs: string[] = [];
      Db.wrongQids(this.currentBankId).forEach((x: string) => {
        wrongs.push(x);
      });
      this.sheetWrong = wrongs;
    } catch (e) {
      this.sheetFavs = [];
      this.sheetWrong = [];
    }
    this.answeredCount = this.calcAnswered();
  }

  private openSheet(tab: number): void {
    this.cancelAutoNext();
    this.refreshSheetInfo();
    this.sheetTab = tab;
  }

  private setSheetTab(tab: number): void {
    this.getUIContext().animateTo({
      duration: MotionDuration.micro,
      curve: MotionCurve.standard
    }, () => {
      this.sheetTab = tab;
    });
  }

  private chapterSubtitle(ch: ChapterSummary): string {
    let s = ch.questions + ' 题';
    try {
      const r = decodeResume(Db.getKv(resumeKey(this.currentBankId, ch.id)));
      if (r !== null && r.order.length > 0) {
        let idx = r.index;
        if (idx < 0) {
          idx = 0;
        }
        if (idx >= r.order.length) {
          idx = r.order.length - 1;
        }
        s += ' · 上次到第 ' + (idx + 1) + ' 题';
      }
    } catch (e) {
      // 忽略
    }
    return s;
  }

  private isActiveChapter(ch: ChapterSummary): boolean {
    return this.requestMode === PracticeMode.CHAPTER && this.requestChapterId === ch.id;
  }

  private switchChapter(ch: ChapterSummary): void {
    if (this.isActiveChapter(ch)) {
      this.sheetTab = -1;
      return;
    }
    this.sheetTab = -1;
    this.loadRequest(new PracticeRequest(this.currentBankId, PracticeMode.CHAPTER, ch.id, ch.title, 0, true, false));
  }

  private statsTotal(): number {
    return this.questions.length;
  }

  private visibleQuestion(): Question[] {
    const q = this.currentQuestion();
    return q === null ? [] : [q];
  }

  // ---------- UI：选项 / 填空 / 主观题 ----------

  @Builder
  optionRow(q: Question, letter: string, text: string) {
    Row() {
      Text(letter)
        .width(28)
        .height(28)
        .textAlign(TextAlign.Center)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.optionBadgeFg(q, letter))
        .backgroundColor(this.optionBadgeBg(q, letter))
        .borderRadius(14)
      Column() {
        RichBlocks({
          source: text,
          fontSize: 16,
          color: this.optionTextColor(q, letter),
          assetDir: this.assetRoot,
          dark: this.dark
        })
      }
      .layoutWeight(1)
      .margin({ left: 12 })
      if (this.optionTrailing(q, letter).length > 0) {
        Text(this.optionTrailing(q, letter))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.optionTrailingColor(q, letter))
          .margin({ left: 8, top: 4 })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.optionBg(q, letter))
    .border({
      width: this.optionBorderWidth(q, letter),
      color: this.optionBorderColor(q, letter),
      radius: 12
    })
    .clickEffect(this.draft.revealed ? null : MotionPress.middle)
    .onClick(() => this.clickOption(q, letter))
  }

  @Builder
  optionsView(q: Question) {
    Column({ space: 10 }) {
      if (q.type === QType.MULTI && !this.draft.revealed) {
        Row() {
          Text('已选 ' + this.draft.selected.length + ' / ' + optionLettersOf(q).length)
            .fontSize(12)
            .fontColor(this.p().secondary)
          Blank()
          Text(this.allOptionsSelected(q) ? '取消全选' : '全选')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.p().chipBg)
            .borderRadius(8)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.toggleAllOptions(q);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 4, right: 4 })
      }
      ForEach(optionLettersOf(q), (letter: string, i: number) => {
        this.optionRow(q, letter, i < optionTextsOf(q).length ? optionTextsOf(q)[i] : '')
      }, (letter: string, i: number) => q.qid + '_' + letter + '_' + i + '_' +
        this.draft.selected.join('') + '_' + (this.draft.revealed ? 'r' : 'x') + '_' +
        (this.draft.result === null ? '' : this.draft.result) + '_' + this.dark)
    }
    .width('100%')
  }

  private fillValue(i: number): string {
    if (i < this.draft.fillInputs.length) {
      return this.draft.fillInputs[i];
    }
    return '';
  }

  private fillRefText(q: Question, i: number): string {
    const alts = i < q.fillAnswers.length ? q.fillAnswers[i] : [];
    const prefix = q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空参考答案：') : '参考答案：';
    return prefix + alts.join(' / ');
  }

  @Builder
  fillView(q: Question) {
    Column({ space: 10 }) {
      ForEach(q.fillAnswers, (alts: string[], i: number) => {
        Column({ space: 6 }) {
          TextInput({
            text: this.fillValue(i),
            placeholder: q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空') : '填写答案'
          })
            .enabled(!this.draft.revealed)
            .fontSize(16)
            .fontColor(this.p().text)
            .placeholderColor(this.p().tertiary)
            .backgroundColor(this.p().surfaceAlt)
            .border({ width: 1, color: this.p().border, radius: 12 })
            .borderRadius(12)
            .height(48)
            .width('100%')
            .onChange((val: string) => {
              this.updateFill(i, val);
            })
            .onFocus(() => {
              this.editing = true;
            })
            .onBlur(() => {
              this.editing = false;
            })
            .onTouch((ev: TouchEvent) => {
              this.lastInputTouchAt = Date.now();
            })
          if (this.draft.revealed && this.draft.result !== RES_CORRECT) {
            Text(this.fillRefText(q, i))
              .fontSize(12)
              .fontColor(this.p().primary)
              .width('100%')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (alts: string[], i: number) => q.qid + '_fill_' + i + '_' + this.dark)
      if (q.fillAnswers.length > 1) {
        Text('共 ' + q.fillAnswers.length + ' 个空，每个空都答对才算正确；判错可点下方「我答对了，判对」改判。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.p().secondary)
          .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  subjectiveView(q: Question) {
    Column({ space: 10 }) {
      if (!this.draft.revealed) {
        Text(qtypeLabel(q.type) + '题：可在草稿纸上列式演算，准备好后点下方「查看参考答案」，对照答案后如实自评「对 / 半对 / 错」。')
          .fontSize(14)
          .lineHeight(21)
          .fontColor(this.p().secondary)
          .width('100%')
          .padding(14)
          .backgroundColor(this.p().surfaceAlt)
          .border({ width: 1, color: this.p().border, radius: 12 })
          .transition(Motion.reveal())
      } else {
        Column({ space: 8 }) {
          Text('参考答案')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .width('100%')
          RichBlocks({
            source: q.referenceAnswer,
            fontSize: 16,
            color: this.p().text,
            assetDir: this.assetRoot,
            dark: this.dark
          })
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.p().surfaceAlt)
        .border({ width: 1, color: this.p().border, radius: 12 })
        .alignItems(HorizontalAlign.Start)
        .transition(Motion.reveal())

        Text('自评掌握程度（计入统计）')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().secondary)
          .width('100%')
          .margin({ top: 4 })

        Row({ space: 8 }) {
          Column() {
            Text('对')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.draft.result === RES_CORRECT ? this.p().onPrimaryContainer :
                (this.draft.result === null ? this.p().text : this.p().tertiary))
          }
          .layoutWeight(1)
          .height(44)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.draft.result === RES_CORRECT ? this.p().primaryContainer : this.p().chipBg)
          .border({
            width: this.draft.result === RES_CORRECT ? 1.5 : 1,
            color: this.draft.result === RES_CORRECT ? this.p().primary : this.p().border,
            radius: 10
          })
          .clickEffect(MotionPress.light)
          .onClick(() => this.selfEval(RES_CORRECT))

          Column() {
            Text('半对')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.draft.result === RES_HALF ? this.p().onTertiaryContainer :
                (this.draft.result === null ? this.p().text : this.p().tertiary))
          }
          .layoutWeight(1)
          .height(44)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.draft.result === RES_HALF ? this.p().tertiaryContainer : this.p().chipBg)
          .border({
            width: this.draft.result === RES_HALF ? 1.5 : 1,
            color: this.draft.result === RES_HALF ? this.p().tertiaryAccent : this.p().border,
            radius: 10
          })
          .clickEffect(MotionPress.light)
          .onClick(() => this.selfEval(RES_HALF))

          Column() {
            Text('错')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.draft.result === RES_WRONG ? this.p().onErrorContainer :
                (this.draft.result === null ? this.p().text : this.p().tertiary))
          }
          .layoutWeight(1)
          .height(44)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.draft.result === RES_WRONG ? this.p().errorContainer : this.p().chipBg)
          .border({
            width: this.draft.result === RES_WRONG ? 1.5 : 1,
            color: this.draft.result === RES_WRONG ? this.p().error : this.p().border,
            radius: 10
          })
          .clickEffect(MotionPress.light)
          .onClick(() => this.selfEval(RES_WRONG))
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  feedbackSection(q: Question) {
    Column({ space: 6 }) {
      Row() {
        Text(this.feedbackTitle(q))
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.feedbackFg())
          .layoutWeight(1)
        if (q.type === QType.FILL && this.draft.result === RES_WRONG) {
          Text('我答对了，判对')
            .fontSize(13)
            .fontColor(this.feedbackFg())
            .padding({ left: 8, right: 4, top: 4, bottom: 4 })
            .clickEffect(MotionPress.light)
            .onClick(() => this.overrideCorrect())
        }
        if (this.qstate !== null && this.qstate.wrong) {
          Text('移出错题本')
            .fontSize(13)
            .fontColor(this.feedbackFg())
            .padding({ left: 8, right: 4, top: 4, bottom: 4 })
            .clickEffect(MotionPress.light)
            .onClick(() => this.removeWrong())
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (q.type === QType.SINGLE || q.type === QType.MULTI) {
        Text('正确答案：' + q.answerLetters.join(''))
          .fontSize(14)
          .fontColor(this.feedbackFg())
          .width('100%')
      } else if (q.type === QType.JUDGE) {
        Text('正确答案：' + (q.judgeAnswer === true ? '对' : '错'))
          .fontSize(14)
          .fontColor(this.feedbackFg())
          .width('100%')
      } else if (q.type === QType.FILL) {
        ForEach(q.fillAnswers, (alts: string[], i: number) => {
          Text((q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空：') : '参考答案：') + alts.join(' / '))
            .fontSize(14)
            .fontColor(this.feedbackFg())
            .width('100%')
        }, (alts: string[], i: number) => q.qid + '_fb_' + i + '_' + this.dark)
      }
      if (this.draft.overridden) {
        Text('已改判为正确并修正本次记录。')
          .fontSize(12)
          .fontColor(this.feedbackFg())
          .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(this.feedbackBg())
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
    .transition(Motion.reveal())
  }

  @Builder
  explanationCard(q: Question) {
    Column({ space: 8 }) {
      Text('解析')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().primary)
        .width('100%')
      RichBlocks({
        source: q.explanation,
        fontSize: 16,
        color: this.p().text,
        assetDir: this.assetRoot,
        dark: this.dark
      })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.p().surfaceAlt)
    .border({ width: 1, color: this.p().border, radius: 12 })
    .alignItems(HorizontalAlign.Start)
    .transition(Motion.reveal())
  }

  @Builder
  scratchSection() {
    Column({ space: 8 }) {
      Text(this.scratchOpen ? '收起草稿纸' : '✎ 展开草稿纸')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().primary)
        .padding({ left: 14, right: 14, top: 9, bottom: 9 })
        .border({ width: 1, color: this.p().border, radius: 10 })
        .clickEffect(MotionPress.light)
        .onClick(() => {
          this.scratchOpen = !this.scratchOpen;
        })
      if (this.scratchOpen) {
        Column({ space: 4 }) {
          Row() {
            Text('草稿纸（仅本次保留，切题清空）')
              .fontSize(12)
              .fontColor(this.p().secondary)
              .layoutWeight(1)
            Text('撤销')
              .fontSize(13)
              .fontColor(this.strokeCount > 0 ? this.p().primary : this.p().tertiary)
              .padding({ left: 10, right: 8, top: 6, bottom: 6 })
              .clickEffect(MotionPress.light)
              .onClick(() => {
                this.undoStroke();
              })
            Text('清空')
              .fontSize(13)
              .fontColor(this.strokeCount > 0 ? this.p().primary : this.p().tertiary)
              .padding({ left: 8, right: 8, top: 6, bottom: 6 })
              .clickEffect(MotionPress.light)
              .onClick(() => {
                this.clearScratch();
              })
          }
          .width('100%')
          .padding({ left: 12, right: 4, top: 2 })

          Canvas(this.scratchCtx)
            .width('100%')
            .height(240)
            .backgroundColor(this.p().surface)
            .onReady(() => {
              this.redrawScratch();
            })
            .onAreaChange((oldValue: Area, newValue: Area) => {
              this.canvasW = Number(newValue.width);
              this.canvasH = Number(newValue.height);
              this.redrawScratch();
            })
            .onTouch((ev: TouchEvent) => {
              this.onScratchTouch(ev);
            })
        }
        .width('100%')
        .backgroundColor(this.p().surfaceAlt)
        .border({ width: 1, color: this.p().border, radius: 12 })
        .padding({ bottom: 1 })
        .transition(Motion.reveal())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  questionBody(q: Question) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text(qtypeLabel(q.type) + ' · ' + formatPoints(q.points) + ' 分')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().secondary)
          .backgroundColor(this.p().chipBg)
          .borderRadius(6)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
        if (this.qstate !== null && this.qstate.wrong) {
          Text(this.qstate.corrected ? '错题 · 已订正' : '错题本中')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onErrorContainer)
            .backgroundColor(this.p().errorContainer)
            .borderRadius(6)
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
        }
        if (this.qstate !== null && this.qstate.favorite) {
          Text('已收藏')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onTertiaryContainer)
            .backgroundColor(this.p().tertiaryContainer)
            .borderRadius(6)
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      RichBlocks({
        source: q.stem,
        fontSize: 17,
        color: this.p().text,
        assetDir: this.assetRoot,
        dark: this.dark
      })

      if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE) {
        this.optionsView(q)
      } else if (q.type === QType.FILL) {
        this.fillView(q)
      } else {
        this.subjectiveView(q)
      }

      if (this.draft.revealed && this.draft.result !== null) {
        this.feedbackSection(q)
      }
      if (this.draft.revealed && q.explanation.length > 0) {
        this.explanationCard(q)
      }
      if (q.type === QType.FILL || q.type === QType.ESSAY || q.type === QType.CALC) {
        this.scratchSection()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  bottomBar(q: Question) {
    Row() {
      Text('上一题')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.index > 0 ? this.p().text : this.p().tertiary)
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .border({ width: 1, color: this.p().border, radius: 10 })
        .clickEffect(MotionPress.light)
        .onClick(() => {
          this.prev();
        })
      Blank()
      Text((this.index + 1) + ' / ' + this.questions.length)
        .fontSize(13)
        .fontColor(this.p().secondary)
      Blank()
      Text(this.primaryLabel(q))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.canPrimary(q) ? this.p().onPrimary : this.p().tertiary)
        .padding({ left: 18, right: 18, top: 10, bottom: 10 })
        .backgroundColor(this.canPrimary(q) ? this.p().primary : this.p().chipBg)
        .borderRadius(10)
        .clickEffect(this.canPrimary(q) ? MotionPress.light : null)
        .onClick(() => {
          if (this.canPrimary(q)) {
            this.primaryAction();
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.p().surface)
    .border({ width: { top: 1 }, color: this.p().divider })
  }

  @Builder
  completionView() {
    Scroll() {
      Column({ space: 12 }) {
        Text('本轮完成')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.p().text)
          .margin({ top: 24 })
        Text(this.requestTitle())
          .fontSize(14)
          .fontColor(this.p().secondary)
          .margin({ bottom: 8 })
        Row() {
          Column({ space: 2 }) {
            Text(this.sessionOk().toString())
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().primary)
            Text('正确').fontSize(12).fontColor(this.p().secondary)
          }
          .layoutWeight(1)
          Column({ space: 2 }) {
            Text(this.sessionHalf().toString())
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().tertiaryAccent)
            Text('半对').fontSize(12).fontColor(this.p().secondary)
          }
          .layoutWeight(1)
          Column({ space: 2 }) {
            Text(this.sessionBad().toString())
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().error)
            Text('错误/漏选').fontSize(12).fontColor(this.p().secondary)
          }
          .layoutWeight(1)
          Column({ space: 2 }) {
            Text((this.questions.length - this.sessionOk() - this.sessionHalf() - this.sessionBad()).toString())
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().secondary)
            Text('未作答').fontSize(12).fontColor(this.p().secondary)
          }
          .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 18, bottom: 18 })
        .backgroundColor(this.p().surface)
        .border({ width: 1, color: this.p().border, radius: 16 })

        Text('共 ' + this.questions.length + ' 题，已评判 ' +
          (this.sessionOk() + this.sessionHalf() + this.sessionBad()) +
          ' 题。错题已自动收入错题本（做对后标「已订正」保留）。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.p().secondary)
          .width('100%')

        Row({ space: 10 }) {
          Text('再来一遍')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().text)
            .padding({ left: 18, right: 18, top: 11, bottom: 11 })
            .border({ width: 1, color: this.p().border, radius: 10 })
            .clickEffect(MotionPress.light)
            .onClick(() => this.restart())
          Text('返回')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimary)
            .padding({ left: 22, right: 22, top: 11, bottom: 11 })
            .backgroundColor(this.p().primary)
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => this.leave())
        }
        .margin({ top: 6 })

        Text('回到最后一题查看解析')
          .fontSize(13)
          .fontColor(this.p().primary)
          .padding({ top: 8, bottom: 8 })
          .clickEffect(MotionPress.light)
          .onClick(() => this.reopen())
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 12, bottom: 24 })
      .alignItems(HorizontalAlign.Center)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .transition(Motion.panelSwitch())
  }

  @Builder
  emptyView() {
    Column({ space: 12 }) {
      Text('这里还没有题目')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().text)
      Text('错题本为空或题目已被移除。')
        .fontSize(14)
        .fontColor(this.p().secondary)
      Text('返回')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().onPrimary)
        .padding({ left: 22, right: 22, top: 10, bottom: 10 })
        .backgroundColor(this.p().primary)
        .borderRadius(10)
        .margin({ top: 6 })
        .clickEffect(MotionPress.light)
        .onClick(() => this.leave())
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .transition(Motion.panelSwitch())
  }

  // ---------- UI：侧边面板 ----------

  private answerCellBg(qid: string): string {
    const d = this.answers.get(qid);
    const r = d !== undefined ? d.result : null;
    if (r === RES_CORRECT) {
      return this.p().primaryContainer;
    }
    if (r === RES_HALF || r === RES_LEAK) {
      return this.p().tertiaryContainer;
    }
    if (r === RES_WRONG) {
      return this.p().errorContainer;
    }
    if (draftTouched(d)) {
      return this.p().chipBg;
    }
    return this.p().surfaceAlt;
  }

  private answerCellFg(qid: string): string {
    const d = this.answers.get(qid);
    const r = d !== undefined ? d.result : null;
    if (r === RES_CORRECT) {
      return this.p().onPrimaryContainer;
    }
    if (r === RES_HALF || r === RES_LEAK) {
      return this.p().onTertiaryContainer;
    }
    if (r === RES_WRONG) {
      return this.p().onErrorContainer;
    }
    return this.p().text;
  }

  @Builder
  answerCell(q: Question, i: number) {
    Stack() {
      Text((i + 1).toString())
        .fontSize(14)
        .fontWeight(i === this.index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.answerCellFg(q.qid))
      if (this.sheetFav(q.qid)) {
        Row() {
          Text('★')
            .fontSize(8)
            .fontColor(this.p().tertiaryAccent)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Top)
        .padding({ top: 3, right: 5 })
        .hitTestBehavior(HitTestMode.None)
      }
      if (this.sheetWrongFlag(q.qid)) {
        Row() {
          Column()
            .width(5)
            .height(5)
            .backgroundColor(this.p().error)
            .borderRadius(3)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Bottom)
        .padding({ bottom: 5, right: 5 })
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height(44)
    .backgroundColor(this.answerCellBg(q.qid))
    .border({
      width: i === this.index ? 2 : 1,
      color: i === this.index ? this.p().primary : this.p().border,
      radius: 10
    })
    .clickEffect(MotionPress.light)
    .onClick(() => {
      this.sheetTab = -1;
      this.goTo(i);
    })
  }

  @Builder
  directoryTab() {
    Scroll() {
      Column({ space: 8 }) {
        Column({ space: 3 }) {
          Text('当前：' + this.requestTitle())
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimaryContainer)
            .width('100%')
          Text(this.questions.length + ' 题 · 本轮已答 ' + this.answeredCount + ' 题')
            .fontSize(12)
            .fontColor(this.p().onPrimaryContainer)
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(this.p().primaryContainer)
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)

        Text('切换章节')
          .fontSize(12)
          .fontColor(this.p().secondary)
          .width('100%')
          .padding({ left: 4, top: 4 })

        if (this.chapters.length === 0) {
          Text('这个题库没有章节信息。')
            .fontSize(13)
            .fontColor(this.p().tertiary)
            .width('100%')
            .padding(10)
        } else {
          ForEach(this.chapters, (ch: ChapterSummary) => {
            Row() {
              Column({ space: 2 }) {
                Text(ch.title)
                  .fontSize(14)
                  .fontWeight(this.isActiveChapter(ch) ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.p().text)
                  .width('100%')
                Text(this.chapterSubtitle(ch))
                  .fontSize(12)
                  .fontColor(this.p().secondary)
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              if (this.isActiveChapter(ch)) {
                Text('当前')
                  .fontSize(12)
                  .fontColor(this.p().primary)
                  .margin({ left: 8 })
              }
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 9, bottom: 9 })
            .backgroundColor(this.isActiveChapter(ch) ? this.p().secondaryContainer : this.p().surface)
            .borderRadius(10)
            .clickEffect(MotionPress.middle)
            .onClick(() => this.switchChapter(ch))
          }, (ch: ChapterSummary) => ch.id + '_' + this.requestChapterId + '_' + this.answerTick + '_' + this.dark)
        }
      }
      .width('100%')
      .padding({ left: 2, right: 2, top: 4, bottom: 12 })
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .transition(Motion.panelSwitch())
  }

  @Builder
  answerCardTab() {
    Column({ space: 10 }) {
      Row() {
        Text(this.answeredCountText())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().text)
          .layoutWeight(1)
        Text('点击题号跳转')
          .fontSize(12)
          .fontColor(this.p().secondary)
      }
      .width('100%')

      Grid() {
        ForEach(this.questions, (q: Question, i: number) => {
          GridItem() {
            this.answerCell(q, i)
          }
        }, (q: Question, i: number) => q.qid + '_' + i + '_' + this.answerTick + '_' +
          (i === this.index ? 'cur' : 'n') + '_' + this.sheetFavs.length + '_' + this.sheetWrong.length +
          '_' + this.dark + '_' + this.answerCellBg(q.qid))
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr')
      .columnsGap(8)
      .rowsGap(8)
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row({ space: 10 }) {
        Row({ space: 3 }) {
          Column().width(10).height(10).backgroundColor(this.p().primaryContainer).borderRadius(3)
          Text('正确').fontSize(11).fontColor(this.p().secondary)
        }
        Row({ space: 3 }) {
          Column().width(10).height(10).backgroundColor(this.p().tertiaryContainer).borderRadius(3)
          Text('半对/漏选').fontSize(11).fontColor(this.p().secondary)
        }
        Row({ space: 3 }) {
          Column().width(10).height(10).backgroundColor(this.p().errorContainer).borderRadius(3)
          Text('错误').fontSize(11).fontColor(this.p().secondary)
        }
        Row({ space: 3 }) {
          Column().width(10).height(10).backgroundColor(this.p().surfaceAlt).borderRadius(3)
            .border({ width: 1, color: this.p().border, radius: 3 })
          Text('未判').fontSize(11).fontColor(this.p().secondary)
        }
      }
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .transition(Motion.panelSwitch())
  }

  @Builder
  sheetOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.p().scrim)
        .onClick(() => {
          this.sheetTab = -1;
        })
        .transition(Motion.dialogScrim())
      Column() {
        Row() {
          Text('✕ 关闭')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .padding({ left: 4, right: 8, top: 6, bottom: 6 })
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.sheetTab = -1;
            })
          Blank()
          Text(this.bankName)
            .fontSize(13)
            .fontColor(this.p().secondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '55%' })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          Column() {
            Text('目录')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.sheetTab === 0 ? this.p().onPrimaryContainer : this.p().text)
          }
          .layoutWeight(1)
          .height(38)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.sheetTab === 0 ? this.p().primaryContainer : this.p().chipBg)
          .borderRadius(10)
          .clickEffect(MotionPress.light)
          .onClick(() => {
            this.setSheetTab(0);
          })
          Column() {
            Text('答题卡')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.sheetTab === 1 ? this.p().onPrimaryContainer : this.p().text)
          }
          .layoutWeight(1)
          .height(38)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.sheetTab === 1 ? this.p().primaryContainer : this.p().chipBg)
          .borderRadius(10)
          .clickEffect(MotionPress.light)
          .onClick(() => {
            this.setSheetTab(1);
          })
        }
        .width('100%')
        .margin({ top: 8, bottom: 6 })

        if (this.sheetTab === 0) {
          this.directoryTab()
        } else {
          this.answerCardTab()
        }
      }
      .width('92%')
      .height('72%')
      .padding({ left: 14, right: 14, top: 8, bottom: 12 })
      .backgroundColor(this.p().surface)
      .borderRadius(20)
      .onClick(() => {
      })
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Text('‹ 返回')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .padding({ left: 6, right: 6, top: 8, bottom: 8 })
            .clickEffect(MotionPress.light)
            .onClick(() => this.leave())
          Column({ space: 1 }) {
            Text(this.requestTitle())
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().text)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            if (this.questions.length > 0) {
              Text((this.index + 1) + ' / ' + this.questions.length + (this.finished ? ' · 已完成' : ''))
                .fontSize(12)
                .fontColor(this.p().secondary)
                .width('100%')
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 4, right: 4 })

          if (!this.finished) {
            Text('目录')
              .fontSize(13)
              .fontColor(this.p().primary)
              .padding({ left: 6, right: 6, top: 8, bottom: 8 })
              .clickEffect(MotionPress.light)
              .onClick(() => this.openSheet(0))
            Text('答题卡')
              .fontSize(13)
              .fontColor(this.p().primary)
              .padding({ left: 6, right: 6, top: 8, bottom: 8 })
              .clickEffect(MotionPress.light)
              .onClick(() => this.openSheet(1))
            if (this.currentQuestion() !== null) {
              Text(this.isFavorite() ? '★ 已收藏' : '☆ 收藏')
                .fontSize(13)
                .fontColor(this.isFavorite() ? this.p().tertiaryAccent : this.p().secondary)
                .padding({ left: 6, right: 8, top: 8, bottom: 8 })
                .clickEffect(MotionPress.light)
                .onClick(() => this.toggleFavorite())
            }
          }
        }
        .width('100%')
        .padding({ left: 6, right: 4, top: 2, bottom: 2 })
        .alignItems(VerticalAlign.Center)

        if (this.questions.length > 1) {
          Progress({ value: this.index + 1, total: this.questions.length, type: ProgressType.Linear })
            .color(this.p().primary)
            .backgroundColor(this.p().chipBg)
            .height(3)
            .width('100%')
        }

        if (this.questions.length === 0) {
          this.emptyView()
        } else if (this.finished) {
          this.completionView()
        } else {
          Stack() {
            Scroll(this.scroller) {
              Column() {
                ForEach(this.visibleQuestion(), (q: Question) => {
                  Column() {
                    this.questionBody(q)
                  }
                  .width('100%')
                  .transition(Motion.questionSwitch(this.qNavForward))
                }, (q: Question) => q.qid + '_body_' + this.index + '_' + this.dark)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 24 })
            }
            .width('100%')
            .height('100%')
            .align(Alignment.TopStart)
            .scrollBar(BarState.Off)
            .transition(Motion.panelSwitch())
          }
          .layoutWeight(1)
          .width('100%')
          .alignContent(Alignment.TopStart)
          .gesture(
            PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: SWIPE_DISTANCE_VP })
              .onActionEnd((event: GestureEvent) => {
                this.onQuestionPanEnd(event.offsetX);
              })
          )
          ForEach(this.visibleQuestion(), (q: Question) => {
            this.bottomBar(q)
          }, (q: Question) => q.qid + '_bar_' + this.index + '_' + this.dark + '_' + this.answerTick)
        }
      }
      .width('100%')
      .height('100%')

      if (this.sheetTab >= 0) {
        this.sheetOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.p().bg)
    .alignContent(Alignment.Top)
  }
}
