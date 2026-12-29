---
name: prd
description: "端到端需求流水线：阶段 0 反驳 → 1 一轮澄清 → 2 PRD → 3 实施计划 → 4 七视角审 diff → 5 带真实输出交付。触发词：创建 PRD（create a prd）、为…写 PRD（write prd for）、规划这个功能（plan this feature）、需求梳理（requirements for）、需求输出（spec out）、拆一下任务、审一下 diff、可以发了、出个方案。已内联 plan / review / ship 的硬约束与门禁；PRD 写完后不换技能。"
user-invocable: true
summary: 端到端 PRD 流水线：0 反驳 → 1 澄清 → 2 PRD → 3 实施计划 → 4 审查 → 5 交付，带阶段门禁与机械校验
confidence: observed
detail: 加载即读磁盘续跑：tasks/prd-*.md 头部 阶段 字段 → 从首个未过门阶段继续；阶段 2-5 出口必跑 scripts/check_prd.py
evidence: scripts/check_prd.py；tasks/prd-<feature>/verify/*.log
---

# prd — LLM 操作流程

读法：本文件写给 LLM。四字段规则块：summary / confidence / detail / evidence（规则块缺 evidence 时写「无」）；`confidence: observed` = 亲眼看到 / 亲手跑到，`confidence: inferred` = 推断、文档推测或只试过一次。每阶段 = 进入条件 + 动作 + 可判出口门。状态以磁盘产物为准，会话记忆不作依据。机械校验脚本：`scripts/check_prd.py`（相对本文件所在目录），阶段 2–5 出口必跑。

## 约定

- 产物：`ROOT/tasks/prd-<feature>.md`；`ROOT` = `git rev-parse --show-toplevel`（失败用 cwd），文件名 kebab-case。
- 验证输出外置：`ROOT/tasks/prd-<feature>/verify/<id>.log` 或截图；PRD 只留相对路径 + exit code + 关键行，不贴原文。
- PRD 头部固定字段：`状态: draft|frozen`、`阶段: 0..5`、`档位: 轻量|标准`、`更新: YYYY-MM-DD HH:MM`、`blocked-on: 无|Q<n>[,Q<n>]`、`日期: YYYY-MM-DD`。续接读 `阶段` 字段，不猜。
- 稳定编号：`Q<n>` 提问、`US-###` 故事、`AC-###.#` 验收、`E-##` 现有实现/复用件、`T-##` 任务、`U-##` 未确认、`A-##` 假设、`F-##` 审查发现。所有引用用编号，不复述。
- 阶段顺序：0 反驳 → 1 澄清 → 2 PRD → 3 实施计划 → 4 审查 → 5 交付。**默认出口在阶段 2**：用户说「开工 / 拆一下 / 开始实现」才进 3；有 diff 且用户说「审一下 / 可以发了」才进 4 → 5；无 diff 不跑 4。
- PRD 正文 `状态: frozen` 后冻结，常态只追加 `## 12 变更记录` 与末尾 `## 实施计划（日期）`、`## 审查记录（日期 时间）`、`## 交付记录（日期 时间）`。需改正文：先在 §12 记变更并标 `superseded`，取得用户批准后再改正文，同时更新 `更新` 与 `阶段`。
- 每阶段完成即落盘；阶段收口回复只给：PRD 绝对路径 + 当前阶段 + 未清阻塞。

## 1. 启动协议（冷启动第一动作，按序，禁止跳）

summary: 新会话先做 5 件事，再进阶段；状态一律读磁盘，不假定前序会话存在。
confidence: inferred
evidence: ROOT/tasks/prd-*.md 头部 阶段/blocked-on；fact 摘要；scripts/check_prd.py
detail:
1. 定根：`git rev-parse --show-toplevel`（失败用 cwd）→ `ROOT`。所有产物路径相对 `ROOT`；`tasks/` 缺则建；已有 `tasks/prd-*.md` 的既定目录沿用。
2. 读项目事实：PATH 里 `fact` 存在 → 运行 `fact`（只读摘要）；按需 `fact search <词>`（排名，同义词+usage）、`fact grep <正则>`、`fact show <slug>`，采用了记 `fact used <slug>`；否则读 `ROOT/AGENTS.md`、`ROOT/CLAUDE.md`；都无则跳过，不阻塞。
3. 续接：glob `ROOT/tasks/prd-*.md`。用户点名已有 PRD，或有 `阶段` 字段且未交付的进行中文件 → 读头部 `阶段`、`blocked-on`，从第一个未过门的阶段继续；头部缺 `阶段` 的旧文件按末尾记录推断。有多个进行中且用户未点名 → 问一句选哪个，不猜。不另建同名文件。
4. 工具自检：工具名逐字取自本会话工具表，不背工具名。`codebase-memory` 在工具表时用：`search_graph`、`trace_path`、`get_file_outline`、`get_code_snippet`、`get_architecture`、`check_index_coverage`。`detect_changes` 只在本次工具表里确实出现且已有 diff 时用；否则用 `git diff --name-only` + `trace_path(function_name="<符号>", direction="inbound", depth=2)`。
5. 路由：按用户话定阶段（见「约定」末条）；只问需求、没提实现 → 走 0 → 1 → 2。

## 2. 阶段 0：反驳（这份需求该不该做）

summary: 方案第一段是反驳；三条必答任一缺失 → 停止，不进入阶段 1；答完按影响面定档。
confidence: inferred
evidence: codebase-memory 查询或 grep 的 path:line / symbol；PRD §6/§10
detail:
- 必答 1 不做的后果：一句话。写不出 → 结论是砍，只回复结论，不建 PRD。
- 必答 2 更小的做法：至少一个能达到约 80% 效果的方案，写 `替代：X | 覆盖：xx% | 保留条件：...`。
- 必答 3 会碰谁：受影响模块/调用方/用户/数据。有依据写 `path:line` 或 symbol；找不到代码依据写「未找到代码依据 → 转阶段 1 提问」。
- 怎么查（无 diff 阶段，不用 `detect_changes`）：`search_graph` 定位入口符号 → `trace_path(function_name="<符号>", direction="inbound", depth=2)` 拿调用方 → `get_architecture(aspects=["entry_points"])` 找入口；无 `codebase-memory` 时用 grep 符号名 + 读相关文件。
- 定档（写进 PRD 头部 `档位`）：轻量 = 预计改动 ≤2 个文件 且 无对外接口/数据模型/配置变化 且 AC ≤3；其余 = 标准。判据取自上面的查询结果，不凭感觉；估不准按标准。
- 输出：阶段 0 结论在对话里给；进入阶段 1 写 draft PRD 时原样落进 `## 0 决策与反驳`。
- 出口门 G0：三条必答齐全且带依据；`档位` 已定；任一缺失 → 停止，不进入阶段 1。
- 外部行为未确认（依赖/平台/库行为）→ 先按全局规则 D-20261130-120053-d633 去 GitHub 找现成方案/issue 对照，再定。

## 3. 阶段 1：澄清（先查代码，一次问完）

summary: 代码能答的自己查；只问会改合同的；一次一轮；阻塞项必须人答复，可默认项一轮后按推荐落盘；反向验证留痕。
confidence: inferred
evidence: PRD §6/§10/§11；.github/searches 台账条目
detail:
- 3.0 读检索台账：`ROOT/.github/searches/INDEX.md` 存在时先读；命中与本次需求相关的条目就读对应文件，把结论按来源填进 §6（现有实现与复用件）或 §10（假设与默认），并标明出处 `.github/searches/<file>.md`。没有台账或无命中时跳过，不阻塞。
- 3.1 先自查（结果写进 PRD `## 6 现有实现与复用件`，每条 `E-nn | 复用/扩展/新增 | path:line 或 symbol | 说明 | 来源`，来源填 `.github/searches/<file>.md`、代码或需求指定）：

| 要查的 | 有 codebase-memory | 无则回退 |
|---|---|---|
| 表/字段/枚举 | `search_graph(name_pattern=".*<字段>.*")` | grep 字段名 + 读文件 |
| 可复用组件/函数 | `get_file_outline` + `search_graph` | grep + read |
| 现有同类实现 | `search_graph` → `get_code_snippet` | grep + read |
| 调用方/影响面 | `trace_path(function_name="<符号>", direction="inbound", depth=2)` | grep 符号名 + read |
| 入口/路由/注册点 | `get_architecture(aspects=["entry_points"])` | glob 路由文件 + read |

- 3.2 问题清单（只在 3.1 之后写：一次一轮）：
  - 判定树：代码能查到的事实 → 自己查，不问；代码查不到且答案会改变数据模型/权限模型/接口形态/AC → 必须进清单；代码查不到且不影响合同 → 写进假设，不问。
  - 每题格式：`Q<n> | 阻塞|可默认 | <问题> | (推荐) A. ... | B. ... | 若选其他影响: ...`。用户可回 `1A, 2C`。
  - 覆盖面：范围 / 用户与权限 / 数据与字段 / 状态与流程 / 界面与交互 / 边界与异常 / 集成 / 验收。
- 3.3 反向验证（发问前必做一遍）：模拟 tech-lead / dev / tester 只拿 PRD 开工，答不上的点 → 变问题或假设。
  - tech-lead：改哪些文件、新增哪些接口、是否迁移？
  - dev：字段、状态、权限、交互、异常分支？
  - tester：每条 AC 的期望结果、怎么复现？
- 落盘时机：发出 Q 的同时写 draft PRD（头部 + §0 + §6 + §10 + §11 全量 Q），会话中断可续。
- 阻塞项未答 → 停在阶段 1，头部写 `blocked-on: Q<n>`（多个逗号分隔）；只有用户明确说「按推荐 / 用默认」才采用 (推荐) 落 §10，并清除 blocked-on。
- 可默认项一轮未答 → 自动采用 (推荐)，在 §10 记：`A-nn | 已按默认 X 处理 | 若错的影响 | 如何验证/推翻`。
- 发问后新发现的阻塞项：最多再补问一轮，只带新增项。
- §11 必须留一行：`反向验证：tech-lead → Q3（已答）；dev → A-2（默认）；tester → AC-001.1（需求指定）`。三视角无未答阻塞才能过门。
- 出口门 G1：问题清单已一次发出、每条带 (推荐) 与阻塞标记；无未答阻塞（或 blocked-on 已记）；可默认未答项已落 §10；§11 反向验证行齐全且无未答标记（如 `（未答`）；三视角无未答阻塞。

## 4. 阶段 2：PRD

summary: 产出 `tasks/prd-<feature>.md`；正文冻结，后续只追加；每条 AC 可验证、有挂靠；档位决定模板。
confidence: inferred
evidence: PRD §0-§12；scripts/check_prd.py --stage 2 输出
detail:
硬约束：
- AC 行固定格式：`- AC-<US>.<n> | 验证：<命令/操作> → <期望> | 挂靠：E-nn 或 需求指定`。不用 checkbox；状态只写进交付对照表。
- 每条 US 含：描述、AC 列表、依赖（可选）；UI 故事另列浏览器验证（playwright-cli 打开 URL → 断言元素/文案/截图路径；无 playwright 时写手工路径与断言）。
- 一条 US 在阶段 3 拆出的 T 行 ≤10；超了或拆不动 → 回阶段 2 拆 US；不得把步骤写粗。
- 每条 US/AC 挂靠 §6 的 `E-nn` 或标「需求指定」；没有依据的假设写 §10。
- 写 PRD 前先读 `ROOT/.github/searches/INDEX.md`（存在时）；与本次需求相关的检索结论必须落进 §6 现有实现/复用件或 §10 假设与默认，并在「来源」列标明 `.github/searches/<file>.md`；无关结论不硬塞。
- 冻结前检查：① 前后矛盾；② 权限写漏；③ 边界未定义（空值/并发/失败/超时/配额/大小）；④ AC 写了但没有对应做法（实现路径/挂靠 E 项/验证步骤）。命中即阻塞，修 PRD 或写进 §11/§10 并附推荐，清零后才可冻结。
- 非目标 ≥1；§6、§8 必填；标准档 §9 须基线+目标+测量+时间窗，非产品类写 `不适用：<理由>`；轻量档无 §9。
- §4 只做 US 归并、优先级与外部约束，细则单一来源在 §3 AC；§2 只写结果方向，数值只放 §9。
- 空话词与占位符词表只维护在 `scripts/check_prd.py`，以脚本输出为准。

模板（标准档；轻量档只保留头部与 §0、§3、§5、§6、§10、§11、§12）：

```markdown
# PRD <feature>
状态: draft
阶段: 2
档位: 标准
更新: YYYY-MM-DD HH:MM
blocked-on: 无
日期: YYYY-MM-DD

## 0 决策与反驳
- 不做的后果: ...
- 更小的做法: `X | 覆盖 xx% | 保留条件 ...`
- 会碰谁: `path:line` / symbol / `未找到代码依据 → Q<n>`

## 1 概述
...

## 2 目标
- ...

## 3 用户故事
### US-001 <标题>
描述：作为 <用户>，我希望 <功能>，以便 <收益>。
依赖：无 | US-xxx
AC：
- AC-001.1 | 验证：<命令/操作> → <期望> | 挂靠：E-01
- AC-001.2 | 验证：... | 挂靠：需求指定
UI 验证（仅 UI）：playwright-cli 打开 <url> → 断言 <元素/文案/截图路径>

## 4 功能需求
- FR-1：US-001 ...（只做归并、优先级、外部约束）

## 5 非目标
- ...

## 6 现有实现与复用件
| id | 动作 | 位置 | 说明 | 来源 |
|---|---|---|---|---|
| E-01 | 复用 | `path:line` (symbol) | ... | `.github/searches/<file>.md` / 代码 / 需求指定 |

## 7 设计考量（可不填）
...

## 8 技术考量与影响面
- 影响调用方/模块: ...
- 数据/配置迁移: 无 | ...
- 约束: ...

## 9 成功指标
| 指标 | 基线 | 目标 | 测量方式 | 时间窗 |
|---|---|---|---|---|
| ... |
或（非产品类）`不适用：<理由>`

## 10 假设与默认
| id | 假设 | 若错影响 | 如何验证/推翻 | 来源 |
|---|---|---|---|---|
| A-01 | ... | ... | ... | `.github/searches/<file>.md` / 需求指定 |

## 11 待解决问题
- Q1 | 阻塞 | <问题> | 已答：A
反向验证：tech-lead → Q1（已答）；dev → A-01（默认）；tester → AC-001.1（需求指定）

## 12 变更记录
| 日期 | 变更 | 影响的 US/AC | 批准 |
|---|---|---|---|
```

出口门 G2（先跑脚本，再人工复核）：
- 运行 `python <skill目录>/scripts/check_prd.py <PRD> --stage 2`，exit 0 才可冻结；失败按输出修再跑。
- 人工复核：反向验证三问只凭 PRD 能答出；关键事实有 `path:line` 或 symbol；§6/§10 引用的检索文件存在且能定位到原文。
- 冻结前检查（必做）：① 前后矛盾 → 逐条对照 US/AC/数据/状态/流程；② 权限写漏 → 谁能做什么、越权与租户隔离；③ 边界未定义 → 空值/并发/失败/超时/配额/大小/空态；④ 验收标准写了但没有对应做法 → 每条 AC 有实现路径、挂靠 E 项或验证步骤。命中即阻塞，修 PRD 或写进 §11/§10 并附推荐，清零后才置 `frozen`。
- 通过后：`状态` 置 `frozen`、`阶段` 置 2、`blocked-on` 置 `无`、`更新` 写当前时间。实施中改正文 → 记 §12 并取得用户批准后再改。

## 5. 阶段 3：实施计划

summary: 只有用户说「开工 / 拆一下 / 开始实现」才执行；每条 US 拆成单文件/单接口可验证步骤，行挂 US/AC，并记录基准 commit。
confidence: inferred
evidence: PRD 末尾 实施计划；scripts/check_prd.py --stage 3 输出
detail:
- 首段原样带 §0 反驳结论。
- 任务单位 = 单文件或单接口的一组改动 + 一条可执行验证；不以「2–5 分钟」作判据（对 agent 不可测）。
- 每 US 拆出的 T 行 ≤10；超了回阶段 2 拆 US。
- 拆不动 → 先补调研；仍拆不动 → 回退拆故事；不得把步骤写粗。
- 写不出文件路径 → `search_graph` / `get_file_outline`（或 grep/read）定位落点。
- 禁止无文件路径、无验证的愿望：提升代码质量、优化架构、补充测试、重构。
- 落盘后：`阶段` 置 3，`更新` 写时间。

模板：

```markdown
## 实施计划（YYYY-MM-DD）

基准: `<base sha>`

### 该不该做
- 不做的后果：...
- 更小的做法：...（覆盖 xx%）

### 任务表
| # | US/AC | 步骤（单文件/单接口） | 文件 | 验证（命令 → 期望） | 回滚 | 依赖 |
|---|---|---|---|---|---|---|
| T-01 | US-001 / AC-001.1 | ... | `path:line` | `<命令>` → ... | 反向操作 / 无风险 | - |

### 不做什么
- ...（≥1，来自 PRD §5）

### 风险与未知
- U-01 | <未确认什么> | 确认：<命令/查询/实验>
```

出口门 G3：
- `python <skill目录>/scripts/check_prd.py <PRD> --stage 3` exit 0。
- 每条 US 至少一条任务；每行 `US/AC`、文件、`验证 → 期望`、回滚、依赖齐全。
- 「不做什么」≥1；每条 `U-` 带确认手段。
- 无空文件路径、无空验证。

## 6. 阶段 4：审查

summary: 有 diff 才跑；先逐条 AC 对照，再七视角各过一遍；发现分级、带位置与修法；阻塞清零才可交付。
confidence: inferred
evidence: git diff 范围 base..head；PRD 审查记录；scripts/check_prd.py --stage 4 输出
detail:
- 第一动作：`git diff` / `git diff --staged` / `git show <sha>`；无 diff → 退出，不跑。
- 审查记录头写 `范围: <base sha>..<head sha>`；代码再变需在新范围重审。
- 前置 AC 对照：逐条 US/AC 找实现位置 `path:line` + 对应验证/输出；缺实现或验不出 → 记为阻塞发现。
- 七个视角（逐个过，不合并成「通读一遍」）：
  1. 正确性：输入边界、空值、off-by-one、错误分支是否真的返回
  2. 失败路径：抛异常/超时/部分成功时状态是否一致、有无写了一半
  3. 并发与状态：共享可变状态、锁范围、goroutine/promise 生命周期、重入
  4. 破坏面：调用方是否受影响（`trace_path` / grep）、公开接口有无变化、数据/配置是否要迁移
  5. 可逆性：出问题怎么退回；有无不可逆操作（删数据、改 schema、发消息）
  6. 范围与最小性：新增未在 PRD 声明的模块/抽象/依赖，越过 §5 非目标，过度设计
  7. 安全与权限：鉴权/租户隔离、输入注入/校验、敏感信息进日志
- 每条发现格式：`- [阻塞|重要|建议] F-n | 位置：path:line（范围/覆盖类用 PRD §n 或 US-xxx） | 为什么：... | 复现：<命令/测试名>（仅阻塞必填） | 修法：... | 状态：待修|已修`
- 分级：阻塞 = 错误结果 / 数据损坏 / 崩溃 / 不可回滚 / AC 未实现；重要 = 缺测试 / 边界未处理 / 性能退化 / 日志泄露；建议 = 风格、命名、可读性。
- 阻塞不修 → 不进交付、不并行下一步；修复后在新 sha 上重跑对应复现与验证，并追加输出。
- 结论追加到 PRD 末尾 `## 审查记录（YYYY-MM-DD HH:MM）`；`阶段` 置 4。
- 出口门 G4：`python <skill目录>/scripts/check_prd.py <PRD> --stage 4` exit 0；AC 逐条有实现位置；每条发现含位置+为什么+修法；阻塞全部 `已修` 且修后复现重跑记录在案。

模板：

```markdown
## 审查记录（YYYY-MM-DD HH:MM）
范围: `<base sha>..<head sha>`

AC 对照：
| AC | 实现位置 | 验证 |
|---|---|---|
| AC-001.1 | `path:line` | `<命令>` → 结果 |

发现：
- [阻塞] F-01 | 位置：`path:line` | 为什么：... | 复现：`<命令/测试名>` | 修法：... | 状态：待修

结论：阻塞 0 / 重要 0 / 建议 0
```

## 7. 阶段 5：交付

summary: 四件套 + 验证输出落盘；验证失败 = 阻塞；未经验证明示，有豁免才允许跳过。
confidence: inferred
evidence: tasks/prd-<feature>/verify/*.log；scripts/check_prd.py --stage 5 输出
detail:
门禁：
- 阶段 4 阻塞未清 → 禁止交付。
- 验证命令失败 = 阻塞，禁止交付（修好或补回归再交付）。
- 跳过验证 = 需用户明确同意，并写入「没验证的部分」与原因。
- 涉及数据/配置/迁移 → 附回滚步骤。
- 验证输出原文落 `tasks/prd-<feature>/verify/<id>.log` 或截图；PRD 只留相对路径 + exit code + 关键行。

模板（追加 PRD 末尾，带时间戳；落盘后 `阶段` 置 5）：

```markdown
## 交付记录（YYYY-MM-DD HH:MM）
提交范围: `<base sha>..<head sha>`
返工: 阻塞 <n> / 重要 <m> / 轮次 <k>

### 改了什么
- `path:line` 行为变化一句话（按影响面排序）

### 怎么验的
- `<命令>` → 期望
- 手工路径：<点哪里 → 看到什么>

### 验证输出
- `tasks/prd-<feature>/verify/<id>.log` | exit 0 | 关键行：<实际输出行>

### 验收对照
| AC | 状态（通过/未验证） | 输出路径 |
|---|---|---|
| AC-001.1 | 通过 | `tasks/prd-<feature>/verify/ac-001.1.log` |

### 没验证的部分
- ... 或 `无`

### 回滚
- ... 或 `无风险：纯新增文件`
```

- 出口门 G5：`python <skill目录>/scripts/check_prd.py <PRD> --stage 5` exit 0；四件套齐全（改了什么 / 怎么验的 / 验证输出 / AC 对照）；写明未验证；数据/配置/迁移有回滚；引用的输出文件实际存在。

## 8. 全阶段反虚规则

summary: 无依据、无验证、无挂靠的句子 = 空话，删。
confidence: inferred
evidence: scripts/check_prd.py 输出；verify/ 文件与路径
detail:
- 每行可执行物至少挂一样：AC → `验证：` + `挂靠：`；任务 → `US/AC` + 文件 + `验证` + 回滚 + 依赖；发现 → 位置 + 为什么 + 修法。
- 假设一律进 §10，不得混入事实句；未确认项一律带确认手段，否则删。
- 空话 → 替换成可复核的东西：行为写 `path:line`，验收写命令 + 期望 + 输出；输出落 `verify/`，PRD 留路径。
- 阶段 2/3/4/5 出口前跑 `python <skill目录>/scripts/check_prd.py <PRD> --stage N`；有输出就修，exit 0 才能置阶段。
- 占位符与空话词表只在脚本里维护；增删词条改脚本，不在本文件另抄。
