---
name: playwright-cli
description: "网页自动化 / 前端验收 / 抓取页面内容的统一入口：用 playwright-cli（@playwright/cli 0.1.22）而不是任何 browser/playwright MCP。覆盖 extension 模式接自己真实 Chrome、cdp 每会话隔离模式、eval 与 DOM 抓取、截图、登录态站点验收、多会话并行隔离、tab 组自动回收（Pwc-Done / Pwc-Gc），以及 PowerShell 5.1 的引号坑与 pwc.ps1 封装（Pwc-Go / Pwc-Eval / Pwc-Snap / Pwc-Done）。触发场景：要打开网页、跑 JS、抓页面内容、做前端验收、驱动真实浏览器、多个 agent 同时用浏览器。"
user-invocable: true
---

# playwright-cli 使用规范（全局）

网页自动化 / 前端验收 / 抓取页面内容，统一走 **`playwright-cli`**（全局安装 `@playwright/cli` 0.1.22），
不要用任何 browser / playwright MCP。

记不清命令时先查帮助：`playwright-cli --help`，或 `playwright-cli --help <command>`。
全局参数：`--json`、`--raw`（只输出结果值）、`--version`。

## 两种驱动模式，先选对

| 模式 | 起法 | 浏览器 | 登录态 | 什么时候用 |
|---|---|---|---|---|
| **extension（默认）** | `attach --extension=chrome` | **你自己的 Chrome**：真实 profile、真实标签页、真实扩展 | 你日常的登录态 | 要登录的站点、要人看着、验收真实环境 |
| cdp | 独立 Chrome（`--remote-debugging-port`）+ `attach --cdp=` | **每会话一台**独立窗口 + 独立 profile | 该 profile 自己的 | 多个 agent 并行、要脏环境、要绝对隔离 |

默认走 extension。**并行 / 多个会话同时跑 → 优先 cdp**（每会话端口+profile 都不同，天然不打架）。

## 会话隔离（多个 agent / 多个会话同时用必须看）

`playwright-cli` 的隔离单位是 **会话名**（`--session`）：

- **每次新连接 = 一个 client session = 一个新 tab + 一个 tab 组**（扩展侧 `connectionBroker.connect`）。
  会话之间**看不到彼此的 tab**，跨会话 `tab-close` 会被扩展拒绝（`Tab N is not owned by this client`），
  所以「谁能动谁的 tab」由会话名天然划开。
- `pwc.ps1` 的会话名**自动派生**，不用手写：

  | 优先级 | 来源 | 说明 |
  |---|---|---|
  | 1 | `-Session <name>` | 并行 agent 显式指定，最可控 |
  | 2 | `$env:PWC_SESSION` | 一个 shell / 一个脚本内统一身份 |
  | 3 | `$env:DSH_SESSION_ID` → `pwc-<hash8>` | **默认**：同一个 DSH 会话所有命令同一个名字，不同 DSH 会话自动不同 |
  | 4 | cwd 哈希 → `pwc-<hash8>` | 没有 DSH 环境变量时兜底 |

  → 结论：不同 agent 默认就落在不同会话名上，**互不影响**；只有显式传同一个 `-Session` 才会共享。
- 每个会话的「当前页面」也按会话分别记在 `.playwright-cli/sessions/<session>.target`，
  同一项目目录里并行两个 agent 不会互相跳页。
- **禁止**：`close-all` / `kill-all` / 对不是自己的 `--session` 执行 `close`。
  断开自己的会话只用 `detach`（extension 是 attached ownership，`close` 会伤到浏览器）。
- 同一台机器上**别的项目目录**的 daemon 用 `playwright-cli list` 看不到（registry 按工作目录分），
  别因为 `list` 里没有就认为它的 tab 是垃圾。

## tab 组的生命周期（灰色组的来源与清除）

扩展（0.6.0）给每个 client session 建一个组，标题固定 `Playwright · playwright-cli`：

1. 会话第一次拿到 tab → `chrome.tabs.group()` 建组，颜色按空闲色轮转（green/blue/purple/orange…）。
2. 会话断开 → **只把组染成灰色（orphan）**，tab 不关、组不删。官方没有「删组」API，组只能靠**关掉组内所有 tab**消失。
3. 于是每跑一次就多一个灰组，攒到几十个就删不过来 —— 这就是必须收尾的原因。

三条纪律：

- **收尾必须 `Pwc-Done`**（extension 模式每条任务结尾都跑）：
  先扫灰组 → 再关掉**自己拥有的** tab（组空了 Chrome 自动删组）→ 再 `detach`。
  但它**不能保证浏览器里零残留组**：`Pwc-Gc` 默认只回收「灰色」组，而别的会话被强杀、或没走 `detach`
  （直接杀 daemon / 关进程）时留下的组**不会变灰**，grey sweep 认不出它们。另外执行清理的临时会话
  **自己必然留下一个组**（入口是 `manage.html` 那个 tab，加上 Playwright 惰性补的 `about:blank`，
  组关不空 → Chrome 不删组），而这个 blank 在**组内**，`-Blank` 也清不掉。
  所以判断标准是「自己的业务 tab 全关 + 灰组已回收」，不是「零残留组」。
