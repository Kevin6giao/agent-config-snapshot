---
name: playwright-cli
description: "agent 的网页操作入口：pwc.ps1（PATH 薄壳，底层 @playwright/cli 0.1.25）。grab 一条命令取正文/HTML/链接/接口 JSON 并自动收尾；start→eval/click/fill→done 做多步交互；-Json 给机器可读 + exit code；doctor 自检；产物自动保留最近 20 个；同名会话互斥；可复用结论落盘到当前项目 .github/searches（与 github-search 共用）。触发：打开网页、跑 JS、抓内容、点填表、前端验收、截图、多 agent 并行、web 冷启动。"
user-invocable: true
---

# pwc（playwright-cli 0.1.25）

入口 `pwc.ps1`（PATH: `~/.local/bin/pwc.ps1`，真身 `%USERPROFILE%\.agents\skills\playwright-cli\pwc.ps1`）。
自检一条：`pwc.ps1 doctor` → 末行 `status: OK`。

## 动词

| verb | 做什么 | 关键参数 |
|---|---|---|
| `grab <url>` | 起会话 → 导航 →（等条件/抓接口）→ 取值 → 收尾 | `-Text` `-Html` `-Links` `-Expr <js>` `-Xhr <pat>` `-XhrTake <n>` `-WaitFor <sel>` `-WaitForJs <expr>` `-WaitMs <ms>` `-Shot [p]` `-Max <n>` `-Keep` |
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
| `prune` | 产物保留最近 N 个 | `-Keep <n>`（默认 20） |

全局开关：`-Json`（`{"ok":true,"verb":…,"elapsedMs":…,"value":…}` / `{"ok":false,"error":…}` + exit 1）、
`-Root <dir>`（产物落 `<root>\.playwright-cli\`）、`-Session <name>`、`-Mode extension|cdp`、`-NoAutoGc`。
环境变量：`PWC_TIMEOUT_MS`（单次 CLI 上限，默认 90000）、`PWC_KEEP`（产物保留数）、`PWC_SKILL`（真身路径）、`PWC_SESSION`。

## 取值矩阵（grab）

```powershell
pwc.ps1 grab https://x -Text                       # 正文，-Max 截断（默认 20000）
pwc.ps1 grab https://x -Html
pwc.ps1 grab https://x -Links                      # "path\ttext"
pwc.ps1 grab https://x -Expr "()=>({n:document.links.length})"   # 任意表达式，返回值原样给
pwc.ps1 grab https://x -WaitFor '#list' -Text      # SPA：先等元素
pwc.ps1 grab https://x -WaitForJs "document.readyState==='complete'"
pwc.ps1 grab https://x -Xhr '/api'                 # 接口 JSON：默认最后 1 条 [{url,ct,body}]，-XhrTake n 取多条
pwc.ps1 grab https://x -Text -Keep                 # 不收尾，接着 click/fill（= start）
```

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
| 会话记录 | `_sessions.md` 只在有查询串和结果数时按 github-search 格式追加（日期节倒序）；普通页面操作不写进去，原始产物留 `.playwright-cli/` |
| 目录说明 | `README.md` 首次落盘时创建：写清与 `fact/` 分工、前缀语义，并注明 github-search 与 playwright-cli 共用 |
| 编码 | UTF-8 无 BOM |

一条命令落盘（复用 github-search 的 `Gs-Dump`，同目录、同四字段）：

```powershell
. "$env:USERPROFILE\.agents\skills\github-search\gs_dump.ps1"
Gs-Dump -Slug v-<英文slug> `
        -Summary "一句话结论（哪个站点/页面、什么现象、怎么办）" `
        -Detail "触发条件是……。来源是……。现象/根因是……。正确做法是……。试过但不行：① …；② …" `
        -Evidence "https://… → 原文关键句/接口/选择器；pwc.ps1 grab … → 结果" `
        -Index "一句话摘要（INDEX 表用）" `
        -Confidence observed
```

- 参数里不要带撇号：pwsh 会在参数边界截断。
- 同目录下已有的同主题结论直接修订原文件并同步 `INDEX.md`，不重复加行；搜索查询有结果数时才用 `Gs-Dump -Slug - -Queries @('查询串|type|结果数')` 追加 `_sessions.md`。
- 落盘完在回答里给文件 markdown 链接，不贴全文。

## 参考

[playwright-tests](references/playwright-tests.md) · [request-mocking](references/request-mocking.md) ·
[running-code](references/running-code.md) · [session-management](references/session-management.md) ·
[storage-state](references/storage-state.md) · [test-generation](references/test-generation.md) ·
[tracing](references/tracing.md) · [video-recording](references/video-recording.md) ·
[pr-attachments](references/pr-attachments.md) · [element-attributes](references/element-attributes.md)

## 排查顺序

`doctor` → `status` → `eval '()=>location.href'` → `find`/`snap -Grep` → `playwright-cli console`/`requests` → `done`（cdp 有僵尸再 `reap`）。
