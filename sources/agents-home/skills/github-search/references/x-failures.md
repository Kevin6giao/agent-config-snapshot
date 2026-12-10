---
summary: 封路清单——文档写了但网页版不通、参数静默失效、抓取拿到假数，共 5 节 33 条。每条都是"这条路别走"，附带唯一出口。
confidence: observed
load_when: 结果 0 条 / 结果明显不相关 / 页面标题和预期 type 不符 / 计数取到 0 / 怀疑"没人做过" / 想用某参数但不确定网页版支不支持。
skip_when: 查询已经按 v-routing 模板拼好且第一页有合理结果 —— 别预读，这是排障页不是流程页。
detail: 与 q-params 冲突时以本文件为准（这里是实测，那边是文档基线）；与 evidence.md 一一对应（E编号可复核）。真正的报错只有两种：Invalid regular expression、not supported when searching code. —— 其余全部静默。
evidence: evidence.md E4-E18
---

# 封路清单（x-）

## 1. 拼装层：参数写了，结果默默错

| 触发条件 | 后果 | 出口 |
|---|---|---|
| `type=` 拼错（`type=user` 单数、`type=repo`） | **静默回落 `repositories`**，标题仍写 "Repository search results"，计数看着正常 | 只在 SKILL.md 的 type 表里取值；标题 + `h2.sr-only` 双确认 |
| `is:internal` 在 github.com | 恒 0 results（文档也限定 GHES/GHEC） | 公网放弃这个想法；私有环境再用 |
| `environment:local` / `environment:github` 在 github.com | 恒 0 results（GHES 统一搜索专用前缀） | 同上；0 结果先怀疑这条 |
| **`is:issue`** | **空操作**：带不带都是 `1.6k results`；挂到 `type=pullrequests` 上仍返回 82 条 PR，没排除任何东西（E49） | 切类型**只认 URL 的 `type=`**（`issues` / `pullrequests` / `repositories`）；`is:pr` / `is:open` / `is:closed` 在对应 `type` 页内是有效的附加限定符 |
| `type=marketplace` | 页面在，结果区 `Unable to load page. Please reload page and try again`，无 `[data-testid=results-list]` | 改开 `github.com/marketplace?query=<词>` |
| 查询 >256 字符 | **静默截断**（252→147 条，302→140 条） | 拆成多次搜，或先收窄再细分 |
| 布尔运算符 >5 个 | 不报错，结果不稳（5 个→5.9k，6 个→156+） | 用括号压成 ≤5 个，或分轮 |
| `no:` 系列加 `-` 取反 | 无效（`-no:label` 不是反向） | 用正向 `label:*` 判断，或换 `has:`/`no:` 的另一半 |
| `props.PROPERTY:VALUE` 不限单个组织 | 被忽略 | 必须 `org:` 收窄 |
| `assignee:*` 放到全局查询 | 只在单仓库查询内生效 | 加 `repo:owner/name` |

## 2. 文档 vs 实测（正反两向都有）

