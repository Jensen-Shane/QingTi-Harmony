import { Question, QType, qtypeLabel } from '../data/Models';
import { Db } from '../data/Db';
import { RichBlocks, InlineRichText } from '../render/RichText';
import { palette, typeColors } from './Theme';
import { MotionPress } from './Motion';

class QuestionDataSource implements IDataSource {
  private data: Question[] = [];
  private listener: DataChangeListener | null = null;

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): Question {
    return this.data[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listener = listener;
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    if (this.listener === listener) {
      this.listener = null;
    }
  }

  setData(data: Question[]): void {
    this.data = data;
    this.notifyReload();
  }

  notifyReload(): void {
    if (this.listener !== null) {
      this.listener.onDataReloaded();
    }
  }
}

@Component
export struct QuestionPreviewView {
  @Prop @Watch('load') bankId: number = 0;
  @Prop @Watch('load') chapterId: number = 0;
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @Prop bankName: string = '';
  @Prop assetDir: string = '';
  onBack: () => void = () => {};
  @State questions: Question[] = [];
  @State headerTitle: string = '全部题目';
  private ds: QuestionDataSource = new QuestionDataSource();

  aboutToAppear(): void {
    this.load();
  }

  load(): void {
    let qs: Question[] = [];
    try {
      if (this.chapterId > 0) {
        qs = Db.questionsOfChapter(this.bankId, this.chapterId);
        this.headerTitle = qs.length > 0 ? qs[0].chapterTitle : '章节题目';
      } else {
        qs = Db.allQuestions(this.bankId);
        this.headerTitle = '全部题目';
      }
    } catch (e) {
      qs = [];
    }
    this.questions = qs;
    this.ds.setData(qs);
  }

  private countText(): string {
    return this.questions.length + ' 题 · 浏览模式（答案与解析直接显示）';
  }

  private questionKey(q: Question, idx: number): string {
    return q.qid + '_' + idx + '_' + this.dark + '_' + this.assetDir;
  }

  @Builder
  answerBody(q: Question) {
    if (q.type === QType.SINGLE || q.type === QType.MULTI) {
      Text(q.answerLetters.join('、'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(palette(this.dark, this.colorTheme).success)
        .width('100%')
    } else if (q.type === QType.JUDGE) {
      Text(q.judgeAnswer === true ? '对' : '错')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(palette(this.dark, this.colorTheme).success)
        .width('100%')
    } else if (q.type === QType.FILL) {
      Column({ space: 6 }) {
        ForEach(q.fillAnswers, (alts: string[], bi: number) => {
          Row() {
            Text('第 ' + (bi + 1) + ' 空：')
              .fontSize(14)
              .fontColor(palette(this.dark, this.colorTheme).secondary)
              .margin({ right: 4 })
            Column() {
              InlineRichText({
                text: alts.join(' / '),
                fontSize: 15,
                color: palette(this.dark, this.colorTheme).text,
                assetDir: this.assetDir,
                baseBold: false,
                codeColor: palette(this.dark, this.colorTheme).primary,
                codeBg: palette(this.dark, this.colorTheme).codeBg
              })
            }
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (alts: string[], bi: number) => q.qid + '_fill_' + bi + '_' + alts.join('|') + '_' + this.dark)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else {
      RichBlocks({
        source: q.referenceAnswer,
        fontSize: 15,
        color: palette(this.dark, this.colorTheme).text,
        assetDir: this.assetDir,
        dark: this.dark
      })
    }
  }

  @Builder
  questionCard(q: Question, idx: number) {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        Text((idx + 1).toString())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette(this.dark, this.colorTheme).secondary)
          .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
          .borderRadius(6)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        Text(qtypeLabel(q.type))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(typeColors(q.type, this.dark, this.colorTheme).fg)
          .backgroundColor(typeColors(q.type, this.dark, this.colorTheme).bg)
          .borderRadius(6)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        Text(q.points + ' 分')
          .fontSize(12)
          .fontColor(palette(this.dark, this.colorTheme).tertiary)
          .margin({ left: 2 })
        Blank()
        if (this.chapterId === 0 && q.chapterTitle.length > 0) {
          Text(q.chapterTitle)
            .fontSize(11)
            .fontColor(palette(this.dark, this.colorTheme).tertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '42%' })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      RichBlocks({
        source: q.stem,
        fontSize: 16,
        color: palette(this.dark, this.colorTheme).text,
        assetDir: this.assetDir,
        dark: this.dark
      })

      if (q.options.length > 0) {
        Column({ space: 8 }) {
          ForEach(q.optionLetters(), (letter: string, oi: number) => {
            Row() {
              Text(letter + '.')
                .width(24)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(palette(this.dark, this.colorTheme).onPrimaryContainer)
              Column() {
                InlineRichText({
                  text: q.options[oi],
                  fontSize: 15,
                  color: palette(this.dark, this.colorTheme).text,
                  assetDir: this.assetDir,
                  baseBold: false,
                  codeColor: palette(this.dark, this.colorTheme).primary,
                  codeBg: palette(this.dark, this.colorTheme).codeBg
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
            .borderRadius(10)
          }, (letter: string, oi: number) => q.qid + '_opt_' + letter + '_' + oi + '_' + this.dark + '_' + this.assetDir)
        }
        .width('100%')
      }

      Divider()
        .color(palette(this.dark, this.colorTheme).divider)
        .strokeWidth(1)

      Column({ space: 8 }) {
        Text('答案')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette(this.dark, this.colorTheme).onPrimaryContainer)
          .backgroundColor(palette(this.dark, this.colorTheme).primaryContainer)
          .borderRadius(6)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        this.answerBody(q)

        if (q.explanation.length > 0) {
          Divider()
            .color(palette(this.dark, this.colorTheme).divider)
            .strokeWidth(1)
            .margin({ top: 4 })
          Text('解析')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).secondary)
            .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
            .borderRadius(6)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          RichBlocks({
            source: q.explanation,
            fontSize: 15,
            color: palette(this.dark, this.colorTheme).text,
            assetDir: this.assetDir,
            dark: this.dark
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(palette(this.dark, this.colorTheme).surface)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Row() {
          Text('‹')
            .fontSize(26)
            .fontColor(palette(this.dark, this.colorTheme).primary)
            .margin({ right: 2 })
          Text('返回')
            .fontSize(16)
            .fontColor(palette(this.dark, this.colorTheme).primary)
        }
        .padding({ left: 10, right: 12, top: 8, bottom: 8 })
        .clickEffect(MotionPress.light)
        .onClick(() => this.onBack())

        Column() {
          Text(this.headerTitle)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.countText())
            .fontSize(11)
            .fontColor(palette(this.dark, this.colorTheme).secondary)
            .margin({ top: 1 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .padding({ left: 2, right: 12 })
      }
      .width('100%')
      .padding({ top: 4, bottom: 6 })

      if (this.questions.length === 0) {
        Column({ space: 8 }) {
          Text('没有可显示的题目')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.dark, this.colorTheme).text)
          Text('可以返回上一页，检查章节或重新导入题库。')
            .fontSize(13)
            .fontColor(palette(this.dark, this.colorTheme).secondary)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 12 }) {
          LazyForEach(this.ds, (q: Question, idx: number) => {
            ListItem() {
              this.questionCard(q, idx)
            }
          }, (q: Question, idx: number) => this.questionKey(q, idx))
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: 24 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }
}
