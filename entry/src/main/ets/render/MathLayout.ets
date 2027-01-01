/* 离线 LaTeX 子集解析 + 原生排版（Canvas 离屏渲染为 PixelMap）。
 * 由 Android 版 MathLayout.kt 移植，坐标单位为 vp。 */

export enum MathFont {
  ITALIC = 0,
  UPRIGHT = 1,
  BOLD = 2,
  TEXT = 3,
  TEXT_BOLD = 4
}

export enum MKind {
  ROW = 0,
  RUN = 1,
  SPACE = 2,
  FRAC = 3,
  SQRT = 4,
  SCRIPTS = 5,
  DELIMITED = 6,
  ACCENT = 7,
  BIGOP = 8,
  UNDEROVER = 9,
  MATRIX = 10
}

export class MNode {
  kind: MKind = MKind.ROW;
  items: MNode[] = [];
  text: string = '';
  font: MathFont = MathFont.UPRIGHT;
  em: number = 0;
  num: MNode | null = null;
  den: MNode | null = null;
  index: MNode | null = null;
  body: MNode | null = null;
  base: MNode | null = null;
  sup: MNode | null = null;
  sub: MNode | null = null;
  open: string = '';
  close: string = '';
  inner: MNode | null = null;
  accentKind: string = '';
  symbol: string = '';
  limits: boolean = false;
  op: MNode | null = null;
  matrixKind: string = '';
  rows: MNode[][] = [];
}

function mRow(items: MNode[]): MNode {
  const n = new MNode();
  n.kind = MKind.ROW;
  n.items = items;
  return n;
}

function mRun(text: string, font: MathFont): MNode {
  const n = new MNode();
  n.kind = MKind.RUN;
  n.text = text;
  n.font = font;
  return n;
}

function mSpace(em: number): MNode {
  const n = new MNode();
  n.kind = MKind.SPACE;
  n.em = em;
  return n;
}

function mFrac(num: MNode, den: MNode): MNode {
  const n = new MNode();
  n.kind = MKind.FRAC;
  n.num = num;
  n.den = den;
  return n;
}

function mSqrt(index: MNode | null, body: MNode): MNode {
  const n = new MNode();
  n.kind = MKind.SQRT;
  n.index = index;
  n.body = body;
  return n;
}

function mScripts(base: MNode, sup: MNode | null, sub: MNode | null): MNode {
  const n = new MNode();
  n.kind = MKind.SCRIPTS;
  n.base = base;
  n.sup = sup;
  n.sub = sub;
  return n;
}

function mDelimited(open: string, close: string, inner: MNode): MNode {
  const n = new MNode();
  n.kind = MKind.DELIMITED;
  n.open = open;
  n.close = close;
  n.inner = inner;
  return n;
}

function mAccent(accentKind: string, body: MNode): MNode {
  const n = new MNode();
  n.kind = MKind.ACCENT;
  n.accentKind = accentKind;
  n.body = body;
  return n;
}

function mBigOp(symbol: string, limits: boolean): MNode {
  const n = new MNode();
  n.kind = MKind.BIGOP;
  n.symbol = symbol;
  n.limits = limits;
  return n;
}

function mUnderOver(op: MNode, sub: MNode | null, sup: MNode | null): MNode {
  const n = new MNode();
  n.kind = MKind.UNDEROVER;
  n.op = op;
  n.sub = sub;
  n.sup = sup;
  return n;
}

function mMatrix(matrixKind: string, rows: MNode[][]): MNode {
  const n = new MNode();
  n.kind = MKind.MATRIX;
  n.matrixKind = matrixKind;
  n.rows = rows;
  return n;
}

function mapOf(entries: string[][]): Map<string, string> {
  const m = new Map<string, string>();
  for (const pair of entries) {
    m.set(pair[0], pair[1]);
  }
  return m;
}

const LOWER_GREEK = mapOf([
  ['alpha', 'α'], ['beta', 'β'], ['gamma', 'γ'], ['delta', 'δ'], ['epsilon', 'ϵ'],
  ['varepsilon', 'ε'], ['zeta', 'ζ'], ['eta', 'η'], ['theta', 'θ'], ['vartheta', 'ϑ'],
  ['iota', 'ι'], ['kappa', 'κ'], ['lambda', 'λ'], ['mu', 'μ'], ['nu', 'ν'], ['xi', 'ξ'],
  ['pi', 'π'], ['varpi', 'ϖ'], ['rho', 'ρ'], ['varrho', 'ϱ'], ['sigma', 'σ'],
  ['varsigma', 'ς'], ['tau', 'τ'], ['upsilon', 'υ'], ['phi', 'ϕ'], ['varphi', 'φ'],
  ['chi', 'χ'], ['psi', 'ψ'], ['omega', 'ω']
]);

const UPPER_GREEK = mapOf([
  ['Gamma', 'Γ'], ['Delta', 'Δ'], ['Theta', 'Θ'], ['Lambda', 'Λ'], ['Xi', 'Ξ'], ['Pi', 'Π'],
  ['Sigma', 'Σ'], ['Upsilon', 'Υ'], ['Phi', 'Φ'], ['Psi', 'Ψ'], ['Omega', 'Ω']
]);

const SYMBOLS = mapOf([
  ['times', '×'], ['cdot', '·'], ['div', '÷'], ['pm', '±'], ['mp', '∓'], ['ast', '∗'],
  ['star', '⋆'], ['le', '≤'], ['leq', '≤'], ['ge', '≥'], ['geq', '≥'], ['ne', '≠'],
  ['neq', '≠'], ['approx', '≈'], ['equiv', '≡'], ['sim', '∼'], ['simeq', '≃'],
  ['cong', '≅'], ['propto', '∝'], ['ll', '≪'], ['gg', '≫'], ['to', '→'],
  ['rightarrow', '→'], ['leftarrow', '←'], ['gets', '←'], ['leftrightarrow', '↔'],
  ['Rightarrow', '⇒'], ['Leftarrow', '⇐'], ['Leftrightarrow', '⇔'], ['implies', '⟹'],
  ['iff', '⟺'], ['mapsto', '↦'], ['uparrow', '↑'], ['downarrow', '↓'], ['nearrow', '↗'],
  ['searrow', '↘'], ['in', '∈'], ['notin', '∉'], ['ni', '∋'], ['subset', '⊂'],
  ['subseteq', '⊆'], ['supset', '⊃'], ['supseteq', '⊇'], ['cup', '∪'], ['cap', '∩'],
  ['bigcup', '⋃'], ['bigcap', '⋂'], ['emptyset', '∅'], ['varnothing', '∅'], ['forall', '∀'],
  ['exists', '∃'], ['nexists', '∄'], ['neg', '¬'], ['lnot', '¬'], ['land', '∧'],
  ['lor', '∨'], ['wedge', '∧'], ['vee', '∨'], ['oplus', '⊕'], ['otimes', '⊗'],
  ['partial', '∂'], ['nabla', '∇'], ['infty', '∞'], ['angle', '∠'], ['perp', '⊥'],
  ['parallel', '∥'], ['triangle', '△'], ['square', '□'], ['prime', '′'], ['circ', '∘'],
  ['bullet', '•'], ['ldots', '…'], ['dots', '…'], ['cdots', '⋯'], ['vdots', '⋮'],
  ['ddots', '⋱'], ['langle', '⟨'], ['rangle', '⟩'], ['lfloor', '⌊'], ['rfloor', '⌋'],
  ['lceil', '⌈'], ['rceil', '⌉'], ['vert', '|'], ['Vert', '‖'], ['lvert', '|'],
  ['rvert', '|'], ['lVert', '‖'], ['rVert', '‖'], ['mid', '|'], ['backslash', '\\'],
  ['hbar', 'ℏ'], ['ell', 'ℓ'], ['Re', 'ℜ'], ['Im', 'ℑ'], ['aleph', 'ℵ'],
  ['therefore', '∴'], ['because', '∵'], ['{', '{'], ['}', '}'], ['$', '$'], ['&', '&'],
  ['_', '_'], ['#', '#'], ['%', '%'], ['|', '‖']
]);

