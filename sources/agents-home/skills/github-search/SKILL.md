---
name: github-search
description: "自动触发，无需用户点名：只要需要外部事实（上 GitHub 看看、找开源方案、参考实现、代码写法、这个功能别人怎么做的、找某个函数/类在哪定义、搜某个报错有没有人踩过、看某个 PR 怎么改的、找某人的仓库、搜 gist/包/topic）就加载本技能。加载即执行：定层 → 拼 URL → 抓数 → 落盘。参数全集覆盖官方 21 页，references 按「可信度前缀 + 加载时机」分层；结论落盘当前项目 .github/searches/。非 GitHub 网页/DOM/接口验证交 playwright-cli（同一 Chrome 会话、同一台账）。"
summary: GitHub 找方案：仓库/issue/PR/code 检索 + 读原文 + 台账落盘；需要外部事实时自动加载
confidence: observed
detail: 加载即搜：定层 → 拼查询 → Gs-Search → Gs-Pages/Gs-Read → Gs-Dump 落盘 .github/searches/
evidence: references/workflow.md 等 7 篇；Gs-Search / Gs-Pages 命令 → 结果数
---

# GitHub 找方案

契约：加载 = **开始搜**，不是介绍 GitHub。一口气走完：定层 → 拼查询 → 抓数 → 落盘。回答只给事实：查询串 → 结果数 → 条目（repo / issue #N / PR #N / path:line）；参数表、选择器、耗时、拼法过程只在被追问时从 `references/` 取。

## 联合工作流（自动触发，无需用户点名）

唯一流程契约：[references/workflow.md](references/workflow.md)（台账 → 通道 → 读原文 → 落盘 → 收尾）。本文件只写 GitHub 通道参数与铁律。
入口一行（新会话冷启动）：`. "$env:USERPROFILE\.agents\skills\research.ps1"` → 同时有 Gs-* / Pwc-* / Pws-* / 台账函数。

## 0. 冷启动（`<…>` 换成这次的查询）

```powershell
. "$env:USERPROFILE\.agents\skills\research.ps1"   # 加载全部；不先开 Chrome、不先 Pwc-Go
Gs-SelfTest                                        # 可选：必中词通道自检
Gs-Search -Query '<q1>|<type1>','<q2>|<type2>' -Top 5 -Check -Log | ConvertTo-Json -Depth 6 -Compress
Gs-Read   -Query '<q>|<type>' -Top 5 -ReadTop 1 | ConvertTo-Json -Depth 6 -Compress       # 搜 + 读前几名 README
Gs-Pages  -Url 'https://github.com/<owner>/<repo>' -Extract readme | ConvertTo-Json -Depth 6 -Compress   # 直接读页面
Gs-Dump -Slug v-<slug> -Summary .. -Detail .. -Evidence .. -Index .. -Queries @('<q>|<type>|<n>') -Close
```

函数签名（默认值在方括号里）：

```text
Gs-Search -Query <string[]> [-Type repositories] [-Page 1] [-Top 10] [-Concurrency 2] [-Retries 2] [-BackoffMs 900] [-Check] [-Log] [-Fresh] [-Slug <string>]
  -> 数组；每项 {channel:'github',ok,q,type,page,status,resultCount,pageCount,count,loggedIn,rows[],warn?,error?,needsLogin?,ledgerHits?}
Gs-Read   -Query <string[]> [-Type repositories] [-Page 1] [-Top 5] [-ReadTop 1] [-Concurrency 2] [-ReadConcurrency 4] [-ReadMax 4000]
  -> 单对象 {ok,channel,op:'read',count,readCount,results[],docs[]}；docs 每项 {repo,url,status,bytes,title,text,hint,error?}
Gs-Pages  -Url <string[]> [-Extract readme|text|html|links|title] [-Concurrency 4] [-Retries 1] [-BackoffMs 700] [-Max 20000]
  -> 数组；每项 {channel,ok,url,status,bytes,textLength,title,text|html|links,hint,error?}（-Retries 对 429/5xx/连接失败生效；bytes 是整页 HTML 长度，textLength 是抽取文本长度）
Gs-SelfTest -> {ok,status,resultCount,rows,error,warn}
```