| 文档说法 | 实测 | 结论 |
|---|---|---|
| code 搜索支持 `extension:` / `filename:`（旧版语法表里列着） | 网页版**静默失效**（基准 1 file → 加后 0 files） | 一律 `path:*.go` / `path:**/main.go` |
| 排序表里**没有** `sort:stars` | **有效**：`pdf stars:>1000` 首条 `mynane/PDF`(3k) → 加 `sort:stars` 变 `microsoft/markitdown`（同 555 results） | 文档缺的参数照样能用，别自己吓自己 |
| 官方链接里出现 `type=user`（单数）、`type=pullrequests`、`type=registrypackages` | 前一个回落 repositories；后两个**真能用**（4.1M / 5.5k 条） | type 表按 SKILL.md 那张，不信任何单个链接 |
| gist 搜索在 `gist.github.com/search` | 可用（534,349 条） | 独立域，不在 `type=` 体系里 |
| fork 默认出现在结果里？ | 默认**排除**（`pdf` 659k → `fork:true` 1.3M → `fork:only` 609k） | 要老分支/历史项目必须显式 `fork:true` |
| 默认按热度排？ | **相关度**（默认序 38.8k→98.1k→54.2k；`sort:stars` 后 200k→157k→120k） | 别把相关度序当热度序读 |
| 裸词会搜 README？ | 只搜 name+description+topics（`pdf` 659k vs `in:readme` 5.8M） | 扩大召回显式 `in:readme` |
| 引号能做完全匹配？ | 整个搜索**不支持 exact match**，引号只把短语粘成一个词 | 别指望"精确命中"，靠收窄 `repo:`/`path:` |
| `sort:` 能用在代码搜索？ | **分两种**：已知键（`sort:updated`）→ 明确报错 `not supported when searching code.`；未知键（`sort:stars`）→ 不报错，当普通词，**0 条** | 未知键的静默 0 最像"没这代码"，别据此判不存在 |

## 3. 语法层：能拼上，但语义不是你想的

| 触发条件 | 后果 | 出口 |
|---|---|---|
| `path:"*.go"` 加引号 | glob 失效当字面量 → 0 | glob 不加引号：`path:*.go` |
| `symbol:` 不配 `repo:`/`path:` | 243k 条，等于没搜 | 必须收窄到一个仓库 |
| 全局 code 搜索不带 `repo:` | 全库扫描=随机抽样（`markdown to pdf path:examples/` → 98.3k files，前三条是主题配色/笔记/README） | code 层永远先定仓库 |
| 全局 issue 搜索 | 前几条常年是 bot 收件箱、清单仓库（`"markdown to pdf" is:issue` → 14k，前三条全是收件箱） | 先 `repo:`/`org:` |
| `in:name` 搜多词概念 | 要求**所有词同时在仓库名里** → 归零（`vector database in:name stars:>1000` → 0，真项目叫 milvus/qdrant） | 概念型走 `topic:` 或 star 兜底 |
| **3 个以上英文词的长句搜 repositories** | 要求全部词命中 name+description+topics → 几乎必然 0（实测 9 条长句全 0：`frida hook connect socket fake server`、`popcap save file rton`、`iap server side receipt validation bypass` …） | 缩到 1–2 词；第 3 个词交给 `in:readme`（同意图 0 → 14 条，见 `v-routing` §7） |
| 双向词对裸搜（markdown↔pdf） | 混入反方向工具（32 条里前四全是 PDF→markdown） | 看 description 的动词方向；直接 `in:name` / `topic:` |
| 代码搜索翻第 6 页 | h2 仍报总数（如 `10.6k files`），列表区却是 `Your search did not match any code` → **看起来像没结果** | 只有 5 页 / 100 条；翻到第 6 页要判成"截断"，不是"无结果" |
| `NOT` 用在数字/日期 | 无效（只对字符串关键字生效） | 数字/日期用 `-qualifier` |
| **引号短语里带数字/版本号**（`"targetSdkVersion 34"`） | 引号失效、退化成裸词级召回：**744k results**；同期 `"targetSdk"` 只有 13.5k（E51）。结果多到"看起来搜到了"，实际全无关 | 短语里去掉数字再试；或拆成 `"targetSdkVersion"` + 单独的关键词，不要指望引号锁定数字 |
| `@me` / `@copilot` 单独当搜索词 | 无效 | 必须跟限定符：`assignee:@me`、`reviewed-by:@copilot` |

## 4. 抓取层：拿到的是假数