const FUNCTIONS = new Set<string>([
  'sin', 'cos', 'tan', 'cot', 'sec', 'csc', 'arcsin', 'arccos', 'arctan', 'sinh', 'cosh',
  'tanh', 'coth', 'log', 'ln', 'lg', 'exp', 'deg', 'dim', 'ker', 'hom', 'arg', 'mod',
  'bmod', 'pmod'
]);

const RELATIONS = new Set<string>([
  '=', '<', '>', '≤', '≥', '≠', '≈', '≡', '∼', '≃', '≅', '∝', '→', '←', '⇔', '⇒',
  '⇐', '↔', '∈', '∉', '⊂', '⊆', '⊃', '⊇'
]);

const BINARIES = new Set<string>(['+', '−', '±', '∓', '×', '·', '÷', '∪', '∩', '⊕']);

export class MathBox {
  width: number = 0;
  ascent: number = 0;
  descent: number = 0;
  private drawFn: ((ctx: OffscreenCanvasRenderingContext2D, x: number, y: number, color: string) => void) | null =
    null;

  constructor(width: number, ascent: number, descent: number,
    drawFn: ((ctx: OffscreenCanvasRenderingContext2D, x: number, y: number, color: string) => void) | null) {
    this.width = width;
    this.ascent = ascent;
    this.descent = descent;
    this.drawFn = drawFn;
  }

  height(): number {
    return this.ascent + this.descent;
  }

  draw(ctx: OffscreenCanvasRenderingContext2D, x: number, y: number, color: string): void {
    if (this.drawFn !== null) {
      this.drawFn(ctx, x, y, color);
    }
  }
}

let meterCtx: OffscreenCanvasRenderingContext2D | null = null;

function getMeter(): OffscreenCanvasRenderingContext2D {
  if (meterCtx === null) {
    const canvas = new OffscreenCanvas(8, 8);
    meterCtx = canvas.getContext('2d', new RenderingContextSettings(true));
  }
  return meterCtx;
}

function fontString(font: MathFont, size: number): string {
  if (font === MathFont.ITALIC) {
    return 'italic ' + size + 'vp serif';
  }
  if (font === MathFont.BOLD) {
    return 'bold ' + size + 'vp serif';
  }
  if (font === MathFont.TEXT) {
    return size + 'vp sans-serif';
  }
  if (font === MathFont.TEXT_BOLD) {
    return 'bold ' + size + 'vp sans-serif';
  }
  return size + 'vp serif';
}

function measureText(text: string, font: MathFont, size: number): number[] {
  const ctx = getMeter();
  ctx.font = fontString(font, size);
  const m = ctx.measureText(text);
  const w = m.width;
  let asc = Math.abs(m.fontBoundingBoxAscent);
  let desc = Math.abs(m.fontBoundingBoxDescent);
  if (!(asc > 0) || !isFinite(asc)) {
    asc = size * 0.78;
  }
  if (!(desc > 0) || !isFinite(desc)) {
    desc = size * 0.22;
  }
  return [w, asc, desc];
}

export function measureTextWidth(text: string, sizeVp: number, bold: boolean): number {
  const ctx = getMeter();
  ctx.font = bold ? ('bold ' + sizeVp + 'vp sans-serif') : (sizeVp + 'vp sans-serif');
  const m = ctx.measureText(text);
  return m.width;
}

function setDrawFont(ctx: OffscreenCanvasRenderingContext2D, font: MathFont, size: number): void {
  ctx.font = fontString(font, size);
  ctx.textAlign = 'left';
  ctx.textBaseline = 'alphabetic';
}

function drawRun(ctx: OffscreenCanvasRenderingContext2D, text: string, x: number, y: number,
  color: string, font: MathFont, size: number): void {
  ctx.fillStyle = color;
  setDrawFont(ctx, font, size);
  ctx.fillText(text, x, y);
}

function strokeLine(ctx: OffscreenCanvasRenderingContext2D, x1: number, y1: number, x2: number,
  y2: number, color: string, width: number, cap: CanvasLineCap): void {
  ctx.strokeStyle = color;
  ctx.lineWidth = width;
  ctx.lineCap = cap;
  ctx.beginPath();
  ctx.moveTo(x1, y1);
  ctx.lineTo(x2, y2);
  ctx.stroke();
}

function fillCircle(ctx: OffscreenCanvasRenderingContext2D, cx: number, cy: number, r: number,
  color: string): void {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.arc(cx, cy, r, 0, Math.PI * 2);
  ctx.fill();
}

enum TK {
  CMD = 0,
  CHAR = 1,
  LBR = 2,
  RBR = 3,
  SUP = 4,
  SUB = 5,
  AMP = 6,
  TEXT = 7,
  TEXT_BOLD = 8,
  OPNAME = 9
}

class Tok {
  k: TK = TK.CHAR;
  s: string = '';

  constructor(k: TK, s: string) {
    this.k = k;
    this.s = s;
  }
}

class LatexLexer {
  private s: string = '';
  private i: number = 0;
  private len: number = 0;

  constructor(src: string) {
    this.s = src;
    this.len = src.length;
  }

