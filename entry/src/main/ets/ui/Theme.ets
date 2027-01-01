import { QType } from '../data/Models';

export interface Palette {
  bg: string;
  surface: string;
  surfaceAlt: string;
  text: string;
  secondary: string;
  tertiary: string;
  divider: string;
  primary: string;
  onPrimary: string;
  primaryContainer: string;
  onPrimaryContainer: string;
  success: string;
  error: string;
  warning: string;
  codeBg: string;
  tableHeader: string;
  tableStripe: string;
  border: string;
  scrim: string;
  chipBg: string;
  secondaryContainer: string;
  onSecondaryContainer: string;
  tertiaryAccent: string;
  onTertiary: string;
  tertiaryContainer: string;
  onTertiaryContainer: string;
  errorContainer: string;
  onErrorContainer: string;
  onError: string;
}

/** 可选配色名称，顺序与 LIGHT_THEMES / DARK_THEMES 一致 */
export const COLOR_THEME_NAMES: string[] = ['晴空蓝', '松石青', '森野绿', '落日橙', '烟霞紫', '绯樱粉'];
export const COLOR_THEME_COUNT: number = 6;

interface LightRecipe {
  bg: string;
  surfaceAlt: string;
  text: string;
  secondary: string;
  tertiary: string;
  divider: string;
  primary: string;
  primaryContainer: string;
  onPrimaryContainer: string;
  codeBg: string;
  tableHeader: string;
  tableStripe: string;
  border: string;
  chipBg: string;
  secondaryContainer: string;
  onSecondaryContainer: string;
  tertiaryAccent: string;
  tertiaryContainer: string;
  onTertiaryContainer: string;
}

interface DarkRecipe {
  bg: string;
  surface: string;
  surfaceAlt: string;
  text: string;
  secondary: string;
  tertiary: string;
  divider: string;
  primary: string;
  onPrimary: string;
  primaryContainer: string;
  onPrimaryContainer: string;
  codeBg: string;
  tableHeader: string;
  tableStripe: string;
  border: string;
  chipBg: string;
  secondaryContainer: string;
  onSecondaryContainer: string;
  tertiaryAccent: string;
  tertiaryContainer: string;
  onTertiaryContainer: string;
}

function makeLight(r: LightRecipe): Palette {
  return {
    bg: r.bg,
    surface: '#FFFFFF',
    surfaceAlt: r.surfaceAlt,
    text: r.text,
    secondary: r.secondary,
    tertiary: r.tertiary,
    divider: r.divider,
    primary: r.primary,
    onPrimary: '#FFFFFF',
    primaryContainer: r.primaryContainer,
    onPrimaryContainer: r.onPrimaryContainer,
    success: '#1F8A4C',
    error: '#E84026',
    warning: '#C56A00',
    codeBg: r.codeBg,
    tableHeader: r.tableHeader,
    tableStripe: r.tableStripe,
    border: r.border,
    scrim: '#66000000',
    chipBg: r.chipBg,
    secondaryContainer: r.secondaryContainer,
    onSecondaryContainer: r.onSecondaryContainer,
    tertiaryAccent: r.tertiaryAccent,
    onTertiary: '#FFFFFF',
    tertiaryContainer: r.tertiaryContainer,
    onTertiaryContainer: r.onTertiaryContainer,
    errorContainer: '#FFE2DC',
    onErrorContainer: '#9A1F0F',
    onError: '#FFFFFF'
  };
}

function makeDark(r: DarkRecipe): Palette {
  return {
    bg: r.bg,
    surface: r.surface,
    surfaceAlt: r.surfaceAlt,
    text: r.text,
    secondary: r.secondary,
    tertiary: r.tertiary,
    divider: r.divider,
    primary: r.primary,
    onPrimary: r.onPrimary,
    primaryContainer: r.primaryContainer,
    onPrimaryContainer: r.onPrimaryContainer,
    success: '#4BC27A',
    error: '#FF6B57',
    warning: '#F0A33A',
    codeBg: r.codeBg,
    tableHeader: r.tableHeader,
    tableStripe: r.tableStripe,
    border: r.border,
    scrim: '#99000000',
    chipBg: r.chipBg,
    secondaryContainer: r.secondaryContainer,
    onSecondaryContainer: r.onSecondaryContainer,
    tertiaryAccent: r.tertiaryAccent,
    onTertiary: '#1A1F26',
    tertiaryContainer: r.tertiaryContainer,
    onTertiaryContainer: r.onTertiaryContainer,
    errorContainer: '#4A1F1A',
    onErrorContainer: '#FFB4A8',
    onError: '#1A1F26'
  };
}

