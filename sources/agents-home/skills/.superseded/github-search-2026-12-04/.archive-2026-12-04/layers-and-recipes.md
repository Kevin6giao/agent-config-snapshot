# 四层路径、换词、仓库挖掘、套路模板

> 从 SKILL.md 拆出。什么时候读：拿不准该搜哪一层、0 结果要换词、进了仓库不知道看哪、需要现成的查询模板。
> 语法/限定符不在这里 → `qualifiers.md` / `code-search.md` / `official-qualifiers.md`。

## 1. 先想清楚要挖哪一层

「找方案」不是一个搜索，是四层。**先定层，再拼查询**——直接搜代码是最常见的错，代码只告诉你"怎么写"，不告诉你"为什么这么写"。

| 层 | 你想要的东西 | 搜索类型 | 关键限定符 | 能全局搜吗 |
|---|---|---|---|---|
| **A. 有没有人做过** | 同类项目、轮子 | `repositories` | `in:name` 精准 / `stars:>N sort:stars` 找生态 | **能，唯一适合全局的** |
| **B. 他的思路是什么** | README、设计文档、架构说明 | `repositories` → 进仓库看 | `in:readme` `topic:` | 能，但噪音大 |
| **C. 他踩过什么坑、为什么这么选** | issue、讨论、PR 里的取舍 | `issues` / `pullrequests` / `discussions` | `"短语" is:issue` / `type:pr is:merged` | 勉强，**先 `repo:` 收窄** |
| **D. 代码到底怎么写的** | 实现、模式、调用方式 | `code` | `symbol:` `path:` `content:`（语义见 `code-search.md`） | **不能全局搜，必须带 `repo:`** |

**推荐顺序：A → B → C → D**。跳过 A 直接搜代码，通常拿到一堆零散片段，拼不出方案。

**为什么 code 必须带 `repo:`**：全局 code 搜索实测 `markdown to pdf path:examples/` = **98.3k files**，前三条是主题配色文件、Rmd 笔记、README——没有一条是要找的。`code` 是全库扫描，不加仓库边界就等于随机抽样。同理 `issues` 全局搜索前几条常年被 bot 收件箱、清单类仓库占满。

## 2. 从一句话需求到一组查询

同一个需求，换个维度问，命中率差一个数量级。**一次搜索 0 结果不代表没有，通常是你用了自己的词。**

| 你的原始需求 | 照原话搜 | 换成这样搜 |
|---|---|---|
| 「怎么实现 PDF 转图片」 | `PDF 转图片`（中文） | `pdf to image` / `pdf render` / `pdf rasterize`（**一律换英文术语**） |
| 「有没有现成的库」 | `pdf 库` | `pdf in:name,description stars:>1000 language:go sort:stars` |
| 「这个报错怎么回事」 | 自己复述报错 | `"报错原文片段" is:issue`（**贴原文**） |
| 「别人怎么设计的」 | 项目名 + `架构` | `关键词 in:readme` 或 `path:docs/` `path:*.md` `关键词` |
| 「这种功能一般怎么写」 | 功能名 | `关键词 path:examples/ NOT path:test` / `关键词 symbol:Handler language:go` |
| 「有没有最佳实践」 | `best practice` | `awesome 关键词`（**awesome-list 是思路密度最高的地方**） |

**换词优先级**：中文 → 英文通用术语 → 该领域的库名/API 名（知道一个具体名字，就能顺着它的 README、依赖、被引用方一路挖下去）。

### 2.1 同一个需求，四种搜法命中率差 10 倍（实测）

需求：「找 markdown 转 PDF 的工具」

| 写法 | 结果数 | 前几条 | 判断 |
|---|---|---|---|
| `markdown pdf stars:>2000 sort:stars` | 32 | markitdown / MinerU / docling / marker | ✗ **全是反方向**（PDF→markdown） |
| `markdown to pdf stars:>2000 sort:stars` | 19 | markitdown / marker / anydoc | ✗ 同上 |
| `topic:markdown-pdf` | 18 | HtmlOrMarkdownConvertedToPdf / gulp-markdown-pdf / markdown-pdf-styles | ✓ 出真东西了 |
| `markdown pdf in:name stars:>1000 sort:stars` | **3** | alanshaw/markdown-pdf / yzane/vscode-markdown-pdf | ✓✓ **三条全中** |

### 2.2 三档判据：你的需求属于哪一类，决定用哪个入口

上面那个案例不是万能的——**`in:name` 有个硬边界：它要求所有裸词同时出现在仓库名里**。所以先判断需求类型：

