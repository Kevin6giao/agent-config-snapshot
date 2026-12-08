---
summary: 先确认瓶颈在本进程内；off-CPU（I/O 等待）占主导时，优化 Go 代码对端到端延迟零影响
confidence: observed
detail: 触发条件：整体延迟高，第一反应是"Go 代码慢"。根因：90% 延迟来自慢 SQL 或外部 API 时，减少分配、内联、池化都不改变端到端时间；CPU profile 看不出 I/O 等待，会给出"CPU 很闲所以代码没问题"的假安全感。正确做法：①`fgprof` 同时抓 on-CPU 与 off-CPU，off-CPU 占主导 = 瓶颈在外部；②`go tool pprof` 的 goroutine profile，大量 goroutine 阻塞在 `net.(*conn).Read` 或 `database/sql` = 外部等待；③分布式追踪（OpenTelemetry）看 span 分解，指名是哪个上游。确认在外部后，改的是查询、缓存、连接池、熔断，不是 Go 代码。试过但不行：①只看 CPU profile 就下结论；②先加 `sync.Pool` 再看延迟——不变，因为瓶颈在等 I/O。
evidence: 上游 SKILL.md「Rule Out External Bottlenecks First」节，诊断三件套为 fgprof / goroutine profile / OTel span breakdown（samber/cc-skills-golang v1.2.4）
---
