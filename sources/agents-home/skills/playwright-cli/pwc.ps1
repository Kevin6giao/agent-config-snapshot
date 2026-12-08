# pwc.ps1 v2 — playwright-cli 封装：多会话隔离 + tab 组自动回收
#
# 用法（同一进程内 dot-source，所有命令共享状态）：
#
#     . "$env:USERPROFILE\.agents\skills\playwright-cli\pwc.ps1"
#     Pwc-Status                        # 只读：模式 / 会话名 / 端口 / 组数量
#     Pwc-Ensure                        # 起会话（顺带扫掉孤儿灰组）
#     Pwc-NewTab 'https://example.com'  # 自己的 tab，绝不碰用户正在读的
#     Pwc-Eval '() => document.title + " | " + location.href'
#     Pwc-Snap -Grep 'level=3'
#     Pwc-Done                          # ★收尾：扫灰组 + 关自己的 tab + 断开会话
#
# 也可以当脚本跑：  powershell -File pwc.ps1 gc|done|groups|status|ensure|go|eval ...
#
# ─── v2 的两个硬事实（2026-11-30 在 extension 0.6.0 + @playwright/cli 0.1.22 上实测）─────
#  A) 每次新连接 = 一个新 client session = 新 tab + 一个 tab 组。
#     组标题固定是 `Playwright · playwright-cli`；会话断开时扩展只把组染成灰色(orphan)，
#     既不关 tab 也不删组。所以「跑一次多一个灰组」，攒到最后删不过来。
#     对策：① 会话名按 agent 自动派生（DSH_SESSION_ID），一个 agent 只对应一个组；
#           ② 收尾 Pwc-Done 关掉自己拥有的 tab —— 组空了 Chrome 自动删组；
#           ③ 残留的灰组由 Pwc-Gc / Pwc-Done / Pwc-Revive 兜底清掉。
#  B) 扩展页面是可驱动的：在我们自己的 tab 里打开
#     chrome-extension://<id>/manage.html，页面内就有完整的 chrome.tabs / chrome.tabGroups
#     API，可以批量删 tab 删组。Playwright 客户端通道做不到这点（它只允许操作本会话拥有的 tab），
#     所以批量回收必须走这个「借页面执行」的路子。
#
# ─── 旧版三个 PowerShell 5.1 坑的绕法（保留）─────────────────────────────────────
#  1) `eval '() => x + " | " + y'` → "too many arguments"：PS 5.1 传原生参数不转义内层 `"`。
#     修法：payload 走 base64 + 零引号载体（ConvertTo-PwcCarrier）。
#  2) `snapshot` 把整份 YAML 喷到 stdout，糊满上下文。修法：吞掉 stdout，只回路径 / -Grep 匹配行。
#  3) 会话会消失、抢 daemon 会挂死。修法：命令先执行，只有报 `is not open` 才 revive 一次并重试。
#  4) 扩展模式下用户 Chrome 没在跑时 relay 会拉一个临时实例，命令结束就没了。修法：Pwc-RealChrome。

param(
  # extension = 驱动用户真实 Chrome（默认，带登录态）；cdp = 每个会话一台独立 Chrome
  [ValidateSet('extension', 'cdp')][string]$Mode = 'extension',
  [int]$Port = 0,                 # 0 = 按会话名自动挑空闲端口（cdp 模式）
  [string]$Session,               # 空 = 按 PWC_SESSION / DSH_SESSION_ID / cwd 自动派生
  [string]$Profile,               # 空 = %LOCALAPPDATA%\pwc\sessions\<session>\...
  [switch]$NoAutoGc               # 关掉 revive 后的自动扫灰组
)

$env:NODE_NO_WARNINGS = '1'

# ─── 会话名：默认跟着 agent 走，多个会话天然不撞 ──────────────────────────────────
function Get-PwcShortHash {
  param([string]$Text)
  $sha = [Security.Cryptography.SHA1]::Create()
  try {
    $h = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))
    (($h[0..3] | ForEach-Object { $_.ToString('x2') }) -join '')
  } finally { $sha.Dispose() }
}

function ConvertTo-PwcSlug {
  param([string]$Text)
  $x = ($Text -replace '[^A-Za-z0-9_-]', '-').Trim('-')
  if (-not $x) { $x = 'pwc' }
  if ($x.Length -gt 24) { $x = $x.Substring(0, 24) }
  return $x
}