| 需求类型 | 判据 | 最佳入口 | 实测 |
|---|---|---|---|
| **工具型**（名字就是功能） | markdown-pdf / screenshot / json-diff / rate-limit | **`in:name`** | `in:name screenshot language:go stars:>500` → **1 条，全中** |
| **概念型**（名字是品牌） | vector database / distributed tracing / message queue | `topic:` 次优 | `topic:vector-database` → 9.2k，但前四条是**用到**向量库的 RAG 项目，不是向量库本身 |
| **说不清叫啥** | 只知道自己要实现什么 | `stars:>N sort:stars` 兜底，看前 10 条的 description 里偷词 | `vector database stars:>3000` → 25 条，混入 redis/tidb |

**`in:name` 归零 ≠ 没人做过**：`vector database in:name stars:>1000` = **0 results**，因为真项目叫 `milvus` / `qdrant` / `weaviate`，名字里根本没有 "vector database"。这是语法边界，不是事实。
**概念型需求**：先 `topic:` 或 star 兜底搜一轮，从前几条 description 里抄出这个领域的**真实产品名/术语**，再用那个词去搜——这才是「找思路」的正常走法。

另外两条：

1. **两个目标分开搜**：`in:name` 找「具体做这件事」的工具，`sort:stars` 找「生态里最成熟的方案」。
   star 最高的常是通用大工具（markitdown 60k+ 是 PDF 解析器）——精准场景走 `in:name`，生态调研走 `sort:stars`。
2. **双向词对会混入反义词**。`markdown ↔ pdf` 这类 A→B / B→A 都说得通的词对，裸词搜索必然把反向工具一起捞上来。
   判定办法：看 description 里的**动词方向**（convert PDF **to** markdown ≠ convert markdown **to** PDF）。这类需求直接上 `in:name` 或 `topic:`。

## 3. 拿到仓库之后怎么挖思路（比搜索更值钱）

搜索只负责找到入口。真正能抄的是这六处，按顺序看：

| 顺序 | 看哪里 | 挖什么 | 怎么定位 |
|---|---|---|---|
| 1 | `README` | 定位、解决什么问题、核心概念、quickstart | 打开仓库首页 |
| 2 | `docs/` `*.md` | 设计文档、ADR、原理说明、对比表 | code 搜 `repo:owner/name path:docs/` 或 `path:*.md` |
| 3 | `examples/` `samples/` | 最小可跑用法 | code 搜 `repo:owner/name path:examples/` |
| 4 | `tests/` | 边界条件、预期行为（**别人怎么处理异常都写在这**） | code 搜 `repo:owner/name path:*_test.go`（按语言换后缀） |
| 5 | `issues` / `discussions` | 为什么不选另一个方案、性能坑、已知限制 | `repo:owner/name is:issue 关键词 sort:comments` |
| 6 | 已合并 PR | 某个功能具体怎么改的、review 里吵了什么 | `repo:owner/name is:pr is:merged 关键词` |

**看依赖和被引用**：知道一个库名后，`repo:owner/name` 里搜不到思路，就去看它的 README 里的 "Alternatives / Prior art" 段落，或搜 `"owner/name" is:issue` 看别人拿它跟谁比。

## 7. 找思路的四个具体套路

```
# 套路1：先找轮子（A层）—— 两种目标分开搜
关键词 in:name stars:>500                                  ← 精准：具体做这件事的工具
关键词 stars:>2000 sort:stars                              ← 生态：这领域最成熟的是谁
关键词 in:readme stars:>300 sort:updated                   ← 搜不到就放大到 README
topic:关键词                                               ← 精准度仅次于 in:name

# 套路2：看别人怎么描述方案（B层）
awesome 关键词                                             ← 思路密度最高，先搜这个
关键词 in:readme topic:关键词                               ← 找到项目后进仓库看 README/docs
repo:owner/name path:docs/                                 ← 设计文档、ADR

# 套路3：看别人踩过什么坑（C层）—— 必须收窄，否则全是 bot 噪音
repo:owner/name is:issue 关键词 sort:comments               ← 为什么不用另一个方案
repo:owner/name is:pr is:merged 关键词                      ← 某个功能具体怎么改的
"完整报错片段" is:issue                                     ← 全局可以，但只认原文不认复述

# 套路4：看代码怎么落地（D层）—— 不带 repo: 就是白搜
symbol:/^Handler.*/ language:go repo:owner/name
repo:owner/name path:examples/                             ← 最小用法
repo:owner/name path:*_test.go                             ← 边界条件都在测试里

# 套路5：零碎脚本 / 一次性配置 / 别人贴的片段（gist 域）
gist.github.com/search?q=user:NAME 关键词                   ← 某人的零散积累
gist.github.com/search?q=关键词 language:yaml               ← 找现成配置
```

`type=pullrequests`、`type=registrypackages`、gist 域这些"非默认入口"什么时候用，见 `official-qualifiers.md` 的目录表。
