<!-- FACT:BEGIN -->
## 项目记忆 `fact/`
- 只写本仓库结论；格式与预算的唯一规则源 `fact/_spec.json`，形状 `fact/_TEMPLATE.md`，规则全文 `fact/README.md`。
- 开工 `fact`（brief）或 `am start`；写：`fact new <slug>` → 四字段 → `fact check` ERR=0 → 留 `pending-<slug>.md`（`am review` 自动晋升 observed+完整的条目）。
- 查：`fact search <词>`（排名）/ `fact grep <正则>` / `fact show <slug>`；用了记 `fact used <slug>`；收尾覆盖 `fact/STATUS.md`（doing/next/blocked）→ `am handoff`。
- 卫生（自动，无需人催）：`fact stale` 复验清单、`fact consolidate` 合并提案（只读）、`fact eval` hit@k；`fact check` 报相似 WARN；`am review` 晋升前拦相似/证据形态/注入。
- 一条一主题；过程、待审状态、下一步不进条目；超预算拆条。
<!-- FACT:END -->
