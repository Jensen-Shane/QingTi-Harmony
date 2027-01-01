#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""校验「轻题」题库 Markdown，并打包为可直接导入的 .zip。

用法：
    python build_bank_zip.py <输入目录或 .md> <输出.zip>

打包结果只包含：唯一的题库 .md（放在 zip 根目录）+ 题库中实际引用到的图片（保持相对路径）。
存在任何错误时不生成 zip，并按行号列出问题。
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")

# 题型 -> (默认分值, 类别)
TYPES: dict[str, tuple[float, str]] = {
    "单选": (2.0, "choice"),
    "多选": (3.0, "choice"),
    "判断": (1.0, "judge"),
    "填空": (2.0, "fill"),
    "解答": (10.0, "subject"),
    "计算": (10.0, "subject"),
}

MARKER_RE = re.compile(r"^【(题目|类型|分值|ID|题干|选项([A-H])|答案|解析)】\s*(.*)$")
IMAGE_RE = re.compile(r"!\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")

JUDGE_YES = {"对", "正确", "√", "✓", "T", "TRUE", "是", "1"}
JUDGE_NO = {"错", "错误", "×", "✗", "F", "FALSE", "否", "0"}


@dataclass
class Issue:
    line: int
    error: bool
    message: str

    def format(self) -> str:
        return f"第 {self.line} 行：{self.message}" if self.line > 0 else self.message


@dataclass
class RawQuestion:
    start_line: int
    type_raw: str | None = None
    type_line: int = 0
    points_raw: str | None = None
    explicit_id: str | None = None
    stem_lines: list[str] | None = None
    stem_line: int = 0
    explanation_lines: list[str] | None = None
    explanation_line: int = 0
    options: dict[str, list[str]] = field(default_factory=dict)
    options_line: int = 0
    answers: list[list[str]] = field(default_factory=list)
    current_field: str = "NONE"
    current_option: str | None = None
    current_answer: list[str] | None = None

    def append_line(self, text: str) -> None:
        if self.current_field == "STEM" and self.stem_lines is not None:
            self.stem_lines.append(text)
        elif self.current_field == "OPTION" and self.current_option is not None:
            self.options[self.current_option].append(text)
        elif self.current_field == "ANSWER" and self.current_answer is not None:
            self.current_answer.append(text)
        elif self.current_field == "EXPLANATION" and self.explanation_lines is not None:
            self.explanation_lines.append(text)

    def start_answer(self) -> None:
        self.current_field = "ANSWER"
        self.current_answer = []
        self.answers.append(self.current_answer)

    def start_option(self, letter: str, line: int) -> None:
        if not self.options:
            self.options_line = line
        self.options.setdefault(letter, [])
        self.current_option = letter
        self.current_field = "OPTION"


@dataclass
class BankSummary:
    bank_name: str = ""
    chapters: list[tuple[str, list[tuple[str, str, list[str], list[list[str]], str, str]]]] = field(default_factory=list)
    counts: dict[str, int] = field(default_factory=dict)
    total: int = 0
    referenced_images: set[str] = field(default_factory=set)


def issue(issues: list[Issue], line: int, message: str, error: bool = True) -> None:
    issues.append(Issue(line, error, message))