  private rawGroup(): string {
    while (this.i < this.len && /\s/.test(this.s.charAt(this.i))) {
      this.i++;
    }
    if (this.i >= this.len) {
      return '';
    }
    if (this.s.charAt(this.i) === '{') {
      this.i++;
      let depth = 1;
      let sb = '';
      while (this.i < this.len && depth > 0) {
        const c = this.s.charAt(this.i);
        if (c === '\\' && this.i + 1 < this.len) {
          sb += c + this.s.charAt(this.i + 1);
          this.i += 2;
          continue;
        }
        if (c === '{') {
          depth++;
          sb += c;
          this.i++;
          continue;
        }
        if (c === '}') {
          depth--;
          if (depth === 0) {
            this.i++;
            break;
          }
          sb += c;
          this.i++;
          continue;
        }
        sb += c;
        this.i++;
      }
      return sb.replace(/~/g, ' ')
        .replace(/\\\{/g, '{').replace(/\\\}/g, '}').replace(/\\%/g, '%')
        .replace(/\\\$/g, '$').replace(/\\&/g, '&').replace(/\\_/g, '_').replace(/\\#/g, '#');
    }
    const c = this.s.charAt(this.i);
    this.i++;
    return c;
  }

  lex(): Tok[] {
    const out: Tok[] = [];
    let i = 0;
    const len = this.s.length;
    this.i = 0;
    this.len = len;
    while (i < len) {
      const c = this.s.charAt(i);
      if (/\s/.test(c)) {
        i++;
        continue;
      }
      if (c === '%') {
        while (i < len && this.s.charAt(i) !== '\n') {
          i++;
        }
        continue;
      }
      if (c === '\\') {
        i++;
        if (i >= len) {
          break;
        }
        if (/[A-Za-z]/.test(this.s.charAt(i))) {
          const st = i;
          while (i < len && /[A-Za-z]/.test(this.s.charAt(i))) {
            i++;
          }
          const name = this.s.substring(st, i);
          this.i = i;
          if (name === 'text' || name === 'mbox' || name === 'textrm') {
            out.push(new Tok(TK.TEXT, this.rawGroup()));
            i = this.i;
          } else if (name === 'textbf') {
            out.push(new Tok(TK.TEXT_BOLD, this.rawGroup()));
            i = this.i;
          } else if (name === 'operatorname') {
            out.push(new Tok(TK.OPNAME, this.rawGroup()));
            i = this.i;
          } else if (name === 'begin' || name === 'end') {
            out.push(new Tok(TK.CMD, name + ':' + this.rawGroup().trim()));
            i = this.i;
          } else {
            out.push(new Tok(TK.CMD, name));
          }
        } else {
          const ch = this.s.charAt(i);
          i++;
          out.push(new Tok(TK.CMD, ch));
        }
        continue;
      }
      if (c === '{') {
        out.push(new Tok(TK.LBR, '{'));
        i++;
      } else if (c === '}') {
        out.push(new Tok(TK.RBR, '}'));
        i++;
      } else if (c === '^') {
        out.push(new Tok(TK.SUP, '^'));
        i++;
      } else if (c === '_') {
        out.push(new Tok(TK.SUB, '_'));
        i++;
      } else if (c === '&') {
        out.push(new Tok(TK.AMP, '&'));
        i++;
      } else {
        out.push(new Tok(TK.CHAR, c));
        i++;
      }
    }
    return out;
  }
}

class LatexParser {
  private toks: Tok[] = [];
  private p: number = 0;

  constructor(src: string) {
    this.toks = new LatexLexer(src).lex();
  }

  private peek(): Tok | null {
    if (this.p < this.toks.length) {
      return this.toks[this.p];
    }
    return null;
  }

  private next(): Tok | null {
    if (this.p < this.toks.length) {
      const t = this.toks[this.p];
      this.p++;
      return t;
    }
    return null;
  }

  parse(): MNode {
    return this.parseRow((t: Tok) => false);
  }

  private parseRow(stop: (t: Tok) => boolean): MNode {
    const list: MNode[] = [];
    while (true) {
      const t = this.peek();
      if (t === null) {
        break;
      }
      if (stop(t)) {
        break;
      }
      if (t.k === TK.RBR) {
        this.p++;
        continue;
      }
      if (t.k === TK.AMP) {
        this.p++;
        continue;
      }
      if (t.k === TK.SUP || t.k === TK.SUB) {
        list.push(this.parseScripts(mRow([])));
        continue;
      }
      const base = this.parsePrimary();
      if (base === null) {
        continue;
      }
      list.push(this.parseScripts(base));
    }
    if (list.length === 0) {
      return mRow([]);
    }
    if (list.length === 1) {
      return list[0];
    }
    return mRow(list);
  }

  private parseScripts(base: MNode): MNode {
    let sup: MNode | null = null;
    let sub: MNode | null = null;
    let primes = 0;
    while (true) {
      const t = this.peek();
      if (t === null) {
        break;
      }
      if (t.k === TK.SUP) {
        this.p++;
        sup = this.parseArg();
      } else if (t.k === TK.SUB) {
        this.p++;
        sub = this.parseArg();
      } else if (t.k === TK.CHAR && t.s === '\'') {
        this.p++;
        primes++;
      } else {
        break;
      }
    }
    if (primes > 0) {
      const pr = mRun('′'.repeat(primes), MathFont.UPRIGHT);
      sup = sup === null ? pr : mRow([sup, mSpace(-0.04), pr]);
    }
    if (sup === null && sub === null) {
      return base;
    }
    if (base.kind === MKind.BIGOP && base.limits) {
      return mUnderOver(base, sub, sup);
    }
    return mScripts(base, sup, sub);
  }

  private parseArg(): MNode {
    const t = this.peek();
    if (t === null) {
      return mRow([]);
    }
    if (t.k === TK.LBR) {
      this.p++;
      const r = this.parseRow((x: Tok) => x.k === TK.RBR);
      const pk = this.peek();
      if (pk !== null && pk.k === TK.RBR) {
        this.p++;
      }
      return r;
    }
    if (t.k === TK.RBR) {
      this.p++;
      return mRow([]);
    }
    const primary = this.parsePrimary();
    return primary === null ? mRow([]) : primary;
  }

  private parsePrimary(): MNode | null {
    const t = this.next();
    if (t === null) {
      return null;
    }
    if (t.k === TK.LBR) {
      const r = this.parseRow((x: Tok) => x.k === TK.RBR);
      const pk = this.peek();
      if (pk !== null && pk.k === TK.RBR) {
        this.p++;
      }
      return r;
    }
    if (t.k === TK.CHAR) {
      return this.atomChar(t.s);
    }
    if (t.k === TK.TEXT) {
      return mRun(t.s, MathFont.TEXT);
    }
    if (t.k === TK.TEXT_BOLD) {
      return mRun(t.s, MathFont.TEXT_BOLD);
    }
    if (t.k === TK.OPNAME) {
      return mRun(t.s, MathFont.UPRIGHT);
    }
    if (t.k === TK.CMD) {
      return this.parseCommand(t.s);
    }
    return null;
  }

  private atomChar(c: string): MNode {
    if (c === '~') {
      return mSpace(0.25);
    }
    let mapped = c;
    if (c === '-') {
      mapped = '−';
    } else if (c === '*') {
      mapped = '∗';
    }
    const isAsciiLetter = mapped.length === 1 && /[A-Za-z]/.test(mapped);
    return mRun(mapped, isAsciiLetter ? MathFont.ITALIC : MathFont.UPRIGHT);
  }

