# gs_net.ps1 — github-search 批量通道（dot-source 后调用函数）
#
# 为什么存在：搜索页的完整结果就在 HTML 的 <script data-target="react-app.embeddedData">
# 里（payload.blackbirdSearchRoute），服务端已渲染。所以「导航 → 轮询 h2.sr-only →
# 轮询 [data-testid=results-list] → 抓行」这一串全可以省掉：一次 fetch + 解析即可，
# 且 N 个查询能塞进同一次 Pwc-Eval（一次进程、一次 IPC、一个并发闸门）。
#
# 用法：
#   . "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1" -Session ghx
#   . "$env:USERPROFILE\.agents\skills\github-search\gs_net.ps1"
#   Gs-Search -Query 'pdf in:name stars:>1000 sort:stars', 'frigate ignore|repositories' -Concurrency 2
#   Gs-Read   -Query 'mockttp in:name', 'wiremock in:name' -Top 2 -ReadTop 1     # 搜 + 读 README，一条命令
#   Gs-Pages  -Url 'https://github.com/frida/frida', 'https://github.com/redis/redis' -Concurrency 4 -Extract readme
#
# 认速事实（匿名实测）：搜索侧 burst 约 3 个，之后每请求 7–13s，第 4 个起 429/504。
# 并发不能突破服务端队列化，只会让每个请求都变慢；-Concurrency 2 是安全值，
# 登录态可试 3–4。页面类（repo/README/issue/blob）没有搜索配额，-Concurrency 4–6 有效。

if (-not (Get-Command Pwc-Eval -ErrorAction SilentlyContinue)) {
  . (Join-Path $env:USERPROFILE '.agents\skills\playwright-cli\pwc.ps1')
}

function Get-GsOrigin {
  <# 页面上下文必须落在 github.com 才无 CORS：不在就导航一次。
     判据取 pwc 的 target 文件（零 RPC），不要再花一次 eval 去问 location.host。 #>
  $t = if ($script:PwcTargetFile) { $script:PwcTargetFile } else { $global:PwcTargetFile }
  $cur = if ($t -and (Test-Path -LiteralPath $t)) { Get-Content -LiteralPath $t -Raw -ErrorAction SilentlyContinue } else { '' }
  if ($cur -match '^https?://(?:[^/]+\.)?github\.com(?:[/:]|$)') { return }
  $r = [string](Pwc-Go 'https://github.com/')
  if ($r -notmatch 'github\.com') { Start-Sleep -Milliseconds 800; $r = [string](Pwc-Go 'https://github.com/') }
  if ($r -notmatch 'github\.com') { throw "Get-GsOrigin: 导航到 github.com 失败（页面: $r）" }
}

function Get-GsWorkerJs {
  param([hashtable]$Cfg)
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($Cfg | ConvertTo-Json -Compress -Depth 8)))
  $js = @'