def check_text(
    text: str,
    field_name: str,
    line: int,
    asset_root: Path,
    issues: list[Issue],
    referenced_images: set[str],
) -> None:
    if not text.strip():
        return

    dollars = 0
    k = 0
    while k < len(text):
        ch = text[k]
        if ch == "\\":
            k += 2
            continue
        if ch == "$":
            dollars += 1
        k += 1
    if dollars % 2 != 0:
        issue(issues, line, f"{field_name} 的公式定界符 $ 可能不配对", error=False)

    root = asset_root.resolve()
    for match in IMAGE_RE.finditer(text):
        src = match.group(1).strip()
        if src.startswith("http://") or src.startswith("https://"):
            issue(issues, line, f"{field_name} 引用了网络图片，应用不联网，请放进 zip 的 images/：{src}")
            continue
        if src.startswith("/") or ".." in src or "\\" in src:
            issue(issues, line, f"{field_name} 图片路径不合法（只能是包内相对路径）：{src}")
            continue
        # 逐级按目录实际文件名匹配，顺带在 Windows 上发现大小写不一致
        # （Android 解包后区分大小写，大小写写错会解析失败）。
        current = root
        matched = True
        for part in (p for p in src.split("/") if p not in ("", ".")):
            if not current.is_dir():
                matched = False
                break
            try:
                names = os.listdir(current)
            except OSError:
                matched = False
                break
            if part not in names:
                matched = False
                break
            current = current / part
        if not matched or not current.is_file():
            issue(issues, line, f"{field_name} 引用的图片不存在：{src}")
            continue
        try:
            relative = current.resolve().relative_to(root)
        except ValueError:
            issue(issues, line, f"{field_name} 图片路径不合法（只能是包内相对路径）：{src}")
            continue
        referenced_images.add(relative.as_posix())


