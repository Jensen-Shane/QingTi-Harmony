import { image } from '@kit.ImageKit';
import {
  BlockKind, InlineKind, InlineToken, MdBlock, estimatePlainText, parseInline, parseMarkdown
} from './Markdown';
import { measureTextWidth } from './MathLayout';
import { renderMath } from './MathRender';
import { loadAssetImage } from './ImageStore';
import { AppEnv } from '../data/AppEnv';
import { palette } from '../ui/Theme';

class InlineItem {
  kind: InlineKind = InlineKind.TEXT;
  text: string = '';
  bold: boolean = false;
  italic: boolean = false;
  strike: boolean = false;
  code: boolean = false;
  pixelMap: image.PixelMap | null = null;
  width: number = 0;
  height: number = 0;
}

@Component
export struct InlineRichText {
  @Prop @Watch('onInputsChanged') text: string = '';
  @Prop @Watch('onInputsChanged') fontSize: number = 16;
  @Prop @Watch('onInputsChanged') color: string = '#182431';
  @Prop @Watch('onInputsChanged') assetDir: string = '';
  @Prop @Watch('onInputsChanged') baseBold: boolean = false;
  @Prop @Watch('onInputsChanged') codeColor: string = '#0A59F7';
  @Prop @Watch('onInputsChanged') codeBg: string = '#F0F2F5';
  @Prop @Watch('onInputsChanged') textAlign: TextAlign = TextAlign.Start;
  @State items: InlineItem[] = [];

  aboutToAppear(): void {
    this.rebuild();
  }

  onInputsChanged(): void {
    this.rebuild();
  }

  private rebuild(): void {
    const toks: InlineToken[] = parseInline(this.text);
    const out: InlineItem[] = [];
    for (const t of toks) {
      if (t.kind === InlineKind.TEXT) {
        if (t.text.length > 0) {
          const it = new InlineItem();
          it.kind = InlineKind.TEXT;
          it.text = t.text;
          it.bold = t.bold;
          it.italic = t.italic;
          it.strike = t.strike;
          it.code = t.code;
          out.push(it);
        }
      } else if (t.kind === InlineKind.FORMULA) {
        const rm = renderMath(t.latex, this.fontSize * (t.display ? 1.04 : 1.0), t.display, this.color);
        if (rm.ok && rm.pixelMap !== null) {
          const it = new InlineItem();
          it.kind = InlineKind.FORMULA;
          it.pixelMap = rm.pixelMap;
          it.width = rm.widthVp;
          it.height = rm.heightVp;
          out.push(it);
        } else {
          const it = new InlineItem();
          it.kind = InlineKind.TEXT;
          it.text = t.latex;
          it.code = true;
          out.push(it);
        }
      } else {
        const li = loadAssetImage(this.assetDir, t.src);
        if (li.ok && li.pixelMap !== null) {
          const maxDim = this.fontSize * 8;
          let w = li.width;
          let h = li.height;
          if (w > maxDim || h > maxDim) {
            const scale = maxDim / Math.max(w, h);
            w = w * scale;
            h = h * scale;
          }
          const density = AppEnv.density > 0 ? AppEnv.density : 1;
          const wVp = w / density;
          const hVp = h / density;
          const it = new InlineItem();
          it.kind = InlineKind.IMAGE;
          it.pixelMap = li.pixelMap;
          it.width = wVp;
          it.height = hVp;
          out.push(it);
        } else {
          const it = new InlineItem();
          it.kind = InlineKind.TEXT;
          it.text = '[图片无法显示]';
          it.code = true;
          out.push(it);
        }
      }
    }
    this.items = out;
  }

