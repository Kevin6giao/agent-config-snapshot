<!-- AGENT-MEMORY-BUNDLE v1 -->
# agent memory bundle
exported: 2026-12-03T03:53:15Z
machine: %COMPUTERNAME%
entries: 17

> 用法：把本文件传到另一台机器，执行 am import <本文件>。按 id 去重，只增不改。

<!-- ENTRY:L-20261117-180553-3bd5 -->
---
id: L-20261117-180553-3bd5
type: lesson
scope: global
tags: nextjs,gzip,content-encoding,dev-server,turbopack,json-parse
created: 2026-11-17T10:05:53Z
machine: %COMPUTERNAME%
title: next dev 对路由自设的 Content-Encoding 再压一层，前端 JSON.parse 收到 gzip 字节
status: active
---
# next dev 对路由自设的 Content-Encoding 再压一层，前端 JSON.parse 收到 gzip 字节

> 压缩（原失败路径见 `_archive/_pre-compress/`）。

**症状**：`SyntaxError: Unexpected token '\u001f', "\u001f<0x8B>..." is not valid JSON`；从 DOM 与 `fetch(...).text()` 取到的首字符都是 0x1F（gzip 魔数）。
**根因**：路由用 `CompressionStream` 压一次并声明 `Content-Encoding: gzip`（pi-web 的 `lib/json-response.ts` 对 ≥1024B JSON 这么干），Turbopack dev 又无条件压一次但只保留一条 header → 浏览器只解一层。`next start` 有 already-encoded 守卫，所以**只有 dev 坏，生产与单测都测不出来**。
**做法**：让 HTTP 层独占编码协商 —— 路由只设 `Content-Type` 传明文，dev 压所有响应、生产压且跳过已带 `Content-Encoding` 的。验证：`curl -s -D - -o body.bin -H 'Accept-Encoding: gzip' URL` 后只有一条 `Content-Encoding`，`zlib.gunzipSync` 解一次即明文（层数=1）。
**别做**：`compress: false` 关 dev 压缩 —— dev 会把路由自设的头丢掉，只剩无头 gzip 字节（537B vs 1458B 明文），比原来更坏；只在 production 开框架压缩 —— dev 侧照样冲突。

<!-- ENTRY:D-20261119-102021-4264 -->
---
id: D-20261119-102021-4264
type: decision
scope: global
tags: 交互约定,扫码,oauth,用户偏好,跨会话约束
created: 2026-11-19T02:20:21Z
machine: %COMPUTERNAME%
title: 扫码/人工授权类交互必须先停下来问用户准备好了吗，得到答复再生成二维码
status: active
---
# 扫码/人工授权类交互必须先停下来问用户准备好了吗，得到答复再生成二维码

## 结论
凡是需要用户本人动手的动作（微信扫码登录、手机确认、线下点按、插 U 盘、人脸验证），一律先把环境准备好、把命令准备好，然后明确问一句准备好了就说一声，用户确认后才启动带时效的会话（OAuth state、二维码、一次性验证码）。不要生成二维码后自己挂着轮询等用户，也不要默认用户正盯着屏幕。

## 依据
2026-11-19 workbuddy2api-panel OAuth：生成 workbuddy.cn 扫码页后直接进轮询，用户当时在忙别的没注意，poll 连问 80 轮（约 5.5 分钟）全部 code=11217 login ing，二维码白等到过期。用户原话：下次遇到扫码的需要我说准备好了开始才行，我刚刚一直干别的没注意

## 被否决的选项
生成二维码后自己 poll 等用户（QQ 扫码、微信扫码、短信验证码同理）——会话有时效，用户没空就白费，还会让状态机停在半路

<!-- ENTRY:L-20261119-143746-8760 -->
---
id: L-20261119-143746-8760
type: lesson
scope: global
tags: skills,SKILL.md,frontmatter,harness,encoding
created: 2026-11-19T06:37:46Z
machine: %COMPUTERNAME%
title: 重写 SKILL.md 时丢掉 YAML frontmatter，技能会从 agent 的技能目录里静默消失
status: active
---
# 重写 SKILL.md 时丢掉 YAML frontmatter，技能会从 agent 的技能目录里静默消失

> 2026-12-03 压缩。

## 症状
会话技能列表里没有某个技能，用户直接问「我的 xxx 技能哪去了」；但 `~/.agents/skills/<name>/SKILL.md` 文件在、内容完整、git 也有记录。

## 根因
技能注册只认 frontmatter 里的 `name` 和 `description`，正文 H1 不算数。用 write/edit 整篇重写时只留了正文标题，文件在、目录对、内容也对，却完全不进目录，且没有任何报错——静默失效。

