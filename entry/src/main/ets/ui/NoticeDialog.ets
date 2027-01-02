import { palette } from './Theme';
import { Motion, MotionPress } from './Motion';

@Component
export struct NoticeDialog {
  @Prop title: string = '提示';
  @Prop message: string = '';
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  onClose: () => void = () => {};

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(palette(this.dark, this.colorTheme).scrim)
        .onClick(() => this.onClose())
        .transition(Motion.dialogScrim())

      Column() {
        Text(this.title)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(palette(this.dark, this.colorTheme).text)
          .width('100%')
        Scroll() {
          Text(this.message)
            .fontSize(15)
            .lineHeight(23)
            .fontColor(palette(this.dark, this.colorTheme).secondary)
            .width('100%')
        }
        .constraintSize({ maxHeight: 280 })
        .scrollBar(BarState.Auto)
        .margin({ top: 12 })
        .width('100%')
        Text('知道了')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette(this.dark, this.colorTheme).onPrimary)
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(44)
          .backgroundColor(palette(this.dark, this.colorTheme).primary)
          .borderRadius(12)
          .margin({ top: 18 })
          .clickEffect(MotionPress.light)
          .onClick(() => this.onClose())
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(20)
      .backgroundColor(palette(this.dark, this.colorTheme).surface)
      .borderRadius(20)
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
  }
}