- **会话失效自动兜底**：`Pwc-Revive` 重建连接后会自动跑一次 `Pwc-Gc -Sweep grey -Blank`，
  把上一个死会话留下的灰组顺手清掉。所以「daemon 被杀了」「上次没收尾」最多留一个灰组，下一次用就消失。
- **历史垃圾一次性清**：`Pwc-Gc`（= grey，安全）/ `Pwc-Gc -Sweep all`（除自己那一组以外全清）。
  **grey 模式会空转**：非灰的历史组（见上一条）`-Sweep grey` 一个都清不掉，报 `组 N -> 0 个回收`，
  这时才考虑 `-Sweep all`。
  **但 `-Sweep all` 分不清「死残留」和「活着的别的 agent」**，用之前先 `Pwc-Groups` 采两次样：
  **组 id 不变 = 死残留，可以清；id 变了或冒出同域新组 = 对面在跑，清掉就是误杀别人的 tab。**
  组的实时清单：`Pwc-Groups`。
- **`-Blank` 只清组外的无主 `about:blank`**，组内的 blank 清不掉（janitor 的 blank 条件是 `groupId === -1`），
  别在它身上反复试。

> `Pwc-Gc` 能操作别人的 tab，是因为它借扩展页面（`manage.html`）在**扩展自己的上下文**里跑
> `chrome.tabs` / `chrome.tabGroups` 全量 API；跑完把这个 tab 关掉。

## pwc.ps1 用法（推荐入口）

```powershell
. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"   # 默认 -Mode extension
Pwc-Status                                                   # 模式 / 会话名 / 扩展 / 端口 / 工作目录
Pwc-Ensure                                                   # 起会话（顺带扫灰组）
Pwc-NewTab 'https://example.com'                             # 先开自己的 tab 再动手
Pwc-Go 'https://example.com'                                 # 直接导航：没有自己的 tab 就先开一个再 goto（只接 URL，没有 -TimeoutSec）
Pwc-Eval '() => document.title + " | " + location.href'       # 引号/正则/中文都不用转义
Pwc-Snap -Grep 'heading'                                     # 只回 yml 路径或匹配行（heading / link / ref=…）
Pwc-Links '/t/topic/' ; Pwc-Text ; Pwc-Tabs ; Pwc-Click f6e146 ; Pwc-Shot
Pwc-Done                                                     # ★收尾：扫灰组 + 关自己的 tab + detach
```

维护类：

```powershell
Pwc-Groups                         # 现存 Playwright 组（id/颜色/tab）
Pwc-Gc                             # 清灰组（安全）
Pwc-Gc -Sweep all                  # 除自己那一组外全清（先用 Pwc-Groups 采两次样确认没活会话）
Pwc-Reap                           # 杀掉别的会话留下的 cdp Chrome 僵尸进程
Pwc-Done -PurgeProfile             # cdp 收尾时顺带删本会话 profile 目录
```

也可以当脚本：`powershell -File pwc.ps1 status|ensure|done|gc|groups|reap|go|eval|...`

两种模式的关键行为差异：

