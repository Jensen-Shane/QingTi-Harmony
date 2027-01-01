import { fileIo as fs } from '@kit.CoreFileKit';
import { QType, isChoiceType, parseQType, qtypeDefaultPoints, qtypeLabel } from '../data/Models';

export class ImportIssue {
  line: number = 0;
  error: boolean = false;
  message: string = '';

  constructor(line: number, error: boolean, message: string) {
    this.line = line;
    this.error = error;
    this.message = message;
  }

  text(): string {
    if (this.line > 0) {
      return '第 ' + this.line + ' 行：' + this.message;
    }
    return this.message;
  }
}

export class ParsedQuestion {
  qid: string = '';
  line: number = 0;
  type: QType = QType.SINGLE;
  stem: string = '';
  options: string[] = [];
  answerLetters: string[] = [];
  judgeAnswer: boolean | null = null;
  fillAnswers: string[][] = [];
  referenceAnswer: string = '';
  explanation: string = '';
  points: number = 0;

  constructor(qid: string, line: number, type: QType, stem: string, options: string[],
    answerLetters: string[], judgeAnswer: boolean | null, fillAnswers: string[][],
    referenceAnswer: string, explanation: string, points: number) {
    this.qid = qid;
    this.line = line;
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
}

export class ParsedChapter {
  title: string = '';
  questions: ParsedQuestion[] = [];

  constructor(title: string, questions: ParsedQuestion[]) {
    this.title = title;
    this.questions = questions;
  }
}

export class ParsedBank {
  name: string = '';
  chapters: ParsedChapter[] = [];
  issues: ImportIssue[] = [];

  constructor(name: string, chapters: ParsedChapter[], issues: ImportIssue[]) {
    this.name = name;
    this.chapters = chapters;
    this.issues = issues;
  }

  errors(): ImportIssue[] {
    return this.issues.filter((i: ImportIssue) => i.error);
  }

  warnings(): ImportIssue[] {
    return this.issues.filter((i: ImportIssue) => !i.error);
  }

  questionCount(): number {
    let n = 0;
    for (const ch of this.chapters) {
      n += ch.questions.length;
    }
    return n;
  }

  countOf(type: QType): number {
    let n = 0;
    for (const ch of this.chapters) {
      for (const q of ch.questions) {
        if (q.type === type) {
          n++;
        }
      }
    }
    return n;
  }
}

class AnswerBlock {
  line: number = 0;
  text: string = '';

  constructor(line: number, text: string) {
    this.line = line;
    this.text = text;
  }
}

const FIELD_NONE = 0;
const FIELD_STEM = 1;
const FIELD_OPTION = 2;
const FIELD_ANSWER = 3;
const FIELD_EXPLANATION = 4;

class QuestionBuilder {
  startLine: number = 0;
  typeRaw: string | null = null;
  typeLine: number = 0;
  pointsRaw: string | null = null;
  explicitId: string | null = null;
  stem: string | null = null;
  stemLine: number = 0;
  explanation: string | null = null;
  explanationLine: number = 0;
  options: Map<string, string> = new Map<string, string>();
  optionsLine: number = 0;
  answerBlocks: string[] = [];
  answerLines: number[] = [];
  currentField: number = FIELD_NONE;
  currentOption: string = '';
  currentAnswerIndex: number = -1;

  constructor(startLine: number) {
    this.startLine = startLine;
    this.typeLine = startLine;
    this.stemLine = startLine;
    this.explanationLine = startLine;
    this.optionsLine = startLine;
  }

  appendLine(text: string): void {
    if (this.currentField === FIELD_STEM && this.stem !== null) {
      this.stem = this.stem + text + '\n';
    } else if (this.currentField === FIELD_OPTION) {
      const old = this.options.get(this.currentOption);
      this.options.set(this.currentOption, (old === undefined ? '' : old) + text + '\n');
    } else if (this.currentField === FIELD_ANSWER && this.currentAnswerIndex >= 0) {
      this.answerBlocks[this.currentAnswerIndex] = this.answerBlocks[this.currentAnswerIndex] + text + '\n';
    } else if (this.currentField === FIELD_EXPLANATION && this.explanation !== null) {
      this.explanation = this.explanation + text + '\n';
    }
  }

