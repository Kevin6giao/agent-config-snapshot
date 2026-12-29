---
summary: 搜索引擎实测（playwright-cli / pws.ps1）
confidence: observed
detail: 2026-12-25 在 extension 模式（真实 Chrome，v0.7.0）实测。所有数字是本机当次观测，换环境可能变。
evidence: skills/playwright-cli/references/search-engines.md
---

# 搜索引擎实测（playwright-cli / pws.ps1）

2026-12-25 在 extension 模式（真实 Chrome，v0.7.0）实测。所有数字是本机当次观测，换环境可能变。

## 引擎矩阵

| 引擎 | 状态 | 搜索 URL | 页内同源 fetch |
|---|---|---|---|
| bing | 可用，英文/技术默认 | `https://cn.bing.com/search?q=<urlenc>&ensearch=1`，翻页 `&first=<(page-1)*10+1>` | 可用（200，9 行与 DOM 一致） |
| baidu | 可用，中文默认 | `https://www.baidu.com/s?wd=<urlenc>`，翻页 `&pn=<(page-1)*10>` | 可用（200，`rn=20` 时 18 行） |
| duckduckgo html | 本机不可用（超时） | `https://html.duckduckgo.com/html/?q=…` → `ERR_CONNECTION_TIMED_OUT` | — |
| google | 本机不可用（超时） | `https://www.google.com/search?q=…` → `ERR_CONNECTION_TIMED_OUT` | — |

`www.bing.com` 直连会被反爬重定向回首页（见项目文档 `Bing-火焰检测最佳方案.md`）；固定用 `cn.bing.com` + `ensearch=1`。`html.duckduckgo.com` 与 `www.google.com` 探测结果为 `chrome-error://chromewebdata/`，不预置为引擎。

## Bing 结果行

- 容器：`#b_results`；结果行：`#b_results li.b_algo`（`fire smoke detection YOLO26` 第 1 页 9 条，`first=11` 第 2 页 14 条）。
- 标题：`li h2 a` 的 `innerText`。
- 真实 URL：`h2 a[href]` 是跳转链 `https://www.bing.com/ck/a?...&u=a1<base64url>`；取 `u` 参数、去掉 `a1`、`base64url` 解码得真实地址（实测解出 `platform.ultralytics.com/...`、`www.mdpi.com/...`、`www.frontiersin.org/...`）。
- 摘要：`.b_caption p`（存在时）或 `.b_caption` 最后一行；日期常在摘要开头，形如 `May 1, 2026 · ...` / `Nov 12, 2026 · ...`，正则剥离后写入 `date`。
- 结果行子元素：`STYLE`、`DIV.b_tpcn`、`H2`、`DIV.b_caption hasdl`。
- 广告：行 class 含 `b_ad` 或内含 `.b_ad`（探测查询当时为 0 条；过滤规则按此）。

## Baidu 结果行

- 容器：`#content_left`；结果行：`#content_left .result`（同时带 `c-container`）。
- 标题：`h3 a` 的 `innerText`。
- 真实 URL：行属性 `mu`（实测 `https://cloud.tencent.com/developer/article/2547303`）；`h3 a[href]` 是 `www.baidu.com/link?url=...` 跳转。`mu` 缺失时退回链接并把 host 置空。
- 摘要：`[class*="summary"]`（实测 `.cos-color-text-tiny summary-gap_68jXq`）；日期：`[class*="prefix-time"]`（`2025年7月27日`）；来源：`[class*="source"]`（`腾讯云计算`）。
- 广告过滤：行文本前 120 字符出现 `广告` 徽标，或行内带 `[data-tuiguang]` / `class*="tuiguang"`。
- 分页：`pn=10` 第 2 页首条为 `Research and application of deep learning object detection methods for forest fire smoke recognition`，条数 10；加 `rn=20` 时同页 18 条。

## 返回形状（Pws-Search）

每项 `{ q, engine, page, status, url, title, blocked, error, count, rows[] }`；行：

```json
{"rank":1,"title":"…","url":"https://…","host":"platform.ultralytics.com","snippet":"…","date":"May 1, 2026","source":null,"tier":"official","score":9}
```

- `blocked=true`：命中验证码/安全验证文本；`error` 给出 `anti-bot page`、`no result container (redirected or blocked)` 或 `no organic rows parsed (selectors may have changed)`。
- `status` 非 200 先按 `-Retries` 退避重试；429/504 不重试到超时。
- `tier` 分层：`low`（采集站，-3）< `other` 0 < `community` 1 < `forum` 2 < `repo` 3 < `official`/`paper` 4。
- `score` = tier 分 + 日期时效（≤365 天 +2，≤730 +1，>1095 −1）+ 查询词命中率（≥0.8 +2，≥0.5 +1）+ 摘要长度（≥80 字符 +1）。跨 `-Rank` 时按 `score` 降序、原 rank 升序重排。
- 去重键：`scheme://host(去 www)/path(去尾斜杠)`，去掉 `utm_*`、`spm`、`ref`、`source`、`from`、`wfr`、`for` 查询参数。

## Pws-Read 主内容

- 候选容器：`article`、`[role="main"]`、`main`、`.markdown-body`、`.post-content`、`.article-content`、`.article-body`、`.entry-content`、`.content-body`、`#mw-content-text`、`#content`；选文本最长且 ≥200 字符的候选，否则 fallback `body`。
- 剥离：`script/style/noscript/iframe/svg/canvas/nav/header/footer/aside/form/button`、`[aria-hidden="true"]`、`class*=cookie/newsletter/breadcrumb/sidebar`。
- 输出：`{requestedUrl, finalUrl, host, site, title, published, status, chars, text, hint}`；`status` 取 `performance.getEntriesByType("navigation")[0].responseStatus`。
- 实测：MDPI 论文页 `chars=106069`、标题正确；Ultralytics 数据集页 `chars=2136`、`status=200`；单 URL 读约 14 s（含导航与 eval，`pwc.ps1 read -Json` 的 `elapsedMs=14058`）。

## 用法

```powershell
pwc.ps1 search 'fire smoke detection YOLO26' -Engine bing -Top 10 -Rank -Json
pwc.ps1 search '火焰检测 YOLO' -Engine baidu -Top 10 -Rank -Json
pwc.ps1 read 'https://www.mdpi.com/1424-8220/26/22/7139' -Max 60000 -Json

# 同一会话批量（多条查询一次 eval；约 2 条/次；引擎切换各需一次导航）
. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"
. "$env:USERPROFILE\.agents\skills\playwright-cli\pws.ps1"
Pws-Search -Query 'fire smoke detection YOLO26', 'yolo26 fire dataset|baidu' -Top 10 -Rank
Pws-Read -Url @('https://…') -Max 60000
Pwc-Done
```

- 单引擎单查询脚本模式约 15.8 s（含引擎首次导航）；Bing+Baidu 混合 2 条 20.4 s。
- 批量并发默认 2（同源 fetch）；避免默认值以上并发，先观察是否 429/blocked。
- `pwc search|read` 不自动收尾，结束跑 `pwc.ps1 done`。