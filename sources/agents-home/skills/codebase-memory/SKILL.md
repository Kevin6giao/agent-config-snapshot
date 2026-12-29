---
name: codebase-memory
description: "用 codebase-memory 图谱读当前项目的代码：定位定义、追调用链与数据流、算改动影响面、看架构/入口/热点、核对索引覆盖度。触发：X 在哪定义、谁调用了 X、改这里会影响什么、架构/入口长什么样、这文件为什么查不到、在不熟的大仓库里定位代码。加载即执行：先在 references/projects.md 按 cwd 匹配 project（命中就不调 list_projects），再按路由表落到条目。"
summary: 用 codebase-memory 图谱查当前项目代码：定义、调用链、影响面、架构、覆盖度
confidence: observed
detail: 加载即先按 references/projects.md 匹配 cwd 对应 project，再按路由表进 entries/*.md；工具名取自本会话工具表
evidence: references/projects.md、tools.md；entries/*.md 四字段结论 12 条
---

# codebase-memory

加载 = **开始查当前项目的代码**。本文件是路由；判断在各 `entries/`，参数字典在 `references/`。

## 开工（每步只做一次，结果会话内复用）

0. **工具盘点**：会话里看得到哪些 `mcp__codebase-memory-mcp__*` 就用哪些。scout 档注册 8 个：`list_projects` `index_status` `search_graph` `trace_path` `get_code_snippet` `get_file_outline` `get_architecture` `check_index_coverage`。缺 `query_graph` / `search_code` / `detect_changes` → 直接走 `entries/v-cli-fallback.md` 的 CLI（`codebase-memory-mcp cli --quiet <tool> --flag value`），不问用户、不重启；一个 MCP 工具都看不到时 CLI 同样能跑，先去 `references/tools.md` 的「连不上」。
1. **定 project**：`references/projects.md` 的映射表按 cwd 做最长前缀匹配（cwd 的 `\` 换成 `/` 再比；按 `/` 边界、大小写不敏感）。命中 → 直接用这个 name，**不调 `list_projects`**（2–5 s，最大的时间浪费）。cwd 空或无匹配 → 用 runtime context 的 implementation checkout 再匹配一次。仍无 → 调一次 `list_projects`（一会话只此一次）；还没有 → 新项目：先照 `entries/x-index-abort.md` 铺 `.cbmignore`，再建图（scout 缺 `index_repository` → CLI：`codebase-memory-mcp cli --quiet index_repository --repo-path "<dir>" --name "<name>" --mode moderate`）。
2. **验鲜**：`index_status({ project })` 看 `indexed_at` / `not_indexed.files_count` / `watch.watched`。只有 `indexed_at` 明显早于当前日期且正要改这块代码才重建（`codebase-memory-mcp cli --quiet index_repository --repo-path "<root>" --mode fast`）；否则直接用。语义见 `entries/v-index-freshness.md`。
3. **路由**：按问题取下表 1 行 → 读命中的条目（只读那一条）→ 跑第一条命令。表里 `P` = 第 1 步得到的 project。

## 路由（要什么 → 条目 → 第一条命令）

| 要什么 | 条目 | 第一条命令 |
|---|---|---|
| X 在哪定义 / 哪个文件有它 | `entries/v-query-routing.md`（先看 `entries/x-graph-noise.md`） | `search_graph({ project: P, name_pattern: ".*X.*", limit: 10 })` |
| 谁调用了 X / X 调了谁 | `entries/v-query-routing.md` | `trace_path({ project: P, function_name: "X", mode: "calls", direction: "both", depth: 2 })` |
| 这个文件里有什么符号 | `entries/v-query-routing.md` | `get_file_outline({ project: P, file_path: "<repo 相对路径>" })` |
| 取某个符号的源码 | `entries/v-query-routing.md` | `get_code_snippet({ project: P, qualified_name: "<qn>", source_mode: "auto" })` |
| 参数怎么传下去 / 数据流 | `entries/v-query-routing.md` | `trace_path({ project: P, function_name: "X", mode: "data_flow", parameter_name: "<p>" })` |
| 改这里会炸到谁 | `entries/v-query-routing.md` | 缺 `detect_changes` → `codebase-memory-mcp cli --quiet detect_changes --project P --scope impact --direction inbound --depth 2` |
| 架构 / 分层 / 入口 / 循环 | `entries/v-query-routing.md` | `get_architecture({ project: P, aspects: ["packages","languages","entry_points"] })` |
| 热点 / 深循环 / 扇入扇出 | `entries/v-query-routing.md` | 缺 `query_graph` → `codebase-memory-mcp cli --quiet query_graph --project P --query 'MATCH ...'`（Cypher 模板 `references/tools.md` §8） |
| 大仓首查打偏 / 0 结果 / 架构视图缺数 | `entries/x-graph-noise.md` | `get_architecture({ project: P, aspects: ["packages","languages"] })` 先摸包名与语言 |
| 图里查不到 | `entries/v-miss-ladder.md` | `check_index_coverage({ project: P, paths: ["<file>"] })` → `index_status` → CLI `query_graph --graph missed` |
| 图是否新鲜 / 要不要重建 | `entries/v-index-freshness.md` | `index_status({ project: P })` 看 `indexed_at` 与 `watch.watched` |
| 索引 failed / aborted | `entries/x-index-abort.md` | 查项目根 `.cbmignore`；日志 `%USERPROFILE%\.cache\codebase-memory-mcp\logs\cbm-daemon.log` 搜 `pipeline.abort_reason` |
| 省 token / 换 CLI | `entries/v-token-budget.md` | `--tool-profile`（当前 scout）/ `cli --quiet` |
| 工具表里没有 query_graph / search_code / detect_changes | `entries/v-cli-fallback.md` | `codebase-memory-mcp cli --quiet <tool> --flag value` |
| 新会话上手大项目 | `entries/v-session-bootstrap.md` | 第 0–3 步 + 条目里的调用预算 |
| 项目名 / 根路径 / 嵌套关系 | `references/projects.md` | 映射表按 cwd 最长前缀匹配 |

## 缺工具的 CLI 等价（scout 档没有这些；参数名同 MCP schema，`cli <tool> --help` 列全）

```powershell
codebase-memory-mcp cli --quiet query_graph --project P --query 'MATCH (f:Function) RETURN f.qualified_name LIMIT 20'
codebase-memory-mcp cli --quiet detect_changes --project P --scope impact --direction inbound --depth 2
codebase-memory-mcp cli --quiet search_code --project P --pattern '<文本|regex>' --file-pattern '<dir>/**' --mode compact
codebase-memory-mcp cli --quiet index_repository --repo-path '<dir>' --name '<name>' --mode fast
codebase-memory-mcp cli --quiet get_graph_schema --project P --diagnostics full --limit 60
```

- 默认输出 tree 文本；要机器可读：`--json`（外层信封）或工具的 `--format json`；要写 Cypher 先 `get_graph_schema` 看可查属性。
- 传参也可用 JSON：`codebase-memory-mcp cli --quiet <tool> '<raw-json-args>'`。

## 三条硬约束（违反会得到错误结论）

1. **精确符号用 `name_pattern`，不要用 `query`** —— `query` 是 BM25，传 `GetMenuRank` 常返回 `total: 0`，会被误判成"代码不存在"。见 `entries/x-query-param.md`。
2. **`search_code` 最后用** —— 顺序是 `search_graph` / `trace_path` / `get_file_outline` / `query_graph` → 都不行才用它，且必须带窄 `file_pattern`（scout 档没有它，走 CLI）。见 `entries/x-search-code.md`。
3. **"查不到" ≠ "不存在"** —— `.sql`、模板、被排除子树永远不在图里；下结论前先走 `entries/v-miss-ladder.md`。

## 输出

- 图证据：`project` + `qualified_name` + `file_path:start_line-end_line`。
- 图外结论注明「图未收录（`check_index_coverage`: …），以下为源码结论」。
- 热点用 `in`/`out` 扇入、`complexity`、`transitive_loop_depth` 这类数值，不用形容词。
- 静默执行：不逐条解释工具参数。

## 条目格式

`entries/*.md` 沿用 `fact/` 的四字段约定：`summary`（一句话结论）/ `confidence`（`observed`|`inferred`）/ `detail`（触发条件 → 根因 → 正确做法 → 试过但不行）/ `evidence`（命令 → 输出）。前缀即判断：`x-` 封路、`v-` 可行、`q-` 未定。`references/*.md` 是字典，不是结论，没有四字段。

## 参考（按需，不预读）

| 文件 | 何时读 |
|---|---|
| `entries/*.md` | 路由命中时只读那一条 |
| `references/tools.md` | 精确参数、Cypher 属性、报错对照、MCP 连不上 |
| `references/projects.md` | 定 project、嵌套关系、索引维护 |
| `references/cheatsheet.md` | 某大项目第一次查：顶层目录、语言分布、包名、入口、噪音 |