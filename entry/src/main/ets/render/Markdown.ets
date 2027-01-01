export enum BlockKind {
  PARAGRAPH = 0,
  HEADING = 1,
  MATH = 2,
  CODE = 3,
  TABLE = 4,
  IMAGE = 5,
  QUOTE = 6,
  LIST_ITEM = 7,
  DIVIDER = 8
}

export class MdBlock {
  kind: BlockKind = BlockKind.PARAGRAPH;
  text: string = '';
  level: number = 0;
  header: string[] = [];
  aligns: number[] = [];
  rows: string[][] = [];
  src: string = '';
  alt: string = '';
  marker: string = '';
  codeLang: string = '';

  constructor(kind: BlockKind) {
    this.kind = kind;
  }
}

export enum InlineKind {
  TEXT = 0,
  FORMULA = 1,
  IMAGE = 2
}

export class InlineToken {
  kind: InlineKind = InlineKind.TEXT;
  text: string = '';
  bold: boolean = false;
  italic: boolean = false;
  strike: boolean = false;
  code: boolean = false;
  latex: string = '';
  display: boolean = false;
  src: string = '';
  alt: string = '';

  constructor(kind: InlineKind) {
    this.kind = kind;
  }
}

const IMAGE_LINE_REGEX = /^!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)$/;
const IMAGE_INLINE_REGEX = /^!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)/;
const LINK_INLINE_REGEX = /^\[([^\]]*)\]\(([^)]*)\)/;
const HEADING_REGEX = /^(#{1,6})\s+(.*)$/;
const LIST_REGEX = /^(\s*)([-*+]|\d+\.)\s+(.*)$/;

function normalizeNewlines(md: string): string {
  let s = md;
  if (s.length > 0 && s.charCodeAt(0) === 0xFEFF) {
    s = s.substring(1);
  }
  return s.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
}

export function splitTableRow(line: string): string[] {
  let s = line.trim();
  if (s.startsWith('|')) {
    s = s.substring(1);
  }
  if (s.endsWith('|')) {
    s = s.substring(0, s.length - 1);
  }
  const cells: string[] = [];
  let cur = '';
  let i = 0;
  let inMath = false;
  let displayMath = false;
  while (i < s.length) {
    const c = s.charAt(i);
    if (c === '\\' && i + 1 < s.length) {
      cur += c + s.charAt(i + 1);
      i += 2;
      continue;
    }
    if (c === '$') {
      if (i + 1 < s.length && s.charAt(i + 1) === '$') {
        if (!inMath) {
          displayMath = true;
          inMath = true;
        } else if (displayMath) {
          inMath = false;
          displayMath = false;
        }
        cur += '$$';
        i += 2;
        continue;
      }
      if (!displayMath) {
        inMath = !inMath;
      }
      cur += '$';
      i++;
      continue;
    }
    if (c === '|' && !inMath) {
      cells.push(cur.trim());
      cur = '';
      i++;
      continue;
    }
    cur += c;
    i++;
  }
  cells.push(cur.trim());
  return cells;
}

function isTableSeparator(line: string): boolean {
  const t = line.trim();
  if (!t.includes('|') && !t.includes('-')) {
    return false;
  }
  const cells = splitTableRow(t);
  if (cells.length === 0) {
    return false;
  }
  for (const cell of cells) {
    const c = cell.trim();
    if (!/^:?-{3,}:?$/.test(c)) {
      return false;
    }
  }
  return true;
}

function isTableStart(lines: string[], idx: number): boolean {
  if (idx + 1 >= lines.length) {
    return false;
  }
  if (!lines[idx].includes('|')) {
    return false;
  }
  return isTableSeparator(lines[idx + 1]);
}

function tableAlign(cell: string): number {
  const c = cell.trim();
  const left = c.startsWith(':');
  const right = c.endsWith(':');
  if (left && right) {
    return 1;
  }
  if (right) {
    return 2;
  }
  return 0;
}

function isBlockStart(lines: string[], idx: number): boolean {
  const raw = lines[idx];
  const trimmed = raw.trim();
  if (trimmed.length === 0) {
    return true;
  }
  if (trimmed.startsWith('```') || trimmed.startsWith('$$')) {
    return true;
  }
  if (HEADING_REGEX.test(trimmed)) {
    return true;
  }
  if (trimmed === '---' || trimmed === '***' || trimmed === '___') {
    return true;
  }
  if (trimmed.startsWith('>')) {
    return true;
  }
  if (LIST_REGEX.test(raw)) {
    return true;
  }
  if (IMAGE_LINE_REGEX.test(trimmed)) {
    return true;
  }
  if (isTableStart(lines, idx)) {
    return true;
  }
  return false;
}

export function parseMarkdown(md: string): MdBlock[] {
  const lines = normalizeNewlines(md).split('\n');
  const blocks: MdBlock[] = [];
  let i = 0;
  while (i < lines.length) {
    const raw = lines[i];
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      i++;
      continue;
    }

    // 围栏代码块
    if (trimmed.startsWith('```')) {
      const lang = trimmed.substring(3).trim();
      const codeLines: string[] = [];
      i++;
      while (i < lines.length) {
        const t = lines[i].trim();
        if (t.startsWith('```')) {
          i++;
          break;
        }
        codeLines.push(lines[i]);
        i++;
      }
      const b = new MdBlock(BlockKind.CODE);
      b.text = codeLines.join('\n');
      b.codeLang = lang;
      blocks.push(b);
      continue;
    }

    // 块级公式
    if (trimmed.startsWith('$$')) {
      let content = trimmed.substring(2);
      if (content.endsWith('$$') && content.length >= 2) {
        const b = new MdBlock(BlockKind.MATH);
        b.text = content.substring(0, content.length - 2).trim();
        blocks.push(b);
        i++;
        continue;
      }
      const mathLines: string[] = [];
      if (content.trim().length > 0) {
        mathLines.push(content);
      }
      i++;
      while (i < lines.length) {
        const line = lines[i];
        const t = line.trim();
        if (t.endsWith('$$')) {
          const body = line.substring(0, line.lastIndexOf('$$')).trim();
          if (body.length > 0) {
            mathLines.push(body);
          }
          i++;
          break;
        }
        mathLines.push(line);
        i++;
      }
      const b = new MdBlock(BlockKind.MATH);
      b.text = mathLines.join('\n').trim();
      blocks.push(b);
      continue;
    }

    const hm = HEADING_REGEX.exec(trimmed);
    if (hm !== null) {
      const b = new MdBlock(BlockKind.HEADING);
      b.level = hm[1].length;
      b.text = hm[2].trim();
      blocks.push(b);
      i++;
      continue;
    }

    if (trimmed === '---' || trimmed === '***' || trimmed === '___') {
      blocks.push(new MdBlock(BlockKind.DIVIDER));
      i++;
      continue;
    }

    if (isTableStart(lines, i)) {
      const header = splitTableRow(lines[i]);
      const sepCells = splitTableRow(lines[i + 1]);
      const aligns: number[] = [];
      for (let ci = 0; ci < header.length; ci++) {
        aligns.push(ci < sepCells.length ? tableAlign(sepCells[ci]) : 0);
      }
      const rows: string[][] = [];
      i += 2;
      while (i < lines.length) {
        const t = lines[i].trim();
        if (t.length === 0 || !lines[i].includes('|')) {
          break;
        }
        const cells = splitTableRow(lines[i]);
        while (cells.length < header.length) {
          cells.push('');
        }
        if (cells.length > header.length) {
          cells.length = header.length;
        }
        rows.push(cells);
        i++;
      }
      const b = new MdBlock(BlockKind.TABLE);
      b.header = header;
      b.aligns = aligns;
      b.rows = rows;
      blocks.push(b);
      continue;
    }

    const im = IMAGE_LINE_REGEX.exec(trimmed);
    if (im !== null) {
      const b = new MdBlock(BlockKind.IMAGE);
      b.alt = im[1];
      b.src = im[2];
      blocks.push(b);
      i++;
      continue;
    }

    if (trimmed.startsWith('>')) {
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        let t = lines[i].trim().substring(1);
        if (t.startsWith(' ')) {
          t = t.substring(1);
        }
        quoteLines.push(t);
        i++;
      }
      const b = new MdBlock(BlockKind.QUOTE);
      b.text = quoteLines.join('\n');
      blocks.push(b);
      continue;
    }

    const lm = LIST_REGEX.exec(raw);
    if (lm !== null) {
      const b = new MdBlock(BlockKind.LIST_ITEM);
      const rawMarker = lm[2];
      b.marker = (rawMarker === '-' || rawMarker === '*' || rawMarker === '+') ? '•' : rawMarker;
      b.text = lm[3];
      blocks.push(b);
      i++;
      continue;
    }

    // 普通段落：一直收集到空行或下一个块起始
    const paraLines: string[] = [];
    while (i < lines.length && lines[i].trim().length > 0) {
      if (paraLines.length > 0 && isBlockStart(lines, i)) {
        break;
      }
      paraLines.push(lines[i].trim());
      i++;
    }
    const p = new MdBlock(BlockKind.PARAGRAPH);
    p.text = paraLines.join('\n');
    blocks.push(p);
  }
  return blocks;
}