def parse_and_validate(md_text: str, asset_root: Path) -> tuple[BankSummary, list[Issue]]:
    text = md_text.lstrip("\ufeff").replace("\r\n", "\n").replace("\r", "\n")
    lines = text.split("\n")
    issues: list[Issue] = []

    bank_name = ""
    chapters: list[tuple[str, list[RawQuestion]]] = []
    current_chapter: list[RawQuestion] | None = None
    qb: RawQuestion | None = None
    fence = False
    math_block = False

    def ensure_chapter(line: int) -> None:
        nonlocal current_chapter
        if current_chapter is None:
            current_chapter = []
            chapters.append(("全部题目", current_chapter))

    def finalize_question() -> None:
        nonlocal qb
        if qb is None:
            return
        ensure_chapter(qb.start_line)
        assert current_chapter is not None
        current_chapter.append(qb)
        qb = None

    for line_no, raw in enumerate(lines, start=1):
        trimmed = raw.strip()

        # 围栏代码块只在题目字段内生效，避免把代码里的标记当成语法。
        if qb is not None and not math_block and trimmed.startswith("```"):
            qb.append_line(raw)
            fence = not fence
            continue
        if fence:
            if qb is not None:
                qb.append_line(raw)
            continue

        # 跨行块级公式 $$ 内部原样交给当前字段。
        if qb is not None and math_block:
            qb.append_line(raw)
            if raw.count("$") >= 2 and trimmed.endswith("$$"):
                math_block = False
            continue

        if qb is None:
            m = MARKER_RE.match(trimmed)
            if m is not None and m.group(1) == "题目":
                qb = RawQuestion(start_line=line_no)
                ensure_chapter(line_no)
                continue
            if trimmed == "":
                continue
            if trimmed.startswith("# "):
                title = trimmed[2:].strip()
                if title.startswith("题库："):
                    title = title[3:]
                elif title.startswith("题库:"):
                    title = title[3:]
                bank_name = title.strip()
                continue
            if trimmed.startswith("## "):
                chapter_title = trimmed[3:].strip()
                current_chapter = []
                chapters.append((chapter_title, current_chapter))
                continue
            if trimmed in ("---", "***"):
                continue
            issue(issues, line_no, f"题目块外的文字被忽略：{trimmed[:30]}", error=False)
            continue

        # 题目内部：顶格 ## 开启新章节并结束上一题。
        if raw.startswith("## "):
            finalize_question()
            chapter_title = raw.strip()[3:].strip()
            current_chapter = []
            chapters.append((chapter_title, current_chapter))
            continue

        m = MARKER_RE.match(trimmed)
        if m is not None:
            kind = m.group(1)
            rest = m.group(3)
            assert qb is not None
            if kind == "题目":
                finalize_question()
                qb = RawQuestion(start_line=line_no)
                ensure_chapter(line_no)
            elif kind == "类型":
                qb.type_raw = rest.strip()
                qb.type_line = line_no
                qb.current_field = "NONE"
            elif kind == "分值":
                qb.points_raw = rest.strip()
                qb.current_field = "NONE"
            elif kind == "ID":
                qb.explicit_id = rest.strip()
                qb.current_field = "NONE"
            elif kind == "题干":
                qb.stem_line = line_no
                qb.stem_lines = []
                qb.current_field = "STEM"
                if rest.strip():
                    qb.stem_lines.append(rest)
            elif kind == "解析":
                qb.explanation_line = line_no
                qb.explanation_lines = []
                qb.current_field = "EXPLANATION"
                if rest.strip():
                    qb.explanation_lines.append(rest)
            elif kind == "答案":
                qb.start_answer()
                if rest.strip():
                    assert qb.current_answer is not None
                    qb.current_answer.append(rest)
            elif kind.startswith("选项"):
                qb.start_option(kind[-1], line_no)
                if rest.strip():
                    qb.options[qb.current_option].append(rest)
            continue

        if trimmed.startswith("$$") and not trimmed.endswith("$$"):
            qb.append_line(raw)
            math_block = True
            continue

        qb.append_line(raw)

    finalize_question()

    summary = BankSummary(bank_name=bank_name.strip(), counts={t: 0 for t in TYPES})
    if not summary.bank_name:
        issue(issues, 0, "缺少题库名：请在文件第一行写「# 题库：名称」")

    seen_ids: set[str] = set()
    nonempty_chapters: list[tuple[str, list[tuple[str, str, list[str], list[list[str]], str, str]]]] = []

    for ch_idx, (chapter_title, raw_questions) in enumerate(chapters):
        parsed_questions: list[tuple[str, str, list[str], list[list[str]], str, str]] = []
        for q_idx, r in enumerate(raw_questions):
            type_raw = r.type_raw
            qtype: str | None = None
            if type_raw is None:
                issue(
                    issues,
                    r.type_line or r.start_line,
                    "缺少【类型】（可选：单选、多选、判断、填空、解答、计算）",
                )
            elif type_raw.strip() not in TYPES:
                issue(
                    issues,
                    r.type_line or r.start_line,
                    f"未知题型「{type_raw}」，可选：单选、多选、判断、填空、解答、计算",
                )
            else:
                qtype = type_raw.strip()

            if qtype is None:
                continue

            default_points, category = TYPES[qtype]

            stem = "\n".join(r.stem_lines).strip() if r.stem_lines else ""
            if not stem:
                issue(issues, r.stem_line or r.start_line, "缺少题干内容")

            explicit = (r.explicit_id or "").strip()
            qid = explicit if explicit else f"auto-{ch_idx + 1}-{q_idx + 1}"
            if qid in seen_ids:
                issue(issues, r.start_line, f"题目 ID 重复：{qid}")
            seen_ids.add(qid)
            if any(ch in qid for ch in (":", "/", "\\")):
                issue(issues, r.start_line, f"题目 ID 不能包含冒号、斜杠：{qid}")

            points = default_points
            if r.points_raw is not None and r.points_raw.strip() != "":
                try:
                    value = float(r.points_raw.strip())
                    if value > 0:
                        points = value
                    else:
                        raise ValueError
                except ValueError:
                    issue(issues, r.start_line, "【分值】必须是大于 0 的数字")
            del points

            options: dict[str, str] = {k: "\n".join(v).strip() for k, v in r.options.items()}
            option_letters: list[str] = []
            if category == "choice":
                if not options:
                    issue(issues, r.options_line or r.start_line, f"{qtype}题缺少选项（至少 A、B 两个）")
                keys = sorted(options.keys())
                if keys:
                    expected = [chr(ord("A") + i) for i in range(len(keys))]
                    if keys != expected:
                        issue(
                            issues,
                            r.options_line or r.start_line,
                            "选项编号必须从 A 开始连续排列，当前为：" + "".join(keys),
                        )
                    if len(keys) == 1:
                        issue(issues, r.options_line or r.start_line, "选择题至少需要两个选项")
                    for letter, content in options.items():
                        if not content:
                            issue(issues, r.options_line or r.start_line, f"选项 {letter} 内容为空")
                option_letters = keys
            elif category == "judge":
                if options:
                    issue(issues, r.options_line or r.start_line, "判断题不需要【选项】")
            else:
                if options:
                    issue(issues, r.options_line or r.start_line, f"{qtype}题不应出现【选项】")

            answer_blocks = ["\n".join(block).strip() for block in r.answers]
            answer_text = "\n".join(answer_blocks).strip()
            fills: list[list[str]] = []
            reference = ""

            if category == "choice":
                if len(r.answers) != 1 or not answer_text:
                    issue(issues, r.start_line, f"{qtype}题需要且只能有一条【答案】")
                else:
                    kept = [
                        ch
                        for ch in answer_text
                        if not ch.isspace() and ch not in ",，、;；"
                    ]
                    chars = sorted({ch.upper() for ch in kept})
                    if not chars:
                        issue(issues, r.start_line, "答案为空")
                    else:
                        invalid = [ch for ch in chars if ch not in option_letters]
                        if invalid:
                            issue(
                                issues,
                                r.start_line,
                                f"答案 {''.join(invalid)} 不在选项 {''.join(option_letters)} 中",
                            )
                        if qtype == "单选" and len(chars) != 1:
                            issue(
                                issues,
                                r.start_line,
                                f"单选题答案只能有一个字母，当前为「{answer_text}」",
                            )
                        if qtype == "多选" and len(chars) < 2:
                            issue(
                                issues,
                                r.start_line,
                                "多选题答案只有一个字母，请确认是否应为单选",
                                error=False,
                            )
            elif category == "judge":
                if len(r.answers) != 1 or not answer_text:
                    issue(issues, r.start_line, "判断题需要且只能有一条【答案】（对 / 错）")
                else:
                    norm = answer_text.strip().upper()
                    if norm not in JUDGE_YES and norm not in JUDGE_NO:
                        issue(
                            issues,
                            r.start_line,
                            f"判断题答案只能写「对」或「错」，当前为「{answer_text}」",
                        )
            elif category == "fill":
                if not r.answers:
                    issue(
                        issues,
                        r.start_line,
                        "填空题至少需要一行【答案】（每个空一行，同一空的多个答案用 | 分隔）",
                    )
                for block in answer_blocks:
                    alts = [part.strip() for part in block.split("|") if part.strip()]
                    if not alts:
                        issue(issues, r.start_line, "填空题存在空的【答案】")
                    fills.append(alts)
            else:  # 解答 / 计算
                if not r.answers or not answer_text:
                    issue(issues, r.start_line, f"{qtype}题缺少【答案】参考答案")
                reference = answer_text

            explanation = "\n".join(r.explanation_lines).strip() if r.explanation_lines else ""
            check_text(stem, "题干", r.stem_line or r.start_line, asset_root, issues, summary.referenced_images)
            check_text(explanation, "解析", r.explanation_line or r.stem_line or r.start_line, asset_root, issues, summary.referenced_images)
            for letter in sorted(options):
                check_text(options[letter], f"选项{letter}", r.options_line or r.start_line, asset_root, issues, summary.referenced_images)
            if category == "fill":
                for alts in fills:
                    for alt in alts:
                        check_text(alt, "答案", r.start_line, asset_root, issues, summary.referenced_images)
            if reference:
                check_text(reference, "答案", r.start_line, asset_root, issues, summary.referenced_images)

            parsed_questions.append((qid, qtype, [options[k] for k in sorted(options)], fills, reference, explanation))
            summary.counts[qtype] += 1
            summary.total += 1

        if parsed_questions:
            nonempty_chapters.append((chapter_title, parsed_questions))

    if summary.total == 0 and not any(i.error and "没有解析到任何题目" in i.message for i in issues):
        issue(issues, 0, "没有解析到任何题目：每道题都要以【题目】块开始")

    summary.chapters = nonempty_chapters
    return summary, issues


