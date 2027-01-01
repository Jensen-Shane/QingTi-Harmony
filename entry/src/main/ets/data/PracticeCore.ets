import { Question, QType } from './Models';

export const RES_CORRECT = 'correct';
export const RES_HALF = 'half';
export const RES_WRONG = 'wrong';
export const RES_LEAK = 'leak';

export function resultScore(result: string): number {
  if (result === RES_CORRECT) {
    return 1.0;
  }
  if (result === RES_HALF) {
    return 0.5;
  }
  return 0.0;
}

export function resultLabel(result: string): string {
  if (result === RES_CORRECT) {
    return '正确';
  }
  if (result === RES_HALF) {
    return '半对';
  }
  if (result === RES_LEAK) {
    return '漏选';
  }
  return '错误';
}

export enum PracticeMode {
  CHAPTER = 'chapter',
  RANDOM = 'random',
  WRONG = 'wrong',
  FAVORITE = 'favorite'
}

export class PracticeRequest {
  bankId: number = 0;
  mode: PracticeMode = PracticeMode.CHAPTER;
  chapterId: number = 0;
  title: string = '';
  count: number = 0;
  resume: boolean = false;
  shuffle: boolean = false;

  constructor(bankId: number, mode: PracticeMode, chapterId: number, title: string,
    count: number, resume: boolean, shuffle: boolean) {
    this.bankId = bankId;
    this.mode = mode;
    this.chapterId = chapterId;
    this.title = title;
    this.count = count;
    this.resume = resume;
    this.shuffle = shuffle;
  }
}

export class ReciteRequest {
  bankId: number = 0;
  chapterId: number = 0;
  title: string = '';
  constructor(bankId: number, chapterId: number, title: string) {
    this.bankId = bankId;
    this.chapterId = chapterId;
    this.title = title;
  }
}

export class Draft {
  selected: string[] = [];
  fillInputs: string[] = [];
  revealed: boolean = false;
  result: string | null = null;
  overridden: boolean = false;
}

export function cloneDraft(d: Draft): Draft {
  const c = new Draft();
  c.selected = d.selected.slice();
  c.fillInputs = d.fillInputs.slice();
  c.revealed = d.revealed;
  c.result = d.result;
  c.overridden = d.overridden;
  return c;
}

export function initialDraft(q: Question): Draft {
  const d = new Draft();
  if (q.type === QType.FILL) {
    for (let i = 0; i < q.fillAnswers.length; i++) {
      d.fillInputs.push('');
    }
  }
  return d;
}

export function draftTouched(d: Draft | undefined): boolean {
  if (d === undefined) {
    return false;
  }
  if (d.selected.length > 0) {
    return true;
  }
  for (let i = 0; i < d.fillInputs.length; i++) {
    if (d.fillInputs[i].trim().length > 0) {
      return true;
    }
  }
  return false;
}

function normalizeFill(raw: string): string {
  let out = '';
  for (let i = 0; i < raw.length; i++) {
    let c = raw.charCodeAt(i);
    if (c === 12288) {
      continue;
    }
    if (c >= 65281 && c <= 65374) {
      c = c - 65248;
    }
    if (c <= 32 || c === 160) {
      continue;
    }
    out += String.fromCharCode(c);
  }
  return out.toLowerCase();
}

export function gradeFill(q: Question, inputs: string[]): string {
  for (let i = 0; i < q.fillAnswers.length; i++) {
    const got = normalizeFill(i < inputs.length ? inputs[i] : '');
    const alts = q.fillAnswers[i];
    let ok = false;
    for (let j = 0; j < alts.length; j++) {
      if (normalizeFill(alts[j]) === got) {
        ok = true;
        break;
      }
    }
    if (!ok) {
      return RES_WRONG;
    }
  }
  return RES_CORRECT;
}

export function gradeChoice(q: Question, selected: string[]): string {
  const correct: string[] = q.type === QType.JUDGE ? [q.judgeAnswer === true ? 'A' : 'B'] : q.answerLetters;
  const cs = new Set<string>();
  for (let i = 0; i < correct.length; i++) {
    cs.add(correct[i].substring(0, 1));
  }
  const ss = new Set<string>();
  for (let i = 0; i < selected.length; i++) {
    ss.add(selected[i]);
  }
  let same = cs.size === ss.size;
  if (same) {
    ss.forEach((x: string) => {
      if (!cs.has(x)) {
        same = false;
      }
    });
  }
  if (same) {
    return RES_CORRECT;
  }
  if (q.type === QType.MULTI && ss.size > 0) {
    let subset = true;
    let count = 0;
    ss.forEach((x: string) => {
      count++;
      if (!cs.has(x)) {
        subset = false;
      }
    });
    if (subset && count < cs.size) {
      return RES_LEAK;
    }
  }
  return RES_WRONG;
}

export function optionLettersOf(q: Question): string[] {
  if (q.type === QType.JUDGE) {
    return ['A', 'B'];
  }
  return q.optionLetters();
}

export function optionTextsOf(q: Question): string[] {
  if (q.type === QType.JUDGE) {
    return ['对', '错'];
  }
  return q.options;
}

export function formatPoints(v: number): string {
  if (v === Math.floor(v)) {
    return Math.floor(v).toString();
  }
  return v.toFixed(1);
}

export function shuffledQuestions(qs: Question[]): Question[] {
  const out = qs.slice();
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const tmp = out[i];
    out[i] = out[j];
    out[j] = tmp;
  }
  return out;
}