## 正确做法
每个 `SKILL.md` 首行必须是三横线包裹的 frontmatter，至少 `name` + `description`，可选 `user-invocable` / `allowed-tools`。批量自查：遍历 skills 下每个目录，正则抓开头三横线块，检查 `name` 与 `description` 是否都存在（对 13 个技能实测全部 True 才算过）。

## 别做
只看文件是否存在、内容是否完整就判定没丢；用 `Get-Content` 直接肉眼检查——本机 pwsh 输出编码是 936，UTF-8 文件会显示成乱码，容易误判成文件损坏，实际唯一问题就是缺 frontmatter。

<!-- ENTRY:H-20261119-174146-873b -->
---
id: H-20261119-174146-873b
type: howto
scope: global
tags: linux.do,playwright-cli,user-convention,搜索,登录态,pwc
created: 2026-11-19T09:41:46Z
machine: %COMPUTERNAME%
title: 用户说「上 Linux do 上看看」= 用 playwright-cli 开 linux.do 站点内搜索页，把「你来搜索」换成自拟查询词，要登录就先让用户登录
status: active
---
# 用户说「上 Linux do 上看看」= 用 playwright-cli 开 linux.do 站点内搜索页，把「你来搜索」换成自拟查询词，要登录就先让用户登录

> 2026-12-03 压缩。用户 2026-11-19 定义的会话内约定，原话：「如果我说上Linux do 上看看 那意思就是现在运用 /playwright-cli 浏览器看看 Linux do（链接为 https://linux.do/search?expanded=true&q=（你来搜索））需要登录的话给我来登录」。

## 做法
1. 载入 playwright-cli skill，dot-source `%USERPROFILE%\.agents\skills\playwright-cli\pwc.ps1`（extension 模式，用用户真实 Chrome 的登录态）。
2. `Pwc-NewTab 'https://linux.do/search?expanded=true&q=<URL 编码后的查询词>'` —— 「（你来搜索）」是占位符，要按本轮意图推导关键词替换，别把中文括号原样传进去。
3. 碰到登录墙（未登录 / 需登录才能搜 / 403 / Cloudflare 挑战）：先按 `L-20261203-120102-pw02` 把窗口置前并确认 `visibilityState=visible`；仍要登录就直接说「需要你在刚开的这个标签页登录」，等用户登完再继续，**不要自己试账号密码**。
4. `Pwc-Snap -Grep` 或 `Pwc-Links '/t/topic/'` 取结果，按标题+链接回报，必要时进帖抓正文。
5. 收尾 `tab-close` 关掉自己开的标签页。

<!-- ENTRY:F-20261123-105216-38c6 -->
---
id: F-20261123-105216-38c6
type: fact
scope: global
tags: dsh,dsh-next,asar,profile,junction,双宿主,版本
created: 2026-11-23T02:52:16Z
machine: %COMPUTERNAME%
title: DSH NEXT 是双宿主布局：resources/app 与 profiles 各一套 @deepseek-ai，版本不同
status: active
---
# DSH NEXT 是双宿主布局：resources/app 与 profiles 各一套 @deepseek-ai，版本不同

> 2026-12-03 压缩。

## 结论
- 桌面包正本：`D:/hermes/DSH/DSH NEXT/resources/app` → `@deepseek-ai 0.2.2-rc.5`（2.0.24-next）。
- profile 侧：`%USERPROFILE%/.dsh/profiles/node_modules/@deepseek-ai` 是 220 个 junction，指向 `D:/hermes/deepseek-harness/apps/cli`，版本 `0.1.2-alpha.1`。
- `dsh-purge` 的 `enumeratePatchAiBases` 会把两套都算进去，同一补丁要在两边各自成立；0.1.2 侧没有 `dsh-persona` 身份句、没有 PTC `run_code` 加宽句、没有 `lib/pipeline.js`，strictFiles 补丁在那里必然 `pattern_not_found`。
- 判别当前实际加载哪份：看 `DSH NEXT.exe` 的 `host.js` 参数是 `resources/app.asar`（密封）还是 `resources/app`（已解开）。**asar 存在时 Electron 优先读它，改 `resources/app` 不生效。**

<!-- ENTRY:D-20261127-120543-98da -->
---
id: D-20261127-120543-98da
type: decision
scope: global
tags: browser,playwright,web_fetch,preference,tooling
created: 2026-11-27T04:05:43Z
machine: %COMPUTERNAME%
title: 需要访问网页/抓取网页内容时，一律用 playwright-cli 驱动真实 Chrome（Pwc-Go），不用 web_fetch 等其他方式
status: active
---
# 需要访问网页/抓取网页内容时，一律用 playwright-cli 驱动真实 Chrome（Pwc-Go），不用 web_fetch 等其他方式