- 三个函数都在 `gs_net.ps1` 里；dot-source `research.ps1` 或 `gs_net.ps1` 都会加载 `pwc.ps1`。`-Query` 每项 `<q>` 或 `<q>|<type>`；分页 `-Page N`，多页 `-Page 1,2`；`-Check` 附 `ledgerHits`（台账查重，text 截断 120 字符）；`-Log` 自动写 `_sessions.md`（`-Slug` 填 slug 列）；`-Fresh` 跳过进程内缓存。
- 返回形状：`Gs-Search`/`Gs-Pages` 是数组、`Gs-Read` 是单个对象。显示用 `Format-GsRows` 或自行投影（`q, resultCount, rows.name/stars/desc`）；直接把整棵对象树 `| ConvertTo-Json -Depth 6` 会把 rows+ledgerHits 全吐出来，命令行会截断。`resultCount>0` 但 `rows` 空会带 `warn`（选择器漂移）；`error` 非空先看 `status`/`needsLogin`。
- 搜索 `-Concurrency 2`（登录态可试 3–4，第 4 个起 429/504）；页面 4–6；并发只发生在一次 eval 的 Promise.all 里，不要为此开多个 `-Session`（每台 Chrome 冷启动 8–10 s）。
- 每次 `Pwc-Eval` 固定 ≈2.2 s，所以把整轮查询压进一次调用比再省请求更值钱。搜索页 6 个查询一次 eval 实测 12.4 s（≈2.1 s/查询）。
- 新会话首次 `Gs-Search` 实测 32.3 s（含 Chrome 起，页内 worker 0.56 s）；热后 ≈2 s/查询。超时给 ≥60 s；>10 s 无返回按 `references/x-failures.md` §4 查，不要拿"慢"当免检。

## 1. 顺序（每步一次）

| 步 | 动作 |
|---|---|
| 0 台账 | 查重：`Gs-Search -Check` / `Pws-Search -Check` 或 `Get-GsLedgerMatch -Query ...`（或读 `<cwd>/.github/searches/INDEX.md`）；命中 → 复用结论并指出是哪条；「## 已失效 / 别再搜」先看；`Test-GsLedger -Json` 看台账是否齐 |
| 1 通道 | 抓 GitHub 只用 playwright-cli（`Pwc-*` / `Gs-*`）；不用 `web_fetch` / `Invoke-WebRequest`（BRIEF 硬规矩 D-20261127）；不调 `api.github.com`；不直接导航 `raw.githubusercontent.com`（180 s 挂死） |
| 2 定层 | A 找轮子/有没有人做过 · B 报错/这个坑 · C 某 PR/某函数怎么改的 · D 仓库内搜代码 → §3 路由 |
| 3 抓数 | ≥1 个查询或 ≥1 个页面 → 直接 Gs-*；要交互 / 要 DOM 验证 / Gs-* 出错才走 §2 的 Pwc 序列 |
| 4 落盘 | §8：`Gs-Dump` 写四字段（已存在同主题用 `-Update`；默认 confidence 按前缀：v-→observed，其余 inferred）；先写文件再回答，没落盘 = 没搜完 |
| 5 收尾 | `Gs-Dump -Close` 或 `Pwc-Done` |

## 2. 通道与参数（机器读）

