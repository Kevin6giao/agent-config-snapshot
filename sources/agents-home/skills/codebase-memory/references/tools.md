---
summary: 工具与参数参考（只在需要精确参数时读）
confidence: observed
detail: 正常代码任务用 SKILL.md 的「路由」表就够了，本文件是字典，不是流程。
evidence: skills/codebase-memory/references/tools.md
---

# 工具与参数参考（只在需要精确参数时读）

正常代码任务用 `SKILL.md` 的「路由」表就够了，本文件是字典，不是流程。
本文件里的工具参数同样适用于 CLI（`codebase-memory-mcp cli --quiet <tool> --flag value`，参数名把下划线换成连字符）；scout 档没注册的工具（index_repository / query_graph / search_code / detect_changes / get_graph_schema / compare_graphs / ingest_traces / manage_adr / delete_project）一律走 CLI。

## 连不上 / 本机事实

工具列表里没有 `mcp__codebase-memory-mcp__*` ＝ MCP server 没接上（不要误判成"项目没索引"）：
查 `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml` 里的 `mcp-codebase-memory` 条目
（serverName `codebase-memory-mcp`、stdio、command `codebase-memory-mcp`、toolCallTimeoutMs 60000），重启 DSH。
MCP 缺席期间 CLI 照跑（同机实测 `codebase-memory-mcp cli --quiet index_status '{"project":"dsh-purge"}'` 3.7 s）：
`codebase-memory-mcp cli --quiet <tool> --flag value` 或 `codebase-memory-mcp cli --quiet <tool> '<json>'`，工具名与 MCP 同名。

| 项 | 值 |
|---|---|
| 版本 | codebase-memory-mcp **0.13.0**（2026-12-17 `--version`；Go 单文件 exe） |
| 安装 | `%USERPROFILE%\AppData\Local\Programs\codebase-memory-mcp\codebase-memory-mcp.exe` |
| 进程模型 | 一个 daemon `--cbm-daemon-internal` 常驻承载图谱；每个 DSH 会话一个 stdio 子进程连过去。daemon 挂了图仍持久化，但 `async` 索引会中断 |
| 工具数 | 17 个，另加 MCP 资源接口 |

## 耗时分层

| 档位 | 工具 |
|---|---|
| 快（毫秒） | `search_graph` `get_file_outline` `get_code_snippet` `trace_path` `list_projects` `index_status` `get_graph_schema` `check_index_coverage` `compare_graphs` `delete_project` `manage_adr` |
| 中 | `query_graph`（宽度相关）、`get_architecture`（首次算聚类偏慢）、`detect_changes`（diff 大时被 output_budget 截断） |
| 慢 | `search_code`（≈16 s）、`ingest_traces`（写多）、`index_repository`（分钟级） |

## 1. `list_projects`

```text
list_projects({ detail: "stats", limit: 50 })   // identity=只名字; stats=含节点/边/库大小/分支
```

不确定 `project` 填什么时先调它；项目清单见 `projects.md`。

## 2. `index_status` — 项目健康度

```text
index_status({ project: "security_insurance", diagnostics: "summary" })
```

| 字段 | 含义 / 处理 |
|---|---|
| `status` | `ready` 才可用 |
| `nodes` / `edges` / `indexed_at` | 图规模与生成时间 |
| `parse_partial` | 解析不完整文件（`.sql`、模板）；**count 可信，files 常被截断** |
| `skipped` / `not_indexed` | 跳过 / 未入图，`not_indexed.files_count` 是"图里查不到"的主要来源 |
| `doc_links` | `status: "error"` ＝ 该索引早于 doc-comment 链接功能，`MENTIONS` 边缺失，只能重跑补齐 |
| `cross_repo` | `never_run` ＝ 没跑过跨仓，`trace_path(cross_service)` 拿不到链路 |
| `watch` | `false` / `not_session_project` ＝ 不会自动同步代码改动 |

## 3. `index_repository` — 建图 / 重建

```text
index_repository({ repo_path: "D:/path/to/repo", name: "<项目名>", mode: "moderate" })
index_repository({ repo_path: "...", async: true })     // 长任务后台跑
index_repository({ repo_path: "...", status: true })    // 只查进度，不重建
```

