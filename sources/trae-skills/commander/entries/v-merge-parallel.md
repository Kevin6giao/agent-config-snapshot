---
summary: 先画文件冲突图再合并/并行；并行需接口冻结且 dev 不自验浏览器两个条件同时满足
confidence: observed
detail: 触发条件：手上有多个 story 要派。根因：派发轮次是固定开销的倍数，轮次越少越省。正确做法：①合并——改同一批文件的相邻 story 合成一次派发（如 scene.js/main.js、base.vue 两条并一条），story 条数不等于派发次数；②并行——文件互不冲突的两条线用同一条消息里的多个 Agent 调用并行派；前提必须同时满足「接口签名已在方案里冻结并原样写进双方 prompt」与「dev 不自验浏览器」，只满足前者时后一条线会因调不到新 API 又验不了而空转，宁可串行；③dev 不自验——中间 story 的 dev 只做静态自检（vue-template-compiler 编译 / 关键符号 Grep / GetDiagnostics / go vet）后交付，浏览器全页验收与红线审计集中到 tester 一次做完，避免每个 dev 各搭一遍对照环境；canvas 内交互等静态无法自检的场景允许 dev 做一次最小冒烟，完整矩阵仍留 tester；④对照环境预置——需要与原型比对的 feature，先把「CDN → 本地 /static/** + 本地 GeoJSON」做成一次性动作写进派发 prompt。试过但不行：接口冻结但 dev 自验——两条线又被「验不了」绑回串行。
evidence: $ 并行两条件缺一 → dev 空转一轮；$ story 合并前后 → 派发轮次按文件冲突图减少
---
