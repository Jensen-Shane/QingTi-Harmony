import { BankSummary, ChapterSummary, accuracyOf } from '../data/Models';
import { Db } from '../data/Db';
import { Palette, palette } from './Theme';

class DayBar {
  key: string = '';
  label: string = '';
  count: number = 0;
}

class SummaryItem {
  label: string = '';
  value: string = '';
  unit: string = '';
}

class BankStatItem {
  id: number = 0;
  name: string = '';
  attempts: number = 0;
  corrects: number = 0;
  chapters: ChapterSummary[] = [];
}

function pad2(v: number): string {
  return v < 10 ? ('0' + v.toString()) : v.toString();
}

function dateKey(d: Date): string {
  return d.getFullYear().toString() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
}

function pctOne(acc: number | null): string {
  if (acc === null) {
    return '—';
  }
  return (acc * 100).toFixed(1) + '%';
}

@Component
export struct StatsView {
  @Prop @Watch('reload') tick: number = 0;
  @Prop dark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @State summary: SummaryItem[] = [];
  @State days: DayBar[] = [];
  @State todayKey: string = '';
  @State weekTotal: number = 0;
  @State maxDay: number = 0;
  @State items: BankStatItem[] = [];
  @State totalQuestions: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  private p(): Palette {
    return palette(this.dark, this.colorTheme);
  }

  reload(): void {
    try {
      const banks: BankSummary[] = Db.listBanks();
      let totalAttempts = 0;
      let totalCorrects = 0;
      let totalWrong = 0;
      let totalFav = 0;
      let totalQuestions = 0;
      const items: BankStatItem[] = [];
      for (let i = 0; i < banks.length; i++) {
        const b = banks[i];
        totalAttempts += b.attempts;
        totalCorrects += b.corrects;
        totalWrong += b.wrongActive;
        totalFav += b.favorites;
        totalQuestions += b.questions;
        const it = new BankStatItem();
        it.id = b.id;
        it.name = b.name;
        it.attempts = b.attempts;
        it.corrects = b.corrects;
        it.chapters = Db.listChapters(b.id);
        items.push(it);
      }
      this.totalQuestions = totalQuestions;
      this.items = items;
      const acc = totalAttempts > 0 ? totalCorrects / totalAttempts : null;
      const s1 = new SummaryItem();
      s1.label = '累计作答';
      s1.value = totalAttempts.toString();
      s1.unit = '次';
      const s2 = new SummaryItem();
      s2.label = '总正确率';
      s2.value = pctOne(acc);
      s2.unit = totalAttempts > 0 ? '半对=0.5' : '暂无作答';
      const s3 = new SummaryItem();
      s3.label = '错题本';
      s3.value = totalWrong.toString();
      s3.unit = '道待掌握';
      const s4 = new SummaryItem();
      s4.label = '收藏';
      s4.value = totalFav.toString();
      s4.unit = '道';
      this.summary = [s1, s2, s3, s4];

      const now = new Date();
      const y = now.getFullYear();
      const m = now.getMonth();
      const d = now.getDate();
      const start = new Date(y, m, d - 13, 0, 0, 0);
      const tsList: number[] = Db.attemptsSince(start.getTime());
      const counts: Map<string, number> = new Map();
      for (let i = 0; i < tsList.length; i++) {
        const dt = new Date(tsList[i]);
        const k = dateKey(dt);
        const old = counts.get(k);
        counts.set(k, old === undefined ? 1 : old + 1);
      }
      const days: DayBar[] = [];
      let weekTotal = 0;
      let maxDay = 0;
      for (let i = 0; i < 14; i++) {
        const cur = new Date(y, m, d - 13 + i, 0, 0, 0);
        const bar = new DayBar();
        bar.key = dateKey(cur);
        bar.label = (cur.getMonth() + 1).toString() + '/' + cur.getDate().toString();
        const c = counts.get(bar.key);
        bar.count = c === undefined ? 0 : c;
        weekTotal += bar.count;
        if (bar.count > maxDay) {
          maxDay = bar.count;
        }
        days.push(bar);
      }
      this.days = days;
      this.todayKey = dateKey(now);
      this.weekTotal = weekTotal;
      this.maxDay = maxDay;
    } catch (e) {
      this.summary = [];
      this.days = [];
      this.items = [];
      this.totalQuestions = 0;
      this.weekTotal = 0;
      this.maxDay = 0;
    }
  }

