---
name: github-mcp
description: 用 GitHub 官方 MCP Server（github/github-mcp-server）以工具调用方式查仓库、代码、issue、PR，以及启动/修复这台机器上已装的 github-mcp。触发场景：用 github MCP 搜、mcp__github__ 开头的工具、批量搜仓库要 JSON、按文件类型筛代码、GitHub MCP 连不上或工具没出现、要改 toolsets 或 token。找方案看渲染页/读 README 请用 github-search（浏览器那条路）。
---

# GitHub MCP：工具调用那条通道

> **和 `github-search` 的分工是硬的：**
> `github-search` = 开浏览器、走 `github.com/search` 的 DOM，用来**判断相关性、读渲染后的 README 和 issue 线程**。
> 这个技能 = 走 MCP / REST API，用来**批量、可重复、要 JSON、按文件类型筛**。
> **两边限定符不是子集关系**，混用会拿到 0 条还不报错（见第 3 节）。

## 0. 本机现状（已装好，直接用）

| 项 | 值 |
|---|---|
| 版本 | v2.3.0（2026-11-24 发布） |
| 二进制 | `D:\tools\github-mcp-server\github-mcp-server.exe`（30,935,552 B） |
| 来源 | release `github-mcp-server_Windows_x86_64.zip` |
| 校验 | sha256 `15b658171f82622975f9d72037c7ad1ce8a5124cd1d516925c19c908a5b646d8` |
| 启动参数 | `stdio --read-only --toolsets=repos,issues,pull_requests,users` |
| 配置位置 | `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml` → `id: mcp-github` |
| 工具名形态 | `mcp__github__<tool>` |
| 工具数 | 23 |

**第一个动作**：确认工具在不在。看不到 `mcp__github__*` → 不是"服务挂了"，是配置没加载或进程起不来，跳第 6 节排障，别先怀疑查询写错。

## 1. 按问题类型选工具

| 用户要的 | 工具 | 关键参数 |
|---|---|---|
| 找轮子 / 同类项目 | `search_repositories` | `query`, `perPage`, `minimal_output` |
| 仓库里搜代码 | `search_code` | `query`（**必须带 `repo:`**） |
| 报错有没有人踩过 | `search_issues` | `query`（先 `repo:` 收窄，或贴报错原文） |
| 某个功能怎么改的 | `search_pull_requests` | `query`（可带 `is:merged`） |
| 找人 / org | `search_users` | `query`, `sort` |
| 查某次提交 | `search_commits` | `query`（只搜默认分支） |
| 读文件 | `get_file_contents` | `owner`, `repo`, `path`, `ref` |
| 读 issue / PR | `issue_read` / `pull_request_read` | `method` + `issue_number` / `pullNumber` |
| 看目录 / 分支 / 标签 / 提交 | `list_branches` / `list_tags` / `list_commits` | `owner`, `repo` |

### 全 23 个工具

```
搜索类   search_repositories  search_code  search_issues  search_pull_requests
         search_users  search_commits
仓库类   get_file_contents  list_branches  list_tags  list_commits  get_commit
         list_releases  get_latest_release  get_release_by_tag  get_tag
         list_repository_collaborators
issue/PR list_issues  list_pull_requests  list_issue_fields  list_issue_types
         issue_read  pull_request_read  get_label
```

**`pull_request_read` 的 `method` 取值**：`get` / `get_diff` / `get_status` / `get_files` / `get_commits` / `get_review_comments` / `get_reviews` / `get_comments` / `get_check_runs`
**`issue_read` 的 `method` 取值**：`get` / `get_comments` / `get_sub_issues` / `get_parent` / `get_labels`

## 2. 三条硬规则

1. **`search_code` 一定带 `repo:`。** 全局跑是几十万条随机抽样：实测 `markdown to pdf path:examples/` → `total_count: 21760`，第一条是 `jschlatow/taskopen` 的 `examples/markdown` 主题配置文件。和网页版一个毛病。
2. **`search_code` 里 `symbol:` / `path:` / `content:` 一律返回 0。** 这是 API 不实现，不是"代码不存在"。要定位函数定义**回 `github-search` 开网页**。
3. **速率：认证后 search 30 次/分钟、core 5000 次/小时；匿名 search 只有 10 次/分钟、core 60 次/小时。** 写循环前先 `perPage=100` 把每页吃满，否则 30 次只换来 30 条。撞限流回 `403 rate limit exceeded` + `Retry-After`，按它等，别原地重试。

