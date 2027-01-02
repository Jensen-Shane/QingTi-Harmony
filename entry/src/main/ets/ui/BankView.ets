import { BankSummary, ChapterSummary, accuracyOf, formatPercent } from '../data/Models';
import { Db } from '../data/Db';
import { decodeResume, resumeKey } from '../data/Resume';
import { PracticeMode, PracticeRequest, ReciteRequest } from '../data/PracticeCore';
import { ExamRequest } from '../data/ExamCore';
import { palette } from './Theme';
import { Motion, MotionPress } from './Motion';
import { clearImageCache } from '../render/ImageStore';

class ChapterResumeInfo {
  chapterId: number = 0;
  has: boolean = false;
  index: number = 0;
  total: number = 0;
}

class ExamScopeChoice {
  id: number = 0;
  title: string = '';
  count: number = 0;
}

@Component
export struct BankView {
  @Prop @Watch('reload') bankId: number = 0;
  @Prop @Watch('reload') tick: number = 0;
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  onBack: () => void = () => {};
  onPreview: (chapterId: number) => void = (chapterId: number) => {};
  onStartPractice: (req: PracticeRequest) => void = (req: PracticeRequest) => {};
  onStartRecite: (req: ReciteRequest) => void = (req: ReciteRequest) => {};
  onStartExam: (req: ExamRequest) => void = (req: ExamRequest) => {};
  onOpenSettings: () => void = () => {};
  onNotice: (title: string, msg: string) => void = (title: string, msg: string) => {};
  onDeleted: (name: string) => void = (name: string) => {};
  initialScrollY: number = 0;
  onScrollPos: (y: number) => void = (y: number) => {};
  private bankScroller: Scroller = new Scroller();
  private scrollReady: boolean = false;
  @State bank: BankSummary | null = null;
  @State chapters: ChapterSummary[] = [];
  @State resumeInfos: ChapterResumeInfo[] = [];
  @State showRandom: boolean = false;
  @State showDelete: boolean = false;
  @State examOpen: boolean = false;
  @State examScopeId: number = 0;
  @State examCountSel: number = 0;
  @State examShuffle: boolean = true;
  @State examDuration: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    try {
      this.bank = Db.getBank(this.bankId);
      this.chapters = Db.listChapters(this.bankId);
      const infos: ChapterResumeInfo[] = [];
      for (let i = 0; i < this.chapters.length; i++) {
        const ch = this.chapters[i];
        const info = new ChapterResumeInfo();
        info.chapterId = ch.id;
        try {
          const r = decodeResume(Db.getKv(resumeKey(this.bankId, ch.id)));
          if (r !== null && r.order.length > 0) {
            let idx = r.index;
            if (idx < 0) {
              idx = 0;
            }
            if (idx >= r.order.length) {
              idx = r.order.length - 1;
            }
            info.has = true;
            info.index = idx;
            info.total = r.order.length;
          }
        } catch (e) {
          // 忽略损坏的续答记录
        }
        infos.push(info);
      }
      this.resumeInfos = infos;
    } catch (e) {
      this.bank = null;
      this.chapters = [];
      this.resumeInfos = [];
    }
  }

  private restoreScroll(): void {
    const target = this.initialScrollY;
    setTimeout(() => {
      try {
        if (target > 0) {
          this.bankScroller.scrollTo({ xOffset: 0, yOffset: target, animation: false });
        }
        this.scrollReady = true;
        this.onScrollPos(this.bankScroller.currentOffset().yOffset);
      } catch (e) {
        this.scrollReady = true;
      }
    }, 0);
  }

  private reportScroll(): void {
    if (!this.scrollReady) {
      return;
    }
    try {
      this.onScrollPos(this.bankScroller.currentOffset().yOffset);
    } catch (e) {
      // 忽略滚动位置读取失败
    }
  }

  private resumeOf(ch: ChapterSummary): ChapterResumeInfo | null {
    for (let i = 0; i < this.resumeInfos.length; i++) {
      if (this.resumeInfos[i].chapterId === ch.id) {
        return this.resumeInfos[i];
      }
    }
    return null;
  }

  private hasResume(ch: ChapterSummary): boolean {
    const r = this.resumeOf(ch);
    return r !== null && r.has;
  }

  private resumeLabel(ch: ChapterSummary): string {
    const r = this.resumeOf(ch);
    if (r === null || !r.has) {
      return '继续上次';
    }
    return '继续上次 (' + (r.index + 1) + '/' + r.total + ')';
  }

  private bankName(): string {
    return this.bank !== null ? this.bank.name : '题库';
  }

  private bankSubtitle(): string {
    if (this.bank === null) {
      return '';
    }
    return this.bank.chapters + ' 章 · ' + this.bank.questions + ' 题 · 错题 ' + this.bank.wrongActive +
      ' · 收藏 ' + this.bank.favorites;
  }

  private hasProgress(): boolean {
    return this.bank !== null && this.bank.attempts > 0;
  }

  private bankAccPercent(): number {
    if (this.bank === null) {
      return 0;
    }
    const a = accuracyOf(this.bank.attempts, this.bank.corrects);
    return a === null ? 0 : a * 100;
  }

  private bankAccText(): string {
    if (this.bank === null) {
      return '';
    }
    return formatPercent(accuracyOf(this.bank.attempts, this.bank.corrects));
  }

  private chapterDesc(ch: ChapterSummary): string {
    if (ch.attempts > 0) {
      return ch.questions + ' 题 · 已作答 ' + ch.attempts + ' 次 · 正确率 ' +
        formatPercent(accuracyOf(ch.attempts, ch.corrects));
    }
    return ch.questions + ' 题 · 还没开始刷';
  }

  private chapterKey(ch: ChapterSummary): string {
    const r = this.resumeOf(ch);
    const rk = r !== null && r.has ? (r.index + '_' + r.total) : 'none';
    return ch.id + '_' + ch.title + '_' + ch.questions + '_' + ch.attempts + '_' + ch.corrects + '_' +
      rk + '_' + this.tick + '_' + this.dark;
  }

  private randomOptions(): number[] {
    const out: number[] = [];
    if (this.bank === null) {
      return out;
    }
    const base: number[] = [10, 20, 30, 50];
    for (let i = 0; i < base.length; i++) {
      if (base[i] < this.bank.questions) {
        out.push(base[i]);
      }
    }
    out.push(0);
    return out;
  }

  private onEntry(kind: string): void {
    if (this.bank === null) {
      return;
    }
    if (kind === 'random') {
      this.showRandom = true;
    } else if (kind === 'exam') {
      this.openExamDialog();
    } else if (kind === 'recite') {
      this.onStartRecite(new ReciteRequest(this.bankId, 0, '全部题目'));
    } else if (kind === 'wrong') {
      this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.WRONG, 0, '错题本', 0, false, false));
    } else if (kind === 'fav') {
      this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.FAVORITE, 0, '收藏夹', 0, false, false));
    }
  }

  private startRandom(n: number): void {
    if (this.bank === null) {
      return;
    }
    const cnt = n === 0 ? this.bank.questions : n;
    const label = n === 0 ? ('随机练习 · 全部 ' + cnt + ' 题') : ('随机练习 · ' + n + ' 题');
    this.showRandom = false;
    this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.RANDOM, 0, label, cnt, false, false));
  }

  @Builder
  entryCard(title: string, sub: string, enabled: boolean, kind: string) {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(enabled ? palette(this.dark, this.colorTheme).text : palette(this.dark, this.colorTheme).tertiary)
        .width('100%')
      Text(sub)
        .fontSize(12)
        .lineHeight(17)
        .fontColor(enabled ? palette(this.dark, this.colorTheme).secondary : palette(this.dark, this.colorTheme).tertiary)
        .width('100%')
    }
    .width('48%')
    .padding(14)
    .margin({ bottom: 10 })
    .backgroundColor(palette(this.dark, this.colorTheme).surface)
    .border({ width: 1, color: palette(this.dark, this.colorTheme).divider, radius: 14 })
    .borderRadius(14)
    .alignItems(HorizontalAlign.Start)
    .opacity(enabled ? 1 : 0.6)
    .clickEffect(enabled ? MotionPress.middle : null)
    .onClick(() => {
      if (enabled) {
        this.onEntry(kind);
      }
    })
  }

  @Builder
  actionChip(label: string, primary: boolean, action: () => void) {
    Text(label)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(primary ? palette(this.dark, this.colorTheme).onPrimaryContainer : palette(this.dark, this.colorTheme).text)
      .padding({ left: 13, right: 13, top: 8, bottom: 8 })
      .backgroundColor(primary ? palette(this.dark, this.colorTheme).primaryContainer : palette(this.dark, this.colorTheme).surfaceAlt)
      .border({
        width: primary ? 0 : 1,
        color: palette(this.dark, this.colorTheme).border,
        radius: 18
      })
      .borderRadius(18)
      .margin({ right: 8, bottom: 6 })
      .clickEffect(MotionPress.light)
      .onClick(() => action())
  }

  @Builder
  randomDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(palette(this.dark, this.colorTheme).scrim)
        .onClick(() => {
          this.showRandom = false;
        })
        .transition(Motion.dialogScrim())
      Column({ space: 10 }) {
        Text('随机抽题')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(palette(this.dark, this.colorTheme).text)
          .width('100%')
        if (this.bank !== null) {
          Text('从「' + this.bank.name + '」全部 ' + this.bank.questions + ' 题中随机抽取：')
            .fontSize(13)
            .lineHeight(19)
            .fontColor(palette(this.dark, this.colorTheme).secondary)
            .width('100%')
          ForEach(this.randomOptions(), (n: number) => {
            Text(n === 0 ? ('全部 ' + (this.bank !== null ? this.bank.questions : 0) + ' 题') : ('随机抽 ' + n + ' 题'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).text)
              .textAlign(TextAlign.Center)
              .width('100%')
              .height(42)
              .border({ width: 1, color: palette(this.dark, this.colorTheme).border, radius: 10 })
              .borderRadius(10)
              .clickEffect(MotionPress.light)
              .onClick(() => this.startRandom(n))
          }, (n: number) => 'rnd_' + n + '_' + this.dark + '_' + this.colorTheme)
        }
        Text('取消')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette(this.dark, this.colorTheme).primary)
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 9, bottom: 4 })
          .clickEffect(MotionPress.light)
          .onClick(() => {
            this.showRandom = false;
          })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(20)
      .backgroundColor(palette(this.dark, this.colorTheme).surface)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  // ---------- 模拟考试组卷 ----------

  private openExamDialog(): void {
    if (this.bank === null || this.bank.questions <= 0) {
      return;
    }
    this.examScopeId = 0;
    this.examCountSel = 0;
    this.examShuffle = true;
    this.examDuration = 0;
    this.examOpen = true;
  }

  private examScopes(): ExamScopeChoice[] {
    const out: ExamScopeChoice[] = [];
    if (this.bank === null) {
      return out;
    }
    const all = new ExamScopeChoice();
    all.id = 0;
    all.title = '全部章节';
    all.count = this.bank.questions;
    out.push(all);
    for (let i = 0; i < this.chapters.length; i++) {
      const ch = this.chapters[i];
      if (ch.questions > 0) {
        const c = new ExamScopeChoice();
        c.id = ch.id;
        c.title = ch.title;
        c.count = ch.questions;
        out.push(c);
      }
    }
    return out;
  }

  private examScopeTitle(): string {
    const list = this.examScopes();
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.examScopeId) {
        return list[i].title;
      }
    }
    return '全部章节';
  }

  private examScopeTotal(): number {
    const list = this.examScopes();
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.examScopeId) {
        return list[i].count;
      }
    }
    return 0;
  }

  private examCountOptions(): number[] {
    const total = this.examScopeTotal();
    const out: number[] = [];
    const base: number[] = [10, 20, 30, 50];
    for (let i = 0; i < base.length; i++) {
      if (base[i] < total) {
        out.push(base[i]);
      }
    }
    out.push(0);
    return out;
  }

  private examDurationOptions(): number[] {
    return [0, 15, 30, 45, 60, 90];
  }

  private effectiveExamCount(): number {
    const total = this.examScopeTotal();
    if (this.examCountSel === 0 || this.examCountSel >= total) {
      return 0;
    }
    return this.examCountSel;
  }

  private examSummary(): string {
    if (this.bank === null) {
      return '';
    }
    const total = this.examScopeTotal();
    const eff = this.effectiveExamCount();
    const n = eff === 0 ? total : eff;
    const scope = '「' + this.examScopeTitle() + '」';
    const order = this.examShuffle ? '题目乱序，抽中后按乱序作答' : '按题库原顺序出题';
    const time = this.examDuration > 0 ? ('限时 ' + this.examDuration + ' 分钟，到点自动交卷') : '不限时';
    return '将从' + scope + '共 ' + total + ' 题中抽取 ' + n + ' 题（' + order + '，' + time +
      '）。客观题交卷自动判分（多选漏选、错选均不得分）；解答/计算题交卷后对照参考答案逐题自评（对 / 半对 / 错），再计入总分。';
  }

  private startExam(): void {
    if (this.bank === null) {
      return;
    }
    const req = new ExamRequest(this.bankId, this.examScopeId, this.examScopeTitle(), this.effectiveExamCount(),
      this.examShuffle, this.examDuration);
    this.examOpen = false;
    this.onStartExam(req);
  }

  @Builder
  examChip(label: string, selected: boolean, action: () => void) {
    Text(label)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(selected ? palette(this.dark, this.colorTheme).onPrimaryContainer : palette(this.dark, this.colorTheme).text)
      .textAlign(TextAlign.Center)
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor(selected ? palette(this.dark, this.colorTheme).primaryContainer : palette(this.dark, this.colorTheme).surfaceAlt)
      .border({
        width: 1,
        color: selected ? palette(this.dark, this.colorTheme).primary : palette(this.dark, this.colorTheme).border,
        radius: 18
      })
      .borderRadius(18)
      .margin({ right: 8, bottom: 8 })
      .clickEffect(MotionPress.light)
      .onClick(() => action())
  }

  private confirmDelete(): void {
    const name = this.bankName();
    try {
      const ok = Db.deleteBank(this.bankId);
      this.showDelete = false;
      if (ok) {
        clearImageCache();
        this.onDeleted(name);
      } else {
        this.onNotice('删除失败', '题库不存在或已经被删除');
      }
    } catch (e) {
      const err = e as Error;
      this.showDelete = false;
      this.onNotice('删除失败', err.message.length > 0 ? err.message : '无法删除题库');
    }
  }

  @Builder
  deleteDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(palette(this.dark, this.colorTheme).scrim)
        .onClick(() => {
          this.showDelete = false;
        })
        .transition(Motion.dialogScrim())
      Column({ space: 12 }) {
        Text('删除题库')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(palette(this.dark, this.colorTheme).text)
          .width('100%')
        Text('将删除「' + this.bankName() + '」的全部题目、图片、错题、收藏、作答记录与续答进度，删除后无法恢复。')
          .fontSize(14)
          .lineHeight(21)
          .fontColor(palette(this.dark, this.colorTheme).secondary)
          .width('100%')
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).text)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
            .border({ width: 1, color: palette(this.dark, this.colorTheme).border, radius: 10 })
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.showDelete = false;
            })
          Text('确认删除')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).error)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(palette(this.dark, this.colorTheme).errorContainer)
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.confirmDelete();
            })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(20)
      .backgroundColor(palette(this.dark, this.colorTheme).surface)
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
  examDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(palette(this.dark, this.colorTheme).scrim)
        .onClick(() => {
          this.examOpen = false;
        })
        .transition(Motion.dialogScrim())
      Column() {
        Text('模拟考试')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(palette(this.dark, this.colorTheme).text)
          .width('100%')
        Text('题库：' + this.bankName())
          .fontSize(12)
          .fontColor(palette(this.dark, this.colorTheme).secondary)
          .width('100%')
          .margin({ top: 3 })

        Scroll() {
          Column() {
            Text('考试范围')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).secondary)
              .width('100%')
              .margin({ top: 14 })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.examScopes(), (c: ExamScopeChoice) => {
                this.examChip(c.title + '（' + c.count + ' 题）', this.examScopeId === c.id, () => {
                  this.examScopeId = c.id;
                  this.examCountSel = 0;
                })
              }, (c: ExamScopeChoice) => 'scope_' + c.id + '_' + c.count + '_' + this.examScopeId + '_' + this.dark + '_' + this.colorTheme)
            }
            .width('100%')
            .margin({ top: 8 })

            Text('题量')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).secondary)
              .width('100%')
              .margin({ top: 6 })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.examCountOptions(), (n: number) => {
                this.examChip(n === 0 ? ('全部 ' + this.examScopeTotal() + ' 题') : (n + ' 题'),
                  this.examCountSel === n, () => {
                    this.examCountSel = n;
                  })
              }, (n: number) => 'cnt_' + n + '_' + this.examCountSel + '_' + this.examScopeTotal() + '_' + this.dark + '_' + this.colorTheme)
            }
            .width('100%')
            .margin({ top: 8 })

            Row() {
              Column() {
                Text('题目乱序')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(palette(this.dark, this.colorTheme).text)
                  .width('100%')
                Text('打乱题目顺序后再按题量抽题；关闭则按题库原顺序抽取')
                  .fontSize(12)
                  .lineHeight(17)
                  .fontColor(palette(this.dark, this.colorTheme).secondary)
                  .width('100%')
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.examShuffle })
                .selectedColor(palette(this.dark, this.colorTheme).primary)
                .margin({ left: 10 })
                .onChange((isOn: boolean) => {
                  this.examShuffle = isOn;
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .margin({ top: 10 })

            Text('限时')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).secondary)
              .width('100%')
              .margin({ top: 12 })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.examDurationOptions(), (m: number) => {
                this.examChip(m === 0 ? '不限时' : (m + ' 分钟'), this.examDuration === m, () => {
                  this.examDuration = m;
                })
              }, (m: number) => 'dur_' + m + '_' + this.examDuration + '_' + this.dark + '_' + this.colorTheme)
            }
            .width('100%')
            .margin({ top: 8 })

            Text(this.examSummary())
              .fontSize(12)
              .lineHeight(18)
              .fontColor(palette(this.dark, this.colorTheme).secondary)
              .width('100%')
              .padding(12)
              .margin({ top: 4 })
              .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
              .borderRadius(10)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .constraintSize({ maxHeight: 520 })
        .width('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)

        Row({ space: 10 }) {
          Text('取消')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).text)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
            .border({ width: 1, color: palette(this.dark, this.colorTheme).border, radius: 10 })
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.examOpen = false;
            })
          Text('开始考试')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).onPrimary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(palette(this.dark, this.colorTheme).primary)
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => {
              this.startExam();
            })
        }
        .width('100%')
        .margin({ top: 12 })
      }
      .width('90%')
      .constraintSize({ maxWidth: 520 })
      .padding(20)
      .backgroundColor(palette(this.dark, this.colorTheme).surface)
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

  build() {
    Stack() {
      Column() {
        Row() {
          Row() {
            Text('‹')
              .fontSize(26)
              .fontColor(palette(this.dark, this.colorTheme).primary)
              .margin({ right: 2 })
            Text('题库')
              .fontSize(16)
              .fontColor(palette(this.dark, this.colorTheme).primary)
          }
          .padding({ left: 10, right: 12, top: 8, bottom: 8 })
          .clickEffect(MotionPress.light)
          .onClick(() => this.onBack())

          Blank()
          Row({ space: 2 }) {
            if (this.bank !== null) {
              Text('删除')
                .fontSize(14)
                .fontColor(palette(this.dark, this.colorTheme).error)
                .padding({ left: 8, right: 8, top: 8, bottom: 8 })
                .clickEffect(MotionPress.light)
                .onClick(() => {
                  this.showDelete = true;
                })
            }
            Text('设置')
              .fontSize(14)
              .fontColor(palette(this.dark, this.colorTheme).primary)
              .padding({ left: 8, right: 12, top: 8, bottom: 8 })
              .clickEffect(MotionPress.light)
              .onClick(() => this.onOpenSettings())
          }
        }
        .width('100%')
        .padding({ left: 6, right: 4, top: 4, bottom: 2 })

        Scroll(this.bankScroller) {
          Column({ space: 12 }) {
            Column({ space: 4 }) {
              Text(this.bankName())
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor(palette(this.dark, this.colorTheme).text)
                .width('100%')
              Text(this.bankSubtitle())
                .fontSize(13)
                .fontColor(palette(this.dark, this.colorTheme).secondary)
                .width('100%')
                .margin({ top: 4 })
              if (this.hasProgress()) {
                Row({ space: 10 }) {
                  Progress({ value: this.bankAccPercent(), total: 100, type: ProgressType.Linear })
                    .color(palette(this.dark, this.colorTheme).primary)
                    .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
                    .height(6)
                    .layoutWeight(1)
                  Text('正确率 ' + this.bankAccText())
                    .fontSize(12)
                    .fontColor(palette(this.dark, this.colorTheme).primary)
                }
                .width('100%')
                .margin({ top: 8 })
              } else {
                Text('先浏览题目熟悉内容，或从下方进入练习、错题本与背题模式。')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(palette(this.dark, this.colorTheme).tertiary)
                  .width('100%')
                  .margin({ top: 6 })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(palette(this.dark, this.colorTheme).surface)
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)

            Text('浏览全部题目')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).onPrimaryContainer)
              .textAlign(TextAlign.Center)
              .width('100%')
              .height(46)
              .backgroundColor(palette(this.dark, this.colorTheme).primaryContainer)
              .borderRadius(12)
              .clickEffect(MotionPress.light)
              .onClick(() => this.onPreview(0))

            Text('练习模式')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).text)
              .width('100%')
              .padding({ left: 4, top: 4 })

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
              this.entryCard('随机抽题', '从全部 ' + (this.bank !== null ? this.bank.questions : 0) + ' 题中抽取',
                this.bank !== null && this.bank.questions > 0, 'random')
              this.entryCard('模拟考试', '组卷 · 限时 · 自动判分',
                this.bank !== null && this.bank.questions > 0, 'exam')
              this.entryCard('背题模式', '答案直接看 · 不计统计',
                this.bank !== null && this.bank.questions > 0, 'recite')
              this.entryCard('错题本', '当前 ' + (this.bank !== null ? this.bank.wrongActive : 0) + ' 道错题',
                this.bank !== null && this.bank.wrongActive > 0, 'wrong')
              this.entryCard('收藏夹', '已收藏 ' + (this.bank !== null ? this.bank.favorites : 0) + ' 道',
                this.bank !== null && this.bank.favorites > 0, 'fav')
            }
            .width('100%')

            Row() {
              Text('章节')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(palette(this.dark, this.colorTheme).text)
              Blank()
              Text(this.chapters.length + ' 章')
                .fontSize(12)
                .fontColor(palette(this.dark, this.colorTheme).tertiary)
            }
            .width('100%')
            .padding({ left: 4, right: 4, top: 2 })

            if (this.chapters.length === 0) {
              Text('这个题库没有题目。')
                .fontSize(13)
                .fontColor(palette(this.dark, this.colorTheme).tertiary)
                .width('100%')
                .padding(16)
                .backgroundColor(palette(this.dark, this.colorTheme).surface)
                .borderRadius(14)
            } else {
              ForEach(this.chapters, (ch: ChapterSummary, idx: number) => {
                Column({ space: 8 }) {
                  Row() {
                    Column({ space: 4 }) {
                      Text(ch.title)
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(palette(this.dark, this.colorTheme).text)
                        .width('100%')
                      Text(this.chapterDesc(ch))
                        .fontSize(12)
                        .fontColor(palette(this.dark, this.colorTheme).secondary)
                        .width('100%')
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (ch.questions > 0) {
                      Text('查看题目')
                        .fontSize(12)
                        .fontColor(palette(this.dark, this.colorTheme).primary)
                        .padding({ left: 8, right: 2, top: 4, bottom: 4 })
                        .clickEffect(MotionPress.light)
                        .onClick(() => this.onPreview(ch.id))
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)

                  if (ch.questions === 0) {
                    Text('本章暂无题目')
                      .fontSize(12)
                      .fontColor(palette(this.dark, this.colorTheme).tertiary)
                      .width('100%')
                  } else {
                    Flex({ wrap: FlexWrap.Wrap }) {
                      if (this.hasResume(ch)) {
                        this.actionChip(this.resumeLabel(ch), true, () => {
                          this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.CHAPTER, ch.id, ch.title, 0, true, false));
                        })
                        this.actionChip('重新顺序', false, () => {
                          this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.CHAPTER, ch.id, ch.title, 0, false, false));
                        })
                        this.actionChip('乱序', false, () => {
                          this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.CHAPTER, ch.id, ch.title, 0, false, true));
                        })
                        this.actionChip('背题', false, () => {
                          this.onStartRecite(new ReciteRequest(this.bankId, ch.id, ch.title));
                        })
                      } else {
                        this.actionChip('顺序练习', true, () => {
                          this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.CHAPTER, ch.id, ch.title, 0, false, false));
                        })
                        this.actionChip('乱序练习', false, () => {
                          this.onStartPractice(new PracticeRequest(this.bankId, PracticeMode.CHAPTER, ch.id, ch.title, 0, false, true));
                        })
                        this.actionChip('背题', false, () => {
                          this.onStartRecite(new ReciteRequest(this.bankId, ch.id, ch.title));
                        })
                      }
                    }
                    .width('100%')
                    .padding({ top: 2 })
                  }
                }
                .width('100%')
                .padding(14)
                .backgroundColor(palette(this.dark, this.colorTheme).surface)
                .borderRadius(14)
                .alignItems(HorizontalAlign.Start)
              }, (ch: ChapterSummary, idx: number) => this.chapterKey(ch))
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 28 })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .onAppear(() => {
          this.restoreScroll();
        })
        .onDidScroll((xOffset: number, yOffset: number) => {
          this.reportScroll();
        })
      }
      .width('100%')
      .height('100%')

      if (this.showRandom) {
        this.randomDialog()
      }
      if (this.examOpen) {
        this.examDialog()
      }
      if (this.showDelete) {
        this.deleteDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(palette(this.dark, this.colorTheme).bg)
  }
}