  private parseCommand(name: string): MNode {
    if (name.startsWith('begin:')) {
      return this.parseEnv(name.substring(6));
    }
    if (name.startsWith('end:')) {
      return mRow([]);
    }
    if (name === 'frac' || name === 'dfrac' || name === 'tfrac' || name === 'cfrac') {
      const num = this.parseArg();
      const den = this.parseArg();
      return mFrac(num, den);
    }
    if (name === 'sqrt') {
      let index: MNode | null = null;
      const t = this.peek();
      if (t !== null && t.k === TK.CHAR && t.s === '[') {
        this.p++;
        index = this.parseRow((x: Tok) => x.k === TK.CHAR && x.s === ']');
        const pk = this.peek();
        if (pk !== null && pk.k === TK.CHAR && pk.s === ']') {
          this.p++;
        }
      }
      return mSqrt(index, this.parseArg());
    }
    if (name === 'left') {
      const open = this.delimOf(this.next());
      const inner = this.parseRow((x: Tok) => x.k === TK.CMD && x.s === 'right');
      const pk = this.peek();
      if (pk !== null && pk.k === TK.CMD && pk.s === 'right') {
        this.p++;
      }
      const close = this.delimOf(this.next());
      return mDelimited(open, close, inner);
    }
    if (name === 'right') {
      this.next();
      return mRow([]);
    }
    if (name === 'bar' || name === 'overline') {
      return mAccent('bar', this.parseArg());
    }
    if (name === 'underline') {
      return mAccent('underline', this.parseArg());
    }
    if (name === 'hat' || name === 'widehat') {
      return mAccent('hat', this.parseArg());
    }
    if (name === 'vec' || name === 'overrightarrow') {
      return mAccent('vec', this.parseArg());
    }
    if (name === 'tilde' || name === 'widetilde') {
      return mAccent('tilde', this.parseArg());
    }
    if (name === 'dot') {
      return mAccent('dot', this.parseArg());
    }
    if (name === 'ddot') {
      return mAccent('ddot', this.parseArg());
    }
    if (name === 'mathbf' || name === 'boldsymbol' || name === 'bm') {
      return restyleNode(this.parseArg(), MathFont.BOLD);
    }
    if (name === 'mathrm' || name === 'rm' || name === 'mathsf' || name === 'mathtt' ||
      name === 'mathcal' || name === 'mathbb' || name === 'mathscr' || name === 'mathfrak') {
      return restyleNode(this.parseArg(), MathFont.UPRIGHT);
    }
    if (name === 'mathit') {
      return restyleNode(this.parseArg(), MathFont.ITALIC);
    }
    if (name === ',' || name === 'thinspace') {
      return mSpace(0.166);
    }
    if (name === ':' || name === '>' || name === 'medspace') {
      return mSpace(0.222);
    }
    if (name === ';' || name === 'thickspace') {
      return mSpace(0.278);
    }
    if (name === '!' || name === 'negthinspace') {
      return mSpace(-0.166);
    }
    if (name === ' ' || name === 'space') {
      return mSpace(0.28);
    }
    if (name === 'quad') {
      return mSpace(1.0);
    }
    if (name === 'qquad') {
      return mSpace(2.0);
    }
    if (name === 'enspace') {
      return mSpace(0.5);
    }
    if (name === 'displaystyle' || name === 'textstyle' || name === 'scriptstyle' ||
      name === 'limits' || name === 'nolimits') {
      return mSpace(0);
    }
    if (name === '\\') {
      return mSpace(0);
    }
    if (name === 'sum') {
      return mBigOp('∑', true);
    }
    if (name === 'prod') {
      return mBigOp('∏', true);
    }
    if (name === 'int') {
      return mBigOp('∫', false);
    }
    if (name === 'oint') {
      return mBigOp('∮', false);
    }
    if (name === 'lim' || name === 'limsup' || name === 'liminf' || name === 'max' || name === 'min' ||
      name === 'sup' || name === 'inf' || name === 'det' || name === 'gcd') {
      return mBigOp(name, true);
    }
    if (FUNCTIONS.has(name)) {
      return mRun(name, MathFont.UPRIGHT);
    }
    if (name === 'circ') {
      return mRun('∘', MathFont.UPRIGHT);
    }
    if (name === 'prime') {
      return mRun('′', MathFont.UPRIGHT);
    }
    if (name === 'degree') {
      return mRun('°', MathFont.UPRIGHT);
    }
    const lower = LOWER_GREEK.get(name);
    if (lower !== undefined) {
      return mRun(lower, MathFont.ITALIC);
    }
    const upper = UPPER_GREEK.get(name);
    if (upper !== undefined) {
      return mRun(upper, MathFont.UPRIGHT);
    }
    const sym = SYMBOLS.get(name);
    if (sym !== undefined) {
      return mRun(sym, MathFont.UPRIGHT);
    }
    return mRun('\\' + name, MathFont.UPRIGHT);
  }

  private delimOf(t: Tok | null): string {
    if (t === null) {
      return '';
    }
    if (t.k === TK.CHAR) {
      return t.s === '.' ? '' : t.s;
    }
    if (t.k === TK.CMD) {
      if (t.s === '{' || t.s === 'lbrace') {
        return '{';
      }
      if (t.s === '}' || t.s === 'rbrace') {
        return '}';
      }
      if (t.s === '|' || t.s === 'vert' || t.s === 'lvert' || t.s === 'rvert') {
        return '|';
      }
      if (t.s === 'Vert' || t.s === 'lVert' || t.s === 'rVert') {
        return '‖';
      }
      if (t.s === 'langle') {
        return '⟨';
      }
      if (t.s === 'rangle') {
        return '⟩';
      }
      if (t.s === 'lfloor') {
        return '⌊';
      }
      if (t.s === 'rfloor') {
        return '⌋';
      }
      if (t.s === 'lceil') {
        return '⌈';
      }
      if (t.s === 'rceil') {
        return '⌉';
      }
      if (t.s === 'backslash') {
        return '\\';
      }
    }
    return '';
  }

