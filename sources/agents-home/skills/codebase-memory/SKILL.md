---
name: codebase-memory
description: "用 codebase-memory 图谱读当前项目的代码：定位定义、追调用链与数据流、算改动影响面、看架构/入口/热点、核对索引覆盖度。用户问「X 在哪定义」「谁调用了 X」「改这里会影响什么」「架构/入口长什么样」「这文件为什么查不到」，或需要在不熟的大仓库里定位代码时加载。加载即执行：第一条命令是 list_projects，然后按路由表落到具体条目。"
---

# codebase-memory

加载本技能 = **开始查当前项目的代码**。第一条动作：**先看 `references/projects.md` 的映射表**——cwd 命中就直接用那个 project 名，跳过 `list_projects`（它实测 2–5 s，新会话里被反复调用是最大的时间浪费）。映射表没命中才调 `list_projects`，且**一个会话只调一次**，结果记在脑子里复用。

工具形态 `mcp__codebase-memory-mcp__<tool>`。看不到它们 = MCP 没接上，不是项目没索引 → `references/tools.md` 的「连不上」。

## 路由（要什么 → 读哪条 → 打哪个命令）

| 要什么 | 条目 | 第一条命令 |
|---|---|---|
| 当前 cwd 是哪个 project | `v-project-resolve` | `list_projects` |
| X 在哪定义 / 哪个文件有它 | `v-query-routing`，先看 `x-graph-noise` | `search_graph({ name_pattern })` |
| 谁调用了 X / X 调了谁 | `v-query-routing` | `trace_path({ mode: "calls" })` |
| 改这里会炸到谁 | `v-query-routing` | `detect_changes({ scope: "impact" })` |
| 架构 / 分层 / 入口 / 循环 | `v-query-routing` | `get_architecture` |
| 热点 / 深循环 / 扇入扇出 | `v-query-routing` | `query_graph` |
| 大仓首查打偏 / 0 结果 / 架构视图缺数 | `x-graph-noise` | `get_architecture({ aspects: ["packages","languages"] })` 先摸包名 |
| 图里查不到 | `v-miss-ladder` | `check_index_coverage` → `index_status` |
| 图是否新鲜 / 要不要重建 | `v-index-freshness` | `index_status.watch` |
| 索引 failed / aborted | `x-index-abort` | 查 `.cbmignore` |
| 省 token / 换 CLI | `v-token-budget` | `--tool-profile` / `cli` |
| 工具表里没有 query_graph / search_code / detect_changes | `v-cli-fallback` | `codebase-memory-mcp cli --quiet <tool> …`（**不要问用户要不要升档**） |
| 新会话上手大项目 | `v-session-bootstrap` | 映射表 → 覆盖度 → 精准查询 |

## 三条硬约束（违反会得到错误结论）

1. **精确符号用 `name_pattern`，不要用 `query`** —— `query` 是 BM25，传 `GetMenuRank` 常返回 `total: 0`，会被误判成"代码不存在"。见 `x-query-param`。
2. **`search_code` 最后用** —— 顺序是 `search_graph` / `trace_path` / `get_file_outline` / `query_graph` → 都不行才用它，且必须带窄 `file_pattern`。见 `x-search-code`。
3. **"查不到" ≠ "不存在"** —— `.sql`、模板、被排除子树永远不在图里。见 `v-miss-ladder`。

## 输出

- 图证据：`project` + `qualified_name` + `file_path:start_line-end_line`。
- 图外结论写明「图未收录（`check_index_coverage`: …），以下为源码结论」。
- 热点用 `in`/`out` 扇入、`complexity`、`transitive_loop_depth` 这类数值，不用形容词。
- 静默执行：不逐条解释工具参数。

## 条目格式

`entries/*.md` 沿用 `fact/` 的四字段：`summary` / `confidence` / `detail`（触发条件 → 根因 → 正确做法 → 试过但不行）/ `evidence`。
前缀是判断：`x-` 封路（这么做会错）、`v-` 可行、`q-` 未定。

## 参考文件（按需，不要预读）

| 文件 | 何时读 |
|---|---|
| `entries/*.md` | 按上表路由命中时，只读命中那一条 |
| `references/tools.md` | 需要精确参数、Cypher 可查属性、报错对照、MCP 连不上 |
| `references/projects.md` | 需要项目名单/根路径/嵌套关系/索引维护策略 |