async () => {
  const CFG = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('__CFG__'), (c) => c.charCodeAt(0))));
  if (!/(^|\.)github\.com$/.test(location.host)) {
    return JSON.stringify({ ok: false, error: 'page origin is ' + location.origin + ' — run Pwc-Go https://github.com/ first', results: [] });
  }
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const ent = (s) => (s == null ? null : new DOMParser().parseFromString(String(s), 'text/html').documentElement.textContent);
  const strip = (s) => (s == null ? null : ent(String(s).replace(/<[^>]+>/g, '')));
  const cut = (s, n) => (s == null ? null : String(s).slice(0, n));
  const repoOf = (r) => (r && r.repo && r.repo.repository) ? (r.repo.repository.owner_login + '/' + r.repo.repository.name) : null;

  let live = 0;
  const get = async (u) => {
    while (live >= CFG.concurrency) await sleep(40);
    live++;
    try {
      const r = await fetch(u, { headers: { Accept: 'text/html' }, credentials: 'same-origin' });
      return { status: r.status, text: await r.text() };
    } catch (e) {
      return { status: 0, text: '', err: String(e) };
    } finally { live--; }
  };

  const parseRT = (t) => {
    const m = t.match(/data-target="react-app\.embeddedData">([\s\S]*?)<\/script>/);
    if (!m) return null;
    try { return JSON.parse(m[1]).payload.blackbirdSearchRoute || null; } catch (e) { return null; }
  };

  const shape = (r, type) => {
    const s = {};
    try {
      if (type === 'repositories') {
        s.name = strip(r.hl_name); s.stars = r.followers; s.lang = r.language;
        s.desc = cut(strip(r.hl_trunc_description), 200);
        s.topics = (r.topics || []).slice(0, 8); s.archived = !!r.archived;
      } else if (type === 'users') {
        s.name = r.login; s.title = r.name; s.bio = cut(r.profile_bio, 140);
        s.followers = r.followers; s.repos = r.repos;
      } else if (type === 'issues' || type === 'pullrequests') {
        s.name = (repoOf(r) || '?') + '#' + r.number;
        s.title = cut(strip(r.hl_title), 180);
        s.state = r.state; s.comments = r.num_comments; s.author = r.author_name;
        s.created = r.created;
        s.pr = !!(r.issue && r.issue.issue && r.issue.issue.pull_request_id);
      } else if (type === 'commits') {
        s.name = (repoOf(r) || '?') + '@' + String(r.sha || '').slice(0, 8);
        s.title = cut(strip(r.hl_subject), 180);
        s.author = r.author_name; s.created = r.author_date;
      } else if (type === 'topics') {
        s.name = r.name; s.title = r.display_name; s.stars = r.stargazer_count;
        s.desc = cut(r.short_description, 140);
      } else if (type === 'discussions') {
        s.name = (repoOf(r) || '?') + '#' + (r.number == null ? '?' : r.number);
        s.title = cut(strip(r.hl_title || r.title), 180);
        s.author = r.author_name; s.comments = r.num_comments;
      } else {
        s.raw = cut(JSON.stringify(r), 240);
      }
    } catch (e) { s.raw = cut(JSON.stringify(r), 240); }
    return s;
  };

  const searchOne = async (it) => {
    const u = CFG.origin + '/search?q=' + encodeURIComponent(it.q) + '&type=' + it.type + (it.page > 1 ? '&p=' + it.page : '');
    let last = { status: 0 };
    for (let a = 0; a <= CFG.retries; a++) {
      last = await get(u);
      const rt = last.status === 200 ? parseRT(last.text) : null;
      if (rt) {
        const rows = (rt.results || []).slice(0, CFG.top).map((r) => shape(r, it.type));
        const out = {
          channel: 'github', ok: true,
          q: it.q, type: it.type, page: it.page || 1, status: 200,
          resultCount: rt.result_count, pageCount: rt.page_count, count: rows.length,
          loggedIn: rt.logged_in, errors: rt.errors || [], url: u, rows: rows
        };
        if (it.type === 'code' && !rows.length && rt.logged_in === false) out.needsLogin = true;
        if (rt.result_count > 0 && !rows.length) out.warn = 'resultCount>0 but rows empty — selectors may have changed';
        return out;
      }
      if (a < CFG.retries) await sleep(CFG.backoff * Math.pow(2, a) + Math.floor(Math.random() * 300));
    }
    const noPayload = last.status === 200;
    return {
      channel: 'github', ok: false,
      q: it.q, type: it.type, page: it.page || 1, status: last.status, url: u, rows: [], count: 0,
      error: noPayload ? 'embeddedData has no blackbirdSearchRoute' : ('http ' + last.status + (last.err ? ' ' + last.err : ''))
    };
  };

  const pageOne = async (u) => {
    let g = { status: 0, text: '' };
    for (let a = 0; a <= CFG.retries; a++) {
      g = await get(u);
      if (g.status && g.status < 500 && g.status !== 429) break;
      if (a < CFG.retries) await sleep(CFG.backoff * Math.pow(2, a) + Math.floor(Math.random() * 300));
    }
    const d = new DOMParser().parseFromString(g.text || '', 'text/html');
    const q = (s) => d.querySelector(s);
    const out = { channel: 'github', ok: g.status === 200, url: u, status: g.status, bytes: (g.text || '').length, title: (q('title') || {}).textContent || null };
    if (g.status !== 200) out.error = 'http ' + g.status + (g.err ? ' ' + g.err : '');
    try {
      if (CFG.extract === 'readme') {
        const a = q('article.markdown-body') || q('.markdown-body');
        out.text = a ? String(a.textContent).replace(/\n{3,}/g, '\n\n').slice(0, CFG.max) : null;
        if (!out.text) out.hint = 'no .markdown-body in fetched html';
      } else if (CFG.extract === 'text') {
        out.text = String(g.text).replace(/<script[\s\S]*?<\/script>/gi, ' <!script removed> ')
          .replace(/<style[\s\S]*?<\/style>/gi, ' ').replace(/<[^>]+>/g, ' ')
          .replace(/[ \t]{2,}/g, ' ').replace(/\n{3,}/g, '\n\n').slice(0, CFG.max);
      } else if (CFG.extract === 'html') {
        out.html = g.text.slice(0, CFG.max);
      } else if (CFG.extract === 'links') {
        out.links = [...d.querySelectorAll('a[href]')].map((a) => a.getAttribute('href')).slice(0, CFG.max);
      } else if (CFG.extract === 'title') {
        out.title = (q('title') || {}).textContent || null;
      }
    } catch (e) { out.error = String(e); }
    const tlen = out.text != null ? out.text.length : (out.html != null ? out.html.length : (out.links != null ? out.links.length : 0));
    out.textLength = tlen;
    if (tlen >= CFG.max) {
      out.truncated = true;
      if (!out.hint) out.hint = 'truncated at ' + CFG.max + ' chars — re-run with a larger -Max (e.g. 150000)';
    }
    if (out.text == null && !out.error && !out.hint && !out.links) out.hint = 'extract=' + CFG.extract + ' produced nothing';
    return out;
  };

  const runner = CFG.op === 'search' ? searchOne : pageOne;
  const t0 = performance.now();
  if (CFG.op === 'read') {
    const found = await Promise.all(CFG.items.map((it) => searchOne(it)));
    const targets = [];
    const seenT = new Set();
    for (const f of found) {
      for (const r of (f.rows || []).slice(0, CFG.readTop)) {
        if (r.name && /^[^\/]+\/[^\/]+$/.test(r.name) && !seenT.has(r.name)) { seenT.add(r.name); targets.push({ repo: r.name, url: CFG.origin + '/' + r.name }); }
      }
    }
    CFG.concurrency = CFG.readConcurrency;
    CFG.extract = 'readme';
    CFG.max = CFG.readMax;
    const docs = await Promise.all(targets.map(async (t) => {
      const d = await pageOne(t.url);
      return { repo: t.repo, url: t.url, status: d.status, bytes: d.bytes, title: d.title, text: (d.text || '').slice(0, CFG.readMax), hint: d.hint || null };
    }));
    return JSON.stringify({ ok: found.every((x) => !x.error), channel: 'github', op: 'read', wallMs: Math.round(performance.now() - t0), count: found.length, readCount: docs.length, results: found, docs: docs });
  }
  const res = await Promise.all(CFG.items.map((it) => runner(it)));
  return JSON.stringify({ ok: res.every((x) => !x.error), op: CFG.op, concurrency: CFG.concurrency, wallMs: Math.round(performance.now() - t0), origin: location.origin, count: res.length, results: res });
}
'@
  return $js.Replace('__CFG__', $b64)
}