  private parseEnv(env: string): MNode {
    const rows: MNode[][] = [];
    let cells: MNode[] = [];
    while (true) {
      const cell = this.parseRow((t: Tok) =>
        t.k === TK.AMP || (t.k === TK.CMD && (t.s === '\\' || t.s.startsWith('end:'))));
      cells.push(cell);
      const t = this.peek();
      if (t === null) {
        rows.push(cells);
        break;
      }
      if (t.k === TK.AMP) {
        this.p++;
        continue;
      }
      if (t.k === TK.CMD && t.s === '\\') {
        this.p++;
        rows.push(cells);
        cells = [];
        continue;
      }
      if (t.k === TK.CMD && t.s.startsWith('end:')) {
        this.p++;
        rows.push(cells);
        break;
      }
      rows.push(cells);
      break;
    }
    const cleaned: MNode[][] = [];
    for (const row of rows) {
      let hasContent = false;
      for (const node of row) {
        if (node.kind !== MKind.ROW || node.items.length > 0) {
          hasContent = true;
          break;
        }
      }
      if (hasContent) {
        cleaned.push(row);
      }
    }
    return mMatrix(env, cleaned.length === 0 ? rows : cleaned);
  }
}

function restyleNode(node: MNode, font: MathFont): MNode {
  if (node.kind === MKind.RUN) {
    if (node.font !== MathFont.TEXT && node.font !== MathFont.TEXT_BOLD) {
      node.font = font;
    }
    return node;
  }
  if (node.kind === MKind.ROW) {
    for (let i = 0; i < node.items.length; i++) {
      node.items[i] = restyleNode(node.items[i], font);
    }
    return node;
  }
  if (node.kind === MKind.FRAC) {
    if (node.num !== null) {
      node.num = restyleNode(node.num, font);
    }
    if (node.den !== null) {
      node.den = restyleNode(node.den, font);
    }
    return node;
  }
  if (node.kind === MKind.SQRT) {
    if (node.index !== null) {
      node.index = restyleNode(node.index, font);
    }
    if (node.body !== null) {
      node.body = restyleNode(node.body, font);
    }
    return node;
  }
  if (node.kind === MKind.SCRIPTS) {
    if (node.base !== null) {
      node.base = restyleNode(node.base, font);
    }
    if (node.sup !== null) {
      node.sup = restyleNode(node.sup, font);
    }
    if (node.sub !== null) {
      node.sub = restyleNode(node.sub, font);
    }
    return node;
  }
  if (node.kind === MKind.DELIMITED) {
    if (node.inner !== null) {
      node.inner = restyleNode(node.inner, font);
    }
    return node;
  }
  if (node.kind === MKind.ACCENT) {
    if (node.body !== null) {
      node.body = restyleNode(node.body, font);
    }
    return node;
  }
  if (node.kind === MKind.UNDEROVER) {
    if (node.sub !== null) {
      node.sub = restyleNode(node.sub, font);
    }
    if (node.sup !== null) {
      node.sup = restyleNode(node.sup, font);
    }
    return node;
  }
  if (node.kind === MKind.MATRIX) {
    for (let r = 0; r < node.rows.length; r++) {
      for (let c = 0; c < node.rows[r].length; c++) {
        node.rows[r][c] = restyleNode(node.rows[r][c], font);
      }
    }
    return node;
  }
  return node;
}

class DelimGlyph {
  ch: string = '';
  w: number = 0;
  fmAscent: number = 0;
  fmDescent: number = 0;
  fontPx: number = 0;
  centerRel: number = 0;

  constructor(ch: string, w: number, asc: number, desc: number, fontPx: number, centerRel: number) {
    this.ch = ch;
    this.w = w;
    this.fmAscent = -asc;
    this.fmDescent = desc;
    this.fontPx = fontPx;
    this.centerRel = centerRel;
  }

  baselineFor(innerCenter: number): number {
    return innerCenter - this.centerRel;
  }

  draw(ctx: OffscreenCanvasRenderingContext2D, x: number, baseline: number, color: string): void {
    drawRun(ctx, this.ch, x, baseline, color, MathFont.UPRIGHT, this.fontPx);
  }
}

class Layouter {
  private baseSize: number = 16;
  private display: boolean = false;

  constructor(baseSize: number, display: boolean) {
    this.baseSize = baseSize;
    this.display = display;
  }

  private emptyBox(s: number): MathBox {
    return new MathBox(0, s * 0.7, s * 0.2, null);
  }

  layout(n: MNode, s: number, disp: boolean): MathBox {
    if (n.kind === MKind.ROW) {
      return this.layoutRow(n, s, disp);
    }
    if (n.kind === MKind.RUN) {
      return this.layoutRun(n, s);
    }
    if (n.kind === MKind.SPACE) {
      return new MathBox(n.em * s, 0, 0, null);
    }
    if (n.kind === MKind.FRAC) {
      return this.layoutFrac(n, s);
    }
    if (n.kind === MKind.SQRT) {
      return this.layoutSqrt(n, s);
    }
    if (n.kind === MKind.SCRIPTS) {
      return this.layoutScripts(n, s, disp);
    }
    if (n.kind === MKind.DELIMITED) {
      return this.layoutDelimited(n, s, disp);
    }
    if (n.kind === MKind.ACCENT) {
      return this.layoutAccent(n, s, disp);
    }
    if (n.kind === MKind.BIGOP) {
      return this.layoutBigOp(n, s, disp, null, null);
    }
    if (n.kind === MKind.UNDEROVER) {
      const op = n.op !== null ? n.op : mBigOp('∑', true);
      return this.layoutBigOp(op, s, disp, n.sub, n.sup);
    }
    if (n.kind === MKind.MATRIX) {
      return this.layoutMatrix(n, s, disp);
    }
    return this.emptyBox(s);
  }

  private layoutRun(n: MNode, s: number): MathBox {
    if (n.text.length === 0) {
      return this.emptyBox(s);
    }
    const m = measureText(n.text, n.font, s);
    const font = n.font;
    const text = n.text;
    return new MathBox(m[0], m[1], m[2], (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      drawRun(ctx, text, x, y, color, font, s);
    });
  }

  private kindOf(n: MNode): number {
    if (n.kind === MKind.RUN) {
      const t = n.text;
      if (RELATIONS.has(t)) {
        return 2;
      }
      if (BINARIES.has(t)) {
        return 1;
      }
      if (t === ',' || t === ';') {
        return 3;
      }
    }
    if (n.kind === MKind.BIGOP) {
      return 4;
    }
    return 0;
  }

  private layoutRow(n: MNode, s: number, disp: boolean): MathBox {
    const items = n.items;
    if (items.length === 0) {
      return this.emptyBox(s);
    }
    const boxes: MathBox[] = [];
    const gapsBefore: number[] = [];
    for (let i = 0; i < items.length; i++) {
      gapsBefore.push(0);
    }
    for (let i = 0; i < items.length; i++) {
      const b = this.layout(items[i], s, disp);
      boxes.push(b);
      if (i > 0) {
        const prevKind = this.kindOf(items[i - 1]);
        const curKind = this.kindOf(items[i]);
        let gap = 0;
        if (prevKind === 2 || curKind === 2) {
          gap = s * 0.24;
        } else if (prevKind === 1 || curKind === 1) {
          gap = s * 0.16;
        } else if (prevKind === 3) {
          gap = s * 0.14;
        } else if (prevKind === 4 || curKind === 4) {
          gap = s * 0.12;
        }
        gapsBefore[i] = gap;
      }
    }
    let totalW = 0;
    let asc = 0;
    let desc = 0;
    for (let i = 0; i < boxes.length; i++) {
      totalW += gapsBefore[i] + boxes[i].width;
      asc = Math.max(asc, boxes[i].ascent);
      desc = Math.max(desc, boxes[i].descent);
    }
    const xs: number[] = [];
    for (let i = 0; i < boxes.length; i++) {
      xs.push(0);
    }
    let cur = 0;
    for (let i = 0; i < boxes.length; i++) {
      cur += gapsBefore[i];
      xs[i] = cur;
      cur += boxes[i].width;
    }
    const capturedXs = xs;
    const capturedBoxes = boxes;
    return new MathBox(totalW, asc, desc, (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      for (let i = 0; i < capturedBoxes.length; i++) {
        capturedBoxes[i].draw(ctx, x + capturedXs[i], y, color);
      }
    });
  }

