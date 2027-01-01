import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppEnv } from '../data/AppEnv';
import { Db } from '../data/Db';
import { Settings } from '../data/Settings';
import { palette } from '../ui/Theme';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainWin: window.Window | null = null;

  private applyBars(dark: boolean): void {
    if (this.mainWin === null) {
      return;
    }
    try {
      const p = palette(dark, Settings.colorTheme);
      this.mainWin.setWindowSystemBarProperties({
        statusBarColor: p.bg,
        navigationBarColor: p.bg,
        statusBarContentColor: dark ? '#FFFFFF' : '#182431',
        navigationBarContentColor: dark ? '#FFFFFF' : '#182431'
      }).catch(() => {
        // 忽略状态栏文字颜色设置失败
      });
    } catch (e) {
      // 忽略窗口尚未就绪
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppEnv.filesDir = this.context.filesDir;
    AppEnv.cacheDir = this.context.cacheDir;
    try {
      const d = display.getDefaultDisplaySync();
      AppEnv.density = d.densityPixels > 0 ? d.densityPixels : 3;
    } catch (e) {
      AppEnv.density = 3;
    }
    Settings.systemDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const sysFont = this.context.config.fontSizeScale;
    if (sysFont !== undefined && sysFont > 0) {
      Settings.systemFontScale = sysFont;
    }
    Settings.onThemeChanged = (dark: boolean) => {
      this.applyBars(dark);
    };
    Settings.appContext = this.context.getApplicationContext();
    Settings.systemReady = false;
    try {
      Db.init(this.context);
      Settings.load();
      AppEnv.initialized = true;
    } catch (e) {
      const err = e as Error;
      hilog.error(DOMAIN, 'QingTi', 'Db init failed: %{public}s', err.message);
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    // 强制浅色/深色时忽略系统色彩配置，保留真实系统明暗记录，切换到跟随系统时再校准
    if (Settings.themeMode !== 0) {
      return;
    }
    const dark = newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    Settings.onSystemColorChanged(dark);
  }

  onDestroy(): void {
    Settings.systemReady = false;
    Settings.onThemeChanged = null;
    Settings.appContext = null;
    hilog.info(DOMAIN, 'QingTi', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    try {
      this.mainWin = windowStage.getMainWindowSync();
      this.applyBars(Settings.isDark());
    } catch (e) {
      this.mainWin = null;
    }
    // 页面加载前应用非标准字号，保证首帧字号正确
    Settings.applyFontScale();
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'QingTi', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      Settings.systemReady = true;
      Settings.applySystemColorMode();
    });
  }

  onWindowStageDestroy(): void {
    this.mainWin = null;
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
