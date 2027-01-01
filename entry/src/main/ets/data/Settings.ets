import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { Db } from './Db';
import { AppEnv } from './AppEnv';
import { COLOR_THEME_COUNT, normalizeColorTheme } from '../ui/Theme';

const KEY_INSTANT = 'settings_instant_feedback';
const KEY_AUTO_REMOVE = 'settings_auto_remove_wrong';
const KEY_AUTO_NEXT = 'settings_auto_next_correct';
const KEY_THEME = 'settings_theme_mode';
const KEY_COLOR_THEME = 'settings_color_theme';
const KEY_FONT = 'settings_font_level';

export const FONT_FACTORS: number[] = [0.9, 1.0, 1.14, 1.28];
export const FONT_LABELS: string[] = ['小', '标准', '大', '超大'];
export const THEME_LABELS: string[] = ['跟随系统', '浅色', '深色'];

export class Settings {
  static instantFeedback: boolean = true;
  static autoRemoveWrong: boolean = false;
  /** 练习时答对后自动跳到下一题 */
  static autoNextOnCorrect: boolean = false;
  /** 0 跟随系统，1 浅色，2 深色 */
  static themeMode: number = 0;
  /** 配色方案 0..COLOR_THEME_COUNT-1，见 COLOR_THEME_NAMES */
  static colorTheme: number = 0;
  /** 0 小，1 标准，2 大，3 超大 */
  static fontLevel: number = 1;
  static systemDark: boolean = false;
  static systemFontScale: number = 1;
  static appContext: common.ApplicationContext | null = null;
  static onThemeChanged: ((dark: boolean) => void) | null = null;
  /** loadContent 完成后才允许调用 setColorMode，避免启动阶段触发配置重入 */
  static systemReady: boolean = false;
  /** 最近一次已应用的应用级色彩模式，null 表示沿用系统默认 */
  private static appliedColorMode: ConfigurationConstant.ColorMode | null = null;
  private static appliedFontScale: number = -1;

  static load(): void {
    Settings.instantFeedback = true;
    Settings.autoRemoveWrong = false;
    Settings.autoNextOnCorrect = false;
    Settings.themeMode = 0;
    Settings.colorTheme = 0;
    Settings.fontLevel = 1;
    try {
      const kv = Db.getKvs([KEY_INSTANT, KEY_AUTO_REMOVE, KEY_AUTO_NEXT, KEY_THEME, KEY_COLOR_THEME, KEY_FONT]);
      const a = kv.get(KEY_INSTANT);
      if (a !== undefined) {
        Settings.instantFeedback = a !== '0';
      }
      const b = kv.get(KEY_AUTO_REMOVE);
      if (b !== undefined) {
        Settings.autoRemoveWrong = b === '1';
      }
      const n = kv.get(KEY_AUTO_NEXT);
      if (n !== undefined) {
        Settings.autoNextOnCorrect = n === '1';
      }
      const t = kv.get(KEY_THEME);
      if (t !== undefined) {
        const v = parseInt(t, 10);
        if (v >= 0 && v <= 2) {
          Settings.themeMode = v;
        }
      }
      const c = kv.get(KEY_COLOR_THEME);
      if (c !== undefined) {
        const v = parseInt(c, 10);
        if (v >= 0 && v < COLOR_THEME_COUNT) {
          Settings.colorTheme = v;
        }
      }
      const f = kv.get(KEY_FONT);
      if (f !== undefined) {
        const v = parseInt(f, 10);
        if (v >= 0 && v < FONT_FACTORS.length) {
          Settings.fontLevel = v;
        }
      }
    } catch (e) {
      Settings.instantFeedback = true;
      Settings.autoRemoveWrong = false;
      Settings.autoNextOnCorrect = false;
      Settings.themeMode = 0;
      Settings.colorTheme = 0;
      Settings.fontLevel = 1;
    }
    Settings.refreshTheme();
  }

  static isDark(): boolean {
    if (Settings.themeMode === 1) {
      return false;
    }
    if (Settings.themeMode === 2) {
      return true;
    }
    return Settings.systemDark;
  }

  /**
   * 只刷新应用内配色与系统栏颜色，不调用 setColorMode。
   * 可在启动阶段和 onConfigurationUpdate 中安全调用，不会触发配置回调循环。
   */
  static refreshTheme(): void {
    const dark = Settings.isDark();
    AppEnv.dark = dark;
    AppStorage.setOrCreate<boolean>('isDark', dark);
    AppStorage.setOrCreate<number>('colorTheme', Settings.colorTheme);
    if (Settings.onThemeChanged !== null) {
      try {
        Settings.onThemeChanged(dark);
      } catch (e) {
        // 忽略窗口外观更新失败
      }
    }
  }

