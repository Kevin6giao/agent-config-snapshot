---
summary: 没有 profiling 就不优化；对瓶颈位置的直觉错率约 80%，改了不是热点的代码测不出差异还留复杂度
confidence: observed
detail: 触发条件：用户说"这段慢，优化一下"，或读到可疑代码想直接动手。根因：Go 的分配/内联/GC 交互让"看起来慢"与"实际热点"经常不一致，凭代码形状判断错率约 80%；改错位置时基准测不出差异，却永久增加维护成本。正确做法：①先 `go tool pprof` 拿实际热函数（CPU profile、heap profile、`alloc_objects`）；②按 `v-bottleneck-tree` 的信号表选手法，不要凭手感；③暂时拿不到 profile 时，先写原子基准作为替代证据（一函数一基准，避免互相污染）。试过但不行：①读代码凭经验改——测不出差异，还留下无注释的"神秘优化"；②一次改多处——基准无法归因，回滚时不知道哪处有用。
evidence: 上游 SKILL.md 原文「Profile before optimizing — intuition about bottlenecks is wrong ~80% of the time」（samber/cc-skills-golang@golang-performance v1.2.4，MIT）；本地未复测该 80%
---