## 2.5 登录与认证（实测，2026-12-04）

**结论：必须登录。** 不是"服务能不能起"的问题——服务不带凭据也能起——而是 **API 层有这么几条硬线**：

| 端点 | 匿名 | 限流桶 |
|---|---|---|
| `/search/repositories` | **200 可用** | search 10/min |
| `/search/issues` | **200 可用** | search 10/min |
| `/search/users` | **200 可用** | search 10/min |
| `/search/code` | **401 Unauthorized** | 落到 **core 60/hr**，不是 search 桶 |
| `/zen`、`/repos/...` | 能通，但 core 60/hr 极易耗尽 → 403 | core |

**`/search/code` 匿名直接 401，这是强制认证，不是限流。** 这条决定了"能不能用"：代码搜索没有 token 就是不可用。

**服务端的自动授权行为**（v2.3.0 新特性，实测两次复现）：

不配 `GITHUB_PERSONAL_ACCESS_TOKEN` 时，server 启动后会自己弹浏览器走 OAuth：

```
level=INFO msg="opened browser for GitHub authorization"
level=INFO msg="github authorization complete"
```

- 浏览器已登录 GitHub 的话约 2–7 秒自动完成，然后 `search_code` 就能通
- **token 不落盘**：`%APPDATA%` / `%LOCALAPPDATA%` / 凭据管理器都查过，没有新增条目。**每次启动都要重新授权一次**
- 后果：DSH 在后台/无头场景启动 MCP 时会弹窗，或被静默阻塞

**所以必须配 token**——不是为了让它能用，是为了**别每次启动都弹浏览器**。


## 3. 限定符：这边和网页侧互补（实测）

同一仓库 `gin-gonic/gin`、同一批查询，并用裸 `curl api.github.com/search/code` 复核过（不是 MCP 层改写）：

| 限定符 | 查询 | 网页版 | 本通道 |
|---|---|---|---|
| 裸词 | `repo:gin-gonic/gin New` | 71 | **71** |
| `path:` | `repo:gin-gonic/gin path:gin.go New` | 有结果 | **0** |
| `path:` 目录 | `repo:gin-gonic/gin path:auth New` | 有结果 | **0** |
| `symbol:` | `repo:gin-gonic/gin symbol:New` | **11** | **0** |
| `symbol:` 确实存在的符号 | `repo:gin-gonic/gin symbol:Default` | — | **0** |
| `extension:` | `repo:gin-gonic/gin extension:go New` | **0** | **66** |
| `filename:` | `repo:gin-gonic/gin filename:gin.go New` | — | **1** |
| `language:` | `repo:gin-gonic/gin language:go New` | 66 | **66** |
| `content:` | `repo:gin-gonic/gin content:gin` | 有结果 | **0** |

**`symbol:Default` 返回 0 是关键证据**——符号确实存在于 gin 里，说明不是"没这个符号"，是 API 根本不实现 `symbol:`。

**分工：**

- 定位函数/类定义、搜某个路径下的代码、只匹配内容 → **`github-search` 开网页**
- 按扩展名 / 文件名批量筛 → **这里**
- `repo:` `language:` `stars:` `is:` 日期 → 两边都行，走这里更快（0.3–2s vs 网页 32s）

**0 条时的判因顺序**：先想"是不是用错了通道"，再想"是不是查询写错"，最后才判"没人写过"。

## 4. 分页与省上下文

```js
// 批量拿全：perPage 吃满 100，再翻页
{ query: "...", perPage: 100, page: 1 }

// 只要关键字段，不把 items[] 整个倒进上下文
{ query: "...", fields: ["full_name","stargazers_count","description"], perPage: 5 }

// 读目录先看结构，再按需读文件
get_file_contents({ owner, repo, path: "/", fields: ["name","type"] })
```

**踩过的坑：**

- `perPage` 不传时按默认值（多为 10–30），循环里不显式给会白烧配额。
- `search_code` 传 `sort` 会被明确拒绝（`not supported when searching code.`）。
- `get_commit` 的 `detail:"full_patch"` 会把整包 diff 灌进上下文，默认用 `stats`。
- `list_commits` / `list_issues` / `list_pull_requests` 都支持 `fields`，砍掉 `body` 能省一大半。

## 5. 输出规范

- 引用结果给 `full_name` + 数字（`total_count`、`stargazers_count`），不给形容词。
- API 的 `total_count` 比网页版 `h2.sr-only` 更可信，直接用。
- `perPage` 默认压到 3–5，别把整个 `items[]` 倒进上下文。

