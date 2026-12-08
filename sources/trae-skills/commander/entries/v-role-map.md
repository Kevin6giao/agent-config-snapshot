---
summary: 阶段→角色→主技能固定映射，派发 prompt 只点名 1-2 个技能，其余交给角色内置触发表
confidence: observed
detail: 触发条件：进入某阶段要派子代理。根因：技能全量点名会让子代理变慢变贵且大半用不上。正确做法：需求澄清/PRD → product-architect（prd、codebase-memory）；技术方案/任务拆分 → tech-lead（codebase-memory）；后端/前端开发 → dev（codebase-memory、go-testing 或 vue-best-practices）；测试 → tester（go-testing）；代码评审 → code-reviewer（codebase-memory）；交付 → 主会话汇总成交付卡。派发依据是 prd-<slug>.json 每条 story 的 owner 字段。ui-ux-pro-max / frontend-design / web-design-guidelines / diagnose / ralph / golang-performance 属触发场景型技能，由角色文件 .trae/agents/*.md 内置触发表按需加载，不在派发 prompt 里点名。例外：story 明确是新增/重塑界面时，前端角色额外允许加载一个设计类技能（默认 web-design-guidelines）。技能不可用时回传注明「未使用技能及原因」，不得静默降级。
evidence: $ 派发 prompt 全量点名 → 20-35KB/角色；只点名 1-2 个 → 8-15KB/角色
---
