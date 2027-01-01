import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { Db } from './Db';
import { AppEnv } from './AppEnv';

const KEY_INSTANT = 'settings_instant_feedback';
const KEY_AUTO_REMOVE = 'settings_auto_remove_wrong';
const KEY_THEME = 'settings_theme_mode';
const KEY_FONT = 'settings_font_level';

export const FONT_FACTORS: number[] = [0.9, 1.0, 1.14, 1.28];
export const FONT_LABELS: string[] = ['小', '标准', '大', '超大'];
export const THEME_LABELS: string[] = ['跟随系统', '浅色', '深色'];

export class Settings {
  static instantFeedback: boolean = true;
  static autoRemoveWrong: boolean = false;
  /** 0 跟随系统，1 浅色，2 深色 */
  static themeMode: number = 0;
  /** 0 小，1 标准，2 大，3 超大 */
  static fontLevel: number = 1;
  static systemDark: boolean = false;
  static systemFontScale: number = 1;
  static appContext: common.ApplicationContext | null = null;
  static onThemeChanged: ((dark: boolean) => void) | null = null;

  static load(): void {
    Settings.instantFeedback = true;
    Settings.autoRemoveWrong = false;
    Settings.themeMode = 0;
    Settings.fontLevel = 1;
    try {
      const a = Db.getKv(KEY_INSTANT);
      if (a !== null) {
        Settings.instantFeedback = a !== '0';
      }
      const b = Db.getKv(KEY_AUTO_REMOVE);
      if (b !== null) {
        Settings.autoRemoveWrong = b === '1';
      }
      const t = Db.getKv(KEY_THEME);
      if (t !== null) {
        const v = parseInt(t, 10);
        if (v >= 0 && v <= 2) {
          Settings.themeMode = v;
        }
      }
      const f = Db.getKv(KEY_FONT);
      if (f !== null) {
        const v = parseInt(f, 10);
        if (v >= 0 && v < FONT_FACTORS.length) {
          Settings.fontLevel = v;
        }
      }
    } catch (e) {
      Settings.instantFeedback = true;
      Settings.autoRemoveWrong = false;
      Settings.themeMode = 0;
      Settings.fontLevel = 1;
    }
    Settings.applyTheme();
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

  static applyTheme(): void {
    const dark = Settings.isDark();
    AppEnv.dark = dark;
    AppStorage.setOrCreate<boolean>('isDark', dark);
    if (Settings.appContext !== null) {
      try {
        let mode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
        if (Settings.themeMode === 1) {
          mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
        } else if (Settings.themeMode === 2) {
          mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
        }
        Settings.appContext.setColorMode(mode);
      } catch (e) {
        // 忽略应用深浅色模式设置失败
      }
    }
    if (Settings.onThemeChanged !== null) {
      try {
        Settings.onThemeChanged(dark);
      } catch (e) {
        // 忽略窗口外观更新失败
      }
    }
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
    Settings.applyTheme();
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
    try {
      Settings.appContext.setFontSizeScale(base * Settings.fontFactor());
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
}