class TextState {
  bold: boolean = false;
  italic: boolean = false;
  strike: boolean = false;
}

export function parseInline(text: string): InlineToken[] {
  const tokens: InlineToken[] = [];
  const state = new TextState();
  let buf = '';

  const flush = (): void => {
    if (buf.length > 0) {
      const t = new InlineToken(InlineKind.TEXT);
      t.text = buf;
      t.bold = state.bold;
      t.italic = state.italic;
      t.strike = state.strike;
      tokens.push(t);
      buf = '';
    }
  };

  let i = 0;
  while (i < text.length) {
    const c = text.charAt(i);
    if (c === '\\' && i + 1 < text.length) {
      buf += text.charAt(i + 1);
      i += 2;
      continue;
    }
    if (c === '`') {
      const end = text.indexOf('`', i + 1);
      if (end > i + 1) {
        flush();
        const t = new InlineToken(InlineKind.TEXT);
        t.text = text.substring(i + 1, end);
        t.code = true;
        t.bold = state.bold;
        t.italic = state.italic;
        t.strike = state.strike;
        tokens.push(t);
        i = end + 1;
        continue;
      }
      buf += c;
      i++;
      continue;
    }
    if (c === '!' && i + 1 < text.length && text.charAt(i + 1) === '[') {
      const rest = text.substring(i);
      const m = IMAGE_INLINE_REGEX.exec(rest);
      if (m !== null) {
        flush();
        const t = new InlineToken(InlineKind.IMAGE);
        t.alt = m[1];
        t.src = m[2];
        tokens.push(t);
        i += m[0].length;
        continue;
      }
    }
    if (c === '[') {
      const rest = text.substring(i);
      const m = LINK_INLINE_REGEX.exec(rest);
      if (m !== null) {
        buf += m[1];
        i += m[0].length;
        continue;
      }
    }
    if (c === '$') {
      if (i + 1 < text.length && text.charAt(i + 1) === '$') {
        const end = text.indexOf('$$', i + 2);
        if (end > i + 2) {
          flush();
          const t = new InlineToken(InlineKind.FORMULA);
          t.latex = text.substring(i + 2, end).trim();
          t.display = true;
          tokens.push(t);
          i = end + 2;
          continue;
        }
        buf += '$$';
        i += 2;
        continue;
      }
      let j = i + 1;
      let found = -1;
      while (j < text.length) {
        const ch = text.charAt(j);
        if (ch === '\\') {
          j += 2;
          continue;
        }
        if (ch === '$') {
          found = j;
          break;
        }
        j++;
      }
      if (found > i + 1) {
        const latex = text.substring(i + 1, found);
        if (latex.trim().length > 0) {
          flush();
          const t = new InlineToken(InlineKind.FORMULA);
          t.latex = latex.trim();
          t.display = false;
          tokens.push(t);
          i = found + 1;
          continue;
        }
      }
      buf += '$';
      i++;
      continue;
    }
    if (c === '*' && i + 1 < text.length && text.charAt(i + 1) === '*') {
      flush();
      state.bold = !state.bold;
      i += 2;
      continue;
    }
    if (c === '~' && i + 1 < text.length && text.charAt(i + 1) === '~') {
      flush();
      state.strike = !state.strike;
      i += 2;
      continue;
    }
    if (c === '*') {
      flush();
      state.italic = !state.italic;
      i++;
      continue;
    }
    buf += c;
    i++;
  }
  flush();
  return tokens;
}

export function estimatePlainText(md: string): string {
  let s = md;
  s = s.replace(/\$\$[\s\S]*?\$\$/g, 'MMMM');
  s = s.replace(/\$[^$\n]+\$/g, 'MM');
  s = s.replace(/!\[[^\]]*\]\([^)]*\)/g, '');
  s = s.replace(/\[([^\]]*)\]\([^)]*\)/g, '$1');
  s = s.replace(/[*_~`]/g, '');
  s = s.replace(/\\/g, '');
  return s;
}