function Test-PwcPortFree {
  param([int]$Candidate)
  try {
    $l = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Candidate)
    $l.Start(); $l.Stop(); return $true
  } catch { return $false }
}

function Get-PwcAutoPort {
  <# cdp 模式的端口：按会话名哈希落到 9400-9489 区间，然后往后找第一个空闲端口。
     每个会话稳定一端口，多个 agent 并行不会互相抢 daemon。 #>
  $base = 9400 + ([Convert]::ToInt32((Get-PwcShortHash $script:PwcSession).Substring(0, 4), 16) % 90)
  for ($i = 0; $i -lt 90; $i++) {
    $p = 9400 + ((($base - 9400) + $i) % 90)
    if (Test-PwcPortFree $p) { return $p }
  }
  throw 'no free cdp port in 9400-9489'
}

if (-not $Session) {
  if ($env:PWC_SESSION) { $Session = $env:PWC_SESSION }
  elseif ($env:DSH_SESSION_ID) { $Session = 'pwc-' + (Get-PwcShortHash $env:DSH_SESSION_ID) }
  else { $Session = 'pwc-' + (Get-PwcShortHash (Get-Location).Path) }
}
$script:PwcSession = ConvertTo-PwcSlug $Session
$script:PwcMode = $Mode
$script:PwcNoAutoGc = [bool]$NoAutoGc
$script:PwcInGc = $false

if (-not $env:PLAYWRIGHT_MCP_EXTENSION_TOKEN) {
  # 早于 token 写入用户环境变量的 shell 拿不到它；补读一次，扩展连接才不用点确认
  $tok = [Environment]::GetEnvironmentVariable('PLAYWRIGHT_MCP_EXTENSION_TOKEN', 'User')
  if ($tok) { $env:PLAYWRIGHT_MCP_EXTENSION_TOKEN = $tok }
}

$script:PwcNode = (Get-Command node -ErrorAction Stop).Source
$shim = Get-Command playwright-cli -All -ErrorAction Stop |
  Where-Object { $_.CommandType -eq 'ExternalScript' } | Select-Object -First 1
if (-not $shim) { throw 'playwright-cli is not installed globally' }
$script:PwcCli = Join-Path (Split-Path $shim.Source -Parent) 'node_modules\@playwright\cli\playwright-cli.js'
if (-not (Test-Path $script:PwcCli)) { throw "playwright-cli.js not found at $script:PwcCli" }

if ($script:PwcMode -eq 'cdp' -and $Port -le 0) { $Port = Get-PwcAutoPort }
$script:PwcPort = $Port
if (-not $Profile) {
  $Profile = Join-Path $env:LOCALAPPDATA ("pwc\sessions\$($script:PwcSession)\chrome-profile")
}
$script:PwcProfile = $Profile