  private layoutFrac(n: MNode, s: number): MathBox {
    const childS = s * 0.86;
    const num = this.layout(n.num !== null ? n.num : mRow([]), childS, false);
    const den = this.layout(n.den !== null ? n.den : mRow([]), childS, false);
    const pad = s * 0.10;
    const gap = s * 0.10;
    const axis = s * 0.25;
    const th = Math.max(1.2, s * 0.045);
    const w = Math.max(num.width, den.width) + pad * 2;
    const barY = -axis;
    const numBaseline = barY - gap - num.descent;
    const denTop = barY + th / 2 + gap;
    const denBaseline = denTop + den.ascent;
    const asc = num.ascent - numBaseline;
    const desc = denBaseline + den.descent;
    return new MathBox(w, asc, desc, (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      ctx.fillStyle = color;
      ctx.fillRect(x + pad * 0.4, y + barY - th / 2, w - pad * 0.8, th);
      num.draw(ctx, x + (w - num.width) / 2, y + numBaseline, color);
      den.draw(ctx, x + (w - den.width) / 2, y + denBaseline, color);
    });
  }

  private layoutScripts(n: MNode, s: number, disp: boolean): MathBox {
    const baseNode = n.base !== null ? n.base : mRow([]);
    const base = this.layout(baseNode, s, false);
    const scriptS = s * 0.68;
    const sup = n.sup !== null ? this.layout(n.sup, scriptS, false) : null;
    const sub = n.sub !== null ? this.layout(n.sub, scriptS, false) : null;
    const supShift = Math.max(base.ascent * 0.46, s * 0.36);
    const subShift = Math.max(base.descent + s * 0.10, s * 0.20);
    const supBaseline = -supShift;
    const subBaseline = subShift;
    const scriptW = Math.max(sup !== null ? sup.width : 0, sub !== null ? sub.width : 0);
    const w = base.width + scriptW + (scriptW > 0 ? s * 0.03 : 0);
    let asc = Math.max(base.ascent, -(supBaseline - (sup !== null ? sup.ascent : 0)));
    let desc = Math.max(base.descent, subBaseline + (sub !== null ? sub.descent : 0));
    if (sup !== null) {
      asc = Math.max(asc, -(supBaseline - sup.ascent));
    }
    if (sub !== null) {
      desc = Math.max(desc, subBaseline + sub.descent);
    }
    const scriptX = base.width + s * 0.02;
    return new MathBox(w, asc, desc, (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      base.draw(ctx, x, y, color);
      if (sup !== null) {
        sup.draw(ctx, x + scriptX, y + supBaseline, color);
      }
      if (sub !== null) {
        sub.draw(ctx, x + scriptX, y + subBaseline, color);
      }
    });
  }

  private layoutSqrt(n: MNode, s: number): MathBox {
    const body = this.layout(n.body !== null ? n.body : mRow([]), s, false);
    const index = n.index !== null ? this.layout(n.index, s * 0.52, false) : null;
    const indexW = index !== null ? index.width * 0.75 + s * 0.02 : 0;
    const radicalW = s * 0.55;
    const gap = s * 0.11;
    const th = Math.max(1.3, s * 0.05);
    const overExtend = s * 0.08;
    const topY = -(body.ascent + gap + th);
    const w = indexW + radicalW + body.width + overExtend;
    const indexBaseline = index !== null ?
      -(body.ascent * 0.55 + index.ascent * 0.15) - s * 0.04 : 0;
    const indexTop = index !== null ? indexBaseline - index.ascent : 0;
    const top = Math.min(topY, indexTop);
    const asc = -top;
    const desc = Math.max(body.descent, s * 0.03);
    return new MathBox(w, asc, desc, (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      const rx = x + indexW;
      const bottom = body.descent + s * 0.02;
      ctx.strokeStyle = color;
      ctx.lineWidth = th;
      ctx.lineCap = 'butt';
      ctx.lineJoin = 'miter';
      ctx.beginPath();
      ctx.moveTo(rx + s * 0.03, y - body.ascent * 0.42);
      ctx.lineTo(rx + radicalW * 0.30, y - body.ascent * 0.28);
      ctx.lineTo(rx + radicalW * 0.60, y + bottom);
      ctx.lineTo(rx + radicalW, y + topY);
      ctx.lineTo(x + w, y + topY);
      ctx.stroke();
      if (index !== null) {
        index.draw(ctx, x, y + indexBaseline, color);
      }
      body.draw(ctx, x + indexW + radicalW, y, color);
    });
  }

  private delimBox(ch: string, targetH: number, s: number): DelimGlyph | null {
    if (ch.length === 0 || ch === '.') {
      return null;
    }
    const m0 = measureText('M', MathFont.UPRIGHT, 100);
    const naturalH = Math.max(1, m0[1] + m0[2]);
    const fontPx = 100 * (targetH / naturalH) * 0.98;
    const m = measureText(ch, MathFont.UPRIGHT, fontPx);
    const glyphW = m[0];
    const glyphCenter = (m[1] + m[2]) / 2;
    return new DelimGlyph(ch, glyphW, m[1], m[2], fontPx, glyphCenter);
  }

  private layoutDelimited(n: MNode, s: number, disp: boolean): MathBox {
    const inner = this.layout(n.inner !== null ? n.inner : mRow([]), s, disp);
    const innerCenter = (-inner.ascent + inner.descent) / 2;
    const targetH = Math.max(inner.ascent + inner.descent + s * 0.16, s * 1.0);
    const left = this.delimBox(n.open, targetH, s);
    const right = this.delimBox(n.close, targetH, s);
    const leftBaseline = left !== null ? left.baselineFor(innerCenter) : 0;
    const rightBaseline = right !== null ? right.baselineFor(innerCenter) : 0;
    const lw = left !== null ? left.w : 0;
    const rw = right !== null ? right.w : 0;
    const w = lw + inner.width + rw;
    let asc = inner.ascent;
    let desc = inner.descent;
    if (left !== null) {
      asc = Math.max(asc, -(leftBaseline + left.fmAscent));
      desc = Math.max(desc, leftBaseline + left.fmDescent);
    }
    if (right !== null) {
      asc = Math.max(asc, -(rightBaseline + right.fmAscent));
      desc = Math.max(desc, rightBaseline + right.fmDescent);
    }
    return new MathBox(w, asc, desc, (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      if (left !== null) {
        left.draw(ctx, x, y + leftBaseline, color);
      }
      inner.draw(ctx, x + lw, y, color);
      if (right !== null) {
        right.draw(ctx, x + lw + inner.width, y + rightBaseline, color);
      }
    });
  }

