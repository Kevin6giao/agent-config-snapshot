# fact/

- 入口：`fact`（全局命令，在 PATH 上；在项目根或任意子目录跑都行 —— 向上找含 `fact/` 的项目根。指别的项目：`fact -Project DIR ...`）。
- 规范：`_spec.json` —— 唯一规则源，`check` 读它。写条目**不用读它**：`fact new <slug>` 打印该填什么，`fact check` 打印错在哪。
- 形状：`_TEMPLATE.md`（示范，不是规范）。索引：`INDEX.md`（`fact index` 生成，不手写）。
- 动词：`brief`（默认，截断到可读规模；`-All` 全量）/ `list` / `grep <正则>` / `show <name|slug>` / `promote <name|slug>` / `status [new]` / `check` / `index` / `new <slug>` / `init`。
- 会话态：`STATUS.md`（`doing` / `next` / `blocked`，覆盖写；`brief` 顶部展示，>3 天未更新提示）。计数：`usage.json`（`show` / `grep` 命中累加；`brief` 的 FACTS 先按 confidence 把 inferred 后置，再按 hits、修改时间降序）。两者都不进 INDEX。
- 天数 = `CreationTime`，改内容不重置排队时长。
- 项目没有 `fact/` 时：`fact init` 建目录 + 规范 + 模板 + `AGENTS.md` 的 FACT 块（幂等）。
- 自动晋升：`am review`（会话启动时由 `am start` 触发；Windows 计划任务 `AgentMemory-Review` 每日兜底）扫描登记项目的 `pending-*.md`，observed 且四字段齐全 → 写全局库并归档 `fact/.promoted/`；inferred 或不完整留本机。`fact review` 是同一入口的手动触发。

- 全局库策略（全机所有 agent 可读）：`am` 只收通用内容（Write Gate 五问：会改变下次行为 / 别人依赖的承诺 / 值得留理由的决策 / 稳定事实 / 用户明确说记住；都不满足不写）；仓库专属留 `fact/`（x-/q-/v-）；`-source` 必填且仅收 observed；写入前自动把密钥/token/密码/邮箱/内网 IP 擦成 `<REDACTED:*>`、丢弃 `<private>` 段；登记项目路径与 STATUS 文本直接拒绝（review 只 HELD 不晋升）。