$script:PwcExtId = 'mmlmfjhmonkocbjadbfplnigmagldckm'
$script:PwcExtUrl = "https://chromewebstore.google.com/detail/playwright-extension/$($script:PwcExtId)"
$script:PwcExtPage = "chrome-extension://$($script:PwcExtId)/manage.html"
# 扩展模式的目标 profile 只由配置 browser.userDataDir 决定（钉死值优先），读它，别猜
$script:PwcConfigPath = Join-Path $env:USERPROFILE '.playwright\cli.config.json'
$script:PwcRealProfile = $null
if (Test-Path $script:PwcConfigPath) {
  try { $script:PwcRealProfile = (Get-Content $script:PwcConfigPath -Raw | ConvertFrom-Json).browser.userDataDir } catch { }
}
if (-not $script:PwcRealProfile) { $script:PwcRealProfile = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data' }

$script:PwcWork = Join-Path (Get-Location).Path '.playwright-cli'
New-Item -ItemType Directory -Force -Path $script:PwcWork | Out-Null
$script:PwcStateDir = Join-Path $script:PwcWork 'sessions'
New-Item -ItemType Directory -Force -Path $script:PwcStateDir | Out-Null
# 每个会话各自的「当前页面」记录：同一项目里并行两个 agent 也不会互相跳页
$script:PwcTargetFile = Join-Path $script:PwcStateDir ($script:PwcSession + '.target')
$script:PwcStateFile = Join-Path $script:PwcStateDir ($script:PwcSession + '.json')

function Pwc-SaveState {
  $state = [ordered]@{
    session = $script:PwcSession; mode = $script:PwcMode; port = $script:PwcPort
    profile = $script:PwcProfile; updated = (Get-Date).ToString('o'); pid = $PID
  }
  try { $state | ConvertTo-Json -Compress | Set-Content -Path $script:PwcStateFile -Encoding utf8 } catch { }
}

function Pwc-RawCli {
  param([string[]]$CliArgs)
  (& $script:PwcNode $script:PwcCli @CliArgs 2>&1 | Out-String)
}

function Pwc-SessionChrome {
  <# 本会话（cdp）自己那台 Chrome 的 PID，按 profile 路径精确匹配，绝不误杀别的会话 #>
  $needle = $script:PwcProfile.TrimEnd('\')
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not $_.CommandLine.Contains('--type=') -and $_.CommandLine.Contains($needle) } |
    Select-Object -ExpandProperty ProcessId
}

function Test-PwcCdpReady {
  <# CDP 端口是否已经能应答。进程起来了 ≠ 调试端口已监听，直接 attach 会报 "is not open" #>
  try {
    $req = [Net.WebRequest]::Create("http://127.0.0.1:$($script:PwcPort)/json/version")
    $req.Timeout = 800
    $resp = $req.GetResponse(); $resp.Close(); return $true
  } catch { return $false }
}

function Pwc-Chrome {
  <# cdp：起（或复用）本会话专属的常驻 Chrome #>
  if (Pwc-SessionChrome -and (Test-PwcCdpReady)) { return }
  $chrome = Get-ChildItem "$env:LOCALAPPDATA\ms-playwright" -Directory -Filter 'chromium-*' -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1 |
    ForEach-Object { Join-Path $_.FullName 'chrome-win64\chrome.exe' }
  if (-not $chrome -or -not (Test-Path $chrome)) { $chrome = Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe' }
  if (-not (Test-Path $chrome)) { throw 'no chrome.exe (ms-playwright chromium-* or system Chrome)' }
  New-Item -ItemType Directory -Force -Path $script:PwcProfile | Out-Null
  # 父进程挂 WmiPrvSE，窗口不随命令退出被回收
  Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = '"' + $chrome + '" --remote-debugging-port=' + $script:PwcPort +
                  ' --user-data-dir="' + $script:PwcProfile + '" --no-first-run --no-default-browser-check about:blank'
  } | Out-Null
  $deadline = (Get-Date).AddSeconds(12)
  while ((Get-Date) -lt $deadline -and -not (Pwc-SessionChrome -and (Test-PwcCdpReady))) { Start-Sleep -Milliseconds 200 }
  Pwc-SaveState
}

function Pwc-ExtProfile {
  <# $script:PwcRealProfile 下装了 Playwright 扩展的那个 profile，没装则 $null #>
  Get-ChildItem $script:PwcRealProfile -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -eq 'Default' -or $_.Name -match '^Profile \d+$' } |
    Where-Object {
      (Test-Path (Join-Path $_.FullName "Extensions\$($script:PwcExtId)")) -or
      ((Test-Path (Join-Path $_.FullName 'Preferences')) -and
       ((Get-Content (Join-Path $_.FullName 'Preferences') -Raw -ErrorAction SilentlyContinue) -match $script:PwcExtId))
    } | Select-Object -First 1
}

function Pwc-Attach {
  if ($script:PwcMode -eq 'extension') {
    Pwc-RawCli @('--session', $script:PwcSession, 'attach', '--extension=chrome') | Out-Null
  } else {
    Pwc-RawCli @('--session', $script:PwcSession, 'attach', "--cdp=http://127.0.0.1:$($script:PwcPort)") | Out-Null
  }
}

function Pwc-RealChromeAlive {
  $real = $script:PwcRealProfile.TrimEnd('\')
  return [bool](Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not $_.CommandLine.Contains('--type=') -and $_.CommandLine.Contains($real) })
}

function Pwc-RealChrome {
  <# 在进程树外（挂 WmiPrvSE）拉起常驻的真实 Chrome，供扩展模式 attach。
     用户 Chrome 没在跑时 relay 会拉临时实例，命令一结束 tab 和登录态全丢——那才是「会话不持久」。 #>
  if (Pwc-RealChromeAlive) { return }
  $chrome = Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'
  if (-not (Test-Path $chrome)) {
    $chrome = Get-ChildItem "$env:LOCALAPPDATA\ms-playwright" -Directory -Filter 'chromium-*' -ErrorAction SilentlyContinue |
      Sort-Object Name -Descending | Select-Object -First 1 |
      ForEach-Object { Join-Path $_.FullName 'chrome-win64\chrome.exe' }
  }
  if (-not (Test-Path $chrome)) { throw 'no chrome.exe (system Chrome or ms-playwright chromium-*)' }
  New-Item -ItemType Directory -Force -Path $script:PwcRealProfile | Out-Null
  Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = '"' + $chrome + '" --user-data-dir="' + $script:PwcRealProfile + '" --no-first-run about:blank'
  } | Out-Null
  $deadline = (Get-Date).AddSeconds(8)
  while ((Get-Date) -lt $deadline -and -not (Pwc-RealChromeAlive)) { Start-Sleep -Milliseconds 150 }
}