const LIGHT_THEMES: Palette[] = [
  makeLight({
    bg: '#F1F3F5', surfaceAlt: '#F5F7FA', text: '#182431', secondary: '#5E6772', tertiary: '#8A929C',
    divider: '#E5E8EB', primary: '#0A59F7', primaryContainer: '#E6EEFF', onPrimaryContainer: '#0A3FA8',
    codeBg: '#F0F2F5', tableHeader: '#EDF2FC', tableStripe: '#FAFBFD', border: '#D9DEE5',
    chipBg: '#EDF1F7', secondaryContainer: '#E3E9F2', onSecondaryContainer: '#334155',
    tertiaryAccent: '#C56A00', tertiaryContainer: '#FFEAC7', onTertiaryContainer: '#7A4A00'
  }),
  makeLight({
    bg: '#EEF5F5', surfaceAlt: '#F4F9F9', text: '#152628', secondary: '#56676A', tertiary: '#839598',
    divider: '#E1EBEB', primary: '#0C8A84', primaryContainer: '#D8F2EF', onPrimaryContainer: '#07534F',
    codeBg: '#EDF5F5', tableHeader: '#E0F3F1', tableStripe: '#F8FCFC', border: '#D2E2E1',
    chipBg: '#E6F2F1', secondaryContainer: '#D9ECEA', onSecondaryContainer: '#214D4A',
    tertiaryAccent: '#C56A00', tertiaryContainer: '#FFEAC7', onTertiaryContainer: '#7A4A00'
  }),
  makeLight({
    bg: '#F0F5F0', surfaceAlt: '#F6FAF6', text: '#18261C', secondary: '#586A5E', tertiary: '#84968A',
    divider: '#E3ECE5', primary: '#237A50', primaryContainer: '#DAF1E3', onPrimaryContainer: '#0B4A2C',
    codeBg: '#EFF5F0', tableHeader: '#E2F4E9', tableStripe: '#F9FCFA', border: '#D3E2D7',
    chipBg: '#E7F1EA', secondaryContainer: '#DAEDE2', onSecondaryContainer: '#204A34',
    tertiaryAccent: '#C56A00', tertiaryContainer: '#FFEAC7', onTertiaryContainer: '#7A4A00'
  }),
  makeLight({
    bg: '#F8F3EE', surfaceAlt: '#FCF8F3', text: '#2A211A', secondary: '#6E5F53', tertiary: '#998879',
    divider: '#EFE5DA', primary: '#C0521A', primaryContainer: '#FFE8D8', onPrimaryContainer: '#7A2E08',
    codeBg: '#F7F0E9', tableHeader: '#FDECE0', tableStripe: '#FEFBF8', border: '#E4D5C6',
    chipBg: '#F5ECE2', secondaryContainer: '#F5E3D2', onSecondaryContainer: '#603F25',
    tertiaryAccent: '#B07A00', tertiaryContainer: '#FFEFC2', onTertiaryContainer: '#6B4500'
  }),
  makeLight({
    bg: '#F5F2FA', surfaceAlt: '#FAF8FD', text: '#211A2E', secondary: '#665C77', tertiary: '#9186A3',
    divider: '#E9E3F2', primary: '#6A4BE0', primaryContainer: '#ECE6FF', onPrimaryContainer: '#38218F',
    codeBg: '#F2EEFA', tableHeader: '#EFE9FF', tableStripe: '#FCFAFF', border: '#DCD3EB',
    chipBg: '#EFEAF7', secondaryContainer: '#E6E0F5', onSecondaryContainer: '#443369',
    tertiaryAccent: '#C56A00', tertiaryContainer: '#FFEAC7', onTertiaryContainer: '#7A4A00'
  }),
  makeLight({
    bg: '#F9F1F4', surfaceAlt: '#FDF7F9', text: '#2B1D23', secondary: '#6F5B64', tertiary: '#9A858E',
    divider: '#F0E3E9', primary: '#C63D6B', primaryContainer: '#FFE3EC', onPrimaryContainer: '#741438',
    codeBg: '#F8EFF3', tableHeader: '#FDE8F0', tableStripe: '#FFFAFC', border: '#E8D5DD',
    chipBg: '#F6E9EE', secondaryContainer: '#F4DDE6', onSecondaryContainer: '#612A42',
    tertiaryAccent: '#C56A00', tertiaryContainer: '#FFEAC7', onTertiaryContainer: '#7A4A00'
  })
];