  build() {
    Text() {
      ForEach(this.items, (item: InlineItem, idx: number) => {
        if (item.kind === InlineKind.TEXT) {
          if (item.code) {
            Span(item.text)
              .fontSize(this.fontSize * 0.9)
              .fontColor(this.codeColor)
              .fontFamily('monospace')
              .fontWeight(FontWeight.Normal)
              .fontStyle(FontStyle.Normal)
              .textBackgroundStyle({ color: this.codeBg, radius: 3 })
              .decoration({
                type: item.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
                color: this.color
              })
          } else {
            Span(item.text)
              .fontSize(this.fontSize)
              .fontColor(this.color)
              .fontWeight((item.bold || this.baseBold) ? FontWeight.Bold : FontWeight.Normal)
              .fontStyle(item.italic ? FontStyle.Italic : FontStyle.Normal)
              .decoration({
                type: item.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
                color: this.color
              })
          }
        } else {
          ImageSpan(item.pixelMap!)
            .width(item.width)
            .height(item.height)
            .verticalAlign(ImageSpanAlignment.CENTER)
            .objectFit(ImageFit.Contain)
        }
      }, (item: InlineItem, idx: number) =>
      idx + '_' + item.kind + '_' + item.text + '_' + item.width.toFixed(1) + '_' + item.height.toFixed(1) +
        '_' + this.fontSize + '_' + this.color + '_' + this.baseBold)
    }
    .fontSize(this.fontSize)
    .fontColor(this.color)
    .fontWeight(this.baseBold ? FontWeight.Bold : FontWeight.Normal)
    .textAlign(this.textAlign)
    .width('100%')
  }
}

@Component
export struct BlockFormula {
  @Prop @Watch('rebuild') latex: string = '';
  @Prop @Watch('rebuild') fontSize: number = 16;
  @Prop @Watch('rebuild') display: boolean = true;
  @Prop @Watch('rebuild') color: string = '#182431';
  @State pixelMap: image.PixelMap | null = null;
  @State boxW: number = 0;
  @State boxH: number = 0;
  @State failed: boolean = false;
  @State containerW: number = 0;

  aboutToAppear(): void {
    this.rebuild();
  }

  rebuild(): void {
    const rm = renderMath(this.latex, this.fontSize, this.display, this.color);
    if (rm.ok && rm.pixelMap !== null) {
      this.pixelMap = rm.pixelMap;
      this.boxW = rm.widthVp;
      this.boxH = rm.heightVp;
      this.failed = false;
    } else {
      this.pixelMap = null;
      this.failed = true;
    }
  }

