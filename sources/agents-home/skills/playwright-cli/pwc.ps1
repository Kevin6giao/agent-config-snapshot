# pwc.ps1 v3 — playwright-cli 封装：多会话隔离 + tab 组自动回收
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
# ─── v3 的两个硬事实（2026-12-09 在 extension 0.6.0 + @playwright/cli 0.1.25 上重测）─────
#  A) 每次新连接 = 一个新 client session = 新 tab + 一个 tab 组。
#     **组标题 = session 名**（0.1.23+ 起；`--no-tab-group` 可关闭建组，`--session-color` 指定颜色）。
#     0.1.22 及更早是固定标题 `Playwright · playwright-cli`，所以匹配条件必须两种都认。
#     会话断开时扩展只把组染成灰色(orphan)，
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
  # 脚本模式：pwc <verb> <args...>。dot-source 时忽略。
  [Parameter(Position = 0)][string]$Verb,
  [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$VerbArgs,
  # extension = 驱动用户真实 Chrome（默认，带登录态）；cdp = 每个会话一台独立 Chrome
  [ValidateSet('extension', 'cdp')][string]$Mode = 'extension',
  [int]$Port = 0,                 # 0 = 按会话名自动挑空闲端口（cdp 模式）
  [string]$Session,               # 空 = 按 PWC_SESSION / DSH_SESSION_ID / cwd 自动派生
  [string]$Profile,               # 空 = %LOCALAPPDATA%\pwc\sessions\<session>\...
  [string]$Root,                  # 项目根（.playwright-cli / 快照都落这里）；空 = $env:PWC_ROOT，再退回 cwd
  [switch]$NoAutoGc,               # 关掉 revive 后的自动扫灰组
  [switch]$Json                    # 脚本模式：结果包成 {"ok":…,"value":…} / 失败 {"ok":false,"error":…} + exit 1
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
$script:PwcJson = [bool]$Json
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

# 项目根：playwright-cli 的 cwd 决定 .playwright-cli 落点，固定住它，cwd 漂移也把快照写回项目
if (-not $Root) { $Root = $env:PWC_ROOT }
if (-not $Root) { $Root = (Get-Location).Path }
if (-not (Test-Path -LiteralPath $Root)) { throw "PWC root not found: $Root" }
$script:PwcRoot = (Resolve-Path -LiteralPath $Root).Path

# 组标题：0.1.22 = `Playwright · playwright-cli`（固定）；0.1.25 = session 名。两种都认（janitor/Pwc-Groups 里的 isPw）。
# 固定会话颜色（0.1.23+）：让本 agent 的组在标签栏里一眼可辨；grey 是断开后的状态色，不能选
$script:PwcSessionColors = @('blue', 'red', 'yellow', 'green', 'pink', 'purple', 'cyan', 'orange')
$script:PwcSessionColor = $script:PwcSessionColors[
  ([Convert]::ToInt32((Get-PwcShortHash $script:PwcSession).Substring(0, 4), 16)) % $script:PwcSessionColors.Count]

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

$script:PwcWork = Join-Path $script:PwcRoot '.playwright-cli'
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

function Pwc-Prune {
  <# 产物保留：每个 root 的 page-*.yml / shot-*.png 只留最近 Keep 个（默认 20，$env:PWC_KEEP 覆盖）。
     这样 .playwright-cli 不随任务数增长（历史遗留：10 个仓库攒了 3450 个文件）。返回删除个数。 #>
  param([int]$Keep = 0)
  if ($Keep -le 0) { $Keep = if ($env:PWC_KEEP) { [int]$env:PWC_KEEP } else { 20 } }
  $files = Get-ChildItem -LiteralPath $script:PwcWork -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -like 'page-*.yml' -or $_.Name -like 'shot-*.png' -or $_.Name -like 'console-*.log' -or $_.Name -like 'text-*.txt' }
  if (-not $files) { return 0 }
  $old = @($files | Sort-Object LastWriteTime -Descending | Select-Object -Skip $Keep)
  foreach ($f in $old) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
  return $old.Count
}

function Enter-PwcLock {
  <# 同名会话串行化：两个命令同时驱动一个 daemon 会把会话弄卡。
     用命名 Mutex（进程崩溃自动释放），抢不到就明确报错，而不是挂住。 #>
  param([int]$WaitMs = 1500)
  $name = 'Local\pwc-' + ($script:PwcSession -replace '[^A-Za-z0-9_-]', '_')
  $script:PwcMutex = [Threading.Mutex]::new($false, $name)
  if (-not $script:PwcMutex.WaitOne($WaitMs)) {
    $script:PwcMutex.Dispose(); $script:PwcMutex = $null
    throw "session '$($script:PwcSession)' busy: 另一条命令正用同一会话名（等 ${WaitMs}ms 仍未释放）。并行时换 -Session <name>"
  }
}

function Exit-PwcLock {
  if ($script:PwcMutex) {
    try { $script:PwcMutex.ReleaseMutex() } catch { }
    try { $script:PwcMutex.Dispose() } catch { }
    $script:PwcMutex = $null
  }
}

