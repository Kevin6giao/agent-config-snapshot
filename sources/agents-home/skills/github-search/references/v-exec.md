---
summary: 执行层——怎么拼 URL、怎么驱动浏览器、怎么从 DOM 取到真数字（计数/结果行/文件内容/gist），含耗时基线与 pwc 的 5 个坑。
confidence: observed
load_when: 要写或改抓取脚本 / 校验脚本失效（GitHub 改版）/ 计数取到 0 或取到侧栏数字 / 要读某个文件内容 / 要抓 gist。
skip_when: 查询已经拼好并且第一页已有合理结果 —— 不需要知道选择器。
detail: 只用 github.com 与 gist.github.com。`raw.githubusercontent.com` 直连导航实测 180s 超时，取源码一律按 §6 在 blob 页里页内 fetch（不走 api.github.com）。浏览器驱动细节归 skill playwright-cli，本文件只写"GitHub 页面怎么读"。
evidence: evidence.md E7、E10、E16、E18、E20-E22
---

# 执行层（URL / 驱动 / 抓取）

## 1. 只在这两个域名里完成

| 要什么 | URL |
|---|---|
| 仓库 / 代码 / issue / PR / 讨论 / 用户 / 包 / topic / 提交 | `https://github.com/search?q=<urlencode 查询串>&type=<类型>` |
| **gist** | `https://gist.github.com/search?q=<查询串>`（独立域，不吃 `type=`） |
| Action / App | `https://github.com/marketplace?query=<词>`（`type=marketplace` 页面在但结果区加载失败） |
| 读文件 | `https://github.com/owner/name/blob/<分支>/<路径>`；要原文**不要**加 `?raw=true`（会跳到 raw 域挂死）→ 按 §6 取 `/raw/` 链接页内 fetch |
| 仓库内找文件 | 仓库页按 **`t`**（file finder，不受代码索引限制） |
| 可视化拼查询 | `https://github.com/search/advanced`（当语法生成器用，不必提交） |

拼 URL 与提交表单**完全等价**（同条件同结果数），所以永远直接拼，不进表单页。翻页 `&p=2`（代码搜索最多 5 页）。

## 2. `type` 取值（拼错会静默回落 repositories）

| 值 | 标题 | 备注 |
|---|---|---|
| `repositories` | Repository search results | 默认；回落目标 |
| `code` | Code search results | 必须带 `repo:` |
| `issues` | Issue search results | 含 PR |
| `pullrequests` | Pull request search results | 只要 PR |
| `discussions` / `commits` / `users` / `packages` / `wikis` / `topics` | 各自 *search results* | commits 只默认分支 |
| `registrypackages` | Package search results | `packages` 的等价写法 |
| `marketplace` | Marketplace search results | **结果区加载失败**，改用 `marketplace?query=` |

## 3. 抓取：计数、结果行、文件内容

```js
// 结果校验（每个 type= 查询拼完必做）
() => {
  const rows = [...document.querySelectorAll('[data-testid=results-list] > div')]
    .filter(d => !/duplicateInfoBar/.test(d.className));   // 提示行不必然存在，不能盲跳首行
  return JSON.stringify({
    title: document.title.slice(0, 40),                    // 防 type 拼错回落
    count: (document.querySelector('h2.sr-only') || {}).innerText || '?',  // 计数只认这里
    n: rows.length,
    rows: rows.slice(0, 3).map(r => r.innerText.split('\n').filter(Boolean).slice(0, 2).join(' / '))
  });
}
```

```js
() => document.querySelector('article.markdown-body').innerText            // README 正文
() => document.querySelector('a[href*="/raw/"]').href                      // blob 页 → 原始文件地址
() => [...document.querySelectorAll('.react-directory-filename-column a')] // 目录列表
     .map(a => a.textContent.trim())
() => [...document.querySelectorAll('.comment-body')].map(e => e.innerText) // issue/PR 正文+评论
```

**blob 页取正文：`table.highlight` 已失效**（新版 React 页面里没有这个容器，`innerText` 长度为 0）。现在只有三个 `data-testid` 锚点：`raw-button` / `copy-raw-button` / `download-raw-button`，加 `a[href*="/raw/"]`。取原文一律按 §6 的配方走，别再去抓渲染正文。

**issue/PR 页没有稳定的 markdown 容器**：`[data-testid="markdown-body"]` 与 `article.markdown-body` 常返回空；`.comment-body` 有效但并非每个 issue 都有（有的正文在别的容器）。取不到就退 `.markdown-body` 全量，**不要**因此判定"这页没内容"。

| 抓什么 | 位置 |
|---|---|
| 结果计数 | `h2.sr-only`（文本 `N results` / `N files`）。`body.innerText` 会拿到侧栏 Code 分区计数 → 假 0 |
| 仓库/issue/PR/讨论/用户/提交/包/wiki/topic 结果行 | `div[class*="Result__"]`（内层 `resultRow__`；类名 hash 随构建变，用前缀匹配） |
| 代码结果行 | `div[class*="codeResultWrapper__"]`（innerText 直接带片段，不用展开） |
| 非结果行 | `div[class*="duplicateInfoBar__"]`（"Files with identical content are grouped together"） |
| **gist 计数** | **`h3`**，文本 `N gist results`（该页没有 `h2.sr-only`）；结果卡片 `.gist-snippet` |