function Pwc-TabList { Pwc-RawCli @('--session', $script:PwcSession, 'tab-list') }

function Pwc-RestoreTab {
  <# attach 出来的新连接默认停在 about:blank；把「当前 tab」拨回本会话上次的页面，
     否则每条命令都像「会话丢了」。目标 tab 没了就重新 goto。 #>
  if (-not (Test-Path $script:PwcTargetFile)) { return }
  $target = (Get-Content $script:PwcTargetFile -Raw -ErrorAction SilentlyContinue)
  if (-not $target) { return }
  $target = $target.Trim()
  $list = Pwc-TabList
  if ($list -match 'is not open') { return }
  $found = $false
  foreach ($m in [regex]::Matches($list, '(?m)^-\s+(\d+):\s+(?:\(current\)\s*)?\[[^\]]*\]\(([^)]*)\)')) {
    if ($m.Groups[2].Value -eq $target) {
      $found = $true
      $idx = $m.Groups[1].Value
      if ($list -notmatch "(?m)^-\s+${idx}:\s+\(current\)") {
        Pwc-RawCli @('--session', $script:PwcSession, 'tab-select', $idx) | Out-Null
      }
      break
    }
  }
  if (-not $found) { Pwc-RawCli @('--session', $script:PwcSession, 'goto', $target) | Out-Null }
}

function Pwc-Revive {
  <# 会话没了才 revive 一次；extension 模式顺带把死会话留下的灰组扫掉 #>
  if ($script:PwcMode -eq 'extension') {
    if (-not (Pwc-ExtProfile)) {
      throw ("Playwright Extension is not installed in $($script:PwcRealProfile).`n" +
             "Install it once: $($script:PwcExtUrl)`n" +
             "Or run in cdp mode: . pwc.ps1 -Mode cdp")
    }
    Pwc-RealChrome
    Pwc-Attach
    if (-not $script:PwcNoAutoGc -and -not $script:PwcInGc) {
      $script:PwcInGc = $true
      try { $null = Pwc-Gc -Sweep grey -Blank } catch { } finally { $script:PwcInGc = $false }
    }
  } else {
    Pwc-Chrome
    for ($i = 0; $i -lt 3; $i++) {
      Pwc-Attach
      if ((Pwc-RawCli @('--session', $script:PwcSession, 'tab-list')) -notmatch 'is not open') { break }
      Start-Sleep -Milliseconds 400
    }
  }
  Pwc-SaveState
}

function Pwc-Cli {
  param([string[]]$CliArgs, [switch]$Quiet)
  Pwc-RestoreTab
  $out = (& $script:PwcNode $script:PwcCli @CliArgs 2>&1 | Out-String)
  if ($out -match 'is not open') {
    Pwc-Revive
    Pwc-RestoreTab
    $out = (& $script:PwcNode $script:PwcCli @CliArgs 2>&1 | Out-String)
  }
  if ($out -match 'is not open') {
    throw "session '$($script:PwcSession)' unavailable (mode=$($script:PwcMode), port $($script:PwcPort))`n$out"
  }
  if (-not $Quiet) { $out }
}

function ConvertTo-PwcCarrier {
  param([string]$Js)
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Js))
  $dec = 'new TextDecoder().decode(Uint8Array.from(atob(`' + $b64 + '`),c=>c.charCodeAt(0)))'
  '()=>{const r=eval(' + $dec + ');return typeof r===`function`?r():r}'
}

function Pwc-Eval {
  <# 任意 JS：引号、正则、中文、换行都不用转义 #>
  param([Parameter(Mandatory, ValueFromPipeline)][string]$Js, [string]$OutFile)
  process {
    $carrier = ConvertTo-PwcCarrier $Js
    if ($OutFile) {
      Pwc-Cli @('--session', $script:PwcSession, 'eval', '--filename', $OutFile, $carrier) -Quiet | Out-Null
      return $OutFile
    }
    Pwc-Cli @('--session', $script:PwcSession, '--raw', 'eval', $carrier)
  }
}

