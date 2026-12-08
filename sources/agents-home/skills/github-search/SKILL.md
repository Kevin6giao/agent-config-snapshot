---
name: github-search
description: 去 GitHub 找别人的思路、现成方案、参考实现、代码写法时的作业流程。加载即执行：定层 → 拼 URL → 抓数 → 出结论。触发场景：上 GitHub 看看、找开源方案、这个功能别人怎么做的、找参考实现、找某个函数/类在哪定义、搜某个报错有没有人踩过、看某个 PR 怎么改的、找某人的仓库、搜 gist/包/topic。参数全集覆盖官方 21 页，references 按「可信度前缀 + 加载时机」分层。收尾把结论落盘到当前项目 `.github/searches/`。
---

# GitHub 找方案

## 0. 契约

加载本技能 = **开始搜**，不是介绍 GitHub。

- 第一个动作（两行，别省；`Pwc-Go` 是 pwc.ps1 的函数，**playwright-cli 的正文里没有这个名字**）：
  `. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"` → `Pwc-Go '<URL>'`
  不用 `web_fetch` / `Invoke-WebRequest`（BRIEF 硬规矩 D-20261127：抓网页一律 playwright-cli）。
- 回答只给**搜到的事实**：查询串 → 结果数 → 具体条目（repo / issue / PR / 文件路径）。
- 不输出：参数表、type 清单、选择器、耗时、坑位说明、"我怎么拼的"过程叙述。这些只在被明确追问时从 `references/` 取。（本条管**回答正文**；§1 常量表里给的是执行层要用的选择器，不在禁列）
- 判断链只有一句要记住：**先定层（A/B/C/D），再拼查询**。层选错，参数再准也是白搜。
- 最后动作（同样别省）：**把结论写进当前项目的 `.github/searches/`**，四字段，与项目 `fact/` 同格式，规则见 §7。没落盘等于没搜完，只留在对话里算失败。

## 1. 常量（整会话复用，不必每次重算）

| 项 | 值 |
|---|---|
| 搜索域 | `https://github.com/search?q=<urlencode>&type=<类型>`；gist 走 `https://gist.github.com/search?q=` |
| 拼法 | 直接拼 URL，与提交表单**等价**（同条件同结果数），不进表单页 |
| 耗时 | 冷启动最慢（历史实测搜索页 32s）；零上下文复测 8 次导航均 **2–6s** → 超时给 ≥60s，但 >10s 无返回按 `x-failures` §4 查，别拿"慢"当免检 |
| 登录态 | 用真实 Chrome（skill `playwright-cli`） |
| 抓取通道 | 只用 `Pwc-Go` / `Pwc-Eval` / `Pwc-Snap` / `Pwc-Done`；`web_fetch`、`Invoke-WebRequest` 抓 GitHub 页面一律不用（BRIEF 硬规矩 D-20261127） |
| 取数选择器 | 计数**只认** `h2.sr-only`；结果行 `[data-testid=results-list] > div`（滤掉 `duplicateInfoBar`）；README `article.markdown-body`；issue/PR 正文 `.comment-body`（空则 `.markdown-body`）；gist 计数在 `h3`；blob 页用 `a[href*="/raw/"]`（`table.highlight` **已失效**） |
| 读文件 | **blob 页取 `/raw/` 链接 → 页内 fetch**（`Pwc-Eval -OutFile` + `ConvertFrom-Json`，字节级一致）；或点 `[data-testid=download-raw-button]` 走浏览器原生下载。**不用 api.github.com；不直接导航 `raw.githubusercontent.com`（180s 挂死）** |
| 浏览器不可用 | 换 skill `github-mcp`（MCP 工具直接查 API，不需要浏览器；**它拿不到渲染页与 README 原文**，只适合按仓库/issue/PR/文件精确取数据）；**不要**退化成 `web_fetch` 抓页面 |

最小可用序列（新会话从零起步就这四行，不要先读别的文件）：

```powershell
. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"
$u = "https://github.com/search?q=" + [uri]::EscapeDataString('pdf in:name stars:>1000 sort:stars') + "&type=repositories"
Pwc-Go $u
Pwc-Eval '() => JSON.stringify({t:document.title.slice(0,40),c:(document.querySelector("h2.sr-only")||{}).innerText||"?"})'
```

`Pwc-Go` 只接 URL（**没有** `-TimeoutSec` 参数）；收尾 `Pwc-Done`。没有 `Pwc-Go` 命令 ＝ 没 dot-source，不是环境坏。

## 2. 路由表：问题和它的第一枪

