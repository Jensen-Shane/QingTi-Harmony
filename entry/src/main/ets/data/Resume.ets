export class ResumeData {
  order: string[] = [];
  index: number = 0;
  shuffled: boolean = false;
}

export function resumeKey(bankId: number, chapterId: number): string {
  return 'resume_' + bankId + '_' + chapterId;
}

export function encodeResume(data: ResumeData): string {
  return JSON.stringify(data);
}

export function decodeResume(raw: string | null): ResumeData | null {
  if (raw === null || raw.length === 0) {
    return null;
  }
  try {
    const obj = JSON.parse(raw) as Record<string, Object>;
    const orderRaw = obj['order'] as string[] | undefined;
    if (orderRaw === undefined || !Array.isArray(orderRaw) || orderRaw.length === 0) {
      return null;
    }
    const d = new ResumeData();
    d.order = orderRaw.map((s: string) => String(s));
    const idxRaw = obj['index'] as number | undefined;
    const idx = idxRaw === undefined ? 0 : Number(idxRaw);
    d.index = idx > 0 ? Math.floor(idx) : 0;
    const shRaw = obj['shuffled'] as boolean | undefined;
    d.shuffled = shRaw === true;
    return d;
  } catch (e) {
    return null;
  }
}