  private barHeight(count: number): number {
    if (count <= 0 || this.maxDay <= 0) {
      return 2;
    }
    return Math.max(8, 84 * count / this.maxDay);
  }

  private barColor(d: DayBar): string {
    const p = this.p();
    if (d.count === 0) {
      return p.border;
    }
    if (d.key === this.todayKey) {
      return p.primary;
    }
    return p.secondaryContainer;
  }

  private summaryKey(s: SummaryItem): string {
    return s.label + '_' + s.value + '_' + s.unit + '_' + this.dark;
  }

  private dayKey(d: DayBar, idx: number): string {
    return d.key + '_' + idx + '_' + d.count + '_' + this.maxDay + '_' + this.todayKey + '_' + this.dark;
  }

  private itemKey(it: BankStatItem): string {
    let ck = '';
    for (let i = 0; i < it.chapters.length; i++) {
      const c = it.chapters[i];
      ck += c.id + ':' + c.questions + ':' + c.attempts + ':' + c.corrects + ';';
    }
    return it.id + '_' + it.name + '_' + it.attempts + '_' + it.corrects + '_' + ck + '_' + this.tick + '_' + this.dark;
  }

  private chapterKey(c: ChapterSummary): string {
    return c.id + '_' + c.title + '_' + c.questions + '_' + c.attempts + '_' + c.corrects + '_' + this.tick + '_' +
      this.dark;
  }

  private bankAccLine(it: BankStatItem): string {
    if (it.attempts > 0) {
      return it.attempts + ' 次作答 · 正确率 ' + pctOne(accuracyOf(it.attempts, it.corrects));
    }
    return '暂无作答';
  }

  private bankProgress(it: BankStatItem): number {
    const a = accuracyOf(it.attempts, it.corrects);
    return a === null ? 0 : Math.min(100, Math.max(0, a * 100));
  }

  private chapterProgress(c: ChapterSummary): number {
    const a = accuracyOf(c.attempts, c.corrects);
    return a === null ? 0 : Math.min(100, Math.max(0, a * 100));
  }

  private chapterAccLabel(c: ChapterSummary): string {
    if (c.attempts > 0) {
      return '正确率 ' + pctOne(accuracyOf(c.attempts, c.corrects));
    }
    return '未练习';
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Text('统计')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.p().text)
            .width('100%')
          Text('共 ' + this.totalQuestions + ' 道题 · 数据只保存在本机')
            .fontSize(12)
            .fontColor(this.p().secondary)
            .width('100%')
            .margin({ top: 4 })

