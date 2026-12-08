---
summary: project 参数只吃项目名，cwd 匹配取最深；先查 references/projects.md 映射表跳过 list_projects（它 2–5 s 且容易被反复调用）
confidence: observed
detail: 触发条件：新会话要确定 cwd 对应哪个 project。根因：`project` 只接受 list_projects 返回的 name，传路径或目录名立刻报 `project not found or not indexed`；而 root_path 与 cwd 的匹配存在嵌套，取错层级会读到父仓库的图。正确做法：①cwd 等于某 root_path 或在其后代上时取**最深**那个——`D:/hermes/work2` 是 work2-prompt-bank，其下 `临时文件/1089/static-replica` 是 net1089-frontend、`临时文件/dzwy/replica` 是 dzwy-sitestar，落在子目录必须取子项目；②cwd 为空目录或无匹配 → 用 runtime context 里的 Current implementation checkout 再匹配一次；③仍无匹配：cwd 下有源码就 `index_repository({ mode: "moderate" })` 并以目录名为项目名，cwd 是空目录就别猜，拿 references/projects.md 的映射表问用户；④映射表会过期，冲突时以 `list_projects` 为准。试过但不行：①把路径当 project 传（立刻报错）；②cwd 落在 `D:/hermes/ceshi`、`D:/hermes/work` 这种"父目录没图、只有子目录各自建图"的位置时硬套父目录名；③每会话 `list_projects({ detail: "stats" })` 拉全量——实测 4,062 ms，identity 更轻。
evidence: $ list_projects → total 15；D-hermes-cheat 挂 D:/hermes/cheat、work2-prompt-bank 挂 D:/hermes/work2、net1089-frontend 挂 D:/hermes/work2/临时文件/1089/static-replica；$ Measure-Command { mcp list_projects } → 4062 ms；$ list_projects detail=identity → 同结构无节点/边列
---
