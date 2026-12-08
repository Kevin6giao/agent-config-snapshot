---
name: "codebase-memory"
description: "Codebase Memory MCP — 代码知识图谱技能。基于 AST 解析构建代码知识图，支持跨文件调用追踪、架构分析、数据流追踪。当需要：①查找函数/类/路由的定义和调用关系；②分析架构和模块依赖；③追踪数据流和调用链路；④理解项目整体结构时，应优先调用此技能而非 grep/glob。"
---

# Codebase Memory MCP (代码知识图谱)

> **DSH 适配（本地安装版必读）**
> 本会话的 MCP 客户端是 `@deepseek-ai/dsh-mcp-client`，没有 `run_mcp` 这个网关工具。
> 下面所有 `run_mcp("mcp_codebase-memory-mcp", "<tool>", {...})` 的写法，在 DSH 里等价于
> 直接调用原生的 `mcp__codebase-memory-mcp__<tool>` 工具，参数对象原样传：
> `run_mcp("mcp_codebase-memory-mcp", "search_graph", {project, query})`
> → `mcp__codebase-memory-mcp__search_graph({project, query})`。
> 如果工具列表里看不到 `mcp__codebase-memory-mcp__*`，说明 MCP 服务器没连上（检查
> `~/.dsh/profiles/desktop/cordis.patch.yml` 里的 `mcp-codebase-memory` 行并重启 DSH）。

该技能封装了 `mcp_codebase-memory-mcp` 的所有工具，通过 `run_mcp` 调用 `server_name="mcp_codebase-memory-mcp"`。

## 快速开始

首次使用需要先索引仓库：

```json
run_mcp("mcp_codebase-memory-mcp", "index_repository", {
  "repo_path": "<项目绝对路径>",
  "mode": "moderate",     // full=完整, moderate=适度, fast=快速
  "name": "<项目名>"
})
```

> 索引完成后，后续查询无需重复索引。如果代码有变更需要重新构建索引。
>
> **本项目（`security_insurance`，`D:/goadmin/security_insurance`）已完成索引**：13969 节点 / 42590 边，状态 `ready`。
> 直接查即可，**不要每次会话都重跑 `index_repository`**；万不得已需要重建时才用 `mode:"fast"`。

## 工具清单及使用场景

### 1. `index_repository` — 索引仓库到知识图谱

- **mode 选项**：`full`（完整，含语义相似度）/ `moderate`（适度，推荐）/ `fast`（快速，不含语义）/ `cross-repo-intelligence`（跨项目路由匹配）
- **persistence**：设为 `true` 可生成 `.codebase-memory/graph.db.zst` 供团队共享
- **repo_path**：传入项目绝对路径

### 2. `search_graph` — 搜索代码知识图谱【高频】

**优先于 grep/glob 使用**。三种搜索模式可组合：

| 模式 | 参数 | 说明 |
|------|------|------|
| BM25 全文搜索 | `query` | 自然语言搜索（如 `"update settings"`），含驼峰分词 |
| 名称模式匹配 | `name_pattern` | 正则匹配（如 `".*Handler$"`） |
| 语义向量搜索 | `semantic_query` | 数组形式（如 `["send","publish"]`）跨词汇搜索 |

**过滤参数**：`label`（Function/Method/Route等）、`file_pattern`、`relationship`
**分页**：用 `limit` + `offset` 控制，当 `has_more = true` 时继续翻页

> **重要**：想按精确符号名（如 `GetMenuRank`）定位时，**用 `name_pattern: ".*MenuRank.*"`，不要用 `query`**。
> 实测 BM25 `query` 传精确符号名常返回 `total: 0`，会误导你以为代码不存在，然后白跑一次慢速 `search_code`。

### 3. `query_graph` — Cypher 查询【高级】

执行 Cypher 查询进行复杂多跳模式分析。例如：

```cypher
MATCH (f:Function) WHERE f.transitive_loop_depth >= 3 
RETURN f.qualified_name, f.transitive_loop_depth 
ORDER BY f.transitive_loop_depth DESC
```

### 4. `trace_path` — 追踪代码路径

| 模式 | 说明 |
|------|------|
| `calls` | 追踪调用关系（调用者/被调用者） |
| `data_flow` | 追踪数据流（含参数值传播） |
| `cross_service` | 跨服务追踪（通过 HTTP/异步路由） |

- `direction`: `inbound`（谁调用我）/ `outbound`（我调用谁）/ `both`
- `depth`: 追踪深度（默认3层）
- `risk_labels`: 添加风险分类标签

### 5. `get_code_snippet` — 获取源码片段

