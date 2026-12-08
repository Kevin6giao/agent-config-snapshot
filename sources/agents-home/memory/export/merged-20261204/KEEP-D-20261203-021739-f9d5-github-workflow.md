<!-- ENTRY:D-20261203-021739-f9d5 -->
---
id: D-20261203-021739-f9d5
type: decision
scope: global
tags: github,search,advanced-search,code-search,syntax,api-rate-limit,playwright-cli,user-preference
created: 2026-12-03T02:17:39Z
machine: %COMPUTERNAME%
title: GitHub 作业规程（合并版）：找方案一律从 /search/advanced 高级搜索表单进，禁止手拼 /search?q=；code 搜索语法与 API 限流一并记这里
status: active
---
# GitHub 作业规程（合并版）：找方案一律从 /search/advanced 高级搜索表单进，禁止手拼 /search?q=；code 搜索语法与 API 限流一并记这里

## 结论
去 GitHub 找现成方案 / 参考仓库 / issue 时，**入口只有一个：https://github.com/search/advanced 高级搜索表单**，用表单字段拼条件，把生成出来的查询串当模板复用。
**手拼 `/search?q=<裸词>&type=...` 的做法已作废**（用户 2026-12-03 明确：后续都用高级搜索页，手拼那条丢掉）。
**不走 GitHub API**：未认证 search 10 req/min、core 60/h，批量必 403；一律用 playwright-cli 抓网页版结果。
本条是全库唯一的 GitHub 作业入口，2026-12-03 由三条旧条目合并而成（见文末「合并来源」）。

## 正确做法
1) 打开高级搜索页（真实 Chrome，见 D-20261127-120543-98da）：
   `. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"; Pwc-NewTab 'https://github.com/search/advanced'`
2) 用表单字段代替手写限定符，常用字段 → 产出的限定符：
   - 关键词 + `in:` 选项（name / description / readme / topics）→ 决定裸词落在哪
   - Stars 区间（`>N` / `N..M`）、Forks 区间 → `stars:` / `forks:`
   - Language（下拉）、License（下拉）→ `language:` / `license:`
   - Updated（最近 N 天 / 日期区间）→ `pushed:`
   - 文件名、Path、仓库归属 → `filename:` / `path:` / `user:` / `org:`
   - 勾选项 → `is:public/private`、include forks、include archived
3) 点 Search，让页面自己拼 URL（形如 `stars:>=1000 language:go pushed:>2026-01-01`），把该 URL 当模板复用，不手写
4) 抓结果：`Pwc-Links '/owner/repo'` 或 `Pwc-Eval` 读 `[data-testid="results-list"]` 子项，按 star 排序口径直接拿
5) 只有需要精确定位到代码内容时，才切 code 搜索 tabs，用下面「依据」里的限定符语义组查询
6) 收尾：`Pwc-Done`（扫灰组 + 关自己的 tab + detach）

## 依据
code 搜索语法（官方页 https://docs.github.com/en/search-github/github-code-search/understanding-github-code-search-syntax ，2026-12-02 实测抓取）：
- 裸词同时匹配「文件内容」和「文件路径」；`content:` 限定只匹配内容不匹配路径
- 空白分隔的多词 = AND；支持 OR / NOT / 括号：`(language:ruby OR language:python) AND NOT path:"/tests/"`
- 精确匹配（含空白）用双引号；引号内只认 `\"` 和 `\\` 两种转义，其他反斜杠原样保留
- `repo:` 必须写全名 owner/name，不支持正则/部分匹配；`org:` / `user:` / `enterprise:` 同样要全名
- `language:` 取值见 github-linguist/linguist 的 languages.yaml；`license:` 用 SPDX 关键字（MIT / Apache-2.0 / CC）
- `path:` 支持 glob `*` `**` `?`，`/` 前缀锚定开头，`**` 才跨子目录；引号内 glob 失效
- `symbol:` 走 Tree-sitter，只搜定义不搜引用，支持正则（`symbol:/^String::to_.*/`）；语言白名单 21 种：Bash/C/C#/C++/CodeQL/Elixir/Go/JSX/Java/JavaScript/Lua/PHP/Protobuf/Python/R/Ruby/Rust/Scala/Starlark/Swift/TypeScript
- `is:` 取 archived / fork / vendored / generated，可用 NOT 反转（`log4j NOT is:fork`）
- 正则用 `/.../`，内部 `/` 要转义（`/^App\/src\//`）；支持 `\n` `\t` `\x{hhhh}`；不支持 look-around
- 默认大小写不敏感；区分大小写写 `/(?-i)True/`
- 所有部件之间必须有空格（括号内除外）；**不合规写法不报错，静默当普通词** —— 最容易白跑一轮的地方