| 触发条件 | 后果 | 出口 |
|---|---|---|
| 从 `body.innerText` 找计数 | 拿到左侧 Filter 栏 Code 分区计数（3 条结果 → 返回 0） | 计数只认 `h2.sr-only` |
| 用 `slice(1)` 跳首行 | 提示行不必然存在，盲跳丢第一条（仓库 3→2；代码 1→0） | 过滤 `duplicateInfoBar` 后不跳行 |
| 在 gist 页找 `h2.sr-only` | 那里没有 → 空 | gist 计数在 `h3`：`N gist results` |
| `Pwc-Go gist.github.com` 后 eval 得到 `chrome-error://chromewebdata/` | 过去判成"导航竞态、重跑就好"。**实测本机到该域根本不通**：`Test-NetConnection gist.github.com -Port 443` → `False`，HTTPS 20s 超时，而 `github.com` 同时 200。重试 4 次 × 3s 全部 chrome-error | **先判连通性**：443 不通就是本机网络到该域不可达，别再重试、别当竞态；gist 检索放弃或改走 `type=code`/`repositories`（E48） |
| 只看页面标题判断 type | type 拼错时标题照样 "Repository search results" | 标题 + 计数双确认 |
| `Pwc-Go -TimeoutSec 90` | **参数不存在**，整条命令失败但后面的 eval 仍会跑，看起来"没输出" | `Pwc-Go` 只接 `-Url`；超时交给上层工具 timeoutMs |
| 打开 `raw.githubusercontent.com` 取源码 | **导航 180s 超时**被移入后台，白等一轮 | 在 blob 页里取 `a[href*="/raw/"]` 的 href 再页内 `fetch`（`v-exec` §6 路 1） |
| **抓 blob 页渲染正文（`table.highlight`）** | 新版 React blob 页没有这个容器 → `innerText` 长度 **0**（`[data-testid=blob-viewer]`、`article`、`pre` 同样 0） | 取原文走 `/raw/` 链接 + 页内 fetch，或点 `[data-testid=download-raw-button]` |
| **`Pwc-Eval -OutFile` 直接当原文用** | 存下来的是 **JSON 字符串**（多出 `\"` 转义：249 → 261 字节） | `(Get-Content $f -Raw) \| ConvertFrom-Json` 还原后再写盘 |
| 点 `download-raw-button` 后按固定文件名找 | 落点 `%USERPROFILE%\Downloads`，下载中叫 `未确认 NNNNNN.crdownload`，文件名由 Chrome 决定 | 轮询 `.crdownload` 消失再重命名；要精确落点就走路 1 |
| CLI `--raw eval` 里写 `var t=1` | `SyntaxError: Unexpected token 'var'` | `--raw eval` 只吃表达式 → 包 IIFE `(function(){...})()`，或直接用 `Pwc-Eval` |

## 5. 0 结果阶梯（照顺序走，别急着下结论）

```text
0 通道自检               搜 frida（应 ~37k）/ android（应 ~2.2M）。连它也 0 ＝ 页面没加载或选择器坏了
1 缩词                   3 词以上长句拆成 1–2 个词（长句 9 次全 0，见 v-routing §7）
2 换英文术语             中文/自造词 → 0 是必然，不是事实
3 repo: 补成 owner/name   简称 → 0
4 去掉 K 类失效参数       path:"…" / extension: / filename:
5 检查环境限定符          is:internal / environment: 在 github.com 恒 0
6 放宽到 in:readme        裸词不搜 README，方案说明都在那里（第 3 个词开始就该用它）
7 两三种说法仍为 0        此时才可判"没人做过"，并在回答里写明试过哪几种说法
```

**结果非 0 但前 5 条全无关**（独立分支，别和上面的 0 结果混起来）：

```text
8 换维度     立刻改 in:name 或 topic:，不要在原串上继续加词
9 换类型     语义可能是 issue/PR 而不是 repo（运行时行为、报错现象 → type=issues）
10 两轮即停   两轮仍无关就记 x- 文件，detail 里写清试过的说法与各自结果数
```

实测反例：搜 `EXIT_SELF android process` 66 条、`android serversocket loopback` 67 条，前 5 条全是别的语义（自签名安装失败 / 游戏崩溃 / 端口冲突），**当场判「没人做过」是错的**——应先走第 8–9 档再判。
