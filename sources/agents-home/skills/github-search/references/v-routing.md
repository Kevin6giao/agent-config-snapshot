---
summary: 从一句话需求走到一组查询——四层路径（项目→README→issue/PR→代码）、入口三档（in:name / topic: / star 兜底）、换词优先级，附实测命中率对照。
confidence: observed
load_when: 需求还不确定该搜哪一层 / 不知道该用 repositories 还是 code / 第一次搜就 0 结果要换词 / 结果非 0 但前 5 条全无关（裸词落进 topics、双向词对混入反向工具、in:readme 全是 awesome 清单）/ 进了仓库不知道先看哪。
skip_when: 已经明确要在某仓库内搜代码（直接 v-code-search），或已经在照抄模板。
detail: 本文件管"搜什么、往哪层搜"；怎么拼 URL、怎么抓数见 v-exec；某参数是否失效见 x-failures。命中率数字全部来自 evidence.md E1-E3。
evidence: evidence.md E1-E3
---

# 四层路径与查询构造

## 1. 四层（先定层，再拼查询）

| 层 | 要什么 | 域 / `type=` | 关键限定符 | 能全局搜吗 |
|---|---|---|---|---|
| **A 有没有人做过** | 同类项目、轮子 | `type=repositories` | `in:name` / `stars:>N sort:stars` | **能，唯一适合全局的** |
| **B 他的思路** | README、设计文档、架构 | `type=repositories` → 进仓库 | `in:readme` / `topic:` | 能，噪音大 |
| **C 他踩过的坑** | issue、PR、discussion 里的取舍 | `type=issues` / `pullrequests` / `discussions` | `"短语" is:issue` / `type:pr is:merged` | 勉强，**先 `repo:`/`org:`** |
| **D 代码怎么写** | 实现、模式、调用点 | `type=code` | `symbol:` `path:` `content:` | **不能，必须带 `repo:`** |

**顺序 A → B → C → D。** 跳过 A 直接搜代码，通常拿到一堆零散片段，拼不出方案。

**code 为什么必须带 `repo:`**：`markdown to pdf path:examples/` 全局 → 98.3k files，前三条是主题配色、Rmd 笔记、README。code 是全库扫描，没有仓库边界＝随机抽样。何况它上限 100 条 / 5 页 / 不支持排序——天生不是"翻页挖"的工具。

## 2. 入口三档（A 层找轮子用哪一枪）

| 需求类型 | 判据 | 入口 | 实测 |
|---|---|---|---|
| **工具型**（名字就是功能） | `markdown-pdf` / `json-diff` / `rate-limit` | **`in:name`** | `in:name screenshot language:go stars:>500` → 1 条全中 |
| **概念型**（名字是品牌） | `vector database` / `distributed tracing` | `topic:` 次优 | `topic:vector-database` → 9.2k，但前四条是**用**向量库的 RAG 项目，不是向量库本身 |
| **说不清叫啥** | 只知道自己要实现什么 | `stars:>N sort:stars` 兜底，从前 10 条 description 偷真实术语再搜 | `vector database stars:>3000` → 25 条，混入 redis/tidb |

**`in:name` 归零 ≠ 没人做过**：`vector database in:name stars:>1000` = 0，因为真项目叫 milvus / qdrant / weaviate。

两个目标分开搜：`in:name` 找"具体做这件事"的工具；`stars:>N sort:stars` 找"生态里最成熟的方案"（star 最高的常是通用大工具）。star 序直接写 `sort:stars`（文档没列，实测有效，见 x-failures §2）。

## 3. 一句话需求 → 查询（换词表）

**0 结果通常是你用了自己的词，不是没人做过。**

| 原始需求 | 照原话搜 | 换成这样 |
|---|---|---|
| 「怎么实现 PDF 转图片」 | `PDF 转图片` | `pdf to image` / `pdf render` / `pdf rasterize`（**一律换英文术语**） |
| 「有没有现成的库」 | `pdf 库` | `pdf in:name,description stars:>1000 language:go sort:stars` |
| 「这个报错怎么回事」 | 自己复述报错 | `"报错原文片段" is:issue`（**贴原文，不贴复述**） |
| 「别人怎么设计的」 | 项目名 + `架构` | `关键词 in:readme` / `关键词 path:docs/` / `path:*.md` |
| 「这种功能一般怎么写」 | 功能名 | `关键词 path:examples/ NOT path:test` / `关键词 symbol:Handler language:go` |
| 「有没有最佳实践」 | `best practice` | `awesome 关键词`（**思路密度最高**） |
| 「某人有没有现成脚本」 | — | `gist.github.com/search?q=user:NAME 关键词` |
| 「官方包怎么写」 | — | `type=registrypackages 关键词` |

**换词优先级**：中文 → 英文通用术语 → 该领域库名/API 名（拿到一个具体名字，就能顺 README、依赖、被引用一路挖下去）。

## 4. 同一需求四种搜法，命中率差 10 倍（实测）

需求：「找 markdown 转 PDF 的工具」