  startAnswer(line: number): void {
    // 每遇到一个【答案】标记就新开一个答案块（填空题每个空一行【答案】）
    this.answerBlocks.push('');
    this.answerLines.push(line);
    this.currentAnswerIndex = this.answerBlocks.length - 1;
    this.currentField = FIELD_ANSWER;
  }

  startOption(letter: string, line: number): void {
    if (this.options.size === 0) {
      this.optionsLine = line;
    }
    if (!this.options.has(letter)) {
      this.options.set(letter, '');
    }
    this.currentOption = letter;
    this.currentField = FIELD_OPTION;
  }
}

class RawQuestion {
  startLine: number = 0;
  typeRaw: string | null = null;
  typeLine: number = 0;
  pointsRaw: string | null = null;
  explicitId: string | null = null;
  stem: string | null = null;
  stemLine: number = 0;
  options: Map<string, string> = new Map<string, string>();
  optionsLine: number = 0;
  answers: AnswerBlock[] = [];
  explanation: string | null = null;
  explanationLine: number = 0;

  constructor(qb: QuestionBuilder, chapterTitle: string) {
    this.startLine = qb.startLine;
    this.typeRaw = qb.typeRaw;
    this.typeLine = qb.typeLine;
    this.pointsRaw = qb.pointsRaw;
    this.explicitId = qb.explicitId;
    this.stem = qb.stem === null ? null : qb.stem.trim();
    this.stemLine = qb.stemLine;
    const opts = new Map<string, string>();
    qb.options.forEach((v: string, k: string) => {
      opts.set(k, v.trim());
    });
    this.options = opts;
    this.optionsLine = qb.optionsLine;
    for (let i = 0; i < qb.answerBlocks.length; i++) {
      const line = qb.answerLines.length > i ? qb.answerLines[i] : qb.startLine;
      this.answers.push(new AnswerBlock(line, qb.answerBlocks[i].trim()));
    }
    this.explanation = qb.explanation === null ? null : qb.explanation.trim();
    this.explanationLine = qb.explanationLine;
  }
}

class RawChapter {
  title: string = '';
  questions: RawQuestion[] = [];

