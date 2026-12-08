---
summary: 七个高频错误各带对照修法——无 profiling 优化、默认 Transport、热循环日志、panic 控制流、无基准 unsafe、容器不调 GC、生产 DeepEqual
confidence: observed
detail: 触发条件：写或评审 Go 性能相关代码。逐条自查：①**没 profiling 就优化** → 先 pprof，直觉错率约 80%；②**默认 `http.Client` 不带 Transport** → `MaxIdleConnsPerHost` 默认只有 2，按实际并发度设；③**热循环里打日志** → 日志调用阻止内联，且即使级别关闭也会分配，用 `slog.LogAttrs`；④**`panic`/`recover` 当控制流** → panic 要分配并展开栈，用 error 返回；⑤**没有基准就上 `unsafe`** → 只在 profiling 证明热路径有 >10% 提升时才正当；⑥**容器里不调 GC** → `GOMEMLIMIT` 设成容器内存的 80–90%，避免被 OOM kill；⑦**生产用 `reflect.DeepEqual`** → 比类型化比较慢 50–200 倍，用 `slices.Equal` / `maps.Equal` / `bytes.Equal`。试过但不行：①把 `DeepEqual` 换成手写循环但不预分配——仍然慢；②用 `recover` 做错误分支——pprof 里表现为 `runtime.gopanic` 热点，等于把错误处理变成性能问题。
evidence: 上游 SKILL.md「Common Mistakes」七行表（含 MaxIdleConnsPerHost=2、50–200x、GOMEMLIMIT 80–90% 等具体数字），samber/cc-skills-golang v1.2.4
---