function Pwc-Doctor {
  <# 一条命令回答「为什么不通」：node / CLI / 扩展 / token / Chrome / 残留进程 / 产物体积 / 活跃会话 #>
  $warn = @()
  $lines = @()

  $lines += "node      : $(& $script:PwcNode -v)  $script:PwcNode"
  $lines += "pwsh      : $($PSVersionTable.PSVersion)"
  $lines += "cli       : $(& $script:PwcNode $script:PwcCli --version)"
  $lines += "root      : $($script:PwcRoot)"
  $lines += "session   : $($script:PwcSession)  mode=$($script:PwcMode)  color=$($script:PwcSessionColor)"

  $ext = Pwc-ExtProfile
  $extVer = if ($ext) {
    (Get-ChildItem (Join-Path $ext.FullName "Extensions\$($script:PwcExtId)") -Directory -ErrorAction SilentlyContinue |
      Sort-Object Name -Descending | Select-Object -First 1).Name
  }
  $lines += "extension : $(if ($ext) { "installed in $($ext.Name) $(if ($extVer) { "(v$extVer)" })" } else { "MISSING -> $($script:PwcExtUrl)" })"
  if (-not $ext) { $warn += 'extension missing' }

  $hasTok = [bool]($env:PLAYWRIGHT_MCP_EXTENSION_TOKEN -or [Environment]::GetEnvironmentVariable('PLAYWRIGHT_MCP_EXTENSION_TOKEN', 'User'))
  $lines += "token     : $(if ($hasTok) { 'set' } else { 'unset (attach 时扩展会弹确认)' })"
  if (-not $hasTok) { $warn += 'extension token unset' }

  $chrome = @(Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not ([string]$_.CommandLine).Contains('--type=') })
  $lines += "chrome    : $(if ($chrome.Count) { "$($chrome.Count) window process, profile=$([IO.Path]::GetFileName($script:PwcRealProfile))" } else { 'not running (首次 grab 会拉起，约 8–10s)' })"

  $zombies = @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { ([string]$_.CommandLine) -like '*playwright-cli.js*' })
  $lines += "zombies   : $($zombies.Count) stale CLI client(s)"
  if ($zombies.Count) { $warn += "kill $($zombies.Count) stale CLI client(s)" }

  $files = @(Get-ChildItem -LiteralPath $script:PwcWork -File -ErrorAction SilentlyContinue)
  $keep = if ($env:PWC_KEEP) { [int]$env:PWC_KEEP } else { 20 }
  $lines += "artifacts : $($files.Count) file(s) in $($script:PwcWork) (keep last $keep)"
  if ($files.Count -gt $keep) { $warn += "run 'pwc.ps1 prune' to trim $($files.Count - $keep)" }

  $sessions = Pwc-RawCli @('list') 2>$null
  $lines += "sessions  : $(if ($sessions -match '(?m)^-\s+(\S+):') { 'open' } else { 'none' })"

  $lines += "timeout   : $(if ($env:PWC_TIMEOUT_MS) { $env:PWC_TIMEOUT_MS } else { 90000 })ms"

  $lines -join "`n"
  if ($warn.Count) { "status    : WARN — $($warn -join '; ')" } else { 'status    : OK' }
}

function Pwc-RawCli {
  <# 所有 CLI 调用都在 $script:PwcRoot 下执行：快照/录像/下载的落点与 Pwc-Snap 找文件的位置一致。
     带超时（默认 90000ms，$env:PWC_TIMEOUT_MS 覆盖）：卡住的 CLI 直接杀掉并抛错，避免整轮命令挂死。 #>
  param([string[]]$CliArgs, [int]$TimeoutMs = 0)
  if ($TimeoutMs -le 0) {
    $TimeoutMs = if ($env:PWC_TIMEOUT_MS) { [int]$env:PWC_TIMEOUT_MS } else { 90000 }
  }
  Push-Location -LiteralPath $script:PwcRoot
  try {
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $script:PwcNode
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $psi.WorkingDirectory = $script:PwcRoot
    if ($psi.PSObject.Properties['ArgumentList']) {
      $psi.ArgumentList.Add($script:PwcCli)
      foreach ($a in $CliArgs) { $psi.ArgumentList.Add([string]$a) }
    } else {
      $psi.Arguments = '"' + $script:PwcCli + '" ' +
        (($CliArgs | ForEach-Object { '"' + ([string]$_).Replace('"', '\"') + '"' }) -join ' ')
    }
    $proc = [Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($TimeoutMs)) {
      try { $proc.Kill($true) } catch { }
      throw "playwright-cli timed out after ${TimeoutMs}ms (pwc … $($CliArgs -join ' ')); 增加 PWC_TIMEOUT_MS 或先 pwc.ps1 reap 清僵尸"
    }
    $out = $outTask.GetAwaiter().GetResult()
    $err = $errTask.GetAwaiter().GetResult()
    if ($err) { $out + $err } else { $out }
  } finally { Pop-Location }
}

function Pwc-SessionChrome {
  <# 本会话（cdp）自己那台 Chrome 的 PID，按 profile 路径精确匹配，绝不误杀别的会话 #>
  $needle = $script:PwcProfile.TrimEnd('\')
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not ([string]$_.CommandLine).Contains('--type=') -and ([string]$_.CommandLine).Contains($needle) } |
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
    # attach 参数保持最小集：--extension + --session-color。本机（扩展 0.6.0 + CLI 0.1.25）上
    # 加 --no-tab-group 会让 attach 停在连接阶段；要零组请用配置 "tabGroup": false。
    Pwc-RawCli @('--session', $script:PwcSession, 'attach', '--extension=chrome',
                 "--session-color=$($script:PwcSessionColor)") | Out-Null
  } else {
    Pwc-RawCli @('--session', $script:PwcSession, 'attach', "--cdp=http://127.0.0.1:$($script:PwcPort)") | Out-Null
  }
}

