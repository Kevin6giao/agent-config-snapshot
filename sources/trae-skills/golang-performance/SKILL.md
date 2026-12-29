---
name: golang-performance
description: "Go 性能优化：profiling 已确认瓶颈后，按「信号 → 模式」选优化手法。覆盖分配、CPU 热路径、内存布局、GC 调优、池化、缓存、I/O。做性能 code review、或需要基准建议时也用。不用于测量方法论（→ golang-benchmark）与调试流程（→ golang-troubleshooting）。"
summary: Go 性能优化：profiling 已确认瓶颈后按信号选优化手法（分配、CPU、内存布局、GC、池化、缓存、IO）
confidence: observed
detail: 加载即按瓶颈信号查 entries/ 与 references/；没有 profiling 不优化，改一处再测量
evidence: entries/*.md 5 条；references/*.md 6 篇
---

# golang-performance

**Persona:** Go 性能工程师。**没有 profiling 就不优化**——测量、假设、只改一处、再测量。

来源：`samber/cc-skills-golang@golang-performance` v1.2.4（MIT），本地按 fact 格式改造；`references/` 与 `evals/` 为上游原文，未改动。

## 路由

| 现在的情况 | 读哪条 | 第一个动作 |
|---|---|---|
| 还没 profile，凭感觉想优化 | `v-profile-first` | 先 pprof，直觉错率约 80% |
| 怀疑瓶颈不在自己进程里 | `v-external-first` | `fgprof` 看 off-CPU 占比 |
| 瓶颈已定位，要动手改 | `v-iteration-cycle` | 定指标 → 基准 → 改一处 → benchstat |
| 拿到 pprof 信号，不知道用哪种手法 | `v-bottleneck-tree` | 查信号表 → 进 `references/` 对应文件 |
| 想避开常见坑（Transport、热循环日志、DeepEqual…） | `x-common-mistakes` | 对表自查 |

## 三种模式（决定要不要并行）

- **Review / 架构**：扫一个包或服务，找结构性反模式（缺连接池、无界 goroutine、错数据结构）。按关注点拆最多 3 个 subagent：①分配与内存布局 ②I/O 与并发 ③算法复杂度与缓存。
- **Review / 热路径**：只分析一个函数或紧循环，**串行**，一个 subagent 足够。
- **Optimize**：瓶颈已被 profiling 定位，严格串行走 `v-iteration-cycle`。一次只改一处是纪律，不是建议。

## 三条不变的

1. **先确认瓶颈在本进程内**——90% 延迟来自慢查询或外部 API 时，减少分配毫无用处。
2. **减少分配通常 ROI 最高**——Go 的 GC 快但不免费。
3. **优化必须留注释**（附基准数字），否则下一个人会把它当"多余代码"改回去。

## 参考文件（按需，不要预读）

| 文件 | 内容 |
|---|---|
| `references/memory.md` | 分配模式、backing array 泄漏、sync.Pool、struct 对齐 |
| `references/cpu.md` | 内联、缓存局部性、false sharing、ILP、避免反射 |
| `references/io-networking.md` | HTTP Transport、流式、JSON 性能、cgo、批量操作 |
| `references/runtime.md` | GOGC、GOMEMLIMIT、GC 诊断、GOMAXPROCS、PGO |
| `references/caching.md` | 算法复杂度、预编译模式、singleflight、避免重复计算 |
| `references/observability.md` | Prometheus 指标、PromQL、持续 profiling、告警规则 |

依赖：`benchstat`（`go install golang.org/x/perf/cmd/benchstat@latest`）。