| 项 | 值 |
|---|---|
| 搜索 URL | `https://github.com/search?q=<urlencode>&type=<类型>`，直接拼（与表单等价，同条件同结果数），翻页 `&p=N` |
| gist | `https://gist.github.com/search?q=`；本机 443 不通（E48）：先 `Test-NetConnection gist.github.com -Port 443`，False → 放弃 gist，改走 `type=code` / `type=repositories` |
| `type` 合法值 | repositories（默认，拼错静默回落）、issues（含 PR）、pullrequests、users、commits、discussions、topics、code（要 `repo:`/`org:`）、packages、wikis、registrypackages、marketplace（marketplace 结果区加载失败 → 用 `github.com/marketplace?query=`）。`Gs-Search` 的 `-Type` 与 `<q>\|<type>` 后缀认这组里的 12 个；packages / wikis / marketplace 行在 worker 里只有 `raw`（JSON 前 240 字符） |
| 计数 | `Gs-Search` 的 `resultCount`（页面等价物只有 `h2.sr-only`：`N results` / `N files`）；`body.innerText` 会拿到侧栏 Code 分区 → 假 0 |
| 结果行 | `Gs-Search` 的 `rows[]` 字段随 type 变：repositories → name/stars/lang/desc/topics/archived；issues·pullrequests → `owner/repo#N`/title/state/comments/author；users → login/title/bio/followers/repos；topics → name/title/stars/desc；commits → `owner/repo@sha8`/title/author/created |
| README / 正文 | `Gs-Read`（搜+读）或 `Gs-Pages -Extract readme`（DOMParser 解 `article.markdown-body`，不开 tab）；要原文/整文件 → blob 页取 `a[href*="/raw/"]` 页内 fetch（配方 `references/v-exec.md` §6），不加 `?raw=true` |
| issue / PR | `.markdown-body` + `[...new Set()]` 去重（每条评论在 DOM 里两份；`.comment-body` 已失效） |
| repo 页星数 | `[...document.querySelectorAll('button')].find(b => /^Star/i.test(b.innerText.trim())).innerText`（`#repo-stars-counter-star` 与 `a[href*="/stargazers"]` 在 repo 页都返回 null） |
| repo 页主语言 | `a[href*="/search?l="]` 的 innerText（`Python 99%`）；语言条空 ≠ 不是该语言 |
| 浏览器不可用 | `pwc.ps1 doctor` 看扩展 / token / 僵尸进程；仍不行 → `pwc.ps1 -Mode cdp` 起独立 Chrome |
| Pwc 序列（仅兜底） | `. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"` → `Pwc-Go '<url>'` → `Pwc-Eval '<单引号 JS>'` → `Pwc-Done`。`Pwc-Eval` 返回 CLI `--raw` 文本（JS 返回的 JSON 会被转义成字符串字面量）：取对象先 `ConvertFrom-PwcValue`（去外层引号）再 `ConvertFrom-Json`；`Pwc-Go` 只接 URL，没有 `-TimeoutSec`；代码搜索的 DOM 计数/结果行选择器见 `references/v-exec.md` §3 |
| 编码 | 本技能所有 `.md` 是 UTF-8 无 BOM；PowerShell 读用 `Get-Content -Encoding UTF8`（PS 5.1 默认 ANSI 会乱码） |

## 3. 路由（问题 → 第一枪 → 下一枪 → 深挖）

| 要什么 | 第一枪 | 下一枪 | 深挖 |
|---|---|---|---|
| 有没有人做过 / 找轮子 | `type=repositories` + `in:name` 或 `stars:>N sort:stars` | `language:<lang> sort:stars`（语义反向密集的领域必用）、`topic:` | `v-routing` §2/§5 |
| 他的思路 / 架构 | 进仓库读 README | `repo:o/n path:docs/`、`path:examples/` | `v-routing` §6 |
| 这个报错 / 这个坑 | `type=issues` + `"报错原文"`（切开类型只靠 `type=`，`is:issue` 是空操作，E49） | `repo:o/n type=issues 关键词 sort:comments`（不改结果数，把有讨论的长贴顶上来） | `v-routing` §5 |
| 某个 PR 怎么改的 | `repo:o/n is:pr is:merged 关键词` | `type=pullrequests` 全局（先收窄 org） | `q-params` §2 |
| 函数/类在哪定义 | `symbol:X language:Y repo:o/n` | `path:*/x.go` → blob 页读 | `v-code-search` |
| 代码怎么写 | `repo:o/n path:examples/` | `repo:o/n path:*_test.go` | `v-code-search` |
| 某人 / 某组织 | `type=users`：`in:login` / `type:org` | 进其仓库列表 | `q-params` §7 |
| 零碎脚本 / 配置 | 先探 443：`Test-NetConnection gist.github.com -Port 443`（本机不通就跳过） | 通：`gist.github.com/search?q=user:NAME 关键词`；不通：`type=code` + `language:yaml` | `q-params` §11 |
| 某参数怎么写 | 查表 | — | `q-params`（唯一权威） |
| 结果 0，或结果非 0 但前 5 条全无关 | 走 §5 阶梯，**别在原串上加词** | — | `x-failures` §5、`v-routing` §4 |

## 4. 铁律

