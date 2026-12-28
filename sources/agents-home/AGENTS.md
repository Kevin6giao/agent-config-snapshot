<!-- AGENT-MEMORY:BEGIN -->
## Agent memory + project fact - cold-start contract (LLM-readable; order is mandatory)
- STORES: global %USERPROFILE%\.agents\memory (BRIEF.md=rules, MEMORY.md=hot zone, entries/=detail, state/=usage+search-log) | project <project>/fact/ (4 fields per fact/_TEMPLATE.md; rules in fact/_spec.json).
- SESSION START (mandatory order; no human gate):
  1) run `am start` — auto review/promote pending, rebuild, print global hot zone + project fact block. If it reports no project fact/: run `fact init` once at the project root, then `am start`.
  2) before debugging: run `am search "<raw error snippet>"` and `fact grep "<keyword>"`. Hit adopted -> `am used <id>`; detail -> `fact show <slug>`.
- WRITE (agent completes end-to-end; do not ask the user to review or promote):
  - project-only conclusion: `fact new <slug>` -> fill summary/confidence/detail/evidence per fact/_TEMPLATE.md -> `fact check` ERR=0. Leave it as pending-<slug>.md; `am review` auto-promotes observed+complete ones to global memory and archives them under fact/.promoted/.
  - cross-project conclusion: `am add <type> "<title>" -symptom "..." -root "..." -fix "..." -verify "..." -failed "..." -source "<where>" -tags a,b`; replaced conclusion: add with `-supersedes <old-id>`; duplicates: `am merge "<title>" --ids id1,id2 ...`.
- SESSION END (order): overwrite project fact/STATUS.md (`fact status new` shell; doing/next/blocked) -> `am handoff -note "..." -failed "..." -next "..."`.
- MAINTAIN (automatic): session start runs review; Windows task AgentMemory-Review runs `am review`; `am doctor --fix`; `am eval`; `am searches [N]`; `fact check`; `fact index`. Cross-machine: `am export` -> `am import <file>` (id-deduped).
- MCP (DSH): `mcp__am__am_start` / `am_brief` / `am_search` / `am_used` / `am_add` / `am_review` / `am_handoff`.
<!-- AGENT-MEMORY:END -->

<!-- RESEARCH-WORKFLOW:BEGIN -->
## 外部取证工作流（github-search + playwright-cli；自动触发，agent 自己加载，不等用户点名）
- 触发：需要外部事实就加载对应 skill——GitHub 仓库/issue/PR/code/函数/报错 → `github-search`；其它网页搜索/抓正文/接口 JSON/DOM 验证/前端验收 → `playwright-cli`；只在项目内能答的归 `fact/`/`am`，不外部检索。
- 顺序：先 `read <cwd>/.github/searches/INDEX.md`（无文件=空台账；命中直接复用；先看「已失效 / 别再搜」）→ 选通道（GitHub 走 `Gs-*`；其它网页走 `pwc.ps1 search|read|grab|start`；两者同一 Chrome 会话）→ 读主源原文验证 → `Gs-Dump` 落四字段 `<v|q|x>-<slug>.md` + INDEX + 查询串 → `Pwc-Done` → 回答带证据。全文：`~/.agents/skills/github-search/references/workflow.md`。
<!-- RESEARCH-WORKFLOW:END -->