  build() {
    Column() {
      if (this.pixelMap === null) {
        Text(this.latex)
          .fontFamily('monospace')
          .fontSize(this.fontSize * 0.9)
          .fontColor(this.color)
          .width('100%')
      } else if (this.containerW > 0 && this.boxW > this.containerW - 2) {
        Scroll() {
          Row() {
            Image(this.pixelMap)
              .width(this.boxW)
              .height(this.boxH)
              .objectFit(ImageFit.Contain)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      } else {
        Row() {
          Image(this.pixelMap)
            .width(this.boxW)
            .height(this.boxH)
            .objectFit(ImageFit.Contain)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const w = Number(newValue.width);
      if (Math.abs(w - this.containerW) > 0.5) {
        this.containerW = w;
      }
    })
  }
}

@Component
export struct BlockImageView {
  @Prop @Watch('load') src: string = '';
  @Prop alt: string = '';
  @Prop @Watch('load') assetDir: string = '';
  @Prop @Watch('load') dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @State pixelMap: image.PixelMap | null = null;
  @State failed: boolean = false;
  @State naturalW: number = 0;
  @State naturalH: number = 0;
  @State containerW: number = 0;
  @State dispW: number = 0;
  @State dispH: number = 0;

  aboutToAppear(): void {
    this.load();
  }

  load(): void {
    const li = loadAssetImage(this.assetDir, this.src);
    if (li.ok && li.pixelMap !== null) {
      this.pixelMap = li.pixelMap;
      this.naturalW = li.width;
      this.naturalH = li.height;
      this.failed = false;
      this.updateSize();
    } else {
      this.pixelMap = null;
      this.failed = true;
    }
  }

  private updateSize(): void {
    if (this.naturalW <= 0 || this.naturalH <= 0) {
      return;
    }
    const maxW = this.containerW > 4 ? this.containerW : 320;
    const density = AppEnv.density > 0 ? AppEnv.density : 1;
    const naturalVp = this.naturalW / density;
    const w = Math.min(maxW, Math.max(48, naturalVp));
    const h = w * (this.naturalH / this.naturalW);
    this.dispW = w;
    this.dispH = h;
  }

  build() {
    Column() {
      if (this.failed || this.pixelMap === null) {
        Text(this.alt.length > 0 ? ('图片无法显示：' + this.alt) : ('图片无法显示：' + this.src))
          .fontSize(13)
          .fontColor(palette(this.dark, this.colorTheme).tertiary)
          .padding(12)
      } else {
        Image(this.pixelMap)
          .width(this.dispW)
          .height(this.dispH)
          .objectFit(ImageFit.Contain)
          .borderRadius(8)
          .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const w = Number(newValue.width);
      if (Math.abs(w - this.containerW) > 1) {
        this.containerW = w;
        this.updateSize();
      }
    })
  }
}

@Component
export struct RichTable {
  @Prop @Watch('onPropsChanged') header: string[] = [];
  @Prop @Watch('onPropsChanged') aligns: number[] = [];
  @Prop @Watch('onPropsChanged') rows: string[][] = [];
  @Prop @Watch('onPropsChanged') fontSize: number = 16;
  @Prop @Watch('onPropsChanged') color: string = '#182431';
  @Prop @Watch('onPropsChanged') assetDir: string = '';
  @Prop @Watch('onPropsChanged') dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @State colWidths: number[] = [];
  @State tableW: number = 0;
  @State containerW: number = 0;
  @State cellFont: number = 15;

  aboutToAppear(): void {
    this.onPropsChanged();
  }

  onPropsChanged(): void {
    this.cellFont = this.fontSize * 0.92;
    this.computeWidths();
  }

  private estimateCell(text: string, bold: boolean): number {
    const plain = estimatePlainText(text);
    let maxW = 0;
    const lines = plain.split('\n');
    for (const line of lines) {
      maxW = Math.max(maxW, measureTextWidth(line, this.cellFont, bold));
    }
    return maxW;
  }

  private computeWidths(): void {
    const n = this.header.length;
    if (n === 0) {
      this.colWidths = [];
      this.tableW = 0;
      return;
    }
    const widths: number[] = [];
    let sum = 0;
    for (let c = 0; c < n; c++) {
      let w = Math.max(44, this.estimateCell(this.header[c], true) + 24);
      for (const row of this.rows) {
        if (c < row.length) {
          w = Math.max(w, this.estimateCell(row[c], false) + 24);
        }
      }
      w = Math.min(300, w);
      widths.push(w);
      sum += w;
    }
    if (this.containerW > 4 && sum < this.containerW) {
      const scale = this.containerW / sum;
      for (let c = 0; c < n; c++) {
        widths[c] = widths[c] * scale;
      }
      sum = this.containerW;
    }
    this.colWidths = widths;
    this.tableW = sum;
  }

  private widthAt(c: number): number {
    return c < this.colWidths.length ? this.colWidths[c] : 80;
  }

  private alignOf(c: number): HorizontalAlign {
    const a = c < this.aligns.length ? this.aligns[c] : 0;
    if (a === 1) {
      return HorizontalAlign.Center;
    }
    if (a === 2) {
      return HorizontalAlign.End;
    }
    return HorizontalAlign.Start;
  }

  private textAlignOf(c: number): TextAlign {
    const a = c < this.aligns.length ? this.aligns[c] : 0;
    if (a === 1) {
      return TextAlign.Center;
    }
    if (a === 2) {
      return TextAlign.End;
    }
    return TextAlign.Start;
  }

  private cellKey(prefix: string, ci: number, cell: string): string {
    return prefix + '_' + ci + '_' + cell + '_' + this.widthAt(ci).toFixed(1) + '_' + this.cellFont.toFixed(1) +
      '_' + this.color + '_' + this.dark + '_' + this.assetDir;
  }

  build() {
    Column() {
      if (this.containerW > 0 && this.header.length > 0) {
        Scroll() {
          Column() {
            Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
              ForEach(this.header, (cell: string, ci: number) => {
                Column() {
                  InlineRichText({
                    text: cell,
                    fontSize: this.cellFont,
                    color: this.color,
                    assetDir: this.assetDir,
                    baseBold: true,
                    codeColor: palette(this.dark, this.colorTheme).primary,
                    codeBg: palette(this.dark, this.colorTheme).codeBg,
                    textAlign: this.textAlignOf(ci)
                  })
                }
                .width(this.widthAt(ci))
                .padding({ left: 10, right: 10, top: 9, bottom: 9 })
                .alignItems(this.alignOf(ci))
                .border({
                  width: { right: ci < this.header.length - 1 ? 0.8 : 0 },
                  color: palette(this.dark, this.colorTheme).border
                })
              }, (cell: string, ci: number) => this.cellKey('h', ci, cell))
            }
            .width(this.tableW)
            .backgroundColor(palette(this.dark, this.colorTheme).tableHeader)
            .border({ width: { bottom: 0.8 }, color: palette(this.dark, this.colorTheme).border })

            ForEach(this.rows, (row: string[], ri: number) => {
              Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
                ForEach(row, (cell: string, ci: number) => {
                  Column() {
                    InlineRichText({
                      text: cell,
                      fontSize: this.cellFont,
                      color: this.color,
                      assetDir: this.assetDir,
                      baseBold: false,
                      codeColor: palette(this.dark, this.colorTheme).primary,
                      codeBg: palette(this.dark, this.colorTheme).codeBg,
                      textAlign: this.textAlignOf(ci)
                    })
                  }
                  .width(this.widthAt(ci))
                  .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                  .alignItems(this.alignOf(ci))
                  .border({
                    width: { right: ci < row.length - 1 ? 0.8 : 0 },
                    color: palette(this.dark, this.colorTheme).border
                  })
                }, (cell: string, ci: number) => this.cellKey('r' + ri, ci, cell))
              }
              .width(this.tableW)
              .backgroundColor(ri % 2 === 1 ? palette(this.dark, this.colorTheme).tableStripe : palette(this.dark, this.colorTheme).surface)
              .border({ width: { bottom: 0.8 }, color: palette(this.dark, this.colorTheme).border })
            }, (row: string[], ri: number) => 'row_' + ri + '_' + row.join('|') + '_' + this.colWidths.length +
              '_' + this.cellFont.toFixed(1) + '_' + this.color + '_' + this.dark)
          }
          .width(this.tableW)
          .border({ width: 0.8, color: palette(this.dark, this.colorTheme).border })
          .borderRadius(8)
          .clip(true)
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Auto)
        .width('100%')
      }
    }
    .width('100%')
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const w = Number(newValue.width);
      if (Math.abs(w - this.containerW) > 1) {
        this.containerW = w;
        this.computeWidths();
      }
    })
  }
}