API 限流（2026-11 实测，见合并来源 a1b5）：
- 未认证 search **10 req/min**、core **60 req/hour**，两个配额独立；`/search/repositories` 会回 `403 API rate limit exceeded`
- 例外场景确实要打 API：先 `GET /rate_limit` 看 `resources.search.remaining`，串行 + 间隔 ≥6s；配 `GITHUB_TOKEN` 后 search 升到 30/min

## 验证
地址栏查询串由表单生成且含 `stars:` / `language:` / `pushed:` 这类限定符；同条件重复搜索两次结果一致（说明不是靠猜语法）；首屏就是 star 排序的候选仓库；抓取走 `[data-testid="results-list"]` 而非 API。

## 失败路径（试过但不行的）
- 手拼 `/search?q=<裸词>&type=code`：条件全靠记忆猜限定符名，拼错静默返回空结果（原 e828 第 4 步，用户 2026-12-03 判定作废）
- 只丢关键词不做语言/star 限定：返回大量废弃 demo 仓库，等于没筛
- 走 api.github.com 批量取目录：未认证 60/h，第二页就 403（实测出口 IP 已被共享耗尽）
- `repo:` 写成部分仓库名（`repo:linguist`）：完全匹配不到，必须 owner/name
- 在引号里指望 glob（`path:"src/*.js"`）：glob 在引号内被禁用，只匹配字面量
- 把 issues / users 的搜索语法套到 code 搜索：两套限定符不通用
- 用 Google `site:github.com` 代搜：自动化查询多了会丢 `site:` 运算符（L-20261118-171830-eb19），且拿不到代码级结果

## 被否决的选项
- 手拼搜索 URL：拼错不报错、静默返回空，白烧轮次（用户 2026-12-03 明确丢掉）
- 只看裸词搜索结果：噪音压倒信号，裸词还同时匹配路径与内容
- 走 GitHub API：未认证配额太低，批量必 403；网页版还能拿到 star 排序
- 用 web_fetch / Invoke-WebRequest 抓 GitHub 页面：见 D-20261127-120543-98da，统一走 playwright-cli 真实 Chrome
- 只读语法文档不落库：下次会话重读一遍，本条就是为消除这个重复成本

## 合并来源
2026-12-03 合并以下三条（均已归档到 `entries/_archive/`，仅保留追溯价值）：
- `L-20261117-154503-a1b5` —— GitHub API 未认证限流（10/min、60/h）与绕开方式
- `D-20261202-101248-e828` —— code search 语法全表；其第 4 步「手拼 /search?q=」按用户指示作废，其余语法内容已并入本条目「依据」
- `D-20261202-172128-b7bf` —— 用户硬性要求：入口改高级搜索表单；其字段→限定符对照表已并入本条目「正确做法」

## 相关
- `D-20261130-120053-d633` —— 调研优先于试错（通用纪律，不限 GitHub，未合并）
- `D-20261127-120543-98da` —— 访问网页一律 playwright-cli 真实 Chrome（未合并，通用）
- `L-20261202-101425-7367` —— 写库长条目走命令行会被截断，落库要直接写 md 再 am index