| 要什么 | 第一枪 | 下一枪 | 深挖 |
|---|---|---|---|
| 有没有人做过 / 找轮子 | `type=repositories` + `in:name` 或 `stars:>N sort:stars` | `in:readme` 放大召回 | `v-routing` §2/§5 |
| 他的思路 / 架构 | 进仓库读 README | `repo:o/n path:docs/`、`path:examples/` | `v-routing` §6 |
| 这个报错 / 这个坑 | `"报错原文" is:issue` | `repo:o/n is:issue 关键词 sort:comments` | `v-routing` §5 |
| 某个 PR 怎么改的 | `repo:o/n is:pr is:merged 关键词` | `type=pullrequests` 全局（先收窄 org） | `q-params` §2 |
| 函数/类在哪定义 | `symbol:X language:Y repo:o/n` | `path:*/x.go` → blob 页读 | `v-code-search` |
| 代码怎么写 | `repo:o/n path:examples/` | `repo:o/n path:*_test.go` | `v-code-search` |
| 某人 / 某组织 | `type=users`：`in:login` / `type:org` | 进其仓库列表 | `q-params` §7 |
| 零碎脚本 / 配置 | `gist.github.com/search?q=user:NAME 关键词` | `language:yaml` / `extension:` | `q-params` §11 |
| 某参数怎么写 | 查表 | — | `q-params`（唯一权威） |
| 结果 0 | **先自检通道**：搜 `frida` 应出 ~37k、`android` ~2.2M；连它也 0 ＝ 页面没加载/选择器坏了 | 缩到 1–2 个词；仍 0 再加 `in:readme` | `x-failures` §5 |
| **结果非 0 但前 5 条全无关** | **立刻换 `in:name` 或 `topic:`，别在原串上加词** | 看 description 动词方向剔反向 | `v-routing` §4 |

高频起点（照抄，只换关键词）：

```text
找工具        关键词 in:name stars:>500            → 通常 3-30 条，命中率高
找生态        关键词 stars:>2000 sort:stars        → 成熟方案，混入通用大工具
找路子        关键词 in:readme                     → 召回放大 10 倍，噪音同样放大
找坑          "报错原文" is:issue sort:comments
看某功能怎么改  repo:o/n is:pr is:merged 关键词
```

`in:readme` 出来全是 awesome 清单 ≠ 没用：那是**换词失败**，回退 `in:name`（对照见 `v-routing` §4）。

## 3. 铁律

1. **`code` 必须带 `repo:`/`org:`。** 全局 code 搜索 = 随机抽样（实测 98.3k files 前三条全无关），且上限只有 100 条。A/B/C 层不要碰 code。
2. **`symbol:` 不配 `repo:`/`path:` 等于没搜**（243k 条）；按扩展名筛写 `path:*.go`，**不要** `extension:`/`filename:`（网页版静默失效）。
3. **查询从 1–2 个词起步，第 3 个词交给 `in:readme`。** 裸词只搜 name+description+topics（659k vs `in:readme` 5.8M）；**3 个以上英文词的长句搜 `type=repositories` 几乎必然 0**（实测 9 条长句全 0；同一意图缩成 2 词或加 `in:readme` 立刻出货，见 `v-routing` §7）。
4. **默认按相关度排，不是 star；fork 默认排除。** 要 star 序写 `sort:stars`（文档没列，实测有效）；要 fork 写 `fork:true`。
5. **`type` 只在本文 §1 与 `v-exec` §2 的取值里挑。** 拼错不报错，静默回落 `repositories`，标题还照样写 "Repository search results"。
6. **"查不到" ≠ "不存在"。** 报 0 之前必须先跑 §4 的第 0–1 步（通道自检 + 缩词），再走阶梯，并在回答里写明试过哪几种说法。
7. **抓源码走 playwright-cli，不走 API、不直连 raw 域。** 在 blob 页里拿 `a[href*="/raw/"]` 的 href，页内 `fetch` 取原文（`Pwc-Eval -OutFile` + `ConvertFrom-Json` 落盘，字节级一致），或点 `[data-testid=download-raw-button]` 让浏览器原生下载。**不要用 `api.github.com`**（用户明确要求）；也不要直接导航 `raw.githubusercontent.com`（180s 挂死）。配方见 `v-exec` §6。

## 4. 0 结果阶梯（照顺序，别跳）

```text
0 通道自检   搜一个必然有结果的词：frida ≈ 37k、android ≈ 2.2M。连它也 0 ＝ 页面没加载/选择器坏了，不是"没有"
1 缩词       3 词以上的长句拆成 1–2 个词（长句 9 次全 0 的实测见 v-routing §7）
2 换英文术语 → 3 repo: 补全 owner/name → 4 去掉失效参数 → 5 检查环境限定符(is:internal / environment:)
→ 6 放宽到 in:readme → 7 仍 0 才判"没人做过"（并列出试过的说法）
```

细则与每条的反例：`x-failures` §5。

## 5. references 分层（按触发加载，禁止预读）

下文所有 `v-routing` / `v-exec` / `v-code-search` / `x-failures` / `q-params` / `evidence` 简写，**一律指 `references/` 下的同名 `.md`**（技能 base directory 由加载时的 skill_resources 给出）。

**文件名前缀 = 可信度判断**，读之前就知道该信几分（与 `fact/` 同规矩）：

| 前缀 | 含义 |
|---|---|
| `x-` | 封路：实测确认不通，带唯一出口 |
| `v-` | 可行：实测确认能成 |
| `q-` | 未亲测：文档基线，可用但优先级低于实测 |
| `evidence.md` | 台账：数字的出处，可重跑复核 |

