import { PreparedImport } from '../importer/ImportService';
import { ImportIssue, ParsedBank } from '../importer/BankParser';
import { ALL_TYPES, qtypeLabel } from '../data/Models';
import { palette } from './Theme';
import { Motion, MotionPress } from './Motion';

@Component
export struct ImportDialog {
  prepared: PreparedImport | null = null;
  @Prop existingBank: boolean = false;
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  onCancel: () => void = () => {};
  onConfirm: (rebuild: boolean) => void = (rebuild: boolean) => {};
  @State rebuild: boolean = false;

  private parsed(): ParsedBank | null {
    if (this.prepared === null) {
      return null;
    }
    return this.prepared.parsed;
  }

  private hasFatal(): boolean {
    return this.prepared === null || this.prepared.fatalError.length > 0;
  }

  private fatalText(): string {
    if (this.prepared === null) {
      return '读取题库失败';
    }
    return this.prepared.fatalError;
  }

  private errors(): ImportIssue[] {
    const p = this.parsed();
    return p !== null ? p.errors() : [];
  }

  private warnings(): ImportIssue[] {
    const p = this.parsed();
    return p !== null ? p.warnings() : [];
  }

  private canConfirm(): boolean {
    if (this.hasFatal()) {
      return false;
    }
    const p = this.parsed();
    if (p === null) {
      return false;
    }
    return p.errors().length === 0 && p.name.length > 0;
  }

  private displayName(): string {
    return this.prepared !== null ? this.prepared.displayName : '';
  }

  private bankName(): string {
    const p = this.parsed();
    return p !== null ? p.name : '';
  }

  private summary(): string {
    const p = this.parsed();
    if (p === null) {
      return '';
    }
    const parts: string[] = [];
    for (const t of ALL_TYPES) {
      const n = p.countOf(t);
      if (n > 0) {
        parts.push(qtypeLabel(t) + ' ' + n);
      }
    }
    let s = p.chapters.length + ' 章 · ' + p.questionCount() + ' 题';
    if (parts.length > 0) {
      s += '（' + parts.join(' / ') + '）';
    }
    return s;
  }

  private titleText(): string {
    if (this.hasFatal()) {
      return '无法导入';
    }
    if (this.existingBank) {
      return this.rebuild ? '覆盖重建题库' : '更新已有题库';
    }
    return '导入预览';
  }

  private confirmText(): string {
    if (this.existingBank) {
      return this.rebuild ? '确认覆盖重建' : '确认更新';
    }
    return '确认导入';
  }

  @Builder
  issueRow(issue: ImportIssue, isError: boolean) {
    Row() {
      Text('•')
        .fontSize(14)
        .fontColor(isError ? palette(this.dark, this.colorTheme).error : palette(this.dark, this.colorTheme).warning)
        .width(14)
      Text(issue.text())
        .fontSize(13)
        .lineHeight(19)
        .fontColor(isError ? palette(this.dark, this.colorTheme).error : palette(this.dark, this.colorTheme).warning)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(palette(this.dark, this.colorTheme).scrim)
        .onClick(() => this.onCancel())
        .transition(Motion.dialogScrim())

      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Text(this.titleText())
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor(palette(this.dark, this.colorTheme).text)
            Blank()
            Text(this.displayName())
              .fontSize(12)
              .fontColor(palette(this.dark, this.colorTheme).tertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '45%' })
          }
          .width('100%')