function Pwc-JsFile {
  param([Parameter(Mandatory)][string]$Path)
  Pwc-Eval (Get-Content -Raw -Encoding UTF8 $Path)
}

# ─── tab 组回收：借扩展页面执行（扩展页面里有 chrome.tabs / chrome.tabGroups 全量 API）──
function New-PwcJanitorJs {
  param([ValidateSet('grey', 'all', 'none')][string]$Sweep = 'grey', [bool]$Blank = $false)
  $tpl = @'
async () => {
  const SWEEP = '__SWEEP__';
  const BLANK = __BLANK__;
  const self = await chrome.tabs.getCurrent();
  const selfId = self ? self.id : undefined;
  const ownGroup = self && typeof self.groupId === 'number' && self.groupId >= 0 ? self.groupId : undefined;
  const isPw = (g) => (g.title || '').startsWith('Playwright');
  const before = (await chrome.tabGroups.query({})).filter(isPw);
  const victims = before.filter((g) => SWEEP === 'all' ? g.id !== ownGroup : (SWEEP === 'grey' ? g.color === 'grey' : false));
  const victimIds = new Set(victims.map((g) => g.id));
  const tabs = await chrome.tabs.query({});
  const kill = tabs
    .filter((t) => !t.pinned && t.id !== selfId && (victimIds.has(t.groupId) || (BLANK && t.groupId === -1 && t.url === 'about:blank')))
    .map((t) => t.id);
  let closed = 0;
  const failed = [];
  for (const id of kill) {
    try { await chrome.tabs.remove(id); closed++; } catch (e) { failed.push(String(id)); }
  }
  const after = (await chrome.tabGroups.query({})).filter(isPw);
  const result = {
    sweep: SWEEP,
    blank: BLANK,
    groupsBefore: before.length,
    groupsClosed: victims.length,
    tabsClosed: closed,
    tabsFailed: failed.length,
    groupsAfter: after.length,
    survivors: after.map((g) => g.color).join(',')
  };
  return JSON.stringify(result);
}
'@
  return $tpl.Replace('__SWEEP__', $Sweep).Replace('__BLANK__', $(if ($Blank) { 'true' } else { 'false' }))
}

function Pwc-CloseExtPageTabs {
  <# 关掉本会话里所有扩展页面 tab。不能靠页面内 setTimeout 自关：
     后台 tab 的定时器会被 Chrome 节流到 1 分钟一次，等于关不掉 —— 于是 manage.html 越攒越多。 #>
  # cdp：先把本会话 Chrome 的 PID 记下来（detach 前后进程可能已经退出，事后查不到）
  $cdpPids = @()
  if ($script:PwcMode -eq 'cdp') { $cdpPids = @(Pwc-SessionChrome) }
  $closed = 0
  for ($i = 0; $i -lt 6; $i++) {
    $list = Pwc-TabList
    if ($list -match 'is not open') { break }
    $idx = $null
    foreach ($m in [regex]::Matches($list, '(?m)^-\s+(\d+):\s+(?:\(current\)\s*)?\[[^\]]*\]\(([^)]*)\)')) {
      if ($m.Groups[2].Value.StartsWith($script:PwcExtPage)) { $idx = $m.Groups[1].Value }
    }
    if ($null -eq $idx) { break }
    Pwc-RawCli @('--session', $script:PwcSession, 'tab-close', $idx) | Out-Null
    $closed++
  }
  return $closed
}

function Pwc-ExtEval {
  <# 在本会话的一个新 tab 里打开扩展页面并执行 JS；执行完把该 tab 关掉。
     注意：这里刻意不走 Pwc-Cli，否则 Pwc-RestoreTab 会把当前 tab 拨回目标页。 #>
  param([Parameter(Mandatory)][string]$Js)
  if ($script:PwcMode -ne 'extension') { throw 'extension page eval 只在 extension 模式可用（cdp 没有扩展也没有组）' }
  Pwc-Cli @('--session', $script:PwcSession, 'tab-new', $script:PwcExtPage) -Quiet | Out-Null
  $carrier = ConvertTo-PwcCarrier $Js
  $json = Pwc-RawCli @('--session', $script:PwcSession, '--raw', 'eval', $carrier)
  if ($json -match 'is not open') {
    Pwc-Revive
    Pwc-Cli @('--session', $script:PwcSession, 'tab-new', $script:PwcExtPage) -Quiet | Out-Null
    $json = Pwc-RawCli @('--session', $script:PwcSession, '--raw', 'eval', $carrier)
  }
  Pwc-CloseExtPageTabs | Out-Null
  return $json.Trim()
}

