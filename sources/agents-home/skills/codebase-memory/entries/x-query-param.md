---
summary: 精确定位符号必须用 name_pattern，不要用 query；query 是 BM25 语义打分，精确标识符经常 total: 0
confidence: observed
detail: 触发条件：知道函数/类名要找它的定义位置。根因：`query` 走 BM25 自然语言检索，`GetMenuRank` 这类驼峰标识符会被分词拆碎、在语料里没有打分优势，返回 `total: 0`；据此下"代码里没有这个函数"的结论就是错的。正确做法：`search_graph({ name_pattern: ".*GetMenuRank.*" })`，需要时叠加 `label`（限定 Symbol/Class/Method 等）、`kind`、`file_pattern`、`ns`/`namespace` 收窄；只有概念本身模糊（"哪里处理登录跳转"）才用 `query` 或 `semantic_query`。拿不准名字的写法时，先用 `get_file_outline` 看文件里实际有哪些符号。试过但不行：①query 传精确驼峰名 → total: 0，误判不存在；②name_pattern 不配 label → 同名测试函数、局部变量、导入别名一起返回，反而要人工筛。
evidence: 沿用本技能旧版（SKILL.bak-2026-11-19.md）记录的实测：`query: "GetMenuRank"` → total: 0，同一符号 `name_pattern` 命中；本次未复跑
---
