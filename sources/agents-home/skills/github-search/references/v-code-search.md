---
summary: D 层的唯一入口——code 搜索的可用语法（symbol / path / content）、必须是默认分支与仓库边界、以及"100 条上限"这类硬边界，结论是一句：它是定性工具，不是清点工具。
confidence: observed
load_when: 要在某个仓库（或某组织）内搜代码 / `symbol:` 结果量级离谱 / 想按扩展名或文件名筛 / 想翻第 6 页。
skip_when: 还在 A/B/C 层找项目或找讨论 —— 这时根本不进 code 搜索。
detail: 参数写法在 q-params §4（当前语法）与 §5（旧版语法，仅 REST）；本文件只讲"能怎么用、用不出来怎么办"。文档列的 extension:/filename: 在网页版静默失效，见 x-failures §2。
evidence: evidence.md E12-E14
---

# code 搜索（D 层）

## 1. 三个能改变量级的限定符

| 限定符 | 语义 | 实测 |
|---|---|---|
| `symbol:` | **只搜定义，不搜引用**；支持 `Type.Method`（Go 用 `.`，Rust 用 `::`）与正则 | gin 内裸词 `New` 71 files → `symbol:New` **11 files**；`NewServer` 只有调用无定义：5 files → `symbol:NewServer` **0 files** |
| `path:` | glob：`*` 不跨 `/`、`?` 单字符、`**` 跨目录、`/` 前缀锚定；也接受正则 `/(^|\/)README\.md$/` | `path:*.go` 1.6M；`path:"*.go"` → **0**（引号内 glob 失效） |
| `content:` | 只匹配文件内容，不匹配路径 | `content:README.md` 44.2M vs 裸词 `README.md` 114M |

还有 `repo:` `org:` `user:` `enterprise:` `language:` `license:` `size:` `is:archived` `is:fork` `is:vendored` `is:generated`，以及布尔 `AND/OR/NOT`、正则 `/…/`、区分大小写 `/(?-i)…/`。

**fork 在 code 搜索里用 `is:fork` / `NOT is:fork`**，不是 `fork:true`（那是 repositories 的写法）。

## 2. 铁律：`symbol:` 必须配 `repo:` 或 `path:`

```text
symbol:/^Serve.*/ language:go repo:gin-gonic/gin   → 1 条（精确到函数）
symbol:Server.Serve language:go                    → 169k（方法前缀有效，但太宽）
symbol:NewServer language:go                       → 243k（不配 repo 等于没搜）
```

`symbol:` 语言白名单 21 种：Bash / C / C# / C++ / CodeQL / Elixir / Go / JSX / Java / JavaScript / Lua / PHP / Protobuf / Python / R / Ruby / Rust / Scala / Starlark / Swift / TypeScript。

**按扩展名/文件名筛一律写 `path:`**：`path:*.go`、`path:**/main.go`。文档列的 `extension:` / `filename:` 在网页版 code 搜索里静默失效（基准 1 file → 加后 0 files）。

## 3. 硬边界（决定能不能"挖"）

| 项 | 值 | 后果 |
|---|---|---|
| 结果条数 | **100 条 / 5 页** | 第 6 页不报错，反而显示 `Your search did not match any code`，而 `h2.sr-only` 仍报总数（如 `10.6k files`）→ **极易误判成"这个查询没结果"** |
| 查询长度 | 1000 字符（普通搜索只有 256） | 超了截断 |
| 排序 | **`sort:` 一律无效**，但反应不同：**已知键**（`sort:updated` / `sort:comments` 等）→ 明确报错 `not supported when searching code.`；**未知键**（`sort:stars`）→ 不报错，被当普通词，**0 条** | 未知键的静默 0 最坑：看起来像"没这代码" |
| 分支 | 只默认分支 | 想搜历史版本 → clone 或 blob 翻 |
| 索引范围 | 排除 vendored / generated；排除空文件与 >350 KiB；>1024 字符的行被截断；一行 >4096 字节且不止一行则整文件排除；只收 UTF-8；二进制/PDF 不收；超大仓库可能没索引 | 找不到 ≠ 不存在 |
| 同名内容 | `path:` 命中多仓库相同文件时只显示少数几条 | 点 **Show identical files** 展开 |
| 计数量级 | `h2.sr-only` 报的是**文件数**（可到 `10.6k files`），不是结果条数；两者永远不等（上限 100） | 报数时说清是 files 还是 results |

**结论：code 搜索用来"定性"（有没有这种做法、叫什么、长什么样），不用来"清点"（全量枚举）。** 要穷尽就进仓库翻文件（`t` 键 / blob URL），或 clone 下来交给 skill `codebase-memory`。

## 4. 用不出来时的顺序

```text
1 加 repo: 或 org: 收窄        ← 90% 的"搜不到"是没收窄导致被 100 条上限截掉
2 换 symbol: 精确到定义        ← 裸词会命中调用点和文档
3 换 path: 定位文件再读内容     ← 按目录/后缀筛比按内容猜快
4 进仓库用 t 键 / blob 页       ← 不受索引与上限限制
5 clone 到本地用 codebase-memory ← 要调用链、影响面、架构时
```
