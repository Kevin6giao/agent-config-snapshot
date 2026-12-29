#Requires -Version 5.1
# pws.ps1 — playwright-cli 的通用网页搜索层
#   Pws-Search : 引擎预置（bing/baidu）→ 同源批量 fetch → 结构化结果行 → 去重 → 来源/时效打分
#   Pws-Read   : 逐 URL 导航 → 主内容提取（article/main 等，剥 nav/脚本/广告）+ 标题/日期/canonical
# 引擎选择器与实测见 references/search-engines.md。
# 依赖 pwc.ps1（未加载时自动 dot-source）。不自动 Pwc-Done，由调用方收尾。

if (-not (Get-Command Pwc-Eval -ErrorAction SilentlyContinue)) {
  . (Join-Path $env:USERPROFILE '.agents\skills\playwright-cli\pwc.ps1')
}

$script:PwsEngines = [ordered]@{
  bing  = @{ Origin = 'https://cn.bing.com' }
  baidu = @{ Origin = 'https://www.baidu.com' }
}

$script:PwsOfficialHosts = @(
  'python.org','nodejs.org','mozilla.org','mdn.dev','w3.org','ietf.org','rfc-editor.org',
  'kubernetes.io','docker.com','postgresql.org','mysql.com','redis.io','nginx.org','apache.org',
  'sqlite.org','ubuntu.com','microsoft.com','apple.com','android.com','pytorch.org','tensorflow.org',
  'huggingface.co','ultralytics.com','cran.r-project.org','bioconductor.org','readthedocs.io',
  'git-scm.com','oracle.com','cloudflare.com','aws.amazon.com','go.dev','golang.org','rust-lang.org',
  'npmjs.com','pypi.org','crates.io','nginx.com','openssl.org','gnu.org','kernel.org'
)
$script:PwsPaperHosts = @(
  'arxiv.org','doi.org','ieee.org','acm.org','nature.com','sciencedirect.com','springer.com',
  'mdpi.com','frontiersin.org','plos.org','wiley.com','cambridge.org','openreview.net',
  'semanticscholar.org','pubmed.ncbi.nlm.nih.gov','ncbi.nlm.nih.gov','cell.com'
)
$script:PwsRepoHosts = @('github.com','gitlab.com','bitbucket.org','codeberg.org','gitee.com')
$script:PwsForumHosts = @('stackoverflow.com','stackexchange.com','serverfault.com','superuser.com','superuser.com','linux.do','reddit.com','news.ycombinator.com')
$script:PwsCommunityHosts = @(
  'csdn.net','cnblogs.com','juejin.cn','zhihu.com','medium.com','dev.to','hashnode.dev',
  'segmentfault.com','infoq.cn','oschina.net','51cto.com','bilibili.com','youtube.com',
  'blogspot.com','wordpress.com'
)
$script:PwsLowHosts = @(
  'baijiahao.baidu.com','sohu.com','163.com','toutiao.com','360doc.com','docin.com',
  'book118.com','renrendoc.com','pinterest.com'
)

function Get-PwsOrigin {
  <# 页面上下文必须落在引擎同源，fetch 才不受 CORS 限制；已在该源就跳过导航 #>
  param([string]$Engine)
  $desired = $script:PwsEngines[$Engine].Origin
  $t = $script:PwcTargetFile
  $cur = ''
  if ($t -and (Test-Path -LiteralPath $t)) { $cur = [string](Get-Content -LiteralPath $t -Raw -ErrorAction SilentlyContinue) }
  $ok = $false
  if ($cur) { try { $ok = ([Uri]$cur).GetLeftPart([UriPartial]::Authority) -eq $desired } catch { } }
  if (-not $ok) {
    $wantHost = ([Uri]$desired).Host
    $r = [string](Pwc-Go ($desired + '/'))
    if ($r -notmatch [regex]::Escape($wantHost)) { Start-Sleep -Milliseconds 800; $r = [string](Pwc-Go ($desired + '/')) }
    if ($r -notmatch [regex]::Escape($wantHost)) { throw "Get-PwsOrigin: 导航到 $desired 失败（页面: $r）" }
  }
}

