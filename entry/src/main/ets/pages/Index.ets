import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { hdsMaterial, HdsTabs, HdsTabsController, HdsAnimationMode } from '@kit.UIDesignKit';
import { PreparedImport, cleanupPrepared, prepareImport } from '../importer/ImportService';
import { Db, SaveResult } from '../data/Db';
import { AppEnv } from '../data/AppEnv';
import { palette } from '../ui/Theme';
import { HomeView } from '../ui/HomeView';
import { BankView } from '../ui/BankView';
import { QuestionPreviewView } from '../ui/QuestionPreviewView';
import { PracticeView } from '../ui/PracticeView';
import { ReciteView } from '../ui/ReciteView';
import { ExamView } from '../ui/ExamView';
import { StatsView } from '../ui/StatsView';
import { SettingsView } from '../ui/SettingsView';
import { ImportDialog } from '../ui/ImportDialog';
import { NoticeDialog } from '../ui/NoticeDialog';
import { PracticeRequest, ReciteRequest } from '../data/PracticeCore';
import { ExamRequest } from '../data/ExamCore';
import { importBackup } from '../data/Backup';

@Entry
@Component
struct Index {
  @StorageProp('isDark') isDark: boolean = false;
  @StorageProp('colorTheme') colorTheme: number = 0;
  @State screen: number = 0;
  @State homeTab: number = 0;
  @State bankId: number = 0;
  @State activeBankName: string = '';
  @State activeAssetDir: string = '';
  @State previewChapterId: number = 0;
  @State tick: number = 0;
  @State busy: boolean = false;
  @State busyText: string = '';
  @State showImport: boolean = false;
  @State existingBank: boolean = false;
  @State showNotice: boolean = false;
  @State noticeTitle: string = '';
  @State noticeMsg: string = '';
  @State practiceSheet: number = -1;
  @State practiceEditing: boolean = false;
  @State examSheet: boolean = false;
  @State examDialog: number = 0;
  @State examPhase: number = 0;
  @State restoreUri: string = '';
  @State navForward: boolean = true;
  private prepared: PreparedImport | null = null;
  private practiceRequest: PracticeRequest | null = null;
  private reciteRequest: ReciteRequest | null = null;
  private examRequest: ExamRequest | null = null;
  private tabsController: HdsTabsController = new HdsTabsController();

  private notice(title: string, msg: string): void {
    this.noticeTitle = title;
    this.noticeMsg = msg;
    this.showNotice = true;
  }

  private openBank(id: number): void {
    this.bankId = id;
    this.navForward = true;
    this.screen = 1;
    this.hideTabsBar();
  }

  private openPreview(chapterId: number): void {
    try {
      const bank = Db.getBank(this.bankId);
      if (bank !== null) {
        this.activeBankName = bank.name;
        this.activeAssetDir = bank.assetDir.length > 0 ? (AppEnv.filesDir + '/banks/' + bank.assetDir) : '';
      }
    } catch (e) {
      this.activeBankName = '';
      this.activeAssetDir = '';
    }
    this.previewChapterId = chapterId;
    this.navForward = true;
    this.screen = 2;
  }

  private openPractice(req: PracticeRequest): void {
    this.practiceRequest = req;
    this.practiceSheet = -1;
    this.practiceEditing = false;
    this.navForward = true;
    this.screen = 3;
  }

  private openRecite(req: ReciteRequest): void {
    this.reciteRequest = req;
    this.navForward = true;
    this.screen = 4;
  }

  private openExam(req: ExamRequest): void {
    this.examRequest = req;
    this.examSheet = false;
    this.examDialog = 0;
    this.examPhase = 0;
    this.navForward = true;
    this.screen = 5;
  }

  private backToBank(): void {
    this.navForward = false;
    this.screen = 1;
    this.practiceSheet = -1;
    this.practiceEditing = false;
    this.examSheet = false;
    this.examDialog = 0;
    this.examPhase = 0;
    this.tick++;
  }