| mode | 用途 | 代价 |
|---|---|---|
| `fast` | 只要定义/调用/文件结构，**刷新旧图首选** | 最小 |
| `moderate` | 默认推荐，含部分语义 | 中 |
| `full` | 全量语义（`SIMILAR_TO` / `SEMANTICALLY_RELATED`） | 最大，64k 节点级数分钟 |
| `cross-repo-intelligence` | 跨项目路由/服务链接，配 `target_projects: ["*"]` | 需先有单仓索引 |

- `persistence: true` 额外写 `.codebase-memory/graph.db.zst`（团队共享）。
- `async` 需要 daemon 活着；一次性 CLI 场景会拒绝，先 `daemon start`。

## 4. `search_graph` — 定位符号【最高频】

```text
// A. 知道名字片段（首选）
search_graph({ project: "security_insurance", name_pattern: ".*MenuRank.*", limit: 10 })

// B. 自然语言找功能
search_graph({ project: "security_insurance", query: "update sys config", label: "Method" })

// C. 跨词汇语义找（仅 full 索引的项目有货）
search_graph({ project: "deepseek-harness", semantic_query: ["publish", "send"], limit: 20 })

// D. 正则限定 qn / 文件
search_graph({ project: "security_insurance", qn_pattern: ".*\\.app\\.bussiness\\..*",
               file_pattern: "security_insure_server/app/bussiness/**", label: "Method" })
```

可组合：`query` / `name_pattern` / `qn_pattern` / `semantic_query`（数组）/ `label`（Function·Method·Class·Struct·Interface·Route·File·Module·Folder·Section·Variable·Field·Table·Process·EnvVar·Package·Resource…）/ `file_pattern` / `relationship` / `include_connected` / `exclude_entry_points` / `min_degree` / `max_degree` / `limit`+`offset` / `detail: "ids"`。

返回按 `qn_prefix` 分组并给 `qn_rule`（`qn = qn_prefix == "" ? name : qn_prefix + "." + name`）。
每行含 `label` / `lines` / `in` / `out`；`in`/`out` 大即热点。`has_more: true` 用 `next_offset` 翻页。

## 5. `get_code_snippet` — 取源码

```text
get_code_snippet({ project, qualified_name: "pkg.mod.Func" })
get_code_snippet({ project, qualified_name: "...", source_mode: "full", start_line: 75, max_lines: 60 })
```

- `source_mode`：`auto`（默认，≥200 行容器只给成员大纲）/ `full`（整份）/ `outline`（只看成员）。
- 大文件用 `start_line` + `max_lines`（≤500）；`member_limit` / `member_offset` 翻成员。
- `include_neighbors: true` 带邻居符号；出现 `coverage_note` 即有缺口，别当全文。

## 6. `get_file_outline` — 单文件声明大纲（比 read 快）

```text
get_file_outline({ project, file_path: "security_insure_server/common/middleware/handler/auth.go" })
// 过滤 labels: ["Function","Method","Struct"]，分页 limit/offset
```

返回 `cols: [name, label, lines, qn]`，`total` 精确。改某文件前先看 outline，省掉整文件 read。
`file_path` 必须是仓库相对路径（大小写敏感）。

## 7. `trace_path` — 调用链 / 数据流 / 跨服务

```text
trace_path({ project, function_name: "ReadRawBodyForLogin", mode: "calls", direction: "inbound", depth: 2 })
```

| 参数 | 取值 |
|---|---|
| `mode` | `calls`（默认）/ `data_flow`（可加 `parameter_name`）/ `cross_service`（需先跑 cross-repo）/ `topology`（Resource/Route→控制器）/ `deploy`（CI/脚本→部署）/ `run`（Service→镜像/Dockerfile/程序/env） |
| `direction` | `inbound`（谁依赖我）/ `outbound` / `both` |
| `depth` | 1–15，默认 3；>4 通常噪音过多 |
| 其它 | `edge_types`（如 `["CALLS","HTTP_CALLS"]`）/ `include_tests`（默认排除）/ `include_evidence`（resolver 置信度）/ `risk_labels` / `limit` / `cursor` |

返回按 `qn_prefix` 分组，行是 `[name, hop]`（inbound 在 `callers`，outbound 在 `callees`），并给精确 `callers_total`。
翻页带 `cursor`，**其它参数必须保持不变**。

## 8. `query_graph` — Cypher

```text
query_graph({ project, max_rows: 20, query: `
  MATCH (f:Function)
  WHERE f.complexity >= 20 AND f.is_test = false
  RETURN f.qualified_name AS qn, f.complexity AS cx, f.transitive_loop_depth AS loop
  ORDER BY cx DESC LIMIT 20` })
```