  private layoutBigOp(op: MNode, s: number, disp: boolean, subN: MNode | null,
    supN: MNode | null): MathBox {
    const symS = disp ? s * 1.42 : s * 1.12;
    const sym = this.layout(mRun(op.symbol, MathFont.UPRIGHT), symS, false);
    if (subN === null && supN === null) {
      return sym;
    }
    if (!disp) {
      return this.layoutScripts(mScripts(mRun(op.symbol, MathFont.UPRIGHT), supN, subN), s, false);
    }
    const scriptS = s * 0.72;
    const sub = subN !== null ? this.layout(subN, scriptS, false) : null;
    const sup = supN !== null ? this.layout(supN, scriptS, false) : null;
    const gap = s * 0.06;
    const w = Math.max(sym.width, Math.max(sub !== null ? sub.width : 0, sup !== null ? sup.width : 0));
    const supBaseline = -(sym.ascent + gap + (sup !== null ? sup.descent : 0));
    const subTop = sym.descent + gap;
    const subBaseline = subTop + (sub !== null ? sub.ascent : 0);
    let asc = sym.ascent;
    let desc = sym.descent;
    if (sup !== null) {
      asc = Math.max(asc, -(supBaseline - sup.ascent));
    }
    if (sub !== null) {
      desc = Math.max(desc, subBaseline + sub.descent);
    }
    return new MathBox(w, asc, desc, (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
      color: string) => {
      sym.draw(ctx, x + (w - sym.width) / 2, y, color);
      if (sup !== null) {
        sup.draw(ctx, x + (w - sup.width) / 2, y + supBaseline, color);
      }
      if (sub !== null) {
        sub.draw(ctx, x + (w - sub.width) / 2, y + subBaseline, color);
      }
    });
  }

  private layoutAccent(n: MNode, s: number, disp: boolean): MathBox {
    const body = this.layout(n.body !== null ? n.body : mRow([]), s, disp);
    const th = Math.max(1.2, s * 0.05);
    const kind = n.accentKind;
    if (kind === 'underline') {
      const y0 = body.descent + s * 0.08;
      return new MathBox(body.width, body.ascent, y0 + th, (ctx: OffscreenCanvasRenderingContext2D,
        x: number, y: number, color: string) => {
        body.draw(ctx, x, y, color);
        strokeLine(ctx, x + s * 0.03, y + y0, x + body.width - s * 0.03, y + y0, color, th, 'butt');
      });
    }
    if (kind === 'bar') {
      const y0 = -(body.ascent + s * 0.10);
      const pad = Math.min(s * 0.08, body.width * 0.1);
      return new MathBox(body.width, -y0 + th / 2, body.descent, (ctx: OffscreenCanvasRenderingContext2D,
        x: number, y: number, color: string) => {
        body.draw(ctx, x, y, color);
        ctx.fillStyle = color;
        ctx.fillRect(x + pad, y + y0 - th / 2, body.width - pad * 2, th);
      });
    }
    if (kind === 'vec') {
      const y0 = -(body.ascent + s * 0.14);
      return new MathBox(body.width, -y0 + th, body.descent, (ctx: OffscreenCanvasRenderingContext2D,
        x: number, y: number, color: string) => {
        body.draw(ctx, x, y, color);
        const x0 = x + s * 0.05;
        const x1 = x + body.width - s * 0.05;
        strokeLine(ctx, x0, y + y0, x1, y + y0, color, th, 'round');
        const ah = s * 0.11;
        ctx.strokeStyle = color;
        ctx.lineWidth = th;
        ctx.lineCap = 'round';
        ctx.beginPath();
        ctx.moveTo(x1 - ah, y + y0 - ah * 0.7);
        ctx.lineTo(x1, y + y0);
        ctx.lineTo(x1 - ah, y + y0 + ah * 0.7);
        ctx.stroke();
      });
    }
    if (kind === 'hat') {
      const y0 = -(body.ascent + s * 0.10);
      return new MathBox(body.width, -y0 + s * 0.08, body.descent,
        (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number, color: string) => {
          body.draw(ctx, x, y, color);
          const cx = x + body.width / 2;
          ctx.strokeStyle = color;
          ctx.lineWidth = th;
          ctx.lineCap = 'round';
          ctx.beginPath();
          ctx.moveTo(cx - s * 0.14, y + y0);
          ctx.lineTo(cx, y + y0 - s * 0.11);
          ctx.lineTo(cx + s * 0.14, y + y0);
          ctx.stroke();
        });
    }
    if (kind === 'tilde') {
      const y0 = -(body.ascent + s * 0.10);
      return new MathBox(body.width, -y0 + s * 0.06, body.descent,
        (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number, color: string) => {
          body.draw(ctx, x, y, color);
          const cx = x + body.width / 2;
          const amp = s * 0.07;
          const half = s * 0.14;
          ctx.strokeStyle = color;
          ctx.lineWidth = th;
          ctx.lineCap = 'round';
          ctx.beginPath();
          ctx.moveTo(cx - half, y + y0 + amp * 0.3);
          ctx.bezierCurveTo(cx - half * 0.5, y + y0 - amp, cx - half * 0.1, y + y0 - amp, cx, y + y0);
          ctx.bezierCurveTo(cx + half * 0.3, y + y0 + amp, cx + half * 0.8, y + y0 + amp,
            cx + half, y + y0 - amp * 0.3);
          ctx.stroke();
        });
    }
    if (kind === 'dot' || kind === 'ddot') {
      const y0 = -(body.ascent + s * 0.08);
      return new MathBox(body.width, -y0 + s * 0.06, body.descent,
        (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number, color: string) => {
          body.draw(ctx, x, y, color);
          const r = s * 0.045;
          const cx = x + body.width / 2;
          fillCircle(ctx, cx, y + y0, r, color);
          if (kind === 'ddot') {
            fillCircle(ctx, cx - s * 0.11, y + y0, r, color);
            fillCircle(ctx, cx + s * 0.11, y + y0, r, color);
          }
        });
    }
    return body;
  }

