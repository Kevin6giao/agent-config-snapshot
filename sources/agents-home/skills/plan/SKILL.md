---
name: plan
description: "动手前把任务拆成可验证的小步：每步 2-5 分钟、写明文件路径、写明怎么验证，超粒度的直接砍掉。用户说「规划一下」「拆一下任务」「先别写代码」「这个怎么做」「出个方案」时加载。也用于动手前反驳前提、砍掉不该做的部分。"
summary: 动手前把任务拆成可验证小步：2-5 分钟、写文件路径、写验证；先反驳需求
confidence: observed
detail: 加载即拆任务：三条反驳必答 → 列步骤（路径+验证）→ 砍超粒度条目
evidence: entries/v-task-granularity 等 3 条
---

# plan

加载 = **开始拆任务**，不是写代码。第一个动作是把需求变成任务清单。

## 四条硬约束（违反就不是计划）

1. **每步 2–5 分钟**。超过 5 分钟说明还能拆；拆不动的，先补调研再拆。
2. **每步写明文件路径**。写不出路径 = 还没找到落点，回去查（`codebase-memory` 的 `search_graph` / `get_file_outline`）。
3. **每步写明怎么验证**。验证是命令、断言或肉眼可见的现象，不是"确认没问题"。
4. **超粒度的直接砍掉**。「提升代码质量」「优化架构」「补充测试」不是任务，是愿望。

## 拆之前先反驳

计划的第一段不是步骤，是**这份需求该不该做**。三条必答：

- 不做的后果是什么？说不出来就砍。
- 有没有更小的做法能达到 80% 效果？
- 这个改动会碰谁？（`detect_changes({ scope: "impact" })`）

答不出来就别往下拆——拆得再细也是在错的路上。

## 路由

| 情况 | 读哪条 |
|---|---|
| 任务拆不细 / 不知道一步该多大 | `v-task-granularity` |
| 不确定自己的计划算不算废计划 | `x-plan-antipatterns` |
| 需要输出模板 | `v-plan-template` |

## 来源

粒度与验证要求抄自 `obra/superpowers` 的 writing-plans 技能（"bite-sized tasks 2-5 minutes each, exact file paths, complete code, verification steps"）。本地补了「先反驳」和「砍超粒度」两条。