  /**
   * 把用户选择的主题同步到系统颜色模式。仅在 loadContent 之后或用户切换主题时调用。
   * 跟随系统时若本来就没有覆盖过系统模式，则完全不调用，避免多余的配置变更。
   */
  static applySystemColorMode(): void {
    if (Settings.appContext === null || !Settings.systemReady) {
      return;
    }
    let target: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (Settings.themeMode === 1) {
      target = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (Settings.themeMode === 2) {
      target = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    if (Settings.appliedColorMode === target) {
      return;
    }
    if (Settings.themeMode === 0 && Settings.appliedColorMode === null) {
      // 启动时默认就是跟随系统，无需调用 setColorMode(NOT_SET)
      Settings.appliedColorMode = target;
      return;
    }
    // 先记录再调用，防止同步回调重入时重复下发
    Settings.appliedColorMode = target;
    try {
      Settings.appContext.setColorMode(target);
    } catch (e) {
      // 忽略应用深浅色模式设置失败
    }
  }

  /** 系统深浅色变化时由 Ability 调用；只在跟随系统模式下刷新界面 */
  static onSystemColorChanged(dark: boolean): void {
    if (Settings.themeMode !== 0 || Settings.systemDark === dark) {
      return;
    }
    Settings.systemDark = dark;
    Settings.refreshTheme();
  }

  static setThemeMode(mode: number): void {
    if (mode < 0 || mode > 2) {
      return;
    }
    Settings.themeMode = mode;
    try {
      Db.putKv(KEY_THEME, mode.toString());
    } catch (e) {
      // 忽略写入失败
    }
    Settings.refreshTheme();
    Settings.applySystemColorMode();
  }

  static setColorTheme(themeId: number): void {
    const id = normalizeColorTheme(themeId);
    Settings.colorTheme = id;
    try {
      Db.putKv(KEY_COLOR_THEME, id.toString());
    } catch (e) {
      // 忽略写入失败
    }
    Settings.refreshTheme();
  }

  static fontFactor(): number {
    if (Settings.fontLevel >= 0 && Settings.fontLevel < FONT_FACTORS.length) {
      return FONT_FACTORS[Settings.fontLevel];
    }
    return 1.0;
  }

  static applyFontScale(): void {
    if (Settings.appContext === null) {
      return;
    }
    const base = Settings.systemFontScale > 0 ? Settings.systemFontScale : 1;
    const desired = base * Settings.fontFactor();
    if (Settings.appliedFontScale < 0 && Settings.fontLevel === 1 && Math.abs(base - 1) < 0.001) {
      // 系统字号与默认值均为 1.0，无需调用 setFontSizeScale 触发额外配置变更
      Settings.appliedFontScale = 1.0;
      return;
    }
    if (Math.abs(desired - Settings.appliedFontScale) < 0.001) {
      return;
    }
    Settings.appliedFontScale = desired;
    try {
      Settings.appContext.setFontSizeScale(desired);
    } catch (e) {
      // 忽略字体缩放设置失败
    }
  }

  static setFontLevel(level: number): void {
    if (level < 0 || level >= FONT_FACTORS.length) {
      return;
    }
    Settings.fontLevel = level;
    try {
      Db.putKv(KEY_FONT, level.toString());
    } catch (e) {
      // 忽略写入失败
    }
    Settings.applyFontScale();
  }

  static setInstantFeedback(v: boolean): void {
    Settings.instantFeedback = v;
    try {
      Db.putKv(KEY_INSTANT, v ? '1' : '0');
    } catch (e) {
      // 忽略写入失败
    }
  }

  static setAutoRemoveWrong(v: boolean): void {
    Settings.autoRemoveWrong = v;
    try {
      Db.putKv(KEY_AUTO_REMOVE, v ? '1' : '0');
    } catch (e) {
      // 忽略写入失败
    }
  }

  static setAutoNextOnCorrect(v: boolean): void {
    Settings.autoNextOnCorrect = v;
    try {
      Db.putKv(KEY_AUTO_NEXT, v ? '1' : '0');
    } catch (e) {
      // 忽略写入失败
    }
  }
}