## 4. 驱动与坑（pwc）

```powershell
. "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"
$q = 'pdf in:name,description stars:>1000 language:go sort:stars'
$u = "https://github.com/search?q=" + [uri]::EscapeDataString($q) + "&type=repositories"
Pwc-Go $u; Pwc-Eval $js; Pwc-Done
```

| 坑 | 现象 | 做法 |
|---|---|---|
| 搜索页慢 | 冷启动历史值 **32s**（仓库首页 17.9s、blob 页 12.9s）；零上下文复测 8 次导航均 **2–6s**（E20） | 超时给 ≥60s；>10s 无返回按 `x-failures` §4 查，别拿"慢"当免检 |
| `Pwc-Go -TimeoutSec 90` | **参数不存在**，该调用失败但后续 eval 照跑，看着像"没输出" | `Pwc-Go` 只接 `-Url`；超时交给上层工具的超时参数 |
| gist 域导航竞态 | `Pwc-Go` 后立刻 eval → `Execution context was destroyed`，或 `location.href` 是 `chrome-error://` | 隔 1 秒重跑一次 eval |
| 收尾 | 会话残留 tab / 灰组 | 每条路径结束 `Pwc-Done` |
| **PS 双引号拼 eval** | `foreach` + `"() => {...$n...}"` 这种内嵌引号写法，`Pwc-Eval` **静默失败**：只回显脚本，无 JSON、无报错 | eval 的 JS 一律单引号；要循环就逐个 `Pwc-Go` + 单引号 eval，别在双引号里插变量 |
| **`--raw eval` 里写语句** | 走 CLI 的 `--raw eval` 时传 `var t=1` 这类语句 → `SyntaxError: Unexpected token 'var'` | `--raw eval` 只吃**表达式**：用 IIFE `(function(){ var t=1; return t })()`，或干脆走 `Pwc-Eval`（它包好了） |

## 5. 判定规则

- **0 结果 + 无报错** → 走 x-failures §5 阶梯
- 出现 `Invalid regular expression` / `not supported when searching code.` → 真错，按 x-failures §2/§3 改
- 有结果但明显不相关 → 裸词落错字段（默认只搜 name+description+topics）或双向词对，见 v-routing §3/§4
- 计数 ≥1 但 `rows.length` 为 0 → 选择器又失效了（GitHub 改版），先 `Pwc-Snap -Grep 'heading'` 看当前 DOM

## 6. 取源码 / 下载文件：全部走 playwright-cli

三条路，按优先级。**不要用 `api.github.com`**（用户明确要求），也不要直接导航 `raw.githubusercontent.com`（导航 180s 超时）。

**路 1（首选）：blob 页里拿 `/raw/` 链接 → 页内 fetch → 落盘（字节级一致）**

```powershell
Pwc-Go 'https://github.com/<o>/<r>/blob/<branch>/<path>'
$js = 'async () => { const a=document.querySelector("a[href*=\"/raw/\"]"); const r=await fetch(a.href); return await r.text(); }'
$tmp = Join-Path $env:TEMP 'gh-raw.json'
Pwc-Eval $js -OutFile $tmp
$text = (Get-Content $tmp -Raw -Encoding UTF8) | ConvertFrom-Json     # ★ -OutFile 存的是 JSON 字符串，必须还原
[IO.File]::WriteAllText($dest, $text, (New-Object System.Text.UTF8Encoding($false)))  # UTF-8 无 BOM
```

实测：`gin-gonic/gin/version.go` → 还原后 249 字符 / **落盘 249 字节**，末尾 `Version = "v1.12.0"\n` 与远端一致。
**不要跳过 `ConvertFrom-Json`**：直接把 `-OutFile` 的内容当原文用，会多出 `\"` 之类的转义（实测 249 → 261 字节）。

**路 2：点浏览器原生下载按钮（大文件 / 要原始文件名）**

```powershell
Pwc-Eval '() => { const b=document.querySelector("[data-testid=download-raw-button]"); b.click(); return "clicked"; }'
# 落点在 %USERPROFILE%\Downloads，下载中带 .crdownload 后缀；轮询到后缀消失再改名
```

实测：点完 Chrome 真的开始下载（`Downloads\未确认 567224.crdownload`，249 B）。缺点：**落点与文件名由 Chrome 决定**，脚本要处理 `.crdownload` → 重命名。

**路 3：`copy-raw-button` + 剪贴板** —— 页面上点 `[data-testid=copy-raw-button]` 复制原文，但读剪贴板要额外工具，不如路 1，仅当 fetch 被拦时考虑。

**通道自检**（页面是否正常加载，5 秒判定）：搜 `frida` 应出 ~37k、`android` ~2.2M。这两个也 0，就别再怀疑查询写法 —— 是页面没加载或选择器失效。
