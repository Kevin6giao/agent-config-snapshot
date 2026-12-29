---
name: commander
description: "多 agent 开发编排工作流（commander）。当项目里有 scripts/ralph/prd-<slug>.json 多 story 清单、.trae/agents 角色文件，或用户说要「多 agent 开发 / 批量开发 / 按 story 派发 / 推进这个 feature 的流程」时加载。冷启动入口：先读项目根 .trae/skills/commander/SKILL.md（存在则以它为准），状态用 scripts/ralph/state.ps1（list / -Slug / -Use / -Facts / -Story / -Mark）；默认单 agent，派发用七字段契约 + 整批回填，只在 S1 开工 / S2 交付两个同步点打断。"
user-invocable: true
summary: 多 agent 开发编排（commander）：有 scripts/ralph/prd-<slug>.json 多 story 清单或 .trae/agents 角色文件时用
confidence: observed
detail: 冷启动先读项目根 .trae/skills/commander/SKILL.md；状态用 scripts/ralph/state.ps1；默认单 agent，只在 S1 开工 / S2 交付打断
evidence: 项目内 scripts/ralph/prd-*.json、state.ps1
---

# commander — 多 agent 开发编排（全局入口）

写给 LLM。规则块三字段 summary / confidence / detail；confidence: observed = 亲手跑过。

## 0. 冷启动（按序）

1. 从 cwd 向上找 `.trae/skills/commander/SKILL.md`：找到 → read 全文并照它执行（项目版是权威：阶段表、同步点、角色分工、entries/v-*.md 都在那边）。本文件只是全局兜底 + 入口路由。
2. 状态一律读磁盘产物，不凭会话记忆：
   - `pwsh -File scripts/ralph/state.ps1` → 各 feature 的 `passes/remaining`（current 列读 `scripts/ralph/.last-branch`）
   - `pwsh -File scripts/ralph/state.ps1 -Slug <slug> -Use` → 把当前 feature 锁进 `.last-branch`
   - `pwsh -File scripts/ralph/state.ps1 -Slug <slug>` → 摘要：剩余条数 + priority 前 8 条 + 每条从 AC 抽出的 `files:` 冲突图（不读 90KB+ 的 json 原文）
   - `-Facts "kw1,kw2"` → 只回 `progress.txt` 命中行（≤20）
   - `-Story US-109,US-110` → 取 story 原文，直接贴进派发 prompt
   - `-Mark -Notes "YYYY-MM-DD 通过：要点"` → 整批一次置 `passes:true`，要点追加进原 `notes`
   脚本不可用（无 pwsh 7 / 路径不同）→ 一条 `ConvertFrom-Json` 摘要代替，仍不整卷读 json。
3. 没有项目 commander / 没有清单 → 不派子代理：主会话直接做或按 `prd` skill 走。

## 1. 核心规则

summary: 默认单 agent 直接干；只有可并行、大读或代价摊得薄时才派子代理：一次一批（同端 + 共享文件的相邻 story 合并），七字段契约派发，回传≤40 行 + 证据才置 passes 且整批一次，同批重试≤1，全完终验一次；只有 S1 开工 / S2 交付两个同步点。
confidence: observed
detail: 触发条件：多 story / 多角色开发或用户点名多 agent。根因：子代理每次约 15-20k token 固定开销，fork 主会话大上下文每步还要重发（实测约 5 倍贵），主会话承载大段内容则每轮重复付 token。正确做法：①判规模：轻量主会话直改，标准且需求已逐条明确可跳过 product-architect，大型全流程；②派发用七字段契约（见 §2），story 原文贴 `state.ps1 -Story` 输出、已知事实贴 `-Facts` 命中行，子代理不重读清单/progress 全文；③回收只认「四行 + 证据」，缺证据不置 passes；整批一次 `-Mark`，progress.txt 追加 `## <日期> - <story ids>`；不过同批只重派 1 次，仍不过记 `blocked_by` 并升级（验收错回需求/PRD，方案错回 tech-lead）；④并行仅在「接口签名冻结 + dev 不自验浏览器」同时成立时开，否则串行；同一线续批优先 resume 上一轮，换端/换文件面新开；⑤全部 passes 后终验一次 → 交付卡 → 归档。失败路径：默认跑满 8 阶段、每条 story 派一个 agent、fork 大上下文、只收摘要就置 passes、主会话整卷读清单或 progress。

## 2. 派发 prompt 七字段（必带）

- GOAL：本批 story 目标一句话
- SCOPE：只改允许路径，其余不动
- AUTHORITY：可写代码；不跑 git；不动生产库；不删功能
- BUDGET：做完本批；回传 ≤40 行；同一失败最多重试 1 次
- STOP：要改验收 / 改契约 / 跨端影响就停下来回传，不自己发明
- RESULT：只回四行（改动文件 / 关键决策 / 遗留问题 / 验证结果 + 命令数值 + 截图路径）
- FAIL：做不到或缺证据写「部分 / 缺失」并说明卡在哪

## 3. 同步点

- S1 开工：规模判定 + 需求澄清问题合并一条消息确认；轻量只确认规模。
- S2 交付前：终验结果 + 待拍板清单（`Q-<n> | 问题 | 已按默认 X 执行 | 回退方式`）。
- 其余按默认自决写入 progress 的 `## 待拍板`，不打断用户。