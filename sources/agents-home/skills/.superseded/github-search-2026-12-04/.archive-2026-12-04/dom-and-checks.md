# 页面结构、选择器与结果校验

> 从 SKILL.md 拆出。什么时候读：要写新的抓取脚本、校验脚本失效（GitHub 改版）、或需要确认页面耗时预算。
> 浏览器驱动细节 → skill `playwright-cli`。

## 实测耗时（决定超时预算）

| 打开 | 实测 | 取什么 |
|---|---|---|
| `github.com/search?q=...&type=...` | **32.4s** | 见下面「结果校验」 |
| `github.com/owner/name`（仓库首页） | **17.9s** | 简介 + 目录 + README |
| `github.com/owner/name/blob/<分支>/<路径>` | **12.9s** | 单个文件内容 |

⚠️ 超时给够 60s 以上，别把"慢"当成"挂了"。

## 选择器

```js
// README 正文
() => document.querySelector('article.markdown-body').innerText

// 文件内容（blob 页）
() => document.querySelector('table.highlight').innerText

// 目录列表
() => [...document.querySelectorAll('.react-directory-filename-column a')].map(a => a.textContent.trim())
```

要原始文本（不经渲染）：同一个 blob URL 后面加 `?raw=true`，仍然走 github.com，不用碰 raw 域。

## 结果校验（拼完必做）

```js
() => {
  const rows = [...document.querySelectorAll('[data-testid=results-list] > div')]
    .filter(d => !/duplicateInfoBar/.test(d.className));   // 提示行只在"重复内容分组"时出现，不能盲跳首行
  return JSON.stringify({
    count: (document.querySelector('h2.sr-only') || {}).innerText || '?',  // "3 results" / "1.6M files"
    n: rows.length,
    rows: rows.slice(0, 3).map(r => r.innerText.split('\n').filter(Boolean).slice(0, 2).join(' / '))
  });
}
```

**计数只有一个可靠来源：`h2.sr-only`**（无障碍标题，随 type 变 `N results` / `N files`）。
`body.innerText` 里也有 `Code` / `Repositories` 字样，但那是左侧 Filter 栏的 tab 列表——从那里取会拿到 **Code 分区**的计数（实测：仓库搜索 3 条结果，这样取到 0）。所以计数只认 `h2.sr-only`。

## 结果行结构（类名 hash 随构建变，用 `[class*=]` 前缀匹配）

| type | 行容器 |
|---|---|
| repositories / issues / pullrequests / discussions / users / commits / packages / wikis / topics | `div[class*="Result__"]`（内层 `resultRow__`） |
| code | `div[class*="codeResultWrapper__"]`（innerText 直接带代码片段，不用展开） |
| 非结果行 | `div[class*="duplicateInfoBar__"]`（"Files with identical content are grouped together"） |
| **gists（gist.github.com）** | 没有 `[data-testid=results-list]`；计数在 **`h3`**，文本 `N gist results`，行是 `.gist-snippet` 一类卡片 |

| 页面 | 特殊情况 |
|---|---|
| `type=marketplace` | 标题正常但结果区 `Unable to load page. Please reload page and try again`，无 results-list；改开 `github.com/marketplace?query=` |
| gist 搜索 | `Pwc-Go` 后立刻 eval 可能撞导航（`Execution context was destroyed`）。隔 1 秒重跑即正常 |
| `type=user`（拼错） | 静默回落 repositories，页面标题仍是 "Repository search results" —— **必须标题 + 计数双确认** |

判断规则：

- **0 结果 + 无报错** → 走 `failures.md` 里的排查顺序
- 出现 `Invalid regular expression` / `not supported when searching code.` → 真错，按 `failures.md` 改
- 有结果但明显不相关 → 裸词落错字段（默认只搜 name+description+topics，见 `qualifiers.md` 5.1）