## 结论
凡是需要打开网页、抓取页面内容、看 GitHub 页面或文档站的场景，直接用 playwright-cli：先 dot-source pwc.ps1，再用 Pwc-Go / Pwc-Eval / Pwc-Snap。不先试 web_fetch，也不用 Invoke-WebRequest 去抓 HTML 页面。

## 依据
本会话实测对照：1) web_fetch https://python-can.readthedocs.io/en/stable/interfaces.html 返回 'Error: web fetch failed: TypeError: fetch failed'，同一 URL 用 Pwc-Go 正常加载；2) api.github.com 返回 'API rate limit exceeded for 50.7.250.106'（未认证 60/h 且共享出口已耗尽），改用网页版 tree 页 + JS 提取链接成功；3) raw.githubusercontent.com 用 Pwc-Go 卡 120 秒转后台任务。结论：失败都是工具网络路径问题，不是网站问题，换 playwright 即可。

## 被否决的选项
web_fetch：本会话两次 TypeError: fetch failed，走宿主机另一条网络路径不可靠。api.github.com：未认证限流，批量取目录必失败。Invoke-WebRequest：对 raw 纯文本可用（raw.githubusercontent.com 用它秒回），但不提供渲染/JS/登录态，且用户已明确要求统一走 playwright；若将来 playwright 对某域确实失败，先回报用户确认例外，不要自行改道。

<!-- ENTRY:D-20261130-120053-d633 -->
---
id: D-20261130-120053-d633
type: decision
scope: global
tags: methodology,research,github,user-preference
created: 2026-11-30T04:00:53Z
machine: %COMPUTERNAME%
title: 先找 GitHub 现成方案对照实现，禁止逐个方法盲试——调研优先于试错（用户硬性要求）
status: active
---
# 先找 GitHub 现成方案对照实现，禁止逐个方法盲试——调研优先于试错（用户硬性要求）

## 结论
用户不接受“一个个瞎猜 + 一次一次试方法”的做法。遇到任何功能/架构/踩坑问题，第一步是去 GitHub（及同类公开源）找已经被验证过的现成方案/仓库/issue，拿到可对照的参考实现后再动手；而不是凭经验就地发明、逐条试错。

<!-- ENTRY:L-20261201-160017-0b83 -->
---
id: L-20261201-160017-0b83
type: lesson
scope: global
tags: codebase-memory,cypher,mcp,query_graph,trace_path,engine_limit
created: 2026-12-01T08:00:17Z
machine: %COMPUTERNAME%
title: codebase-memory 0.12.1 Cypher 实测边界：路径变量与 UNWIND 不可用
status: active
---
# codebase-memory 0.12.1 Cypher 实测边界：路径变量与 UNWIND 不可用

> 2026-12-03 压缩。

## 症状
`query_graph` 报 `expected token type 66, got 85 at pos 6`，或 `unexpected input at pos 49 ('UNWIND')`。

## 根因
README 列的是 openCypher 子集，实际引擎有差：路径变量绑定 `p=(a)-[:CALLS]->(b)` 未实现（连带 `length(p)`/`nodes(p)` 一起废）；`UNWIND` 在起始与 `WITH` 之后都解析失败；变长路径能跑但会被 `engine_limit` 截断、`total` 变成下界（`gte`）。

## 正确做法
要跳数用 `trace_path` 分次；列表展开放客户端做；列表字面量只在 `WHERE … IN [...]` 里可用；变长路径结果按 `has_more` 当下界，别当全量。
实测：`MATCH (a:Function)-[:CALLS*1..2]->(b:Function)` 返回 `truncation_reason: engine_limit`；`MATCH (f:Function) WHERE NOT EXISTS {(f)<-[:CALLS]-()}` 正常返回。

## 别做
以为是漏了语法而重写大小写、加空格、换 `UNWIND` —— 同样报错。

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

<!-- ENTRY:D-20261203-102255-c5c4 -->
---
id: D-20261203-102255-c5c4
type: decision
scope: global
tags: memory,hotzone,am,user-preference,design
created: 2026-12-03T02:22:55Z
machine: %COMPUTERNAME%
title: 热区第 3 段改为全量注入所有决策，废除 slice(-5) 的 FIFO 淘汰（用户要求：规矩必须永久可见）
status: active
---
# 热区第 3 段改为全量注入所有决策，废除 slice(-5) 的 FIFO 淘汰（用户要求：规矩必须永久可见）