          if (this.hasFatal()) {
            Column() {
              Text(this.fatalText())
                .fontSize(14)
                .lineHeight(21)
                .fontColor(palette(this.dark, this.colorTheme).error)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
            .borderRadius(12)
            .border({ width: 1, color: palette(this.dark, this.colorTheme).error })
          } else if (this.parsed() === null) {
            Text('无法读取题库内容，请检查文件是否完整。')
              .fontSize(14)
              .fontColor(palette(this.dark, this.colorTheme).error)
              .width('100%')
          } else {
            Column({ space: 5 }) {
              Text(this.bankName())
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(palette(this.dark, this.colorTheme).text)
                .width('100%')
              Text(this.summary())
                .fontSize(13)
                .fontColor(palette(this.dark, this.colorTheme).secondary)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)

            if (this.errors().length > 0) {
              Column({ space: 6 }) {
                Text('发现 ' + this.errors().length + ' 个错误，修正后才能导入')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(palette(this.dark, this.colorTheme).error)
                  .width('100%')
                Scroll() {
                  Column({ space: 6 }) {
                    ForEach(this.errors(), (issue: ImportIssue, idx: number) => {
                      this.issueRow(issue, true)
                    }, (issue: ImportIssue, idx: number) => 'e' + idx + '_' + issue.line + '_' + issue.message)
                  }
                  .width('100%')
                }
                .constraintSize({ maxHeight: 170 })
                .scrollBar(BarState.Auto)
                .width('100%')
              }
              .width('100%')
              .padding(12)
              .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
              .borderRadius(12)
              .border({ width: 1, color: palette(this.dark, this.colorTheme).error })
              .alignItems(HorizontalAlign.Start)
            }

            if (this.warnings().length > 0) {
              Column({ space: 6 }) {
                Text('有 ' + this.warnings().length + ' 条提醒（不影响导入）')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(palette(this.dark, this.colorTheme).warning)
                  .width('100%')
                Scroll() {
                  Column({ space: 6 }) {
                    ForEach(this.warnings(), (issue: ImportIssue, idx: number) => {
                      this.issueRow(issue, false)
                    }, (issue: ImportIssue, idx: number) => 'w' + idx + '_' + issue.line + '_' + issue.message)
                  }
                  .width('100%')
                }
                .constraintSize({ maxHeight: 150 })
                .scrollBar(BarState.Auto)
                .width('100%')
              }
              .width('100%')
              .padding(12)
              .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
              .borderRadius(12)
              .alignItems(HorizontalAlign.Start)
            }

            if (this.existingBank) {
              Column({ space: 8 }) {
                Text('已存在同名题库，选择导入方式')
                  .fontSize(13)
                  .fontColor(palette(this.dark, this.colorTheme).secondary)
                  .width('100%')
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Row() {
                      Text('增量更新')
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(!this.rebuild ? palette(this.dark, this.colorTheme).onPrimaryContainer : palette(this.dark, this.colorTheme).text)
                      Blank()
                      if (!this.rebuild) {
                        Text('✓')
                          .fontSize(14)
                          .fontColor(palette(this.dark, this.colorTheme).primary)
                      }
                    }
                    .width('100%')
                    Text('按稳定 ID 更新题目，保留已有错题、收藏和作答记录；已删除的题会移除')
                      .fontSize(11)
                      .lineHeight(16)
                      .fontColor(!this.rebuild ? palette(this.dark, this.colorTheme).onPrimaryContainer : palette(this.dark, this.colorTheme).secondary)
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .padding(12)
                  .borderRadius(12)
                  .border({ width: 1.5, color: !this.rebuild ? palette(this.dark, this.colorTheme).primary : palette(this.dark, this.colorTheme).border })
                  .backgroundColor(!this.rebuild ? palette(this.dark, this.colorTheme).primaryContainer : palette(this.dark, this.colorTheme).surfaceAlt)
                  .alignItems(HorizontalAlign.Start)
                  .clickEffect(MotionPress.middle)
                  .onClick(() => {
                    this.rebuild = false;
                  })

                  Column({ space: 4 }) {
                    Row() {
                      Text('覆盖重建')
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.rebuild ? palette(this.dark, this.colorTheme).onPrimaryContainer : palette(this.dark, this.colorTheme).text)
                      Blank()
                      if (this.rebuild) {
                        Text('✓')
                          .fontSize(14)
                          .fontColor(palette(this.dark, this.colorTheme).primary)
                      }
                    }
                    .width('100%')
                    Text('清空该题库的错题、收藏、作答记录，再重新导入全部题目')
                      .fontSize(11)
                      .lineHeight(16)
                      .fontColor(this.rebuild ? palette(this.dark, this.colorTheme).onPrimaryContainer : palette(this.dark, this.colorTheme).secondary)
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .padding(12)
                  .borderRadius(12)
                  .border({ width: 1.5, color: this.rebuild ? palette(this.dark, this.colorTheme).primary : palette(this.dark, this.colorTheme).border })
                  .backgroundColor(this.rebuild ? palette(this.dark, this.colorTheme).primaryContainer : palette(this.dark, this.colorTheme).surfaceAlt)
                  .alignItems(HorizontalAlign.Start)
                  .clickEffect(MotionPress.middle)
                  .onClick(() => {
                    this.rebuild = true;
                  })
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
          }

          Row({ space: 10 }) {
            if (!this.hasFatal()) {
              Text('取消')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(palette(this.dark, this.colorTheme).text)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
                .height(44)
                .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
                .borderRadius(12)
                .clickEffect(MotionPress.light)
                .onClick(() => this.onCancel())
            }
            Text(this.hasFatal() ? '关闭' : this.confirmText())
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.canConfirm() ? palette(this.dark, this.colorTheme).onPrimary : palette(this.dark, this.colorTheme).tertiary)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(44)
              .backgroundColor(this.canConfirm() ? palette(this.dark, this.colorTheme).primary : palette(this.dark, this.colorTheme).chipBg)
              .borderRadius(12)
              .clickEffect(this.canConfirm() || this.hasFatal() ? MotionPress.light : null)
              .onClick(() => {
                if (this.hasFatal()) {
                  this.onCancel();
                } else if (this.canConfirm()) {
                  this.onConfirm(this.existingBank && this.rebuild);
                }
              })
          }
          .width('100%')
          .margin({ top: 4 })
        }
        .width('100%')
        .padding(20)
        .alignItems(HorizontalAlign.Start)
      }
      .width('92%')
      .constraintSize({ maxWidth: 560, maxHeight: '84%' })
      .backgroundColor(palette(this.dark, this.colorTheme).surface)
      .borderRadius(20)
      .scrollBar(BarState.Auto)
      .transition(Motion.dialogCard())
    }
    .width('100%')
    .height('100%')
  }
}