const DARK_THEMES: Palette[] = [
  makeDark({
    bg: '#101418', surface: '#1A1F26', surfaceAlt: '#222932', text: '#E8EAED', secondary: '#A9B1BC', tertiary: '#7C8591',
    divider: '#2B333D', primary: '#4C8EFF', onPrimary: '#FFFFFF', primaryContainer: '#1B335C', onPrimaryContainer: '#A9C7FF',
    codeBg: '#242B34', tableHeader: '#1E2A3D', tableStripe: '#1D242D', border: '#333C47',
    chipBg: '#252D37', secondaryContainer: '#2A3646', onSecondaryContainer: '#C7D5E8',
    tertiaryAccent: '#F0A33A', tertiaryContainer: '#46331A', onTertiaryContainer: '#FFD08A'
  }),
  makeDark({
    bg: '#0C1516', surface: '#152122', surfaceAlt: '#1D2C2D', text: '#E7EFF0', secondary: '#A7B8BA', tertiary: '#7C9194',
    divider: '#293A3C', primary: '#3ED5C8', onPrimary: '#003733', primaryContainer: '#0D4945', onPrimaryContainer: '#9EF2E9',
    codeBg: '#1B292A', tableHeader: '#143431', tableStripe: '#192627', border: '#314548',
    chipBg: '#203233', secondaryContainer: '#213F3D', onSecondaryContainer: '#B8E8E2',
    tertiaryAccent: '#F0A33A', tertiaryContainer: '#46331A', onTertiaryContainer: '#FFD08A'
  }),
  makeDark({
    bg: '#0E1611', surface: '#17221A', surfaceAlt: '#202E24', text: '#E8F0E9', secondary: '#A8B9AC', tertiary: '#7E9384',
    divider: '#2B3D31', primary: '#63C98C', onPrimary: '#07351C', primaryContainer: '#174A2E', onPrimaryContainer: '#B4F0CE',
    codeBg: '#1C2A20', tableHeader: '#173826', tableStripe: '#1B2820', border: '#33483A',
    chipBg: '#223226', secondaryContainer: '#24402F', onSecondaryContainer: '#C4E9D1',
    tertiaryAccent: '#F0A33A', tertiaryContainer: '#46331A', onTertiaryContainer: '#FFD08A'
  }),
  makeDark({
    bg: '#17120E', surface: '#221B15', surfaceAlt: '#2D241C', text: '#F1E9E1', secondary: '#BCAD9F', tertiary: '#917F71',
    divider: '#3B2F25', primary: '#FF9B61', onPrimary: '#4C1D00', primaryContainer: '#4D2A13', onPrimaryContainer: '#FFD2B8',
    codeBg: '#281F18', tableHeader: '#3A2517', tableStripe: '#251E18', border: '#48392D',
    chipBg: '#31261D', secondaryContainer: '#3A2D22', onSecondaryContainer: '#EBD5C2',
    tertiaryAccent: '#F2B84B', tertiaryContainer: '#4B3618', onTertiaryContainer: '#FFE0A3'
  }),
  makeDark({
    bg: '#12101A', surface: '#1C1927', surfaceAlt: '#262231', text: '#ECE8F4', secondary: '#B2A9C2', tertiary: '#857B98',
    divider: '#312B40', primary: '#B3A0FF', onPrimary: '#2B1572', primaryContainer: '#3A2A79', onPrimaryContainer: '#E0D7FF',
    codeBg: '#231F30', tableHeader: '#2A2440', tableStripe: '#1F1C2B', border: '#3E3652',
    chipBg: '#2A2538', secondaryContainer: '#342C4A', onSecondaryContainer: '#D8CCF2',
    tertiaryAccent: '#F0A33A', tertiaryContainer: '#46331A', onTertiaryContainer: '#FFD08A'
  }),
  makeDark({
    bg: '#181014', surface: '#241920', surfaceAlt: '#30222A', text: '#F2E8ED', secondary: '#BEA9B3', tertiary: '#927C87',
    divider: '#3F2C36', primary: '#FF86AD', onPrimary: '#5D0E2C', primaryContainer: '#591F3A', onPrimaryContainer: '#FFD0DF',
    codeBg: '#2A1D24', tableHeader: '#3A2030', tableStripe: '#271C23', border: '#4C3641',
    chipBg: '#33242C', secondaryContainer: '#422A36', onSecondaryContainer: '#F0CFDD',
    tertiaryAccent: '#F0A33A', tertiaryContainer: '#46331A', onTertiaryContainer: '#FFD08A'
  })
];

export function normalizeColorTheme(themeId: number): number {
  const id = Math.floor(themeId);
  if (id >= 0 && id < COLOR_THEME_COUNT) {
    return id;
  }
  return 0;
}

export function palette(dark: boolean, themeId: number = 0): Palette {
  const id = normalizeColorTheme(themeId);
  return dark ? DARK_THEMES[id] : LIGHT_THEMES[id];
}

export interface TypeColors {
  bg: string;
  fg: string;
}

export function typeColors(type: QType, dark: boolean, themeId: number = 0): TypeColors {
  if (type === QType.MULTI) {
    return dark ? { bg: '#3A2858', fg: '#D6B8FF' } : { bg: '#F1E7FF', fg: '#6B3FA0' };
  }
  if (type === QType.JUDGE) {
    return dark ? { bg: '#1D3F2C', fg: '#8DE0AE' } : { bg: '#E4F5EA', fg: '#1F7A4A' };
  }
  if (type === QType.FILL) {
    return dark ? { bg: '#47351D', fg: '#FFD08A' } : { bg: '#FFF2DF', fg: '#A55A00' };
  }
  if (type === QType.ESSAY || type === QType.CALC) {
    return dark ? { bg: '#1C3957', fg: '#9CCBFF' } : { bg: '#E6F1FF', fg: '#1A5FB4' };
  }
  const p = palette(dark, themeId);
  return { bg: p.primaryContainer, fg: p.onPrimaryContainer };
}