function Expand-PwcJsonString {
  param([string]$Raw)
  $t = $Raw.Trim()
  if (-not $t) { return $null }
  try { $t = $t | ConvertFrom-Json } catch { }
  return $t
}

function Pwc-Gc {
  <# 回收 tab 组：
       -Sweep grey（默认）只删「灰组」= 已经断开连接的会话残留，安全；
       -Sweep all  删掉除本会话之外的所有 Playwright 组（别在有别的 agent 跑的时候用）；
       -Blank      顺手关掉无主的 about:blank 残留 tab（Playwright 自动补的那个）。 #>
  param([ValidateSet('grey', 'all')][string]$Sweep = 'grey', [switch]$Blank, [switch]$Raw)
  if ($script:PwcMode -ne 'extension') { return 'cdp 模式没有 tab 组，无需回收' }
  $js = New-PwcJanitorJs -Sweep $Sweep -Blank ([bool]$Blank)
  # 注意：局部变量不能叫 $raw —— PowerShell 变量名不区分大小写，会覆盖 -Raw 开关参数
  $json = Pwc-ExtEval $js
  if ($Raw) { return $json }
  $inner = Expand-PwcJsonString $json
  if (-not $inner) { return $json }
  try {
    $o = $inner | ConvertFrom-Json
    "gc($($o.sweep)): 组 $($o.groupsBefore) -> $($o.groupsClosed) 个回收, 关掉 $($o.tabsClosed) 个 tab, 剩余 $($o.groupsAfter) 个组$(if ($o.survivors) { ' [' + $o.survivors + ']' })"
  } catch { $inner }
}

function Pwc-Groups {
  <# 列出现存 Playwright tab 组（id / 颜色 / tab）；grey = 死会话残留，可直接 Pwc-Gc #>
  $js = @'
async () => {
  const groups = (await chrome.tabGroups.query({})).filter((g) => (g.title || '').startsWith('Playwright'));
  const tabs = await chrome.tabs.query({});
  const out = groups.map((g) => ({
    id: g.id, color: g.color, title: g.title,
    tabs: tabs.filter((t) => t.groupId === g.id).map((t) => (t.url || '').slice(0, 100))
  }));
  return JSON.stringify(out);
}
'@
  $raw = Pwc-ExtEval $js
  if (-not $raw -or $raw -eq '""') { return 'no Playwright tab groups' }
  $inner = Expand-PwcJsonString $raw
  try { ($inner | ConvertFrom-Json) | ConvertTo-Json -Depth 5 } catch { $inner }
}

function Pwc-Reap {
  <# 杀掉别的会话（已结束）留下的 cdp Chrome 僵尸进程，只动 %LOCALAPPDATA%\pwc\sessions\ 下的 profile #>
  $root = (Join-Path $env:LOCALAPPDATA 'pwc\sessions').TrimEnd('\')
  $mine = $script:PwcProfile.TrimEnd('\')
  $killed = @()
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not $_.CommandLine.Contains('--type=') -and $_.CommandLine.Contains($root) -and -not $_.CommandLine.Contains($mine) } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop; $killed += $_.ProcessId } catch { } }
  if ($killed.Count) { "reaped cdp chrome: $($killed -join ',')" } else { 'no zombie cdp chrome' }
}

