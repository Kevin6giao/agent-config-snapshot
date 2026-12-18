#!/usr/bin/env python3
"""prd skill 的机械门禁。

用法: python check_prd.py <prd.md> --stage {2,3,4,5}
--stage N 会检查阶段 2 的核心约束，以及直到 N 为止各阶段记录的约束。
exit 0 = 通过；exit 1 = 有未过项。
"""
from __future__ import annotations

import argparse
import re
import sys
from collections import defaultdict
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

PLACEHOLDER_RE = re.compile(r"TODO|TBD|待补充|…|<[^<>\n]{1,60}>")
VAGUE_RE = re.compile(r"功能正常|合理|相关|等等|已测试|确认没问题|优化|完善|正常")
INLINE_CODE_RE = re.compile(r"`[^`]*`")

AC_RE = re.compile(r"^- AC-(\d{3})\.(\d+) \| 验证：(.+?) \| 挂靠：(E-\d{2}|需求指定)$")
US_RE = re.compile(r"^### US-(\d{3})(?:\s|$)")
SECTION_RE = re.compile(r"^## (\d+)\s+(.*)$")
RECORD_RE = re.compile(r"^## (实施计划|审查记录|交付记录)（")
TASK_RE = re.compile(r"^\|\s*T-\d{2}\s*\|")
F_RE = re.compile(r"^- \[(阻塞|重要|建议)\] (F-\d+) \| (.+)$")
CONCLUSION_RE = re.compile(r"^结论：阻塞 (\d+) / 重要 (\d+) / 建议 (\d+)$")
RANGE_RE = re.compile(r"^范围[:：]\s*`?[0-9a-fA-F]{4,}\.\.[0-9a-fA-F]{4,}`?$")
HEADER_RE = re.compile(r"^(状态|阶段|档位|更新|blocked-on|日期):\s*(.+?)\s*$")


def unfenced(lines):
    inside = False
    for i, line in enumerate(lines):
        if line.strip().startswith("```"):
            inside = not inside
            continue
        if inside:
            continue
        yield i, line


def strip_inline_code(text):
    return INLINE_CODE_RE.sub(lambda m: " " * len(m.group(0)), text)


