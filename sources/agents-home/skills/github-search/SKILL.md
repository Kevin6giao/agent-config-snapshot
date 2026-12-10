---
name: github-search
description: 去 GitHub 找别人的思路、现成方案、参考实现、代码写法时的作业流程。加载即执行：定层 → 拼 URL → 抓数 → 出结论。触发场景：上 GitHub 看看、找开源方案、这个功能别人怎么做的、找参考实现、找某个函数/类在哪定义、搜某个报错有没有人踩过、看某个 PR 怎么改的、找某人的仓库、搜 gist/包/topic。参数全集覆盖官方 21 页，references 按「可信度前缀 + 加载时机」分层。收尾把结论落盘到当前项目 `.github/searches/`。
---

# GitHub 找方案

## 0. 契约

加载本技能 = **开始搜**，不是介绍 GitHub。

- **1｜先看台账**（一次 `read`）：当前项目若已有 `.github/searches/INDEX.md`，先读它，尤其末尾「已失效 / 别再搜」表。命中就别重搜，直接复用结论并在回答里指出是哪条。**目录不存在＝空台账，直接往下走**，不要先建目录。
- **2｜再起通道**：`. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"` → `Pwc-Go '<URL>'`。`Pwc-Go` 是 pwc.ps1 的函数，playwright-cli 正文里没有这个名字；抓 GitHub 页面不用 `web_fetch` / `Invoke-WebRequest`（BRIEF 硬规矩 D-20261127）。
- 回答只给**搜到的事实**：查询串 → 结果数 → 具体条目（repo / issue / PR / 文件路径）。不输出参数表、选择器、耗时、坑位说明、"我怎么拼的"过程——只在被追问时从 `references/` 取。
- 判断链只有一句要记住：**先定层（A/B/C/D），再拼查询**。层选错，参数再准也是白搜。
- **3｜最后**：**把结论写进当前项目 `.github/searches/`**（四字段，同 `fact/` 格式，规则见 §7）。没落盘等于没搜完。

## 1. 常量（整会话复用）

| 项 | 值 |
|---|---|
| 搜索域 | `https://github.com/search?q=<urlencode>&type=<类型>`；gist 走 `https://gist.github.com/search?q=`——**本机 gist 域 443 不通（E48），先 `Test-NetConnection gist.github.com -Port 443` 判，不通就放弃 gist、改走 `type=code`** |
| 拼法 | 直接拼 URL，与提交表单**等价**（同条件同结果数），不进表单页 |
| 耗时 | 导航 2–6s（E20）；超时给 ≥60s，但 >10s 无返回按 `x-failures` §4 查，别拿"慢"当免检 |
| 登录态 / 通道 | 真实 Chrome；只用 `Pwc-Go` / `Pwc-Eval` / `Pwc-Snap` / `Pwc-Done` |
| 计数与结果行 | 计数**只认** `h2.sr-only`（`body.innerText` 会拿到侧栏 Code 分区计数 → 假 0；**code 搜索页这里报的是 `N files`**，repositories 页才是 `N results`）；结果行 `[data-testid=results-list] > div`，滤掉 `duplicateInfoBar`；**搜索行星数**取行内 `a[href$="/stargazers"]` 的 innerText（`7.2k`）。**repo 页星数**（`#repo-stars-counter-star` 与 `a[href*="/stargazers"]` 在新版页都返回 null）：`[...document.querySelectorAll('button')].find(b => /^Star/i.test(b.innerText.trim())).innerText` → `Star7.2k (7.2k)`。**主语言**取 `a[href*="/search?l="]` 的 innerText（`Python 99%`）。目录页 / README / issue / gist / blob 的选择器在 `v-exec` §3 |
| 读文件 | 只想看 README → repo 页 `article.markdown-body`，不必走 blob；issue/PR 正文 → `.markdown-body` + `[...new Set()]` 去重（**每条评论在 DOM 里出现两次**；`.comment-body` 已失效，E50）；要原文/整文件 → blob 页取 `a[href*="/raw/"]` → 页内 fetch（配方 `v-exec` §6）。不用 `api.github.com`，不直接导航 `raw.githubusercontent.com`（180s 挂死） |
| 浏览器不可用 | `pwc.ps1 doctor` 看扩展 / token / 僵尸进程；仍旧 → `pwc.ps1 -Mode cdp` 起独立 Chrome |