function Get-PwsTier {
  param([string]$HostName)
  $h = ([string]$HostName).ToLowerInvariant().TrimEnd('.')
  if (-not $h) { return 'other' }
  $has = {
    param($list)
    foreach ($d in $list) { if ($h -eq $d -or $h.EndsWith('.' + $d)) { return $true } }
    return $false
  }
  if (& $has $script:PwsLowHosts) { return 'low' }
  if (& $has $script:PwsOfficialHosts) { return 'official' }
  if ($h -match '^(docs?|developer|developers|learn|support|api|reference)\.') { return 'official' }
  if ($h -match '\.(gov|edu)(\.|$)') { return 'official' }
  if (& $has $script:PwsPaperHosts) { return 'paper' }
  if (& $has $script:PwsRepoHosts) { return 'repo' }
  if (& $has $script:PwsForumHosts) { return 'forum' }
  if (& $has $script:PwsCommunityHosts) { return 'community' }
  return 'other'
}

function ConvertFrom-PwsDate {
  param([string]$Text)
  if (-not $Text) { return $null }
  $m = [regex]::Match($Text, '(\d{4})年(\d{1,2})月(\d{1,2})日')
  if (-not $m.Success) { $m = [regex]::Match($Text, '(\d{4})-(\d{2})-(\d{2})') }
  if ($m.Success) { try { return [datetime]::new([int]$m.Groups[1].Value, [int]$m.Groups[2].Value, [int]$m.Groups[3].Value) } catch { } }
  $m = [regex]::Match($Text, '([A-Za-z]{3,9})\.?\s+(\d{1,2}),\s+(\d{4})')
  if ($m.Success) {
    $months = @{ jan = 1; feb = 2; mar = 3; apr = 4; may = 5; jun = 6; jul = 7; aug = 8; sep = 9; oct = 10; nov = 11; dec = 12 }
    $mn = $m.Groups[1].Value.Substring(0, 3).ToLowerInvariant()
    try { return [datetime]::new([int]$m.Groups[3].Value, $months[$mn], [int]$m.Groups[2].Value) } catch { }
  }
  return $null
}

function Get-PwsScore {
  <# 排序提示分：来源层级 + 时效 + 查询词覆盖 + 摘要完整度。不是事实判断，只是决定先读谁 #>
  param($Row, [string]$Query, [datetime]$Now)
  $tier = if ($Row.tier) { $Row.tier } else { Get-PwsTier ([string]$Row.host) }
  $score = switch ($tier) { 'official' { 4 } 'paper' { 4 } 'repo' { 3 } 'forum' { 2 } 'community' { 1 } 'low' { -3 } default { 0 } }
  $dt = ConvertFrom-PwsDate ([string]$Row.date)
  if ($dt) {
    $age = ($Now.Date - $dt.Date).Days
    if ($age -le 365) { $score += 2 } elseif ($age -le 730) { $score += 1 } elseif ($age -gt 1095) { $score -= 1 }
  }
  $tokens = @(([string]$Query).ToLowerInvariant() -split '[^\p{L}\p{N}]+' | Where-Object { $_.Length -ge 2 } | Select-Object -Unique)
  if ($tokens.Count) {
    $hay = (([string]$Row.title) + ' ' + ([string]$Row.snippet) + ' ' + ([string]$Row.host)).ToLowerInvariant()
    $hit = @($tokens | Where-Object { $hay.Contains($_) }).Count
    $ratio = $hit / $tokens.Count
    if ($ratio -ge 0.8) { $score += 2 } elseif ($ratio -ge 0.5) { $score += 1 }
  }
  if ($Row.snippet -and ([string]$Row.snippet).Length -ge 80) { $score += 1 }
  return $score
}