先用 `search_graph` 找到 `qualified_name`，再传入此工具获取源码。可配合 `include_neighbors` 查看相邻符号。

### 6. `get_graph_schema` — 查看图谱结构

获取当前知识图谱的节点标签和边类型概览。

### 7. `get_architecture` — 架构概览

获取高层次架构视图：包结构、服务依赖、模块聚类（Leiden社区检测）、入口点等。

- `path`: 限定到某个子目录范围
- `aspects`: 选择要查看的方面（all/overview/structure/dependencies/routes 等）

### 8. `search_code` — 图增强代码搜索【慢，最后手段】

**⚠️ 实测单次耗时约 16 秒**（内部先跑 grep 再走图谱去重），`elapsed_ms > 5000` 时它会自己报警。
**只有在 `search_graph` / `query_graph` / `trace_path` 都查不到时才用**，否则一律走上面的快路径（毫秒级）。

- 必填参数是 `pattern`（正则文本），**不是 `query`**——传错会直接报 `pattern is required`。
- 用时必须带窄 `file_pattern` 限定目录，例如 `file_pattern: "security_insure_server/app/bussiness/**"`。
- mode 可选 `compact`（仅签名）/ `full`（含源码）/ `files`（仅文件列表）。

### 9. `detect_changes` — 变更影响面（blast radius）【改代码前必用】

把 git diff 映射到"爆炸半径"：解析变更文件里定义的符号，再做一次多源图遍历得到传递影响集。

```
run_mcp("mcp_codebase-memory-mcp", "detect_changes", {
  "project": "security_insurance",
  "scope": "impact",      // files=只看变更文件; impact=含传递影响集(默认)
  "direction": "inbound", // inbound=谁会被我影响(默认); outbound=我依赖谁; both
  "depth": 2,
  "limit": 200
})
```

返回 `changed_files` / `seed_symbols` / `impacted_total`（精确值）/ `impacted`（按 hop 由近到远）/ `impacted_modules`（模块汇总）。
**改代码前用它替代"grep 一圈找调用方"**，一次调用拿到完整影响面。

### 10. `check_index_coverage` — 索引覆盖度校验

**对不存在的结果下结论之前必须调用**（被整份跳过的文件不会出现在普通图查询结果里，容易误判"代码不存在"）。

```
run_mcp("mcp_codebase-memory-mcp", "check_index_coverage", {
  "project": "security_insurance",
  "paths": ["security_insure_ui/dashboard_3d_threejs.html"],
  "scopes": ["security_insure_ui/src"]
})
```

`paths` 与 `scopes` 至少给一个，否则直接报错。返回 `status`（`no_recorded_issue` / `excluded` / 解析错误区间）+ `freshness` + `indexed_at`。
**`indexed_at` 明显早于当前日期时，先重跑索引再采信图查询结果。**

## 决策树（何时调用本技能）

```
用户问「XX函数在哪里定义的」                    → search_graph
用户问「XX函数被谁调用了/调用了什么」            → trace_path
用户问「这个项目的架构是什么样的」               → get_architecture
用户问「数据是怎么从A流到B的」                   → trace_path(data_flow)
用户问「跨服务调用链路」                         → trace_path(cross_service)
用户问「代码中哪些地方有复杂循环/性能热点」      → query_graph(Cypher)
改代码前想知道「会影响到谁」                     → detect_changes
查不到某文件/符号，怀疑没被索引                   → check_index_coverage
需要找到某个符号的源代码                         → search_graph → get_code_snippet
需要对代码进行图增强搜索                         → search_code（慢，最后手段）
首次使用或代码有重大变更                          → index_repository（本项目已索引，勿重复执行）
```

## 调用示例

### 示例1：按名字定位符号（推荐写法）

```
run_mcp("mcp_codebase-memory-mcp", "search_graph", {
  "project": "security_insurance",
  "name_pattern": ".*GetMenuRank.*",
  "limit": 10
})
```

### 示例2：追踪调用链

```
run_mcp("mcp_codebase-memory-mcp", "trace_path", {
  "project": "security_insurance",
  "function_name": "Login",
  "direction": "both",
  "depth": 2,
  "mode": "calls"
})
```

### 示例3：查看架构

```
run_mcp("mcp_codebase-memory-mcp", "get_architecture", {
  "project": "security_insurance",
  "aspects": ["overview", "clusters"]
})
```

> **注意**：调用时 `server_name` 固定为 `"mcp_codebase-memory-mcp"`，所有参数放入 `args` 对象。`project` 参数需要替换为实际的项目名称（即索引时指定的 `name`）。
