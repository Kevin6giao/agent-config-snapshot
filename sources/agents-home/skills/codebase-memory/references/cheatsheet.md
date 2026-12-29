---
summary: 查询速查（按项目）
confidence: observed
detail: 写这张表的目的：消掉每个项目第一次查都要摸参数的代价。每个项目记四件事——顶层目录形态（决定 filepattern 怎么写）、包/模块名（决定收窄到哪）、语言分布（决定噪音从哪来）、入口位置（决定从…
evidence: skills/codebase-memory/references/cheatsheet.md
---

# 查询速查（按项目）

写这张表的目的：**消掉每个项目第一次查都要摸参数的代价**。每个项目记四件事——顶层目录形态（决定 `file_pattern` 怎么写）、包/模块名（决定收窄到哪）、语言分布（决定噪音从哪来）、入口位置（决定从哪读起）。

`file_pattern` 只认**目录前缀**，写 `packages/client/**` 有效，写 `packages/**/*.ts` 返回 0（见 `entries/x-graph-noise.md`）。

## deepseek-harness（`D:/hermes/deepseek-harness`，64,355 节点 / 163,614 边，2026-12-08 重建）

| 项 | 值 |
|---|---|
| 顶层 | `apps/` `packages/` `native/` `python/` `snapshots/` `website/` `.agents/` |
| 语言 | TypeScript 2,014 · YAML 1,397 · CSS 122 · SQL 62 · Python 15 · C++ 2 |
| 包（节点数） | client 4,360 · experimental 2,352 · api 1,055 · web 692 · llm 672 · session 642 · subagent 604 · typert 533 · extensions 522 · core 428 · test-support 422 · session-query 374 · sdk 335 · fs 304 · context 231 |
| 入口 | `apps/cli/src/{args,dump-config,plugin,process-shutdown,profile-boot}.ts`、`apps/web/src/node-module-stub.ts`、`.github/issue-management/policy.mjs` |
| 噪音 | `snapshots/**` 曾占 **4,318 个符号（全项目 6.7%）**，已写进 `.cbmignore`；`.agents/notes/**` 是设计笔记（Module 符号），查源码时用 `label` 挡掉 |

可直接用的查询：

```text
# 客户端某类
search_graph({ project:"deepseek-harness", file_pattern:"packages/client/**", label:"Class", name_pattern:".*Controller.*" })
# 核心包某函数
search_graph({ project:"deepseek-harness", file_pattern:"packages/core/**", label:"Function", name_pattern:".*MCP.*" })
# CLI 入口场景
get_file_outline({ project:"deepseek-harness", file_path:"apps/cli/src/args.ts" })
```

## 其余项目

按同一模板补（跑一次 `get_architecture({ aspects: ["packages","languages","entry_points"] })` 就有全部字段）：
`D-hermes-zhiwu`（66,922 节点，APK 逆向，smali 为主）、`security_insurance`（30,267 节点，Go）、`pi-web`、`work2-prompt-bank`、`D-hermes-cheat`（175,000 节点 / 387 MB，全机最大）。

`D-hermes-cheat` 是唯一需要单列的：图太大，模糊检索的噪音会更多，第一次查之前先按上面 deepseek-harness 的方式确认它的 `snapshots`/资源目录是否也需要进 `.cbmignore`。