最小可用序列（新会话从零起步就这几行）：

```powershell
. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"
$u = "https://github.com/search?q=" + [uri]::EscapeDataString('pdf in:name stars:>1000 sort:stars') + "&type=repositories"
Pwc-Go $u
Pwc-Eval '() => ({t:document.title.slice(0,40),c:(document.querySelector("h2.sr-only")||{}).innerText||"?"})'
Pwc-Done
```

`Pwc-Eval` 直接返回对象，**不要再套一层 `JSON.stringify`**（工具层会序列化）。`Pwc-Go` 只接 URL，**没有** `-TimeoutSec` 参数；没有 `Pwc-Go` 命令 ＝ 没 dot-source，不是环境坏。A 层广撒网要连跑多个串 → `v-exec` §4 的循环版。

## 2. 路由表：问题和它的第一枪

| 要什么 | 第一枪 | 下一枪 | 深挖 |
|---|---|---|---|
| 有没有人做过 / 找轮子 | `type=repositories` + `in:name` 或 `stars:>N sort:stars` | `language:<lang> sort:stars`（语义反向密集的领域必用）、`topic:` | `v-routing` §2/§5 |
| 他的思路 / 架构 | 进仓库读 README | `repo:o/n path:docs/`、`path:examples/` | `v-routing` §6 |
| 这个报错 / 这个坑 | `type=issues` + `"报错原文"`（**切类型只靠 `type=`，`is:issue` 是空操作**，E49） | `repo:o/n type=issues 关键词 sort:comments`（不改结果数，只把有讨论的长贴顶上来） | `v-routing` §5 |
| 某个 PR 怎么改的 | `repo:o/n is:pr is:merged 关键词` | `type=pullrequests` 全局（先收窄 org） | `q-params` §2 |
| 函数/类在哪定义 | `symbol:X language:Y repo:o/n` | `path:*/x.go` → blob 页读 | `v-code-search` |
| 代码怎么写 | `repo:o/n path:examples/` | `repo:o/n path:*_test.go` | `v-code-search` |
| 某人 / 某组织 | `type=users`：`in:login` / `type:org` | 进其仓库列表 | `q-params` §7 |
| 零碎脚本 / 配置 | 先探 443：`Test-NetConnection gist.github.com -Port 443`（本机不通就跳过，见 §1） | 通：`gist.github.com/search?q=user:NAME 关键词`；不通：`type=code` + `language:yaml` | `q-params` §11 |
| 某参数怎么写 | 查表 | — | `q-params`（唯一权威） |
| 结果 0，或结果非 0 但前 5 条全无关 | 走 §4 阶梯，**别在原串上加词** | — | `x-failures` §5、`v-routing` §4 |

## 3. 铁律

1. **`code` 必须带 `repo:`/`org:`。** 全局 code 搜索 = 随机抽样（实测 98.3k files 前三条全无关），且上限只有 100 条。A/B/C 层不要碰 code。
2. **`symbol:` 不配 `repo:`/`path:` 等于没搜**（243k 条）；按扩展名筛写 `path:*.go`，**不要** `extension:`/`filename:`（网页版静默失效）。
3. **查询从 1–2 个词起步，第 3 个词交给 `in:readme`。** 裸词只搜 name+description+topics（659k vs `in:readme` 5.8M）；**3 个以上英文词的长句搜 `type=repositories` 几乎必然 0**（实测见 `v-routing` §7）。**但同义词反义成对的领域**（excel↔pdf、encode↔decode、upload↔download）用 `in:readme` 会召回到头部全是 awesome 索引仓 —— 这类领域改用 `language:<lang> sort:stars` + 厂商名 `in:name`，别对着 152k 条无关结果判「没人做过」。
4. **默认按相关度排，不是 star；fork 默认排除。** 要 star 序写 `sort:stars`（文档没列，实测有效）；要 fork 写 `fork:true`。
5. **`type` 只在 §1 与 `v-exec` §2 的取值里挑。** 拼错不报错，静默回落 `repositories`，标题照样写 "Repository search results"——**标题不能单独证明 type 生效**：拿同词不带 `type` 的裸查询比计数，数字相同即已回落。
6. **"查不到" ≠ "不存在"。** 报 0 之前必须先跑 §4 的第 0–1 档，再往下走，并在回答里写明试过哪几种说法。**code 搜索另有 100 条 / 5 页硬上限**：`p=6` 返回 `Your search did not match any code` 而 `h2.sr-only` 照报 `250k files` —— 翻页到头不等于符号不存在（`v-code-search` §3）。
7. **抓源码走 playwright-cli**，配方见 §1「读文件」/ `v-exec` §6。

