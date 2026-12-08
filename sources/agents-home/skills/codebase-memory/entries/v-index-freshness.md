---
summary: auto_watch 只跟"当前 MCP 会话的项目"，其余项目 watch.watched=false 是快照；判断重建看 indexed_at 与 not_indexed，不要看配置开关
confidence: observed
detail: 触发条件：想知道手上的图是不是最新的。根因：`config list` 里 `auto_watch=true`、`watcher_enabled=true` 看着像"全都跟着改"，实际 `index_status` 对非当前会话项目返回 `watch.watched:false` / `reason:"not_session_project"` —— 一次建 15 个项目的图，除当前对话这个，其余全是那天的快照。正确做法：①判据只看 `index_status({ project })` 的 `indexed_at`，明显早于当前日期且正要改这块代码才 `index_repository({ mode: "fast" })`；②`watch_non_git=false` 时非 git 项目（D-hermes-cheat、pdpsu65、static-replica）连"当前项目"也不会自动跟，别指望；③`doc_links.status` 为 error 的老图（2026-08 建的 deepseek-harness、viral-video-analyzer）MENTIONS 边缺失，按 doc-comment 找代码前必须重建；④`cross_repo` 普遍 never_run，跨仓链路要显式跑一次。试过但不行：①靠 config 里的 auto_watch 判断新鲜度——它不决定非会话项目；②每会话无脑重建——最贵的动作，且大图重建期间会撞 x-index-abort 的写入窗口；③只在文档里记"我建过图"——图会静默漂移，判据必须是 indexed_at。
evidence: $ index_status D-hermes-zhiwu → indexed_at 2026-12-07T04:05:59Z、watch:{watched:false, reason:"not_session_project", hint:"Auto-sync watches only the active MCP session's project"}；$ config list → auto_index=false, auto_watch=true, watcher_enabled=true, watch_non_git=false；$ projects.md 记录 2026-08 老图 doc_links.status:"error"
---
