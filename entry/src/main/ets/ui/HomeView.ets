import { BankSummary, accuracyOf, formatPercent } from '../data/Models';
import { Db } from '../data/Db';
import { palette } from './Theme';
import { MotionPress } from './Motion';

@Component
export struct HomeView {
  @Prop @Watch('reload') tick: number = 0;
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  onOpenBank: (id: number) => void = (id: number) => {};
  onImport: () => void = () => {};
  onNotice: (title: string, msg: string) => void = (title: string, msg: string) => {};
  @State banks: BankSummary[] = [];

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    try {
      this.banks = Db.listBanks();
    } catch (e) {
      this.banks = [];
    }
  }

  private acc(b: BankSummary): number | null {
    return accuracyOf(b.attempts, b.corrects);
  }

  private accPercent(b: BankSummary): number {
    const a = accuracyOf(b.attempts, b.corrects);
    return a === null ? 0 : a * 100;
  }

  private accText(b: BankSummary): string {
    return formatPercent(accuracyOf(b.attempts, b.corrects));
  }

  private bankKey(b: BankSummary, idx: number): string {
    return b.id + '_' + b.name + '_' + b.questions + '_' + b.chapters + '_' + b.wrongActive + '_' +
      b.favorites + '_' + b.attempts + '_' + b.corrects + '_' + this.dark;
  }

  build() {
    Column() {
      Row() {
        Image($r('app.media.app_icon'))
          .width(38)
          .height(38)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
        Column() {
          Text('轻题')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(palette(this.dark, this.colorTheme).text)
          Text('本地题库 · 离线刷题')
            .fontSize(12)
            .fontColor(palette(this.dark, this.colorTheme).secondary)
            .margin({ top: 1 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 10 })
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 8, top: 10, bottom: 6 })

      Scroll() {
        Column({ space: 14 }) {
          // 导入卡片
          Column({ space: 8 }) {
            Row() {
              Column() {
                Text('导入题库')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(palette(this.dark, this.colorTheme).text)
                Text('支持 .zip（.md + images/）或单个 .md；先校验再预览，不会直接改数据。')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(palette(this.dark, this.colorTheme).secondary)
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')

            Text('＋ 导入题库文件')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(palette(this.dark, this.colorTheme).onPrimary)
              .textAlign(TextAlign.Center)
              .width('100%')
              .height(46)
              .backgroundColor(palette(this.dark, this.colorTheme).primary)
              .borderRadius(12)
              .clickEffect(MotionPress.light)
              .onClick(() => this.onImport())
          }
          .width('100%')
          .padding(16)
          .backgroundColor(palette(this.dark, this.colorTheme).surface)
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          if (this.banks.length === 0) {
            Column({ space: 8 }) {
              Text('还没有题库')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(palette(this.dark, this.colorTheme).text)
              Text('点上面的按钮导入 .zip 或 .md。\n题库格式与 Android 版「轻题」完全一致，可以直接用现成的题库包；单个 .md 不能携带图片。')
                .fontSize(13)
                .lineHeight(20)
                .fontColor(palette(this.dark, this.colorTheme).secondary)
            }
            .width('100%')
            .padding(18)
            .backgroundColor(palette(this.dark, this.colorTheme).surface)
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          } else {
            Row() {
              Text('我的题库')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(palette(this.dark, this.colorTheme).text)
              Blank()
              Text(this.banks.length + ' 个')
                .fontSize(12)
                .fontColor(palette(this.dark, this.colorTheme).tertiary)
            }
            .width('100%')
            .padding({ left: 4, right: 4, top: 2 })

            ForEach(this.banks, (b: BankSummary, idx: number) => {
              Column({ space: 6 }) {
                Row() {
                  Text(b.name)
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(palette(this.dark, this.colorTheme).text)
                    .layoutWeight(1)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('›')
                    .fontSize(24)
                    .fontColor(palette(this.dark, this.colorTheme).tertiary)
                    .margin({ left: 8 })
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)

                Text(b.chapters + ' 章 · ' + b.questions + ' 题')
                  .fontSize(13)
                  .fontColor(palette(this.dark, this.colorTheme).secondary)
                  .width('100%')

                if (this.acc(b) !== null) {
                  Row({ space: 10 }) {
                    Progress({ value: this.accPercent(b), total: 100, type: ProgressType.Linear })
                      .color(palette(this.dark, this.colorTheme).primary)
                      .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
                      .height(6)
                      .layoutWeight(1)
                    Text('正确率 ' + this.accText(b))
                      .fontSize(12)
                      .fontColor(palette(this.dark, this.colorTheme).primary)
                  }
                  .width('100%')
                  .margin({ top: 2 })
                } else {
                  Text('还没开始刷')
                    .fontSize(12)
                    .fontColor(palette(this.dark, this.colorTheme).tertiary)
                    .width('100%')
                    .margin({ top: 2 })
                }

                Row({ space: 8 }) {
                  Text('错题 ' + b.wrongActive)
                    .fontSize(12)
                    .fontColor(b.wrongActive > 0 ? palette(this.dark, this.colorTheme).error : palette(this.dark, this.colorTheme).secondary)
                    .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
                    .borderRadius(20)
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  Text('收藏 ' + b.favorites)
                    .fontSize(12)
                    .fontColor(palette(this.dark, this.colorTheme).secondary)
                    .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
                    .borderRadius(20)
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  if (b.attempts > 0) {
                    Text('已答 ' + b.attempts + ' 次')
                      .fontSize(12)
                      .fontColor(palette(this.dark, this.colorTheme).secondary)
                      .backgroundColor(palette(this.dark, this.colorTheme).chipBg)
                      .borderRadius(20)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  }
                }
                .width('100%')
                .margin({ top: 4 })
              }
              .width('100%')
              .padding(16)
              .backgroundColor(palette(this.dark, this.colorTheme).surface)
              .borderRadius(16)
              .alignItems(HorizontalAlign.Start)
              .clickEffect(MotionPress.middle)
              .onClick(() => this.onOpenBank(b.id))
            }, (b: BankSummary, idx: number) => this.bankKey(b, idx))
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 124 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
