import { QType, Question, isSubjectiveType, qtypeLabel } from '../data/Models';
import { Db } from '../data/Db';
import { AppEnv } from '../data/AppEnv';
import { Settings } from '../data/Settings';
import {
  EXAM_RESULT, EXAM_REVIEW, EXAM_RUNNING, ExamCounts, ExamRequest, formatClock, formatScore
} from '../data/ExamCore';
import {
  RES_CORRECT, RES_HALF, RES_LEAK, RES_WRONG, formatPoints, gradeChoice, gradeFill, optionLettersOf,
  optionTextsOf, resultScore, shuffledQuestions
} from '../data/PracticeCore';
import { RichBlocks } from '../render/RichText';
import { Palette, palette } from './Theme';
import { Motion, MotionPress } from './Motion';

const SWIPE_DISTANCE_VP: number = 48;

class AnswerCell {
  idx: number = 0;
  label: string = '';
  bg: string = '';
  fg: string = '';
  border: string = '';
  current: boolean = false;
  pendingSubj: boolean = false;
}

@Component
export struct ExamView {
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  request: ExamRequest | null = null;
  @Link sheetOpen: boolean;
  @Link dialog: number;
  @Link phase: number;
  onBack: () => void = () => {};
  onDataChanged: () => void = () => {};

  @State displayTitle: string = '模拟考试';
  @State bankName: string = '';
  @State assetRoot: string = '';
  @State questions: Question[] = [];
  @State index: number = 0;
  @State remainingSec: number = 0;
  @State elapsedSec: number = 0;
  @State timedOut: boolean = false;
  @State selected: string[] = [];
  @State fillInputs: string[] = [];
  @State resultTick: number = 0;
  @State liveScore: number = 0;
  @State scratchOpen: boolean = false;
  @State strokeCount: number = 0;
  @State qNavForward: boolean = true;

