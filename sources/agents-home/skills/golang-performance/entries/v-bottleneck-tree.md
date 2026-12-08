---
summary: 八种 pprof 信号对应八个动作，拿到 profile 先查表再落 references，不要凭手感选手法
confidence: observed
detail: 触发条件：手上有一份 profile，不知道用哪种优化。正确做法按信号查表：①heap profile 里 `alloc_objects` 高 → 分配过多 → `references/memory.md`；②某函数主导 CPU profile → CPU 热循环 → `references/cpu.md`；③GC% 高或撞容器内存上限 → `references/runtime.md`；④goroutine 大量阻塞在 I/O → `references/io-networking.md`；⑤同一计算/请求重复多次 → `references/caching.md`；⑥O(n²) 而 O(n) 存在 → `references/caching.md#algorithmic-complexity`；⑦mutex / block profile 有热点 → 锁竞争，转 `golang-concurrency` 技能；⑧DB 时间主导 trace → 转 `golang-database` 技能。最后两条属于本技能边界外，不要在这里硬解。试过但不行：①不查表直接上 `sync.Pool`（分配不是瓶颈时纯增复杂度）；②用算法优化去解 I/O 瓶颈（改了复杂度，延迟不动）；③看到 GC 高就去调 GOGC（实际根因是每请求分配过多，应先进 memory.md）。
evidence: 上游 SKILL.md「Decision Tree: Where Is Time Spent?」八行表格与对应 references 链接（samber/cc-skills-golang v1.2.4）
---