function Invoke-GsWorker {
  param([hashtable]$Cfg)
  $Cfg.items = @($Cfg.items)   # 单项会被 PowerShell 展开成标量，JSON 就成了对象，worker 里 .map 会炸
  Get-GsOrigin
  $raw = Pwc-Eval (Get-GsWorkerJs $Cfg)
  $txt = ConvertFrom-PwcValue $raw
  try { return $txt | ConvertFrom-Json } catch { throw "gs_net: worker returned non-JSON ($($txt.Length) chars): $($txt.Substring(0, [Math]::Min(300, $txt.Length)))" }
}

function ConvertTo-GsItems {
  param([string[]]$Query, [string]$Type, [int[]]$Page = @(1))
  if (-not $Page -or $Page.Count -eq 0) { $Page = @(1) }
  $items = @()
  foreach ($q in $Query) {
    $t = $Type; $body = $q
    if ($q -match '^(.*)\|([a-z]+)$' -and $matches[2] -in @('repositories', 'issues', 'pullrequests', 'users', 'commits', 'discussions', 'topics', 'code', 'packages', 'wikis', 'registrypackages', 'marketplace')) {
      $body = $matches[1]; $t = $matches[2]
    }
    foreach ($pg in $Page) { $items += @{ q = $body; type = $t; page = $pg } }
  }
  return , $items
}