## 根因
热区重建时 decisions 取 active.filter 里 type 为 decision 的项再 slice(-5)，是先进先出队列：每新增一条决策，最早的一条被静默顶出热区。2026-12-02 新增 b7bf 时，把 D-20261119-102021-4264（扫码/人工授权前先问用户准备好了吗）挤出首页，新会话开头看不到该规矩

## 正确做法
改 bin/am.mjs 两处：① decisions 去掉 slice(-5)，改为全量 filter；② 段3 输出改用 compact(e)，即 id 加标题，与段1/段2 格式统一，同时符合 D-20261127-122205-5e78 的 L1 渐进披露约定。改前备份 bin/am.mjs.bak.20261203

## 结论
用户定的规矩（decision）必须永久钉在热区首页，不参与任何淘汰；只有 lesson 与 hot 区才按命中分排序截断

## 依据
改后 am index：段3 列出全部 9 条决策（含此前掉线的 4264），MEMORY.md 6381B 降到 6133B（compact 比标题加结论摘要更省），仍在 8KB 红线内；am brief 输出正常

## 失败路径（试过但不行的）
上一版 slice(-5) 实测：D-20261119-102021-4264 掉线两天，直到人工审核才发现；段3 原有格式 标题竖线结论首行 还会让无结论段落的条目显示成空摘要

## 被否决的选项
继续用 slice(-5)：已实测会把用户偏好顶掉，不可接受；把 N 从 5 调到 10：只是延后问题，决策超 10 条照样掉线；段3 保留标题加结论首行摘要：体积更大且与 5e78 的只注入 id 加标题冲突

<!-- ENTRY:L-20261203-120101-pw01 -->
---
id: L-20261203-120101-pw01
type: lesson
scope: global
tags: playwright-cli,browser,profile,userDataDir,cdp,session,tabgroup,concurrency,manage.html
created: 2026-12-03T04:01:01Z
machine: %COMPUTERNAME%
title: playwright-cli 运行环境四坑：profile 指错、session 互抢、CDP 端口未就绪、标签组只增不减
status: active
---
# playwright-cli 运行环境四坑：profile 指错、session 互抢、CDP 端口未就绪、标签组只增不减

> 压缩自 612e / 0826 / a9a0 / 71be（原文在 `_archive/_pre-compress/`），四坑均已封进 `pwc.ps1`。

1. **profile 指错** → `Playwright Extension not found`（扩展其实装了）。`createExtensionBrowser` 直接把 `config.browser.userDataDir` 当目标 profile，缺省才回落 channel 默认；本机 Chrome 实跑在 ChromeShared。做法：从 `Get-CimInstance Win32_Process` 的 `--user-data-dir` 找到真实 profile 回填；免弹窗加 `PLAYWRIGHT_MCP_EXTENSION_TOKEN`。删掉 userDataDir 只会指向另一个空 profile。
2. **session 互抢** → `Browser default is not open` / attach 无返回。多 agent 共用 CDP 9333 的 default 会话。做法：每 agent 固定 `--Port` + `--session`；命令先跑，只在报 `is not open` 时 attach 重试一次；Chrome 用 `Invoke-CimMethod Win32_Process Create` 起到进程树外。别用 `Start-Job`，job 被收连 daemon 一起没。
3. **CDP 端口未就绪** → `session unavailable` / `browser 'x' is not open`，手工再 attach 又好。进程起来 ≠ DevTools 在听。做法：轮询 `http://127.0.0.1:<port>/json/version` 再 attach（`Test-PwcCdpReady`），别用定长 `Start-Sleep`。
4. **标签组只增不减** → 几十个 `Playwright · <client>` 灰组、`Tab N is not owned by this client`、`tab-close 0` 空转。根因：`register(session)` 建组、断开只 `markOrphan(grey)` 不关 tab 不删组，Chrome 没有删组 API；关完还会惰性补一个不入组的 `about:blank`。客户端通道只许操作自己的 tab，**唯一全量入口是扩展上下文 `chrome-extension://<id>/manage.html`**。做法：一个 agent 一个组（会话名从 `env:DSH_SESSION_ID` 派生）、收尾必跑 `Pwc-Done`、历史垃圾用 `Pwc-Gc`、关 tab 一律 PowerShell 侧 `tab-close` 且见 `No open tabs` 立即 break；后台 tab 的 `setTimeout` 被节流到 ~1 分钟，页面内自关不可靠。