class Gate:
    def __init__(self, path: Path, stage: int):
        self.path = path
        self.stage = stage
        self.lines = path.read_text(encoding="utf-8-sig").splitlines()
        self.root = path.parent.parent if path.parent.name == "tasks" else path.parent
        self.fails: list[str] = []
        self.ac_ids: list[str] = []

    def fail(self, rule, msg, lineno=None):
        loc = f" L{lineno}" if lineno else ""
        self.fails.append(f"{rule}{loc}: {msg}")

    # ---------- 解析 ----------
    def headers(self):
        hdr = {}
        for line in self.lines:
            if line.startswith("## "):
                break
            m = HEADER_RE.match(line.strip())
            if m:
                hdr[m.group(1)] = m.group(2)
        return hdr

    def sections(self):
        marks = [i for i, l in enumerate(self.lines) if l.startswith("## ")]
        secs = {}
        for pos, i in enumerate(marks):
            m = SECTION_RE.match(self.lines[i])
            if not m:
                continue
            end = marks[pos + 1] if pos + 1 < len(marks) else len(self.lines)
            secs[int(m.group(1))] = (
                i,
                [(k + 1, self.lines[k]) for k in range(i + 1, end)],
            )
        return secs

    def records(self):
        out = defaultdict(list)
        marks = [i for i, l in enumerate(self.lines) if l.startswith("## ")]
        for pos, i in enumerate(marks):
            m = RECORD_RE.match(self.lines[i])
            if not m:
                continue
            end = marks[pos + 1] if pos + 1 < len(marks) else len(self.lines)
            out[m.group(1)].append((i, [(k + 1, self.lines[k]) for k in range(i + 1, end)]))
        return out

    @staticmethod
    def subsecs(body):
        out = {}
        cur = None
        for ln, t in body:
            if t.startswith("### "):
                cur = t[4:].strip()
                out[cur] = []
            elif cur is not None:
                out[cur].append((ln, t))
        return out

    def check_vague(self, text, where, lineno):
        m = VAGUE_RE.search(text)
        if m:
            self.fail("VAGUE", f"{where} 期望含空话词「{m.group(0)}」", lineno)

    # ---------- 阶段 2 核心 ----------
    def check_core(self):
        hdr = self.headers()
        for k in ("状态", "阶段", "档位", "更新", "blocked-on", "日期"):
            if k not in hdr:
                self.fail("HEADER", f"缺头部字段 `{k}`")
        if hdr.get("状态") not in ("draft", "frozen"):
            self.fail("HEADER", f"状态 必须 draft/frozen，当前 {hdr.get('状态')!r}")
        if hdr.get("档位") not in ("轻量", "标准"):
            self.fail("HEADER", f"档位 必须 轻量/标准，当前 {hdr.get('档位')!r}")
        if hdr.get("blocked-on", "无") != "无":
            self.fail("HEADER", f"blocked-on={hdr.get('blocked-on')}，阻塞未清不可过门")

        # 占位符
        for i, line in unfenced(self.lines):
            cleaned = strip_inline_code(line)
            for m in PLACEHOLDER_RE.finditer(cleaned):
                self.fail("PLACEHOLDER", f"占位符「{m.group(0)}」", i + 1)

        secs = self.sections()
        tier = hdr.get("档位", "标准")
        required = (
            [0, 3, 5, 6, 10, 11, 12]
            if tier == "轻量"
            else [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12]
        )
        for n in required:
            if n not in secs:
                self.fail("SECTION", f"缺 `## {n}` 段")
        missing = [n for n in required if n not in secs]
        if missing:
            return

        nonempty = [0, 3, 5, 6, 10, 11]
        if tier != "轻量":
            nonempty += [1, 2, 4, 8]
        for n in nonempty:
            body = "\n".join(t for _, t in secs[n][1]).strip()
            if not body:
                self.fail("SECTION", f"§{n} 为空", secs[n][0] + 1)

        # §5 非目标
        if not any(re.match(r"^\s*- .+", t) for _, t in secs[5][1]):
            self.fail("§5", "非目标需至少一条 `- `", secs[5][0] + 1)

        # §6 E-nn
        e_ids = set()
        for _, t in secs[6][1]:
            m = re.match(r"^\|\s*(E-\d{2})\s*\|", t)
            if m:
                e_ids.add(m.group(1))
        none_ok = any(
            re.search(r"无现有实现（已查：[^）]+）", t) for _, t in secs[6][1]
        )
        if not e_ids and not none_ok:
            self.fail(
                "§6",
                "需至少一条 `| E-nn |` 或 `无现有实现（已查：<工具/查询>）`",
                secs[6][0] + 1,
            )

        # §11 反向验证
        found = False
        for ln, t in secs[11][1]:
            if t.startswith("反向验证："):
                found = True
                if not all(x in t for x in ("tech-lead", "dev", "tester")):
                    self.fail("§11", "反向验证行需含 tech-lead / dev / tester 三视角", ln)
                if re.search(r"（未答|未答）|未答\s*→|→\s*未答|[:：]\s*未答", t):
                    self.fail("§11", "反向验证行仍有未答项", ln)
        if not found:
            self.fail("§11", "缺 `反向验证：...` 行", secs[11][0] + 1)

        # §3 US / AC
        self.check_stories(secs, e_ids)

        # §9 成功指标（标准档）
        if tier != "轻量":
            body = [t for _, t in secs[9][1]]
            ok = False
            for t in body:
                if "不适用：" in t and t.split("不适用：", 1)[1].strip():
                    ok = True
            for t in body:
                s = t.strip()
                if not s.startswith("|") or re.match(r"^\|\s*[-: ]+\|", s):
                    continue
                cells = [c.strip() for c in s.strip("|").split("|")]
                if len(cells) == 5 and cells[0] != "指标" and all(cells):
                    ok = True
            if not ok:
                self.fail(
                    "§9",
                    "需 5 列齐全的指标行，或 `不适用：<理由>`",
                    secs[9][0] + 1,
                )

    def check_stories(self, secs, e_ids):
        blocks = []  # (us, start_ln, [(ln, t)])
        cur = None
        for ln, t in secs[3][1]:
            m = US_RE.match(t)
            if m:
                cur = [m.group(1), ln, []]
                blocks.append(cur)
            elif cur is not None:
                cur[2].append((ln, t))
        if not blocks:
            self.fail("US", "§3 无 `### US-###`", secs[3][0] + 1)
            return

        seen_ac = set()
        for us, start_ln, blk in blocks:
            has_desc = any(re.match(r"^描述：\s*\S", t.strip()) for _, t in blk)
            if not has_desc:
                self.fail("US", f"US-{us} 缺 `描述：` 行", start_ln + 1)
            n_ac = 0
            for ln, t in blk:
                s = t.strip()
                if re.match(r"^- \[ \] AC-", s):
                    self.fail("AC", "AC 行不用 checkbox，写 `- AC-...`", ln)
                if not s.startswith("- AC-"):
                    continue
                n_ac += 1
                m = AC_RE.match(s)
                if not m:
                    self.fail("AC", f"AC 行格式不符: {s[:90]}", ln)
                    continue
                ac_us, num, verify, anchor = m.groups()
                aid = f"AC-{ac_us}.{num}"
                if ac_us != us:
                    self.fail("AC", f"US-{us} 块内出现 {aid}", ln)
                if aid in seen_ac:
                    self.fail("AC", f"重复编号 {aid}", ln)
                seen_ac.add(aid)
                self.ac_ids.append(aid)
                if "→" not in verify:
                    self.fail("AC", f"{aid} 验证缺 `→` 期望", ln)
                else:
                    expect = verify.split("→", 1)[1].strip()
                    if not expect:
                        self.fail("AC", f"{aid} 缺期望", ln)
                    else:
                        self.check_vague(expect, aid, ln)
                if anchor.startswith("E-") and anchor not in e_ids:
                    self.fail("AC", f"{aid} 挂靠 {anchor} 不在 §6", ln)
            if n_ac == 0:
                self.fail("US", f"US-{us} 无 AC 行", start_ln + 1)

    # ---------- 阶段 3 ----------
    def check_plan(self, recs):
        plans = recs.get("实施计划", [])
        if not plans:
            self.fail("PLAN", "缺 `## 实施计划（日期）`")
            return
        idx, bl = plans[-1]
        text = "\n".join(t for _, t in bl)
        if not re.search(r"^基准:\s*\S", text, re.M):
            self.fail("PLAN", "缺 `基准: <sha>`", idx + 1)

        counts = defaultdict(int)
        n_tasks = 0
        for ln, t in bl:
            if not TASK_RE.match(t.strip()):
                continue
            cells = [c.strip() for c in t.strip().strip("|").split("|")]
            if len(cells) != 7:
                self.fail("PLAN", f"任务行需 7 列: {t[:70]}", ln)
                continue
            n_tasks += 1
            tid, usac, step, files, verify, rollback, deps = cells
            if not re.search(r"US-\d{3}", usac) or not re.search(r"AC-\d{3}\.\d+", usac):
                self.fail("PLAN", f"{tid} 需带 US-### 与 AC-###.#", ln)
            for u in re.findall(r"US-\d{3}", usac):
                counts[u] += 1
            if not step:
                self.fail("PLAN", f"{tid} 步骤为空", ln)
            if not files:
                self.fail("PLAN", f"{tid} 文件为空", ln)
            if "→" not in verify:
                self.fail("PLAN", f"{tid} 验证单元格缺 `→`", ln)
            else:
                self.check_vague(verify.split("→", 1)[1], f"{tid} 验证", ln)
            if not rollback:
                self.fail("PLAN", f"{tid} 回滚为空", ln)
            if not deps:
                self.fail("PLAN", f"{tid} 依赖为空", ln)
        if n_tasks == 0:
            self.fail("PLAN", "任务表无 T- 行", idx + 1)
        else:
            for us in sorted({a.split(".")[0].replace("AC-", "US-") for a in self.ac_ids}):
                if counts.get(us, 0) == 0:
                    self.fail("PLAN", f"{us} 无任务")
            for u, c in counts.items():
                if c > 10:
                    self.fail("PLAN", f"{u} 拆出 {c} 条任务 >10")

        sub = self.subsecs(bl)
        nod = sub.get("不做什么")
        if nod is None:
            self.fail("PLAN", "缺 `### 不做什么`", idx + 1)
        elif not any(re.match(r"^\s*- .+\S", t) for _, t in nod):
            self.fail("PLAN", "`不做什么` 需至少一条 `- `")

        risk = sub.get("风险与未知")
        if risk is None:
            self.fail("PLAN", "缺 `### 风险与未知`", idx + 1)
        else:
            ulines = [(ln, t) for ln, t in risk if re.match(r"^- U-\d+", t.strip())]
            plain = "\n".join(t for _, t in risk).strip()
            if ulines:
                for ln, t in ulines:
                    if not re.match(r"^- U-\d+ \| .+ \| 确认：.+$", t.strip()):
                        self.fail("PLAN", f"U 行格式应为 `- U-nn | <未知> | 确认：<手段>`", ln)
            elif plain not in ("无", "- 无"):
                self.fail("PLAN", "`风险与未知` 需列 `U-` 行或写 `无`")

    # ---------- 阶段 4 ----------
    def check_review(self, recs):
        reviews = recs.get("审查记录", [])
        if not reviews:
            self.fail("REVIEW", "缺 `## 审查记录（日期 时间）`")
            return
        idx, bl = reviews[-1]
        if not any(RANGE_RE.match(t.strip()) for _, t in bl):
            self.fail("REVIEW", "审查记录缺 `范围: <base>..<head>`", idx + 1)

        reviewed = set()
        for ln, t in bl:
            s = t.strip()
            if not s.startswith("|"):
                continue
            cells = [c.strip() for c in s.strip("|").split("|")]
            if len(cells) != 3 or not re.match(r"^AC-\d{3}\.\d+$", cells[0]):
                continue
            aid, pos, verify = cells
            reviewed.add(aid)
            if not pos or pos in ("未实现", "无"):
                self.fail("REVIEW", f"{aid} 缺实现位置", ln)
            if not verify:
                self.fail("REVIEW", f"{aid} 缺验证", ln)
        for aid in self.ac_ids:
            if aid not in reviewed:
                self.fail("REVIEW", f"{aid} 未出现在 AC 对照表")

        counts = {"阻塞": 0, "重要": 0, "建议": 0}
        for ln, t in bl:
            m = F_RE.match(t.strip())
            if not m:
                continue
            sev, fid, rest = m.groups()
            counts[sev] += 1
            cells = [c.strip() for c in rest.split("|")]

            def field(prefix):
                for c in cells:
                    if c.startswith(prefix):
                        return c[len(prefix):].strip()
                return None

            pos = field("位置：")
            why = field("为什么：")
            fix = field("修法：")
            status = field("状态：")
            if not pos:
                self.fail("REVIEW", f"{fid} 缺 `位置：`", ln)
            if not why:
                self.fail("REVIEW", f"{fid} 缺 `为什么：`", ln)
            if not fix:
                self.fail("REVIEW", f"{fid} 缺 `修法：`", ln)
            if status not in ("待修", "已修"):
                self.fail("REVIEW", f"{fid} `状态：` 须为 待修/已修", ln)
            if sev == "阻塞":
                repro = field("复现：")
                if not repro or repro in ("N/A", "无", "-"):
                    self.fail("REVIEW", f"{fid} 阻塞发现缺 `复现：`", ln)
                if status != "已修":
                    self.fail("REVIEW", f"{fid} 阻塞发现未修（状态：{status}）", ln)

        concl = None
        for _, t in bl:
            m = CONCLUSION_RE.match(t.strip())
            if m:
                concl = tuple(int(x) for x in m.groups())
        if concl is None:
            self.fail("REVIEW", "缺 `结论：阻塞 n / 重要 m / 建议 k`", idx + 1)
        else:
            want = (counts["阻塞"], counts["重要"], counts["建议"])
            if concl != want:
                self.fail("REVIEW", f"结论计数 {concl} 与发现行 {want} 不一致")

    # ---------- 阶段 5 ----------
    def check_delivery(self, recs):
        dels = recs.get("交付记录", [])
        if not dels:
            self.fail("DELIVER", "缺 `## 交付记录（日期 时间）`")
            return
        idx, bl = dels[-1]
        sub = self.subsecs(bl)
        need = ("改了什么", "怎么验的", "验证输出", "验收对照", "没验证的部分", "回滚")
        for h in need:
            if h not in sub:
                self.fail("DELIVER", f"缺 `### {h}`", idx + 1)

        text = "\n".join(t for _, t in bl)
        if not re.search(r"^提交范围[:：]\s*\S+\.\.\S+", text, re.M):
            self.fail("DELIVER", "缺 `提交范围: <base>..<head>`", idx + 1)
        if not re.search(r"^返工[:：]\s*阻塞\s*\d+\s*/\s*重要\s*\d+\s*/\s*轮次\s*\d+", text, re.M):
            self.fail("DELIVER", "缺 `返工: 阻塞 n / 重要 m / 轮次 k`", idx + 1)

        rows = {}
        for ln, t in sub.get("验收对照", []):
            s = t.strip()
            if not s.startswith("|"):
                continue
            cells = [c.strip() for c in s.strip("|").split("|")]
            if len(cells) != 3 or not re.match(r"^AC-\d{3}\.\d+$", cells[0]):
                continue
            rows[cells[0]] = (cells[1], cells[2], ln)
        for aid in self.ac_ids:
            if aid not in rows:
                self.fail("DELIVER", f"{aid} 未出现在验收对照")
                continue
            status, out_cell, ln = rows[aid]
            if status not in ("通过", "未验证"):
                self.fail("DELIVER", f"{aid} 状态须为 通过/未验证", ln)
            if not out_cell:
                self.fail("DELIVER", f"{aid} 缺输出路径", ln)
            if status == "通过":
                paths = [p for p in re.findall(r"`([^`]+)`", out_cell) if p.startswith("tasks/")]
                if not paths:
                    self.fail("DELIVER", f"{aid} 通过须附 `tasks/.../verify/...` 输出路径", ln)
                for p in paths:
                    if not (self.root / p).is_file():
                        self.fail("DELIVER", f"输出文件不存在: {p}", ln)

        unverified = any(r[0] == "未验证" for r in rows.values())
        nv = sub.get("没验证的部分", [])
        nv_text = "\n".join(t for _, t in nv).strip()
        if not nv_text:
            self.fail("DELIVER", "`没验证的部分` 为空", idx + 1)
        if unverified and re.fullmatch(r"[- ]*无\s*", nv_text):
            self.fail("DELIVER", "存在未验证 AC，但 `没验证的部分` 写 `无`", idx + 1)

        focus = sub.get("改了什么", []) + sub.get("怎么验的", []) + sub.get("回滚", [])
        if not [t for _, t in focus if t.strip()]:
            self.fail("DELIVER", "`改了什么` / `怎么验的` / `回滚` 不能全空", idx + 1)

        voiced = sub.get("验证输出", [])
        vpaths = set()
        for _, t in voiced:
            for p in re.findall(r"`([^`]+)`", t):
                if p.startswith("tasks/"):
                    vpaths.add(p)
                    if not (self.root / p).is_file():
                        self.fail("DELIVER", f"验证输出文件不存在: {p}")
        passed = any(r[0] == "通过" for r in rows.values())
        if passed and not vpaths and not any(t.strip().startswith("- `tasks/") for _, t in voiced):
            if "无`" not in "\n".join(t for _, t in voiced):
                self.fail("DELIVER", "有通过的 AC，但 `验证输出` 未引用任何输出文件", idx + 1)

        reviews = recs.get("审查记录", [])
        if reviews:
            _, rbl = reviews[-1]
            for ln, t in rbl:
                s = t.strip()
                m = F_RE.match(s)
                if m and m.group(1) == "阻塞" and "状态：待修" in s:
                    self.fail("DELIVER", "最后一条审查记录仍有阻塞未修", ln)

    # ---------- 汇总 ----------
    def run(self):
        if not self.path.is_file():
            print(f"FAIL | PRD 不存在: {self.path}")
            return 1
        self.check_core()
        recs = self.records()
        if self.stage >= 3:
            self.check_plan(recs)
        if self.stage >= 4:
            self.check_review(recs)
        if self.stage >= 5:
            self.check_delivery(recs)

        if self.fails:
            print(f"FAIL | {self.path} | stage {self.stage} | {len(self.fails)} 项")
            for f in self.fails:
                print(" - " + f)
            return 1
        print(f"PASS | {self.path} | stage {self.stage}")
        return 0


def main():
    ap = argparse.ArgumentParser(description="prd skill gate")
    ap.add_argument("prd", help="path to tasks/prd-<feature>.md")
    ap.add_argument("--stage", type=int, choices=[2, 3, 4, 5], required=True)
    args = ap.parse_args()
    return Gate(Path(args.prd).resolve(), args.stage).run()


if __name__ == "__main__":
    sys.exit(main())