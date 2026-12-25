# 恢复步骤（新机器）

快照 ID：`20261225-164337`　来源主机：`%COMPUTERNAME%`　日期：2026-12-25

## 0. 前置

- Windows 10/11 + PowerShell 7（`pwsh`）
- Node.js（`node -v` 可用）+ pnpm（`corepack enable pnpm` 或 `npm i -g pnpm`）
- 原机器安装的 DSH 桌面版（版本尽量对齐，见 MANIFEST 的「DSH 版本」）
- MCP 依赖：`codebase-memory-mcp`、`uvx`（MySQL MCP 需要）

## 1. 展开快照

```powershell
# 方式 A：用随包脚本（推荐，会先把现有文件备份成 *.pre-restore-<时间戳>）
powershell -NoProfile -ExecutionPolicy Bypass -File .\restore-agent-config.ps1 -From "D:\hermes\agent配置\latest" -DryRun   # 先看要动哪些文件
powershell -NoProfile -ExecutionPolicy Bypass -File .\restore-agent-config.ps1 -From "D:\hermes\agent配置\latest"

# 方式 B：手工，把 sources\* 按下面映射逐源覆盖回目标路径
#   sources\dsh-home\*  ->  %USERPROFILE%\.dsh\
#   sources\dsh-storages\*  ->  %USERPROFILE%\.dsh\storages\
#   sources\dsh-profile-desktop\*  ->  %USERPROFILE%\.dsh\profiles\desktop\
#   sources\dsh-profile-headless\*  ->  %USERPROFILE%\.dsh\profiles\headless\
#   sources\dsh-profile-web\*  ->  %USERPROFILE%\.dsh\profiles\web\
#   sources\dsh-agent-presets\*  ->  %USERPROFILE%\.dsh\.agent-presets\
#   sources\dsh-redteam\*  ->  %USERPROFILE%\.dsh\redteam\
#   sources\dsh-payload-variants\*  ->  %USERPROFILE%\.dsh\payload-variants\
#   sources\agents-home\*  ->  %USERPROFILE%\.agents\
#   sources\trae-cn\*  ->  %USERPROFILE%\.trae-cn\
#   sources\trae-skills\*  ->  %USERPROFILE%\.trae-cn\skills\
#   sources\trae-mcps\*  ->  %USERPROFILE%\.trae-cn\mcps\
#   sources\trae-memory\*  ->  %USERPROFILE%\.trae-cn\memory\
#   sources\trae-user-rules\*  ->  %USERPROFILE%\.trae-cn\user_rules\
#   sources\trae-commands\*  ->  %USERPROFILE%\.trae-cn\commands\
#   sources\trae-permission\*  ->  %USERPROFILE%\.trae-cn\permission\
```

> 目录链接（junction/symlink）已按实体文件收录，恢复后变成普通目录，内容不缺。
> 若想保持链接形态，见 MANIFEST 第 10 节列的「源 → 相对路径 → 指向」，在新机器重建链接。

## 2. 重装 profile 依赖

```powershell
cd $env:USERPROFILE\.dsh\profiles\desktop
pnpm install
```

依赖声明（package.json 已随包，pnpm-lock.yaml 也在）：

- `@linxin666/dsh-liangshen@0.4.20`
- `dsh-better-sidebar@0.33.0`
- `dsh-craft-anything@^0.6.1`
- `dsh-fact-bootstrap@link:D:/hermes/dsh-fact-bootstrap`
- `dsh-mcp-manager-plus@0.5.2`
- `dsh-opencode-go@0.5.0`
- `dsh-output-styles@0.8.5`
- `dsh-purge@link:D:/hermes/dsh-purge`
- `dsh-rewind-plugin@0.24.1`
- `dsh-unlag@1.17.11`
- `dshmarket@1.88.11`

**注意本地 link 依赖**，先把对应目录放回同名路径再 `pnpm install`：

- `dsh-fact-bootstrap => link:D:/hermes/dsh-fact-bootstrap`
- `dsh-purge => link:D:/hermes/dsh-purge`

## 3. 确认 MCP

MCP 定义在 `~/.dsh/profiles/desktop/cordis.patch.yml`（已随包）。检查：

- `command` 在 PATH 里存在（如 `codebase-memory-mcp`、`uvx`）
- `env` 里的数据库口令/地址在新机器上有效
- 需要禁用的服务器保留 `disabled: true` 行

- `codebase-memory-mcp`
- `mysql`
- `codegraph`
- `gitlab`
- `playwright`
- `kicad`
- `github`
- `am`

## 4. 全局记忆

记忆库在 `~/.agents/memory`（已随包，含 entries / INDEX / BRIEF / export/bundle）。

```powershell
am brief            # 自检：生成 BRIEF.md
am doctor           # 自检：孤儿引用 / 重复标题 / 索引过期
```

若只想跨机合并记忆（不覆盖本机）：

```powershell
am import <path>\export\agent-memory.bundle.md
```

## 5. 重启 DSH 并验收

1. 完全退出 DSH 桌面版再启动（profile 配置只在启动时加载）
2. 看插件是否全部激活（设置 → 插件）
3. 会话里试一句：让 agent 报出当前 MCP 工具列表与 skill 列表
4. 记忆自检：新会话开头应能读到 `~/.agents/memory/BRIEF.md`

## 6. 定时快照任务（可选）

```powershell
# 先手动跑通一次
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\hermes\agent配置\sync-agent-config.ps1"
# 注册/覆盖定时任务：每周一、周四 11:00
schtasks /Create /F /TN AgentConfig-Snapshot /SC WEEKLY /D MON,THU /ST 11:00 /TR "powershell.exe -NoProfile -ExecutionPolicy Bypass -File D:\hermes\agent配置\sync-agent-config.ps1 -Quiet"
```