function Add-PwsRanking {
  <# 规范化 URL 去重 + tier/score 标注；-Sort 时按 score 降序重排 #>
  param([object[]]$Rows, [string]$Query, [switch]$Sort, [datetime]$Now = (Get-Date))
  $seen = @{}
  $out = @()
  foreach ($r in $Rows) {
    $u = [string]$r.url
    if (-not $u) { continue }
    $canon = $u
    $hostField = [string]$r.host
    try {
      $x = [Uri]$u
      $hn = $x.Host.ToLowerInvariant() -replace '^www\.', ''
      $path = $x.AbsolutePath.TrimEnd('/')
      $q = $x.Query
      if ($q) {
        $q = ($q.TrimStart('?') -split '&' | Where-Object { $_ -and $_ -notmatch '^(utm_[^=]+|spm|ref|source|from|wfr|for)=' }) -join '&'
        if ($q) { $q = '?' + $q } else { $q = '' }
      }
      $canon = $x.Scheme.ToLowerInvariant() + '://' + $hn + $path + $q
      $hostField = $hn
    } catch { }
    if ($seen.ContainsKey($canon)) { continue }
    $seen[$canon] = $true
    $tier = Get-PwsTier $hostField
    $row = [pscustomobject]@{
      rank = [int]$r.rank; title = [string]$r.title; url = [string]$r.url; host = $hostField
      snippet = [string]$r.snippet; date = $r.date; source = $r.source; tier = $tier; score = 0
    }
    $row.score = Get-PwsScore -Row $row -Query $Query -Now $Now
    $out += $row
  }
  if ($Sort) {
    $out = @($out | Sort-Object @{ Expression = { $_.score }; Descending = $true }, @{ Expression = { $_.rank }; Descending = $false })
  }
  for ($i = 0; $i -lt $out.Count; $i++) { $out[$i].rank = $i + 1 }
  return @($out)
}

function Get-PwsWorkerJs {
  param([hashtable]$Cfg)
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($Cfg | ConvertTo-Json -Compress -Depth 8)))
  return (Get-PwsWorkerTemplate).Replace('__CFG__', $b64)
}

