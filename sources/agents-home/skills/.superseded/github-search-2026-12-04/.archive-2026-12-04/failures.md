# 静默失败清单（不报错，最危险）

> 从 SKILL.md 拆出。什么时候读：结果 0 条、或结果明显不相关、或怀疑"没人做过"这个判断。
> 只有两种情况会明确报错：正则非法（`Invalid regular expression`）、代码搜索里用 `sort:` 或 `in:file`（`not supported when searching code.`）。**其余全部静默。**

## 拼装层

| 触发条件 | 结果 | 实测 |
|---|---|---|
| **用了自己造的中文/土话关键词** | 0 结果，看着像"没人做过" | 换英文术语再搜 |
| 语言名拼错 `language:zzz` | 当普通词搜，返回 0 | 0，无报错 |
| `repo:` 写简称 `repo:linguist` | 0，必须 `owner/name` | 0 files |
| **`type=` 拼错**（如 `type=user` 单数、`type=repo`） | **静默回落 `repositories`**，标题仍写 "Repository search results"，计数看着正常 | `type=user` → 659k 条，和 `pdf` 裸搜同数 |
| `is:internal` 在 github.com 上 | 恒 0 results（文档限定 GHES/GHEC） | `test is:internal` → 0 results |
| `environment:local` / `environment:github` 在 github.com 上 | 恒 0 results（GHES 统一搜索专用） | `pdf environment:local` → 0 results |
| `type=marketplace` | 页面存在但结果区渲染失败，无 results-list | body = `Unable to load page. Please reload page and try again` |
| 查询超 256 字符 | **静默截断** | 252 字符→147 条，302 字符→140 条 |
| 布尔运算符超 5 个 | 不报错但结果不稳 | 5 个→5.9k，6 个→156+ |

## 语法层

| 触发条件 | 结果 | 实测 |
|---|---|---|
| `path:"*.go"` 加引号 | glob 失效当字面量 | 0 |
| **code 搜索里用 `extension:` / `filename:`** | **文档列了但实测失效** | 基准 1 file → 变 0 files |
| `symbol:` 不配 `repo:`/`path:` | 几十万条，等于没搜 | 243k |
| **全局 code 搜索不带 `repo:`** | 全库扫描，等于随机抽样 | `markdown to pdf path:examples/` → 98.3k files，前三条是主题配色/笔记/README |
| **全局 issue 搜索** | 前几条常年是 bot 收件箱、清单仓库 | `"markdown to pdf" is:issue` → 14k，前三条全是 issue 收件箱 |
| 双向词对裸词搜（A↔B 都成立） | 混入反方向工具 | markdown↔pdf：32 条里前四全是 PDF→markdown |
| **`in:name` 搜多词概念** | 要求所有词都在仓库名里，直接归零 | `vector database in:name stars:>1000` → 0（真项目叫 milvus/qdrant） |
| 想用引号做完全匹配 | 搜索本身不支持 exact match | 引号只把短语粘成一个词 |
| 代码搜索翻第 6 页 | 只有 100 条 / 5 页，后面没有 | 结果被截断，不报错 |
| `sort:stars` 以为文档没写就不能用 | 其实**有效**（实测会改排序） | 别自己吓自己，仓库 star 序直接写 |
| `props.` 不限定单个组织 | 被忽略 | 文档明说 ignored |

## 抓取层

| 触发条件 | 结果 | 实测 |
|---|---|---|
| 从 `body.innerText` 找计数 | 拿到侧栏 Filter 栏 Code 分区计数 | 3 条结果 → 返回 0 |
| 用 `slice(1)` 跳首行 | 提示行不必然存在，盲跳丢第一条 | 仓库 3 条→剩 2；代码 1 条→剩 0 |
| 在 gist 页找 `h2.sr-only` | 那里没有，返回空 | 计数在 `h3`：`534,349 gist results` |
| `Pwc-Go gist.github.com` 后立刻 eval | `Execution context was destroyed` / `location.href` 是 `chrome-error://`（其实页面在加载） | 隔 1 秒重跑 eval → 正常拿到结果 |
| 只看页面标题判断类型 | type 拼错时标题照样是 "Repository search results" | 标题 + `h2.sr-only` 双确认 |

## 0 结果的排查顺序（照这个顺序走，别急着下结论）

1. 换英文术语（别用自己的词）
2. `repo:` 补全成 `owner/name`
3. 去掉失效限定符（`extension:` / `filename:` / 引号里的 glob）
4. 放宽到 `in:readme`
5. 检查环境限定符（`is:internal` / `environment:` 在 github.com 上恒 0）
6. 两三说法仍为 0，才可判定"没人做过"