<!-- ENTRY:L-20261203-120102-pw02 -->
---
id: L-20261203-120102-pw02
type: lesson
scope: global
tags: playwright,cloudflare,challenge,visibilityState,linux.do,click,stable,google,serp,scraping,automation
created: 2026-12-03T04:01:02Z
machine: %COMPUTERNAME%
title: playwright-cli 站点交互三坑：Cloudflare challenge 要不回可见标签、click 卡 stable、Google 会丢 site: 运算符
status: active
---
# playwright-cli 站点交互三坑：Cloudflare challenge 要不回可见标签、click 卡 stable、Google 会丢 site: 运算符

> 压缩自 3e68 / 19e0 / eb19（原文在 `_archive/_pre-compress/`）。

1. **CF managed challenge 永不通过**：goto 返回 403 + 标题「请稍候…」、`innerText` 空、等 20s 不动，console 只有 turnstile 的 `data:` CSP 报错。根因 `visibilityState=hidden` 时 turnstile 不渲染（窗口最小化也算），不是 cookie 问题。做法：`Add-Type` user32 `ShowWindow(h,9)` + `SetForegroundWindow(h)` 还原置前，5-10s 自动过。加等待、reload、删 `cf_clearance` 全无效。
2. **click 卡 `waiting for element to be visible, enabled and stable`**：ref 定到了但 5s 超时，fill/eval 正常。根因 stable 判定要连续 rAF，后台标签 rAF 不跑 → 永不满足（不是被遮挡，`elementFromPoint` 命中的就是按钮）。做法：`tab-select 0` 激活后确认 `visible` 再点，或 Pwc-Eval 里 `element.click()` 走同一 onclick。调 timeout、激活 Chrome 主窗口都没用（会被新控制台抢回前台）。
3. **Google 静默丢 `site:` 运算符**：`site:linux.do` 查询结果里 0 处目标域名，标题仍是原查询。同 profile 短时间反复查会被降权。做法：发现 0 条就退回普通关键词 + 按落点 URL 复核，或换 profile / 等一会儿。别用 heading 文本过滤域名（域名只在 link 里）。

<!-- ENTRY:L-20261203-120103-dp01 -->
---
id: L-20261203-120103-dp01
type: lesson
scope: global
tags: dsh,dsh-purge,drifted,asar,asar_still_sealed,DSH_DESKTOP_INSTALL,absentOk,targetFiles,restart
created: 2026-12-03T04:01:03Z
machine: %COMPUTERNAME%
title: dsh-purge 三件事：drifted 大面积假阳性、asar 交换被宿主连带收掉、命令行解 asar 要设 DSH_DESKTOP_INSTALL
status: active
---
# dsh-purge 三件事：drifted 大面积假阳性、asar 交换被宿主连带收掉、命令行解 asar 要设 DSH_DESKTOP_INSTALL

> 压缩自 6203 / 7d2b / 6d0a（原文在 `_archive/_pre-compress/`）。

## 1. drifted 不是真漂移
**症状**：`补丁 45/67 applied, 18 drifted（官方原文已改，需更新 pattern）`，清单 `! [#13][#14][#23][#35][#36][#38][#42][#43][#52][#53][#54][#55][#60][#69][#72][#75][#85][#86][#87][#88]`。
**根因**：判定是「文件在 + marker 没有 + pattern 一条都不中」，把三类问题压成同一状态 —— ① targetFiles 把不进 npm 包的残留源文件算进宿主（`dsh-sandbox/lib/types/escalation.js`，无 exports 无人 import）→ `#13/#14/#35/#36` 恒红；② 0.1.2 宿里根本没那段代码（persona 原生 `text`、settings 自带 `register()`、无 PTC `run_code` 加宽句）→ `#38/#42/#43/#52/#55/#60/#69/#72`，「不是被改，是压根不存在」；③ 纯缩进差异 → `#75`/`#85` 是 4 tab，pattern 写成 3/5 tab。
**做法**：targetFiles 只收入口 `dsh-sandbox/lib/index.js`（+ 源仓库路径），删掉两份 `lib/types/escalation.js`；给补丁加 `absentOk: true` 或 `absentOkKeys: ["escalation"]/["subagent"]/["api-session-controller"]/["desktop-shell"]`（`isAbsentOkPatch()`，命中则 `drifted`→`skipped`）；缩进差异走 `isLayoutSoftPatch()`/`softSettle`；**别过滤 `pattern_not_found`**，它同样是没打上，否则半打状态照样重启。改完 `core.js` 必须重启宿主。
验证：面板 `66 applied / 0 pending / 0 drifted`，asar 已交换（`app.asar` 消失、出现 `app.asar.bak`）。