function Get-PwsWorkerTemplate {
  return @'
async () => {
  const CFG = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('__CFG__'), (c) => c.charCodeAt(0))));
  const ORIGINS = { bing: 'https://cn.bing.com', baidu: 'https://www.baidu.com' };
  const t0 = performance.now();
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const cut = (s, n) => (s == null ? null : String(s).replace(/\s+/g, ' ').trim().slice(0, n));
  const hostOf = (u) => { try { return new URL(u).hostname.toLowerCase().replace(/^www\./, ''); } catch (e) { return ''; } };
  const decodeBing = (h) => {
    try {
      const u = new URL(h, location.href);
      if (/(^|\.)bing\.com$/.test(u.hostname) && u.pathname.indexOf('/ck/a') === 0) {
        let x = u.searchParams.get('u');
        if (x) {
          if (x.startsWith('a1')) x = x.slice(2);
          x = x.replace(/-/g, '+').replace(/_/g, '/');
          const pad = (4 - (x.length % 4)) % 4;
          const bin = atob(x + '='.repeat(pad));
          try { return decodeURIComponent(Array.from(bin, (c) => '%' + c.charCodeAt(0).toString(16).padStart(2, '0')).join('')); }
          catch (e) { return bin; }
        }
      }
      return u.href;
    } catch (e) { return h; }
  };

  const parseBing = (d, top) => {
    const out = [];
    for (const li of d.querySelectorAll('#b_results li.b_algo')) {
      const cls = ' ' + String(li.className || '') + ' ';
      if (/\sb_ad\b/.test(cls) || li.querySelector('.b_ad')) continue;
      const a = li.querySelector('h2 a');
      if (!a) continue;
      const title = cut(a.innerText, 300);
      const url = decodeBing(a.getAttribute('href') || a.href);
      if (!title || !url || !/^https?:/i.test(url)) continue;
      const cap = li.querySelector('.b_caption');
      let snipEl = li.querySelector('.b_caption p') || li.querySelector('.b_caption .b_lineclamp1, .b_caption .b_lineclamp2, .b_caption .b_lineclamp3, .b_caption .b_lineclamp4, .b_caption .b_algoSlug') || cap;
      let snippet = '';
      if (snipEl === cap && cap) {
        const lines = cap.innerText.split('\n').map((s) => s.trim()).filter(Boolean);
        snippet = lines[lines.length - 1] || '';
      } else if (snipEl) { snippet = snipEl.innerText || ''; }
      snippet = cut(snippet, 600) || '';
      let date = null;
      const dm = snippet.match(/^((?:[A-Za-z]{3,9}\.?\s+\d{1,2},\s+\d{4})|(?:\d{4}年\d{1,2}月\d{1,2}日))\s*[·•\-–—]\s*/);
      if (dm) { date = dm[1]; snippet = snippet.slice(dm[0].length).trim(); }
      if (snippet.length < 10) snippet = cut(li.innerText, 600) || '';
      out.push({ rank: out.length + 1, title: title, url: url, host: hostOf(url), snippet: snippet, date: date, source: null, sponsored: false });
      if (out.length >= top) break;
    }
    return out;
  };

  const parseBaidu = (d, top) => {
    const out = [];
    for (const li of d.querySelectorAll('#content_left .result')) {
      const a = li.querySelector('h3 a');
      if (!a) continue;
      const text = li.innerText || '';
      const sponsored = /广告/.test(text.slice(0, 120)) || !!li.querySelector('[data-tuiguang], [class*="tuiguang"]');
      if (sponsored) continue;
      const title = cut(a.innerText, 300);
      let url = li.getAttribute('mu') || '';
      if (!url) { try { url = new URL(a.getAttribute('href') || a.href, location.href).href; } catch (e) { url = ''; } }
      if (!title || !url || !/^https?:/i.test(url)) continue;
      let host = hostOf(url);
      if (/(^|\.)baidu\.com$/.test(host) && /\/link(\b|\?)/.test(url)) { host = ''; url = a.href || url; }
      const sEl = li.querySelector('[class*="summary"]');
      const dEl = li.querySelector('[class*="prefix-time"]');
      const srcEl = li.querySelector('[class*="source"]');
      let snippet = cut(sEl ? sEl.innerText : '', 600) || '';
      let date = dEl ? (cut(dEl.innerText, 32) || null) : null;
      if (!snippet) {
        const lines = text.split('\n').map((s) => s.trim()).filter((s) => s && s !== title && s !== (date || ''));
        snippet = cut(lines.join(' '), 600) || '';
      }
      if (!date) { const dm = snippet.match(/^(\d{4}年\d{1,2}月\d{1,2}日)\s*/); if (dm) date = dm[1]; }
      if (date && snippet.indexOf(date) === 0) snippet = snippet.slice(date.length).trim();
      const source = srcEl ? cut(srcEl.innerText, 80) : null;
      out.push({ rank: out.length + 1, title: title, url: url, host: host, snippet: snippet, date: date, source: source, sponsored: false });
      if (out.length >= top) break;
    }
    return out;
  };

  let live = 0;
  const get = async (u) => {
    while (live >= CFG.concurrency) await sleep(40);
    live++;
    try {
      const r = await fetch(u, { headers: { Accept: 'text/html' }, credentials: 'include' });
      return { status: r.status, text: await r.text() };
    } catch (e) { return { status: 0, text: '', err: String(e) }; }
    finally { live--; }
  };

  const searchOne = async (it) => {
    const origin = ORIGINS[it.engine];
    const base = { q: it.q, engine: it.engine, page: it.page || 1, status: 0, rows: [], blocked: false };
    if (!origin) { base.error = 'unknown engine ' + it.engine; return base; }
    if (location.origin !== origin) { base.error = 'page origin is ' + location.origin + ' — navigate to ' + origin + ' first'; return base; }
    const u = origin + (it.engine === 'bing'
      ? '/search?q=' + encodeURIComponent(it.q) + '&ensearch=1' + (it.page > 1 ? '&first=' + ((it.page - 1) * 10 + 1) : '')
      : '/s?wd=' + encodeURIComponent(it.q) + (it.page > 1 ? '&pn=' + ((it.page - 1) * 10) : ''));
    base.url = u;
    let last = { status: 0, text: '' };
    for (let a = 0; a <= CFG.retries; a++) {
      last = await get(u);
      if (last.status === 200) break;
      if (a < CFG.retries) await sleep(CFG.backoff * Math.pow(2, a) + Math.floor(Math.random() * 300));
    }
    base.status = last.status;
    if (last.status !== 200) { base.error = 'http ' + last.status + (last.err ? ' ' + last.err : ''); return base; }
    const d = new DOMParser().parseFromString(last.text, 'text/html');
    const title = (d.querySelector('title') || {}).textContent || '';
    base.title = title;
    const rows = it.engine === 'bing' ? parseBing(d, CFG.top) : parseBaidu(d, CFG.top);
    base.rows = rows;
    base.count = rows.length;
    if (!rows.length) {
      const container = it.engine === 'bing' ? d.querySelector('#b_results') : d.querySelector('#content_left');
      const bodyText = (d.body ? d.body.innerText : '').slice(0, 4000);
      const bot = /captcha|verify you are human|unusual traffic|安全验证|验证码/i.test(title + ' ' + bodyText);
      base.blocked = bot;
      base.error = bot ? 'anti-bot page' : (container ? 'no organic rows parsed (selectors may have changed)' : 'no result container (redirected or blocked)');
    }
    return base;
  };

  const res = await Promise.all(CFG.items.map(searchOne));
  return JSON.stringify({ ok: true, op: 'search', engine: CFG.items[0] ? CFG.items[0].engine : null, wallMs: Math.round(performance.now() - t0), count: res.length, results: res });
}
'@
}