function Pwc-RealChromeAlive {
  $real = $script:PwcRealProfile.TrimEnd('\')
  return [bool](Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not ([string]$_.CommandLine).Contains('--type=') -and ([string]$_.CommandLine).Contains($real) })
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
    # 一次性 grab 不需要顺手扫灰组（那是 done 的事），跳过可省 5–8s
    if (-not $script:PwcNoAutoGc -and -not $script:PwcInGc -and -not $script:PwcInGrab) {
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
  $out = Pwc-RawCli $CliArgs
  if ($out -match 'is not open') {
    Pwc-Revive
    Pwc-RestoreTab
    $out = Pwc-RawCli $CliArgs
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
  const OWN = '__OWN__';
  const EXT = '__EXT__';
  const self = await chrome.tabs.getCurrent();
  const selfId = self ? self.id : undefined;
  const ownGroup = self && typeof self.groupId === 'number' && self.groupId >= 0 ? self.groupId : undefined;
  const tabs = await chrome.tabs.query({});
  const byGroup = new Map();
  for (const t of tabs) { const a = byGroup.get(t.groupId) || []; a.push(t); byGroup.set(t.groupId, a); }
  // 组标题 = session 名（0.1.23+，任意名字）或固定 `Playwright …`（≤0.1.22）；
  // 兜底认扩展页特征：Playwright 扩展建的组里必有一个 chrome-extension://<id>/ 连接页。
  const isPw = (g) => {
    const t = g.title || '';
    if (t === OWN || /^(Playwright|pwc-)/.test(t)) return true;
    return (byGroup.get(g.id) || []).some((x) => String(x.url || '').startsWith(EXT));
  };
  const before = (await chrome.tabGroups.query({})).filter(isPw);
  const victims = before.filter((g) => SWEEP === 'all' ? g.id !== ownGroup : (SWEEP === 'grey' ? g.color === 'grey' : false));
  const victimIds = new Set(victims.map((g) => g.id));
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
  return $tpl.Replace('__SWEEP__', $Sweep).Replace('__BLANK__', $(if ($Blank) { 'true' } else { 'false' })).Replace('__OWN__', $script:PwcSession).Replace('__EXT__', ($script:PwcExtPage -replace 'manage\.html$', ''))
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
     注意：这里刻意不走 Pwc-Cli，否则 Pwc-RestoreTab 会把当前 tab 拨回目标页。
     -DetachAfter：清理类调用（调用前本来没有会话）用 `detach --close-tabs` 一次关光再断开，
     这样临时会话不会留下一个「组里还有 about:blank」的残组 —— 逐 tab-close 关不空组。 #>
  param([Parameter(Mandatory)][string]$Js, [switch]$DetachAfter)
  if ($script:PwcMode -ne 'extension') { throw 'extension page eval 只在 extension 模式可用（cdp 没有扩展也没有组）' }
  Pwc-Cli @('--session', $script:PwcSession, 'tab-new', $script:PwcExtPage) -Quiet | Out-Null
  $carrier = ConvertTo-PwcCarrier $Js
  $json = Pwc-RawCli @('--session', $script:PwcSession, '--raw', 'eval', $carrier)
  if ($json -match 'is not open') {
    Pwc-Revive
    Pwc-Cli @('--session', $script:PwcSession, 'tab-new', $script:PwcExtPage) -Quiet | Out-Null
    $json = Pwc-RawCli @('--session', $script:PwcSession, '--raw', 'eval', $carrier)
  }
  if ($DetachAfter) {
    Pwc-RawCli @('--session', $script:PwcSession, 'detach', '--close-tabs') | Out-Null
    Remove-Item $script:PwcTargetFile -Force -ErrorAction SilentlyContinue
  } else {
    Pwc-CloseExtPageTabs | Out-Null
    # 关键：manage.html 关掉后「当前 tab」可能仍指向它（Playwright 记着上次选中项），
    # 下一条命令就会读到扩展页而不是业务页。显式拨回业务 tab。
    $list = Pwc-TabList
    if ($list -notmatch 'is not open') {
      $cur = $null
      foreach ($m in [regex]::Matches($list, '(?m)^-\s+(\d+):\s+(\(current\)\s*)?\[[^\]]*\]\(([^)]*)\)')) {
        if (-not $m.Groups[2].Success -and -not $m.Groups[3].Value.StartsWith('chrome-extension://')) { $cur = $m.Groups[1].Value; break }
      }
      if ($null -ne $cur) { Pwc-RawCli @('--session', $script:PwcSession, 'tab-select', $cur) | Out-Null }
      Pwc-RestoreTab
    }
  }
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
  # 调用前本来没有会话 → 这次 eval 自己 revive 一个临时会话：不建组（观察不改变状态），收尾 detach --close-tabs
  $list = Pwc-TabList
  $hadSession = ($list -notmatch 'is not open') -and [bool]([regex]::IsMatch($list, '(?m)^-\s+\d+:'))
  # 局部变量用 $got / $opt 这类名字：PS 变量名不区分大小写，$raw 会覆盖 -Raw 开关参数
  $json = Pwc-ExtEval $js -DetachAfter:(-not $hadSession)
  if ($Raw) { return $json }
  $inner = Expand-PwcJsonString $json
  if (-not $inner) { return $json }
  try {
    $o = $inner | ConvertFrom-Json
    "gc($($o.sweep)): 组 $($o.groupsBefore) -> $($o.groupsClosed) 个回收, 关掉 $($o.tabsClosed) 个 tab, 剩余 $($o.groupsAfter) 个组$(if ($o.survivors) { ' [' + $o.survivors + ']' })"
  } catch { $inner }
}

function Pwc-Groups {
  <# 列出现存 Playwright tab 组（id / 颜色 / 标题 / tab）；grey = 死会话残留，可直接 Pwc-Gc #>
  $js = @'
async () => {
  const OWN = '__OWN__';
  const EXT = '__EXT__';
  const tabs = await chrome.tabs.query({});
  const byGroup = new Map();
  for (const t of tabs) { const a = byGroup.get(t.groupId) || []; a.push(t); byGroup.set(t.groupId, a); }
  const isPw = (g) => {
    const t = g.title || '';
    if (t === OWN || /^(Playwright|pwc-)/.test(t)) return true;
    return (byGroup.get(g.id) || []).some((x) => String(x.url || '').startsWith(EXT));
  };
  const groups = (await chrome.tabGroups.query({})).filter(isPw);
  const out = groups.map((g) => ({
    id: g.id, color: g.color, title: g.title, orphan: g.color === 'grey',
    tabs: (byGroup.get(g.id) || []).map((t) => (t.url || '').slice(0, 100))
  }));
  return JSON.stringify(out);
}
'@
  $js = $js.Replace('__OWN__', $script:PwcSession).Replace('__EXT__', ($script:PwcExtPage -replace 'manage\.html$', ''))
  $list = Pwc-TabList
  $hadSession = ($list -notmatch 'is not open') -and [bool]([regex]::IsMatch($list, '(?m)^-\s+\d+:'))
  $raw = Pwc-ExtEval $js -DetachAfter:(-not $hadSession)
  if (-not $raw -or $raw -eq '""') { return 'no Playwright tab groups' }
  $inner = Expand-PwcJsonString $raw
  if ($script:PwcJson) { return ($inner | ConvertFrom-Json | ConvertTo-Json -Depth 5 -Compress) }
  # 默认紧凑：一行一组 + tab 缩进。orphan=yes 就是灰组（死会话残留，Pwc-Gc 可清）
  try {
    $arr = @($inner | ConvertFrom-Json)
    if (-not $arr.Count) { return 'no Playwright tab groups' }
    $out = foreach ($g in $arr) {
      "id=$($g.id) color=$($g.color) title=$($g.title) orphan=$(if ($g.orphan) { 'yes' } else { 'no' }) tabs=$(@($g.tabs).Count)"
      foreach ($u in $g.tabs) { "  - $u" }
    }
    return ($out -join "`n")
  } catch { return $inner }
}

function Pwc-Reap {
  <# 杀掉别的会话（已结束）留下的 cdp Chrome 僵尸进程，只动 %LOCALAPPDATA%\pwc\sessions\ 下的 profile #>
  $root = (Join-Path $env:LOCALAPPDATA 'pwc\sessions').TrimEnd('\')
  $mine = $script:PwcProfile.TrimEnd('\')
  $killed = @()
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { -not ([string]$_.CommandLine).Contains('--type=') -and ([string]$_.CommandLine).Contains($root) -and -not ([string]$_.CommandLine).Contains($mine) } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop; $killed += $_.ProcessId } catch { } }
  if ($killed.Count) { "reaped cdp chrome: $($killed -join ',')" } else { 'no zombie cdp chrome' }
}

function Pwc-Done {
  <# ★ 收尾（extension 模式每条任务都必须跑）：扫灰组 → 关掉自己的 tab（组随之消失）→ 断开会话。
     不跑就会攒灰组；攒到删不过来就是这个函数没执行。 #>
  param([switch]$Quiet, [switch]$PurgeProfile, [switch]$Fast)
  $report = [ordered]@{ session = $script:PwcSession; mode = $script:PwcMode }
  # -Fast：跳过扫灰组（一次性 grab 用，省 4–5s）。正常 detach 不会产生灰组，异常退出留下的由下次 gc 收
  if ($script:PwcMode -eq 'extension' -and -not $Fast) {
    try { $report.gc = (Pwc-Gc -Sweep grey -Blank | Out-String).Trim() } catch { $report.gc = "skipped: $($_.Exception.Message)" }
  }
  # cdp：先把本会话 Chrome 的 PID 记下来（detach 前后进程可能已经退出，事后查不到）
  $cdpPids = @()
  if ($script:PwcMode -eq 'cdp') { $cdpPids = @(Pwc-SessionChrome) }

  $closed = 0
  if ($script:PwcMode -eq 'extension') {
    # 0.1.23+: `detach --close-tabs` 一次关掉本会话所有 page 再断开，
    # 比逐个 tab-close 干净（不会撞上 "No open tabs" 后惰性补 about:blank 的老坑）。
    $list = Pwc-TabList
    if ($list -notmatch 'is not open') { $closed = ([regex]::Matches($list, '(?m)^-\s+\d+:')).Count }
    $out = Pwc-RawCli @('--session', $script:PwcSession, 'detach', '--close-tabs')
    if ($out -match 'works only|Unknown|invalid|Error') {
      # 老版本 / 参数不认 → 回退逐个关（见到 "No open tabs" 必须 break）
      for ($i = 0; $i -lt 8; $i++) {
        $l = Pwc-TabList
        if ($l -match 'is not open') { break }
        if (-not ([regex]::IsMatch($l, '(?m)^-\s+\d+:'))) { break }
        $o = Pwc-RawCli @('--session', $script:PwcSession, 'tab-close', '0')
        if ($o -match 'No open tabs') { break }
      }
      Pwc-RawCli @('--session', $script:PwcSession, 'detach') | Out-Null
    }
  } else {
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
    Pwc-RawCli @('--session', $script:PwcSession, 'detach') | Out-Null
  }
  $report.tabsClosed = $closed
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
    "group color: $($script:PwcSessionColor)  (组标题 = 会话名)"
  } else {
    "cdp chrome : http://127.0.0.1:$($script:PwcPort)  pid=$(($(Pwc-SessionChrome)) -join ',')"
    "profile    : $($script:PwcProfile)"
  }
  "root       : $($script:PwcRoot)"
  "work dir   : $($script:PwcWork)"
  if ($Groups -and $script:PwcMode -eq 'extension') { '--- groups ---'; Pwc-Groups }
}

function ConvertFrom-PwcValue {
  <# CLI 的 --raw 结果是 JSON 字面量：字符串会带引号和 \n 转义。这里解码成真实文本 #>
  param([string]$Text)
  $t = ([string]$Text).Trim()
  if ($t.Length -ge 2 -and $t.StartsWith('"') -and $t.EndsWith('"')) {
    try { return [string]($t | ConvertFrom-Json) } catch { return ($t -replace '^"|"$', '') }
  }
  return $t
}

function Pwc-Start {
  <# 冷启动一步到位：确保会话 →（可选）导航到自己的 tab → 回一行现场摘要。
     返回 "<title> | <url> | session=<name> <mode> [组色]"；后续直接用 Pwc-Eval / Pwc-Snap / Pwc-Click。 #>
  param([string]$Url, [switch]$Quiet)
  Pwc-Revive
  $where = if ($Url) { Pwc-Go $Url } else { Pwc-Eval '()=>document.title+" | "+location.href' }
  $where = ConvertFrom-PwcValue $where
  $line = "$where | session=$($script:PwcSession) $($script:PwcMode)$(if ($script:PwcMode -eq 'extension') { ' [' + $script:PwcSessionColor + ']' })"
  $others = @(Get-PwcOtherSessions)
  if (-not $Quiet -and $others.Count) {
    "note: 另有 $($others.Count) 个活跃 pwc 会话 -> $($others -join ', ')；并行时用 -Mode cdp 或换 -Session"
  }
  return $line
}

function Get-PwcOtherSessions {
  <# 本机其他活着的 pwc 会话（state 文件里的 pid 仍在） #>
  if (-not (Test-Path $script:PwcStateDir)) { return @() }
  $mine = $PID
  Get-ChildItem $script:PwcStateDir -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object {
    try { $s = Get-Content $_.FullName -Raw | ConvertFrom-Json } catch { return }
    if ($s.session -eq $script:PwcSession) { return }
    if ($s.pid -and $s.pid -ne $mine -and (Get-Process -Id $s.pid -ErrorAction SilentlyContinue)) { $s.session }
  }
}

function Pwc-Who {
  <# 本机所有 pwc 会话状态：谁在跑、在哪个页面、多久前更新的。冷启动先看这个 #>
  if (-not (Test-Path $script:PwcStateDir)) { return "no sessions under $($script:PwcStateDir)" }
  $rows = Get-ChildItem $script:PwcStateDir -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object {
    try { $s = Get-Content $_.FullName -Raw | ConvertFrom-Json } catch { return }
    $alive = [bool]($s.pid -and (Get-Process -Id $s.pid -ErrorAction SilentlyContinue))
    $age = -1
    if ($s.updated) { try { $age = [int]((Get-Date) - [datetime]$s.updated).TotalMinutes } catch { } }
    $tgt = Join-Path $script:PwcStateDir ($s.session + '.target')
    [pscustomobject]@{
      session = $s.session; mode = $s.mode; alive = $alive; ageMin = $age
      target  = $(if (Test-Path $tgt) { (Get-Content $tgt -Raw).Trim() } else { '' })
      updated = $s.updated; me = ($s.session -eq $script:PwcSession)
    }
  }
  if (-not $rows) { return "no sessions under $($script:PwcStateDir)" }
  if ($script:PwcJson) { return (@($rows) | ConvertTo-Json -Compress -Depth 4) }
  $out = foreach ($r in ($rows | Sort-Object ageMin | Sort-Object me -Descending)) {
    "session=$($r.session)$(if ($r.me) { ' (me)' }) mode=$($r.mode) lastCmd=$($r.ageMin)m-ago target=$($r.target)"
  }
  return ($out -join "`n")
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
  Pwc-Prune | Out-Null
  Pwc-Cli @('--session', $script:PwcSession, 'snapshot') -Quiet | Out-Null
  $f = (Get-ChildItem (Join-Path $script:PwcWork 'page-*.yml') |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
  if ($Grep) {
    $f
    $hits = @(Select-String -Path $f -Pattern $Grep -Context 1, 1)
    if (-not $hits.Count) { return "(no match for '$Grep')" }
    $hits | ForEach-Object {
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
  Pwc-Eval ('()=>[...document.links].filter(a=>a.pathname.startsWith(`' + $Prefix + '`)).map(a=>a.href+`\t`+a.textContent.trim()).filter((v,i,s)=>s.indexOf(v)===i).join(`\n`)')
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
  Pwc-Prune | Out-Null
  if (-not $OutFile) { $OutFile = Join-Path $script:PwcWork ("shot-$($script:PwcSession).png") }
  Pwc-Cli @('--session', $script:PwcSession, 'screenshot', $OutFile) -Quiet | Out-Null
  $OutFile
}

function Pwc-Find {
  <# 大页面只搜不打全量快照：回匹配行（像 grep -C），-Max 截断 #>
  param([Parameter(Mandatory)][string]$Text, [switch]$Regex, [int]$Max = 60)
  $a = @('--session', $script:PwcSession, 'find', $Text)
  if ($Regex) { $a += '--regex' }
  $o = [string](Pwc-Cli $a)
  $lines = $o -split "`r?`n"
  if ($lines.Count -gt $Max) { ($lines[0..($Max - 1)] -join "`n") + "`n…[+$($lines.Count - $Max) lines, use -Max]" }
  else { $o }
}

function Pwc-WaitFor {
  <# 等到页面真的可用：一次 eval 里轮询，不产生多次往返。
     -Selector '#list' 走 querySelector；-Js 'document.readyState==="complete"' 走表达式。 #>
  param([string]$Selector, [string]$Js, [int]$TimeoutMs = 10000)
  if (-not $Selector -and -not $Js) { return $true }
  $condJs = if ($Selector) {
    '()=>!!document.querySelector(' + ($Selector | ConvertTo-Json -Compress) + ')'
  } else {
    '()=>{ try { return !!(' + $Js + ') } catch(e) { return false } }'
  }
  $script:__pwcWait = "async () => { const cond = $condJs; const limit = $TimeoutMs; const t0 = Date.now(); while (Date.now() - t0 < limit) { try { if (await cond()) return 'ready'; } catch (e) {} await new Promise(r => setTimeout(r, 250)); } return 'timeout'; }"
  $r = ConvertFrom-PwcValue (Pwc-Eval $script:__pwcWait)
  if ($r -ne 'ready') { throw "waitFor timed out after ${TimeoutMs}ms ($(if ($Selector) { "selector=$Selector" } else { "js=$Js" }))" }
  return $true
}

function Pwc-XhrHook {
  <# 装 fetch/XHR 记录器：走 run-code + context.addInitScript，所以每次导航都会自动注入（reload 之后依然有效），
     只记 JSON/text 响应。业务页 window 上留 __pwcXhr 供 Pwc-XhrResult 读取。 #>
  $hookJs = @'
() => {
  if (window.__pwcXhrHooked) return;
  window.__pwcXhrHooked = true;
  window.__pwcXhr = [];
  const push = (url, body, ct) => {
    if (!ct || !/json|text\/plain|javascript/i.test(ct)) return;
    try { window.__pwcXhr.push({ url: String(url), ct: String(ct), body: String(body).slice(0, 200000) }); } catch (e) {}
  };
  try {
    const of = window.fetch;
    window.fetch = async function (...a) {
      const r = await of.apply(this, a);
      try { push(r.url, await r.clone().text(), r.headers.get('content-type') || ''); } catch (e) {}
      return r;
    };
  } catch (e) {}
  try {
    const os = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.send = function (...a) {
      this.addEventListener('load', () => { try { push(this.responseURL, this.responseText, this.getResponseHeader('content-type') || ''); } catch (e) {} });
      return os.apply(this, a);
    };
  } catch (e) {}
}
'@
  $code = "async (page) => { await page.context().addInitScript($hookJs); return 'installed'; }"
  Pwc-Cli @('--session', $script:PwcSession, 'run-code', $code) -Quiet | Out-Null
  return 'installed'
}

function Pwc-XhrResult {
  <# 取 hook 记录里匹配 pattern 的响应体：默认只回最后一条（多数需求）、body 截 30000 字符，
     这样整体是可解析的 JSON；要看多条用 -Take。 #>
  param([string]$Pattern = '', [int]$Take = 1, [int]$Max = 60000)
  $patJson = $Pattern | ConvertTo-Json -Compress
  $js = "() => { const pat = new RegExp($patJson, 'i'); const a = (window.__pwcXhr || []).filter(x => pat.test(x.url)); return JSON.stringify(a.slice(-$Take)); }"
  $raw = ConvertFrom-PwcValue (Pwc-Eval $js)
  if ($raw.Length -gt $Max) { $raw = $raw.Substring(0, $Max) + "`n…[truncated at $Max; 调小 -XhrTake 或加更精确的 -Xhr pattern]" }
  return $raw
}

function Pwc-Grab {
  <# 一次性取页面内容：起会话 → 导航 →（可选）等条件/抓接口 → 取值 → 收尾。一条命令完事，不留 tab 不留组。
        pwc grab https://x -Text
        pwc grab https://x -Expr "()=>document.querySelectorAll('p').length"
        pwc grab https://x -WaitFor '#list' -Text        # SPA：先等元素出现再取
        pwc grab https://x -Xhr 'api/v1/list'            # 抓接口 JSON（返回 [{url,ct,body}]）
     -Keep 不自动收尾，留着继续 Pwc-Click / Pwc-Fill 多步操作（等于 Pwc-Start）。 #>
  param(
    [Parameter(Mandatory, Position = 0)][string]$Url,
    [string]$Js,
    [switch]$Text,
    [switch]$Html,
    [switch]$Links,
    [string]$Xhr,
    [int]$XhrTake = 1,
    [string]$WaitFor,
    [string]$WaitForJs,
    [int]$WaitMs = 10000,
    [string]$Shot,
    [int]$Max = 20000,
    [switch]$Keep
  )
  $script:PwcInGrab = $true
  try {
    Pwc-Revive
    # XHR 记录器用 addInitScript 装：必须先装再导航，否则页面启动时的接口抓不到
    if ($Xhr) { Pwc-XhrHook | Out-Null }
    Pwc-Go $Url | Out-Null
    if ($Xhr) {
      # init script 只对之后的导航生效，当前页重载一次让它接管（这一步的请求也会进记录）
      Pwc-RawCli @('--session', $script:PwcSession, 'reload') | Out-Null
    }
    if ($WaitFor -or $WaitForJs) { Pwc-WaitFor -Selector $WaitFor -Js $WaitForJs -TimeoutMs $WaitMs | Out-Null }
    $out =
      if ($Xhr) { Pwc-XhrResult -Pattern $Xhr -Take $XhrTake -Max $Max }
      elseif ($Js) { Pwc-Eval $Js }
      elseif ($Text) { Pwc-Eval '()=>document.body.innerText' }
      elseif ($Html) { Pwc-Eval '()=>document.documentElement.outerHTML' }
      elseif ($Links) { Pwc-Links }
      else { Pwc-Eval '()=>document.title+" | "+location.href' }
    $value = ConvertFrom-PwcValue $out
    if ($Shot) { $value = $value + "`n" + (Pwc-Shot $Shot) }
    if ($value.Length -gt $Max) { $value = $value.Substring(0, $Max) + "`n…[truncated at $Max chars, raise with -Max]" }
    if (-not $Keep) { try { Pwc-Done -Quiet -Fast | Out-Null } catch { } }
    return $value
  } finally { $script:PwcInGrab = $false }
}

# ─── 脚本模式：pwc <verb> [位置参数] [-Flag]  （不 dot-source，每次独立进程；最省事的入口）──
#   pwc grab https://x -Text          一次性取正文并自动收尾
#   pwc start https://x               建长会话，后续用 eval/click/fill/snap
#   pwc -Session job2 grab ...        并行第二个任务（会话名不同，互不抢 tab）
$dotSourced = $MyInvocation.InvocationName -eq '.'
if (-not $dotSourced -and $Verb) {
  # keep 有两种用法：grab -Keep（开关）/ prune -Keep 5（数值），靠「后面跟不跟值」区分
  $optNames = @('expr', 'shot', 'max', 'grep', 'url', 'xhr', 'waitfor', 'waitforjs', 'waitms', 'keep', 'xhrtake', 'engine', 'top', 'page')
  $flags = @{}; $pos = @(); $i = 0
  $argv = @($VerbArgs | Where-Object { $null -ne $_ })
  while ($i -lt $argv.Count) {
    $a = [string]$argv[$i]
    if ($a -match '^-([A-Za-z][A-Za-z0-9]*)$') {
      $n = $Matches[1].ToLower()
      if (($optNames -contains $n) -and ($i + 1) -lt $argv.Count -and -not ([string]$argv[$i + 1]).StartsWith('-')) {
        $flags[$n] = [string]$argv[$i + 1]; $i += 2; continue
      }
      $flags[$n] = $true; $i++; continue
    }
    $pos += $a; $i++
  }
  $v = $Verb
  $rest = @($pos)
  $sw = [Diagnostics.Stopwatch]::StartNew()
  # 只读命令不抢会话锁，其余串行化，避免两条命令把同一 daemon 弄卡
  $needLock = @('status', 'who', 'doctor', 'prune') -notcontains $v
  try {
    if ($needLock) { Enter-PwcLock }
    $result = switch ($v) {
      'grab' {
        $p = @{ Url = $(if ($rest.Count) { $rest[0] } elseif ($flags['url'] -is [string]) { $flags['url'] } else { throw 'grab needs a url' }) }
        if ($flags['expr'] -is [string]) { $p.Js = $flags['expr'] }
        if ($flags['text']) { $p.Text = $true }
        if ($flags['html']) { $p.Html = $true }
        if ($flags['links']) { $p.Links = $true }
        if ($flags['xhr'] -is [string]) { $p.Xhr = $flags['xhr'] }
        if ($flags['xhrtake'] -is [string]) { $p.XhrTake = [int]$flags['xhrtake'] }
        if ($flags['waitfor'] -is [string]) { $p.WaitFor = $flags['waitfor'] }
        if ($flags['waitforjs'] -is [string]) { $p.WaitForJs = $flags['waitforjs'] }
        if ($flags['waitms'] -is [string]) { $p.WaitMs = [int]$flags['waitms'] }
        if ($flags['shot'] -is [string]) { $p.Shot = $flags['shot'] }
        elseif ($flags['shot']) { $p.Shot = Join-Path $script:PwcWork ('shot-' + $script:PwcSession + '.png') }
        if ($flags['keep']) { $p.Keep = $true }
        if ($flags['max'] -is [string]) { $p.Max = [int]$flags['max'] }
        Pwc-Grab @p
      }
      'doctor'  { Pwc-Doctor }
      'prune'   { "pruned $((Pwc-Prune $(if ($flags['keep'] -is [string]) { [int]$flags['keep'] } else { 0 }))) artifact(s)" }      'start'   { if ($rest.Count) { Pwc-Start $rest[0] } else { Pwc-Start } }
      'ensure'  { Pwc-Ensure }
      'status'  { Pwc-Status }
      'who'     { Pwc-Who }
      'done'    { Pwc-Done }
      'go'      { Pwc-Go $rest[0] }
      'newtab'  { Pwc-NewTab $rest[0] }
      'eval'    { if (-not $rest.Count) { throw 'eval needs a js expression, e.g. pwc.ps1 eval "()=>document.title"' } ; Pwc-Eval ($rest -join ' ') }
      'find'    { Pwc-Find -Text ($rest -join ' ') -Regex:($flags['regex'] -or $flags['r']) }
      'snap'    { Pwc-Snap -Grep $flags['grep'] }
      'text'    { Pwc-Text }
      'links'   { Pwc-Links $rest[0] }
      'shot'    { Pwc-Shot $rest[0] }
      'click'   { Pwc-Click $rest[0] }
      'press'   { Pwc-Press $rest[0] }
      'fill'    { Pwc-Fill $rest[0] ($rest | Select-Object -Skip 1) }
      'tabs'    { Pwc-Tabs }
      'groups'  { Pwc-Groups }
      'gc'      { if ($flags['all']) { Pwc-Gc -Sweep all } else { Pwc-Gc } }
      'reap'    { Pwc-Reap }
      'search'  {
        $pwsPath = Join-Path $PSScriptRoot 'pws.ps1'
        if (Test-Path -LiteralPath $pwsPath) { . $pwsPath }
        if (-not $rest.Count) { throw 'search needs a query, e.g. pwc.ps1 search "query" -Engine bing' }
        $en = if ($flags['engine'] -is [string]) { $flags['engine'] } else { 'bing' }
        $tp = if ($flags['top'] -is [string]) { [int]$flags['top'] } else { 10 }
        $pg = if ($flags['page'] -is [string]) { [int]$flags['page'] } else { 1 }
        $rs = @(Pws-Search -Query @($rest) -Engine $en -Top $tp -Page $pg -Rank:([bool]$flags['rank']))
        if ($script:PwcJson) { ConvertTo-Json -InputObject @($rs) -Depth 12 -Compress } else { Format-PwsResults -Results $rs }
      }
      'read'    {
        $pwsPath = Join-Path $PSScriptRoot 'pws.ps1'
        if (Test-Path -LiteralPath $pwsPath) { . $pwsPath }
        $urls = @($rest)
        if (-not $urls.Count -and $flags['url'] -is [string]) { $urls = @($flags['url']) }
        if (-not $urls.Count) { throw 'read needs at least one url' }
        $mx = if ($flags['max'] -is [string]) { [int]$flags['max'] } else { 60000 }
        $docs = @(Pws-Read -Url $urls -Max $mx)
        if ($script:PwcJson) { ConvertTo-Json -InputObject @($docs) -Depth 12 -Compress }
        else { $docs | ForEach-Object { "## $($_.requestedUrl) -> $($_.finalUrl)`n$($_.title) · $($_.published) · $($_.chars) chars`n$($_.text)" } }
      }
      'selftest' {
        $pwsPath = Join-Path $PSScriptRoot 'pws.ps1'
        if (Test-Path -LiteralPath $pwsPath) { . $pwsPath }
        $rs = @(Pws-SelfTest)
        try { Pwc-Done -Quiet -Fast | Out-Null } catch { }
        if ($script:PwcJson) { ConvertTo-Json -InputObject @($rs) -Depth 6 -Compress }
        else { $rs | ForEach-Object { "$($_.engine) status=$($_.status) rows=$($_.rows) blocked=$($_.blocked) ok=$($_.ok) $($_.error)" } }
      }
      default   {
        'verbs: grab start ensure status who doctor done go newtab eval find snap text links shot click press fill tabs groups gc reap prune search read selftest' + "`n" +
        'grab flags: -Text -Html -Links -Expr <js> -Xhr <pattern> -WaitFor <selector> -WaitForJs <expr> -WaitMs <ms> -Max <n> -Shot [path] -Keep' + "`n" +
        'search flags: -Engine bing|baidu -Top <n> -Page <n> -Rank' + "`n" +
        'read flags: -Max <n>'
      }
    }
    $text = if ($result -is [array]) { ($result | ForEach-Object { [string]$_ }) -join "`n" } else { [string]$result }
    $sw.Stop()
    if ($script:PwcJson) {
      # 值本身是 JSON 对象/数组就原样嵌进去，别让 agent 再解一层转义
      $payload = [ordered]@{ ok = $true; verb = $v; elapsedMs = [int]$sw.Elapsed.TotalMilliseconds }
      $trimmed = $text.Trim()
      if ($trimmed.Length -gt 1 -and ($trimmed[0] -eq '{' -or $trimmed[0] -eq '[')) {
        try {
          $parsed = ($trimmed | ConvertFrom-Json)
          # ConvertFrom-Json 会把单元素数组枚举成标量；数组形态要保下来
          if ($trimmed[0] -eq '[' -and $parsed -isnot [array]) { $parsed = @($parsed) }
          $payload.value = $parsed
        } catch { $payload.value = $text }
      } else { $payload.value = $text }
      $payload | ConvertTo-Json -Compress -Depth 12
    } else { $text }
    exit 0
  } catch {
    $m = $_.Exception.Message
    if ($script:PwcJson) { @{ ok = $false; verb = $v; error = $m } | ConvertTo-Json -Compress } else { "ERROR: $m" }
    exit 1
  } finally {
    Exit-PwcLock
  }
}
