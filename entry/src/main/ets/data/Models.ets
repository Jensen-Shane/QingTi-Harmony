export enum QType {
  SINGLE = 'SINGLE',
  MULTI = 'MULTI',
  JUDGE = 'JUDGE',
  FILL = 'FILL',
  ESSAY = 'ESSAY',
  CALC = 'CALC'
}

export interface QTypeMeta {
  label: string;
  defaultPoints: number;
  isChoice: boolean;
  isSubjective: boolean;
}

const META: Map<QType, QTypeMeta> = new Map<QType, QTypeMeta>();

META.set(QType.SINGLE, { label: '单选', defaultPoints: 2.0, isChoice: true, isSubjective: false });
META.set(QType.MULTI, { label: '多选', defaultPoints: 3.0, isChoice: true, isSubjective: false });
META.set(QType.JUDGE, { label: '判断', defaultPoints: 1.0, isChoice: false, isSubjective: false });
META.set(QType.FILL, { label: '填空', defaultPoints: 2.0, isChoice: false, isSubjective: false });
META.set(QType.ESSAY, { label: '解答', defaultPoints: 10.0, isChoice: false, isSubjective: true });
META.set(QType.CALC, { label: '计算', defaultPoints: 10.0, isChoice: false, isSubjective: true });

export function typeMeta(type: QType): QTypeMeta {
  const m = META.get(type);
  if (m !== undefined) {
    return m;
  }
  return { label: '单选', defaultPoints: 2.0, isChoice: true, isSubjective: false };
}

export function qtypeLabel(type: QType): string {
  return typeMeta(type).label;
}

export function qtypeDefaultPoints(type: QType): number {
  return typeMeta(type).defaultPoints;
}

export function isChoiceType(type: QType): boolean {
  return typeMeta(type).isChoice;
}

export function isSubjectiveType(type: QType): boolean {
  return typeMeta(type).isSubjective;
}

export function parseQType(raw: string): QType | null {
  const s = raw.trim();
  if (s === '单选') {
    return QType.SINGLE;
  }
  if (s === '多选') {
    return QType.MULTI;
  }
  if (s === '判断') {
    return QType.JUDGE;
  }
  if (s === '填空') {
    return QType.FILL;
  }
  if (s === '解答') {
    return QType.ESSAY;
  }
  if (s === '计算') {
    return QType.CALC;
  }
  return null;
}

export function qtypeFromName(name: string): QType {
  if (name === 'MULTI') {
    return QType.MULTI;
  }
  if (name === 'JUDGE') {
    return QType.JUDGE;
  }
  if (name === 'FILL') {
    return QType.FILL;
  }
  if (name === 'ESSAY') {
    return QType.ESSAY;
  }
  if (name === 'CALC') {
    return QType.CALC;
  }
  return QType.SINGLE;
}

export const ALL_TYPES: QType[] = [
  QType.SINGLE, QType.MULTI, QType.JUDGE, QType.FILL, QType.ESSAY, QType.CALC
];

export class Question {
  bankId: number = 0;
  qid: string = '';
  chapterId: number = 0;
  chapterTitle: string = '';
  ord: number = 0;
  type: QType = QType.SINGLE;
  stem: string = '';
  options: string[] = [];
  answerLetters: string[] = [];
  judgeAnswer: boolean | null = null;
  fillAnswers: string[][] = [];
  referenceAnswer: string = '';
  explanation: string = '';
  points: number = 0;

  constructor(bankId: number, qid: string, chapterId: number, chapterTitle: string, ord: number,
    type: QType, stem: string, options: string[], answerLetters: string[], judgeAnswer: boolean | null,
    fillAnswers: string[][], referenceAnswer: string, explanation: string, points: number) {
    this.bankId = bankId;
    this.qid = qid;
    this.chapterId = chapterId;
    this.chapterTitle = chapterTitle;
    this.ord = ord;
    this.type = type;
    this.stem = stem;
    this.options = options;
    this.answerLetters = answerLetters;
    this.judgeAnswer = judgeAnswer;
    this.fillAnswers = fillAnswers;
    this.referenceAnswer = referenceAnswer;
    this.explanation = explanation;
    this.points = points;
  }