1. **`code` 必须带 `repo:`/`org:`** —— 全局 code 搜索 = 随机抽样（实测 98.3k files 前三条全无关），上限 100 条。
2. **`symbol:` 不配 `repo:`/`path:` 等于没搜**（243k 条）；按扩展名筛写 `path:*.go`，不要 `extension:`/`filename:`（网页静默失效）。
3. **查询从 1–2 个词起步，第 3 个词交给 `in:readme`** —— 裸词只搜 name+description+topics（659k vs `in:readme` 5.8M）；3 个以上英文词的长句搜 `type=repositories` 几乎必然 0。**但同义词反义成对的领域**（excel↔pdf、encode↔decode）用 `in:readme` 会召回到头部全是 awesome 索引仓 → 改用 `language:<lang> sort:stars` + 厂商名 `in:name`。
4. **默认按相关度排，不是 star；fork 默认排除。** 要 star 序写 `sort:stars`（文档没列，实测有效）；要 fork 写 `fork:true`。
5. **`sort:stars` 写在 `q` 里才生效**，`sort=stars` 作为 URL 参数被静默忽略。
6. **`type` 只在 §2 取值里挑** —— 拼错不报错，静默回落 `repositories`，标题照样写 "Repository search results"；拿同词不带 `type` 的裸查询比计数，数字相同即已回落。
7. **"查不到" ≠ "不存在"** —— 报 0 前先跑 §5 的第 0–1 档，并在回答里写明试过哪几种说法与结果数。code 搜索另有 100 条 / 5 页硬上限：`p=6` 返回 `Your search did not match any code` 而 `h2.sr-only` 照报 `250k files`（`v-code-search` §3）。
8. **抓源码走 playwright-cli**，配方见 `v-exec` §6。

## 5. 结果异常阶梯（照顺序，别跳）

```text
0 通道自检   搜一个必然有结果的词：frida ≈ 37k、android ≈ 2.2M。连它也 0 ＝ 页面没加载/选择器坏了，不是"没有"
1 缩词       3 词以上的长句拆成 1–2 个词
2 换英文术语 → 3 repo: 补全 owner/name → 4 去掉失效参数 → 5 检查环境限定符(is:internal / environment:)
→ 6 放宽到 in:readme → 7 仍 0 才判"没人做过"（并列出试过的说法）
```

结果非 0 但前 5 条全无关（独立分支，别和 0 结果混）：

```text
8 换维度     立刻改 in:name 或 topic:，不要在原串上继续加词
9 换类型     语义可能是 issue/PR 而不是 repo（运行时行为、报错现象 → type=issues）
10 两轮即停   两轮仍无关就记 x- 文件，detail 里写清试过的说法与各自结果数，别再换词
```

细则与反例：`references/x-failures.md` §5。

## 6. references（前缀 = 可信度；按触发加载，禁止预读）

所有 `v-routing` / `v-exec` / `v-code-search` / `x-failures` / `q-params` / `evidence` 简写均指 `references/<同名>.md`（技能 base directory 由加载时的 skill_resources 给出）；正文点名具体节的属于执行必需，可直接跳读那一节。

| 文件 | 前缀 / 可信度 | 什么时候读 |
|---|---|---|
| `v-routing.md` 13K | `v-` 可行，实测 | 不确定搜哪层 / 0 结果要换词 / 前 5 条全无关 / 中文搜不出东西 / 进了仓库不知看哪 |
| `v-exec.md` 8.6K | `v-` 可行 | 写或修抓取脚本 / 计数为 0 / 要读文件或 gist / 要批量跑 |
| `v-code-search.md` 4.5K | `v-` 可行 | 进 D 层（仓库内搜代码） |
| `x-failures.md` 8.4K | `x-` 封路，实测不通 | 0 结果 / 结果不相关 / 标题与 type 不符 / 怀疑没人做过 |
| `q-params.md` 31K | `q-` 未亲测，文档基线 | 确认某参数是否存在、拼法、取值；先 `read` 第 12–31 行分区索引，只跳读需要的节 |
| `evidence.md` 9K | 台账，可重跑复核 | 怀疑数字过时 / 要复核 |

冲突优先级：`x-/v-`（实测） > `q-`（文档） > 直觉。

## 7. 输出规范

- 每条结论带证据形态：**查询串 → 结果数 → 具体条目**（repo / `issue #N` / `path:line`）。
- 回答形，每行一条结论：
  `<查询串> → <resultCount> 条：<owner/repo> ★<stars> <lang> — <desc>`
  `<owner/repo>/<path>:<line> → <原文关键行>`
- 命中是文档写的、没实测过的参数，标注"文档写法，未实测"。
- 判"没人做过"必须列出试过的 2–3 种说法与各自结果数，不给裸结论。

## 8. 台账落盘（收尾必做）

