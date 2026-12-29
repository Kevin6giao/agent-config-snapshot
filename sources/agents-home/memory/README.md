---
summary: Global Agent Memory (v3.1)
confidence: observed
detail: 跨项目 / 跨 agent / 跨电脑 的单一记忆层，所有 harness 共用一份。
evidence: memory/README.md
---

# Global Agent Memory (v3.1)

跨项目 / 跨 agent / 跨电脑 的单一记忆层，所有 harness 共用一份。

## 冷启动契约（LLM 读；源头是 `bin/am.mjs` → 指针块 / BRIEF.md §0 / MEMORY.md §0）

1. read `BRIEF.md`（全局规矩正文）。
2. 当前项目跑 `fact`；无 `fact/` → 项目根 `fact init` 一次 → 再 `fact`。
3. 报错先 `am search "<原文错误片段>"` + `fact grep "<关键词>"`；命中并采用后 `am used <id>`。
4. 只对本仓库成立的结论：`fact new <slug>` → 填 `fact/_TEMPLATE.md` 四字段 → `fact check` ERR=0 → 报绝对路径，停手等用户审；跨项目且用户批准才 `am add`（取代用 `-supersedes`，同主题多条用 `am merge`）。
5. 收尾：覆盖写项目 `fact/STATUS.md`（doing/next/blocked）→ `am handoff -note ... -failed ... -next ...`。

Claude Code 的 SessionStart hook（`am hook session-start`）除 MEMORY.md 外，还会在 cwd 有 `fact/` 时注入 `fact` 的最新 brief。DSH/Codex/Pi/Trae 由各自的全局指针块生效。

## 目录布局

```
%USERPROFILE%\.agents\memory\
  BRIEF.md           <- 规矩正文（决策/坑/事实要点），开工直接读这份
  MEMORY.md          <- 热区索引（id+标题），SessionStart 自动注入的就是这份
  INDEX.md           <- 全量索引（按 type 分组，带 hit 计数）
  entries\*.md        <- 一条一个文件，append-only，永不改写
  state\<MACHINE>\   <- 本机 handoff（不同步）
  export\            <- 跨机 bundle
  bin\am.mjs          <- CLI（零依赖）
  bin\am.cmd          <- Windows shim
  bin\am-session-brief.cmd <- Claude Code SessionStart hook
  eval\retrieval.test.mjs  <- 检索/预算/evidence 自测（隔离 AM_ROOT，不动真实库）
```

## 四个通道（同一份数据）