def locate_markdown(input_path: Path) -> tuple[Path, str | None]:
    path = input_path.resolve()
    if path.is_file():
        if path.suffix.lower() != ".md":
            return path, "输入文件必须是 .md 或包含 .md 的文件夹"
        return path, None
    if path.is_dir():
        mds = sorted(
            item for item in path.rglob("*") if item.is_file() and item.suffix.lower() == ".md"
        )
        if not mds:
            return path, "输入文件夹里没有找到 .md 题库文件"
        if len(mds) > 1:
            names = "、".join(str(m) for m in mds[:5])
            more = f" 等 {len(mds)} 个" if len(mds) > 5 else ""
            return path, f"输入文件夹里只能有一个 .md 题库文件，发现：{names}{more}"
        return mds[0], None
    return path, f"输入路径不存在：{input_path}"


def main() -> int:
    parser = argparse.ArgumentParser(description="校验轻题题库并打包为可导入的 .zip")
    parser.add_argument("input", help="题库源文件夹（内含一个 .md 与可选 images/）或单个 .md 文件")
    parser.add_argument("output", help="输出 .zip 路径")
    args = parser.parse_args()

    output_path = Path(args.output).resolve()
    if output_path.suffix.lower() != ".zip":
        print("错误：输出文件必须以 .zip 结尾。")
        return 1

    md_path, error = locate_markdown(Path(args.input))
    if error:
        print(f"错误：{error}")
        return 1

    try:
        md_text = md_path.read_text(encoding="utf-8-sig")
    except UnicodeDecodeError as exc:
        print(f"错误：题库文件不是有效的 UTF-8 编码（{md_path}）：{exc}")
        return 1
    except OSError as exc:
        print(f"错误：无法读取题库文件（{md_path}）：{exc}")
        return 1

    asset_root = md_path.parent
    summary, issues = parse_and_validate(md_text, asset_root)
    errors = [i for i in issues if i.error]
    warnings = [i for i in issues if not i.error]

    print(f"题库文件：{md_path}")
    print(f"题库名：{summary.bank_name or '（缺失）'}")
    if warnings:
        print(f"\n警告（{len(warnings)} 条）：")
        for item in warnings:
            print(f"  - {item.format()}")
    if errors:
        print(f"\n错误（{len(errors)} 条，必须全部修复）：")
        for item in errors:
            print(f"  - {item.format()}")
        print("\n未生成 zip。请修改 .md 后重新运行。")
        return 1

    output_path.parent.mkdir(parents=True, exist_ok=True)
    temp_path = output_path.with_name(output_path.name + ".tmp")
    try:
        with zipfile.ZipFile(temp_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
            zf.write(md_path, arcname=md_path.name)
            for rel in sorted(summary.referenced_images):
                zf.write((asset_root / rel).resolve(), arcname=rel)
        temp_path.replace(output_path)
    except OSError as exc:
        if temp_path.exists():
            temp_path.unlink(missing_ok=True)
        print(f"错误：写入 zip 失败：{exc}")
        return 1

    type_summary = "、".join(f"{name} {summary.counts[name]}" for name in TYPES)
    print(f"\n章节数：{len(summary.chapters)}　题目数：{summary.total}（{type_summary}）")
    print(f"已生成：{output_path}（{output_path.stat().st_size} 字节）")
    print("zip 内容：")
    print(f"  - {md_path.name}")
    for rel in sorted(summary.referenced_images):
        print(f"  - {rel}")
    print("\n校验通过：没有错误。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