function Pwc-Done {
  <# ★ 收尾（extension 模式每条任务都必须跑）：扫灰组 → 关掉自己的 tab（组随之消失）→ 断开会话。
     不跑就会攒灰组；攒到删不过来就是这个函数没执行。 #>
  param([switch]$Quiet, [switch]$PurgeProfile)
  $report = [ordered]@{ session = $script:PwcSession; mode = $script:PwcMode }
  if ($script:PwcMode -eq 'extension') {
    try { $report.gc = (Pwc-Gc -Sweep grey -Blank | Out-String).Trim() } catch { $report.gc = "skipped: $($_.Exception.Message)" }
  }
  # cdp：先把本会话 Chrome 的 PID 记下来（detach 前后进程可能已经退出，事后查不到）
  $cdpPids = @()
  if ($script:PwcMode -eq 'cdp') { $cdpPids = @(Pwc-SessionChrome) }
  $closed = 0
  for ($i = 0; $i -lt 6; $i++) {
    $list = Pwc-TabList
    if ($list -match 'is not open') { break }
    if (-not ([regex]::IsMatch($list, '(?m)^-\s+\d+:'))) { break }
    # 关到最后 Playwright 会回一句 "No open tabs." 并惰性补一个 about:blank（不加入任何组），
    # 这时再 tab-close 就是空转，必须停。
    $out = Pwc-RawCli @('--session', $script:PwcSession, 'tab-close', '0')
    $closed++
    if ($out -match 'No open tabs') { break }
  }
  $report.tabsClosed = $closed
  Pwc-RawCli @('--session', $script:PwcSession, 'detach') | Out-Null
  if ($script:PwcMode -eq 'cdp') {
    $killed = @($cdpPids + @(Pwc-SessionChrome) | Sort-Object -Unique)
    foreach ($p in $killed) { try { Stop-Process -Id $p -Force -ErrorAction Stop } catch { } }
    $report.chromeKilled = $killed.Count
    if ($PurgeProfile -and (Test-Path $script:PwcProfile)) {
      Remove-Item $script:PwcProfile -Recurse -Force -ErrorAction SilentlyContinue
    }
  }
  Remove-Item $script:PwcTargetFile -Force -ErrorAction SilentlyContinue
  Remove-Item $script:PwcStateFile -Force -ErrorAction SilentlyContinue
  if (-not $Quiet) { ($report | ConvertTo-Json -Compress) }
}

function Pwc-Session { $script:PwcSession }

function Pwc-Ensure {
  Pwc-Revive
  if ($script:PwcMode -eq 'extension') {
    "mode=extension (real Chrome)  session=$($script:PwcSession)  profile=$(if ($p = Pwc-ExtProfile) { $p.Name } else { 'EXTENSION NOT INSTALLED' })"
  } else {
    "mode=cdp  session=$($script:PwcSession)  chrome :$($script:PwcPort)  profile=$($script:PwcProfile)"
  }
}

function Pwc-Status {
  param([switch]$Groups)
  "mode       : $($script:PwcMode)"
  "session    : $($script:PwcSession)   (PWC_SESSION=$($env:PWC_SESSION)  DSH_SESSION_ID=$(if ($env:DSH_SESSION_ID) { 'set' } else { 'unset' }))"
  if ($script:PwcMode -eq 'extension') {
    $p = Pwc-ExtProfile
    "real chrome: $($script:PwcRealProfile)"
    "extension  : $(if ($p) { 'installed in ' + $p.Name } else { 'MISSING -> ' + $script:PwcExtUrl })"
  } else {
    "cdp chrome : http://127.0.0.1:$($script:PwcPort)  pid=$(($(Pwc-SessionChrome)) -join ',')"
    "profile    : $($script:PwcProfile)"
  }
  "work dir   : $($script:PwcWork)"
  if ($Groups -and $script:PwcMode -eq 'extension') { '--- groups ---'; Pwc-Groups }
}

function Pwc-NewTab {
  <# 自己的 tab，驱动页面时不会劫持用户正在读的那个 #>
  param([string]$Url = 'about:blank')
  Pwc-Cli @('--session', $script:PwcSession, 'tab-new', $Url) -Quiet | Out-Null
  $href = Pwc-Eval '()=>location.href'
  Set-Content -Path $script:PwcTargetFile -Value ($href -replace '^"|"$', '') -Encoding utf8
  $href
}

function Pwc-Go {
  <# 导航到 URL。先确保有「本会话自己的 tab」再 goto：
     否则 Pwc-Cli 内部的 Pwc-RestoreTab 会把当前 tab 导航到旧页面 —— 那可能是用户或别的 agent 的 tab，
     劫持后 tab-close 关不掉（已不在本会话 ownership 里），会永久挂在浏览器里、组也删不掉。 #>
  param([Parameter(Mandatory)][string]$Url)
  Remove-Item $script:PwcTargetFile -Force -ErrorAction SilentlyContinue
  $list = Pwc-TabList
  $hasOwn = ($list -notmatch 'is not open') -and [bool]([regex]::IsMatch($list, '(?m)^-\s+\d+:'))
  if (-not $hasOwn) { Pwc-RawCli @('--session', $script:PwcSession, 'tab-new', 'about:blank') | Out-Null }
  Pwc-Cli @('--session', $script:PwcSession, 'goto', $Url) -Quiet | Out-Null
  Set-Content -Path $script:PwcTargetFile -Value $Url -Encoding utf8
  Pwc-Eval '()=>document.title+" | "+location.href'
}