| 写法 | 结果数 | 前几条 | 判断 |
|---|---|---|---|
| `markdown pdf stars:>2000 sort:stars` | 32 | markitdown / MinerU / docling / marker | ✗ **全是反方向**（PDF→markdown） |
| `markdown to pdf stars:>2000 sort:stars` | 19 | markitdown / marker / anydoc | ✗ 同上 |
| `topic:markdown-pdf` | 18 | HtmlOrMarkdownConvertedToPdf / gulp-markdown-pdf | ✓ 出真东西 |
| `markdown pdf in:name stars:>1000 sort:stars` | **3** | alanshaw/markdown-pdf / yzane/vscode-markdown-pdf | ✓✓ **三条全中** |

**双向词对**（A→B / B→A 都说得通）裸搜必然混入反向工具。判定看 description 里的**动词方向**（convert PDF **to** markdown ≠ convert markdown **to** PDF）。这类需求直接上 `in:name` 或 `topic:`。

## 5. 套路模板（照抄即可）

```text
# 套路1 找轮子（A 层）—— 两种目标分开搜
关键词 in:name stars:>500                       ← 精准：具体做这件事的工具
关键词 stars:>2000 sort:stars                   ← 生态：这领域最成熟的是谁
关键词 in:readme stars:>300 sort:updated       ← 搜不到放大到 README
topic:关键词                                    ← 精准度仅次于 in:name

# 套路2 看方案描述（B 层）
awesome 关键词                                  ← 先搜这个
关键词 in:readme topic:关键词                    ← 找到项目后进仓库看 README/docs
repo:owner/name path:docs/                      ← 设计文档、ADR

# 套路3 看踩过的坑（C 层）—— 必须收窄，否则全是 bot
repo:owner/name is:issue 关键词 sort:comments    ← 为什么不用另一个方案
repo:owner/name is:pr is:merged 关键词           ← 某功能具体怎么改的
"完整报错片段" is:issue                          ← 全局可以，但只认原文

# 套路4 看代码落地（D 层）—— 不带 repo: 就是白搜
symbol:/^Handler.*/ language:go repo:owner/name
repo:owner/name path:examples/                  ← 最小用法
repo:owner/name path:*_test.go                  ← 边界条件都在测试里

# 套路5 零碎脚本 / 现成配置
gist.github.com/search?q=user:NAME 关键词
gist.github.com/search?q=关键词 language:yaml
```

## 6. 拿到仓库之后：六处按顺序挖

| 顺序 | 看哪里 | 挖什么 | 定位 |
|---|---|---|---|
| 1 | `README` | 定位、解决什么问题、核心概念、quickstart | 仓库首页 |
| 2 | `docs/` `*.md` | 设计文档、ADR、原理、对比表 | `repo:owner/name path:docs/` |
| 3 | `examples/` `samples/` | 最小可跑用法 | `repo:owner/name path:examples/` |
| 4 | `tests/` | 边界条件、异常处理（**别人怎么处理错都写在这**） | `repo:owner/name path:*_test.go`（按语言换后缀） |
| 5 | `issues` / `discussions` | 为什么不选另一个方案、性能坑、已知限制 | `repo:owner/name is:issue 关键词 sort:comments` |
| 6 | 已合并 PR | 某功能怎么改、review 里吵了什么 | `repo:owner/name is:pr is:merged 关键词` |

**依赖与被引用**：README 里的 "Alternatives / Prior art" 段常直接给结论；搜 `"owner/name" is:issue` 看别人拿它跟谁比。

## 7. 长句陷阱：词数与召回成反比（实测）

仓库搜索只索引 **name + description + topics**。3 个以上英文词组成的长句，要求所有词同时出现在这三处，命中率趋近 0 —— 这**不是**"没人做过"。

| 写法 | 词数 | 结果数 | 说明 |
|---|---|---|---|
| `frida` | 1 | **37.1k** | 通道自检基线（它也 0 ＝ 页面/选择器问题） |
| `frida hook` | 2 | **559** | 2 词仍出货 |
| `frida hook connect socket fake server` | 5 | **0** | 5 个词要全命中 name/desc/topics |
| `frida socketpair in:readme` | 2 + 正文 | 8 | 词少 + 搜 README |
| `frida intercept connect in:readme` | 3 + 正文 | 1.2k | |
| `popcap save decrypt in:readme` | 3 + 正文 | **14** | 命中 `DreamMoonCai/Pvz2Tool`「戴夫工具箱所有开源源码」 |
| `plants zombies save editor in:readme` | 4 + 正文 | 750 | |

**规则：词数 ≤2 走裸词；第 3 个词开始交给 `in:readme`；长句一律拆。**

同一批意图里 9 条长句全部 0，全是写法问题：

```text
frida hook connect socket fake server          frida socketpair intercept network android
pvz2 save editor                               plants vs zombies 2 save file decrypt
popcap save file rton                          iap server side receipt validation bypass
android inapp purchase verification bypass     frida game hack memory write override
android game cheat frida memory scanner
```

对照组：`popcap save decrypt in:readme` → 14 条，第 2 条就是目标仓库，目标算法（RTON 解密）直接拿到。**同一个意图，长句 0 条、短句+正文 14 条。**