## 4. 结果异常阶梯（照顺序，别跳）

```text
0 通道自检   搜一个必然有结果的词：frida ≈ 37k、android ≈ 2.2M。连它也 0 ＝ 页面没加载/选择器坏了，不是"没有"
1 缩词       3 词以上的长句拆成 1–2 个词（长句 9 次全 0 的实测见 v-routing §7）
2 换英文术语 → 3 repo: 补全 owner/name → 4 去掉失效参数 → 5 检查环境限定符(is:internal / environment:)
→ 6 放宽到 in:readme → 7 仍 0 才判"没人做过"（并列出试过的说法）
```

**结果非 0 但前 5 条全无关**（独立分支，别和上面的 0 结果混起来）：

```text
8 换维度     立刻改 in:name 或 topic:，不要在原串上继续加词
9 换类型     语义可能是 issue/PR 而不是 repo（运行时行为、报错现象 → type=issues）
10 两轮即停   两轮仍无关就记 x- 文件，detail 里写清试过的说法与各自结果数，别再换词
```

两条分支的细则与反例：`x-failures` §5。

## 5. references 分层（按触发加载，禁止预读）

下文所有 `v-routing` / `v-exec` / `v-code-search` / `x-failures` / `q-params` / `evidence` 简写，**一律指 `references/` 下的同名 `.md`**（技能 base directory 由加载时的 skill_resources 给出）。

| 文件 | 前缀 = 可信度 | 什么时候读 |
|---|---|---|
| `v-routing.md` 13K | `v-` 可行，实测能成 | 不确定搜哪层 / 0 结果要换词 / 前 5 条全无关 / 中文搜不出东西 / 进了仓库不知看哪 / 想问"社区正在做什么" |
| `v-exec.md` 8.6K | `v-` 可行 | 写或修抓取脚本、计数为 0、要读文件或 gist、要批量跑 |
| `v-code-search.md` 4.5K | `v-` 可行 | 进 D 层（仓库内搜代码） |
| `x-failures.md` 8.4K | `x-` 封路，实测不通 | 0 结果 / 结果不相关 / 标题与 type 不符 / 怀疑没人做过 |
| `q-params.md` 31K | `q-` 未亲测，文档基线 | 要确认某参数是否存在、拼法、取值 |
| `evidence.md` 9K | 台账，可重跑复核 | 怀疑数字过时 / 要复核 |

`q-params` 是唯一的大文件（31K）。**先 `read` 它的第 12–31 行分区索引，只跳读需要的节**，不要整读。

冲突优先级：`x-/v-`（实测） > `q-`（文档） > 直觉。

**正文点名到具体节的**（`v-exec` §3/§4/§6、`x-failures` §4/§5 等）属于执行必需，直接跳读那一节，不算预读。

**编码**：本技能所有 `.md` 是 UTF-8 **无 BOM**。用 `read` 工具没问题；PowerShell 里读必须 `Get-Content -Encoding UTF8`，否则中文全乱（PS 5.1 默认按 ANSI 解）。

## 6. 输出规范

- 每条结论带证据形态：**查询串 → 结果数 → 具体条目**（repo / `issue #N` / `path:line`）。
- 命中是文档写的、没实测过的参数，回答里标注"文档写法，未实测"。
- 判"没人做过"必须列出试过的 2-3 种说法与各自结果数，不给裸结论。

## 7. 台账落盘（收尾必做）

搜索结论只留在对话里＝下次会话全丢。定稿后立刻落盘，**先写文件再回答**。

