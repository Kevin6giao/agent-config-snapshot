---
name: sql-lab
description: "MySQL/TiDB 优化诊断 runbook（冷启动可独立执行）。触发：SQL 慢、优化这条 SQL、看不懂 EXPLAIN、加索引/索引失效、深分页、filesort、临时表、JOIN 慢、大表 DDL/删数据、死锁/锁等待、连接池/BufferPool、MySQL 5.7/8.0 新特性、TiDB。内置 S0→S6 流程 + 116 例本地案例 + routing.tsv 路由索引。"
user-invocable: true
summary: MySQL/TiDB 优化诊断 runbook：S0→S6 流程 + 116 例本地案例 + routing.tsv 路由索引
confidence: observed
detail: 加载即按症状路由：routing.tsv → references/cases/<目录>/<编号>.md；按 S0→S6 走诊断
evidence: references/cases/*.md 116 篇；routing.tsv
---

# sql-lab

契约：读到本文件 = 立刻按 S0→S5 执行，不介绍背景。
`REF` = `~/.agents/skills/sql-lab/references`（Windows：`$env:USERPROFILE\.agents\skills\sql-lab\references`）。
`REF/routing.tsv` = 116 行，一行一例：`案例路径<TAB>标题<TAB>tags<TAB>版本<TAB>难度`。
`REF/cases/<路径>` = 案例正文（bad/good SQL、EXPLAIN 对比、原理、避坑、5.7 vs 8.0 差异）。
`REF/cases/index.md` = 全量目录（兜底用，正常路由不读）。`REF/guide/` = 上游运行指南（Docker 复现）。

## S0 就绪判定（每会话一次）
- 存在 `REF/routing.tsv` 且行数 116 → 就绪，直接 S1；缺失 → 按 S6 重建/重新拷贝，不要把缺失当"没有此能力"。

## S1 定型输入（缺证据先取证，禁止凭 SQL 猜方案）
输入三件套：① 目标 SQL ② 真实 `EXPLAIN`（含 type/key/rows/filtered/key_len/Extra）③ 相关表 `SHOW CREATE TABLE` + `SHOW INDEX` + 行数量级 + 版本（5.7 / 8.0 / TiDB）。

- 有 MySQL MCP（`mcp_mysql`，只读）：`get_schema_info(table_name:"<表>")` → `get_table_sample(table_name:"<表>",limit:5)` → `execute_sql(query:"EXPLAIN <SQL>")`；8.0 可 `EXPLAIN FORMAT=JSON <SQL>`；`execute_sql(query:"SELECT VERSION()")`。禁对写语句/生产大查询跑 `EXPLAIN ANALYZE`（会真实执行）。
- 无 MCP/无权限：只向用户要上面缺的那几项，逐项列出，不写方案草稿。
- 版本红线：5.7 不支持 降序索引、函数索引、CTE、窗口函数、Hash Join、Invisible Index、Skip Scan、直方图、INSTANT 加列；方案依赖这些时必须给 5.7 替代写法或标注升级依赖。TiDB 用 `tidb/*` 案例，不要套用 InnoDB 锁/Buffer Pool 结论。

## S2 EXPLAIN 信号 → 路由关键词

| 信号 | 解读 | 先用关键词 |
|---|---|---|
| `type=ALL\|index`、`key=NULL` | 全表/全索引扫描或没用索引 | 索引失效、隐式转换、函数、最左前缀、LIKE、OR |
| `rows` 大 + `filtered` 低 | 扫得多返得少 | 选择性、ICP、覆盖索引 |
| `Extra: Using filesort` | 额外排序 | filesort、ORDER BY、降序索引 |
| `Extra: Using temporary` | 临时表 | GROUP BY、临时表、DISTINCT、UNION |
| `Extra: Using join buffer (Block Nested Loop)` | 被驱动表无索引 | 被驱动表无索引、Hash Join、驱动表 |
| `Extra: Using index` | 覆盖索引，好信号 | 覆盖索引 |
| `Extra: Using index condition` | 索引下推 ICP | ICP |
| 大量回表 / SELECT * / TEXT | 非覆盖索引或溢出页 | 回表、覆盖索引、TEXT |
| `LIMIT <大偏移>, N` | 深分页 | 深分页、分页、游标分页 |
| lock wait / deadlock | 锁冲突 | 死锁、间隙锁、锁等待、长事务 |
| 数据量小（几千行）的 `type=ALL` | 优化器合理选择，不是问题 | 不建索引，直接说明 |

## S3 路由（Grep routing.tsv，禁止猜路径）
1. `Grep pattern "<kw1>|<kw2>|<kw3>" path "<REF>/routing.tsv" output_mode="content" head_limit=10`（关键词取 S2 列 + 用户症状原词，tags 与标题都可命中）。
2. 取 1–3 个命中，`Read "<REF>/cases/<案例路径>"`；只读命中案例，不整目录读。
3. 0 命中：换同义词再搜 1 次（例：慢→索引失效/临时表/filesort；卡→锁等待/死锁/长事务）；仍空 → 读 `REF/cases/index.md` 人工挑 1 篇；还没有 → 用原理作答并注明「sql-lab 无对应案例」。
4. 高频直达（省一轮 grep）：深分页→`indexing/1-deep-pagination.md`、`indexing/17-cursor-pagination.md`；索引失效→`indexing/2-leftmost-prefix.md`~`indexing/7-range-after-index.md`；回表→`indexing/8-covering-index.md`；子查询→`query-rewrite/21-subquery-to-join.md`；JOIN 慢→`join/36-small-drive-large.md`/`join/37-driven-no-index.md`；大表 DDL→`ddl/45-online-ddl.md`；大表删改→`ddl/48-batch-delete.md`/`optimizer/92-batch-update.md`；死锁→`transaction/74-deadlock-analysis.md`；慢查询排查方法→`optimizer/93-slow-query-diagnosis.md`。

## S4 输出（固定 5 段，顺序不变）
1. 瓶颈：引用 EXPLAIN 原始字段值 + 机制一句话（哪一步成本高）。
2. 方案：可执行 SQL 和/或 DDL（沿用用户表名/列名/索引命名风格；`ALTER TABLE ... ADD INDEX` 等）。多方案标适用边界。
3. 预期变化：改后 EXPLAIN 具体字段（type/key/rows/Extra）+ 量化收益（如回表 200 万→20 次）；禁止只写"会更快"。
4. 风险/版本：从命中案例的「避坑指南」「5.7 vs 8.0 差异」取约束（排序字段无索引、版本不支持、组合索引顺序=等值列→范围列→排序列、大表锁、分事务/主从延迟）。
5. 验证：有库 → 给前后 `EXPLAIN` 对比动作；改代码 → 索引/表结构变更走迁移文件（不直接改库），改完回归 EXPLAIN/测试；纯知识 → 给上游复现 `./scripts/run-case.sh <case-dir>`。

## S5 交付前自检（逐条过，不满足不许发结论）
- [ ] 方案证据来自真实 EXPLAIN 字段，不是只看 SQL
- [ ] 表名/列名/索引名与输入一致，DDL 可执行
- [ ] 新特性已标 5.7/8.0/TiDB 约束
- [ ] 大表 DDL/DELETE/UPDATE 已标锁风险或分批
- [ ] 没把几千行小表的 `type=ALL` 当问题
- [ ] 命中案例的避坑点已带入，不只贴 good SQL

## S6 维护/重建
- 上游：https://github.com/slowleelab/sql-lab （MIT），本地为 116 例快照。
- 更新：重新拷贝上游 `docs/cases` → `REF/cases`、`docs/guide` → `REF/guide`，然后重建 `routing.tsv`（每行 `相对路径<TAB>一级标题<TAB>CaseMeta tags<TAB>versions<TAB>difficulty`，按案例序号排序，UTF-8）。
- 复现真实 MySQL 5.7(3307)/8.0(3308)：按 `REF/guide/quick-start.md` 用上游 docker compose + `./scripts/run-case.sh`。