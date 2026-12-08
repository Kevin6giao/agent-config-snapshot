---
name: "code-review-graph"
description: "基于代码知识图谱的代码审查工具，提供变更检测、影响分析、语义搜索和调用关系查询。在需要审查合并请求、分析代码变更影响、追踪调用链或搜索相关代码实体时调用。"
---

# Code Review Graph

基于 AST 解析的代码知识图谱，提供结构化的代码审查能力。本 skill 封装了 `mcp_code-review-graph` MCP 服务器的四个核心工具。

## MCP 工具映射

本 skill 提供以下能力，通过 `run_mcp` 工具调用 `server_name: "mcp_code-review-graph"` 实现：

### 1. 变更检测与审查（detect_changes_tool）

检测 git 变更，生成风险评分和优先级排序的审查指南。**这是主要的代码审查工具。**

```json
{
  "server_name": "mcp_code-review-graph",
  "tool_name": "detect_changes_tool",
  "args": {
    "base": "HEAD~1",
    "changed_files": ["path/to/file.go"],
    "include_source": false,
    "max_depth": 2,
    "repo_root": "auto-detect",
    "detail_level": "standard"
  }
}
```

**参数说明：**
| 参数 | 类型 | 默认 | 说明 |
|------|------|------|------|
| `base` | string | `HEAD~1` | Git ref，对比基准 |
| `changed_files` | string[] | auto | 变更文件列表（相对仓库根路径），留空自动检测 |
| `include_source` | boolean | false | 是否包含变更函数的源码片段 |
| `max_depth` | int | 2 | BFS 遍历的影响半径深度 |
| `repo_root` | string | auto | 仓库根路径，留空自动检测 |
| `detail_level` | string | `standard` | `standard` 完整输出，`minimal` token 高效摘要 |

### 2. 审查上下文生成（get_review_context_tool）

生成聚焦、token 高效的审查上下文。结合影响分析、源码片段和审查指南。

```json
{
  "server_name": "mcp_code-review-graph",
  "tool_name": "get_review_context_tool",
  "args": {
    "changed_files": ["path/to/file.go"],
    "max_depth": 2,
    "include_source": true,
    "max_lines_per_file": 200,
    "repo_root": "auto-detect",
    "base": "HEAD~1",
    "detail_level": "standard"
  }
}
```

### 3. 语义搜索（semantic_search_nodes_tool）

按名称、关键词或语义相似度搜索代码实体。支持向量嵌入语义搜索，回退到关键词匹配。

```json
{
  "server_name": "mcp_code-review-graph",
  "tool_name": "semantic_search_nodes_tool",
  "args": {
    "query": "函数名或关键词",
    "kind": "Function",
    "limit": 20,
    "repo_root": "auto-detect",
    "detail_level": "standard"
  }
}
```

**参数说明：**
| 参数 | 类型 | 默认 | 说明 |
|------|------|------|------|
| `query` | string | **必填** | 搜索字符串，匹配节点名称 |
| `kind` | string | null | 可选的实体类型过滤：`File`、`Class`、`Function`、`Type`、`Test` |
| `limit` | int | 20 | 最大结果数 |
| `provider` | string | `local` | 嵌入提供者：`local`(默认)、`openai`、`google`、`minimax` |
| `model` | string | null | 嵌入模型，必须与 embed 时使用的模型匹配 |

### 4. 图查询（query_graph_tool）

运行预定义的图查询来探索代码关系。

```json
{
  "server_name": "mcp_code-review-graph",
  "tool_name": "query_graph_tool",
  "args": {
    "pattern": "callers_of",
    "target": "FunctionName",
    "repo_root": "auto-detect",
    "detail_level": "standard",
    "max_results": 100
  }
}
```

**支持的查询模式（pattern）：**

| 模式 | 说明 |
|------|------|
| `callers_of` | 查找调用目标函数的函数 |
| `callees_of` | 查找目标函数调用的函数 |
| `imports_of` | 查找目标导入的内容 |
| `importers_of` | 查找导入目标文件的文件 |
| `children_of` | 查找文件或类中包含的节点 |
| `tests_for` | 查找目标的测试 |
| `inheritors_of` | 查找继承目标的类 |
| `triggers_of` | 查找调度器或其他触发器调用的方法 |
| `triggered_by` | 查找触发目标方法的调度器 |
| `publishers_of` | 查找发布事件的函数 |
| `listeners_of` | 查找监听事件的函数 |
| `handlers_of` | 查找处理端点的函数 |
| `endpoints_for` | 查找函数处理的端点 |
| `file_summary` | 获取文件中所有节点 |

## 使用场景

### 场景 1：审查合并请求/代码变更

**推荐使用 `detect_changes_tool`**，它会自动检测 git diff，分析受影响函数和测试覆盖缺口，返回风险评分和优先级排序的审查项。

如果需要更精简的上下文，可以使用 `get_review_context_tool`。

### 场景 2：追踪函数调用关系

使用 `query_graph_tool` 配合 `callers_of`/`callees_of` 模式，追踪目标函数的调用链。

### 场景 3：搜索相关代码实体

当需要按名称或功能搜索代码实体时，使用 `semantic_search_nodes_tool`。

### 场景 4：理解文件内部结构

使用 `query_graph_tool` 配合 `file_summary` 模式，快速了解一个文件中的所有节点。

## 注意事项

1. `detect_changes_tool` 运行 `git diff` 子进程和 BFS 遍历，大型仓库可能需要几秒
2. `semantic_search_nodes_tool` 的向量嵌入需要预先运行 `embed_graph_tool`（在当前 MCP 配置中可能未启用嵌入功能，会回退到关键词匹配）
3. 所有工具都会自动检测仓库根路径，一般无需手动指定 `repo_root`
4. 如果 `.codegraph/` 目录不存在，MCP 服务器会返回"not initialized"，需要先初始化