  static decode(bankId: number, qid: string, chapterId: number, chapterTitle: string, ord: number,
    type: QType, stem: string, optionsJson: string, answerJson: string,
    explanation: string, points: number): Question {
    let opts: string[] = [];
    try {
      const parsedOpts = JSON.parse(optionsJson) as string[];
      if (Array.isArray(parsedOpts)) {
        opts = parsedOpts.map((s: string) => String(s));
      }
    } catch (e) {
      opts = [];
    }
    let letters: string[] = [];
    let judge: boolean | null = null;
    let fills: string[][] = [];
    let reference = '';
    try {
      const ans = JSON.parse(answerJson) as Record<string, Object>;
      if (type === QType.SINGLE || type === QType.MULTI) {
        const la = ans['letters'] as string[] | undefined;
        if (la !== undefined && Array.isArray(la)) {
          letters = la.map((s: string) => String(s).substring(0, 1));
        }
      } else if (type === QType.JUDGE) {
        judge = ans['judge'] === true;
      } else if (type === QType.FILL) {
        const ba = ans['blanks'] as string[][] | undefined;
        if (ba !== undefined && Array.isArray(ba)) {
          fills = ba.map((arr: string[]) => Array.isArray(arr) ? arr.map((x: string) => String(x)) : []);
        }
      } else {
        const ref = ans['ref'] as string | undefined;
        reference = ref !== undefined ? String(ref) : '';
      }
    } catch (e) {
      letters = [];
      judge = null;
      fills = [];
      reference = '';
    }
    return new Question(bankId, qid, chapterId, chapterTitle, ord, type, stem, opts, letters, judge,
      fills, reference, explanation, points);
  }

  optionLetters(): string[] {
    const out: string[] = [];
    for (let i = 0; i < this.options.length; i++) {
      out.push(String.fromCharCode(65 + i));
    }
    return out;
  }
}

export function encodeOptions(options: string[]): string {
  return JSON.stringify(options);
}

export function encodeAnswer(type: QType, letters: string[], judge: boolean | null,
  fills: string[][], reference: string): string {
  const obj: Record<string, Object> = {};
  if (type === QType.SINGLE || type === QType.MULTI) {
    obj['letters'] = letters;
  } else if (type === QType.JUDGE) {
    obj['judge'] = judge === true;
  } else if (type === QType.FILL) {
    obj['blanks'] = fills;
  } else {
    obj['ref'] = reference;
  }
  return JSON.stringify(obj);
}

export class BankSummary {
  id: number = 0;
  name: string = '';
  assetDir: string = '';
  chapters: number = 0;
  questions: number = 0;
  wrongActive: number = 0;
  favorites: number = 0;
  attempts: number = 0;
  corrects: number = 0;

  constructor(id: number, name: string, assetDir: string, chapters: number, questions: number,
    wrongActive: number, favorites: number, attempts: number, corrects: number) {
    this.id = id;
    this.name = name;
    this.assetDir = assetDir;
    this.chapters = chapters;
    this.questions = questions;
    this.wrongActive = wrongActive;
    this.favorites = favorites;
    this.attempts = attempts;
    this.corrects = corrects;
  }
}

export class ChapterSummary {
  id: number = 0;
  bankId: number = 0;
  title: string = '';
  ord: number = 0;
  questions: number = 0;
  attempts: number = 0;
  corrects: number = 0;

  constructor(id: number, bankId: number, title: string, ord: number, questions: number,
    attempts: number, corrects: number) {
    this.id = id;
    this.bankId = bankId;
    this.title = title;
    this.ord = ord;
    this.questions = questions;
    this.attempts = attempts;
    this.corrects = corrects;
  }
}

export class QState {
  wrong: boolean = false;
  corrected: boolean = false;
  favorite: boolean = false;
  attempts: number = 0;
  corrects: number = 0;
  lastResult: string | null = null;

  constructor(wrong: boolean, corrected: boolean, favorite: boolean, attempts: number,
    corrects: number, lastResult: string | null) {
    this.wrong = wrong;
    this.corrected = corrected;
    this.favorite = favorite;
    this.attempts = attempts;
    this.corrects = corrects;
    this.lastResult = lastResult;
  }
}

export function accuracyOf(attempts: number, corrects: number): number | null {
  if (attempts > 0) {
    return corrects / attempts;
  }
  return null;
}

export function formatPercent(acc: number | null): string {
  if (acc === null) {
    return '';
  }
  return Math.round(acc * 100).toString() + '%';
}