返回 `columns` / `rows` / `total`（`total_relation` 为 `eq` 或下界）/ `truncated` + `truncation_reason`；大结果用 `cursor` 续页。

**可查属性**（`get_graph_schema(diagnostics="full")` 列全量）：

- 函数/方法：`complexity` `cognitive` `loop_count` `loop_depth` `transitive_loop_depth` `max_access_depth` `alloc_in_loop` `linear_scan_in_loop` `recursion_in_loop` `self_recursive` `unguarded_recursion` `param_count` `param_types` `return_type` `signature` `importance` `is_entry_point` `is_exported` `is_test` `lines` `start_line` `end_line` `docstring` `variants`
- 文件：`change_count` `last_modified` `extension` `declares_build`
- 类/结构：`base_classes`；模块：`http_client` `image_files`；变量：`http_client`
- 通用：`name` `qualified_name` `file_path` `start_line` `end_line`

热点模板：

```cypher
MATCH (f:Function) WHERE f.is_test = false AND f.transitive_loop_depth >= 3
RETURN f.qualified_name AS qn, f.transitive_loop_depth AS loop, f.complexity AS cx
ORDER BY loop DESC, cx DESC LIMIT 30
```

```cypher
MATCH (f) WHERE f.alloc_in_loop = true AND f.is_test = false
RETURN f.qualified_name AS qn, f.file_path AS file, f.start_line AS line LIMIT 50
```

`graph: "missed"` 返回**未索引的文件树**（不是代码）。

## 9. `get_architecture` — 架构视图

```text
get_architecture({ project, aspects: ["overview","packages","entry_points","routes"] })
get_architecture({ project, path: "security_insure_server/app/bussiness", aspects: ["structure","hotspots"] })
```

`aspects`：`overview`（省略 file_tree）/ `all` / `structure` / `dependencies` / `routes` / `languages` / `packages` / `entry_points` / `hotspots` / `boundaries` / `layers` / `file_tree` / `clusters`（Leiden 社区）/ `cycles`（循环依赖，需主动开）/ `system_structure`（单独用，不能带 path；配 `include_behavior_evidence: true`）。省略 `aspects` 默认 `languages`+`packages`+`entry_points`。

返回键：`node_labels` / `edge_types` / `languages`（`cols+rows`）、`packages`（name·nodes·fan_in·fan_out）、`entry_points`（qn·file）、`routes`（method·path·handler，method 可能为空）、`hotspots`（qn·fan_in 倒序）、`boundaries`（from·to·calls，判分层穿透）、`layers`（api/core/internal/entry + 理由）、`clusters`（id·label·members·cohesion·top_nodes·packages·edge_types）。

`clusters` / `cycles` 这类计算型 aspect 返回 pending job，**先轮询**再读；`expected_generation` 锁定索引代；
`entry_node_id` + `target_node_id` 可让它们算两点间路径。

## 10. `detect_changes` — 影响面

```text
detect_changes({ project, scope: "impact", direction: "inbound", depth: 2, limit: 200 })
detect_changes({ project, since: "HEAD~1", scope: "files" })
detect_changes({ project, base_branch: "origin/develop", changed_limit: 50 })
```

| 参数 | 说明 |
|---|---|
| `scope` | `files` / `impact`（默认，含传递影响集）/ `tests` |
| `direction` | `inbound`（默认）/ `outbound` / `both` |
| `depth` / `fixpoint` | 层数 / 走到闭包 |
| `seeds: "list"` | 列出变更种子符号（`seed_filter: "product"` 排测试） |
| `via: true` | 输出 `via_qn` / `via_edge`，看清由哪个调用连上 |
| 分页 | `changed_*` / `impact_*` / `seed_*` / `module_*` 各自 `limit`+`offset`+`cursor` |

**坑**：默认 base 是 `origin/HEAD`/`main`。分支偏离 master 很多的项目（如 `security_insurance` 的 `lwk`）会算出 `changed_total: 3461`、`seed_symbols: 15469`，直接吃满 `max_output_bytes` → `truncation_reason: "output_budget"`、`changed_returned: 0`。对策：`since="HEAD~1"` 或 `scope: "files"` 缩范围，必要时提高 `max_output_tokens`。

## 11. `check_index_coverage`

```text
check_index_coverage({ project, paths: ["a/b/c.go"], scopes: ["pkg/sub"] })
```

