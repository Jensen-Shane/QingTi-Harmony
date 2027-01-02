import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { FONT_LABELS, Settings, THEME_LABELS } from '../data/Settings';
import { exportBackup } from '../data/Backup';
import { COLOR_THEME_NAMES, Palette, palette } from './Theme';
import { MotionPress } from './Motion';

class OptionItem {
  label: string = '';
  value: number = 0;

  constructor(label: string, value: number) {
    this.label = label;
    this.value = value;
  }
}

const THEME_OPTIONS: OptionItem[] = [
  new OptionItem(THEME_LABELS[0], 0),
  new OptionItem(THEME_LABELS[1], 1),
  new OptionItem(THEME_LABELS[2], 2)
];

const FONT_OPTIONS: OptionItem[] = [
  new OptionItem(FONT_LABELS[0], 0),
  new OptionItem(FONT_LABELS[1], 1),
  new OptionItem(FONT_LABELS[2], 2),
  new OptionItem(FONT_LABELS[3], 3)
];

const COLOR_ROW_A: OptionItem[] = [
  new OptionItem(COLOR_THEME_NAMES[0], 0),
  new OptionItem(COLOR_THEME_NAMES[1], 1),
  new OptionItem(COLOR_THEME_NAMES[2], 2)
];

const COLOR_ROW_B: OptionItem[] = [
  new OptionItem(COLOR_THEME_NAMES[3], 3),
  new OptionItem(COLOR_THEME_NAMES[4], 4),
  new OptionItem(COLOR_THEME_NAMES[5], 5)
];

function pad2(v: number): string {
  return v < 10 ? ('0' + v.toString()) : v.toString();
}

function stampText(): string {
  const now = new Date();
  return now.getFullYear().toString() + pad2(now.getMonth() + 1) + pad2(now.getDate()) + '_' +
    pad2(now.getHours()) + pad2(now.getMinutes());
}

@Component
export struct SettingsView {
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @Prop @Watch('onTick') tick: number = 0;
  onNotice: (title: string, msg: string) => void = (title: string, msg: string) => {};
  onBusy: (busy: boolean, text: string) => void = (busy: boolean, text: string) => {};
  onChanged: () => void = () => {};
  onRestorePicked: (uri: string) => void = (uri: string) => {};
  @State themeMode: number = 0;
  @State fontLevel: number = 1;
  @State instant: boolean = true;
  @State autoRemove: boolean = false;
  @State autoNext: boolean = false;
  @State working: boolean = false;

  aboutToAppear(): void {
    this.syncFromSettings();
  }

  onTick(): void {
    this.syncFromSettings();
  }

  private p(): Palette {
    return palette(this.dark, this.colorTheme);
  }

  private syncFromSettings(): void {
    this.themeMode = Settings.themeMode;
    this.fontLevel = Settings.fontLevel;
    this.instant = Settings.instantFeedback;
    this.autoRemove = Settings.autoRemoveWrong;
    this.autoNext = Settings.autoNextOnCorrect;
  }

  private chooseTheme(mode: number): void {
    Settings.setThemeMode(mode);
    this.themeMode = Settings.themeMode;
  }

  private chooseColorTheme(id: number): void {
    Settings.setColorTheme(id);
  }

  private chooseFont(level: number): void {
    Settings.setFontLevel(level);
    this.fontLevel = Settings.fontLevel;
  }