## 2. asar 交换助手是宿主子进程，一重启就连带被收
**症状**：提示正在重启、桌面确实重启了，但 `app.asar` 仍在、`asar_still_sealed` 一直 True；`%TEMP%\dsh-purge-desktop.log` 只有 `asar swap: handing off restart to desktopRuntime`，没有任何 `[asar-swap]` 行。
**根因**：`spawn powershell.exe` 带 `detached: true` 只脱离终端、不改父进程，parent 仍是 `DSH NEXT.exe`；宿主重启把整棵子树杀掉，脚本死在 `Start-Sleep`，一次 `Move-Item` 都没跑。asar 被 Electron 持有，顺序必须是先杀进程、再改名、再拉起。
**做法**：写临时 `.cmd`，改 `spawn explorer.exe .cmd`，链条变 explorer→cmd→powershell（`lib/desktop.js` 约 1353 行，v1.1.94）。验证：PowerShell 的 ParentProcessId 是 cmd.exe、cmd 的父是 explorer.exe，日志出现 `[asar-swap] moved asar to bak verified`。`detached+stdio ignore`、`Start-Process`、`cmd /c start`、wscript 实测都不行。

## 3. 命令行解 app.asar 必须先设 DSH_DESKTOP_INSTALL
不设时 `findDesktopAppExecutable()` 因 `discover=false` 且 cwd 不在安装目录返回空 → `sealedAsarHandoff` 返回 null，提取根本不发生（`{aiBase:null,extracted:false}`）。设 `DSH_DESKTOP_INSTALL='D:\hermes\DSH\DSH NEXT'` 后 18 秒解出 `resources/app`；解包不改 `app.asar`、不影响运行中进程（Electron 优先 asar），换包才重启。

<!-- ENTRY:L-20261203-120104-dt01 -->
---
id: L-20261203-120104-dt01
type: lesson
scope: global
tags: dsh,tools,unknown_tool,ToolNotFoundError,UNKNOWN_TOOL,bash,pwsh,apply_patch,deadend,prompt-injection
created: 2026-12-03T04:01:04Z
machine: %COMPUTERNAME%
title: DSH 工具名必须逐字取自工具表（全小写、无驼峰变体），照着粘贴的调用块抄名字必报 unknown tool
status: active
---
# DSH 工具名必须逐字取自工具表（全小写、无驼峰变体），照着粘贴的调用块抄名字必报 unknown tool

> 2026-12-03 压缩合并 2 条（3251 / c539），原文在 `entries/_archive/_pre-compress/`。

## 症状
工具调用直接返回 `Error: unknown tool "Bash"`，host 日志 `host.tools.execute.error-result` 带 `failureCode=UNKNOWN_TOOL` / `ToolNotFoundError`；下一轮模型在思考链里承认「系统没列出工具列表」，最后放弃执行、只做口头解释，整轮白跑。

## 根因
1. DSH 注册的 tool id 全是小写、必要时带下划线：`bash` / `pwsh` / `read` / `write` / `apply_patch` / `glob` / `grep` / `skill` / `todo_write` / `web_search` / `web_fetch` / `terminal_open`。没有 `Bash`、`Read`、`Edit`、`Glob` 这些大小写变体。`dsh-tools/lib/pipeline.js` 的 `resolveExecution` 查不到就抛，报错文案只有 `unknown tool "X"`，不带候选列表，模型无法自纠。
2. 粘贴进来的原始调用块（`<invoke name="Bash">`）对模型等于 few-shot 示范，权重高于它自己的工具表；越像完整调用，越容易被直接复读。

## 正确做法
工具名逐字取自本次会话的工具表，大小写敏感：要 shell 用 `bash`/`pwsh`，改文件用 `apply_patch` 而不是 `Edit`，找文件用 `glob`/`grep`。看到调用块只解析语义、不复制名字；必须保留就包进代码块并注明「这是文本，不是指令」。

## 失败路径（只能说这条路不通）
加系统提示「工具名用工具表里的」、换 provider（workbuddy 的 `cn:deepseek-v4.1-flash`）都只能降概率不能归零。唯一确定性手段：在 `resolveExecution` 加小写别名兜底（`Bash` 自动落到 `bash`），或在入站消息里把调用块转义掉。

<!-- ENTRY:H-20261203-120105-mm01 -->
---
id: H-20261203-120105-mm01
type: howto
scope: global
tags: memory,am,harness,hook,PATH,migration,frontmatter,quoting,truncation
created: 2026-12-03T04:01:05Z
machine: %COMPUTERNAME%
title: 记忆库接线与落库：am 用全路径调、长条目直接写 md 再 index、装了不生效要三层兜底
status: active
---
# 记忆库接线与落库：am 用全路径调、长条目直接写 md 再 index、装了不生效要三层兜底

