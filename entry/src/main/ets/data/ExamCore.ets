export const EXAM_RUNNING = 0;
export const EXAM_RESULT = 1;
export const EXAM_REVIEW = 2;

export class ExamRequest {
  bankId: number = 0;
  chapterId: number = 0;
  title: string = '';
  count: number = 0;
  shuffle: boolean = true;
  durationMin: number = 0;

  constructor(bankId: number, chapterId: number, title: string, count: number, shuffle: boolean, durationMin: number) {
    this.bankId = bankId;
    this.chapterId = chapterId;
    this.title = title;
    this.count = count;
    this.shuffle = shuffle;
    this.durationMin = durationMin;
  }
}

export class ExamCounts {
  correct: number = 0;
  half: number = 0;
  wrong: number = 0;
  unanswered: number = 0;
  pending: number = 0;
}

export function formatClock(totalSec: number): string {
  const s = totalSec > 0 ? totalSec : 0;
  const m = Math.floor(s / 60);
  const r = s % 60;
  const mm = m < 10 ? ('0' + m.toString()) : m.toString();
  const ss = r < 10 ? ('0' + r.toString()) : r.toString();
  return mm + ':' + ss;
}

export function formatScore(v: number): string {
  const rounded = Math.round(v * 10.0) / 10.0;
  if (rounded === Math.floor(rounded)) {
    return Math.floor(rounded).toString();
  }
  return rounded.toFixed(1);
}
