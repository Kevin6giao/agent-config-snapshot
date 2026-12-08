---
summary: 八步迭代——定指标 → 原子基准 → 测基准线 → 诊断 → 只改一处 → benchstat → 提交带数字 → 重复；一次改多处等于没做
confidence: observed
detail: 触发条件：瓶颈已被 profiling 定位，要动手改。根因：性能改动没有统计显著性验证就无法归因，也无法阻止后人改回去；一次改多处时 benchstat 的差异无法拆到具体手法。正确做法：①**定义指标**——延迟 / 吞吐 / 内存 / CPU，没有目标就是随机优化；②**写原子基准**，一个函数一个 benchmark，避免结果污染；③**测基准线** `go test -bench=BenchmarkMyFunc -benchmem -count=6 ./pkg/... | tee /tmp/report-1.txt`；④**诊断**，用各深挖节里的 Diagnose 行选工具；⑤**只改一处**并写解释性注释（附基准数字）；⑥**对比** `benchstat /tmp/report-1.txt /tmp/report-2.txt` 确认统计显著；⑦**提交**时把 benchstat 输出贴进 commit body，用 `perf(scope): summary` 类型，让评审者看到确切提升；⑧**重复**，报告编号递增，保留全部 `/tmp/report-*.txt` 作为审计链。多个候选方案竞争同一瓶颈时，各自在独立 worktree 里由 subagent 实现，但**测量必须串行**——共享 CPU 上并发跑基准会互相污染，即使实现是并行做的。试过但不行：①`-count=1` 跑一次就下结论；②并行跑多组基准做对比（结果不可比）；③只贴"优化了"不贴 benchstat（评审者无法判断，且下次有人改回去时没有依据）。
evidence: 上游 SKILL.md「Iterative Optimization Methodology」节，含 `-count=6`、`benchstat` 双文件对比、`perf(scope): summary` 提交类型、以及并发测量污染的 caveat（samber/cc-skills-golang v1.2.4）
---
