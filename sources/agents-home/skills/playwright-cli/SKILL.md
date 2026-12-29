---
name: playwright-cli
description: "自动触发，无需用户点名；任务需要网页搜索/打开/抓取/交互验证时加载。agent 的网页操作入口：pwc.ps1（PATH 薄壳，底层 @playwright/cli 0.1.25）。grab 一条命令取正文/HTML/链接/接口 JSON 并自动收尾；search 出结构化搜索结果（Bing/Baidu，去广告、去重、来源分级）；read 抽主内容；start→eval/click/fill→done 做多步交互；-Json 给机器可读 + exit code；doctor 自检；产物自动保留最近 20 个；同名会话互斥；可复用结论落盘到当前项目 .github/searches（与 github-search 共用）。触发：打开网页、搜索、跑 JS、抓内容、点填表、前端验收、截图、多 agent 并行、web 冷启动。GitHub 仓库/issue/PR/code/函数/报错交 github-search（Gs-*）；两者同一 Chrome 会话、同一台账。"
user-invocable: true
summary: 网页搜索/打开/抓取/交互验证入口：pwc.ps1 封装 playwright-cli
confidence: observed
detail: 加载即用 pwc.ps1（grab/search/read/start/eval/done）；与 github-search 共用 Chrome 会话与台账
evidence: references/*.md 11 篇；pwc.ps1 doctor
---

# pwc（playwright-cli 0.1.25）

入口 `pwc.ps1`（PATH: `~/.local/bin/pwc.ps1`，真身 `%USERPROFILE%\.agents\skills\playwright-cli\pwc.ps1`）。
自检一条：`pwc.ps1 doctor` → 末行 `status: OK`。

## 联合工作流（自动触发，无需用户点名）

唯一流程契约：[../github-search/references/workflow.md](../github-search/references/workflow.md)。GitHub 仓库/issue/PR/code/函数/报错 → `github-search`（`Gs-*`）；其它网页/搜索/抓取/接口 JSON/DOM/前端验收 → 本文件 `Pwc-*` / `Pws-*`。入口一行（新会话冷启动）：`. "$env:USERPROFILE\.agents\skills\research.ps1"`，两者共用同一 Chrome 会话。

## 动词

| verb | 做什么 | 关键参数 |
|---|---|---|
| `grab <url>` | 起会话 → 导航 →（等条件/抓接口）→ 取值 → 收尾 | `-Text` `-Html` `-Links` `-Expr <js>` `-Xhr <pat>` `-XhrTake <n>` `-WaitFor <sel>` `-WaitForJs <expr>` `-WaitMs <ms>` `-Shot [p]` `-Max <n>` `-Keep` |
| `search <q…>` | 引擎搜索 → 结构化候选行（过滤广告、去重、tier/score）；不自动收尾 | `-Engine bing\|baidu` `-Top 10` `-Page 1` `-Rank` `-Json` |
| `read <url…>` | 逐 URL 导航 → 主内容提取（article/main，剥 nav/脚本/广告）+ 标题/日期/canonical；不自动收尾 | `-Max 60000` `-Json` |
| `start [url]` | 建长会话并导航，回 `<title> \| <url> \| session=… mode [组色]` | `-Quiet` |
| `eval '<js>'` | 页面里求值（引号/正则/中文免转义） | — |
| `find <text>` | 页面内搜文本，回匹配节点 | `-Regex` |
| `snap` | 拍快照，回 yml 路径或匹配行 | `-Grep <pat>` |
| `text` / `links [prefix]` / `tabs` / `shot [path]` | 正文落地 / 同域链接 / tab 列表 / 截图 | — |
| `click <ref>` / `fill <ref> <v…>` / `press <key>` | 交互 | — |
| `go <url>` / `newtab [url]` / `ensure` | 导航 / 新 tab / 起会话 | — |
| `status` / `who` | 环境与 root / 本 root 的会话表 | — |
| `groups` / `gc [-Sweep all]` / `reap` | 看 tab 组 / 清灰组 / 清 cdp 僵尸 | — |
| `done` | 收尾：扫灰组 → `detach --close-tabs` → 断会话 | `-Quiet` `-Fast`（跳过扫灰组）`-PurgeProfile` |
| `doctor` | 自检：node/pwsh/cli/扩展版本/token/Chrome/僵尸/产物体积/会话 | — |
| `selftest` | 必中词通道自检：bing + baidu 各一查，rows>0 且非 blocked；完事 Pwc-Done -Fast | — |
| `prune` | 产物保留最近 N 个 | `-Keep <n>`（默认 20） |

全局开关：`-Json`（`{"ok":true,"verb":…,"elapsedMs":…,"value":…}` / `{"ok":false,"error":…}` + exit 1）、
`-Root <dir>`（产物落 `<root>\.playwright-cli\`）、`-Session <name>`、`-Mode extension|cdp`、`-NoAutoGc`。
环境变量：`PWC_TIMEOUT_MS`（单次 CLI 上限，默认 90000）、`PWC_KEEP`（产物保留数）、`PWC_SKILL`（真身路径）、`PWC_SESSION`。

## 取值矩阵（grab）

```powershell
pwc.ps1 grab https://x -Text                       # 正文，-Max 截断（默认 20000）
pwc.ps1 grab https://x -Html
pwc.ps1 grab https://x -Links                      # "绝对URL\ttext"
pwc.ps1 grab https://x -Expr "()=>({n:document.links.length})"   # 任意表达式，返回值原样给
pwc.ps1 grab https://x -WaitFor '#list' -Text      # SPA：先等元素
pwc.ps1 grab https://x -WaitForJs "document.readyState==='complete'"
pwc.ps1 grab https://x -Xhr '/api'                 # 接口 JSON：默认最后 1 条 [{url,ct,body}]，-XhrTake n 取多条
pwc.ps1 grab https://x -Text -Keep                 # 不收尾，接着 click/fill（= start）
```

## 搜索（通用网页；2026-12-25 实测）

`search` 出结构化候选行，`read` 取主内容验证。引擎选择器与实测见 [search-engines](references/search-engines.md)。

| 需求 | 入口 | 命令 |
|---|---|---|
| 英文技术事实 / 选型 / 报错 | bing | `pwc.ps1 search "fire smoke detection YOLO26" -Engine bing -Top 10 -Rank -Json` |
| 中文资料 / 国内实践 | baidu | `pwc.ps1 search "火焰检测 YOLO" -Engine baidu -Top 10 -Rank -Json` |
| GitHub 仓库 / issue / code | 不重造 | 走 `github-search` 的 `Gs-Search` / `Gs-Read` |
| Discourse 类站内（linux.do 等） | 站内搜索接口 | `in:title`、`@user`、`#slug`、`tags:`、`order:likes`、`after:`；读帖 `/t/<id>.json` |
| 任一网页原文 | read | `pwc.ps1 read <url> -Max 60000 -Json` |

长会话内批量（省掉重复冷启动）：

```powershell
. "$env:USERPROFILE\.agents\skills\research.ps1"   # 一次加载 pwc + pws + github-search 台账函数
Pws-SelfTest                                       # 必中词通道自检（bing/baidu）
Pws-Search -Query 'fire smoke detection YOLO26', 'yolo26 fire dataset|baidu' -Top 10 -Rank -Check -Log
Pws-Read -Url @('https://.../a', 'https://.../b') -Max 60000
Pwc-Done
```

`Pws-Search` 新参数：`-Page 1,2`（多页）、`-Check`（结果带 `ledgerHits` 台账查重）、`-Log`（自动写 `_sessions.md`）。返回项公共字段：`channel:'web'`, `ok`, `q`, `engine`, `page`, `status`, `count`, `blocked`, `rows[]`, `error`, `ledgerHits?`。

`search` / `read` 不自动收尾（和 `go`/`eval` 一样留在当前会话）；脚本模式结束时跑一次 `pwc.ps1 done`。

### 查询阶梯

- 1–2 个词起步，英文术语优先；需要精确短语才加引号。`site:` / `filetype:` / `intitle:` / `-排除` 各引擎支持不同，套用前先验。
- 第 3 个词不起作用时换维度：换术语、换引擎、换站点；**别在原串上继续加词**。
- 0 结果先跑必中词自检通道（如 `fire smoke detection`）；`blocked=true` 是反爬页，换引擎，不要当成没资料。
- 前 5 条全无关 = 本次查询作废，换说法；**同一意图连续两轮零增量就停**，落 `x-` 文件并写清试过的说法与结果数。
- 站内结构化搜索（Discourse `/search.json`）优先于在 Bing/Baidu 里搜该站再翻页；GitHub 一律走 `github-search`。

### 质量门禁

1. **摘要只用来筛 URL，证据只读主源原文**（`read`）；引用带 URL、原文摘录、日期。
2. **来源分层**：`official` / `paper`（官方文档、规范、论文） > `repo` > `forum` > `community` > `low`（内容采集站）。`tier` / `score` 只是排序提示，读 top 3 前看一眼域名。
3. **互证**：关键结论 2 个独立来源，或 1 个官方主源 + 本机实测；只有一条来源时在结论里写“单源”。
4. **时效**：优先 12 个月内；文档看版本号，避免拿旧版 API。
5. **反爬**：`status=429/503`、`blocked=true`、`no result container` 都是通道问题，换引擎或退回站内；不当成 0 结果。

## 事实表（confidence 见列；证据可直接复核）

| # | 触发条件 | 动作 | confidence / 证据 |
|---|---|---|---|
| 1 | 想 attach 不建 tab 组 | attach 只用 `--session-color`；零组用配置 `"tabGroup": false` | observed — `attach --no-tab-group` 在新旧扩展（0.6.0/0.7.0）上都 15s 不返回 |
| 2 | 命令卡住不返回 | 等满 `PWC_TIMEOUT_MS` 即被杀并抛错（exit 1），接着 `pwc.ps1 doctor` 看 zombies | observed — `PWC_TIMEOUT_MS=4000` 时 12s 内返回 `timed out after 4000ms` |
| 3 | 两条命令用同一 `-Session` | 第二条在 1.5s 内报 `session … busy`（exit 1）；并行改用不同 `-Session` 或 `-Mode cdp` | observed — 并发测试 2s 内返回 busy |
| 4 | `.playwright-cli/` 变大 | `pwc.ps1 prune`（默认留 20；`-Keep n`）；`snap`/`shot` 每次自动 prune | observed — 30→20 个文件 |
| 5 | 收尾后浏览器里还有组 | `done` 走 `detach --close-tabs`；残留灰组 `pwc.ps1 gc` | observed — 组 id 随 `done` 变化，旧组消失 |
| 6 | 执行 `groups`/`gc` 后当前页变成扩展页 | 已内置修复：ExtEval 结束自动 `tab-select` 回业务 tab | observed — 修复后 `snap` 命中 example.com 内容 |
| 7 | `click` 卡 `waiting for element to be visible, enabled and stable` | 查 `pwc.ps1 eval '()=>[document.visibilityState,document.hasFocus()].join(",")'`；`hidden` 时用 `eval '()=>document.querySelector(…).click()'` | observed — 窗口后台时 stable 永不满足 |
| 8 | 需要 `chrome.tabGroups`/`chrome.tabs` | 走 `groups` / `gc`（内部打开 `chrome-extension://<id>/manage.html` 借扩展上下文） | observed — 业务页上 `chrome` 为 undefined |
| 9 | 表达式含 `>` `<` `\|` `&` | 用 `pwc.ps1 … -Expr '…'`（ps1 直传）；cmd 包装会吞掉表达式 | observed — cmd 版输出为空、exit 0 |
| 10 | PowerShell 5.1 里手写 `eval "…"` 报 `too many arguments` | 用 `-Expr` 或 dot-source 后的 `Pwc-Eval`（base64 载体） | observed |
| 11 | `node playwright-cli.js …` 进程堆积 | `doctor` 的 `zombies` 计数 >0 时按 PID 清掉，再重试 | observed — 僵尸客户端曾让后续命令挂 90s+ |
| 12 | cdp 会话报 `is not open` | 内部已轮询 `/json/version` 就绪后 attach，并重试一次 | observed |
| 13 | 改 `pwc.ps1` | 存 UTF-8 BOM；字面替换用 `.Replace()`；`Win32_Process.CommandLine` 先 `[string]` | observed — `-replace` 的替换串里 `$_` 会展开成整个输入串，曾把文件写坏 |
| 14 | 需要跨命令保留登录态 | `state-save` / `state-load`；会话名不带 cookie | observed |
| 15 | cwd 不是项目根 | 加 `-Root <dir>`；`doctor`/`status` 回显 root 与 workDir | observed |
| 16 | 想知道一次 grab 耗时 | `-Json` 里读 `elapsedMs`；Chrome 常驻时约 8s，首次要拉起 Chrome 再加 8–10s | observed — 3 次连续 `grab -Expr` 均 7.7–8.2s |
| 17 | 灰组会不会越攒越多 | `grab` 内置 `done -Fast`（只 detach 不扫组），正常路径不产生灰组；异常退出留下的灰组由下次 `gc` 或带扫组的 `done` 回收 | observed — 连续 grab 后 `groups` 无 `orphan=yes` |
| 18 | 英文技术搜索 | `https://cn.bing.com/search?q=<enc>&ensearch=1`；同源页内 `fetch` 批量可用；结果 `#b_results li.b_algo`；跳转链 `/ck/a?...&u=a1<base64url>` 需解码 | observed — 单查询 9 条 / fetch 200；`first=11` 第 2 页 14 条；9 条与 DOM 行数一致（2026-12-25） |
| 19 | 中文搜索 | `https://www.baidu.com/s?wd=<enc>&pn=<(page-1)*10>`；结果 `#content_left .result`；真实 URL 在 `li[mu]`；`pn=10` 翻页有效 | observed — `火焰检测 YOLO` 9 条；页内 fetch 18 条（`rn=20`）200（2026-12-25） |
| 20 | 换 DDG html / Google | 本机 `html.duckduckgo.com` 与 `www.google.com` 均 `ERR_CONNECTION_TIMED_OUT`，不预置 | observed — 2026-12-25 探测，`chrome-error://chromewebdata` |
| 21 | `-Links` 要按域名区分来源 | 已输出绝对 URL + `\t` + text；原先只有 pathname，host 丢失 | observed — `Pwc-Links` 改为 `a.href`（2026-12-25） |

## 会话与并行

- 会话名优先级：`-Session` > `PWC_SESSION` > `DSH_SESSION_ID`→`pwc-<hash8>` > cwd 哈希。不同 DSH 会话天然不同名。
- 每个会话：一个 tab 组（标题 = 会话名，颜色按名字哈希固定）、一份 `.target` 记录当前页、一把命名 Mutex 串行化命令。
- `who` 列本 root 的所有会话（含 `lastCmd=Nm-ago` 与 target）。

## 底层 CLI（pwc 未封装时）

`open` `goto` `attach` `detach [--close-tabs]` `close` `type` `click` `dblclick` `drag` `drop` `fill [--submit]`
`hover` `select` `check` `uncheck` `upload` `snapshot [--depth|--boxes|--filename]` `find [--regex]` `eval`
`dialog-accept|dismiss` `resize` `press` `keydown` `keyup` `mousemove` `mousedown` `mouseup` `mousewheel`
`tab-list|new|close|select` `state-save|load` `cookie-*` `localstorage-*` `sessionstorage-*`
`requests` `request <i>` `route` `route-list` `unroute` `set-color-scheme` 等 `set-*/clear-*`
`console` `screenshot [--hires]` `pdf` `run-code` `recording-*` `tracing-*` `video-*` `generate-locator`
`highlight` `show --annotate` `webmcp-list|call` `list [--all]`。
全局：`--json` `--raw` `-s=<session>`。帮助：`playwright-cli --help <command>`。

## 内部函数（dot-source 后）

`Pwc-Start` `Pwc-Grab` `Pwc-Eval` `Pwc-JsFile` `Pwc-Snap` `Pwc-Find` `Pwc-Text` `Pwc-Links` `Pwc-Click`
`Pwc-Fill` `Pwc-Press` `Pwc-Shot` `Pwc-Tabs` `Pwc-Go` `Pwc-NewTab` `Pwc-Status` `Pwc-Who` `Pwc-Groups`
`Pwc-Gc` `Pwc-Reap` `Pwc-Done` `Pwc-Doctor` `Pwc-Prune` `Pwc-WaitFor` `Pwc-XhrHook` `Pwc-XhrResult`。

搜索层在 `pws.ps1`（经 `pwc.ps1 search|read|selftest` 自动加载，或 dot-source 后直用）：
`Pws-Search` `Pws-Read` `Pws-SelfTest` `Format-PwsResults`；辅助 `Get-PwsTier` `Get-PwsScore` `Add-PwsRanking` `ConvertFrom-PwsDate`。

连跑多步省启动开销：

```powershell
. "%USERPROFILE%\.agents\skills\playwright-cli\pwc.ps1"
Pwc-Start 'https://x' | Out-Null; Pwc-Eval '()=>document.title'; Pwc-Done
```

## 结论落盘（收尾必做；与 github-search 共用 `.github/searches`）

一次 pwc 会话得出**可复用的外部事实**就落盘：站点行为、DOM/选择器、接口路径与响应形状、登录/反爬特征、等待条件、某条路径试过不行。只印证已有结论、没有增量的不写；本项目自己的做法归 `fact/`。

| 项 | 值 |
|---|---|
| 目录 | `<cwd>/.github/searches/`（当前项目，不是技能目录；不存在就 `New-Item -ItemType Directory -Force`） |
| 一条结论一个文件 | `<x\|q\|v>-<英文slug>.md`，四字段：`summary` / `confidence`（`v-`→observed，`q-`/`x-`→inferred）/ `detail`（触发条件 → URL/来源 → 现象/根因 → 正确做法或可用选择器 → 试过但不行）/ `evidence`（URL → 原文/接口/结果；可复跑命令） |
| 索引 | `INDEX.md` 共享（与 github-search 同一份）：一行一条 `文件 \| 一句话结论`；写前先读，同主题就在原文件修订并更新该行，不重复建 |
| 会话记录 | `_sessions.md` 四列 `查询串 \| type \| 结果数 \| slug`（日期节倒序；`Pws-Search -Log` / `Gs-Search -Log` / `Gs-Dump -Queries` 自动写，不手写）；普通页面操作不写，原始产物留 `.playwright-cli/` |
| 目录说明 | `README.md` 由 `Gs-Dump` 首次自动建 |
| 编码 | UTF-8 无 BOM |

一条命令落盘（复用 github-search 的 `Gs-Dump`，同目录、同四字段；dot-source `research.ps1` 或 `gs_dump.ps1`）：

```powershell
Gs-Dump -Slug v-<英文slug> `
        -Summary "一句话结论（哪个站点/页面、什么现象、怎么办）" `
        -Detail "触发条件是……。来源是……。现象/根因是……。正确做法是……。试过但不行：① …；② …" `
        -Evidence "https://… → 原文关键句/接口/选择器；pwc.ps1 grab … → 结果" `
        -Index "一句话摘要（INDEX 表用）" `
        -Queries @('查询串|bing|结果数') -Close
Gs-Dump -Slug v-<英文slug> ... -Update        # 同主题修订：覆盖结论 + 更新 INDEX 行
Gs-Dump -Slug - -DeadEnd @('说法') -DeadEndReason '为什么'   # INDEX 的「已失效」表
Test-GsLedger -Json                            # 台账一致性检查；Repair-GsIndex 补缺行
```

- 参数里不要带撇号：pwsh 会在参数边界截断。
- 已存在同主题默认跳过（防覆盖）；修订用 `-Update`。`_sessions.md` 只记有查询串+结果数的，四列含 slug；普通页面操作不写，原始产物留 `.playwright-cli/`。
- `-Close` 落盘后顺带 `Pwc-Done -Fast`；不传就在末尾跑一次 `Pwc-Done`。
- 落盘完在回答里给文件 markdown 链接，不贴全文。

## 参考

[playwright-tests](references/playwright-tests.md) · [request-mocking](references/request-mocking.md) ·
[running-code](references/running-code.md) · [session-management](references/session-management.md) ·
[storage-state](references/storage-state.md) · [test-generation](references/test-generation.md) ·
[tracing](references/tracing.md) · [video-recording](references/video-recording.md) ·
[pr-attachments](references/pr-attachments.md) · [element-attributes](references/element-attributes.md) ·
[search-engines](references/search-engines.md)（Bing/Baidu 实测选择器、URL 模板、反爬与返回形状）

## 排查顺序

`doctor` → `status` → `eval '()=>location.href'` → `find`/`snap -Grep` → `playwright-cli console`/`requests` → `done`（cdp 有僵尸再 `reap`）。
