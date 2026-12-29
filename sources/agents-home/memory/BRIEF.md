---
summary: 全局记忆规矩正文（冷启动必读：序列、硬规矩、坑、环境事实、纪律）
confidence: observed
detail: 由 am index 从 entries/*.md 生成，勿手改；每节要点来自对应条目。
evidence: am index 自动生成
---

# AGENT MEMORY BRIEF — 开场必读

generated: 2026-12-29T09:15:11Z | entries: 15 | machine: %COMPUTERNAME% | root: %USERPROFILE%\.agents\memory

本文件是**规矩正文**，不是索引：会话第一条消息前跑 `am start`（等价读完本文件 + 项目 fact + 自动 review）。
要细节：`am search "<关键词或 id>"`。完整热区与上一会话交接见 MEMORY.md。

## 0. 冷启动序列（每次新会话先做；不依赖人工记忆）
1. 第一命令 `am start`：自动 review（把 observed 且四字段齐全的 pending 晋升进全局库）+ 重建 + 输出热区 + 项目 fact 块。
2. `am start` 报无项目 fact/ → 项目根 `fact init` 一次 → 再 `am start`；读 STATUS / PENDING / FACTS。
3. 报错先 `am search "<原文错误片段>"` 与 `fact search "<关键词>"`（排名；或 `fact grep <正则>`）；命中并将要采用时记 `am used <id>` / `fact used <slug>`。
4. 写：进全局库满足任一：① Write Gate 五问任一为是——会改变下次行为吗（偏好/边界/做法模式）／是不是别人正依赖的承诺（截止/交付/跟进）／是不是值得记住理由的决策（为什么选 X 不选 Y）／是不是以后还会再出现的稳定事实（不会明天就变）／你是不是明确说过「记住这个」；② 电脑环境配置（工具路径、PowerShell/Node 版本、系统/命令怪癖）自动记；③ 用户明确要求进全局的条目加 -user-request。-source 必填、默认 observed；取代 -supersedes、同主题 am merge；密钥/邮箱/内网 IP 写入前擦成 `<REDACTED:*>`、`<private>` 段丢弃；登记项目路径与 STATUS 文本拒收（-user-request 放行）。项目结论写 fact/，pending-<slug>.md 由 am review 自动晋升并归档 fact/.promoted/。
5. 收尾：项目 `fact/STATUS.md` 覆盖写（doing/next/blocked）→ `am handoff -note ... -failed ... -next ...`。

## 2. 动手前必看的坑（踩过一次就别再踩）
- **[L-20261225-101535-cc46] cbm MCP 工具 schema：5199 → scout 2371 tok**
  cbm MCP 工具 schema：5199 → scout 2371 tok
- **[L-20261228-092702-273d] pws.ps1 搜索层：Bing cn/Baidu 结构化结果 + 去重分级**
  pws.ps1 搜索层：Bing cn/Baidu 结构化结果 + 去重分级
- **[L-20261228-112041-5f43] 外部取证流：AGENTS 路由 + 双 SKILL 描述自动触发**
  外部取证流：AGENTS 路由 + 双 SKILL 描述自动触发
- **[L-20261229-145233-1dee] sqlite WAL 1.7GB → checkpoint(TRUNCATE)**
  sqlite WAL 1.7GB → checkpoint(TRUNCATE)
- **[L-20261229-145233-2c4e] cbm 建图 abort：.cbmignore 漏运行时目录 → 补清单**
  cbm 建图 abort：.cbmignore 漏运行时目录 → 补清单
- **[L-20261229-145234-781d] cbm auto_watch 只跟当前会话项目，其余只是快照**
  cbm auto_watch 只跟当前会话项目，其余只是快照
- **[L-20261229-145234-9637] Blender 建模：metaball/SMOOTH/cone/bevel/发壳**
  Blender 建模：metaball/SMOOTH/cone/bevel/发壳
- **[L-20261229-145234-bcca] Blender 无头渲染：OIDN CPU OOM；透明地面污染 alpha**
  Blender 无头渲染：OIDN CPU OOM；透明地面污染 alpha
- **[L-20261229-145234-cc1d] Blender 配色：AgX 去饱和 → Standard+look=None**
  Blender 配色：AgX 去饱和 → Standard+look=None
- **[L-20261229-145446-43e9] github-search 降输出：台账去首词兜底、命中截 120 字**
  github-search 降输出：台账去首词兜底、命中截 120 字、-Slug 透传、Gs-Pages 补 textLength、Format-GsRows
- **[L-20261229-145446-d572] github-search 陌生领域：in:name≤2 词**
  github-search 陌生领域：in:name≤2 词、in:readme 限复合词、discussions 找意图、code 反查文档、两轮零增量即停

## 3. 环境事实
- **[F-20261228-153703-7e53] pwc 扩展只驱动 ChromeShared，不带日常登录态**
  pwc 扩展只驱动 ChromeShared，不带日常登录态
- **[F-20261229-165717-d7e4] PS7 JSON 时间转 DateTime；中文 ps1 需 BOM**
  PS7 JSON 时间转 DateTime；中文 ps1 需 BOM

## 4. 纪律
- 报错第一动作 `am search "<错误片段>"`；命中就照做，别再试错；沿用后 `am used <id>`。
- 结论过时：新增一条并带 `-supersedes <旧id>`（旧条目保留、标 superseded、退出热区）；同主题多条用 `am merge "<标题>" --ids id1,id2 ...`。
- 踩坑/环境事实：满足五问任一、电脑环境配置自动记、或用户明确要求（-user-request）才进全局；只在单个项目成立的写项目 fact/。
- 收工：`am handoff -note "..." -failed "..." -next "..."`。
- 大输出（>60 行或 >4KB）不贴上下文：`am stash <file> --note "<是什么>"` → 只留它打印的 `[scratch]` 一行；读回 `am stash show <name> [--lines N]`；`am stash --gc 7` 清理。
- 条目预算（超限拒写，一条一主题）：标题≤40；症状≤60；根因≤150；做法≤200；验证≤300；依据≤300；失败≤150。验证与依据不得同文。