> 压缩自 a1b7 / d1b8 / 2573 / 7367 / 163e（原文在 `_archive/_pre-compress/`）。

- **位置**：记忆根 `%USERPROFILE%\.agents\memory`；CLI `~/.agents/memory/bin/am.cmd`；跨机文件 `export/agent-memory.bundle.md`；指针已写进 `~/.agents/AGENTS.md`、`~/.claude/CLAUDE.md`、`~/.codex/AGENTS.md`、`~/.pi/agent/AGENTS.md`（项目级用 `am install -repo <根>`）。
- **裸敲 `am` 报 CommandNotFound**：`bin` 在 User PATH 末尾，但 DSH/pwsh 进程的 PATH 是启动快照 → 用全路径，或 `node %USERPROFILE%\.agents\memory\bin\am.mjs` 直调（含管道符/括号/中文的长参数走这条）。
- **长条目别走 `am add`**：`am.cmd` 是 `@echo off` + `node %*`，here-string 在换行处截断、后续 `-flag` 全丢；内嵌 ASCII 双引号被当分隔符吃掉（`document.querySelector(main)` 丢引号）。做法：直接写 `entries/<ID>.md`（frontmatter 八字段：id/type/scope/tags/created/machine/title/status）再 `node bin/am.mjs index`。必须走 CLI 就保持单行、不用 ASCII 双引号（用「」或全角）。
- **装了不生效**：指针块只是文字承诺，模型对失败命令不补偿也不报警。三层兜底：`bin` 有真实 `am.cmd` 且在 PATH + Claude Code 用 SessionStart hook 注入 `additionalContext` + 其余 agent 走 AGENTS.md 与 MCP。验证：`am hook session-start` 输出合法 JSON、`am stats` entries>0、新会话能看到 MEMORY.md 热区。
- **换电脑**：`am pack` 出 zip（~0.25MB）→ 新机解压到 `%USERPROFILE%\.agents` → 双击 `bootstrap.cmd` 一键接线（重设 PATH、写 agent 指针、挂 hook、写 `.mcp.json`/`.claude.json`/codex `config.toml`，全按 `USERPROFILE` 动态算）→ 重开终端 `am brief`。只拷 `entries/` 等于搬一堆没人读的文档；直接拷 `.claude.json`/`.mcp.json` 会带硬编码 `%USERPROFILE%` 路径；拷 junction 在新机会变死链。

<!-- ENTRY:L-20261203-120106-ps01 -->
---
id: L-20261203-120106-ps01
type: lesson
scope: global
tags: powershell,encoding,bom,quoting,param-binding,null,cmd,json,silent-failure,file-io
created: 2026-12-03T04:01:06Z
machine: %COMPUTERNAME%
title: PowerShell 5.1 坑位合集：编码 BOM / 引号与 $ / 参数绑定 / 空值 null / cmd 批处理 / Replace 静默清空文件
status: active
---
# PowerShell 5.1 坑位合集：编码 BOM / 引号与 $ / 参数绑定 / 空值 null / cmd 批处理 / Replace 静默清空文件

> 压缩自 10 余条（原文在 `_archive/_pre-compress/`）。**报错原样保留，按报错搜仍能命中。**

## 报错清单（可直接当搜索串）
- 引号与 `$`：`error: too many arguments: expected 2, received 3` · `Unexpected token "" while parsing css selector ""` · `变量引用无效。':' 后面的变量名称字符无效。` / `InvalidVariableReferenceWithDrive`
- 编码/BOM：`Missing ')' in method call` · `Unexpected token 大括号 in expression or statement` · `An empty pipe element is not allowed`（报错行显示 `鏉＄洰鍦?entries` 这类乱码）· `Invalid package config` / `ERR_INVALID_PACKAGE_CONFIG` · `f 不是内部或外部命令`（.cmd 里有中文）
- 参数绑定：`无法将 System.String 类型的值转换为 System.Management.Automation.SwitchParameter`
- 空值：`Value cannot be null. Parameter name: input`
- 静默失败：`无法将值 转换为类型 System.Char`（`.Replace(char,char)` 重载选错）

