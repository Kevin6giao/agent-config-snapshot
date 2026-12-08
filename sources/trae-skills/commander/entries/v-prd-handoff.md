---
summary: 任务清单只有 scripts/ralph/prd-<slug>.json，按 priority 取 passes:false 派发、回填、追加 progress.txt，不写 md 任务卡
confidence: observed
detail: 触发条件：进入执行阶段。根因：md 任务卡与 prd.json 双轨会漂移，跨会话恢复要读两份且易被截断。正确做法：①出清单——tech-lead 调 ralph skill 把 PRD 转成 prd-<feature-slug>.json，每条 story 带 owner；派发前核对「特殊分支 → 验收标准」一一对应，方案里写了验收标准没写等于没写（本项目曾因直辖市下钻方向写反，漏到 tester 才发现，白搭一轮修复）；收 PRD 时随机挑 1-2 条 story 按 dev/tester 视角冷读「只拿这段能直接开工吗」，还要追问就退回 product-architect 补齐；②取任务——按 priority 取第一条 passes:false；③派发——按 owner 派 dev/tester，prompt 只含 prd.json 路径 + 该 story 的 id/title/description/acceptanceCriteria + 回传格式 + 对应主技能，并明确告知「勿重读 prd.json / progress.txt」；④回收——只回传改动文件/关键决策/遗留问题/验证结果，通过即置 passes:true，learnings 追加到 progress.txt 的 ## <日期> - <story id> 段，只追加不覆盖；⑤循环直到全部 passes:true 再收口；⑥跨会话恢复只读 prd-<slug>.json 与 progress.txt。注意：两者被 scripts/ralph/.gitignore 忽略，是本地工作文件；progress.txt 只装当前 feature，收口后按 archive/YYYY-MM-DD-<feature>/ 归档并重置头部；本项目不用 ralph.sh（本机无 amp/claude/jq），由指挥官直接读 prd.json 派发。
evidence: $ scripts/ralph/.gitignore → prd-<slug>.json、progress.txt 不入库；$ 历史返工一次：方案写「直辖市下一级是区」，验收标准写成「cities[] 为空仍可下钻」，方向相反，tester 阶段才暴露
---