  private req: ExamRequest | null = null;
  private durationMin: number = 0;
  private bankId: number = 0;
  private selectedMap: Map<string, string[]> = new Map();
  private fillMap: Map<string, string[]> = new Map();
  private results: Map<string, string> = new Map();
  private timerId: number = -1;
  private scroller: Scroller = new Scroller();
  private strokes: number[][][] = [];
  private curStroke: number[][] | null = null;
  private lastInputTouchAt: number = 0;
  private canvasW: number = 340;
  private canvasH: number = 240;
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private scratchCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);

  aboutToAppear(): void {
    this.phase = EXAM_RUNNING;
    this.dialog = 0;
    this.sheetOpen = false;
    if (this.request !== null) {
      this.initRequest(this.request);
    }
  }

  aboutToDisappear(): void {
    this.stopTimer();
  }

  private p(): Palette {
    return palette(this.dark, this.colorTheme);
  }

  private loadQuestions(req: ExamRequest): Question[] {
    try {
      let src: Question[] = req.chapterId > 0 ? Db.questionsOfChapter(req.bankId, req.chapterId) :
        Db.allQuestions(req.bankId);
      let ordered: Question[] = req.shuffle ? shuffledQuestions(src) : src;
      if (req.count > 0 && req.count < ordered.length) {
        ordered = ordered.slice(0, req.count);
      }
      return ordered;
    } catch (e) {
      return [];
    }
  }

  private initRequest(req: ExamRequest): void {
    this.req = req;
    this.bankId = req.bankId;
    this.durationMin = req.durationMin;
    let bankName = '题库';
    let assetRoot = '';
    try {
      const bank = Db.getBank(req.bankId);
      if (bank !== null) {
        bankName = bank.name;
        assetRoot = bank.assetDir.length > 0 ? (AppEnv.filesDir + '/banks/' + bank.assetDir) : '';
      }
    } catch (e) {
      // 忽略读取题库失败
    }
    this.bankName = bankName;
    this.assetRoot = assetRoot;
    this.displayTitle = req.title.length > 0 ? req.title : bankName;
    this.results = new Map();
    this.selectedMap = new Map();
    this.fillMap = new Map();
    this.remainingSec = req.durationMin * 60;
    this.elapsedSec = 0;
    this.timedOut = false;
    this.index = 0;
    this.resultTick = 0;
    this.liveScore = 0;
    this.selected = [];
    this.fillInputs = [];
    this.clearStrokes();
    this.scratchOpen = false;
    this.questions = this.loadQuestions(req);
    if (this.questions.length > 0) {
      this.loadCurrent();
    }
    this.startTimer();
  }

  private startTimer(): void {
    this.stopTimer();
    this.timerId = setInterval(() => {
      if (this.phase !== EXAM_RUNNING) {
        return;
      }
      this.elapsedSec++;
      if (this.durationMin > 0) {
        this.remainingSec--;
        if (this.remainingSec <= 0) {
          this.remainingSec = 0;
          this.submit(true);
        }
      }
    }, 1000);
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private currentQuestion(): Question | null {
    if (this.index < 0 || this.index >= this.questions.length) {
      return null;
    }
    return this.questions[this.index];
  }

  private visibleQuestion(): Question[] {
    const q = this.currentQuestion();
    return q === null ? [] : [q];
  }

  private loadCurrent(): void {
    const q = this.currentQuestion();
    if (q === null) {
      this.selected = [];
      this.fillInputs = [];
      return;
    }
    const s = this.selectedMap.get(q.qid);
    this.selected = s === undefined ? [] : s.slice();
    const f = this.fillMap.get(q.qid);
    const arr: string[] = f === undefined ? [] : f.slice();
    const blanks = q.type === QType.FILL ? Math.max(1, q.fillAnswers.length) : 0;
    while (arr.length < blanks) {
      arr.push('');
    }
    this.fillInputs = arr;
  }

  private clickOption(q: Question, letter: string): void {
    if (this.phase !== EXAM_RUNNING) {
      return;
    }
    const cur = this.selected.slice();
    let next: string[] = cur;
    if (q.type === QType.SINGLE || q.type === QType.JUDGE) {
      next = [letter];
    } else if (q.type === QType.MULTI) {
      const at = cur.indexOf(letter);
      if (at >= 0) {
        next = cur.slice(0, at).concat(cur.slice(at + 1));
      } else {
        next = cur.concat([letter]);
        next.sort();
      }
    } else {
      return;
    }
    if (next.length === 0) {
      this.selectedMap.delete(q.qid);
    } else {
      this.selectedMap.set(q.qid, next);
    }
    this.selected = next;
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
      if (!this.selected.includes(letters[i])) {
        return false;
      }
    }
    return true;
  }

  private toggleAllOptions(q: Question): void {
    if (this.phase !== EXAM_RUNNING || q.type !== QType.MULTI) {
      return;
    }
    const letters = optionLettersOf(q);
    const next: string[] = this.allOptionsSelected(q) ? [] : letters.slice().sort();
    if (next.length === 0) {
      this.selectedMap.delete(q.qid);
    } else {
      this.selectedMap.set(q.qid, next);
    }
    this.selected = next;
  }

  private dismissInputFocus(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (e) {
      // 忽略焦点清理失败
    }
  }

  private canSwipeQuestion(): boolean {
    return (this.phase === EXAM_RUNNING || this.phase === EXAM_REVIEW) &&
      this.questions.length > 1 && !this.sheetOpen && this.dialog === 0 && !this.scratchOpen;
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

  private fillValue(i: number): string {
    return i < this.fillInputs.length ? this.fillInputs[i] : '';
  }

  private updateFill(q: Question, i: number, text: string): void {
    if (this.phase !== EXAM_RUNNING) {
      return;
    }
    const blanks = Math.max(1, q.fillAnswers.length);
    const cur = this.fillInputs.slice();
    while (cur.length < blanks) {
      cur.push('');
    }
    while (cur.length <= i) {
      cur.push('');
    }
    cur[i] = text;
    this.fillInputs = cur;
    this.fillMap.set(q.qid, cur.slice());
  }

  private anyNonBlank(inputs: string[] | undefined): boolean {
    if (inputs === undefined) {
      return false;
    }
    for (let i = 0; i < inputs.length; i++) {
      if (inputs[i].trim().length > 0) {
        return true;
      }
    }
    return false;
  }

  private isObjectiveAnswered(q: Question): boolean {
    if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE) {
      const s = this.selectedMap.get(q.qid);
      return s !== undefined && s.length > 0;
    }
    if (q.type === QType.FILL) {
      return this.anyNonBlank(this.fillMap.get(q.qid));
    }
    return false;
  }

  private objectiveTotal(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      if (!isSubjectiveType(this.questions[i].type)) {
        n++;
      }
    }
    return n;
  }

  private subjectiveTotal(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      if (isSubjectiveType(this.questions[i].type)) {
        n++;
      }
    }
    return n;
  }

  private objectiveAnsweredCount(): number {
    let n = 0;
    for (let i = 0; i < this.questions.length; i++) {
      const q = this.questions[i];
      if (!isSubjectiveType(q.type) && this.isObjectiveAnswered(q)) {
        n++;
      }
    }
    return n;
  }

  private resultOf(q: Question): string {
    const r = this.results.get(q.qid);
    return r === undefined ? '' : r;
  }

  private maxScore(): number {
    let s = 0;
    for (let i = 0; i < this.questions.length; i++) {
      s += this.questions[i].points;
    }
    return s;
  }

  private calcScore(): number {
    let s = 0;
    for (let i = 0; i < this.questions.length; i++) {
      const q = this.questions[i];
      const r = this.results.get(q.qid);
      if (r !== undefined) {
        s += q.points * resultScore(r);
      }
    }
    return s;
  }

  private resultCounts(): ExamCounts {
    const c = new ExamCounts();
    for (let i = 0; i < this.questions.length; i++) {
      const q = this.questions[i];
      const r = this.resultOf(q);
      if (r === RES_CORRECT) {
        c.correct++;
      } else if (r === RES_HALF) {
        c.half++;
      } else if (r === RES_WRONG || r === RES_LEAK) {
        c.wrong++;
      } else if (isSubjectiveType(q.type)) {
        c.pending++;
      } else {
        c.unanswered++;
      }
    }
    return c;
  }

  private record(qid: string, result: string): void {
    try {
      Db.recordAttempt(this.bankId, qid, result, 'exam', Settings.autoRemoveWrong);
    } catch (e) {
      // 忽略统计写入失败
    }
  }

  private submit(auto: boolean): void {
    if (this.phase !== EXAM_RUNNING) {
      return;
    }
    this.stopTimer();
    this.timedOut = auto;
    for (let i = 0; i < this.questions.length; i++) {
      const q = this.questions[i];
      if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE) {
        const sel = this.selectedMap.get(q.qid);
        if (sel !== undefined && sel.length > 0) {
          const r = gradeChoice(q, sel);
          this.results.set(q.qid, r);
          this.record(q.qid, r);
        }
      } else if (q.type === QType.FILL) {
        const inputs = this.fillMap.get(q.qid);
        if (this.anyNonBlank(inputs) && inputs !== undefined) {
          const r = gradeFill(q, inputs);
          this.results.set(q.qid, r);
          this.record(q.qid, r);
        }
      }
    }
    this.resultTick++;
    this.liveScore = this.calcScore();
    this.dialog = 0;
    this.sheetOpen = false;
    this.phase = EXAM_RESULT;
    this.onDataChanged();
  }

  private selfEval(q: Question, result: string): void {
    if (this.phase === EXAM_RUNNING) {
      return;
    }
    if (!isSubjectiveType(q.type)) {
      return;
    }
    if (this.results.has(q.qid)) {
      return;
    }
    this.results.set(q.qid, result);
    this.record(q.qid, result);
    this.resultTick++;
    this.liveScore = this.calcScore();
    this.onDataChanged();
  }

  private restart(): void {
    if (this.req === null) {
      return;
    }
    this.results = new Map();
    this.selectedMap = new Map();
    this.fillMap = new Map();
    this.questions = this.loadQuestions(this.req);
    this.index = 0;
    this.remainingSec = this.durationMin * 60;
    this.elapsedSec = 0;
    this.timedOut = false;
    this.resultTick++;
    this.liveScore = 0;
    this.dialog = 0;
    this.sheetOpen = false;
    this.clearStrokes();
    this.scratchOpen = false;
    this.loadCurrent();
    this.phase = EXAM_RUNNING;
    this.startTimer();
    this.scrollTop();
  }

  private goTo(i: number): void {
    if (i < 0 || i >= this.questions.length || this.phase === EXAM_RESULT) {
      return;
    }
    this.qNavForward = i >= this.index;
    this.index = i;
    this.loadCurrent();
    this.clearStrokes();
    this.scratchOpen = false;
    this.scrollTop();
  }

  private next(): void {
    if (this.index < this.questions.length - 1) {
      this.goTo(this.index + 1);
    }
  }

  private prev(): void {
    if (this.index > 0) {
      this.goTo(this.index - 1);
    }
  }

  private scrollTop(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Top);
    }, 30);
  }

  private scoreRateText(): string {
    const max = this.maxScore();
    if (max <= 0) {
      return '0.0%';
    }
    return (this.liveScore / max * 100).toFixed(1) + '%';
  }

  private submitMessage(): string {
    const un = this.objectiveTotal() - this.objectiveAnsweredCount();
    const subj = this.subjectiveTotal();
    let s = '';
    if (un > 0) {
      s += '还有 ' + un + ' 道客观题未作答，交卷后按 0 分计且不能修改。\n';
    }
    if (subj > 0) {
      s += '其中 ' + subj + ' 道解答/计算题需要在交卷后对照参考答案逐题自评（对 / 半对 / 错），自评后才计入总分。\n';
    }
    s += '错题会自动收入错题本。';
    return s;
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

  // ---------- 选项样式 ----------

  private optionText(q: Question, i: number): string {
    const texts = optionTextsOf(q);
    return i < texts.length ? texts[i] : '';
  }

  private isSelected(letter: string): boolean {
    return this.selected.indexOf(letter) >= 0;
  }

  private isOptionCorrect(q: Question, letter: string): boolean {
    if (q.type === QType.JUDGE) {
      const c = q.judgeAnswer === true ? 'A' : 'B';
      return letter === c;
    }
    return q.answerLetters.indexOf(letter) >= 0;
  }

  private optBg(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.isSelected(letter);
    const correct = this.isOptionCorrect(q, letter);
    if (this.phase === EXAM_RUNNING) {
      return sel ? p.primaryContainer : p.surfaceAlt;
    }
    if (correct) {
      return p.primaryContainer;
    }
    if (sel) {
      return p.errorContainer;
    }
    return p.surfaceAlt;
  }

  private optBorder(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.isSelected(letter);
    const correct = this.isOptionCorrect(q, letter);
    if (this.phase === EXAM_RUNNING) {
      return sel ? p.primary : p.border;
    }
    if (correct) {
      return p.primary;
    }
    if (sel) {
      return p.error;
    }
    return p.border;
  }

  private optBorderW(q: Question, letter: string): number {
    const sel = this.isSelected(letter);
    if (this.phase === EXAM_RUNNING) {
      return sel ? 1.5 : 1;
    }
    return this.isOptionCorrect(q, letter) || sel ? 1.5 : 1;
  }

  private optBadgeBg(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.isSelected(letter);
    const correct = this.isOptionCorrect(q, letter);
    if (this.phase === EXAM_RUNNING) {
      return sel ? p.primary : p.chipBg;
    }
    if (correct) {
      return p.primary;
    }
    if (sel) {
      return p.error;
    }
    return p.chipBg;
  }

  private optBadgeFg(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.isSelected(letter);
    const correct = this.isOptionCorrect(q, letter);
    if (this.phase === EXAM_RUNNING) {
      return sel ? p.onPrimary : p.secondary;
    }
    if (correct) {
      return p.onPrimary;
    }
    if (sel) {
      return p.onError;
    }
    return p.secondary;
  }

  private optTrailing(q: Question, letter: string): string {
    const sel = this.isSelected(letter);
    const correct = this.isOptionCorrect(q, letter);
    if (this.phase === EXAM_RUNNING) {
      return sel ? '已选' : '';
    }
    if (correct && sel) {
      return '✓ 你的选择';
    }
    if (correct) {
      return '正确答案';
    }
    if (sel) {
      return '✗ 你的选择';
    }
    return '';
  }

  private optTrailingColor(q: Question, letter: string): string {
    const p = this.p();
    const sel = this.isSelected(letter);
    if (this.phase !== EXAM_RUNNING && sel && !this.isOptionCorrect(q, letter)) {
      return p.error;
    }
    return p.primary;
  }

  private fillIndices(q: Question): number[] {
    const blanks = Math.max(1, q.fillAnswers.length);
    const out: number[] = [];
    for (let i = 0; i < blanks; i++) {
      out.push(i);
    }
    return out;
  }

  private fillAltText(q: Question, i: number): string {
    if (i < 0 || i >= q.fillAnswers.length) {
      return '';
    }
    return q.fillAnswers[i].join(' / ');
  }

  private reviewTitle(q: Question): string {
    const r = this.resultOf(q);
    if (r === RES_CORRECT) {
      return '回答正确';
    }
    if (r === RES_LEAK) {
      return '回答错误 · 漏选';
    }
    if (r === RES_WRONG) {
      return '回答错误';
    }
    return '未作答';
  }

  private reviewBg(q: Question): string {
    const p = this.p();
    const r = this.resultOf(q);
    if (r === RES_CORRECT) {
      return p.primaryContainer;
    }
    if (r === RES_LEAK) {
      return p.tertiaryContainer;
    }
    if (r === RES_WRONG) {
      return p.errorContainer;
    }
    return p.surfaceAlt;
  }

  private reviewFg(q: Question): string {
    const p = this.p();
    const r = this.resultOf(q);
    if (r === RES_CORRECT) {
      return p.onPrimaryContainer;
    }
    if (r === RES_LEAK) {
      return p.onTertiaryContainer;
    }
    if (r === RES_WRONG) {
      return p.onErrorContainer;
    }
    return p.secondary;
  }

  private selfEvalLabel(q: Question): string {
    const r = this.resultOf(q);
    if (r === RES_CORRECT) {
      return '自评：对 · 得 ' + formatScore(q.points) + ' 分';
    }
    if (r === RES_HALF) {
      return '自评：半对 · 得 ' + formatScore(q.points * 0.5) + ' 分';
    }
    return '自评：错 · 得 0 分';
  }

  private selfEvalBg(q: Question): string {
    const p = this.p();
    const r = this.resultOf(q);
    if (r === RES_CORRECT) {
      return p.primaryContainer;
    }
    if (r === RES_HALF) {
      return p.tertiaryContainer;
    }
    return p.errorContainer;
  }

  private selfEvalFg(q: Question): string {
    const p = this.p();
    const r = this.resultOf(q);
    if (r === RES_CORRECT) {
      return p.onPrimaryContainer;
    }
    if (r === RES_HALF) {
      return p.onTertiaryContainer;
    }
    return p.onErrorContainer;
  }

  // ---------- 答题卡数据 ----------

  private answerSheetSig(): string {
    return this.phase + '_' + this.index + '_' + this.resultTick + '_' + this.questions.length;
  }

  private answerRows(): AnswerCell[][] {
    const p = this.p();
    const rows: AnswerCell[][] = [];
    let row: AnswerCell[] = [];
    for (let i = 0; i < this.questions.length; i++) {
      const q = this.questions[i];
      const res = this.resultOf(q);
      const answered = this.isObjectiveAnswered(q);
      const cur = i === this.index;
      const cell = new AnswerCell();
      cell.idx = i;
      cell.label = (i + 1).toString();
      cell.current = cur;
      if (this.phase === EXAM_RUNNING) {
        if (cur) {
          cell.bg = p.primaryContainer;
          cell.fg = p.onPrimaryContainer;
          cell.border = p.primary;
        } else if (answered) {
          cell.bg = p.secondaryContainer;
          cell.fg = p.onSecondaryContainer;
          cell.border = p.secondaryContainer;
        } else {
          cell.bg = p.surfaceAlt;
          cell.fg = p.secondary;
          cell.border = p.border;
        }
      } else {
        if (res === RES_CORRECT) {
          cell.bg = p.primaryContainer;
          cell.fg = p.onPrimaryContainer;
          cell.border = cur ? p.primary : p.primary;
        } else if (res === RES_HALF || res === RES_LEAK) {
          cell.bg = p.tertiaryContainer;
          cell.fg = p.onTertiaryContainer;
          cell.border = cur ? p.primary : p.tertiaryAccent;
        } else if (res === RES_WRONG) {
          cell.bg = p.errorContainer;
          cell.fg = p.onErrorContainer;
          cell.border = cur ? p.primary : p.error;
        } else if (isSubjectiveType(q.type)) {
          cell.bg = p.tertiaryContainer;
          cell.fg = p.onTertiaryContainer;
          cell.border = cur ? p.primary : p.tertiaryAccent;
          cell.pendingSubj = true;
        } else {
          cell.bg = p.surfaceAlt;
          cell.fg = p.secondary;
          cell.border = cur ? p.primary : p.border;
        }
      }
      row.push(cell);
      if (row.length === 5) {
        rows.push(row);
        row = [];
      }
    }
    if (row.length > 0) {
      rows.push(row);
    }
    return rows;
  }

  private padSlots(n: number): number[] {
    const out: number[] = [];
    for (let i = n; i < 5; i++) {
      out.push(i);
    }
    return out;
  }

  // ---------- UI ----------

  @Builder
  scratchSection() {
    Column({ space: 8 }) {
      Text(this.scratchOpen ? '收起草稿纸' : '✎ 展开草稿纸')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().primary)
        .padding({ left: 14, right: 14, top: 9, bottom: 9 })
        .border({ width: 1, color: this.p().border, radius: 10 })
        .borderRadius(10)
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
        .borderRadius(12)
        .padding({ bottom: 1 })
        .transition(Motion.reveal())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  optionsArea(q: Question) {
    Column({ space: 10 }) {
      if (q.type === QType.MULTI && this.phase === EXAM_RUNNING) {
        Row() {
          Text('已选 ' + this.selected.length + ' / ' + optionLettersOf(q).length)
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
        Row() {
          Text(letter)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.optBadgeFg(q, letter))
            .textAlign(TextAlign.Center)
            .width(28)
            .height(28)
            .backgroundColor(this.optBadgeBg(q, letter))
            .borderRadius(14)
          Column() {
            RichBlocks({
              source: this.optionText(q, i),
              fontSize: 16,
              color: this.p().text,
              assetDir: this.assetRoot,
              dark: this.dark
            })
          }
          .layoutWeight(1)
          .margin({ left: 12 })
          .alignItems(HorizontalAlign.Start)

          if (this.optTrailing(q, letter).length > 0) {
            Text(this.optTrailing(q, letter))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.optTrailingColor(q, letter))
              .margin({ left: 8, top: 4 })
              .maxLines(2)
          }
        }
        .width('100%')
        .padding({ left: 14, right: 12, top: 12, bottom: 12 })
        .backgroundColor(this.optBg(q, letter))
        .border({ width: this.optBorderW(q, letter), color: this.optBorder(q, letter), radius: 12 })
        .borderRadius(12)
        .alignItems(VerticalAlign.Top)
        .clickEffect(this.phase === EXAM_RUNNING ? MotionPress.middle : null)
        .onClick(() => {
          this.clickOption(q, letter);
        })
      }, (letter: string, i: number) => q.qid + '_opt_' + letter + '_' + this.index + '_' + this.phase + '_' +
        this.selected.join('') + '_' + this.resultTick + '_' + this.dark)

      if (this.phase === EXAM_REVIEW && this.resultOf(q).length === 0) {
        Text('未作答')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().secondary)
          .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  fillArea(q: Question) {
    Column({ space: 10 }) {
      ForEach(this.fillIndices(q), (i: number) => {
        Column({ space: 4 }) {
          Text(q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空') : '填写答案')
            .fontSize(12)
            .fontColor(this.p().secondary)
            .width('100%')
          TextInput({
            text: this.fillValue(i),
            placeholder: q.fillAnswers.length > 1 ? ('请输入第 ' + (i + 1) + ' 空') : '请输入答案'
          })
            .fontSize(16)
            .fontColor(this.p().text)
            .placeholderColor(this.p().tertiary)
            .backgroundColor(this.p().surfaceAlt)
            .border({ width: 1, color: this.p().border, radius: 12 })
            .borderRadius(12)
            .height(46)
            .padding({ left: 12, right: 12 })
            .enabled(this.phase === EXAM_RUNNING)
            .onChange((val: string) => {
              this.updateFill(q, i, val);
            })
            .onTouch((ev: TouchEvent) => {
              this.lastInputTouchAt = Date.now();
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (i: number) => q.qid + '_fill_' + i + '_' + this.index + '_' + this.phase + '_' + this.dark)

      if (this.phase === EXAM_RUNNING && q.fillAnswers.length > 1) {
        Text('共 ' + q.fillAnswers.length + ' 个空，每个空都答对才算正确。')
          .fontSize(12)
          .fontColor(this.p().secondary)
          .width('100%')
      }
      if (this.phase !== EXAM_RUNNING && this.resultOf(q) !== RES_CORRECT) {
        ForEach(this.fillIndices(q), (i: number) => {
          if (this.fillAltText(q, i).length > 0) {
            Text((q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空参考答案：') : '参考答案：') +
              this.fillAltText(q, i))
              .fontSize(14)
              .fontColor(this.p().primary)
              .width('100%')
          }
        }, (i: number) => q.qid + '_alt_' + i + '_' + this.resultTick + '_' + this.dark)
      }
    }
    .width('100%')
  }

  @Builder
  subjectiveArea(q: Question) {
    Column() {
      if (this.phase === EXAM_RUNNING) {
        Text(qtypeLabel(q.type) + '题：考试中不显示参考答案，可在草稿纸上列式演算。交卷后逐题对照参考答案自评「对 / 半对 / 错」，再计入总分。')
          .fontSize(14)
          .lineHeight(21)
          .fontColor(this.p().secondary)
          .width('100%')
          .padding(14)
          .backgroundColor(this.p().surfaceAlt)
          .border({ width: 1, color: this.p().border, radius: 12 })
          .borderRadius(12)
        Column() {
          this.scratchSection()
        }
        .width('100%')
        .margin({ top: 10 })
      } else {
        Column({ space: 8 }) {
          Text('参考答案')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .width('100%')
          Column() {
            RichBlocks({
              source: q.referenceAnswer,
              fontSize: 16,
              color: this.p().text,
              assetDir: this.assetRoot,
              dark: this.dark
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.p().surfaceAlt)
        .border({ width: 1, color: this.p().border, radius: 12 })
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)

        Column() {
          if (this.resultOf(q).length === 0) {
            Text('对照参考答案自评（计入总分与统计）')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.p().secondary)
              .width('100%')
            Row({ space: 8 }) {
              Text('对（得满分）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().onPrimaryContainer)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
                .padding({ top: 11, bottom: 11 })
                .backgroundColor(this.p().primaryContainer)
                .border({ width: 1, color: this.p().primary, radius: 10 })
                .borderRadius(10)
                .clickEffect(MotionPress.light)
                .onClick(() => {
                  this.selfEval(q, RES_CORRECT);
                })
              Text('半对（得一半）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().onTertiaryContainer)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
                .padding({ top: 11, bottom: 11 })
                .backgroundColor(this.p().tertiaryContainer)
                .border({ width: 1, color: this.p().tertiaryAccent, radius: 10 })
                .borderRadius(10)
                .clickEffect(MotionPress.light)
                .onClick(() => {
                  this.selfEval(q, RES_HALF);
                })
              Text('错（0 分）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().onErrorContainer)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
                .padding({ top: 11, bottom: 11 })
                .backgroundColor(this.p().errorContainer)
                .border({ width: 1, color: this.p().error, radius: 10 })
                .borderRadius(10)
                .clickEffect(MotionPress.light)
                .onClick(() => {
                  this.selfEval(q, RES_WRONG);
                })
            }
            .width('100%')
            .margin({ top: 8 })
            .alignItems(VerticalAlign.Center)
          } else {
            Text(this.selfEvalLabel(q))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.selfEvalFg(q))
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .backgroundColor(this.selfEvalBg(q))
              .borderRadius(12)
          }
        }
        .width('100%')
        .margin({ top: 14 })
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
  }

  @Builder
  reviewExtra(q: Question) {
    Column() {
      if (!isSubjectiveType(q.type)) {
        Column({ space: 4 }) {
          Text(this.reviewTitle(q))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.reviewFg(q))
            .width('100%')
          if (q.type === QType.SINGLE || q.type === QType.MULTI) {
            Text('正确答案：' + q.answerLetters.join(''))
              .fontSize(14)
              .fontColor(this.reviewFg(q))
              .width('100%')
          } else if (q.type === QType.JUDGE) {
            Text('正确答案：' + (q.judgeAnswer === true ? '对' : '错'))
              .fontSize(14)
              .fontColor(this.reviewFg(q))
              .width('100%')
          } else if (q.type === QType.FILL) {
            ForEach(this.fillIndices(q), (i: number) => {
              Text((q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空：') : '参考答案：') + this.fillAltText(q, i))
                .fontSize(14)
                .fontColor(this.reviewFg(q))
                .width('100%')
            }, (i: number) => q.qid + '_revalt_' + i + '_' + this.resultTick + '_' + this.dark)
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(this.reviewBg(q))
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)

        Row()
          .width('100%')
          .height(14)
      }
      if (q.explanation.length > 0) {
        Column({ space: 8 }) {
          Text('解析')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .width('100%')
          Column() {
            RichBlocks({
              source: q.explanation,
              fontSize: 16,
              color: this.p().text,
              assetDir: this.assetRoot,
              dark: this.dark
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.p().surfaceAlt)
        .border({ width: 1, color: this.p().border, radius: 12 })
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .margin({ top: 16 })
  }

  @Builder
  questionBody(q: Question) {
    Column() {
      Row({ space: 8 }) {
        Text(qtypeLabel(q.type) + '题')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().onPrimaryContainer)
          .backgroundColor(this.p().primaryContainer)
          .borderRadius(8)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
        Text(formatPoints(q.points) + ' 分')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().secondary)
          .backgroundColor(this.p().chipBg)
          .borderRadius(8)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
        if (q.chapterTitle.length > 0) {
          Text(q.chapterTitle)
            .fontSize(12)
            .fontColor(this.p().secondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column() {
        RichBlocks({
          source: q.stem,
          fontSize: 17,
          color: this.p().text,
          assetDir: this.assetRoot,
          dark: this.dark
        })
      }
      .width('100%')
      .margin({ top: 14 })
      .alignItems(HorizontalAlign.Start)

      Column() {
        if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE) {
          this.optionsArea(q)
        } else if (q.type === QType.FILL) {
          this.fillArea(q)
        } else {
          this.subjectiveArea(q)
        }
      }
      .width('100%')
      .margin({ top: 16 })

      if (this.phase === EXAM_REVIEW) {
        this.reviewExtra(q)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  answerSheet() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.p().scrim)
        .onClick(() => {
          this.sheetOpen = false;
        })
        .transition(Motion.dialogScrim())
      Column() {
        Row() {
          Text('答题卡')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.p().text)
          Blank()
          Text('关闭')
            .fontSize(14)
            .fontColor(this.p().primary)
            .padding({ left: 10, right: 4, top: 6, bottom: 6 })
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.sheetOpen = false;
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Scroll() {
          Column({ space: 6 }) {
            ForEach(this.answerRows(), (row: AnswerCell[], ri: number) => {
              Row({ space: 6 }) {
                ForEach(row, (cell: AnswerCell) => {
                  Text(cell.label)
                    .fontSize(13)
                    .fontWeight(cell.current ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(cell.fg)
                    .textAlign(TextAlign.Center)
                    .layoutWeight(1)
                    .height(38)
                    .backgroundColor(cell.bg)
                    .border({ width: cell.current ? 2 : 1, color: cell.border, radius: 8 })
                    .borderRadius(8)
                    .opacity(cell.pendingSubj ? 0.55 : 1)
                    .clickEffect(MotionPress.light)
                    .onClick(() => {
                      this.sheetOpen = false;
                      this.goTo(cell.idx);
                    })
                }, (cell: AnswerCell) => 'cell_' + cell.idx + '_' + cell.fg + '_' + cell.bg + '_' + cell.border +
                  '_' + (cell.current ? '1' : '0') + '_' + this.dark)
                ForEach(this.padSlots(row.length), (k: number) => {
                  Column()
                    .layoutWeight(1)
                    .height(38)
                }, (k: number) => 'pad_' + ri + '_' + k)
              }
              .width('100%')
            }, (row: AnswerCell[], ri: number) => 'row_' + ri + '_' + this.answerSheetSig() + '_' + this.dark + '_' + this.colorTheme)
          }
          .width('100%')
        }
        .constraintSize({ maxHeight: 330 })
        .width('100%')
        .margin({ top: 8 })
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)

        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.phase === EXAM_RUNNING) {
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().secondaryContainer).borderRadius(2).margin({ right: 4 })
              Text('已答').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().surfaceAlt)
                .border({ width: 1, color: this.p().border, radius: 2 }).borderRadius(2).margin({ right: 4 })
              Text('未答').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().primary).borderRadius(2).margin({ right: 4 })
              Text('当前').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
          } else {
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().primaryContainer).borderRadius(2).margin({ right: 4 })
              Text('对').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().tertiaryContainer).borderRadius(2).margin({ right: 4 })
              Text('半对/漏选').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().errorContainer).borderRadius(2).margin({ right: 4 })
              Text('错').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().surfaceAlt)
                .border({ width: 1, color: this.p().border, radius: 2 }).borderRadius(2).margin({ right: 4 })
              Text('未答').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
            Row() {
              Column().width(10).height(10).backgroundColor(this.p().tertiaryAccent).borderRadius(2).margin({ right: 4 })
              Text('待自评').fontSize(11).fontColor(this.p().secondary)
            }.margin({ right: 12, bottom: 4 })
          }
        }
        .width('100%')
        .margin({ top: 10 })

        if (this.phase === EXAM_RUNNING) {
          Text('交卷')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimaryContainer)
            .textAlign(TextAlign.Center)
            .width('100%')
            .height(44)
            .backgroundColor(this.p().primaryContainer)
            .borderRadius(10)
            .margin({ top: 10 })
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.sheetOpen = false;
              this.dialog = 2;
            })
        } else {
          Text('返回成绩')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().text)
            .textAlign(TextAlign.Center)
            .width('100%')
            .height(44)
            .backgroundColor(this.p().surfaceAlt)
            .border({ width: 1, color: this.p().border, radius: 10 })
            .borderRadius(10)
            .margin({ top: 10 })
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.sheetOpen = false;
              this.phase = EXAM_RESULT;
            })
        }
      }
      .width('88%')
      .constraintSize({ maxWidth: 480 })
      .padding(16)
      .backgroundColor(this.p().surface)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
      })
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  @Builder
  exitDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.p().scrim)
        .onClick(() => {
          this.dialog = 0;
        })
        .transition(Motion.dialogScrim())
      Column({ space: 10 }) {
        Text('退出本次考试？')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.p().text)
          .width('100%')
        Text('当前作答不会保存，也不会写入错题本与统计。')
          .fontSize(14)
          .lineHeight(21)
          .fontColor(this.p().secondary)
          .width('100%')
        Row({ space: 10 }) {
          Text('退出考试')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().error)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(this.p().errorContainer)
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.dialog = 0;
              this.onBack();
            })
          Text('继续答题')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimaryContainer)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(this.p().primaryContainer)
            .border({ width: 1, color: this.p().primary, radius: 10 })
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.dialog = 0;
            })
        }
        .width('100%')
        .margin({ top: 8 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(20)
      .backgroundColor(this.p().surface)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
      })
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  @Builder
  submitDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.p().scrim)
        .onClick(() => {
          this.dialog = 0;
        })
        .transition(Motion.dialogScrim())
      Column({ space: 10 }) {
        Text('确认交卷？')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.p().text)
          .width('100%')
        Text(this.submitMessage())
          .fontSize(14)
          .lineHeight(21)
          .fontColor(this.p().secondary)
          .width('100%')
        Row({ space: 10 }) {
          Text('再检查一下')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().text)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(this.p().surfaceAlt)
            .border({ width: 1, color: this.p().border, radius: 10 })
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.dialog = 0;
            })
          Text('交卷')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(this.p().primary)
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.submit(false);
            })
        }
        .width('100%')
        .margin({ top: 8 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(20)
      .backgroundColor(this.p().surface)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
      })
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  @Builder
  emptyView() {
    Column({ space: 16 }) {
      Text('这个范围里还没有题目')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().text)
      Text('返回题库')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.p().onPrimary)
        .textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24, top: 11, bottom: 11 })
        .backgroundColor(this.p().primary)
        .borderRadius(10)
        .clickEffect(MotionPress.light)
        .onClick(() => {
          this.onBack();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .transition(Motion.panelSwitch())
  }

  @Builder
  resultStatCell(count: number, label: string, color: string) {
    Column() {
      Text(count.toString())
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(11)
        .fontColor(this.p().secondary)
        .margin({ top: 3 })
        .maxLines(1)
        .textAlign(TextAlign.Center)
    }
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 2, right: 2 })
  }

  @Builder
  resultView() {
    Scroll() {
      Column() {
        Text('模拟考试成绩')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.p().text)
        Text(this.displayTitle)
          .fontSize(14)
          .fontColor(this.p().secondary)
          .margin({ top: 4 })
        if (this.timedOut) {
          Text('时间到，已自动交卷')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onErrorContainer)
            .backgroundColor(this.p().errorContainer)
            .borderRadius(10)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .margin({ top: 10 })
        }

        Column() {
          Row() {
            Text(formatScore(this.liveScore))
              .fontSize(40)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().primary)
            Text(' / ' + formatScore(this.maxScore()) + ' 分')
              .fontSize(16)
              .fontColor(this.p().secondary)
              .margin({ left: 2, bottom: 5 })
          }
          .alignItems(VerticalAlign.Bottom)

          Text('得分率 ' + this.scoreRateText() + ' · 用时 ' + formatClock(this.elapsedSec))
            .fontSize(13)
            .fontColor(this.p().secondary)
            .margin({ top: 4 })

          Row() {
            Column() {
              Text(this.resultCounts().correct.toString())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.p().primary)
              Text('正确').fontSize(11).fontColor(this.p().secondary).margin({ top: 3 }).maxLines(1)
            }
            .alignItems(HorizontalAlign.Center)
            .layoutWeight(1)
            Column() {
              Text(this.resultCounts().half.toString())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.p().tertiaryAccent)
              Text('半对').fontSize(11).fontColor(this.p().secondary).margin({ top: 3 }).maxLines(1)
            }
            .alignItems(HorizontalAlign.Center)
            .layoutWeight(1)
            Column() {
              Text(this.resultCounts().wrong.toString())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.p().error)
              Text('错误/漏选').fontSize(11).fontColor(this.p().secondary).margin({ top: 3 }).maxLines(1)
            }
            .alignItems(HorizontalAlign.Center)
            .layoutWeight(1)
            Column() {
              Text(this.resultCounts().unanswered.toString())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.p().secondary)
              Text('未作答').fontSize(11).fontColor(this.p().secondary).margin({ top: 3 }).maxLines(1)
            }
            .alignItems(HorizontalAlign.Center)
            .layoutWeight(1)
            Column() {
              Text(this.resultCounts().pending.toString())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.p().tertiaryAccent)
              Text('待自评').fontSize(11).fontColor(this.p().secondary).margin({ top: 3 }).maxLines(1)
            }
            .alignItems(HorizontalAlign.Center)
            .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 16 })
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 20, bottom: 20 })
        .margin({ top: 16 })
        .backgroundColor(this.p().surface)
        .border({ width: 1, color: this.p().divider, radius: 18 })
        .borderRadius(18)
        .alignItems(HorizontalAlign.Center)

        if (this.resultCounts().pending > 0) {
          Text('还有 ' + this.resultCounts().pending + ' 道解答/计算题待自评，当前得分未包含这些题的分数。进入「逐题回顾」对照参考答案自评「对 / 半对 / 错」后，总分与错题记录会自动更新。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.p().secondary)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 12 })
        }

        Text('已作答的题目已写入统计与错题本；未作答的题目按 0 分计，不写入错题本。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.p().secondary)
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 12 })

        Text(this.resultCounts().pending > 0 ? '逐题回顾并自评' : '查看逐题解析')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().onPrimary)
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(46)
          .backgroundColor(this.p().primary)
          .borderRadius(10)
          .margin({ top: 22 })
          .clickEffect(MotionPress.light)
          .onClick(() => {
            this.index = 0;
            this.loadCurrent();
            this.clearStrokes();
            this.scratchOpen = false;
            this.phase = EXAM_REVIEW;
            this.scrollTop();
          })

        Row({ space: 10 }) {
          Text('再来一次')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().text)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(44)
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().border, radius: 10 })
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.restart();
            })
          Text('返回题库')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().text)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(44)
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().border, radius: 10 })
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.onBack();
            })
        }
        .width('100%')
        .margin({ top: 10 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 18, bottom: 36 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .transition(Motion.panelSwitch())
  }

  @Builder
  examPane() {
    Column() {
      Row() {
        Text(this.phase === EXAM_RUNNING ? '← 退出' : '← 返回')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().primary)
          .padding({ left: 6, right: 8, top: 8, bottom: 8 })
          .clickEffect(MotionPress.light)
          .onClick(() => {
            if (this.phase === EXAM_RUNNING) {
              this.dialog = 1;
            } else if (this.phase === EXAM_REVIEW) {
              this.phase = EXAM_RESULT;
              this.sheetOpen = false;
            } else {
              this.onBack();
            }
          })
        Text(this.displayTitle)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 4, right: 6 })

        if (this.phase === EXAM_RUNNING) {
          if (this.durationMin > 0) {
            Text('剩余 ' + formatClock(this.remainingSec))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.remainingSec <= 60 ? this.p().onErrorContainer : this.p().text)
              .backgroundColor(this.remainingSec <= 60 ? this.p().errorContainer : this.p().chipBg)
              .borderRadius(10)
              .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          }
          Text('交卷')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimary)
            .backgroundColor(this.p().primary)
            .borderRadius(10)
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .margin({ left: 6 })
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.dialog = 2;
            })
        } else {
          Text('得分 ' + formatScore(this.liveScore) + ' / ' + formatScore(this.maxScore()))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimaryContainer)
            .backgroundColor(this.p().primaryContainer)
            .borderRadius(10)
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .margin({ left: 4 })
        }
      }
      .width('100%')
      .padding({ left: 8, right: 12, top: 8, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      Row() {
        Text((this.phase === EXAM_RUNNING ? '模拟考试' : '逐题回顾') + ' · 第 ' + (this.index + 1) + ' / ' +
          this.questions.length + ' 题')
          .fontSize(12)
          .fontColor(this.p().secondary)
          .maxLines(1)
        Blank()
        Text('答题卡')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().primary)
          .padding({ left: 12, right: 6, top: 5, bottom: 5 })
          .clickEffect(MotionPress.light)
          .onClick(() => {
            this.sheetOpen = true;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 10, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      Row()
        .width('100%')
        .height(1)
        .backgroundColor(this.p().divider)

      Stack() {
        Scroll(this.scroller) {
          Column() {
            ForEach(this.visibleQuestion(), (q: Question) => {
              Column() {
                this.questionBody(q)
              }
              .width('100%')
              .transition(Motion.questionSwitch(this.qNavForward))
            }, (q: Question) => q.qid + '_exam_' + this.index + '_' + this.phase + '_' + this.resultTick + '_' +
              this.selected.join('') + '_' + this.dark)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 20 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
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

      Row() {
        Text('上一题')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.index > 0 ? this.p().text : this.p().tertiary)
          .textAlign(TextAlign.Center)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.p().surfaceAlt)
          .border({ width: 1, color: this.p().border, radius: 10 })
          .borderRadius(10)
          .opacity(this.index > 0 ? 1 : 0.5)
          .clickEffect(this.index > 0 ? MotionPress.light : null)
          .onClick(() => {
            this.prev();
          })
        Blank()
        Text((this.index + 1) + ' / ' + this.questions.length)
          .fontSize(12)
          .fontColor(this.p().secondary)
        Blank()
        if (this.phase === EXAM_RUNNING) {
          if (this.index >= this.questions.length - 1) {
            Text('交卷')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.p().onPrimary)
              .textAlign(TextAlign.Center)
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .backgroundColor(this.p().primary)
              .borderRadius(10)
              .clickEffect(MotionPress.light)
              .onClick(() => {
                this.dialog = 2;
              })
          } else {
            Text('下一题')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.p().onPrimaryContainer)
              .textAlign(TextAlign.Center)
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .backgroundColor(this.p().primaryContainer)
              .borderRadius(10)
              .clickEffect(MotionPress.light)
              .onClick(() => {
                this.next();
              })
          }
        } else {
          if (this.index >= this.questions.length - 1) {
            Text('返回成绩')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.p().onPrimaryContainer)
              .textAlign(TextAlign.Center)
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor(this.p().primaryContainer)
              .borderRadius(10)
              .clickEffect(MotionPress.light)
              .onClick(() => {
                this.phase = EXAM_RESULT;
              })
          } else {
            Text('下一题')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.p().onPrimaryContainer)
              .textAlign(TextAlign.Center)
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .backgroundColor(this.p().primaryContainer)
              .borderRadius(10)
              .clickEffect(MotionPress.light)
              .onClick(() => {
                this.next();
              })
          }
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 12 })
      .backgroundColor(this.p().surface)
      .border({ width: { top: 1 }, color: this.p().divider })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .transition(Motion.panelSwitch())
  }

  build() {
    Stack() {
      Column() {
        if (this.questions.length === 0) {
          this.emptyView()
        } else if (this.phase === EXAM_RESULT) {
          this.resultView()
        } else {
          this.examPane()
        }
      }
      .width('100%')
      .height('100%')

      if (this.sheetOpen && this.questions.length > 0 && this.phase !== EXAM_RESULT) {
        this.answerSheet()
      }
      if (this.dialog === 1) {
        this.exitDialog()
      }
      if (this.dialog === 2) {
        this.submitDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.p().bg)
  }
}