          // 汇总卡片 2×2
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
            ForEach(this.summary, (s: SummaryItem) => {
              Column() {
                Text(s.label)
                  .fontSize(12)
                  .fontColor(this.p().secondary)
                  .width('100%')
                Row() {
                  Text(s.value)
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.p().primary)
                    .maxLines(1)
                  Text(s.unit)
                    .fontSize(11)
                    .fontColor(this.p().secondary)
                    .margin({ left: 5, bottom: 3 })
                    .layoutWeight(1)
                    .maxLines(2)
                }
                .width('100%')
                .alignItems(VerticalAlign.Bottom)
                .margin({ top: 6 })
              }
              .width('48.5%')
              .padding(14)
              .margin({ bottom: 10 })
              .backgroundColor(this.p().surface)
              .border({ width: 1, color: this.p().divider, radius: 14 })
              .borderRadius(14)
              .alignItems(HorizontalAlign.Start)
            }, (s: SummaryItem) => this.summaryKey(s))
          }
          .width('100%')
          .margin({ top: 14 })

          // 近 14 天柱状图
          Column() {
            Row() {
              Column() {
                Text('近 14 天每日做题数')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.p().primary)
                  .width('100%')
                Text('含章节练习、随机、错题、收藏与模拟考试')
                  .fontSize(11)
                  .fontColor(this.p().secondary)
                  .width('100%')
                  .margin({ top: 3 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('14 天共 ' + this.weekTotal + ' 题')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().secondary)
                .margin({ left: 8 })
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)

            Row({ space: 2 }) {
              ForEach(this.days, (d: DayBar, idx: number) => {
                Column() {
                  Text(d.count > 0 ? d.count.toString() : ' ')
                    .fontSize(10)
                    .maxLines(1)
                    .fontColor(d.key === this.todayKey ? this.p().primary : this.p().secondary)
                    .textAlign(TextAlign.Center)
                    .width('100%')
                    .height(14)
                  Column()
                    .width(16)
                    .height(this.barHeight(d.count))
                    .backgroundColor(this.barColor(d))
                    .borderRadius({ topLeft: 4, topRight: 4 })
                  Text(idx === 13 || (idx % 2 === 0 && idx <= 10) ? d.label : ' ')
                    .fontSize(10)
                    .minFontSize(7)
                    .maxFontSize(10)
                    .maxLines(1)
                    .textAlign(TextAlign.Center)
                    .fontColor(d.key === this.todayKey ? this.p().primary : this.p().secondary)
                    .fontWeight(d.key === this.todayKey ? FontWeight.Bold : FontWeight.Normal)
                    .width('100%')
                    .margin({ top: 4 })
                }
                .layoutWeight(1)
                .height(116)
                .justifyContent(FlexAlign.End)
                .alignItems(HorizontalAlign.Center)
              }, (d: DayBar, idx: number) => this.dayKey(d, idx))
            }
            .width('100%')
            .alignItems(VerticalAlign.Bottom)
            .margin({ top: 14 })

            if (this.weekTotal === 0) {
              Text('最近 14 天还没有做题记录，完成一次练习或模拟考试后这里会出现柱状图。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.p().secondary)
                .width('100%')
                .margin({ top: 10 })
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.p().surface)
          .border({ width: 1, color: this.p().divider, radius: 16 })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          // 题库与章节正确率
          Text('题库与章节正确率')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.p().primary)
            .width('100%')
            .margin({ top: 18 })

          if (this.items.length === 0) {
            Text('还没有题库，先在首页导入题库吧。')
              .fontSize(14)
              .fontColor(this.p().secondary)
              .width('100%')
              .padding(18)
              .margin({ top: 10 })
              .backgroundColor(this.p().surface)
              .border({ width: 1, color: this.p().divider, radius: 14 })
              .borderRadius(14)
          } else {
            ForEach(this.items, (it: BankStatItem) => {
              Column() {
                Text(it.name)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.p().text)
                  .width('100%')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.bankAccLine(it))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(it.attempts > 0 ? this.p().primary : this.p().secondary)
                  .width('100%')
                  .margin({ top: 4 })
                Progress({ value: this.bankProgress(it), total: 100, type: ProgressType.Linear })
                  .color(this.p().primary)
                  .backgroundColor(this.p().chipBg)
                  .height(7)
                  .width('100%')
                  .margin({ top: 8 })

                if (it.chapters.length > 0) {
                  Column() {
                    ForEach(it.chapters, (ch: ChapterSummary, ci: number) => {
                      Column() {
                        Row() {
                          Column() {
                            Text(ch.title)
                              .fontSize(14)
                              .fontColor(this.p().text)
                              .width('100%')
                              .maxLines(2)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                            Progress({ value: this.chapterProgress(ch), total: 100, type: ProgressType.Linear })
                              .color(ch.attempts > 0 ? this.p().secondary : this.p().border)
                              .backgroundColor(this.p().chipBg)
                              .height(5)
                              .width('72%')
                              .margin({ top: 6 })
                          }
                          .layoutWeight(1)
                          .alignItems(HorizontalAlign.Start)

                          Column() {
                            Text(this.chapterAccLabel(ch))
                              .fontSize(12)
                              .fontWeight(FontWeight.Medium)
                              .fontColor(ch.attempts > 0 ? this.p().text : this.p().secondary)
                            Text(ch.questions + ' 题 · 作答 ' + ch.attempts + ' 次')
                              .fontSize(11)
                              .fontColor(this.p().secondary)
                              .margin({ top: 3 })
                          }
                          .alignItems(HorizontalAlign.End)
                          .margin({ left: 10 })
                        }
                        .width('100%')
                        .alignItems(VerticalAlign.Center)
                      }
                      .width('100%')
                      .padding({ top: 8, bottom: 8 })
                      .border({ width: { bottom: ci < it.chapters.length - 1 ? 1 : 0 }, color: this.p().divider })
                    }, (ch: ChapterSummary) => this.chapterKey(ch))
                  }
                  .width('100%')
                  .margin({ top: 10 })
                }
              }
              .width('100%')
              .padding(16)
              .margin({ top: 10 })
              .backgroundColor(this.p().surface)
              .border({ width: 1, color: this.p().divider, radius: 16 })
              .borderRadius(16)
              .alignItems(HorizontalAlign.Start)
            }, (it: BankStatItem) => this.itemKey(it))
          }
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
