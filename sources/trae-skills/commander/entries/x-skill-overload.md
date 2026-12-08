---
summary: 封路——派发 prompt 里让角色一次性全量装载技能，或同时点名 4 个以上技能
confidence: observed
detail: 触发条件：写派发 prompt 时想「多装几个技能更保险」。根因：子代理装的技能越多越慢越贵，且大半用不上；技能全量点名实测 20-35KB/角色，最小集只要 8-15KB。正确做法：按 v-role-map 每个角色只点名 1-2 个主技能；触发场景型技能（ui-ux-pro-max / frontend-design / web-design-guidelines / diagnose / ralph / golang-performance）交给角色文件 .trae/agents/*.md 的内置触发表按需加载；新增/重塑界面时前端角色额外只允许一个设计类技能，默认 web-design-guidelines；技能不可用时在回传里注明「未使用技能及原因」，不得静默降级。试过但不行：全量点名后让角色自己挑——选择成本仍在，prompt 也更长。
evidence: $ 全量点名实测 → 20-35KB/角色；最小集 → 8-15KB/角色
---
