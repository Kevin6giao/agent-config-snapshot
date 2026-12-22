---
summary: 查不到的固定五步阶梯，走完才允许说"没有"；.sql/模板/被排除子树永远不在图里
confidence: observed
detail: 触发条件：search_graph / trace_path 返回 0 或明显缺项。根因：图只收录解析成功的源码符号，`.sql`、模板、配置文件、被 `.cbmignore` 与内置 skip-list 排除的子树、解析失败的变态文件（全角/控制字符文件名）都不在；把"图里没有"等同于"项目里没有"是最常见的错结论。正确做法按顺序：①`check_index_coverage({ project, paths: ["<那个文件>"] })` 看 status / freshness；②`index_status({ project })` 看 indexed_at 与 not_indexed.files_count；③`query_graph({ project, graph: "missed" })` 拿未索引文件树（是文件树不是代码；scout 缺 → CLI `codebase-memory-mcp cli --quiet query_graph --project <P> --graph missed --query '<cypher>'`，`--query` 必填）；④确认文件真的没入图 → 读源码 + 重建（`codebase-memory-mcp cli --quiet index_repository --repo-path <root> --mode fast`）后再查；⑤仍无 → `search_code` 带窄 file_pattern 兜底。回答里必须注明"图未收录（check_index_coverage: …），以下为源码结论"。判据：indexed_at 明显早于当前日期且正要改这块代码才重建，不要每会话重建。试过但不行：①step 1 没跑就下"不存在"结论；②拿 missed 文件树当代码内容引用（它只有路径）；③直接全量重建代替定位问题——先看 v-index-freshness 的 watch 语义。
evidence: $ index_status D-hermes-zhiwu → not_indexed.files_count:125 / dirs_count:12、parse_unusable 4 个（如 dec175f/smali_classes2/cd/̗̖̖̗̗̙.smali whole_file:true）、parse_partial 823、watch.watched:false reason:not_session_project
---