function Gs-Search {
  <# 一次 eval 跑完 N 个搜索。Query 每项写法 '<q>' 或 '<q>|<type>'，type 省略用 -Type；-Page 可给多个页。
     -Check: 查台账（命中带 ledgerHits，text 截断 120 字符）；-Log: 自动把查询写 _sessions.md（-Slug 填 slug 列）；-Fresh: 跳过进程内缓存。
     返回对象数组：channel ok q type page status resultCount pageCount count loggedIn rows[] [warn] [ledgerHits]。 #>
  param(
    [Parameter(Mandatory)][string[]]$Query,
    [ValidateSet('repositories', 'issues', 'pullrequests', 'users', 'commits', 'discussions', 'topics', 'code', 'packages', 'wikis', 'registrypackages', 'marketplace')][string]$Type = 'repositories',
    [int[]]$Page = @(1),
    [int]$Concurrency = 2,
    [int]$Retries = 2,
    [int]$BackoffMs = 900,
    [int]$Top = 10,
    [switch]$Check,
    [switch]$Log,
    [switch]$Fresh,
    [string]$Dir,
    [string]$Slug
  )
  $items = ConvertTo-GsItems -Query $Query -Type $Type -Page $Page
  if (-not $script:GsCache) { $script:GsCache = @{} }
  $results = New-Object 'object[]' $items.Count
  $miss = @(); $missAt = @()
  for ($i = 0; $i -lt $items.Count; $i++) {
    $it = $items[$i]
    $k = "$($it.q)|$($it.type)|$($it.page)"
    if (-not $Fresh -and $script:GsCache.ContainsKey($k)) { $results[$i] = $script:GsCache[$k] }
    else { $miss += $it; $missAt += $i }
  }
  if ($miss.Count -gt 0) {
    $out = Invoke-GsWorker @{
      op = 'search'; origin = 'https://github.com'; concurrency = [Math]::Max(1, $Concurrency)
      retries = [Math]::Max(0, $Retries); backoff = $BackoffMs; top = $Top; items = $miss
    }
    $got = @($out.results)
    for ($j = 0; $j -lt $got.Count; $j++) {
      $r = $got[$j]
      Add-Member -InputObject $r -NotePropertyName wallMs -NotePropertyValue $out.wallMs -Force
      $k = "$($r.q)|$($r.type)|$($r.page)"
      if (-not $r.error) { $script:GsCache[$k] = $r }
      $results[$missAt[$j]] = $r
    }
  }
  if ($Check) {
    if (-not (Get-Command Get-GsLedgerMatch -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'gs_dump.ps1') }
    $qtexts = @($items | ForEach-Object { $_.q } | Select-Object -Unique)
    $hits = @(Get-GsLedgerMatch -Query $qtexts -Dir $Dir)
    foreach ($r in $results) {
      $mine = @($hits | Where-Object { $_.query -eq $r.q })
      Add-Member -InputObject $r -NotePropertyName ledgerHits -NotePropertyValue $mine -Force
    }
  }
  if ($Log) {
    if (-not (Get-Command Add-GsSessionRows -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'gs_dump.ps1') }
    $rows = foreach ($r in $results) {
      $cnt = if ($null -ne $r.resultCount) { [string]$r.resultCount } elseif ($r.error) { 'error' } else { '' }
      "$($r.q)|$($r.type)|$cnt"
    }
    if ($rows) { [void](Add-GsSessionRows -Rows @($rows) -Dir $Dir -Slug $Slug) }
  }
  return @($results)
}