| 项 | 值 |
|---|---|
| 目录 | `<cwd>/.github/searches/`（当前项目，不是技能目录；不存在就 `New-Item -ItemType Directory -Force`）；与 playwright-cli 的页面结论共用同一目录 |
| 一条结论一个文件 | `<cwd>/.github/searches/<x|q|v>-<英文slug>.md`，四字段（同 `fact/` 约定）：`summary` / `confidence`（`v-`→observed，`q-`/`x-`→inferred）/ `detail`（触发条件 → 来源 → 正确做法 → 试过但不行）/ `evidence`（`$ URL → 结果数；$ blob …`） |
| 原始查询串 | `<cwd>/.github/searches/_sessions.md`，按日期分节，只存「查询串 → 结果数」；日期节倒序（最新在最上面）；手写同日追加用 `edit`，不要 `write` 全量重写；走 `Gs-Dump` 由脚本合并 |
| 索引 | `<cwd>/.github/searches/INDEX.md`，一行一条：`文件 \| 一句话结论`，末尾「已失效 / 别再搜」表（按类归并：长句陷阱 / 猜仓库名 / `in:readme` 跑偏 / 领域不匹配） |
| 目录说明 | `<cwd>/.github/searches/README.md`，首次落盘时手工创建：写清与 `fact/` 的分工、前缀语义，并注明 github-search 与 playwright-cli 共用本目录 |
| 编码 | UTF-8 无 BOM |

一条命令落盘三处（推荐）：

```powershell
. "$env:USERPROFILE\.agents\skills\research.ps1"   # 或 gs_dump.ps1
Gs-Dump -Slug q-pvz2-inapp-http-server-libs `
        -Summary "一句话结论（哪里、什么现象、怎么办）" `
        -Detail "触发条件是……。来源是……。正确做法是……。试过但不行：① …；② …" `
        -Evidence "https://github.com/search?q=…&type=… → 结果数；blob/main/x.cpp → 关键行" `
        -Index "一句话摘要（INDEX 表用）" `
        -Queries @('nanohttpd in:name|repositories|121','android fake server|repositories|38') -Close
Gs-Dump -Slug q-pvz2-inapp-http-server-libs -Summary .. -Detail .. -Evidence .. -Update   # 同主题修订：覆盖文件 + 更新 INDEX 行
Gs-Dump -Slug - -DeadEnd @('查询串或说法') -DeadEndReason '为什么失效'                    # 写进 INDEX 的「## 已失效 / 别再搜」表
Test-GsLedger -Json                               # 台账一致性：ok / missingInIndex / fieldIssues / deadEndSection
Repair-GsIndex                                    # 补 INDEX 缺失行（摘要取 summary）+ 确保已失效节存在
Get-GsLedgerMatch -Query 'query 串'               # 落盘前查重（search -Check 已自动做）
```
- 写盘有锁（命名 Mutex）+ 原子替换；四字段按 YAML 双引号标量输出（不改写原文）。已存在默认跳过，`-Update` 覆盖并更新 INDEX 行；同日 `_sessions` 按 `查询串|type|结果数` 去重、自动加 slug 列；`README.md` 与「已失效 / 别再搜」节由脚本自动建/写（`-DeadEnd`）。`-Confidence` 缺省：`v-`→observed，其余→inferred。`-Close` 收尾调 `Pwc-Done -Fast`。
- 同目录也收 playwright-cli 的页面/站点结论（同一套四字段与 INDEX）；写前按 slug/主题查重，不覆盖其他来源的条目。
- `-Summary` / `-Detail` / `-Evidence` 里**禁止撇号**（`app's`、`user's`）：pwsh 会在参数边界截断、`$Dir` 被污染成后半句。改写成无撇号措辞。
- 前缀不写进文件：`v-` 本机跑通 / `q-` 外部材料读到、本机未复现 / `x-` 换词穷尽仍 0 结果。`confidence` 默认 `inferred`，本机实跑记 `-Confidence observed`。
- 只记**外部事实**：谁做过、在哪、原文长什么样，以及 playwright-cli 验证到的站点/选择器/接口行为。本项目的做法归 `fact/`；搜索支撑了某条 `fact/` 时写一句 `→ fact/x-*.md`，不复述内容。一次搜索产出多个互不依赖的结论就拆多个文件；只印证已有结论、没有增量的不写。
- 全 0 也落盘：`x-` 文件，`detail` 列试过的所有说法与结果数，INDEX 的「已失效」表加一行。
- 落盘完在回答里给文件路径（markdown 链接），不贴全文。