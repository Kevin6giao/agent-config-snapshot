---
summary: GitHub 找方案的实测台账——每行一条「结论 ← 命令/URL → 输出」，供 x-/v- 文件里的数字被复核。分三轮：一轮语法与量级、二轮官方参数全量核对、三轮零上下文冷启动复测（改的是耗时、eval 引号、issue 容器这类执行细节）。
confidence: observed
load_when: 怀疑某个数字过时 / 要验证某结论是否仍成立 / 有人问"你怎么知道" / 要重跑一次基线。
skip_when: 只按 SKILL.md 与 v- 文件执行 —— 不需要看证据链。
detail: 每行给可重跑的 URL 或命令；输出是当次抓到的原文片段。GitHub 结果数会随仓库增长漂移，量级不变即可信赖。
evidence: 本文件即台账
---

# 实测台账

| # | 结论 | 命令 / URL | 输出（原文片段） | 轮次 |
|---|---|---|---|---|
| E1 | 裸词不搜 README | `?q=pdf` / `?q=pdf+in:readme` / `?q=pdf+in:name,description`，`type=repositories` | 659k / **5.8M** / 654k | 首轮 |
| E2 | 默认按相关度，不是 star | `?q=pdf` 默认序 vs `?q=pdf+sort:stars` | 默认 38.8k→98.1k→54.2k；`sort:stars` 200k→157k→120k | 首轮 |
| E3 | fork 默认排除 | `?q=pdf` / `+fork:true` / `+fork:only` | 659k / 1.3M / 609k | 首轮 |
| E4 | `type` 拼错静默回落 repositories | `?q=pdf&type=user` | 标题 `Repository search results`，**659k**（= 裸搜同数） | 二轮 |
| E5 | `type=pullrequests` 可用 | `?q=pdf&type=pullrequests` | `Pull request search results`，**4.1M** | 二轮 |
| E6 | `type=registrypackages` 可用 | `?q=pdf&type=registrypackages` | `Package search results`，**5.5k** | 二轮 |
| E7 | `type=marketplace` 结果区加载失败 | `?q=pdf&type=marketplace` | body=`Unable to load page. Please reload page and try again`；testids 只有 `top-nav-*` | 二轮 |
| E8 | `is:internal` 在 github.com 恒 0 | `?q=test+is%3Ainternal&type=repositories` | **0 results** | 二轮 |
| E9 | `environment:local` 在 github.com 恒 0 | `?q=pdf+environment%3Alocal&type=repositories` | **0 results** | 二轮 |
| E10 | gist 搜索可用，计数在 `h3` | `gist.github.com/search?q=cat` | `h3` = `534,349 gist results`，46 个卡片，`Sort: Best match` | 二轮 |
| E11 | `sort:stars` 有效（文档未列） | `?q=pdf+stars%3A%3E1000&type=repositories` 加/不加 `sort:stars`、`sort:stars-desc` | 均 555 results；首条 `mynane/PDF`(3k) → `microsoft/markitdown` | 二轮 |
| E12 | code 搜索里 `extension:`/`filename:` 失效 | gin 内 `path:*.go` 基准 → 加 `extension:go` | 1 file → **0 files** | 首轮 |
| E13 | `symbol:` 只搜定义，且量级随收窄骤降 | gin 内 `New` / `symbol:New` / `symbol:NewServer` | 71 files → **11** → **0**；全局 `symbol:NewServer` 243k | 首轮 |
| E14 | code 搜索不支持排序；`path:"…"` 失效 | `type=code` 加 `sort:` / `path:"*.go"` | `not supported when searching code.` / **0** | 首轮 |
| E15 | 查询 >256 字符被静默截断 | 构造 252 / 302 字符查询 | 147 条 / 140 条 | 首轮 |
| E16 | 页面耗时基线 | `search?…` / `owner/name` / `blob/…` | **32.4s** / 17.9s / 12.9s（**已被 E20 修正为 2–6s，原值保留**） | 首轮 |
| E17 | 计数只认 `h2.sr-only` | 3 条结果的仓库搜索页读 `body.innerText` vs `h2.sr-only` | 0 / 3 | 首轮 |
| E18 | `Pwc-Go` 没有 `-TimeoutSec` 参数 | `Pwc-Go $u -TimeoutSec 90` | `找不到与参数名称"TimeoutSec"匹配的参数`（后续 eval 照跑，输出为空） | 二轮 |
| E19 | 文档与原始 markdown 一致（中文页有截断） | `raw.githubusercontent.com/github/docs/main/content/search-github/**` | 21 页全量取到，`searching-issues-and-pull-requests.md` 42,647 B | 二轮 |
| E20 | 现代机器上导航已不慢（32s 是冷启动历史值） | 零上下文复测：4 次搜索页 + 2 次 issue 页 + 2 次仓库首页 | 全部 **2–6s** 返回，无一次接近 32s | 三轮（冷启动复测） |
| E21 | `Pwc-Eval` 用 PS 双引号内插变量会静默失败 | `foreach ($n in 149,192) { Pwc-Eval "() => {...$n...}" }` | 只回显脚本，**无 JSON、无报错**；改单引号 JS + 逐个 `Pwc-Go` 立刻正常 | 三轮 |
| E22 | issue 页无稳定 markdown 容器 | `[data-testid="markdown-body"]` / `article.markdown-body` / `.comment-body`（issues #149 vs #192） | 前两者返回 `[]`；`.comment-body` 在 #149 有效、#192 为空 → 需退 `.markdown-body` 全量 | 三轮 |
| E23 | 裸词带 "chinese" 会落进 topics，召回全垃圾 | `?q=markdown+pdf+chinese&type=repositories` | 计数取到 null；前 6 条全无关（`cirosantilli/china-*` 等） | 三轮 |
| E24 | `in:readme` 放大后可能全是 awesome 清单 | `?q=markdown+pdf+chinese+font+in:readme+sort:stars` | 9.6k results，前 8 条全是 awesome-* 清单 → 换词失败，回退 `in:name` | 三轮 |
| E25 | 反向工具混入是稳定现象 | `?q=markdown+pdf+in:name+stars:>50+sort:stars` | 26 results：正方向 alanshaw/markdown-pdf、yzane/vscode-markdown-pdf；混入 4 条 `pdf-to-markdown` | 三轮 |
| E26 | code 搜索对 `sort:` 分两种反应：**已知键报错，未知键静默** | `repo:gin-gonic/gin func sort:updated` vs `... func sort:stars`（type=code） | 前者 `not supported when searching code. Try searching for issues instead?`；后者 **0 files，无报错**（被当普通词） | 四轮 |
| E27 | code 搜索 5 页上限，**第 6 页伪装成"无结果"** | `repo:kubernetes/kubernetes func language:go` → p=1 / 3 / 5 / 6 | 1/3/5 页各 20 行，h2 恒 `10.6k files`；**p=6 → 0 行 + `Your search did not match any code`** | 四轮 |
| E28 | `symbol:` 收窄有效（复核 E13） | `repo:gin-gonic/gin New language:go` vs `... symbol:New language:go` | 66 files → **11 files**，结果行 selector `codeResultWrapper` 正常出片段 | 四轮 |
| E29 | 裸词计数随仓库提交漂移，量级为准 | `repo:gin-gonic/gin New language:go` | **66 files**（E13 记 71，差 5） | 四轮 |
| E30 | `in:file` 在 code 搜索明确报错；非法正则明确报错 | `repo:gin-gonic/gin func in:file` / `repo:gin-gonic/gin /([a-z/` | `not supported when searching code. Try searching for issues instead?` / `Invalid regular expression` | 四轮 |
| E31 | `path:` glob 正常，带引号失效仍成立 | `repo:gin-gonic/gin path:*.go language:go` vs `path:"*.go" language:go` | 99 files / **0 files** | 四轮 |
| E32 | 通道自检基线（页面正常时这两个数一定出得来） | `?q=frida` / `?q=android`，`type=repositories` | **37.1k** / 2.2M results（跨机记录 36.6k，漂移正常） | 五轮（本机复核） |
| E33 | 2 词仍能出货 | `?q=frida+hook` | **559 results**（跨机 560） | 五轮（本机复核） |
| E34 | 5 词长句归零 | `?q=frida+hook+connect+socket+fake+server` | **0 results**，无报错 | 五轮（本机复核） |
| E35 | 同一批意图 9 条长句全 0 | 见 `v-routing` §7 清单（`popcap save file rton` / `iap server side receipt validation bypass` …） | 全部 0 results | 五轮（跨机） |
| E36 | 短词 + `in:readme` 立刻出货 | `?q=popcap+save+decrypt+in:readme` | **14 results**，第 2 条 `DreamMoonCai/Pvz2Tool`「戴夫工具箱所有开源源码」 | 五轮（本机复现） |
| E37 | `in:readme` 的召回量级 | `frida socketpair in:readme` / `frida intercept connect in:readme` / `plants zombies save editor in:readme` | 8 / 1.2k / 750 results | 五轮（跨机） |
| E38 | raw 域挂死，源码走 API | `raw.githubusercontent.com/…/RTON.kt` vs `api.github.com/repos/DreamMoonCai/Pvz2Tool/contents/<path>` | 前者 **180s 超时**被移入后台；后者 → `RTON.kt 26,705 B`、`PpDatSaves.kt 10,480 B` 落盘 | 五轮（跨机） |
| E39 | CLI `--raw eval` 不吃语句 | `--raw eval 'var t=1'` | `SyntaxError: Unexpected token 'var'`；改 IIFE `(function(){…})()` 正常 | 五轮（跨机） |
| E40 | blob 页 `table.highlight` 已失效 | `github.com/gin-gonic/gin/blob/master/version.go` 页内探测 | `table.highlight` / `[data-testid=blob-viewer]` / `[data-testid=code-viewer]` / `article` / `pre` 全部长度 0；`data-testid` 里只有 `raw-button` / `copy-raw-button` / `download-raw-button` | 六轮（本机） |
| E41 | 页内 fetch `/raw/` 链接可用（不碰 raw 域导航） | 同一 blob 页：`fetch(document.querySelector('a[href*="/raw/"]').href)` | `status 200`，`len 249`；链接形如 `https://github.com/<o>/<r>/raw/refs/heads/master/version.go` | 六轮（本机） |
| E42 | `Pwc-Eval -OutFile` 写出的是 JSON 字符串 | `Pwc-Eval $js -OutFile $tmp` → 直接落盘 vs `ConvertFrom-Json` 还原 | 直接落盘 **261 B**（多 `\"` 转义）；还原后 **249 字符 / 249 B**，末尾 `Version = "v1.12.0"\n` | 六轮（本机） |
| E43 | `download-raw-button` 触发真浏览器下载 | `Pwc-Eval` 里 `document.querySelector('[data-testid=download-raw-button]').click()` | `Downloads\未确认 567224.crdownload`（249 B，下载中）；文件名与落点由 Chrome 决定 | 六轮（本机） |
| E44 | `Pwc-Click` 只吃 ref，不吃 selector | `Pwc-Click 'download-raw-button'` | `Error: "download-raw-button" does not match any elements.` → 改用 `Pwc-Eval` 里 `element.click()` | 六轮（本机） |
| E45 | 搜索行内星数取 `a[href$="/stargazers"]` | `?q=nanohttpd in:name&type=repositories` → 行内 `a[href$="/stargazers"]`.innerText | `7.2k` / `66` / `23`；href `/NanoHttpd/nanohttpd/stargazers`；行容器 class `Result__Of4h7n` | 七轮（本机） |
| E46 | 新版 repo 页星数不在 anchor 里 | `github.com/NanoHttpd/nanohttpd` 页内探测 | `#repo-stars-counter-star` / `[data-testid=stargazers]` / `a[href$="/stargazers"]` / `a[href*="/stargazers"]` / `.Counter` **全部 null**；`[...document.querySelectorAll('button')]` 里 `/^Star/i` 命中 1 个，innerText `Star7.2k (7.2k)` | 七轮（本机） |
| E47 | repo 页主语言取 `a[href*="/search?l="]` | `github.com/JessicaTegner/pypandoc` 页内探测 | 命中 2 条：`Python 99%` / `Other 1%`；`.BorderGrid-cell span` 与 `[data-ga-click*=language]` 均空 | 七轮（本机） |
| E48 | gist 域本机不可达，不是页面竞态 | `Test-NetConnection gist.github.com -Port 443` / `Invoke-WebRequest https://gist.github.com/search?q=frida` / 同机 `github.com` | 443 → **False**；HTTPS **20s 超时**；`github.com` 同时 **200**。`Pwc-Go` 后 4×3s 轮询 eval，`location.href` 恒 `chrome-error://chromewebdata/`、`h3` 与 `.gist-snippet` 全空 | 八轮（本机） |
| E49 | `is:issue` 在网页搜索里是空操作 | `?q="Permission Denial: starting Intent"+is:issue&type=issues` vs 去掉 `is:issue`；再把 `is:issue` 挂 `type=pullrequests` | 两者都 **1.6k results**；`is:issue` + `type=pullrequests` → **82 results（全是 PR）**。切类型只认 `type=` | 九轮（本机） |
| E50 | issue/PR 正文：`.comment-body` 已死，`.markdown-body` 需去重 | jqssun/android-display-extend#16、visnkmr/wfm#444、flutter/flutter#29422、n2ray/xdesk#35 四页 DOM 计数 | `.comment-body` **4/4 页 0 命中**；`.markdown-body` 节点数 4 / 4 / 50 / 10，去重后 2 / 2 / 25 / 10（每条评论出现两次） | 九轮（本机） |
| E51 | 引号短语带数字 → 引号失效 | `?q="targetSdkVersion 34"&type=issues` vs `?q="targetSdk"&type=issues` | **744k results** vs **13.5k results**；前者接近裸词量级 | 九轮（本机） |
| E52 | `content-length` 是 gzip 后长度，不能当远端文件大小 | blob 页 `fetch` 后取 `buf.byteLength` 与响应头 `content-length`，比落盘长度 | `src/tree.go`：byteLength **24923** = 落盘 24923，头值 **6777**；`gin.go` 28663/8388；`routergroup.go` 10753/3134 | 九轮（本机） |