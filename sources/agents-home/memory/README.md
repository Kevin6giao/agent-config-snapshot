# Global Agent Memory (v2)

跨项目 / 跨 agent / 跨电脑 的单一记忆层，所有 harness 共用一份。

## 目录布局

\`\`\`
%USERPROFILE%\.agents\memory\
  BRIEF.md           <- 规矩正文（决策/坑/事实要点，~6KB），开工直接读这份
  MEMORY.md          <- 热区索引（id+标题），<=8KB，SessionStart 自动注入的就是这份
  INDEX.md           <- 全量索引（按 type 分组，带 hit 计数）
  entries\*.md        <- 一条一个文件，append-only，永不改写
  state\<MACHINE>\   <- 本机 handoff（不同步）
  export\            <- 跨机 bundle
  bin\am.mjs          <- CLI（零依赖）
  bin\am.cmd          <- Windows shim
  bin\am-session-brief.cmd <- Claude Code SessionStart hook
\`\`\`

## 四个通道（同一份数据）

| 通道 | 谁用 | 怎么触发 |
|---|---|---|
| CLI | 人 / 任意 agent 的 bash | \`am brief\` / \`am search\` / \`am add\` |
| MCP stdio | DSH / Claude / Codex / Trae | server: \`node am.mjs mcp\`，工具 am_brief/am_search/am_add/am_handoff |
| SessionStart hook | Claude Code | \`~/.claude/settings.json\` 自动执行，无需模型自觉 |
| AGENTS.md 指针块 | Codex / Pi / DSH / Trae | 全局 AGENTS.md，每轮都在上下文里 |

## 日常

\`\`\`powershell
am brief                                  # 开工第一件事（等价内容已落成 BRIEF.md，直接 read 少一步）
am index                                  # 重建 INDEX.md + MEMORY.md + BRIEF.md
am search "Unexpected token"              # 报错第一件事，命中就照做
am add lesson "标题" -symptom "..." -trigger "..." -root "..." -fix "..." -verify "..." -failed "试过但不行的" -tags a,b
am handoff -note "..." -failed "..." -next "..."
am stats
\`\`\`

## 换电脑（最快路径）

```powershell
am pack          # -> Desktopagent-memory-<机器名>-<日期>.zip，约 0.25 MB
```

新机器三步：

1. 解压到 `%USERPROFILE%\.agents`（没有就新建，已有就覆盖合并）
2. 双击 `.agents\bootstrap.cmd` —— 自动做 PATH、全部 agent 指针、Claude SessionStart hook、MCP 配置
3. 重开终端，跑 `am brief` 验证

打包范围 = **整个 `.agents` 文件夹**，自动排除 `memory/state/`（本机运行时状态）和 `.git/`；  
`skills/` 里的 junction（`hack`、`web-pentest`）会被实体化成真实文件，不会在新机器上变成死链。

## 跨电脑（持续同步）

方式 A（git，推荐）
\`\`\`powershell
cd $env:USERPROFILE\.agents
git add -A; git commit -m "memory: ..."; git push
# 公司电脑：git pull
\`\`\`
方式 B（bundle，公司网络封 git 时兜底）
\`\`\`powershell
am export                                  # -> export\agent-memory.bundle.md
# 传到另一台机器
am import .\agent-memory.bundle.md         # 按 id 去重，只增不改
\`\`\`

## 铁律

1. 条目 append-only。要改结论就新增一条并标 status: superseded，别静默改历史。
2. 只写"结论"等于没写 —— 必须写 **failed / dead ends**，否则下个会话会再走一遍。
3. 热区控制在 8KB 以内。超了就是条目太啰嗦，压缩而不是扩容。
