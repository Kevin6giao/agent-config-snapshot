---
summary: 外部取证联合工作流（github-search + playwright-cli）：自动触发——先读项目 .github/searches/INDEX.md；GitHub 走 Gs-*，其它网页走 pwc；证据读原文；Gs-Dump 四字段落盘；Pwc-Done 收尾。
confidence: observed
detail: 触发条件是任务需要外部事实（找现成方案/参考实现/代码写法、搜报错、看 PR/函数定义、网页搜索/抓取/接口 JSON/DOM 验证/前端验收）。正确做法是按五步：① 读 <cwd>/.github/searches/INDEX.md，命中复用，先看「已失效/别再搜」；② GitHub 资料用 github-search 的 gs_net.ps1（Gs-Search/Gs-Read/Gs-Pages，自动 dot-source pwc.ps1 共用 Chrome 会话），其它网页用 playwright-cli 的 pwc.ps1（search/read/grab/start；批量 Pws-Search/Pws-Read）；③ 摘要只筛 URL，证据读主源原文，关键结论两个独立源或一个官方主源加本机实测，单源标注；0 或前 5 条全无关先通道自检再换维度，两轮零增量就停并落 x-；④ 用 gs_dump.ps1 的 Gs-Dump 落四字段（summary/confidence/detail/evidence，同 fact/_TEMPLATE.md）为 <cwd>/.github/searches/<v|q|x>-<slug>.md，更新 INDEX.md 一行，原始查询串进 _sessions.md，无增量不写，本项目做法归 fact/；⑤ pwc.ps1 done / Pwc-Done 收尾，回答带「查询串 → 结果数 → 条目」和落盘文件链接。试过但不行：① 跳过台账直接搜（重复已失效查询）；② 用 web_fetch/Invoke-WebRequest 抓 GitHub（硬规矩只走 playwright-cli 的 Pwc-*/Gs-*）；③ 全局 code 搜索不带 repo:/org:（随机抽样）；④ 3 个以上英文词裸句搜 repositories（几乎必 0）；⑤ symbol 不配 repo:/path:（等于没搜）。
evidence: ~/.agents/skills/github-search/SKILL.md §0–§8（冷启动/路由/铁律/落盘）；~/.agents/skills/playwright-cli/SKILL.md 动词/搜索/结论落盘；~/.agents/skills/github-search/gs_net.ps1 第 19–21 行（自动 dot-source pwc.ps1，共用会话）；~/.agents/skills/github-search/gs_dump.ps1（四字段 + _sessions + INDEX 三处落盘）
---

# 外部取证联合工作流（github-search + playwright-cli）

自动触发，无需用户点名；任务需要外部事实就加载对应 skill 并走本流程。

| 要什么 | skill / 通道 |
|---|---|
| GitHub 仓库 / issue / PR / code / user / topic / commit / 包 | `github-search` → `Gs-*` |
| 其它网页搜索 / 正文 / 交互 / DOM / 接口 JSON / 前端验收 | `playwright-cli` → `pwc.ps1`（批量 `Pws-*`） |
| 只在项目内能查到答案 | `fact/` + `am`，不走外部检索 |

1. 台账：`read <cwd>/.github/searches/INDEX.md`（不存在=空台账，不建目录）；命中复用并指出条目；先看「已失效 / 别再搜」。
2. 通道：GitHub 只用 `Gs-*`（`gs_net.ps1` 自动 dot-source `pwc.ps1`，与网页通道共用同一 Chrome 会话）；非 GitHub 网页用 `pwc.ps1 search|read|grab|start`；会话最后跑一次 `pwc.ps1 done`（`Pwc-Done`）。命令、参数、选择器、排障细则看各自 SKILL.md。
3. 证据：摘要只筛 URL；结论读主源原文（`Gs-Pages -Extract readme` / `Gs-Read` / `pwc.ps1 read`）；关键结论 ≥2 独立源，或 1 官方主源 + 本机实测（单源要写「单源」）；0 或前 5 条无关 → 通道自检 → 换维度；同一意图两轮零增量 → 停，落 `x-` 并列试过的说法与结果数。
4. 落盘（先写文件再回答）：`Gs-Dump` → `.github/searches/<v|q|x>-<slug>.md`（四字段：summary / confidence / detail / evidence；`v-`=observed，`q-`/`x-`=inferred）+ `INDEX.md` 一行 + `_sessions.md` 查询串；同主题改原文件不新建；无增量不写；本项目做法归 `fact/`。
5. 收尾与回答：`pwc.ps1 done`；回答带 `<查询串> → <resultCount> 条：<owner/repo> ★<stars> <lang> — <desc>` 或 `<owner/repo>/<path>:<line> → 关键行`；落盘给 markdown 链接。

冷启动（新会话照抄）：

```powershell
. "$env:USERPROFILE\.agents\skills\github-search\gs_net.ps1"   # 自动 dot-source pwc.ps1
Gs-Search -Query '<q>|<type>' -Top 5 | ConvertTo-Json -Depth 6 -Compress
Gs-Read   -Query '<q>|<type>' -Top 5 -ReadTop 1 | ConvertTo-Json -Depth 6 -Compress
Gs-Pages  -Url 'https://github.com/<owner>/<repo>' -Extract readme | ConvertTo-Json -Depth 6 -Compress
pwc.ps1 search '<query>' -Engine bing -Top 10 -Rank -Json
pwc.ps1 read '<url>' -Max 60000 -Json
. "$env:USERPROFILE\.agents\skills\github-search\gs_dump.ps1"
Gs-Dump -Slug v-<slug> -Summary "..." -Detail "..." -Evidence "..." -Index "..." -Confidence observed
Pwc-Done
```