function Invoke-PwsWorker {
  param([hashtable]$Cfg)
  $Cfg.items = @($Cfg.items)
  $raw = Pwc-Eval (Get-PwsWorkerJs $Cfg)
  $txt = ConvertFrom-PwcValue $raw
  try { return ($txt | ConvertFrom-Json) } catch { throw "pws: worker returned non-JSON ($($txt.Length) chars): $($txt.Substring(0, [Math]::Min(300, $txt.Length)))" }
}

function Pws-Search {
  <# 多条查询一次 eval；每条 <q> 或 <q>|<engine>；-Page 可多值。返回数组：
     { channel, ok, q, engine, page, status, url, title, blocked, error, count, rows[] }，rows 含 tier/score/rank。
     -Check 查台账（ledgerHits）；-Log 把查询追加进 _sessions.md；不自动收尾。
     首次会先把页面导航到引擎同源（约 8–10s），之后批量查询只耗一次 eval；多引擎一批会各导航一次。 #>
  param(
    [Parameter(Mandatory, Position = 0)][string[]]$Query,
    [string]$Engine = 'bing',
    [int[]]$Page = @(1),
    [int]$Top = 10,
    [int]$Concurrency = 2,
    [int]$Retries = 1,
    [int]$BackoffMs = 900,
    [switch]$Rank,
    [switch]$Check,
    [switch]$Log,
    [string]$Dir
  )
  if ($Top -lt 1) { throw 'Top must be >= 1' }
  if (-not $Page -or $Page.Count -eq 0) { $Page = @(1) }
  foreach ($pg in $Page) { if ($pg -lt 1) { throw 'Page must be >= 1' } }
  $items = @()
  foreach ($raw in $Query) {
    $e = $Engine.ToLowerInvariant(); $body = $raw
    if ($raw -match '^(.*)\|([A-Za-z]+)$') {
      $suffix = $matches[2].ToLowerInvariant()
      if ($script:PwsEngines.Contains($suffix)) { $body = $matches[1]; $e = $suffix }
    }
    if (-not $script:PwsEngines.Contains($e)) { throw "unknown engine '$e' (bing|baidu)" }
    foreach ($pg in $Page) { $items += [pscustomobject]@{ q = $body; engine = $e; page = $pg } }
  }
  $now = Get-Date
  $all = @()
  $engines = @($items | ForEach-Object { $_.engine } | Select-Object -Unique)
  foreach ($eng in $engines) {
    $grpItems = @($items | Where-Object { $_.engine -eq $eng })
    Get-PwsOrigin $eng
    $cfg = @{ items = @($grpItems); top = $Top; concurrency = $Concurrency; retries = $Retries; backoff = $BackoffMs }
    $rawRes = Invoke-PwsWorker $cfg
    foreach ($res in @($rawRes.results)) {
      $rows = @()
      if ($res.rows) { $rows = Add-PwsRanking -Rows @($res.rows) -Query $res.q -Sort:$Rank -Now $now }
      $all += [pscustomobject]@{
        channel = 'web'; ok = [bool](-not $res.error -and -not $res.blocked)
        q = $res.q; engine = $res.engine; page = $res.page; status = $res.status
        url = $res.url; title = $res.title; blocked = [bool]$res.blocked; error = $res.error
        count = $rows.Count; rows = $rows
      }
    }
  }
  if ($Check -or $Log) {
    $dump = Join-Path $env:USERPROFILE '.agents\skills\github-search\gs_dump.ps1'
    if (-not (Get-Command Get-GsLedgerMatch -ErrorAction SilentlyContinue) -or -not (Get-Command Add-GsSessionRows -ErrorAction SilentlyContinue)) {
      if (Test-Path -LiteralPath $dump) { . $dump }
    }
    if ($Check) {
      $qtexts = @($items | ForEach-Object { $_.q } | Select-Object -Unique)
      $hits = @(Get-GsLedgerMatch -Query $qtexts -Dir $Dir)
      foreach ($r in $all) {
        $mine = @($hits | Where-Object { $_.query -eq $r.q })
        $r | Add-Member -NotePropertyName ledgerHits -NotePropertyValue $mine -Force
      }
    }
    if ($Log) {
      $rows = foreach ($r in $all) { "$($r.q)|$($r.engine)|$(if ($r.error) { 'error' } else { $r.count })" }
      if ($rows) { [void](Add-GsSessionRows -Rows @($rows) -Dir $Dir) }
    }
  }
  return @($all)
}