  constructor(title: string) {
    this.title = title;
  }
}

function normalizeText(mdText: string): string {
  let s = mdText;
  if (s.length > 0 && s.charCodeAt(0) === 0xFEFF) {
    s = s.substring(1);
  }
  return s.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
}

function joinPath(root: string, rel: string): string {
  if (root.endsWith('/')) {
    return root + rel;
  }
  return root + '/' + rel;
}

function isFileInsideRoot(root: string, src: string): boolean {
  if (src.startsWith('/') || src.includes('..') || src.includes('\\')) {
    return false;
  }
  try {
    const st = fs.statSync(joinPath(root, src));
    return st.isFile();
  } catch (e) {
    return false;
  }
}

function checkText(text: string, field: string, line: number, assetRoot: string | null,
  issues: ImportIssue[]): void {
  if (text.trim().length === 0) {
    return;
  }
  let dollars = 0;
  let k = 0;
  while (k < text.length) {
    const c = text.charAt(k);
    if (c === '\\') {
      k += 2;
      continue;
    }
    if (c === '$') {
      dollars++;
    }
    k++;
  }
  if (dollars % 2 !== 0) {
    issues.push(new ImportIssue(line, false, field + ' 的公式定界符 $ 可能不配对'));
  }
  const imageRegex = /!\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g;
  let m = imageRegex.exec(text);
  while (m !== null) {
    const src = m[1].trim();
    let reported = false;
    if (src.startsWith('http://') || src.startsWith('https://')) {
      issues.push(new ImportIssue(line, true, field + ' 引用了网络图片，应用不联网，请放进 zip 的 images/：' + src));
      reported = true;
    } else if (src.startsWith('/') || src.includes('..') || src.includes('\\')) {
      issues.push(new ImportIssue(line, true, field + ' 图片路径不合法（只能是包内相对路径）：' + src));
      reported = true;
    } else if (assetRoot === null) {
      issues.push(new ImportIssue(line, true, field + ' 引用了图片 ' + src + '，但单个 .md 无法携带图片，请打包为 .zip'));
      reported = true;
    } else if (!isFileInsideRoot(assetRoot, src)) {
      issues.push(new ImportIssue(line, true, field + ' 引用的图片不存在：' + src));
      reported = true;
    }
    if (reported) {
      // 已记录问题，继续检查其余图片
    }
    m = imageRegex.exec(text);
  }
}

export function parseBank(mdText: string, assetRoot: string | null): ParsedBank {
  const text = normalizeText(mdText);
  const lines = text.split('\n');
  const issues: ImportIssue[] = [];
  const markerRegex = /^【(题目|类型|分值|ID|题干|选项([A-H])|答案|解析)】\s*(.*)$/;
  let bankName = '';
  let chapterTitle = '';
  let chapterLine = 0;
  let chapterIndex = 0;
  const rawChapters: RawChapter[] = [];
  let currentChapter: RawChapter | null = null;
  let qb: QuestionBuilder | null = null;
  let fence = false;
  let mathBlock = false;

  const ensureChapter = (line: number): void => {
    if (currentChapter === null) {
      chapterIndex++;
      const title = '全部题目';
      currentChapter = new RawChapter(title);
      rawChapters.push(currentChapter);
      chapterTitle = title;
      chapterLine = line;
    }
  };

  const finalizeQuestion = (): void => {
    if (qb === null) {
      return;
    }
    ensureChapter(qb.startLine);
    if (currentChapter !== null) {
      currentChapter.questions.push(new RawQuestion(qb, chapterTitle));
    }
    qb = null;
  };

  let i = 0;
  while (i < lines.length) {
    const lineNo = i + 1;
    const raw = lines[i];
    const trimmed = raw.trim();

    if (qb !== null && !mathBlock && trimmed.startsWith('```')) {
      qb.appendLine(raw);
      fence = !fence;
      i++;
      continue;
    }
    if (fence) {
      if (qb !== null) {
        qb.appendLine(raw);
      }
      i++;
      continue;
    }

    if (qb !== null && mathBlock) {
      qb.appendLine(raw);
      let countDollar = 0;
      for (let ci = 0; ci < raw.length; ci++) {
        if (raw.charAt(ci) === '$') {
          countDollar++;
        }
      }
      if (countDollar >= 2 && trimmed.endsWith('$$')) {
        mathBlock = false;
      }
      i++;
      continue;
    }

    if (qb === null) {
      const startMarker = markerRegex.exec(trimmed);
      if (startMarker !== null && startMarker[1] === '题目') {
        qb = new QuestionBuilder(lineNo);
        ensureChapter(lineNo);
        i++;
        continue;
      }
      if (trimmed.length === 0) {
        // skip
      } else if (trimmed.startsWith('# ')) {
        let title = trimmed.substring(2).trim();
        if (title.startsWith('题库：')) {
          title = title.substring(3).trim();
        } else if (title.startsWith('题库:')) {
          title = title.substring(3).trim();
        }
        bankName = title;
      } else if (trimmed.startsWith('## ')) {
        chapterTitle = trimmed.substring(3).trim();
        chapterIndex++;
        chapterLine = lineNo;
        const ch = new RawChapter(chapterTitle);
        rawChapters.push(ch);
        currentChapter = ch;
      } else if (trimmed === '---' || trimmed === '***') {
        // 分隔线忽略
      } else {
        const preview = trimmed.length > 30 ? trimmed.substring(0, 30) : trimmed;
        issues.push(new ImportIssue(lineNo, false, '题目块外的文字被忽略：' + preview));
      }
      i++;
      continue;
    }

    const q = qb;
    if (raw.startsWith('## ')) {
      finalizeQuestion();
      chapterTitle = raw.trim().substring(3).trim();
      chapterIndex++;
      chapterLine = lineNo;
      const ch = new RawChapter(chapterTitle);
      rawChapters.push(ch);
      currentChapter = ch;
      i++;
      continue;
    }

    const marker = markerRegex.exec(trimmed);
    if (marker !== null) {
      const kind = marker[1];
      const rest = marker[3];
      if (kind === '题目') {
        finalizeQuestion();
        qb = new QuestionBuilder(lineNo);
        ensureChapter(lineNo);
      } else if (kind === '类型') {
        q.typeRaw = rest.trim();
        q.typeLine = lineNo;
        q.currentField = FIELD_NONE;
      } else if (kind === '分值') {
        q.pointsRaw = rest.trim();
        q.currentField = FIELD_NONE;
      } else if (kind === 'ID') {
        q.explicitId = rest.trim();
        q.currentField = FIELD_NONE;
      } else if (kind === '题干') {
        q.stemLine = lineNo;
        q.stem = '';
        q.currentField = FIELD_STEM;
        if (rest.trim().length > 0) {
          q.stem = q.stem + rest + '\n';
        }
      } else if (kind === '解析') {
        q.explanationLine = lineNo;
        q.explanation = '';
        q.currentField = FIELD_EXPLANATION;
        if (rest.trim().length > 0) {
          q.explanation = q.explanation + rest + '\n';
        }
      } else if (kind === '答案') {
        q.startAnswer(lineNo);
        if (rest.trim().length > 0 && q.currentAnswerIndex >= 0) {
          q.answerBlocks[q.currentAnswerIndex] = q.answerBlocks[q.currentAnswerIndex] + rest + '\n';
        }
      } else if (kind.startsWith('选项')) {
        const letter = kind.substring(2, 3);
        q.startOption(letter, lineNo);
        if (rest.trim().length > 0) {
          const old = q.options.get(letter);
          q.options.set(letter, (old === undefined ? '' : old) + rest + '\n');
        }
      }
      i++;
      continue;
    }

    if (trimmed.startsWith('$$') && !trimmed.endsWith('$$')) {
      q.appendLine(raw);
      mathBlock = true;
      i++;
      continue;
    }
    q.appendLine(raw);
    i++;
  }
  finalizeQuestion();

  const parsedChapters: ParsedChapter[] = [];
  const seenIds = new Set<string>();
  if (bankName.trim().length === 0) {
    issues.push(new ImportIssue(0, true, '缺少题库名：请在文件第一行写「# 题库：名称」'));
  }

  for (let chIdx = 0; chIdx < rawChapters.length; chIdx++) {
    const rawCh = rawChapters[chIdx];
    const parsedQuestions: ParsedQuestion[] = [];
    for (let qIdx = 0; qIdx < rawCh.questions.length; qIdx++) {
      const r = rawCh.questions[qIdx];
      const type = r.typeRaw === null ? null : parseQType(r.typeRaw);
      if (r.typeRaw === null) {
        issues.push(new ImportIssue(r.typeLine, true,
          '缺少【类型】（可选：单选、多选、判断、填空、解答、计算）'));
      } else if (type === null) {
        issues.push(new ImportIssue(r.typeLine, true,
          '未知题型「' + r.typeRaw + '」，可选：单选、多选、判断、填空、解答、计算'));
      }
      if (type === null) {
        continue;
      }

      const stem = r.stem === null ? '' : r.stem.trim();
      if (stem.trim().length === 0) {
        issues.push(new ImportIssue(r.stemLine, true, '缺少题干内容'));
      }

      let qid = 'auto-' + (chIdx + 1) + '-' + (qIdx + 1);
      if (r.explicitId !== null && r.explicitId.trim().length > 0) {
        qid = r.explicitId.trim();
      }
      if (seenIds.has(qid)) {
        issues.push(new ImportIssue(r.startLine, true, '题目 ID 重复：' + qid));
      } else {
        seenIds.add(qid);
      }
      if (qid.includes(':') || qid.includes('/') || qid.includes('\\')) {
        issues.push(new ImportIssue(r.startLine, true, '题目 ID 不能包含冒号、斜杠：' + qid));
      }

      let points = qtypeDefaultPoints(type);
      if (r.pointsRaw !== null && r.pointsRaw.trim().length > 0) {
        const num = Number(r.pointsRaw.trim());
        if (!isNaN(num) && isFinite(num) && num > 0) {
          points = num;
        } else {
          issues.push(new ImportIssue(r.startLine, true, '【分值】必须是大于 0 的数字'));
        }
      }

      let options: string[] = [];
      let optionLetters: string[] = [];
      const choice = isChoiceType(type);
      if (choice || type === QType.JUDGE) {
        if (r.options.size === 0 && choice) {
          issues.push(new ImportIssue(r.optionsLine, true,
            qtypeLabel(type) + '题缺少选项（至少 A、B 两个）'));
        }
        if (r.options.size > 0 && type === QType.JUDGE) {
          issues.push(new ImportIssue(r.optionsLine, true, '判断题不需要【选项】'));
        }
        const keys: string[] = [];
        r.options.forEach((_v: string, k: string) => {
          keys.push(k);
        });
        keys.sort();
        if (choice) {
          let expected = '';
          for (let ki = 0; ki < keys.length; ki++) {
            expected += String.fromCharCode(65 + ki);
          }
          if (keys.length > 0 && keys.join('') !== expected) {
            issues.push(new ImportIssue(r.optionsLine, true,
              '选项编号必须从 A 开始连续排列，当前为：' + keys.join('')));
          }
          if (keys.length === 1) {
            issues.push(new ImportIssue(r.optionsLine, true, '选择题至少需要两个选项'));
          }
        }
        r.options.forEach((content: string, letter: string) => {
          if (content.trim().length === 0) {
            issues.push(new ImportIssue(r.optionsLine, true, '选项 ' + letter + ' 内容为空'));
          }
        });
        options = keys.map((k: string) => {
          const v = r.options.get(k);
          return v === undefined ? '' : v.trim();
        });
        optionLetters = keys;
      } else {
        if (r.options.size > 0) {
          issues.push(new ImportIssue(r.optionsLine, true,
            qtypeLabel(type) + '题不应出现【选项】'));
        }
        options = [];
        optionLetters = [];
      }

      const answerText = r.answers.map((a: AnswerBlock) => a.text).join('\n').trim();
      let letters: string[] = [];
      let judge: boolean | null = null;
      let fills: string[][] = [];
      let reference = '';

      if (type === QType.SINGLE || type === QType.MULTI) {
        if (r.answers.length !== 1 || answerText.trim().length === 0) {
          issues.push(new ImportIssue(r.startLine, true,
            qtypeLabel(type) + '题需要且只能有一条【答案】'));
        } else {
          const uniq = new Set<string>();
          for (let ai = 0; ai < answerText.length; ai++) {
            const ch = answerText.charAt(ai);
            if (/\s/.test(ch) || ch === ',' || ch === '，' || ch === '、' || ch === ';' || ch === '；') {
              continue;
            }
            uniq.add(ch.toUpperCase());
          }
          const chars: string[] = [];
          uniq.forEach((c: string) => {
            chars.push(c);
          });
          chars.sort();
          if (chars.length === 0) {
            issues.push(new ImportIssue(r.startLine, true, '答案为空'));
          } else {
            const invalid: string[] = [];
            for (const c of chars) {
              if (!optionLetters.includes(c)) {
                invalid.push(c);
              }
            }
            if (invalid.length > 0) {
              issues.push(new ImportIssue(r.startLine, true,
                '答案 ' + invalid.join('') + ' 不在选项 ' + optionLetters.join('') + ' 中'));
            }
            if (type === QType.SINGLE && chars.length !== 1) {
              issues.push(new ImportIssue(r.startLine, true,
                '单选题答案只能有一个字母，当前为「' + answerText + '」'));
            }
            if (type === QType.MULTI && chars.length < 2) {
              issues.push(new ImportIssue(r.startLine, false,
                '多选题答案只有一个字母，请确认是否应为单选'));
            }
            letters = chars;
          }
        }
      } else if (type === QType.JUDGE) {
        if (r.answers.length !== 1 || answerText.trim().length === 0) {
          issues.push(new ImportIssue(r.startLine, true,
            '判断题需要且只能有一条【答案】（对 / 错）'));
        } else {
          const yes = ['对', '正确', '√', '✓', 'T', 'TRUE', '是', '1'];
          const no = ['错', '错误', '×', '✗', 'F', 'FALSE', '否', '0'];
          const norm = answerText.trim().toUpperCase();
          if (yes.includes(norm)) {
            judge = true;
          } else if (no.includes(norm)) {
            judge = false;
          } else {
            judge = null;
          }
          if (judge === null) {
            issues.push(new ImportIssue(r.startLine, true,
              '判断题答案只能写「对」或「错」，当前为「' + answerText + '」'));
          }
        }
      } else if (type === QType.FILL) {
        if (r.answers.length === 0) {
          issues.push(new ImportIssue(r.startLine, true,
            '填空题至少需要一行【答案】（每个空一行，同一空的多个答案用 | 分隔）'));
        }
        for (let bi = 0; bi < r.answers.length; bi++) {
          const parts = r.answers[bi].text.split('|');
          const alts: string[] = [];
          for (const part of parts) {
            const t = part.trim();
            if (t.length > 0) {
              alts.push(t);
            }
          }
          if (alts.length === 0) {
            issues.push(new ImportIssue(r.startLine, true, '填空题存在空的【答案】'));
          }
          fills.push(alts);
        }
      } else {
        if (r.answers.length === 0 || answerText.trim().length === 0) {
          issues.push(new ImportIssue(r.startLine, true,
            qtypeLabel(type) + '题缺少【答案】参考答案'));
        }
        reference = answerText;
      }

      checkText(stem, '题干', r.stemLine, assetRoot, issues);
      checkText(r.explanation === null ? '' : r.explanation, '解析', r.stemLine, assetRoot, issues);
      for (let oi = 0; oi < options.length; oi++) {
        checkText(options[oi], '选项' + String.fromCharCode(65 + oi), r.optionsLine, assetRoot, issues);
      }
      if (type === QType.FILL) {
        for (const alts of fills) {
          for (const alt of alts) {
            checkText(alt, '答案', r.startLine, assetRoot, issues);
          }
        }
      }
      if (reference.length > 0) {
        checkText(reference, '答案', r.startLine, assetRoot, issues);
      }

      parsedQuestions.push(new ParsedQuestion(
        qid, r.startLine, type, stem, options, letters, judge, fills,
        reference, r.explanation === null ? '' : r.explanation.trim(), points
      ));
    }
    parsedChapters.push(new ParsedChapter(rawCh.title, parsedQuestions));
  }

  let totalQuestions = 0;
  for (const ch of parsedChapters) {
    totalQuestions += ch.questions.length;
  }
  if (totalQuestions === 0) {
    issues.push(new ImportIssue(0, true, '没有解析到任何题目：每道题都要以【题目】块开始'));
  }
  const nonEmpty = parsedChapters.filter((ch: ParsedChapter) => ch.questions.length > 0);
  return new ParsedBank(bankName.trim(), nonEmpty, issues);
}
