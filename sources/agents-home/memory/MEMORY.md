---
summary: 全局记忆热区（冷启动规则、高频坑、热区、决策、环境事实、交接）
confidence: observed
detail: 由 am index 从 entries/*.md 与 handoff 生成，勿手改；会话首条命令 am start 注入。
evidence: am index 自动生成
---

# GLOBAL AGENT MEMORY - hot zone

root: %USERPROFILE%\.agents\memory | entries: 15 | machine: %COMPUTERNAME% | updated: 2026-12-29T09:15:11Z
commands: am search "<kw>" | am add lesson "<title>" -symptom ... -fix ... | am handoff -note ...

## 0. 冷启动序列（新会话必做；global memory + project fact 联动）
1. 第一条命令：`am start`（自动跑 review 晋升 pending + 重建 + 输出本热区 + 项目 fact 块）；不要再让人工读文件或人工评审。
2. `am start` 报没有项目 fact/ → 项目根跑一次 `fact init`，再跑 `am start`。
3. 报错先 `am search "<原文错误片段>"` + `fact search "<关键词>"`（排名；或 `fact grep <正则>`）；命中并按此解决后记 `am used <id>`（全局）/ `fact used <slug>`（项目）。
4. 写：进全局库满足任一：① 过 Write Gate 五问（任一为是）：会改变下次行为吗（偏好/边界/做法模式）／是不是别人正依赖的承诺（截止/交付/跟进）／是不是值得记住理由的决策（为什么选 X 不选 Y）／是不是以后还会再出现的稳定事实（不会明天就变）／你是不是明确说过「记住这个」；② 这台电脑的环境配置（工具路径、PowerShell/Node 版本、系统/命令怪癖），发现即自动记（am add fact ... -source "env: ..."）；③ 用户明确要求进全局的条目，加 -user-request。-source 必填、默认 observed；取代 -supersedes，同主题 am merge。密钥/token/密码/邮箱/内网 IP 写入前自动擦成 `<REDACTED:*>`、`<private>` 段丢弃；登记项目路径与 STATUS 文本拒收（-user-request 放行）。项目结论写 `fact/`，pending-<slug>.md 由 am review 自动晋升 observed+完整+通过检查的条目并归档 fact/.promoted/。
5. 收尾：覆盖写项目 `fact/STATUS.md`（doing/next/blocked）→ `am handoff -note ... -failed ... -next ...`。

## 1. 高频坑（踩过多次，动手前先看）
- [L] L-20261228-092702-273d pws.ps1 搜索层：Bing ...

## 2. 热区（最近/最常命中）
- [F] F-20261229-165717-d7e4 PS7 JSON 时间转 DateTime ...
- [F] F-20261228-153703-7e53 pwc 扩展只驱动 ChromeShared ...
- [L] L-20261229-145446-43e9 github-search ...
- [L] L-20261229-145446-d572 github-search ...
- [L] L-20261229-145234-781d cbm auto_watch 只跟当前会话项目 ...
- [L] L-20261229-145234-9637 Blender 建模：metaball/SMOO ...
- [L] L-20261229-145234-bcca Blender 无头渲染：OIDN CPU ...
- [L] L-20261229-145234-cc1d Blender 配色：AgX 去饱和 → ...

## 4. 环境事实
- [F] pwc 扩展只驱动 ChromeShared，不带日常登录态 | pwc 扩展只驱动 ChromeShared，不带日常登录态
- [F] PS7 JSON 时间转 DateTime；中文 ps1 需 BOM | PS7 JSON 时间转 DateTime；中文 ps1 需 BOM

## 5. 上一会话交接（%COMPUTERNAME%）
updated: 2026-12-29T06:55:39Z
cwd: D:\hermes\浏览器搜索

### state
记忆写作预算上线：am.mjs createEntry 拒超限与 verify=evidence 同文；compact() 热区标题 clip 24；rebuildBrief 列预算；reviewProject 晋升不再复制 evidence（只 verify）、title=shortTitle(summary,40)、summary 进结论段；fact/_spec.json budget summary80/detail500/evidence300；fact.ps1 check 缺段与超预算 ERR；6 条存量拆成 6 新条（cbm 3 + blender 3）并 superseded，4 条删重复依据并压缩；两条 github-search pending 已 review 晋升(L-20261229-145446-d572/43e9)；AGENTS 全局/两项目/template 指针化；am eval 13/13，fact check 0 err；备份 %USERPROFILE%\.agents\memory\_bak\brevity-20261229-145002

### failed / dead ends
与原数值有出入：global title 40（24 仅用于热区显示截断）、verify 300（容纳 fact evidence 晋升）、cbm 条拆 3 不是 4（skip-list 否定并入 abort 条做法）

### next action
新会话 am start；fact new 按四字段预算写，超了拆条

## 6. 使用纪律
- 报错第一动作：am search "<错误片段>"，命中就照做，别再试错。
- 大输出（>60 行或 >4KB）不贴上下文：写入文件 → am stash <file> --note "<这是什么>" → 上下文只留它打印的 [scratch] 一行；读回 am stash show <name> [--lines N]；收尾 am stash --gc 7。
- 沿用了哪条：am used <id>（记为已采纳；热区按 used/hits 时间衰减排序）。
- 结论过时：am add ... -supersedes <旧id>（旧条目保留并标 superseded，退出热区）。
- 同主题多条：am merge "<标题>" --ids id1,id2 ...（合并成一条观察条目，旧条目标 superseded）。
- 踩坑/环境事实：满足五问任一、或电脑环境配置自动记、或用户明确要求（-user-request）才进全局；只在单个项目成立且不过五问的写项目 fact/。
- 收工前：am handoff -note "..." -failed "..." -next "..."。