function Get-PwsReadJs {
  param([int]$Max)
  return @'
(max) => {
  const pick = (sel) => { const m = document.querySelector(sel); return m ? (m.getAttribute('content') || m.getAttribute('datetime') || (m.textContent || '').trim()) : null; };
  const nav = performance.getEntriesByType('navigation')[0];
  const status = nav && typeof nav.responseStatus === 'number' ? nav.responseStatus : null;
  const noisy = 'script,style,noscript,iframe,svg,canvas,nav,header,footer,aside,form,button,[aria-hidden="true"],[class*="cookie"],[class*="newsletter"],[class*="breadcrumb"],[class*="sidebar"]';
  const candidates = ['article', '[role="main"]', 'main', '.markdown-body', '.post-content', '.article-content', '.article-body', '.entry-content', '.content-body', '#mw-content-text', '#content'];
  let best = null;
  for (const sel of candidates) {
    for (const el of document.querySelectorAll(sel)) {
      const c = el.cloneNode(true);
      c.querySelectorAll(noisy).forEach((n) => n.remove());
      const t = (c.textContent || '').replace(/\s+/g, ' ').trim();
      if (t.length >= 200 && (!best || t.length > best.len)) best = { len: t.length, el: c };
    }
  }
  if (!best && document.body) {
    const c = document.body.cloneNode(true);
    c.querySelectorAll(noisy).forEach((n) => n.remove());
    best = { len: 0, el: c };
  }
  let text = best ? (best.el.textContent || '') : '';
  text = text.replace(/\u00a0/g, ' ').replace(/[ \t]+/g, ' ').replace(/\n{3,}/g, '\n\n').trim();
  const canonical = document.querySelector('link[rel="canonical"]');
  return JSON.stringify({
    requestedUrl: location.href,
    finalUrl: canonical && canonical.href ? canonical.href : location.href,
    host: location.hostname.toLowerCase().replace(/^www\./, ''),
    site: pick('meta[property="og:site_name"]'),
    title: document.title || (document.querySelector('h1') || {}).textContent || null,
    published: pick('meta[property="article:published_time"]') || pick('meta[name="date"]') || pick('meta[name="pubdate"]') || pick('meta[name="publishdate"]') || pick('meta[itemprop="datePublished"]') || pick('meta[name="citation_publication_date"]') || pick('meta[name="citation_date"]') || pick('meta[name="dcterms.date"]') || pick('time[datetime]'),
    status: status,
    chars: text.length,
    text: text.slice(0, max),
    hint: text.length < 200 ? 'main content short — SPA, paywall, error page or wrong selector' : null
  });
}
'@
}