## 根因（一句话版）
1. PS 5.1 按 ANSI(936) 解码**无 BOM** 的脚本/数据 → 中文乱码后引号括号被吃、语法树崩；`-Encoding utf8` 在 5.1 是**带 BOM**，于是乱码+BOM 双毛病（`write` 默认无 BOM，`edit` 还会抹掉 BOM）。
2. cmd.exe 按 936 逐行解码批处理，不认 UTF-8 也不认 BOM → 汉字字节被拆到元字符位；`chcp 65001` 写在第二行无效。
3. PS 5.1 传原生参数只包双引号不转义内层，CRT 重新分词；`$PSNativeCommandArgumentPassing` 只在 7.3+。
4. 双引号先插值：`$stargazers` 展开成空 → JS 收到 `a[href=]`；`$idx:` 的冒号被当 drive 限定符。
5. `$raw` 与 `$Raw` 同一变量；`Get-Content` 空结果的 AutomationNull 强转仍是 `$null`。
6. 非终止错误：赋值右侧抛错不进 `catch`，变量保持 `$null` → 后续 `-replace`/字符串拼接都成了空，`WriteAllText` 照写不误，控制台还打印成功。**归档时真清空过一个条目（剩 3 字节）。**

## 做法
- 写 `.ps1` 后立刻补 BOM：`[IO.File]::WriteAllText($p,(Get-Content -Raw -Encoding UTF8 $p),(New-Object Text.UTF8Encoding($true)))`，再用 `[ScriptBlock]::Create` 自检。
- 改数据文件交给 node（`JSON.parse` → 改 → `JSON.stringify(…,2)` → UTF-8 无 BOM 写盘）；已毁中文靠备份，别逆向救编码。
- `.cmd/.bat` 优先纯 ASCII；要中文用 CP936 写盘（无 BOM）。
- 传 JS 给 playwright-cli 走 `Pwc-Eval`（base64，零引号）；手写就 JS 内不用 `$`（用 `[href*=stargazers]`）。
- 双引号里变量带冒号写 `"${idx}:"`；局部变量别与开关参数仅大小写不同（`$raw`→`$json`）；读可能为空文件用 `if ($cur) { $cur } else { '' }`。
- 去 BOM 用 `-replace` 或 `.TrimStart([char]0xFEFF)`，别用 `.Replace(char,char)`；写文件前断言长度、批量搬文件先复制校验再删源。

<!-- ENTRY:L-20261203-120107-wi01 -->
---
id: L-20261203-120107-wi01
type: lesson
scope: global
tags: windows,端口占用,bind,常驻服务,workbuddy2api-panel,go,goos,build,elf
created: 2026-12-03T04:01:07Z
machine: %COMPUTERNAME%
title: Windows 本机两件事：后台 job 起的常驻服务会占死端口、go build 不加 GOOS 覆盖会产出 Linux ELF
status: active
---
# Windows 本机两件事：后台 job 起的常驻服务会占死端口、go build 不加 GOOS 覆盖会产出 Linux ELF

> 2026-12-03 压缩合并 2 条（fd35 / a10d），原文在 `entries/_archive/_pre-compress/`。

## 1. 后台 job 起常驻服务 → 用户双击启动脚本必然 bind 失败
**症状**：`http: listen tcp 127.0.0.1:7863: bind: Only one usage of each socket address`，进程几行日志后 `exit=1`，用户报「网关启动失败」。
**根因**：assistant 用 `run_in_background` 起的实例还活着并持有 LISTEN 套接字，用户按文档再起一个实例；启动脚本没有端口占用检测，错误看起来像程序坏了。
**做法**：① 起进程前 `Get-NetTCPConnection -LocalPort PORT -State Listen` 查占用；② 用 `Invoke-CimMethod Win32_Process Create` 包 `cmd /c` + 重定向日志起进程（脱离会话，任务结束不被回收）；③ 启动脚本做成幂等：已在运行就直接打开面板、退出 0；④ 后台 job 用完 `job_kill` 释放端口。
**别做**：只在 .cmd 里加 `pause` 让用户看报错；把常驻服务留在 `run_in_background` 的 pwsh job 里（会话结束就没了）。

## 2. 本机 `go env GOOS=linux`，`go build` 产物是 ELF
`%USERPROFILE%\go\go1.24.0` 的 GOOS 被设成 linux：`go build` exit code 0，但产物是 ELF（文件名还是 `.exe`），Windows 报「不是此操作系统平台的有效应用程序」，文件头是 ELF 而非 MZ。
**做法**：任何 build 前显式 `$env:GOOS=windows; $env:GOARCH=amd64; $env:CGO_ENABLED=0`。`go.mod` 要求高版本时 Go 会自动拉 `toolchain@...windows-amd64`（已缓存在 `%USERPROFILE%\go\pkg\mod\golang.org\`），不用手装。