function Gs-Read {
  <# 一条命令走完「搜 → 读」：N 个查询的搜索结果 + 每个查询前 ReadTop 名仓库的 README，
     全部塞进同一次 eval（搜索用 -Concurrency，读页面用 -ReadConcurrency，两段并发不同闸门）。 #>
  param(
    [Parameter(Mandatory)][string[]]$Query,
    [ValidateSet('repositories', 'issues', 'pullrequests', 'users', 'commits', 'discussions', 'topics', 'code', 'packages', 'wikis', 'registrypackages', 'marketplace')][string]$Type = 'repositories',
    [int[]]$Page = @(1),
    [int]$Top = 5,
    [int]$ReadTop = 1,
    [int]$Concurrency = 2,
    [int]$ReadConcurrency = 4,
    [int]$Retries = 2,
    [int]$BackoffMs = 900,
    [int]$ReadMax = 4000
  )
  $items = ConvertTo-GsItems -Query $Query -Type $Type -Page $Page
  return Invoke-GsWorker @{
    op = 'read'; origin = 'https://github.com'; concurrency = [Math]::Max(1, $Concurrency)
    readConcurrency = [Math]::Max(1, $ReadConcurrency); retries = [Math]::Max(0, $Retries)
    backoff = $BackoffMs; top = $Top; readTop = $ReadTop; readMax = $ReadMax; max = $ReadMax
    extract = 'readme'; items = $items
  }
}

function Gs-Pages {
  <# 一次 eval 并发取 N 个页面的内容（同 context、同 cookie，连接已热）。
     -Extract readme|text|html|links|title；repo/issue/blob 页都适用。返回对象数组。 #>
  param(
    [Parameter(Mandatory)][string[]]$Url,
    [ValidateSet('readme', 'text', 'html', 'links', 'title')][string]$Extract = 'readme',
    [int]$Concurrency = 4,
    [int]$Retries = 1,
    [int]$BackoffMs = 700,
    [int]$Max = 20000
  )
  $out = Invoke-GsWorker @{
    op = 'pages'; concurrency = [Math]::Max(1, $Concurrency); retries = [Math]::Max(0, $Retries)
    backoff = $BackoffMs; extract = $Extract; max = $Max; maxLinks = 400; items = @($Url)
  }
  return $out.results
}

function Format-GsRows {
  <# 把 Gs-Search 结果压成给人看的一张表：查询 + 结果数 + 前 N 行 #>
  param([Parameter(ValueFromPipeline)]$Result, [int]$Rows = 5)
  process {
    $head = "$($Result.q)  [type=$($Result.type) status=$($Result.status)] → $(if ($Result.error) { $Result.error } else { "$($Result.resultCount) 条 / $($Result.pageCount) 页" })"
    $head
    if ($Result.rows) {
      $Result.rows | Select-Object -First $Rows | ForEach-Object {
        $bits = @($_.name)
        if ($null -ne $_.stars) { $bits += "★$($_.stars)" }
        if ($_.lang) { $bits += $_.lang }
        if ($_.title) { $bits += $_.title }
        if ($_.desc) { $bits += $_.desc }
        '  - ' + ($bits -join ' | ')
      }
    }
  }
}

function Gs-SelfTest {
  <# 必中词通道自检：react 仓库搜索必须 resultCount>0 且 rows 非空 #>
  param([int]$Top = 3)
  $r = @(Gs-Search -Query 'react in:name|repositories' -Top $Top -Fresh)[0]
  [pscustomobject]@{
    ok = [bool]($r -and $r.status -eq 200 -and -not $r.error -and $r.resultCount -gt 0 -and @($r.rows).Count -gt 0)
    status = $(if ($r) { $r.status } else { 0 })
    resultCount = $(if ($r) { $r.resultCount } else { $null })
    rows = $(if ($r) { @($r.rows).Count } else { 0 })
    error = $(if ($r) { $r.error } else { 'no result' })
    warn = $(if ($r) { $r.warn } else { $null })
  }
}