function Pws-Read {
  <# 逐个 URL 导航 + 主内容提取。返回 [{requestedUrl,finalUrl,host,site,title,published,status,chars,text,hint}]。
     不自动收尾。每 URL 一次导航（约 3–8s），一次读 2–4 篇足够。 #>
  param(
    [Parameter(Mandatory, Position = 0)][string[]]$Url,
    [int]$Max = 60000
  )
  $js = Get-PwsReadJs $Max
  $docs = @()
  foreach ($u in $Url) {
    $doc = $null
    try {
      Pwc-Go $u | Out-Null
      $raw = Pwc-Eval $js
      $txt = ConvertFrom-PwcValue $raw
      $doc = $txt | ConvertFrom-Json
      $doc | Add-Member -NotePropertyName requestedUrl -NotePropertyValue $u -Force
    } catch {
      $doc = [pscustomobject]@{
        requestedUrl = $u; finalUrl = $null; host = $null; site = $null; title = $null
        published = $null; status = $null; chars = 0; text = $null; hint = ('error: ' + $_.Exception.Message)
      }
    }
    $docs += $doc
  }
  return @($docs)
}

function Format-PwsResults {
  param([object[]]$Results)
  $lines = @()
  foreach ($r in $Results) {
    $head = "## $($r.q) [$($r.engine) p$($r.page)] status=$($r.status) rows=$($r.count)"
    if ($r.blocked) { $head += ' BLOCKED' }
    if ($r.error) { $head += " ERROR=$($r.error)" }
    $lines += $head
    foreach ($row in $r.rows) {
      $d = if ($row.date) { " · $($row.date)" } else { '' }
      $lines += ("{0}. [{1}] {2}{3} — {4} (score {5})" -f $row.rank, $row.tier, $row.title, $d, $row.url, $row.score)
      if ($row.snippet) { $lines += ('   ' + $row.snippet) }
    }
  }
  return ($lines -join "`n")
}
function Pws-SelfTest {
  <# 必中词通道自检：bing 与 baidu 各一个；返回对象（-Json 返回紧凑 JSON 串）。不自动收尾 #>
  param([switch]$Json)
  $rs = @(Pws-Search -Query 'github|bing', '测试|baidu' -Top 3)
  $out = foreach ($r in $rs) {
    [pscustomobject]@{
      engine = $r.engine; q = $r.q; status = $r.status; rows = $r.count
      blocked = $r.blocked; ok = [bool]($r.ok -and $r.count -gt 0); error = $r.error
    }
  }
  if ($Json) { return (ConvertTo-Json -InputObject @($out) -Compress -Depth 4) }
  return @($out)
}