| 通道 | 谁用 | 怎么触发 |
|---|---|---|
| CLI | 人 / 任意 agent 的 bash | \`am brief\` / \`am search\` / \`am add\` |
| MCP stdio | DSH / Claude / Codex / Trae | server: \`node am.mjs mcp\`，工具 am_brief/am_search/am_used/am_add/am_handoff |
| SessionStart hook | Claude Code | \`~/.claude/settings.json\` 自动执行，无需模型自觉 |
| AGENTS.md 指针块 | Codex / Pi / DSH / Trae | 全局 AGENTS.md，每轮都在上下文里 |

## 日常

```powershell
am brief                                  # 开工第一件事（等价内容已落成 BRIEF.md，直接 read 少一步）
am index                                  # 重建 INDEX.md + MEMORY.md + BRIEF.md
am search "Unexpected token"              # 报错第一件事，命中就照做
am used <id>                              # 沿用某条命中后记一次（used 比 shown 权重高）
am add lesson "标题" -symptom "..." -trigger "..." -root "..." -fix "..." -verify "..." -failed "试过但不行的" -tags a,b -supersedes <旧id>
am merge "合并后标题" --ids <id1,id2> -conclusion "..." -evidence "..." -failed "..." -tags a,b
am supersede <旧id> --by <新id>           # 已分别建好新条目时只补取代关系
am searches 10                            # 最近检索日志（state/search-log.jsonl）
am gaps 30 --min 2                        # 最近 30 天重复零命中的查询（缺口候选，不自动写入）
am handoff -note "..." -failed "..." -next "..."
am stats
```

## v3.1 检索/合并机制

| 机制 | 行为 | 配置 |
|---|---|---|
| 检索 | 字段权重 title 10 / tags 5 / body 1（soft 2/1/0.5）+ 原文短语 15，乘 IDF `max(0.1, ln((N+1)/(df+0.5)))`；body 再乘长度归一 `1/(1+0.2*log2(1+len/200))`；中文二元组、英文词根、同义词扩展做次级命中 | `state/config.json` 的 `synonyms` 追加 `{"报错":["error"]}`；内置常见中英映射 |
| 相关性×使用率融合 | `final = (1-UW)*(s/maxS) + UW*(usage/maxUsage)`：同分按使用率排，热点条目在相关性接近时能反超，弱 body 命中翻不上来；UW=0 退回纯相关性 | `usage_weight`，默认 0.25（0..1） |
| 时间衰减 | 热区频次分 = `(used*200 + hits*50) * 0.5^(距上次使用天数/半衰期)`；`hits` 只算搜索展示，`used` 才是采纳 | `state/config.json` 的 `half_life_days`，默认 30 |
| 取代 | 新条目 `-supersedes id1,id2`，旧条目正文保留、`status: superseded` + `superseded_by: 新id`，退出搜索/热区默认结果，`am search --all` 可见 | `am doctor` 检查坏链 |
| 合并 | `am merge "<标题>" --ids id1,id2 ...` 生成观察条目，正文带「合并来源」，frontmatter 带 `merged_from` / `supersedes`；旧条目同上标 superseded | 至少 2 个 id |
| 搜索日志 | 每次 `am search`/MCP `am_search` 追加一行 query + 返回 id；`am stats` 计行数，`am searches [N]` 打印 | 仅本机 `state/`，不随 export/pack 同步 |
| 缺口回补 | `am gaps [days] [--min N]` 从日志里挑重复零命中查询（默认 30 天、≥2 次、top 20）；`am start` / SessionStart hook / MCP `am_start` 顺带注入 top 3（有才注入） | 只提示候选，不自动写条目 |
| 召回预算 | `am index` 重建后按上限裁剪：从非保护区节尾向前删 `- ` 子弹块，保护区（MEMORY 0/3/5/6、BRIEF 0/1/4）不动；裁过会在文件末尾留 `_budget: trimmed N block(s) to fit B chars_` | `memory_budget_chars` 默认 8000；`brief_budget_chars` 默认 6000 |

状态字段：`status: active|superseded`。`used` 与 `hits` 存在 `state/usage.json`；仓库迁移后旧数据可用。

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

1. 条目正文只增不改（append-only）。改结论就新增一条并带 `-supersedes <旧id>`（或 `am supersede <旧id> --by <新id>`）标记 `status: superseded`，旧正文保留；别静默改历史正文。
2. 只写"结论"等于没写 —— 必须写 **failed / dead ends**，否则下个会话会再走一遍。
3. 热区有硬上限（`memory_budget_chars` 默认 8000，超出自动裁非保护区子弹）；条目写太长会被裁掉，压缩而不是扩容。

## 项目层：`fact/`（与上面的全局库是两层，不要混）

- 入口：`fact`（PATH 上，引擎 `bin/fact.ps1` + `bin/fact.cmd`）。动词：`brief`（默认，截断）`-All` / `list` / `grep <正则>` / `show <name|slug>` / `evidence <file>` / `promote <name|slug>` / `status [new]` / `check` / `index` / `new <slug>` / `init`。
- 规则源：`<project>/fact/_spec.json`（项目里那份生效；模板在 `template/fact/`）。`fact init` 给新项目铺目录 + 规范 + `AGENTS.md` 的 FACT 块。可调键：`brief_budget_chars`（默认 4000，超了就减条数并在输出里留「还有 N 条」提示）、`evidence_ref`（`dir`/`pattern`/`show_lines`/`sha256`）。
- 证据外置：`fact evidence <原始输出文件>` 复制进 `fact/evidence/<name>.txt`，回显 `fact/evidence/<name>.txt sha256=<16位> lines=<N>` 整串写进条目的 `evidence` 字段；`fact show` 自动展开前 `show_lines`（默认 40）行，`fact check` 校验文件存在（ERR）与 sha256（WARN）。`evidence` 不匹配该格式时保持纯文本，不受影响。
- 分层：只对本仓库成立 → 留项目 `fact/`（`x-`/`q-`/`v-`）；换仓库还成立 → `pending-` 草稿经用户审核后进本库（`am add`）。
