---
summary: 外部取证联合工作流（github-search + playwright-cli）：冷启动一行 dot-source research.ps1；查重 → 通道 → 读原文 → Gs-Dump → 收尾；台账校验与补全都有函数。
confidence: observed
detail: 触发条件：需要外部事实（GitHub 仓库/issue/PR/code/函数/报错，或其它网页搜索/抓取/交互/接口 JSON/DOM 验证/前端验收）。正确做法：dot-source `~/.agents/skills/research.ps1` 加载全部函数 → 查重（`Gs-Search -Check` / `Pws-Search -Check` 或 `Get-GsLedgerMatch`，先看 INDEX 的「## 已失效 / 别再搜」）→ 选通道（GitHub 走 Gs-*；其它网页走 Pwc-*/Pws-*，同一 Chrome 会话）→ 读主源原文验证（摘要只筛 URL；关键结论 ≥2 独立源或 1 官方主源 + 本机实测，单源要标注）→ `Gs-Dump` 写四字段并自动写 INDEX 与 `_sessions`（同主题 `-Update`；`-Queries`；`-Close` 收尾；零结果 `-DeadEnd`）→ `Test-GsLedger -Json`（必要时 `Repair-GsIndex`）→ `Pwc-Done`。试过但不行：跳过台账直接搜；用 web_fetch/Invoke-WebRequest 抓 GitHub；全局 code 搜索不带 repo:/org:；3 个以上英文词裸句搜 repositories；symbol 不配 repo:/path:；Pws-Read 静态页走页面内 fetch 提速（跨域 CORS 拦死，只能逐 URL 导航）；通道报错时硬当 0 结果。
evidence: ~/.agents/skills/research.ps1；github-search/gs_net.ps1 + github-search/gs_dump.ps1；playwright-cli/pwc.ps1 + playwright-cli/pws.ps1；Test-GsLedger 实测 ok=true（83 结论文件 / 83 索引行 / 已失效节在）
---

# 外部取证联合工作流

唯一流程契约（两个 SKILL.md 只留路由指针）。

## 入口（新会话第一行）

```powershell
. "$env:USERPROFILE\.agents\skills\research.ps1"
```

加载后可用：`Gs-Search` `Gs-Read` `Gs-Pages` `Gs-SelfTest` · `Pws-Search` `Pws-Read` `Pws-SelfTest` · `Pwc-*`（pwc.ps1 由 gs_net.ps1 自动加载）· 台账 `Gs-Dump` `Get-GsLedgerMatch` `Add-GsSessionRows` `Test-GsLedger` `Repair-GsIndex`。

## 五步

1. 查重（读台账）：
   `Gs-Search -Query ... -Check` / `Pws-Search -Query ... -Check` 会填 `ledgerHits`；单独查用 `Get-GsLedgerMatch -Query 'q1','q2'`。先看 `INDEX.md` 的「## 已失效 / 别再搜」。命中直接复用结论并指出文件；`Test-GsLedger -Json` 的 `ok=false` 先 `Repair-GsIndex`。
2. 通道：
   - GitHub → `Gs-Search` / `Gs-Read` / `Gs-Pages`（`Gs-Search -Log` 自动写 `_sessions.md`；`-Page 1,2` 批量多页）
   - 其它网页 → `Pws-Search` / `Pws-Read` / `Pwc-Grab` / `Pwc-*`（`Pws-Search -Log` 同）
   - 两个通道共用同一 Chrome 会话（`research.ps1` 只 dot-source 一次，别另开 `-Session`）
3. 读主源原文：`Gs-Read` / `Gs-Pages -Extract readme|text` / `Pws-Read`；摘要只筛 URL。关键结论 ≥2 独立源，或 1 官方主源 + 本机实测；单源标注「单源」。
4. 落盘（先写文件再回答；四字段同 fact/_TEMPLATE.md）：
   ```powershell
   Gs-Dump -Slug v-<slug> -Summary "…" -Detail "触发…根因/来源…做法…试过但不行…" `
           -Evidence "url → 原文关键句；命令 → 结果" -Index "一句话" `
           -Queries @('<q>|<type>|<n>') -Close
   # 已存在（同主题修订）：原参数 + -Update；零结果：-Slug - -DeadEnd @('<查询>') -DeadEndReason '<原因>'
   ```
   脚本自动：四字段写 `<slug>.md`（YAML 引号标量，不改原文）；`confidence` 缺省按前缀（`v-`→observed，其余→inferred）；INDEX 增行/更新行；`_sessions.md` 四列（查询串|type|结果数|slug）去重追加；首次建 `README.md`；`-Close` 调 `Pwc-Done -Fast`。
5. 收尾与回答：`Pwc-Done`（或 `Gs-Dump -Close`）；回答带 `<查询串> → <resultCount> 条：<owner/repo> ★stars lang — desc>` / `<path:line> → 关键行`，落盘给 markdown 链接。

## 输出契约（两通道公共字段）

- `Gs-Search` 结果项：`{channel:'github', ok, q, type, page, status, resultCount, pageCount, count, rows[], warn?, error?, needsLogin?, ledgerHits?}`
- `Gs-Pages` 结果项：`{channel:'github', ok, url, status, bytes, title, text|html|links, hint?, error?}`
- `Pws-Search` 结果项：`{channel:'web', ok, q, engine, page, status, count, blocked, rows[], error?, ledgerHits?}`
- `Gs-Read` 顶层：`{ok, channel:'github', op:'read', count, readCount, results[], docs[]}`
- `warn` 非空 = `resultCount>0` 但 `rows` 空（选择器漂移）。`ok=false` 看 `error`/`blocked`/`needsLogin`。
- `truncated=true` = 内容到了 `-Max` 上限（`Gs-Pages -Extract readme` 默认 20000 会截掉长 README 的中后段，如 Language Support 节）→ 用更大的 `-Max`（如 150000）重跑或换窄页。
- 异步渲染页（`releases` 之类）`-Extract text` 前段会是空行：用 `/releases/latest` 的页面 title、`-Extract links` 或 `Pwc-Eval` 读 DOM。
- `-Check` 先用原串匹配；未中时 `Get-GsLedgerMatch` 会自动退到去限定词后的词串/首个实词（`x in:name` → `x`），`ledgerHits` 元素带 `match` 字段说明用哪个串命中。

## 失败与自检

- 通道自检：`Gs-SelfTest`、`Pws-SelfTest`（必中词，rows>0 且非 blocked）；`pwc.ps1 doctor` 查环境。
- 0 结果或前 5 条全无关 → 各自 SKILL 的阶梯（缩词 → 换英文术语 → repo: → 换维度/换类型）；同一意图两轮零增量停，落 `x-` 并写清试过的说法与结果数；`Gs-Dump -DeadEnd` 记进失效表。
- 选择器/选择器失效、反爬、登录墙细节：github-search `references/x-failures.md`、playwright-cli `references/search-engines.md`。
- 台账维护：
  - `Test-GsLedger -Json` → `ok`、`missingInIndex[]`、`fieldIssues[]`、`deadEndSection`、`prefixConfidenceMismatch`（历史提示，不作失败）。
  - `Repair-GsIndex` → 补缺的 INDEX 行（摘要取 frontmatter summary）+ 确保「## 已失效 / 别再搜」存在。
  - 目录默认：从 cwd 向上找最近的 `.github\searches` 或 `.git` 根（子目录里跑也落在项目根）；找不到退回 `<cwd>/.github/searches`。显式传 `-Dir` 优先（Gs-Search / Pws-Search / Gs-Dump / Get-GsLedgerMatch / Test-GsLedger / Repair-GsIndex 都认）。