| 文件 | 大小 | 装什么 | 加载条件 |
|---|---|---|---|
| `references/v-routing.md` | 9.2K | 四层、入口三档、换词表、命中率对照、套路模板、仓库六处、**长句陷阱与短词阶梯** | 不确定搜哪层 / 第一次 0 结果要换词 / **结果非 0 但前 5 条全无关（裸词落 topics、in:readme 全是 awesome 清单、混入反向工具）** / 进了仓库不知看哪 |
| `references/v-exec.md` | 8.6K | URL 拼法、type 取值、选择器、计数规则、耗时、pwc 7 坑、**取源码/下载走 playwright-cli** | 要写/修抓取脚本、计数为 0、要读文件或 gist |
| `references/v-code-search.md` | 4.5K | symbol/path/content、语言白名单、100 条上限、用不出来的阶梯 | 进 D 层（仓库内搜代码） |
| `references/x-failures.md` | 8.4K | 5 节 39 条静默失败 + 文档 vs 实测 + 0 结果阶梯 | 0 结果 / 结果不相关 / 标题与 type 不符 / 怀疑没人做过 |
| `references/q-params.md` | 31K | 官方 21 页参数全集（repositories/issues/PR/discussions/code×2/commits/users/packages/wikis/topics/gists/marketplace/sort/上下限） | 要确认某参数是否存在、拼法、取值 |
| `references/evidence.md` | 9K | 44 条实测台账（E1-E44） | 怀疑数字过时 / 要复核 |

`q-params` 是唯一的大文件（31K）。**先 `read` 它的第 12-31 行分区索引，只跳读需要的节**，不要整读。

冲突优先级：`x-/v-`（实测） > `q-`（文档） > 直觉。

**编码**：本技能所有 `.md` 是 UTF-8 **无 BOM**。用 `read` 工具没问题；在 PowerShell 里读必须 `Get-Content -Encoding UTF8`，否则中文全乱（PS 5.1 默认按 ANSI 解）。

## 6. 输出规范

- 每条结论带证据形态：**查询串 → 结果数 → 具体条目**（repo / `issue #N` / `path:line`）。
- 命中是文档写的、没实测过的参数，回答里标注"文档写法，未实测"。
- 判"没人做过"必须列出试过的 2-3 种说法与各自结果数，不给裸结论。
- 不逐条解释工具调用参数，直接给结论。

## 7. 台账落盘（收尾必做）

搜索结论只留在对话里＝下次会话全丢。定稿后立刻落盘，**先写文件再回答**。

| 项 | 值 |
|---|---|
| 目录 | `<cwd>/.github/searches/`（当前项目，不是技能目录；不存在就 `New-Item -ItemType Directory -Force`） |
| 一条结论一个文件 | `<cwd>/.github/searches/<x\|q\|v>-<英文slug>.md`，四字段，**与项目 `fact/` 同格式** |
| 原始查询串 | `<cwd>/.github/searches/_sessions.md`，按日期分节，只存「查询串 → 结果数」，不写结论 |
| 索引 | `<cwd>/.github/searches/INDEX.md`，一行一条：`文件 \| 一句话结论`，末尾带「已失效 / 别再搜」表 |
| 目录说明 | `<cwd>/.github/searches/README.md`，首次落盘时创建，写清与 `fact/` 的分工与前缀语义 |
| 编码 | UTF-8 无 BOM |

单文件骨架（四字段，无正文段落）：

````markdown
---
summary: 一句话结论（哪里、什么现象、怎么办）
confidence: inferred
detail: 触发条件是……。根因 / 来源是……。正确做法是……。试过但不行：① …；② …
evidence: $ https://github.com/search?q=…&type=… → 结果数；$ blob/<branch>/<path> @ owner/repo → 关键行
---

见 [`../INDEX.md`](../INDEX.md)。<可选一句：支撑 / 推翻哪条 fact>
````

前缀是判断，不写进文件：

| 前缀 | 含义 |
|---|---|
| `v-` | 本机跑通 |
| `q-` | 从外部源码 / README 读到，本机未复现 |
| `x-` | 换词穷尽仍 0 结果 |

铁律：

- 只记**外部事实**：谁做过、在哪、原文长什么样。**本项目的做法**归 `fact/`；搜索支撑了某条 `fact/` 时在文件里写一句 `→ fact/x-*.md`，不复述内容。
- 一次搜索产出**多个互不依赖的结论就拆多个文件**；只印证已有结论、没有增量的不写。
- `detail` 是**一段连续文本**（触发条件 → 根因/来源 → 正确做法 → 试过但不行），不分点不换行。
- `evidence` 必须可复核：查询串能重跑、`path:line` 能定位；原文摘录原样贴，不改写。
- **版本边界**：外部材料多为 3.3.0 / 3.5.7 / 9.4.1 / 9.6.1，反射短名与类结构可借，**VA 与偏移不可复用**，跨版本只抄语义。
- 全 0 也落盘：写 `x-` 文件，`detail` 列出试过的所有说法与结果数，INDEX 的「已失效」表加一行。
- 落盘完在回答里给文件路径（markdown 链接），不贴全文。