  private backToHome(): void {
    this.selectTab(0);
    this.tick++;
    this.showTabsBar();
    this.navForward = false;
    this.screen = 0;
  }

  private openSettingsTab(): void {
    this.selectTab(2);
    this.showTabsBar();
    this.navForward = false;
    this.screen = 0;
  }

  private selectTab(idx: number): void {
    this.homeTab = idx;
    try {
      this.tabsController.changeIndex(idx);
    } catch (e) {
      // 忽略切换失败
    }
  }

  private hideTabsBar(): void {
    try {
      this.tabsController.applyHideAnimation(HdsAnimationMode.CLICK_ANIMATION);
    } catch (e) {
      // 忽略悬浮栏动画失败
    }
  }

  private showTabsBar(): void {
    try {
      this.tabsController.applyShowAnimation(HdsAnimationMode.CLICK_ANIMATION);
    } catch (e) {
      // 忽略悬浮栏动画失败
    }
  }

  private onBankDeleted(name: string): void {
    this.backToHome();
    this.notice('已删除题库', '已删除「' + name + '」的全部题目、图片、错题、收藏与作答记录');
  }

  private switchTab(idx: number): void {
    this.homeTab = idx;
    if (idx === 0 || idx === 1) {
      this.tick++;
    }
  }

  private async openImportPicker(): Promise<void> {
    if (this.busy) {
      return;
    }
    let uris: string[] = [];
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const viewPicker = new picker.DocumentViewPicker(ctx);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      uris = await viewPicker.select(options);
    } catch (e) {
      const err = e as Error;
      const msg = err.message.length > 0 ? err.message : '无法打开文件选择器';
      if (msg.includes('cancel') || msg.includes('取消')) {
        return;
      }
      this.notice('无法选择文件', msg);
      return;
    }
    if (uris === undefined || uris === null || uris.length === 0) {
      return;
    }
    this.busy = true;
    this.busyText = '正在读取并校验题库…';
    await new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, 40);
    });
    let prep: PreparedImport | null = null;
    try {
      prep = await prepareImport(uris[0]);
    } catch (e) {
      const err = e as Error;
      this.busy = false;
      this.notice('导入失败', err.message.length > 0 ? err.message : '无法读取选择的文件');
      return;
    }
    this.busy = false;
    if (prep === null) {
      this.notice('导入失败', '未获取到题库内容');
      return;
    }
    if (prep.fatalError.length > 0) {
      const fatal = prep.fatalError;
      cleanupPrepared(prep);
      this.notice('无法导入', fatal);
      return;
    }
    this.prepared = prep;
    const name = prep.parsed !== null ? prep.parsed.name : '';
    let exists = false;
    try {
      exists = Db.getBankByName(name) !== null;
    } catch (e) {
      exists = false;
    }
    this.existingBank = exists;
    this.showImport = true;
  }

  private async confirmRestore(): Promise<void> {
    const uri = this.restoreUri;
    this.restoreUri = '';
    if (uri.length === 0 || this.busy) {
      return;
    }
    this.busy = true;
    this.busyText = '正在恢复备份…';
    await new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, 40);
    });
    try {
      const summary = await importBackup(uri);
      this.busy = false;
      this.busyText = '';
      this.tick++;
      this.notice('提示', '恢复成功：' + summary);
    } catch (e) {
      const err = e as Error;
      this.busy = false;
      this.busyText = '';
      this.notice('提示', '恢复失败：' + (err.message.length > 0 ? err.message : '备份文件无效'));
    }
  }

  private cancelImport(): void {
    this.showImport = false;
    cleanupPrepared(this.prepared);
    this.prepared = null;
  }

  private confirmImport(rebuild: boolean): void {
    if (this.prepared === null) {
      return;
    }
    const prep = this.prepared;
    const parsed = prep.parsed;
    if (parsed === null) {
      this.cancelImport();
      return;
    }
    this.showImport = false;
    this.busy = true;
    this.busyText = '正在保存题库…';
    try {
      const result: SaveResult = Db.saveBank(parsed, prep.assetSourceDir, rebuild);
      cleanupPrepared(prep);
      this.prepared = null;
      this.tick++;
      this.busy = false;
      let msg = '';
      if (result.created) {
        msg = '已导入「' + result.name + '」：' + result.questions + ' 道题';
      } else if (rebuild) {
        msg = '已覆盖重建「' + result.name + '」：' + result.questions + ' 道题（旧记录已清空）';
      } else {
        msg = '已更新「' + result.name + '」：新增 ' + result.inserted + ' 题，更新 ' + result.updated +
          ' 题，移除 ' + result.removed + ' 题';
      }
      this.notice('导入完成', msg);
    } catch (e) {
      const err = e as Error;
      this.busy = false;
      cleanupPrepared(prep);
      this.prepared = null;
      this.notice('保存失败', err.message.length > 0 ? err.message : '无法保存题库');
    }
  }

  onBackPress(): boolean {
    if (this.busy) {
      return true;
    }
    if (this.restoreUri.length > 0) {
      this.restoreUri = '';
      return true;
    }
    if (this.showNotice) {
      this.showNotice = false;
      return true;
    }
    if (this.showImport) {
      this.cancelImport();
      return true;
    }
    if (this.screen === 5) {
      if (this.examDialog > 0) {
        this.examDialog = 0;
        return true;
      }
      if (this.examSheet) {
        this.examSheet = false;
        return true;
      }
      if (this.examPhase === 0) {
        this.examDialog = 1;
        return true;
      }
      if (this.examPhase === 2) {
        this.examPhase = 1;
        return true;
      }
      this.backToBank();
      return true;
    }
    if (this.screen === 3) {
      if (this.practiceSheet >= 0) {
        this.practiceSheet = -1;
        return true;
      }
      this.backToBank();
      return true;
    }
    if (this.screen === 4) {
      this.backToBank();
      return true;
    }
    if (this.screen === 2) {
      this.navForward = false;
      this.screen = 1;
      return true;
    }
    if (this.screen === 1) {
      this.backToHome();
      return true;
    }
    if (this.screen === 0 && this.homeTab !== 0) {
      this.selectTab(0);
      return true;
    }
    return false;
  }

  @Builder
  tabsRoot() {
    HdsTabs({ controller: this.tabsController, index: this.homeTab }) {
      TabContent() {
        HomeView({
          tick: this.tick,
          dark: this.isDark,
          onOpenBank: (id: number) => {
            this.openBank(id);
          },
          onImport: () => {
            this.openImportPicker();
          }
        })
      }
      .tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.house')).fontColor([palette(this.isDark, this.colorTheme).secondary]),
        selected: new SymbolGlyphModifier($r('sys.symbol.house_fill')).fontColor([palette(this.isDark, this.colorTheme).primary])
      }, '首页').labelStyle({
        selectedColor: palette(this.isDark, this.colorTheme).primary,
        unselectedColor: palette(this.isDark, this.colorTheme).secondary,
        font: { size: 11, weight: FontWeight.Medium }
      }))

      TabContent() {
        StatsView({
          tick: this.tick,
          dark: this.isDark
        })
      }
      .tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.ranking')).fontColor([palette(this.isDark, this.colorTheme).secondary]),
        selected: new SymbolGlyphModifier($r('sys.symbol.ranking_fill')).fontColor([palette(this.isDark, this.colorTheme).primary])
      }, '统计').labelStyle({
        selectedColor: palette(this.isDark, this.colorTheme).primary,
        unselectedColor: palette(this.isDark, this.colorTheme).secondary,
        font: { size: 11, weight: FontWeight.Medium }
      }))

      TabContent() {
        SettingsView({
          dark: this.isDark,
          tick: this.tick,
          onNotice: (title: string, msg: string) => {
            this.notice(title, msg);
          },
          onBusy: (b: boolean, text: string) => {
            this.busy = b;
            this.busyText = text;
          },
          onChanged: () => {
            this.tick++;
          },
          onRestorePicked: (uri: string) => {
            this.restoreUri = uri;
          }
        })
      }
      .tabBar(new BottomTabBarStyle({
        normal: new SymbolGlyphModifier($r('sys.symbol.gearshape')).fontColor([palette(this.isDark, this.colorTheme).secondary]),
        selected: new SymbolGlyphModifier($r('sys.symbol.gearshape_fill')).fontColor([palette(this.isDark, this.colorTheme).primary])
      }, '设置').labelStyle({
        selectedColor: palette(this.isDark, this.colorTheme).primary,
        unselectedColor: palette(this.isDark, this.colorTheme).secondary,
        font: { size: 11, weight: FontWeight.Medium }
      }))
    }
    .width('100%')
    .height('100%')
    .barOverlap(true)
    .barPosition(BarPosition.End)
    .barFloatingStyle({
      barBottomMargin: '20vp',
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      }
    })
    .animationDuration(240)
    .backgroundColor(palette(this.isDark, this.colorTheme).bg)
    .onChange((idx: number) => {
      this.switchTab(idx);
    })
  }

  @Builder
  screenRoot() {
    Stack() {
      Column() {
        this.tabsRoot()
      }
      .width('100%')
      .height('100%')

      Stack() {
        if (this.screen === 1) {
          Column() {
            BankView({
              bankId: this.bankId,
              tick: this.tick,
              dark: this.isDark,
              onBack: () => {
                this.backToHome();
              },
              onPreview: (chapterId: number) => {
                this.openPreview(chapterId);
              },
              onStartPractice: (req: PracticeRequest) => {
                this.openPractice(req);
              },
              onStartRecite: (req: ReciteRequest) => {
                this.openRecite(req);
              },
              onStartExam: (req: ExamRequest) => {
                this.openExam(req);
              },
              onOpenSettings: () => {
                this.openSettingsTab();
              },
              onNotice: (title: string, msg: string) => {
                this.notice(title, msg);
              },
              onDeleted: (name: string) => {
                this.onBankDeleted(name);
              }
            })
          }
          .width('100%')
          .height('100%')
          .backgroundColor(palette(this.isDark, this.colorTheme).bg)
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.translate({ x: this.navForward ? 28 : -28, y: 0 })
              .combine(TransitionEffect.OPACITY)
              .animation({ duration: 240, curve: Curve.EaseOut }),
            TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseIn })
          ))
        } else if (this.screen === 2) {
          Column() {
            QuestionPreviewView({
              bankId: this.bankId,
              chapterId: this.previewChapterId,
              dark: this.isDark,
              bankName: this.activeBankName,
              assetDir: this.activeAssetDir,
              onBack: () => {
                this.navForward = false;
                this.screen = 1;
              }
            })
          }
          .width('100%')
          .height('100%')
          .backgroundColor(palette(this.isDark, this.colorTheme).bg)
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.translate({ x: this.navForward ? 28 : -28, y: 0 })
              .combine(TransitionEffect.OPACITY)
              .animation({ duration: 240, curve: Curve.EaseOut }),
            TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseIn })
          ))
        } else if (this.screen === 3) {
          Column() {
            PracticeView({
              request: this.practiceRequest,
              dark: this.isDark,
              sheetTab: $practiceSheet,
              editing: $practiceEditing,
              onBack: () => {
                this.backToBank();
              }
            })
          }
          .width('100%')
          .height('100%')
          .backgroundColor(palette(this.isDark, this.colorTheme).bg)
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.translate({ x: this.navForward ? 28 : -28, y: 0 })
              .combine(TransitionEffect.OPACITY)
              .animation({ duration: 240, curve: Curve.EaseOut }),
            TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseIn })
          ))
        } else if (this.screen === 4) {
          Column() {
            ReciteView({
              request: this.reciteRequest,
              dark: this.isDark,
              onBack: () => {
                this.backToBank();
              }
            })
          }
          .width('100%')
          .height('100%')
          .backgroundColor(palette(this.isDark, this.colorTheme).bg)
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.translate({ x: this.navForward ? 28 : -28, y: 0 })
              .combine(TransitionEffect.OPACITY)
              .animation({ duration: 240, curve: Curve.EaseOut }),
            TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseIn })
          ))
        } else if (this.screen === 5) {
          Column() {
            ExamView({
              request: this.examRequest,
              dark: this.isDark,
              sheetOpen: $examSheet,
              dialog: $examDialog,
              phase: $examPhase,
              onBack: () => {
                this.backToBank();
              },
              onDataChanged: () => {
                this.tick++;
              }
            })
          }
          .width('100%')
          .height('100%')
          .backgroundColor(palette(this.isDark, this.colorTheme).bg)
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.translate({ x: this.navForward ? 28 : -28, y: 0 })
              .combine(TransitionEffect.OPACITY)
              .animation({ duration: 240, curve: Curve.EaseOut }),
            TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseIn })
          ))
        }
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(this.screen === 0 ? HitTestMode.None : HitTestMode.Default)
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: 760 })
  }

  @Builder
  restoreDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(palette(this.isDark, this.colorTheme).scrim)
        .onClick(() => {
          this.restoreUri = '';
        })
      Column({ space: 12 }) {
        Text('导入恢复备份')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(palette(this.isDark, this.colorTheme).text)
          .width('100%')
        Text('恢复会先清空本机现有全部题库、图片与做题记录，再替换为备份内容。确定继续吗？')
          .fontSize(14)
          .lineHeight(21)
          .fontColor(palette(this.isDark, this.colorTheme).secondary)
          .width('100%')
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.isDark, this.colorTheme).text)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(palette(this.isDark, this.colorTheme).surfaceAlt)
            .border({ width: 1, color: palette(this.isDark, this.colorTheme).border, radius: 10 })
            .borderRadius(10)
            .onClick(() => {
              this.restoreUri = '';
            })
          Text('清空并恢复')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(palette(this.isDark, this.colorTheme).error)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(42)
            .backgroundColor(palette(this.isDark, this.colorTheme).errorContainer)
            .borderRadius(10)
            .onClick(() => {
              this.confirmRestore();
            })
        }
        .width('100%')
        .margin({ top: 6 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(20)
      .backgroundColor(palette(this.isDark, this.colorTheme).surface)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
    .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }))
  }

  build() {
    Stack() {
      this.screenRoot()

      if (this.restoreUri.length > 0) {
        this.restoreDialog()
      }

      if (this.showImport) {
        ImportDialog({
          prepared: this.prepared,
          existingBank: this.existingBank,
          dark: this.isDark,
          onCancel: () => {
            this.cancelImport();
          },
          onConfirm: (rebuild: boolean) => {
            this.confirmImport(rebuild);
          }
        })
      }

      if (this.showNotice) {
        NoticeDialog({
          title: this.noticeTitle,
          message: this.noticeMsg,
          dark: this.isDark,
          onClose: () => {
            this.showNotice = false;
          }
        })
      }

      if (this.busy) {
        Stack() {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(palette(this.isDark, this.colorTheme).scrim)
          Column({ space: 12 }) {
            LoadingProgress()
              .width(44)
              .height(44)
              .color(palette(this.isDark, this.colorTheme).primary)
            Text(this.busyText)
              .fontSize(14)
              .fontColor(palette(this.isDark, this.colorTheme).text)
          }
          .padding({ left: 26, right: 26, top: 22, bottom: 22 })
          .backgroundColor(palette(this.isDark, this.colorTheme).surface)
          .borderRadius(16)
        }
        .width('100%')
        .height('100%')
        .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(palette(this.isDark, this.colorTheme).bg)
    .alignContent(Alignment.Top)
  }
}