@Component
export struct RichBlocks {
  @Prop @Watch('rebuild') source: string = '';
  @Prop @Watch('rebuild') fontSize: number = 16;
  @Prop @Watch('rebuild') color: string = '#182431';
  @Prop @Watch('rebuild') assetDir: string = '';
  @Prop @Watch('rebuild') dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @State blocks: MdBlock[] = [];

  aboutToAppear(): void {
    this.rebuild();
  }

  rebuild(): void {
    this.blocks = parseMarkdown(this.source);
  }

  private headingSize(level: number): number {
    if (level <= 1) {
      return this.fontSize * 1.38;
    }
    if (level === 2) {
      return this.fontSize * 1.25;
    }
    if (level === 3) {
      return this.fontSize * 1.14;
    }
    return this.fontSize * 1.05;
  }

  private blockKey(block: MdBlock, idx: number): string {
    return idx + '_' + block.kind + '_' + this.fontSize + '_' + this.color + '_' + this.dark + '_' + this.colorTheme +
      '_' + this.assetDir + '_' + block.text.length + '_' + block.rows.length;
  }

  build() {
    Column({ space: 8 }) {
      ForEach(this.blocks, (block: MdBlock, idx: number) => {
        if (block.kind === BlockKind.PARAGRAPH) {
          InlineRichText({
            text: block.text,
            fontSize: this.fontSize,
            color: this.color,
            assetDir: this.assetDir,
            baseBold: false,
            codeColor: palette(this.dark, this.colorTheme).primary,
            codeBg: palette(this.dark, this.colorTheme).codeBg
          })
        } else if (block.kind === BlockKind.HEADING) {
          InlineRichText({
            text: block.text,
            fontSize: this.headingSize(block.level),
            color: this.color,
            assetDir: this.assetDir,
            baseBold: true,
            codeColor: palette(this.dark, this.colorTheme).primary,
            codeBg: palette(this.dark, this.colorTheme).codeBg
          })
        } else if (block.kind === BlockKind.MATH) {
          BlockFormula({
            latex: block.text,
            fontSize: this.fontSize * 1.05,
            display: true,
            color: this.color
          })
        } else if (block.kind === BlockKind.CODE) {
          Scroll() {
            Text(block.text)
              .fontFamily('monospace')
              .fontSize(this.fontSize * 0.88)
              .fontColor(this.color)
              .lineHeight(this.fontSize * 1.45)
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .padding(12)
          .backgroundColor(palette(this.dark, this.colorTheme).codeBg)
          .borderRadius(10)
        } else if (block.kind === BlockKind.TABLE) {
          RichTable({
            header: block.header,
            aligns: block.aligns,
            rows: block.rows,
            fontSize: this.fontSize,
            color: this.color,
            assetDir: this.assetDir,
            dark: this.dark
          })
        } else if (block.kind === BlockKind.IMAGE) {
          BlockImageView({
            src: block.src,
            alt: block.alt,
            assetDir: this.assetDir,
            dark: this.dark
          })
        } else if (block.kind === BlockKind.QUOTE) {
          Column() {
            InlineRichText({
              text: block.text,
              fontSize: this.fontSize * 0.96,
              color: this.color,
              assetDir: this.assetDir,
              baseBold: false,
              codeColor: palette(this.dark, this.colorTheme).primary,
              codeBg: palette(this.dark, this.colorTheme).codeBg
            })
          }
          .width('100%')
          .padding({ left: 12, right: 8, top: 6, bottom: 6 })
          .backgroundColor(palette(this.dark, this.colorTheme).surfaceAlt)
          .border({ width: { left: 3 }, color: palette(this.dark, this.colorTheme).border })
        } else if (block.kind === BlockKind.LIST_ITEM) {
          Row() {
            Text(block.marker)
              .width(24)
              .fontSize(this.fontSize)
              .fontColor(palette(this.dark, this.colorTheme).secondary)
              .lineHeight(this.fontSize * 1.45)
            Column() {
              InlineRichText({
                text: block.text,
                fontSize: this.fontSize,
                color: this.color,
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
        } else if (block.kind === BlockKind.DIVIDER) {
          Divider()
            .color(palette(this.dark, this.colorTheme).divider)
            .strokeWidth(1)
            .margin({ top: 2, bottom: 2 })
        }
      }, (block: MdBlock, idx: number) => this.blockKey(block, idx))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
