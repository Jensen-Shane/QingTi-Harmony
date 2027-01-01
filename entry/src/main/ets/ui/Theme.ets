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

const LIGHT: Palette = {
  bg: '#F1F3F5',
  surface: '#FFFFFF',
  surfaceAlt: '#F5F7FA',
  text: '#182431',
  secondary: '#5E6772',
  tertiary: '#8A929C',
  divider: '#E5E8EB',
  primary: '#0A59F7',
  onPrimary: '#FFFFFF',
  primaryContainer: '#E6EEFF',
  onPrimaryContainer: '#0A3FA8',
  success: '#1F8A4C',
  error: '#E84026',
  warning: '#C56A00',
  codeBg: '#F0F2F5',
  tableHeader: '#EDF2FC',
  tableStripe: '#FAFBFD',
  border: '#D9DEE5',
  scrim: '#66000000',
  chipBg: '#EDF1F7',
  secondaryContainer: '#E3E9F2',
  onSecondaryContainer: '#334155',
  tertiaryAccent: '#C56A00',
  onTertiary: '#FFFFFF',
  tertiaryContainer: '#FFEAC7',
  onTertiaryContainer: '#7A4A00',
  errorContainer: '#FFE2DC',
  onErrorContainer: '#9A1F0F',
  onError: '#FFFFFF'
};

const DARK: Palette = {
  bg: '#101418',
  surface: '#1A1F26',
  surfaceAlt: '#222932',
  text: '#E8EAED',
  secondary: '#A9B1BC',
  tertiary: '#7C8591',
  divider: '#2B333D',
  primary: '#4C8EFF',
  onPrimary: '#FFFFFF',
  primaryContainer: '#1B335C',
  onPrimaryContainer: '#A9C7FF',
  success: '#4BC27A',
  error: '#FF6B57',
  warning: '#F0A33A',
  codeBg: '#242B34',
  tableHeader: '#1E2A3D',
  tableStripe: '#1D242D',
  border: '#333C47',
  scrim: '#99000000',
  chipBg: '#252D37',
  secondaryContainer: '#2A3646',
  onSecondaryContainer: '#C7D5E8',
  tertiaryAccent: '#F0A33A',
  onTertiary: '#1A1F26',
  tertiaryContainer: '#46331A',
  onTertiaryContainer: '#FFD08A',
  errorContainer: '#4A1F1A',
  onErrorContainer: '#FFB4A8',
  onError: '#1A1F26'
};

export function palette(dark: boolean): Palette {
  return dark ? DARK : LIGHT;
}

export interface TypeColors {
  bg: string;
  fg: string;
}

export function typeColors(type: QType, dark: boolean): TypeColors {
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
  return dark ? { bg: '#1B335C', fg: '#A9C7FF' } : { bg: '#E6EEFF', fg: '#0A3FA8' };
}
