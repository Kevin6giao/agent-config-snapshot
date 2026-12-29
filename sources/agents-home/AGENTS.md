---
summary: 本机全局 agent 规则：全局记忆与项目 fact 的冷启动、写入、检索契约，加外部取证工作流路由
confidence: observed
detail: 冷启动 am start；项目结论走 fact new → fact check → am review 晋升；查用 am search + fact search；取证走 github-search / playwright-cli
evidence: memory/BRIEF.md；memory/_spec.json 约定；正文
---

<!-- AGENT-MEMORY:BEGIN -->
## Agent memory + project fact
- 冷启动先 `am start`（review+rebuild+热区+项目 fact 块）；项目无 fact/ 时 `fact init` 一次再跑。
- 项目结论 `fact new <slug>` → 四字段 → `fact check` ERR=0（待审 `pending-*` 由 `am review` 晋升）；全局经验 `am add`。写法与预算只认 `~/.agents/memory/BRIEF.md`、`fact/_spec.json`。
- 查：`am search "<原文>"` + `fact search "<词>"`（排名；或 `fact grep <正则>`），沿用后记 `am used <id>` / `fact used <slug>`；维护：`fact stale`、`fact consolidate`（只读提案）、`fact eval`（hit@k）。收尾：覆盖 `fact/STATUS.md`（doing/next/blocked）→ `am handoff -note "..." -failed "..." -next "..."`。
<!-- AGENT-MEMORY:END -->

<!-- RESEARCH-WORKFLOW:BEGIN -->
## 外部取证工作流（github-search + playwright-cli；自动触发，agent 自己加载，不等用户点名）
- 入口：`. "$env:USERPROFILE\.agents\skills\research.ps1"`（一次加载 Gs-* / Pwc-* / Pws-* / 台账函数）。
- 三步（GitHub；其它网页把 Gs-Search/Gs-Read/Gs-Pages 换成 Pws-Search/Pws-Read）：
  `Gs-Search -Query '<q>|<type>' -Check -Log` → 读原文 `Gs-Pages -Url '<url>' -Extract readme -Max 150000`（或 `Gs-Read`）
  → 落盘 `Gs-Dump -Slug v-<slug> -Summary "…" -Detail "…" -Evidence "…" -Index "…" -Queries @('<q>|<type>|<n>') -Close`。
- 台账：`ledgerHits` 命中即复用；同主题 `-Update`；零结果 `-DeadEnd`；不齐 `Test-GsLedger -Json` → `Repair-GsIndex`；自检 `Gs-SelfTest` / `Pws-SelfTest`。
- 全文唯一事实源：`~/.agents/skills/github-search/references/workflow.md`；项目内能答走 `fact/`/`am`，不外部检索。
<!-- RESEARCH-WORKFLOW:END -->
