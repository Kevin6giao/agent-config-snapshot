# agent-config-snapshot

DSH（DeepSeek Harness）桌面端 + trae-cn + 全局 `~/.agents` 的配置快照，用于换机还原。

快照 ID `20261229-180348`。**2987 个文件 / 7.92 MB**（不含 DSH 插件本体）。

## 目录

```
sources\
├─ dsh-home\               DSH 根配置：prompt-inject.md、desktop-*.json、unlag-switches.json、opencode-go-normalizer.mjs
├─ dsh-storages\           workspace.json（工作区列表）、message_feedback.json
├─ dsh-profile-desktop\    cordis.patch.yml（MCP / 插件 / 模型全在这）、package.json、pnpm-lock.yaml、.dsh-market\state.json
├─ dsh-profile-headless\   同结构 cordis 配置
├─ dsh-profile-web\        同结构 cordis 配置
├─ dsh-agent-presets\      redteam preset：agent.cordis.yml、anchor-gate.mjs、preset.yml
├─ dsh-redteam\            skills\ 23 个 skill + config.json + preset-declare.json + setup.sh
├─ dsh-payload-variants\   pl-*.md 六个提示词变体 + variants.json + snapshots\
├─ agents-home\            AGENTS.md、memory\（BRIEF / INDEX / MEMORY / entries / export）、skills\ 19 个、styles\concise.md
├─ trae-cn\                installed-plugins.json、plugin-config.json、skill-config.json、memory-config.json、argv.json、hooks.json
├─ trae-skills\            13 个用户 skill
├─ trae-mcps\              11 个 MCP server 的登记目录（s_*）
├─ trae-memory\            projects\ 2 + user_profile.md
├─ trae-user-rules\        rule-*.md
├─ trae-commands\          自定义命令
└─ trae-permission\        global.json + work\
RESTORE.md                 还原步骤（按源逐条列出映射）
```

`sources\<源名>\` 覆盖回同名目标路径即可（映射见 `RESTORE.md` 的「方式 B」）。

## 本仓库做过脱敏

| 处理 | 对象 |
|---|---|
| 删除 | `dsh-home\.credentials.yaml`、`trae-cn\trae-jwt-token`（明文凭据） |
| 替换 `<GITLAB_TOKEN>` | `dsh-profile-desktop\cordis.patch.yml` 里 mcp-gitlab 的 `--token=glpat-…` |
| 替换 `<GITHUB_TOKEN>` | 同上文件 `GITHUB_PERSONAL_ACCESS_TOKEN: gho_…` |
| 替换 `<INTERNAL_HOST>` | 同上文件 `--api-url=http://192.168.*.*:16381/api/v4` 的内网地址 |
| 替换 `%USERPROFILE%` | 所有文本文件里的 `C:\Users\<用户名>` 绝对路径 |
| 替换 `%COMPUTERNAME%` | 主机名 |
| 替换 `you@example.com` | git 提交邮箱 |
| 未发布 | `MANIFEST.md` / `MANIFEST.json` / `FILES.tsv` / `RESTORE-MAP.json`（含脱敏前的 SHA256、主机名与逐文件路径，脱敏后已失真） |

共改写 31 个文件（含 `cordis.patch.yml` 的 token / 内网地址替换）。所有凭据、令牌都不在本仓库内；还原后需要自己填回。

## 不含的内容

