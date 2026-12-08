---
summary: 一步 2–5 分钟、写死文件路径、写死验证方式；三条缺一条就该继续拆
confidence: observed
detail: 触发条件：把需求写成任务清单时，不确定一步该多大、该写多细。根因：粒度过粗的计划无法执行也无法验收——"改会话存储"这种步骤，执行者要么去猜范围，要么顺手重构别的东西；没有验证方式的步骤，做完无法判断对错，只能靠"感觉完成了"。正确做法：每步必须同时满足三件事——①**2–5 分钟可完成**（超过就再拆；拆不动说明还缺调研，先补调研）；②**写明要改的文件路径**（`packages/session/src/store.ts:120-180` 这种，写不出来说明还没定位，先用 `codebase-memory` 的 `search_graph` / `get_file_outline` 找到落点）；③**写明怎么验证**（`go test ./pkg/... -run TestX`、`curl -s localhost:PORT/health`、界面某处出现某文案，不是"确认没问题"）。三条缺一条就把这一步打回继续拆。试过但不行：①只写"实现 X 功能"（无法验收）；②写"优化性能"（没有目标和验证方式，永远不算完成）；③一步写 200 行（失败时无法定位是哪一半错）。
evidence: 粒度与三要素取自 obra/superpowers 的 writing-plans：「Breaks work into bite-sized tasks (2-5 minutes each). Every task has exact file paths, complete code, verification steps.」
---
