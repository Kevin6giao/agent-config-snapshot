---
summary: 已知项目与索引维护
confidence: observed
detail: "清单会过期；冲突时以 mcpcodebase-memory-mcplistprojects({ detail: \"stats\" })（或 CLI 同名工具）为准。"
evidence: skills/codebase-memory/references/projects.md
---

# 已知项目与索引维护

清单会过期；**冲突时以 `mcp__codebase-memory-mcp__list_projects({ detail: "stats" })`（或 CLI 同名工具）为准**。
本表快照：2026-12-17，全量 15 个，下表列全 15 个（`nodes/edges` 的 `—` 表示本次没取）。

## 项目 → 根路径

| project | root_path | 分支 | 节点/边 |
|---|---|---|---|
| `deepseek-harness` | `D:/hermes/deepseek-harness` | master | 64,355 / 163,614 |
| `D-hermes-zhiwu` | `D:/hermes/zhiwu` | — | 66,922 / 139,914 |
| `security_insurance` | `D:/goadmin/security_insurance` | lwk | 30,267 / 84,702 |
| `pi-web` | `D:/hermes/work测试/Pi-Web` | main | 10,799 / 38,948 |
| `work2-prompt-bank` | `D:/hermes/work2` | — | 9,961 / 14,022 |
| `horizon` | `D:/hermes/horizon` | main | 2,978 / 13,098 |
| `dsh-purge` | `D:/hermes/dsh-purge` | — | 3,073 / 9,824 |
| `net1089-frontend` | `D:/hermes/work2/临时文件/1089/static-replica` | main | 1,684 / 6,244 |
| `viral-video-analyzer` | `D:/tools/video/viral-video-analyzer` | master | 1,482 / 2,552 |
| `pdpsu65` | `D:/hermes/work/pdpsu-65` | — | 836 / 845 |
| `pvz2cthd-reverse` | `D:/hermes/pvz2cthd-reverse` | main | 650 / 2,474 |
| `dzwy-sitestar` | `D:/hermes/work2/临时文件/dzwy/replica` | main | 74 / 126 |
| `D-hermes-ceshi-model-xray` | `D:/hermes/ceshi/model-xray` | main | — |
| `zhonghui-ai-assistant` | `D:/hermes/项目/AI智能应用/众惠保险社AI助手` | main | — |

两个容易混的：`D-hermes-zhiwu` 是 12GB 本地工作副本（含 apktool 解包树，图大、查 smali 用）；
`pvz2cthd-reverse` 是同一项目的 GitHub 干净版克隆（`Kevin6giao/pvz2cthd-reverse`，只有 `fact/` + `tools/`，
查结论与脚本入口用它更快）。`D-hermes-cheat`、`D-hermes-ceshi-model-xray` 等也是大图项目，按需 `list_projects` 查。

## 匹配 cwd 时要注意的嵌套

- `D:/hermes/work2`（`work2-prompt-bank`）**包含** `临时文件/1089/static-replica`（`net1089-frontend`）和
  `临时文件/dzwy/replica`（`dzwy-sitestar`）。cwd 落在子目录时取**最深**匹配，否则会错读父仓库。
- `D:/hermes/work` 与 `D:/hermes/ceshi` **没有**索引，只有各自的独立子目录建过图（如 `pdpsu65`）。
- 2026-11-19 快照：`D:\hermes\ceshi`（当时的会话 cwd）是空目录；`D:\hermes\DSH\DSH NEXT\resources\app`
  （当时的 implementation checkout）未建图。这类情况按 `entries/v-project-resolve.md` 处理，别硬编项目名。

## 索引维护

- **2026-12-08 起 14 个项目根全部有 `.cbmignore`**（此前只有 zhiwu、pvz2cthd-reverse 两份，且内容是从别的项目互抄的，缺全部运行时目录）。新增项目先照 `entries/x-index-abort.md` 的必备清单铺一份再建图。
- **MCP 注册落点是 `~/.dsh/profiles/desktop/cordis.patch.yml` 的 `mcp-codebase-memory` 条目**，不是 `~/.claude.json`（后者是 Claude Code 的注册点，DSH 不读）。改 `args` 后必须重启 DSH 才生效。当前该条目已加 `--tool-profile=scout`（8 工具 / 2,371 tok；默认 17 工具 / 5,199 tok）；缺的 `query_graph` / `search_code` / `detect_changes` / `index_repository` 等走 `codebase-memory-mcp cli --quiet <tool> …`（`entries/v-cli-fallback.md`），只有同一任务要反复调几十次才考虑改 `--tool-profile=analysis` 并重启 DSH。
- **不要每会话重建。** 只在 `indexed_at` 明显落后于当前日期、且正要改这块代码时重建，优先 `mode: "fast"`。
- **建图前先看项目根有没有 `.cbmignore`。** 缺了它，索引会把 2GB+ 的 APK/签名产物/运行时目录一起扫，
  并且会因为 `.playwright-cli/` 这类目录在扫描期间被写而整轮 `aborted_previous_preserved`
  —— 真因与三步定位见 `entries/x-index-abort.md`。
- 本机所有项目 `watch.watched = false`（auto-sync 只盯"当前 MCP 会话项目"），`cross_repo` 普遍 `never_run`
  —— 图不会自动跟随代码改动；需要新鲜结果就手动重建。
- 2026-08 建的老图（`deepseek-harness`、`viral-video-analyzer`）`doc_links.status: "error"`，`MENTIONS` 边缺失，
  要按 doc-comment 找代码前先 `index_repository` 重跑。
- 复刻站/一次性样本（`dzwy-sitestar`、`net1089-frontend`、`pdpsu65` 这类百来个节点）用完可 `delete_project` 清掉，
  省磁盘也省 `list_projects` 噪音。
- daemon 常驻（`--cbm-daemon-internal`）；`async` 索引与跨仓任务依赖它，别随手杀进程。
- 索引日志在 `%USERPROFILE%\.cache\codebase-memory-mcp\logs\`：`cbm-daemon.log` 是全局管线日志（含 `pipeline.abort_reason`），
  每次成功建图另有一份 `<project>-<id>.log`（`index_repository` 返回的 `logfile` 字段）。
- `.sql`、模板、被排除子树永远不在图里 —— 涉及这些文件必须回源码确认，并在回答里注明来源。
