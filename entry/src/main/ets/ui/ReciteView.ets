import { QType, Question, qtypeLabel } from '../data/Models';
import { Db } from '../data/Db';
import { AppEnv } from '../data/AppEnv';
import { ReciteRequest, formatPoints, optionLettersOf, optionTextsOf } from '../data/PracticeCore';
import { RichBlocks, InlineRichText } from '../render/RichText';
import { Palette, palette } from './Theme';
import { Motion, MotionPress } from './Motion';

@Component
export struct ReciteView {
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  request: ReciteRequest | null = null;
  onBack: () => void = () => {};

  @State questions: Question[] = [];
  @State index: number = 0;
  @State title: string = '';
  @State bankName: string = '';
  @State assetRoot: string = '';
  @State favorites: string[] = [];
  @State qNavForward: boolean = true;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.load();
  }

  private p(): Palette {
    return palette(this.dark, this.colorTheme);
  }

  private load(): void {
    const req = this.request;
    if (req === null) {
      this.questions = [];
      return;
    }
    let qs: Question[] = [];
    try {
      const bank = Db.getBank(req.bankId);
      this.bankName = bank !== null ? bank.name : '题库';
      this.assetRoot = bank !== null && bank.assetDir.length > 0 ?
        (AppEnv.filesDir + '/banks/' + bank.assetDir) : '';
      this.title = req.title.length > 0 ? req.title : (req.chapterId > 0 ? '章节' : '全部题目');
      if (req.chapterId > 0) {
        qs = Db.questionsOfChapter(req.bankId, req.chapterId);
      } else {
        qs = Db.allQuestions(req.bankId);
      }
      const favs: string[] = [];
      Db.favoriteQids(req.bankId).forEach((x: string) => {
        favs.push(x);
      });
      this.favorites = favs;
    } catch (e) {
      qs = [];
      this.title = req.title.length > 0 ? req.title : '全部题目';
    }
    this.questions = qs;
    this.index = 0;
  }

  private current(): Question | null {
    if (this.index < 0 || this.index >= this.questions.length) {
      return null;
    }
    return this.questions[this.index];
  }

  private visibleQuestion(): Question[] {
    const q = this.current();
    return q === null ? [] : [q];
  }

  private scrollTop(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Top);
    }, 30);
  }

  private go(i: number): void {
    if (i < 0 || i >= this.questions.length) {
      return;
    }
    this.qNavForward = i >= this.index;
    this.index = i;
    this.scrollTop();
  }

  private isFav(qid: string): boolean {
    return this.favorites.includes(qid);
  }

  private toggleFav(qid: string): void {
    const req = this.request;
    if (req === null) {
      return;
    }
    try {
      Db.toggleFavorite(req.bankId, qid);
      const favs: string[] = [];
      Db.favoriteQids(req.bankId).forEach((x: string) => {
        favs.push(x);
      });
      this.favorites = favs;
    } catch (e) {
      // 忽略
    }
  }

  private isCorrectLetter(q: Question, letter: string): boolean {
    if (q.type === QType.JUDGE) {
      return letter === (q.judgeAnswer === true ? 'A' : 'B');
    }
    return q.answerLetters.includes(letter.substring(0, 1));
  }

  private correctAnswerText(q: Question): string {
    if (q.type === QType.JUDGE) {
      return '正确答案：' + (q.judgeAnswer === true ? '对' : '错');
    }
    return '正确答案：' + q.answerLetters.join('');
  }

  @Builder
  choiceAnswer(q: Question) {
    Column({ space: 10 }) {
      Column() {
        Text(this.correctAnswerText(q))
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.p().onPrimaryContainer)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.p().primaryContainer)
      .borderRadius(12)

      ForEach(optionLettersOf(q), (letter: string, i: number) => {
        Row() {
          Text(letter)
            .width(28)
            .height(28)
            .textAlign(TextAlign.Center)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isCorrectLetter(q, letter) ? this.p().onPrimary : this.p().secondary)
            .backgroundColor(this.isCorrectLetter(q, letter) ? this.p().primary : this.p().chipBg)
            .borderRadius(14)
          Column() {
            RichBlocks({
              source: i < optionTextsOf(q).length ? optionTextsOf(q)[i] : '',
              fontSize: 16,
              color: this.p().text,
              assetDir: this.assetRoot,
              dark: this.dark
            })
          }
          .layoutWeight(1)
          .margin({ left: 12 })
          if (this.isCorrectLetter(q, letter)) {
            Text('✓ 正确答案')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.p().primary)
              .margin({ left: 8, top: 4 })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .backgroundColor(this.isCorrectLetter(q, letter) ? this.p().primaryContainer : this.p().surfaceAlt)
        .border({
          width: this.isCorrectLetter(q, letter) ? 1.5 : 1,
          color: this.isCorrectLetter(q, letter) ? this.p().primary : this.p().border,
          radius: 12
        })
      }, (letter: string, i: number) => q.qid + '_ra_' + letter + '_' + i + '_' + this.dark)
    }
    .width('100%')
  }

  @Builder
  fillAnswer(q: Question) {
    Column({ space: 6 }) {
      ForEach(q.fillAnswers, (alts: string[], i: number) => {
        Row() {
          Text(q.fillAnswers.length > 1 ? ('第 ' + (i + 1) + ' 空：') : '参考答案：')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimaryContainer)
          Column() {
            InlineRichText({
              text: alts.join(' / '),
              fontSize: 16,
              color: this.p().onPrimaryContainer,
              assetDir: this.assetRoot,
              baseBold: false,
              codeColor: this.p().primary,
              codeBg: this.p().codeBg
            })
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (alts: string[], i: number) => q.qid + '_rf_' + i + '_' + this.dark + '_' + alts.join('|'))
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.p().primaryContainer)
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  subjectiveAnswer(q: Question) {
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
  }

  @Builder
  questionContent(q: Question) {
    Column({ space: 12 }) {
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

      RichBlocks({
        source: q.stem,
        fontSize: 17,
        color: this.p().text,
        assetDir: this.assetRoot,
        dark: this.dark
      })

      if (q.type === QType.SINGLE || q.type === QType.MULTI || q.type === QType.JUDGE) {
        this.choiceAnswer(q)
      } else if (q.type === QType.FILL) {
        this.fillAnswer(q)
      } else {
        this.subjectiveAnswer(q)
      }

      if (q.explanation.length > 0) {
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
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.p().primary)
          .padding({ left: 6, right: 6, top: 8, bottom: 8 })
          .clickEffect(MotionPress.light)
          .onClick(() => this.onBack())
        Column({ space: 1 }) {
          Text('背题模式 · ' + this.title)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.p().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (this.questions.length > 0) {
            Text('第 ' + (this.index + 1) + ' / ' + this.questions.length + ' 题')
              .fontSize(12)
              .fontColor(this.p().secondary)
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4 })

        if (this.current() !== null) {
          Text(this.isFav((this.current() as Question).qid) ? '★ 已收藏' : '☆ 收藏')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isFav((this.current() as Question).qid) ? this.p().tertiaryAccent : this.p().secondary)
            .padding({ left: 6, right: 8, top: 8, bottom: 8 })
            .clickEffect(MotionPress.light)
            .onClick(() => this.toggleFav((this.current() as Question).qid))
        }
      }
      .width('100%')
      .padding({ left: 6, right: 4, top: 2, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      if (this.questions.length > 0) {
        Progress({ value: this.index + 1, total: this.questions.length, type: ProgressType.Linear })
          .color(this.p().primary)
          .backgroundColor(this.p().chipBg)
          .height(3)
          .width('100%')
      }

      if (this.questions.length === 0) {
        Column({ space: 12 }) {
          Text('这里还没有题目')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().text)
          Text('返回题库')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().onPrimary)
            .padding({ left: 22, right: 22, top: 10, bottom: 10 })
            .backgroundColor(this.p().primary)
            .borderRadius(10)
            .clickEffect(MotionPress.light)
            .onClick(() => this.onBack())
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll(this.scroller) {
          Column() {
            ForEach(this.visibleQuestion(), (q: Question) => {
              Column() {
                this.questionContent(q)
              }
              .width('100%')
              .transition(Motion.questionSwitch(this.qNavForward))
            }, (q: Question) => q.qid + '_rbody_' + this.index + '_' + this.dark)
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 16, bottom: 28 })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)

        Row() {
          Text('上一题')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.index > 0 ? this.p().text : this.p().tertiary)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .border({ width: 1, color: this.p().border, radius: 10 })
            .clickEffect(this.index > 0 ? MotionPress.light : null)
            .onClick(() => this.go(this.index - 1))
          Blank()
          Text((this.index + 1) + ' / ' + this.questions.length)
            .fontSize(13)
            .fontColor(this.p().secondary)
          Blank()
          Text('下一题')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.index < this.questions.length - 1 ? this.p().onPrimaryContainer : this.p().tertiary)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .backgroundColor(this.index < this.questions.length - 1 ? this.p().primaryContainer : this.p().chipBg)
            .borderRadius(10)
            .clickEffect(this.index < this.questions.length - 1 ? MotionPress.light : null)
            .onClick(() => this.go(this.index + 1))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .backgroundColor(this.p().surface)
        .border({ width: { top: 1 }, color: this.p().divider })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.p().bg)
  }
}