| 项 | 值 |
|---|---|
| 目录 | `<cwd>/.github/searches/`（当前项目，不是技能目录；不存在就 `New-Item -ItemType Directory -Force`） |
| 一条结论一个文件 | `<cwd>/.github/searches/<x\|q\|v>-<英文slug>.md`，四字段 |
| 原始查询串 | `<cwd>/.github/searches/_sessions.md`，按日期分节，只存「查询串 → 结果数」，不写结论。**日期节倒序：最新的一天在最上面**。同日第二轮追加：**手工写**才用 `edit` 追加（`write` 全量重写会盖掉同一天前面几轮的行）；走 `Gs-Dump` 时脚本自己合并，别手写 |
| 索引 | `<cwd>/.github/searches/INDEX.md`，一行一条：`文件 \| 一句话结论`，末尾带「已失效 / 别再搜」表。**已失效表按类归并**（长句陷阱 / 猜仓库名 / `in:readme` 跑偏 / 领域不匹配 四类），同类只留一行代表查询 + 结论，不逐条列 |
| 目录说明 | `<cwd>/.github/searches/README.md`，首次落盘时创建，写清与 `fact/` 的分工与前缀语义 |
| 编码 | UTF-8 无 BOM |

**一条命令落盘三处**（推荐）：

```powershell
. "$env:USERPROFILE\.agents\skills\github-search\gs_dump.ps1"
Gs-Dump -Slug q-pvz2-inapp-http-server-libs `
        -Summary "一句话结论（哪里、什么现象、怎么办）" `
        -Detail "触发条件是……。来源是……。正确做法是……。试过但不行：① …；② …" `
        -Evidence "https://github.com/search?q=…&type=… → 结果数；blob/main/x.cpp → 关键行" `
        -Index "一句话摘要（INDEX 表用）" `
        -Queries @('nanohttpd in:name|repositories|121','android fake server|repositories|38')
Gs-Dump -Slug - -Queries @('查询串|type|结果数')   # 只追加 _sessions
```

`-Slug -` 表示只写 `_sessions.md`，不生成结论文件、不动 INDEX。脚本幂等：同名文件已存在就跳过、INDEX 已有该行就不重复加、同一天的 `_sessions` 节由脚本自己合并（所以 §7 表里「用 `edit` 追加」只约束**手写**场景，两者不冲突）。

脚本只管三件事：结论文件、`_sessions` 追加、INDEX 增行。**`README.md`（首次）与 INDEX 的「已失效 / 别再搜」表不生成，要手工补。** `confidence` 默认 `inferred`；本机实跑得来、要记 `observed` 就传 `-Confidence observed`。**`-Summary` / `-Detail` / `-Evidence` 里禁止出现撇号**（`app's`、`user's`）——pwsh 会在参数边界截断，`$Dir` 被污染成后半句，`New-Item` 报"驱动器不存在"，三个文件都写不进去。改写成 `the app uid` 这类无撇号措辞。

单文件骨架（四字段，无正文段落）：

```markdown
---
summary: 一句话结论（哪里、什么现象、怎么办）
confidence: inferred
detail: 触发条件是……。根因 / 来源是……。正确做法是……。试过但不行：① …；② …
evidence: $ https://github.com/search?q=…&type=… → 结果数；$ blob/<branch>/<path> @ owner/repo → 关键行
---

见 [`../INDEX.md`](../INDEX.md)。<可选一句：支撑 / 推翻哪条 fact>
```

铁律：

- 前缀是判断，不写进文件：`v-` 本机跑通 / `q-` 从外部材料读到、本机未复现 / `x-` 换词穷尽仍 0 结果。对应的 `confidence`：`v-` → `observed`，`q-` 与 `x-` → `inferred`。
- 只记**外部事实**：谁做过、在哪、原文长什么样。**本项目的做法**归 `fact/`；搜索支撑了某条 `fact/` 时写一句 `→ fact/x-*.md`，不复述内容。四字段写法规矩同项目 `AGENTS.md` 的 `fact/` 约定。
- 一次搜索产出**多个互不依赖的结论就拆多个文件**；只印证已有结论、没有增量的不写。
- 全 0 也落盘：写 `x-` 文件，`detail` 列出试过的所有说法与结果数，INDEX 的「已失效」表加一行。
- 落盘完在回答里给文件路径（markdown 链接），不贴全文。