## 6. 工具没出现 / 要改配置

### 排障阶梯

```text
1 看工具列表有没有 mcp__github__*        // 没有 → 不是查询问题
2 读 cordis.patch.yml 的 mcp-github 段    // 配置在不在、YAML 有没有写坏
3 手动跑二进制验证它能起                   // 见下
4 看 DSH 日志                              // %USERPROFILE%\.dsh\logs\desktop-next-<日期>.0.jsonl
5 重启 DSH                                 // cordis patch 在 profile 启动时读取
```

**手动验证二进制**（不依赖 DSH）：

```powershell
$exe = 'D:\tools\github-mcp-server\github-mcp-server.exe'
cmd /c "echo. | `"$exe`" stdio 2>&1" | Select-Object -First 8
# 期望含：GitHub MCP Server running on stdio / version=2.3.0
```

看它"起没起来"只需喂空 stdin，不需要 token。

> **坑**：这台机器上 `Start-Process` 会因环境变量 `NO_PROXY` / `no_proxy` 大小写重复而抛 `ArgumentException`（字典键重复）。用 `cmd /c "echo. | ..."` 或 `node child_process`，别在 `Start-Process` 上耗。

### 换 token

优先级：`GITHUB_PERSONAL_ACCESS_TOKEN` 环境变量 / 配置里的 `env`。

**推荐 fine-grained PAT**（只勾 public repo 读权限）。当前用 GCM 存的 OAuth token，刷新后可能失效，表现是一条 WARN：

```
level=WARN msg="failed to fetch token scopes, continuing without scope filtering" error="invalid or expired token"
```

这条 WARN **不会让服务起不来**，但搜索会一路 403。看到就去换。

**别指望不配 token**：虽然 v2.3.0 会自己弹浏览器授权（见 2.5 节），但 token 不持久化，每次启动都要重来，后台场景会被卡住。

验证 token：

```powershell
curl.exe -sS -m 25 -H "Authorization: Bearer $tok" https://api.github.com/rate_limit
# 期望 core.limit=5000，search.limit=30
# 匿名时是 core.limit=60，search.limit=10
```

从 Windows 凭据管理器取现成的（GCM 存的，本机 target 是 `git:https://github.com`）：

```powershell
"protocol=https`nhost=github.com`n`n" | git credential fill   # username / password 两行，password 就是 token
```

### 改 toolsets

| 值 | 效果 |
|---|---|
| `all` | 全开 |
| `default` | `context,copilot,issues,pull_requests,repos,users` |
| `repos,issues,pull_requests,users` | **当前配置**，23 个工具 |
| `repos,users` | 只要搜索，可再砍约 10 个工具 |

可选组：`actions` `code_quality` `code_security` `copilot` `copilot_automations` `copilot_issue_intents` `dependabot` `discussions` `gists` `git` `governance` `issues` `labels` `notifications` `orgs` `projects` `pull_requests` `repos` `secret_protection` `security_advisories` `stargazers` `users`

**`repos` 组里没有 `code`**——`search_code` 属于 `repos`。单开关用 `--tools` / `--exclude-tools`。

### 升级

```powershell
# 版本号与 sha256 从这两个页面拿（api.github.com 会被限流，用网页版）
#   https://github.com/github/github-mcp-server/releases/latest
#   https://github.com/github/github-mcp-server/releases/expanded_assets/v<版本>
$dir = 'D:\tools\github-mcp-server'; $ver = '2.3.0'
$zip = "$dir\github-mcp-server_Windows_x86_64.zip"
Invoke-WebRequest "https://github.com/github/github-mcp-server/releases/download/v$ver/github-mcp-server_Windows_x86_64.zip" -OutFile $zip -UseBasicParsing
(Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()   # 与 expanded_assets 页面对比
Expand-Archive $zip -DestinationPath $dir -Force
```

升级后重启 DSH。

### 配置块长相

备份在 `cordis.patch.yml.bak-2026-12-04-mcp-github`。改之前先再备份一次。

```yaml
- insert:
    - id: mcp-github
      name: '@deepseek-ai/dsh-mcp-client'
      config:
        serverName: github
        transport: stdio
        command: 'D:\tools\github-mcp-server\github-mcp-server.exe'
        args:
          - stdio
          - --read-only
          - --toolsets=repos,issues,pull_requests,users
        env:
          GITHUB_PERSONAL_ACCESS_TOKEN: '<token>'
        toolCallTimeoutMs: 60000
```