- **DSH 插件本体**：**已收录**，见下方「插件包」一节（`plugins\agent-plugins-20261229-180348.zip`）
- trae 的 `builtin\`、`builtin_skills\`、`extensions\`、`plugins\`、`tools\`：随安装包，或按 `installed-plugins.json` 重装
- 会话、缓存、日志、快照、attachments、plugins-data：运行态，不具移植价值
- ~/.agents/memory/state/ 与 memory/bin/_patch-*.cjs：由上游 sources/agents-home/.gitignore 主动排除（machine-local runtime state）

本仓库 2909 个文件；`.superseded\`、`_bak\`、memory/state、memory-backup、`__pycache__` 等本机运行态/备份在发布时不复制（历史上已入库的 8 个归档文件保留）。

## 增量同步

快照之后对 `~/.agents` 的改动不重跑全量快照，只覆盖 `sources\agents-home\skills\` 下对应目录再提交。

| 日期 | 内容 |
|---|---|
| 2026-12-10 | `agents-home\skills\github-search\`（常驻体积 -21%，references 补 E45–E52 实测，新增 `gs_dump.ps1 -Confidence`）、`agents-home\skills\prd\SKILL.md`（plan/review/ship 合成一条六段流水线）、`agents-home\.gitignore`（排除 `skills/.superseded/`） |
| 2026-12-18 | 全量快照刷新 `20261218-162256`：`agents-home\skills\` 19 → 17 个（删除 `github-mcp`，`prd` 增 `scripts/check_prd.py`），memory 热区写入冷启动契约，`skills\github-search\` 增 `gs_net.ps1` |
| 2026-12-18 17:59 | 全量快照刷新 `20261218-175947`：`agents-home\memory` entries 23 → 0（本机备份 `memory-backup-20261218-175419*.zip`），skills 17 → 18 增 `commander`，`dsh-storages\workspace.json` 更新 |
| 2026-12-22 | 全量快照刷新 `20261222-161527`：全局库准入改为三路（Write Gate 五问任一 / 环境配置自动记 / 用户 `-user-request`）、全局库 entries 清零；`am.mjs` / `fact.ps1` / 模板 / `skills\add` 更新；skills 18 → 19 增 `sql-lab` |
| 2026-12-24 | 全量快照刷新 `20261224-095050`：`playwright-cli` 与 `github-search` 共用 `.github\searches` 结论台账（`playwright-cli\SKILL.md` 增落盘规则，`github-search\SKILL.md` / `gs_dump.ps1` 支持页面结论）；`skills\prd`、`dsh-storages\workspace.json`、`trae-cn` 与 `trae-memory` 配置更新 |
| 2026-12-25 | 全量快照刷新 `20261225-164337`：`playwright-cli` 新增搜索/正文提取层（`pws.ps1` + `references\search-engines.md`，`pwc.ps1` 增 `search`/`read` 动词）；memory 新增 2 条全局 lesson（cbm 建图 `.cbmignore` 覆盖、cbm scout 工具表省 token）；`dshmarket` 1.87.1 → 1.88.11；`dsh-profile-desktop`、`dsh-storages\workspace.json`、`trae-memory` 更新 |
| 2026-12-29 | 全量快照刷新 `20261229-180348`：外部取证入口收口为 `skills\research.ps1`（aggregate dot-source）；`github-search` 台账去重/失效登记（`-Check`/`-Log`/`-Update`/`-DeadEnd`/`Test-GsLedger`/`Repair-GsIndex`/自检）、输出精简；`playwright-cli` 搜索/正文层收敛；`agents-home\AGENTS.md`、`memory` 精简与写入预算（`am.mjs` 条目体生成/字数门禁，`fact.ps1`）；新增 10 条全局条目（Blender 无头渲染、sqlite WAL、cbm 索引）；`dsh-profile-desktop` 依赖与 lockfile、`dsh-storages\workspace.json`、`trae-memory` 更新 |
| 2026-12-28 | 全量快照刷新 `20261228-180213`：memory v3.1（`am.mjs` 检索加 IDF/正文长度归一 + 使用率融合 `usage_weight`、`am gaps` 缺口回补、召回预算裁剪；`fact.ps1` brief/evidence 增强；新增 `eval\retrieval.test.mjs`），新增 3 条全局条目；`AGENTS.md` 增 RESEARCH-WORKFLOW 段与 `github-search\references\workflow.md`；`dsh-profile-desktop` 增 `kudo` 模型供应商；`trae-cn\installed-plugins.json` 与插件配置更新；`prompt-inject.md` 语言锁文案更新、payload variants 联动；`workspace.json`、`trae-memory` 更新 |

## 插件包

```
plugins\agent-plugins-20261229-180348.zip   19.42 MB / 8541 条目
```

DSH 桌面端 profile 的 `node_modules` 实体（24 个包 + 依赖，69.3 MB 原始）。解压覆盖到
`%USERPROFILE%\.dsh\profiles\desktop\` 即可离线还原；也可以跳过它，改为
`cd $env:USERPROFILE\.dsh\profiles\desktop && pnpm install`（`pnpm-lock.yaml` 已锁定版本）。

zip 内含 `restore-plugins.ps1` / `plugins.json` / `MANIFEST.md` / `profile-cordis.patch.yml`。
其中 `profile-cordis.patch.yml` 里的 GitLab token、GitHub token、内网地址已替换为占位符 —— 用它还原后要自己填回。

## 还原

1. 装 DSH 桌面版与 trae-cn（版本尽量对齐）
2. 把 `sources\<源名>\` 逐源覆盖回对应目录（`RESTORE.md` 有完整映射表）
3. `cd $env:USERPROFILE\.dsh\profiles\desktop && pnpm install`
4. 自行补回凭据：`.dsh\.credentials.yaml`、`.trae-cn\trae-jwt-token`
5. 完全退出并重启 DSH

## 渲染方式

`sources\dsh-home\prompt-inject.md` 是系统提示词注入文件；`dsh-payload-variants\pl-*.md` 是它的变体。
`sources\agents-home\AGENTS.md` + `memory\` 是全局 agent 规则与跨项目记忆库，用 `am` CLI 维护。