`paths` 与 `scopes` **至少给一个**，否则报错。

| 返回 | 含义 |
|---|---|
| `status` | `no_recorded_issue` / `known_gaps` / `excluded` / 解析错误区间 |
| `freshness` | `fresh` / `metadata_changed` / 更旧 |
| `recommended_action` | 如 `read_source_and_reindex` —— 照做 |
| `metadata.ignored_files_total` | 被跳过文件数（如 `.sql`），永远查不到 |
| `entries[].kind` | `parse_partial`（附 `ranges`）/ `not_indexed_dir`（`detail: excluded subtree`） |
| `caveat` | 原文提醒：`no_recorded_issue` **不等于**完整 |

## 12. `search_code` — 图增强文本搜索【慢】

```text
search_code({ project, pattern: "ReadRawBodyForLogin",
              file_pattern: "security_insure_server/common/middleware/handler/**",
              mode: "compact", limit: 10 })
```

- 必填是 **`pattern`**（`regex: true` 开正则），不是 `query`；传 `query` 报 `pattern is required`。
- 必须带窄 `file_pattern` / `path_filter`，否则全库扫。
- `mode`：`compact`（签名）/ `full`（含源码，`source_max_lines` 控制）/ `files`（只文件列表）。
- `raw_limit` / `raw_offset` / `context` 控上下文；`elapsed_ms > 5000` 会自报警。

## 13. `get_graph_schema`

```text
get_graph_schema({ project, diagnostics: "full", limit: 60 })
```

不带 `diagnostics` 只给 label/edge 计数；带 `full` 才列每类节点的可查属性（写 Cypher 前必查）。
`limit` 要 ≥ 节点 label 数 + 边类型数（`security_insurance` 共 51 项），否则 `edge_types` 为空——不是没有边。

## 14. `ingest_traces` — 运行时调用写回图谱

```text
ingest_traces({ project, label: "pytest 2026-11-06", traces: [
  { path: ["pkg.A", "pkg.B", "pkg.C"], count: 12 },
  { caller: "pkg.A", callee: "pkg.D" }
]})
```

`path` 为 2–256 个 qualified name（相邻 caller→callee），或直接给 `caller`/`callee`。
两端都在图里才写入；返回 `unresolved`（≤10）用于改名纠错。按 `label` 累积并整体过期。

## 15. `compare_graphs`

```text
compare_graphs({ base_project: "security_insurance", target_project: "security_insurance-lwk" })
```

确定性差分：target 独有新增、base 独有的删除，各带精确总数与截断原因。

## 16. `manage_adr`

```text
manage_adr({ project, mode: "outline" })      // 默认，只看目录
manage_adr({ project, mode: "get" })
manage_adr({ project, mode: "update", content: "<完整 markdown>" })
manage_adr({ project, mode: "set_sections", section_updates: { "架构总览": "…" } })  // 幂等
```

`get_graph_schema` / `get_architecture` 返回 `adr_present: false` 即在提示还没有 ADR。
架构结论用 `set_sections` 落盘，跨会话省掉重跑 `get_architecture(all)`。

## 17. `delete_project`

```text
delete_project({ project: "pdpsu65" })
```

只删图，不动源码。

## 报错对照

| 报错片段 | 原因 | 修法 |
|---|---|---|
| `project not found or not indexed` | `project` 传了路径/目录名，或没建过 | `list_projects` 取真名；真没建就 `index_repository` |
| `pattern is required` | 给 `search_code` 传了 `query` | 改 `pattern` |
| `paths` 与 `scopes` 至少给一个 | `check_index_coverage` 空参 | 给 `paths` 或 `scopes` |
| `truncation_reason: "output_budget"` | 结果过大被截断（`changed_returned: 0` 同） | 缩 `since`/`depth`/`limit`，或提高 `max_output_tokens` |
| `edge_types: []`（`get_graph_schema`） | `limit` 小于节点 label 数 | `limit` 加到 60+ |
| `total: 0`（`search_graph(query=精确名)`） | BM25 对精确符号名不友好 | 换 `name_pattern` |
| `doc_links.status: "error"` | 索引早于 doc-comment 链接功能 | 重跑 `index_repository` |
| `cross_repo.status: "never_run"` | 没跑跨仓 | `index_repository(mode="cross-repo-intelligence", target_projects=["*"])` |
| `watch.watched: false` | 不是当前 MCP 会话项目 | 需要新鲜结果就手动重建 |