  private async exportFlow(): Promise<void> {
    if (this.working) {
      return;
    }
    let uris: string[] = [];
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const vp = new picker.DocumentViewPicker(ctx);
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = ['轻题备份_' + stampText() + '.zip'];
      uris = await vp.save(options);
    } catch (e) {
      const err = e as Error;
      const msg = err.message.length > 0 ? err.message : '无法打开保存位置选择器';
      if (msg.includes('cancel') || msg.includes('取消')) {
        return;
      }
      this.onNotice('无法导出', msg);
      return;
    }
    if (uris === undefined || uris === null || uris.length === 0) {
      return;
    }
    this.working = true;
    this.onBusy(true, '正在导出备份…');
    await new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, 40);
    });
    try {
      await exportBackup(uris[0]);
      this.working = false;
      this.onBusy(false, '');
      this.onNotice('提示', '备份已导出（题库、图片、进度、错题、收藏、统计与设置）');
    } catch (e) {
      const err = e as Error;
      this.working = false;
      this.onBusy(false, '');
      this.onNotice('提示', '导出失败：' + (err.message.length > 0 ? err.message : '无法写入所选位置'));
    }
  }

  private async pickRestoreFlow(): Promise<void> {
    if (this.working) {
      return;
    }
    let uris: string[] = [];
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const vp = new picker.DocumentViewPicker(ctx);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      uris = await vp.select(options);
    } catch (e) {
      const err = e as Error;
      const msg = err.message.length > 0 ? err.message : '无法打开文件选择器';
      if (msg.includes('cancel') || msg.includes('取消')) {
        return;
      }
      this.onNotice('无法选择文件', msg);
      return;
    }
    if (uris === undefined || uris === null || uris.length === 0) {
      return;
    }
    this.onRestorePicked(uris[0]);
  }

  @Builder
  colorSwatchRow(items: OptionItem[]) {
    Row({ space: 8 }) {
      ForEach(items, (o: OptionItem) => {
        Column() {
          Row() {
            Column()
              .layoutWeight(1)
              .height('100%')
              .backgroundColor(palette(this.dark, o.value).primary)
            Column()
              .layoutWeight(1)
              .height('100%')
              .backgroundColor(palette(this.dark, o.value).surface)
            Column()
              .layoutWeight(1)
              .height('100%')
              .backgroundColor(palette(this.dark, o.value).secondaryContainer)
          }
          .width(54)
          .height(26)
          .borderRadius(8)
          .clip(true)

          Row({ space: 3 }) {
            Text(o.label)
              .fontSize(12.5)
              .fontWeight(this.colorTheme === o.value ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(palette(this.dark, o.value).onPrimaryContainer)
            if (this.colorTheme === o.value) {
              Text('✓')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(palette(this.dark, o.value).primary)
            }
          }
          .alignItems(VerticalAlign.Center)
          .margin({ top: 6 })
        }
        .layoutWeight(1)
        .padding({ top: 10, bottom: 9, left: 4, right: 4 })
        .backgroundColor(palette(this.dark, o.value).primaryContainer)
        .border({
          width: this.colorTheme === o.value ? 2 : 1,
          color: this.colorTheme === o.value ? palette(this.dark, o.value).primary : palette(this.dark, o.value).divider,
          radius: 12
        })
        .borderRadius(12)
        .clickEffect(MotionPress.middle)
        .onClick(() => {
          this.chooseColorTheme(o.value);
        })
      }, (o: OptionItem) => 'swatch_' + o.value + '_' + this.colorTheme + '_' + this.dark)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  build() {
    Column() {
      Scroll() {
          Column() {
            Text('设置')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.p().text)
              .width('100%')

            // 外观
            Column() {
              Text('外观')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().primary)
                .width('100%')
              Text('主题')
                .fontSize(13)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 12 })
              Row({ space: 8 }) {
                ForEach(THEME_OPTIONS, (o: OptionItem) => {
                  Text(o.label)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.themeMode === o.value ? this.p().onPrimaryContainer : this.p().text)
                    .textAlign(TextAlign.Center)
                    .layoutWeight(1)
                    .padding({ top: 10, bottom: 10 })
                    .backgroundColor(this.themeMode === o.value ? this.p().primaryContainer : this.p().surfaceAlt)
                    .border({
                      width: 1,
                      color: this.themeMode === o.value ? this.p().primary : this.p().border,
                      radius: 10
                    })
                    .borderRadius(10)
                    .clickEffect(MotionPress.light)
                    .onClick(() => {
                      this.chooseTheme(o.value);
                    })
                }, (o: OptionItem) => 'theme_' + o.value + '_' + this.themeMode + '_' + this.dark + '_' + this.colorTheme)
              }
              .width('100%')
              .margin({ top: 8 })

              Text('配色')
                .fontSize(13)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 16 })
              this.colorSwatchRow(COLOR_ROW_A)
              this.colorSwatchRow(COLOR_ROW_B)
              Text('只改变强调色与页面色调，深浅仍由上方主题决定。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 8 })

              Text('字号')
                .fontSize(13)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 16 })
              Row({ space: 8 }) {
                ForEach(FONT_OPTIONS, (o: OptionItem) => {
                  Text(o.label)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.fontLevel === o.value ? this.p().onPrimaryContainer : this.p().text)
                    .textAlign(TextAlign.Center)
                    .layoutWeight(1)
                    .padding({ top: 10, bottom: 10 })
                    .backgroundColor(this.fontLevel === o.value ? this.p().primaryContainer : this.p().surfaceAlt)
                    .border({
                      width: 1,
                      color: this.fontLevel === o.value ? this.p().primary : this.p().border,
                      radius: 10
                    })
                    .borderRadius(10)
                    .clickEffect(MotionPress.light)
                    .onClick(() => {
                      this.chooseFont(o.value);
                    })
                }, (o: OptionItem) => 'font_' + o.value + '_' + this.fontLevel + '_' + this.dark + '_' + this.colorTheme)
              }
              .width('100%')
              .margin({ top: 8 })
              Text('文字随字号缩放；公式、表格保持原比例，避免变形。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 8 })
            }
            .width('100%')
            .padding(16)
            .margin({ top: 18 })
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().divider, radius: 16 })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)

            // 答题
            Column() {
              Text('答题')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().primary)
                .width('100%')
              Row() {
                Column() {
                  Text('即时判题')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.p().text)
                    .width('100%')
                  Text('练习时选完/提交立刻显示对错与解析；关闭后选好答案点提交才判')
                    .fontSize(12)
                    .lineHeight(17)
                    .fontColor(this.p().secondary)
                    .width('100%')
                    .margin({ top: 2 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Toggle({ type: ToggleType.Switch, isOn: this.instant })
                  .selectedColor(this.p().primary)
                  .margin({ left: 10 })
                  .onChange((isOn: boolean) => {
                    Settings.setInstantFeedback(isOn);
                    this.instant = Settings.instantFeedback;
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .margin({ top: 14 })

              Row() {
                Column() {
                  Text('答对后自动下一题')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.p().text)
                    .width('100%')
                  Text('练习时答对后自动跳到下一题；答错不跳转，模拟考试不受影响')
                    .fontSize(12)
                    .lineHeight(17)
                    .fontColor(this.p().secondary)
                    .width('100%')
                    .margin({ top: 2 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Toggle({ type: ToggleType.Switch, isOn: this.autoNext })
                  .selectedColor(this.p().primary)
                  .margin({ left: 10 })
                  .onChange((isOn: boolean) => {
                    Settings.setAutoNextOnCorrect(isOn);
                    this.autoNext = Settings.autoNextOnCorrect;
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .margin({ top: 14 })

              Row() {
                Column() {
                  Text('错题做对后自动移出')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.p().text)
                    .width('100%')
                  Text('关闭时做对只标「已订正」并保留，需手动移出错题本')
                    .fontSize(12)
                    .lineHeight(17)
                    .fontColor(this.p().secondary)
                    .width('100%')
                    .margin({ top: 2 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Toggle({ type: ToggleType.Switch, isOn: this.autoRemove })
                  .selectedColor(this.p().primary)
                  .margin({ left: 10 })
                  .onChange((isOn: boolean) => {
                    Settings.setAutoRemoveWrong(isOn);
                    this.autoRemove = Settings.autoRemoveWrong;
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .margin({ top: 14 })
            }
            .width('100%')
            .padding(16)
            .margin({ top: 14 })
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().divider, radius: 16 })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)

            // 数据备份
            Column() {
              Text('数据备份')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().primary)
                .width('100%')
              Text('备份包含全部题库、图片、做题进度、错题、收藏与设置，仅保存在你选择的文件里。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 10 })
              Row({ space: 10 }) {
                Text('导出备份')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.p().onPrimary)
                  .textAlign(TextAlign.Center)
                  .layoutWeight(1)
                  .height(44)
                  .backgroundColor(this.p().primary)
                  .borderRadius(10)
                  .opacity(this.working ? 0.5 : 1)
                  .enabled(!this.working)
                  .clickEffect(this.working ? null : MotionPress.light)
                  .onClick(() => {
                    this.exportFlow();
                  })
                Text('导入恢复')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.p().text)
                  .textAlign(TextAlign.Center)
                  .layoutWeight(1)
                  .height(44)
                  .backgroundColor(this.p().surfaceAlt)
                  .border({ width: 1, color: this.p().border, radius: 10 })
                  .borderRadius(10)
                  .opacity(this.working ? 0.5 : 1)
                  .enabled(!this.working)
                  .clickEffect(this.working ? null : MotionPress.light)
                  .onClick(() => {
                    this.pickRestoreFlow();
                  })
              }
              .width('100%')
              .margin({ top: 12 })
            }
            .width('100%')
            .padding(16)
            .margin({ top: 14 })
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().divider, radius: 16 })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)

            // 关于
            Column() {
              Text('关于')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().primary)
                .width('100%')
              Text('轻题 0.2.5')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().text)
                .width('100%')
                .margin({ top: 10 })
              Text('自用离线刷题，无账号、无广告、不申请网络权限。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 4 })
            }
            .width('100%')
            .padding(16)
            .margin({ top: 14 })
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().divider, radius: 16 })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 124 })
          .alignItems(HorizontalAlign.Start)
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