  private layoutMatrix(n: MNode, s: number, disp: boolean): MathBox {
    const rawKind = n.matrixKind;
    const kind = rawKind.toLowerCase();
    const isAligned = kind.startsWith('align') || kind === 'aligned' || kind === 'split' ||
      kind === 'gathered';
    const isCases = kind === 'cases' || kind === 'dcases' || kind === 'rcases';
    const cellS = (isAligned || isCases) ? s : s * 0.86;
    const cellDisp = disp && (isAligned || isCases);
    const rowCount = n.rows.length;
    let colCount = 0;
    for (const row of n.rows) {
      colCount = Math.max(colCount, row.length);
    }
    if (rowCount === 0 || colCount === 0) {
      return this.emptyBox(s);
    }
    const boxes: MathBox[][] = [];
    for (let r = 0; r < rowCount; r++) {
      const rowBoxes: MathBox[] = [];
      for (let c = 0; c < colCount; c++) {
        const node = c < n.rows[r].length ? n.rows[r][c] : mRow([]);
        rowBoxes.push(this.layout(node, cellS, cellDisp));
      }
      boxes.push(rowBoxes);
    }
    const colW: number[] = [];
    for (let c = 0; c < colCount; c++) {
      colW.push(0);
    }
    for (let c = 0; c < colCount; c++) {
      for (let r = 0; r < rowCount; r++) {
        colW[c] = Math.max(colW[c], boxes[r][c].width);
      }
    }
    const rowAsc: number[] = [];
    const rowDesc: number[] = [];
    for (let r = 0; r < rowCount; r++) {
      let a = 0;
      let d = 0;
      for (let c = 0; c < colCount; c++) {
        a = Math.max(a, boxes[r][c].ascent);
        d = Math.max(d, boxes[r][c].descent);
      }
      rowAsc.push(a);
      rowDesc.push(d);
    }
    let colGap = s * 0.7;
    if (isAligned) {
      colGap = s * 0.16;
    } else if (isCases) {
      colGap = s * 1.1;
    }
    const gapAfter = (c: number): number => {
      return (isAligned && c % 2 === 1) ? s * 0.9 : colGap;
    };
    const rowGap = (isAligned || isCases) ? s * 0.28 : s * 0.32;
    let contentW = 0;
    for (let c = 0; c < colCount; c++) {
      contentW += colW[c];
      if (c < colCount - 1) {
        contentW += gapAfter(c);
      }
    }
    let contentH = rowGap * (rowCount - 1);
    for (let r = 0; r < rowCount; r++) {
      contentH += rowAsc[r] + rowDesc[r];
    }
    const baselines: number[] = [];
    for (let r = 0; r < rowCount; r++) {
      baselines.push(0);
    }
    let asc = 0;
    let desc = 0;
    if (isAligned || isCases) {
      baselines[0] = 0;
      for (let r = 1; r < rowCount; r++) {
        baselines[r] = baselines[r - 1] + rowDesc[r - 1] + rowGap + rowAsc[r];
      }
      asc = rowAsc[0];
      desc = baselines[rowCount - 1] + rowDesc[rowCount - 1];
    } else {
      const axis = s * 0.25;
      asc = contentH / 2 + axis;
      desc = contentH / 2 - axis;
      const top = -asc;
      let y = top;
      for (let r = 0; r < rowCount; r++) {
        baselines[r] = y + rowAsc[r];
        y += rowAsc[r] + rowDesc[r] + rowGap;
      }
    }
    const contentTop = -asc;
    const contentBottom = desc;
    const contentCenter = (contentTop + contentBottom) / 2;
    const targetH = Math.max(contentH + s * 0.12, s);
    let leftCh = '';
    let rightCh = '';
    if (rawKind === 'pmatrix') {
      leftCh = '(';
      rightCh = ')';
    } else if (rawKind === 'bmatrix') {
      leftCh = '[';
      rightCh = ']';
    } else if (rawKind === 'vmatrix') {
      leftCh = '|';
      rightCh = '|';
    } else if (rawKind === 'Bmatrix') {
      leftCh = '{';
      rightCh = '}';
    } else if (rawKind === 'cases' || rawKind === 'dcases' || rawKind === 'rcases') {
      leftCh = '{';
    }
    const left = this.delimBox(leftCh, targetH, s);
    const right = this.delimBox(rightCh, targetH, s);
    const lw = (left !== null ? left.w : 0) + (left !== null ? s * 0.10 : 0);
    const rw = (right !== null ? right.w : 0) + (right !== null ? s * 0.10 : 0);
    const totalW = lw + contentW + rw;
    const leftBaseline = left !== null ? left.baselineFor(contentCenter) : 0;
    const rightBaseline = right !== null ? right.baselineFor(contentCenter) : 0;
    let finalAsc = Math.max(asc, left !== null ? -(leftBaseline + left.fmAscent) : 0);
    if (right !== null) {
      finalAsc = Math.max(finalAsc, -(rightBaseline + right.fmAscent));
    }
    let finalDesc = Math.max(desc, left !== null ? leftBaseline + left.fmDescent : 0);
    if (right !== null) {
      finalDesc = Math.max(finalDesc, rightBaseline + right.fmDescent);
    }
    const capturedRowCount = rowCount;
    const capturedColCount = colCount;
    const capturedColW = colW;
    const capturedBaselines = baselines;
    const capturedBoxes = boxes;
    return new MathBox(totalW, finalAsc, finalDesc, (ctx: OffscreenCanvasRenderingContext2D,
      x: number, y: number, color: string) => {
      if (left !== null) {
        left.draw(ctx, x, y + leftBaseline, color);
      }
      if (right !== null) {
        right.draw(ctx, x + lw + contentW + s * 0.10, y + rightBaseline, color);
      }
      let cx = x + lw;
      for (let col = 0; col < capturedColCount; col++) {
        for (let r = 0; r < capturedRowCount; r++) {
          const b = capturedBoxes[r][col];
          let dx = 0;
          if (isAligned) {
            dx = col % 2 === 0 ? capturedColW[col] - b.width : 0;
          } else if (isCases) {
            dx = 0;
          } else {
            dx = (capturedColW[col] - b.width) / 2;
          }
          b.draw(ctx, cx + dx, y + capturedBaselines[r], color);
        }
        cx += capturedColW[col] + (col < capturedColCount - 1 ? gapAfter(col) : 0);
      }
    });
  }
}

const layoutCache: Map<string, MathBox> = new Map<string, MathBox>();

function fallbackBox(latex: string, sizePx: number): MathBox {
  const s = sizePx * 0.92;
  const m = measureText(latex, MathFont.TEXT, s);
  return new MathBox(m[0], m[1], m[2], (ctx: OffscreenCanvasRenderingContext2D, x: number, y: number,
    color: string) => {
    drawRun(ctx, latex, x, y, color, MathFont.TEXT, s);
  });
}

export function layoutMath(latex: string, sizeVp: number, display: boolean): MathBox {
  const key = Math.floor(sizeVp) + '|' + (display ? '1' : '0') + '|' + latex;
  const cached = layoutCache.get(key);
  if (cached !== undefined) {
    return cached;
  }
  let box: MathBox;
  try {
    const node = new LatexParser(latex).parse();
    box = new Layouter(sizeVp, display).layout(node, sizeVp, display);
  } catch (e) {
    box = fallbackBox(latex, sizeVp);
  }
  if (layoutCache.size > 700) {
    layoutCache.clear();
  }
  layoutCache.set(key, box);
  return box;
}