function Pwc-Snap {
  <# snapshot 的 stdout 全部吞掉：只回 yml 路径，或 -Grep 匹配行（带 1 行上下文） #>
  param([string]$Grep, [switch]$Full)
  Pwc-Cli @('--session', $script:PwcSession, 'snapshot') -Quiet | Out-Null
  $f = (Get-ChildItem (Join-Path $script:PwcWork 'page-*.yml') |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
  if ($Grep) {
    $f
    Select-String -Path $f -Pattern $Grep -Context 1, 1 | ForEach-Object {
      $_.Context.PreContext | ForEach-Object { $_.Trim() }
      $_.Line.Trim()
      $_.Context.PostContext | ForEach-Object { $_.Trim() }
      '---'
    }
  } elseif ($Full) { Get-Content $f -Encoding UTF8 }
  else { $f }
}

function Pwc-Links {
  param([string]$Prefix = '/')
  Pwc-Eval ('()=>[...document.links].filter(a=>a.pathname.startsWith(`' + $Prefix + '`)).map(a=>a.pathname+`\t`+a.textContent.trim()).filter((v,i,s)=>s.indexOf(v)===i).join(`\n`)')
}

function Pwc-Text {
  param([string]$OutFile)
  if (-not $OutFile) { $OutFile = Join-Path $script:PwcWork ("text-$($script:PwcSession).txt") }
  Pwc-Eval '()=>document.body.innerText' $OutFile | Out-Null
  "$OutFile  ($((Get-Item $OutFile).Length) bytes)"
}

function Pwc-Tabs { Pwc-TabList }
function Invoke-PwcAction {
  <# 交互类命令的统一出口：失败时把 CLI 的原始报错抛出来，不再假成功。
     典型失败：click 卡 `waiting for element to be visible, enabled and stable` 5s 超时（ref 已重排 / 窗口在后台）。 #>
  param([string]$Ok, [string[]]$CliArgs)
  $text = [string](Pwc-Cli (@('--session', $script:PwcSession) + $CliArgs))
  if ($text -match '(?m)^###\s*Error' -or $text -match '(?m)^Error:') {
    throw "$Ok FAILED — ref 可能已重排，重新 Pwc-Snap 取 refs；click 卡 stable 先查 document.visibilityState`n$text"
  }
  $Ok
}
function Pwc-Click { param([string]$Ref) Invoke-PwcAction 'clicked' @('click', $Ref) }
function Pwc-Press { param([string]$Key) Invoke-PwcAction 'pressed' @('press', $Key) }
function Pwc-Fill {
  param([string]$Ref, [Parameter(ValueFromRemainingArguments)][string[]]$Value)
  Invoke-PwcAction 'filled' @('fill', $Ref, ($Value -join ' '))
}
function Pwc-Shot {
  param([string]$OutFile)
  if (-not $OutFile) { $OutFile = Join-Path $script:PwcWork ("shot-$($script:PwcSession).png") }
  Pwc-Cli @('--session', $script:PwcSession, 'screenshot', $OutFile) -Quiet | Out-Null
  $OutFile
}

# ─── 脚本模式：powershell -File pwc.ps1 <verb> [args...] ─────────────────────────────────
$dotSourced = $MyInvocation.InvocationName -eq '.'
if (-not $dotSourced -and $args.Count -gt 0) {
  $v = $args[0]; $rest = @($args | Select-Object -Skip 1)
  switch ($v) {
    'ensure'  { Pwc-Ensure }
    'status'  { Pwc-Status }
    'done'    { Pwc-Done }
    'gc'      { if ($rest -contains '--all') { Pwc-Gc -Sweep all } else { Pwc-Gc } }
    'groups'  { Pwc-Groups }
    'reap'    { Pwc-Reap }
    'go'      { Pwc-Go $rest[0] }
    'newtab'  { Pwc-NewTab $rest[0] }
    'eval'    { Pwc-Eval ($rest -join ' ') }
    'text'    { Pwc-Text $rest[0] }
    'snap'    { Pwc-Snap }
    'links'   { Pwc-Links $rest[0] }
    'tabs'    { Pwc-Tabs }
    default   { 'verbs: ensure status done gc [--all] groups reap go newtab eval text snap links tabs  (prefer dot-sourcing)' }
  }
}