- extension：`Pwc-Done` = 扫灰组 + 关自己的 tab + `detach`（**不动浏览器进程**）。
- cdp：`Pwc-Done` = 关自己的 tab + `detach` + **只杀本会话那台 Chrome**（按 profile 路径精确匹配），
  端口按会话名哈希落在 9400–9489 自动挑空闲，profile 在 `%LOCALAPPDATA%\pwc\sessions\<session>\`。

## 全局配置（`%USERPROFILE%\.playwright\cli.config.json`）

```json
{
  "browser": {
    "browserName": "chromium",
    "isolated": false,
    "userDataDir": "%USERPROFILE%\\ChromeShared",
    "launchOptions": {
      "channel": "chrome",
      "headless": false,
      "args": ["--disable-blink-features=AutomationControlled"]
    }
  },
  "timeouts": { "idle": 0 }
}
```

- `launchOptions.channel: chrome` → 用装的真实 Chrome 内核；`headless: false` → 默认有头。
- `userDataDir` → extension 模式的目标 profile（扩展装在哪它就得指哪）；`timeouts.idle: 0` → 禁用空闲自动关会话。
- 优先级：默认值 → 全局配置 → 项目配置 → 环境变量 → 命令行。
- `PLAYWRIGHT_MCP_EXTENSION_TOKEN`（用户级环境变量）= 扩展免弹窗 token；扩展里 Rotate 后要同步更新。

## 必须避开的坑

**命令层**

1. **ref 裸写不带 `@`**：`click e37`、`fill e17 "值"`。
2. **交互封装（`Pwc-Click` / `Pwc-Press` / `Pwc-Fill`）失败会 throw，成功只回一句 `clicked` / `pressed` / `filled`**：
   ref 会重排，这三个函数把 CLI 的真实报错抛出来而不是吞掉（典型是 click 卡
   `waiting for element to be visible, enabled and stable` 5s 超时）。
   所以批量操作要自己 `try/catch`，别指望它静默跳过；成功返回值也**不代表页面真变了**，
   点完必须自己核对（`Pwc-Eval '()=>location.pathname'` 或再 `Pwc-Snap`），换会话/跳转后重新取 refs。
   卡 stable 时先查 `document.visibilityState`：
   `Pwc-Eval '()=>[document.visibilityState,document.hasFocus()].join(",")'`。
   回 `hidden` 就是根因 —— 窗口在后台，rAF 不跑，stable 永不满足，**跟元素被遮挡无关**。
   绕法：`Pwc-Eval` 里直接 `element.click()`，走同一 onclick，立即生效。
3. **`snapshot` 会把整份 YAML 喷到 stdout** → 一律用 `Pwc-Snap`（吞 stdout，只给路径或匹配行）。
4. **禁止 `Start-Sleep` 等页面**：命令本身同步返回，直接 `snapshot`/`eval` 核对（等**进程/端口**就绪除外）。
5. **cwd 必须在项目根**：输出统一落 `<cwd>\.playwright-cli\`。
6. **会话状态只认 state 文件**：`state-save` / `state-load` 才能保住 cookie；`--session` 不保 cookie。

**PowerShell 5.1**

7. **`eval` 带双引号 → `too many arguments`**：PS 5.1 传原生参数不转义内层 `"`。
   用 `Pwc-Eval`（base64 载体，零引号）；手写就只用反引号，绝不出现 `"`。
8. **编辑 `pwc.ps1` 后必须存成 UTF-8 **with BOM****：PS 5.1 会把无 BOM 的中文当 ANSI，整个脚本解析失败。
9. **局部变量别叫 `$raw` / `$profile`** 之类与开关参数同名的名字：PS 变量名不区分大小写，
   `$raw = ...` 会把 `-Raw` 开关覆盖成字符串，报「无法将 System.String 转换为 SwitchParameter」。
10. **不要用 `Get-ChildItem env:` 全量枚举**（键重复会直接抛异常）；用 `[Environment]::GetEnvironmentVariables()`。

**浏览器 / 扩展**

11. **扩展模式「每条命令都是新浏览器」**：用户 Chrome 没在跑时 relay 会拉一个临时实例，命令结束就回收。
    `Pwc-RealChrome` 已在进程树外拉起常驻实例，`Pwc-RestoreTab` 每条命令把当前 tab 拨回目标页。
12. **关到最后一个 tab 时 `tab-close` 空转**：Playwright 会回 `No open tabs.` 并惰性补一个 `about:blank`
    （这个 tab **不入任何组**），所以循环里见到 `No open tabs` 必须 break。
13. **别指望页面内 `setTimeout` 自己关 tab**：后台 tab 的定时器被 Chrome 节流到 1 分钟一次，等于关不掉。
    关 tab 一律由 PowerShell 侧 `tab-close` 做（`Pwc-CloseExtPageTabs` 已封装）。
14. **cdp 端口没就绪就 attach → `is not open`**：进程起来 ≠ 调试端口已监听。
    `Test-PwcCdpReady` 轮询 `/json/version` 就绪后再 attach，并带一次重试。
15. **`playwright-cli list` 只反映当前工作目录的 daemon**：命令结束显示 `(no browsers)` 很正常，
    窗口死活要用 `Get-CimInstance Win32_Process -Filter "Name='chrome.exe'"` 看。

## 命令速查

- **核心**：`open` / `goto` / `attach` / `detach` / `close` / `type` / `click` / `dblclick` / `fill` / `hover` /
  `select` / `check` / `upload` / `press` / `snapshot` / `find` / `eval` / `dialog-accept|dismiss` / `resize`。
- **导航**：`go-back` / `go-forward` / `reload`。
- **标签页**：`tab-list` / `tab-new` / `tab-close [index]` / `tab-select <index>`。
- **存储**：`state-save|load` / `cookie-*` / `localstorage-*` / `sessionstorage-*`。
- **网络**：`requests` / `request <i>` / `request-headers|body` / `response-body` / `route` / `unroute`。
- **调试**：`console` / `screenshot` / `pdf` / `recording-*` / `tracing-*` / `show` / `highlight`。
- **会话**：`list` / `close-all` / `kill-all`（后两个不要用）。

## 输出与排查

- 机器可读用 `--json`，只要值用 `--raw`。
- 行为对不上时按顺序查：`snapshot`（元素在不在）→ `console`（报错）→ `requests`（接口返回）。
- 收尾顺序永远是：`Pwc-Done` →（cdp 有僵尸时）`Pwc-Reap`。
