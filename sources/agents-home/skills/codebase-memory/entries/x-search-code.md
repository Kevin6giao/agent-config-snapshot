---
summary: search_code 是最后手段，单次约 16 s；前四把工具都试过才用它，且必须带窄 file_pattern
confidence: observed
detail: 触发条件：图上查不到东西，想直接全文正则兜底。根因：`search_code` 是原文本扫描，没有结构信息——它能证明"文本存在"，但不能证明"符号存在"，且大仓库单次约 16 s，比图查询贵两个量级。正确做法：顺序固定为 `search_graph` / `trace_path` / `get_file_outline` / `query_graph` → 都不行才 `search_code({ pattern, file_pattern })`，`file_pattern` 必须窄到目录或扩展名（`src/**/*.ts`），不要全省。命中后回到 `get_file_outline` 补结构，别把正则命中当结论。若怀疑是索引缺失（而不是工具选错），先跑 v-miss-ladder 那条阶梯。试过但不行：①search_code 全库扫一个常见词 → 数百命中、几十个文件，token 花光还没定位；②用 search_code 回答"谁调用 X"——它只看文本，看不出调用关系。
evidence: 耗时沿用旧版记录 ≈16 s；本次未复跑。图查询侧实测对照：search_graph 6 ms / 455 ms，query_graph 18–388 ms（cbm-daemon.log 的 mcp.request duration_ms）
---
