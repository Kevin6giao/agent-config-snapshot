#Requires -Version 5.1
<#
  fact —— 项目 fact/ 的唯一入口，全局可用（~/.agents/memory/bin 已在 PATH）。

    fact                       = brief（从当前目录向上找含 fact/ 的项目根；默认截断到可读规模）
    fact brief -All            不截断
    fact list                  全表，一行一条
    fact grep <正则>           只命中相关的，打印命中字段的上下文
    fact show <name|slug>      打印单条原文（detail / evidence 全文）
    fact promote <name|slug>   把 pending 草稿按 add skill 的字段映射拼成一条 am add 命令
    fact check                 校验（结构错 ERR / 内容缺 WARN）；ERR 时 exit 1
    fact index                 重建 INDEX.md（派生文件，不手写）
    fact new <slug>            建 fact/pending-<slug>.md 空壳并打印该填什么
    fact init [DIR]            给项目建 fact/ + _spec.json + _TEMPLATE.md + AGENTS.md FACT 块（幂等）
    fact -Project DIR <verb>   指别的项目

  规则源：<项目>/fact/_spec.json，缺则回落 template/fact/_spec.json。
  LLM 不需要读本文件：new 打印填法，check 打印错在哪，grep 打印命中上下文。
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Verb = 'brief',
    [Parameter(Position = 1)][string]$Arg = '',
    [string]$Project = '',
    [int]$Limit = 0,
    [switch]$Json,
    [int]$Days = 0,
    [int]$K = 0,
    [switch]$All
)

$ErrorActionPreference = 'Stop'
$BIN = $PSScriptRoot
$TPL = Join-Path (Split-Path $BIN -Parent) 'template'
$TPL_FACT = Join-Path $TPL 'fact'
$TPL_SPEC = Join-Path $TPL_FACT '_spec.json'
$TPL_BLOCK = Join-Path $TPL 'AGENTS.fact.md'
$UTF8 = New-Object System.Text.UTF8Encoding($false)
$SKIP = @('README.md', 'INDEX.md', 'STATUS.md')
$LIMIT_PENDING = 20
$LIMIT_FACTS = 25

function Fail([string]$Msg) { Write-Output ('ERR ' + $Msg); exit 1 }

function Trunc([string]$s, [int]$n) {
    if (-not $s) { return '' }
    $s = ($s -replace '\s+', ' ').Trim()
    if ($s.Length -le $n) { return $s }
    return $s.Substring(0, $n) + '…'
}

function Around([string]$s, [string]$pat, [int]$n) {
    if (-not $s) { return '' }
    $m = [regex]::Match($s, $pat)
    if (-not $m.Success) { return (Trunc $s $n) }
    $start = [Math]::Max(0, $m.Index - [int]($n / 2))
    $len = [Math]::Min($n, $s.Length - $start)
    return '…' + ($s.Substring($start, $len) -replace '\s+', ' ') + '…'
}

function Find-Project([string]$Start) {
    $d = if ($Start) { (Resolve-Path $Start).Path } else { (Get-Location).Path }
    while ($d) {
        if (Test-Path (Join-Path $d 'fact') -PathType Container) { return $d }
        $up = Split-Path $d -Parent
        if (-not $up -or $up -eq $d) { return $null }
        $d = $up
    }
    return $null
}

# ---------------------------------------------------------------- help（不需要项目）
if (@('help', '-h', '--help', 'usage', '?') -contains $Verb.ToLower()) {
    @(
        'fact —— 项目 fact/ 的入口（规则源 <project>/fact/_spec.json）'
        ''
        '  fact                      brief：结论一句话 + 待审队列（截断到可读规模；-All 全量）'
        '  fact list                 全表，一行一条'
        '  fact grep <正则>          只打命中条目，命中处带上下文'
        '  fact show <name|slug>     单条原文（detail / evidence 全文；evidence 为外置文件时展开前 40 行）'
        '  fact evidence <file>      把原始输出复制进 fact/evidence/ 并打印可写进 evidence 字段的串（含 sha256）'
        '  fact promote <name|slug>  pending → 打印查重命令 + 拼好的 am add 一行（手动兜底）'
        '  fact review              调用 am review --project 本仓库：自动晋升 observed+四字段齐全的 pending'
        '  fact status [new]        会话态 STATUS.md：打印 / 建空壳（覆盖写，brief 顶部展示）'
        '  fact check                校验；ERR 时 exit 1'
        '  fact index                重建 INDEX.md'
        '  fact new <slug>           建 pending 空壳 + 打印该填什么'
        '  fact init [DIR]           给项目铺 fact/ + 规范 + AGENTS.md FACT 块（幂等）'
        '  fact -Project DIR <verb>  指别的项目'
        ''
        '冷启动：进项目先跑 fact；命中坑再 fact grep <关键词>；看懂一条用 fact show <name>。'
    ) | Write-Output
    exit 0
}

# ---------------------------------------------------------------- 定位项目
if ($Project) {
    $Project = $Project.TrimEnd('\', '"')
    if (-not (Test-Path $Project)) { Fail "项目路径不存在：$Project" }
    $proj = (Resolve-Path $Project).Path
    # 传进来的是 fact/ 本身时退到项目根；传项目根不动
    if ((Split-Path $proj -Leaf) -eq 'fact') { $proj = Split-Path $proj -Parent }
}
elseif ($Verb.ToLower() -eq 'init') {
    $proj = if ($Arg) { (Resolve-Path $Arg).Path } else { (Get-Location).Path }
}
else {
    $proj = Find-Project
    if (-not $proj) { Fail '当前目录向上没找到 fact/；先跑 fact init，或用 -Project 指项目根' }
}

$fact = Join-Path $proj 'fact'

# Register this project so `am review` (session start + scheduled task) can auto-promote its pending drafts.
$PROJECTS_FILE = Join-Path (Join-Path (Split-Path $BIN -Parent) 'state') 'projects.txt'
function Register-Project([string]$p) {
    try {
        $dir = Split-Path $PROJECTS_FILE -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $norm = $p.TrimEnd('\')
        $cur = @()
        if (Test-Path $PROJECTS_FILE) { $cur = @([IO.File]::ReadAllLines($PROJECTS_FILE, [Text.Encoding]::UTF8) | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        if ($cur -notcontains $norm) {
            [IO.File]::WriteAllText($PROJECTS_FILE, ((@($cur) + $norm) -join "`n") + "`n", (New-Object System.Text.UTF8Encoding($false)))
        }
    }
    catch { }
}
Register-Project $proj

# ---------------------------------------------------------------- 读规范
$specPath = Join-Path $fact '_spec.json'
if (-not (Test-Path $specPath)) { $specPath = $TPL_SPEC }
if (-not (Test-Path $specPath)) { Fail "_spec.json 缺失（项目与全局模板都没有）：$TPL_SPEC" }
$spec = [IO.File]::ReadAllText($specPath, [Text.Encoding]::UTF8) | ConvertFrom-Json

$STATUS_FILE = 'STATUS.md'
if ($spec.status -and $spec.status.file) { $STATUS_FILE = [string]$spec.status.file }
$STALE_DAYS = 3
if ($spec.status -and $spec.status.stale_days) { $STALE_DAYS = [int]$spec.status.stale_days }
$USAGE_FILE = 'usage.json'
if ($spec.usage_file) { $USAGE_FILE = [string]$spec.usage_file }
$STATUS_PATH = Join-Path $fact $STATUS_FILE
$USAGE_PATH = Join-Path $fact $USAGE_FILE

function Read-Fact([string]$Path) {
    $o = [pscustomobject]@{
        Name = (Split-Path $Path -Leaf); Path = $Path; Prefix = ''; Kind = ''
        F = @{}; Problems = @(); Age = 0; MTime = (Get-Item $Path).LastWriteTime; Hits = 0
    }
    # 天数用 CreationTime：改内容不重置排队时长
    $o.Age = [int](((Get-Date) - (Get-Item $Path).CreationTime).TotalDays)

    if ($o.Name -cnotmatch $spec.file_name) { $o.Problems += "文件名不合规（$($spec.file_name)）" }
    if ($o.Name -match '^(pending|x|q|v)-') {
        $o.Prefix = $matches[1]
        $o.Kind = switch ($o.Prefix) { 'pending' { 'PENDING' } 'x' { 'x-封路' } 'q' { 'q-存疑' } 'v' { 'v-可行' } }
    }
    else {
        $o.Kind = '?'
        if ($o.Problems.Count -eq 0) { $o.Problems += '文件名必须以 pending- / x- / q- / v- 开头' }
    }

    $lines = ([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)) -split "`r?`n"
    if ($lines.Length -eq 0 -or $lines[0].Trim() -ne '---') {
        $o.Problems += 'frontmatter 缺失：首行必须是 ---'
        return $o
    }
    $end = -1
    for ($i = 1; $i -lt $lines.Length; $i++) { if ($lines[$i].Trim() -eq '---') { $end = $i; break } }
    if ($end -lt 0) { $o.Problems += 'frontmatter 未闭合：缺少第二个 ---'; return $o }

    for ($i = 1; $i -lt $end; $i++) {
        $l = $lines[$i]
        if ($l.Trim() -eq '') { continue }
        if ($l -notmatch '^([A-Za-z_][A-Za-z0-9_-]*):[ ]?(.*)$') {
            $o.Problems += ('第 ' + ($i + 1) + ' 行无法解析：' + (Trunc $l 80))
            continue
        }
        $k = $matches[1]; $v = $matches[2].Trim()
        if ($o.F.ContainsKey($k)) { $o.Problems += "重复字段：$k" }
        $o.F[$k] = $v
        if ($spec.value_forbidden_prefix -and $v.StartsWith($spec.value_forbidden_prefix)) { $o.Problems += "$k " + $spec.value_forbidden_hint }
        if ($spec.value_forbidden_pattern -and $v -match [regex]::Escape($spec.value_forbidden_pattern)) { $o.Problems += "$k " + $spec.value_forbidden_hint }
    }
    foreach ($k in $spec.fields) { if (-not $o.F.ContainsKey($k)) { $o.Problems += "缺字段：$k" } }
    foreach ($k in @($o.F.Keys)) { if ($spec.fields -notcontains $k) { $o.Problems += "多余字段：$k（只允许 $($spec.fields -join ' / ')）" } }
    return $o
}

function Get-Facts {
    if (-not (Test-Path $fact)) { return @() }
    $all = @(Get-ChildItem $fact -Filter *.md -File | Where-Object { $_.Name -notmatch '^_' -and $SKIP -notcontains $_.Name -and $_.Name -ne $STATUS_FILE })
    $out = @()
    foreach ($f in $all) { $out += Read-Fact $f.FullName }
    # 命中计数（show / grep 累加），用来给 brief 排序
    $u = Load-Usage
    foreach ($o in $out) { if ($u.ContainsKey($o.Name) -and $u[$o.Name].hits) { $o.Hits = [int]$u[$o.Name].hits } }
    return @($out)
}

function Load-Usage {
    if (-not (Test-Path $USAGE_PATH)) { return @{} }
    $h = @{}
    try {
        $j = [IO.File]::ReadAllText($USAGE_PATH, [Text.Encoding]::UTF8) | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) {
            $o = $p.Value
            if ($o -is [pscustomobject]) {
                foreach ($q in $o.PSObject.Properties) {
                    if ($q.Value -is [datetime]) { $q.Value = $q.Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
                }
            }
            $h[$p.Name] = $o
        }
    }
    catch { return @{} }
    return $h
}

function Save-Usage($u) {
    # 只留当前还存在的条目，删掉的条目自动退出计数
    $names = @(Get-ChildItem $fact -Filter *.md -File | ForEach-Object { $_.Name })
    $clean = [ordered]@{}
    foreach ($k in @($u.Keys | Sort-Object)) {
        if ($names -contains $k) { $clean[$k] = $u[$k] }
    }
    $json = $clean | ConvertTo-Json -Depth 5
    if (-not $json) { $json = '{}' }
    [IO.File]::WriteAllText($USAGE_PATH, $json + "`r`n", $UTF8)
}

function Add-Hit([string]$Name) {
    $u = Load-Usage
    $hits = 0; $used = 0; $usedLast = ''
    if ($u.ContainsKey($Name)) {
        $cur = $u[$Name]
        if ($cur.hits) { $hits = [int]$cur.hits }
        $pu = $cur.PSObject.Properties['used']; if ($pu -and $pu.Value) { $used = [int]$pu.Value }
        $pl = $cur.PSObject.Properties['usedLast']; if ($pl -and $pl.Value) { $usedLast = [string]$pl.Value }
    }
    $u[$Name] = [pscustomobject]@{ hits = ($hits + 1); last = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); used = $used; usedLast = $usedLast }
    Save-Usage $u
}

# ---------------------------------------------------------------- STATUS（会话态）
function Get-Status {
    if (-not (Test-Path $STATUS_PATH)) { return $null }
    $lines = ([IO.File]::ReadAllText($STATUS_PATH, [Text.Encoding]::UTF8)) -split "`r?`n"
    $f = @{}; $prob = @()
    if ($lines.Length -eq 0 -or $lines[0].Trim() -ne '---') {
        return [pscustomobject]@{ Path = $STATUS_PATH; F = $f; Problems = @('缺 frontmatter：首行必须是 ---'); Age = 0 }
    }
    $end = -1
    for ($i = 1; $i -lt $lines.Length; $i++) { if ($lines[$i].Trim() -eq '---') { $end = $i; break } }
    if ($end -lt 0) { return [pscustomobject]@{ Path = $STATUS_PATH; F = $f; Problems = @('frontmatter 未闭合'); Age = 0 } }
    for ($i = 1; $i -lt $end; $i++) {
        $l = $lines[$i]
        if ($l.Trim() -eq '') { continue }
        if ($l -match '^([A-Za-z_][A-Za-z0-9_-]*):[ ]?(.*)$') { $f[$matches[1]] = $matches[2].Trim() }
        else { $prob += ('第 ' + ($i + 1) + ' 行无法解析：' + (Trunc $l 60)) }
    }
    $age = 0
    if ($f['updated']) {
        try {
            $t = [datetime]::ParseExact($f['updated'], 'yyyy-MM-dd HH:mm', $null)
            $age = [int]((Get-Date) - $t).TotalDays
        }
        catch { $prob += 'updated 不是 yyyy-MM-dd HH:mm' }
    }
    else { $prob += '缺 updated' }
    return [pscustomobject]@{ Path = $STATUS_PATH; F = $f; Problems = $prob; Age = $age }
}

function Show-Status {
    $s = Get-Status
    if (-not $s) {
        Write-Output ('无 STATUS：' + $STATUS_PATH)
        Write-Output '建一份：fact status new（覆盖写，不追加；brief 顶部会显示 doing / next）'
        return
    }
    Write-Output ('# ' + $s.Path + '  （' + $s.Age + ' 天前更新）')
    foreach ($k in @('updated', 'doing', 'next', 'blocked')) {
        if ($s.F[$k]) { Write-Output ('  ' + $k.PadRight(8) + $s.F[$k]) }
    }
    foreach ($p in $s.Problems) { Write-Output ('  ! ' + $p) }
    if ($s.Age -ge $STALE_DAYS) { Write-Output ('  ! 已 ' + $s.Age + ' 天没更新：仍在做就覆盖写它，做完了就更新 next') }
}

function New-Status {
    if (Test-Path $STATUS_PATH) { Write-Output ('已存在：' + $STATUS_PATH + '（直接整文件覆盖写）'); return }
    $body = @(
        '---'
        ('updated: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm'))
        'doing: 〔待填〕这条路现在做到哪一步'
        'next: 〔待填〕下一步具体做什么'
        'blocked: 无'
        '---'
    ) -join "`r`n"
    [IO.File]::WriteAllText($STATUS_PATH, $body + "`r`n", $UTF8)
    Write-Output ('new → ' + $STATUS_PATH)
    Write-Output '这是会话态：每次整文件覆盖写，不追加、不建历史；长期结论仍写 fact/pending-*.md。'
    Write-Output '填 doing / next / blocked（值里不要出现「冒号+空格」），updated 改成当前时间。'
}

function Write-Index {
    $items = @(Get-Facts | Sort-Object @{ Expression = { if ($_.Prefix -eq 'pending') { 0 } else { 1 } } }, @{ Expression = { $_.Age }; Descending = $true }, @{ Expression = { $_.Name } })
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# fact/ 索引')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('> 由 `fact index` 从 frontmatter 生成，不要手写。生成时间 ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + ' · ' + $items.Count + ' 条')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| 前缀 | 天数 | confidence | 文件 | 一句话 |')
    [void]$sb.AppendLine('|---|---:|---|---|---|')
    foreach ($o in $items) {
        $sum = $o.F['summary']; if (-not $sum) { $sum = '（空）' }
        [void]$sb.AppendLine('| ' + $o.Kind + ' | ' + $o.Age + ' | ' + $o.F['confidence'] + ' | [' + $o.Name + '](' + $o.Name + ') | ' + (Trunc $sum 200) + ' |')
    }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('前缀语义与校验规则：`_spec.json`。')
    $p = Join-Path $fact 'INDEX.md'
    [IO.File]::WriteAllText($p, $sb.ToString(), $UTF8)
    Write-Output ('index → ' + $p + '  (' + $items.Count + ' 条)')
}

function Show-Init {
    if (-not (Test-Path $fact)) {
        New-Item -ItemType Directory -Path $fact | Out-Null
        Write-Output ('fact/  created ' + $fact)
    }
    else { Write-Output ('fact/  kept    ' + $fact) }

    foreach ($n in @('_spec.json', '_TEMPLATE.md', 'README.md')) {
        $src = Join-Path $TPL_FACT $n; $dst = Join-Path $fact $n
        if (-not (Test-Path $src)) { Write-Output ('  NO TEMPLATE ' + $src); continue }
        if (Test-Path $dst) { Write-Output ('  kept    ' + $n); continue }
        Copy-Item $src $dst -Force
        Write-Output ('  + ' + $n)
    }

    $agentsPath = Join-Path $proj 'AGENTS.md'
    $block = if (Test-Path $TPL_BLOCK) { [IO.File]::ReadAllText($TPL_BLOCK, [Text.Encoding]::UTF8) } else { '' }
    if (-not $block) { Write-Output ('  NO TEMPLATE ' + $TPL_BLOCK) }
    elseif ((Test-Path $agentsPath) -and ([IO.File]::ReadAllText($agentsPath, [Text.Encoding]::UTF8) -match '<!--\s*FACT:BEGIN\s*-->')) {
        Write-Output '  kept    AGENTS.md（已有 FACT 块）'
    }
    else {
        $old = if (Test-Path $agentsPath) { [IO.File]::ReadAllText($agentsPath, [Text.Encoding]::UTF8).TrimEnd() + "`r`n`r`n" } else { '' }
        [IO.File]::WriteAllText($agentsPath, $old + $block.TrimEnd() + "`r`n", $UTF8)
        Write-Output '  + AGENTS.md（追加 FACT 块）'
    }
    Write-Index
}

function Build-Brief([int]$LimP, [int]$LimF) {
    $items = @(Get-Facts)
    $pend = @($items | Where-Object { $_.Prefix -eq 'pending' } | Sort-Object @{ Expression = { $_.Age }; Descending = $true })
    $done = @($items | Where-Object { $_.Prefix -ne 'pending' } | Sort-Object @{ Expression = { if ($_.F['confidence'] -eq 'inferred') { 1 } else { 0 } } }, @{ Expression = { $_.Hits }; Descending = $true }, @{ Expression = { $_.MTime }; Descending = $true })
    $bad = @($items | Where-Object { $_.Problems.Count -gt 0 })
    $out = New-Object System.Collections.Generic.List[string]

    [void]$out.Add('')
    [void]$out.Add('fact  ' + $proj)
    [void]$out.Add('      ' + $items.Count + ' 条 · 待审 ' + $pend.Count + ' · 事实 ' + $done.Count + ' · ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + ' · spec=v' + $spec.version)
    if ($bad.Count) { [void]$out.Add('      结构不合规 ' + $bad.Count + ' 条（新旧格式混用）→ fact check') }
    [void]$out.Add('')

    [void]$out.Add('STATUS  （会话态：覆盖写，不追加）')
    $st = Get-Status
    if (-not $st) { [void]$out.Add('  （无）→ fact status new') }
    else {
        foreach ($k in @('doing', 'next', 'blocked')) {
            if ($st.F[$k]) { [void]$out.Add('  ' + $k.PadRight(8) + (Trunc $st.F[$k] 160)) }
        }
        if ($st.Age -ge $STALE_DAYS) { [void]$out.Add('  ! updated ' + $st.Age + ' 天前（仍在做就覆盖写）') }
        foreach ($p in $st.Problems) { [void]$out.Add('  ! ' + $p) }
    }
    [void]$out.Add('')

    [void]$out.Add('PENDING  （未自动晋升：observed+四字段齐全 → am review 自动进全局并归档 .promoted/；其余留本机）')
    if (-not $pend.Count) { [void]$out.Add('  （无）') }
    $showP = @($pend | Select-Object -First $LimP)
    foreach ($o in $showP) {
        $hits = if ($o.Hits -gt 0) { ('×' + $o.Hits) } else { '   ' }
        [void]$out.Add(("  {0} {1,3}d  {2,-9} {3,-5} {4}" -f $(if ($o.Age -ge 7) { '!' } else { ' ' }), $o.Age, $o.F['confidence'], $hits, $o.Name))
        if ($o.F['summary']) { [void]$out.Add('      ' + (Trunc $o.F['summary'] 150)) }
    }
    if ($pend.Count -gt $showP.Count) { [void]$out.Add('  … 还有 ' + ($pend.Count - $showP.Count) + ' 条 → fact list') }
    [void]$out.Add('')

    [void]$out.Add('FACTS  （x- 别再试 / q- 允许复核一次 / v- 照做；observed 在前、inferred 后置；同类里命中多的在前，其次新的在前）')
    if (-not $done.Count) { [void]$out.Add('  （空）') }
    $showD = @($done | Select-Object -First $LimF)
    foreach ($o in $showD) {
        $hits = if ($o.Hits -gt 0) { ('×' + $o.Hits) } else { '   ' }
        [void]$out.Add(("  {0,-8} {1,3}d  {2,-9} {3,-5} {4}  {5}" -f $o.Kind, $o.Age, $o.F['confidence'], $hits, $o.Name, (Trunc $o.F['summary'] 100)))
    }
    if ($done.Count -gt $showD.Count) { [void]$out.Add('  … 还有 ' + ($done.Count - $showD.Count) + ' 条 → fact list / fact grep <关键词>') }
    [void]$out.Add('')

    $u = Load-Usage
    $staleDays = 14
    if ($spec.hygiene -and $spec.hygiene.stale_days) { $staleDays = [int]$spec.hygiene.stale_days }
    $staleCount = 0
    foreach ($o in $done) {
        $rec = $u[$o.Name]
        $used = 0
        if ($rec) { $pu = $rec.PSObject.Properties['used']; if ($pu -and $pu.Value) { $used = [int]$pu.Value } }
        if ($used -le 0 -and $o.Hits -le 0 -and $o.Age -ge $staleDays) { $staleCount++ }
    }
    if ($staleCount -gt 0) { [void]$out.Add('! ' + $staleCount + ' 条事实 ≥' + $staleDays + 'd 无命中 → fact stale（复验）') }
    [void]$out.Add('读法：只读这一层。detail / evidence 动手前针对相关条目才打开，重点看「试过但不行」。')
    [void]$out.Add('检索：fact search <词>（IDF+同义词+usage）  精确：fact grep <正则>  全文：fact show <slug>')
    [void]$out.Add('维护：fact stale | fact consolidate（只出提案） | fact eval（hit@k） | 用了记 fact used <slug>')
    [void]$out.Add('记坑：fact new <slug> → 填四字段 → fact check → 完（observed 齐字段由 am review 自动入库）')
    [void]$out.Add('入库：am add lesson "<title>" -symptom … -root … -fix … -verify … -tags …')
    $old = @($pend | Where-Object { $_.Age -ge 7 })
    if ($old.Count) {
        $names = @($old | Select-Object -First 2 | ForEach-Object { $_.Name + '(' + $_.Age + 'd)' })
        [void]$out.Add('! ' + $old.Count + ' 条 pending 超 7 天：' + ($names -join ' , ') + ' → am review（自动晋升）')
    }
    [void]$out.Add('')
    return ($out.ToArray() -join "`n")
}

function Show-Brief {
    $budget = 4000
    if ($spec.brief_budget_chars) { $budget = [int]$spec.brief_budget_chars }
    if ($All) { Write-Output (Build-Brief 100000 100000); return }
    $lp = $LIMIT_PENDING; $lf = $LIMIT_FACTS
    $text = Build-Brief $lp $lf
    $guard = 0
    while ($text.Length -gt $budget -and ($lp -gt 0 -or $lf -gt 0) -and $guard -lt 60) {
        if ($lf -gt 0) { $lf-- } else { $lp-- }
        $text = Build-Brief $lp $lf
        $guard++
    }
    Write-Output $text
}

function Show-List {
    $n = if ($All) { 100000 } else { 110 }
    foreach ($o in @(Get-Facts | Sort-Object @{ Expression = { if ($_.Prefix -eq 'pending') { 0 } else { 1 } } }, @{ Expression = { $_.Age }; Descending = $true })) {
        $sum = $o.F['summary']; if (-not $sum) { $sum = '(空 summary)' }
        Write-Output ("{0}  {1,-8} {2,4}d  {3,-9}  {4}  {5}" -f $(if ($o.Problems.Count) { '!' } else { ' ' }), $o.Kind, $o.Age, $o.F['confidence'], $o.Name, (Trunc $sum $n))
    }
}

function Resolve-Fact([string]$Name) {
    if (-not $Name) { Fail '用法：需要 name 或 slug（可只给中间一段）' }
    $p = Join-Path $fact $Name
    if (Test-Path $p) { return $p }
    $hit = @(Get-ChildItem $fact -Filter *.md -File | Where-Object { $_.Name -like "*$Name*" })
    if ($hit.Count -eq 1) { return $hit[0].FullName }
    if ($hit.Count -eq 0) { Fail ('找不到：' + $Name) }
    Fail ('匹配多条，给全名：' + (($hit | ForEach-Object { $_.Name }) -join ' , '))
}

function Check-Spec-Entry([string]$Path) {
    $o = @(Get-Facts | Where-Object { $_.Path -eq $Path })
    if ($o.Count) { return $o[0] }
    return (Read-Fact $Path)
}

function Split-Detail([string]$d) {
    $labels = @($spec.detail_markers)
    $out = [pscustomobject]@{ Trigger = ''; Root = ''; Fix = ''; Failed = ''; Missing = @() }
    if (-not $d) { $out.Missing = $labels; return $out }
    $pos = @{}
    foreach ($l in $labels) {
        $i = $d.IndexOf($l)
        if ($i -ge 0) { $pos[$l] = $i } else { $out.Missing += $l }
    }
    $ordered = @($labels | Where-Object { $pos.ContainsKey($_) } | Sort-Object { $pos[$_] })
    for ($k = 0; $k -lt $ordered.Count; $k++) {
        $l = $ordered[$k]
        $start = $pos[$l] + $l.Length
        $end = if (($k + 1) -lt $ordered.Count) { $pos[$ordered[$k + 1]] } else { $d.Length }
        $seg = $d.Substring($start, $end - $start).Trim()
        $seg = $seg -replace '^[：:]\s*', ''
        $seg = $seg -replace '^(是|为)\s*', ''
        # 段序按 spec.detail_markers 落位，名字任意（触发条件/根因/正确做法/试过但不行 只是默认）
        if ($k -eq 0) { $out.Trigger = $seg }
        elseif ($k -eq 1) { $out.Root = $seg }
        elseif ($k -eq 2) { $out.Fix = $seg }
        else { $out.Failed = $seg }
    }
    return $out
}

function Q([string]$s) { return "'" + ($s -replace "'", "''") + "'" }

# evidence 外置：evidence 值可以是 `fact/evidence/<slug>.txt sha256=<16hex> lines=<N>`。
# Resolve-Evidence 只在值命中 spec.evidence_ref.pattern 时返回文件绝对路径，否则 $null。
function Resolve-Evidence([string]$Value) {
    if (-not $Value) { return $null }
    if (-not $spec.evidence_ref -or -not $spec.evidence_ref.pattern) { return $null }
    $v = ([string]$Value).Trim()
    if ($v -notmatch $spec.evidence_ref.pattern) { return $null }
    $rel = ($v -split '\s+')[0]
    if ($rel.StartsWith('fact/')) { return (Join-Path $proj $rel) }
    return (Join-Path $fact $rel)
}

function New-Evidence([string]$Src) {
    if (-not $Src) { Fail '用法：fact evidence <原始输出文件>' }
    if (-not (Test-Path -LiteralPath $Src)) { Fail ('找不到：' + $Src) }
    $dirName = 'evidence'
    if ($spec.evidence_ref -and $spec.evidence_ref.dir) { $dirName = [string]$spec.evidence_ref.dir }
    $dir = Join-Path $fact $dirName
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $base = [IO.Path]::GetFileName($Src)
    $name = ($base -replace '[^A-Za-z0-9._-]', '-').ToLower()
    if ($name -notmatch '^[a-z0-9][a-z0-9._-]*$') { Fail ('文件名不合规，改个英文名再试：' + $base) }
    $dst = Join-Path $dir $name
    Copy-Item -LiteralPath $Src -Destination $dst -Force
    $raw = [IO.File]::ReadAllBytes($dst)
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = (($sha.ComputeHash($raw) | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16)
    $n = @([IO.File]::ReadAllLines($dst, [Text.Encoding]::UTF8)).Count
    Write-Output ('evidence → ' + $dst + '  (' + $n + ' lines)')
    Write-Output '把下面整串写进条目的 evidence 字段（fact show 会自动展开前几行）：'
    Write-Output ('evidence: fact/evidence/' + $name + ' sha256=' + $hash + ' lines=' + $n)
}

function Show-Promote([string]$Name) {
    $p = Resolve-Fact $Name
    $o = Check-Spec-Entry $p
    Write-Output ('# ' + $o.Name + '  (' + $o.Kind + ', confidence=' + $o.F['confidence'] + ')')
    if ($o.Prefix -ne 'pending') {
        Write-Output ('不是 pending（' + $o.Kind + '）：项目事实不进全局库；只有「换个仓库还成立」的才 promote。')
        Write-Output ('要进全局库：先把文件名改回 pending-，或直接 am add（不会设人工闸门）。')
        return
    }
    $d = Split-Detail $o.F['detail']
    if ($d.Missing.Count) { Write-Output ('! detail 缺标记：' + ($d.Missing -join ',') + '（下面按现有段序拼，跑前自己补）') }

    # 查重串：取 summary 的第一句，别把长句截半个词
    $kw = $o.F['summary']
    foreach ($sep in @('；', '。', '：')) { $i = $kw.IndexOf($sep); if ($i -gt 0) { $kw = $kw.Substring(0, $i) } }
    if ($kw.Length -gt 40) { $kw = $kw.Substring(0, 40) }

    # tags 从 slug 推，保证拼出来的命令语法上就能跑
    $slug = $o.Name -replace '^pending-', '' -replace '\.md$', ''
    $stop = @('breaks', 'the', 'and', 'after', 'before', 'when', 'with', 'not')
    $tags = @($slug -split '-' | Where-Object { $_ -and $_.Length -gt 1 -and $stop -notcontains $_ } | Select-Object -First 3)
    if (-not $tags.Count) { $tags = @($slug) }

    Write-Output ''
    Write-Output '# 1) 先查重（命中就并入旧条目，别再新增）'
    Write-Output ('am search ' + (Q $kw))
    Write-Output ''
    Write-Output '# 2) 入库'
    $cmd = 'am add lesson ' + (Q $o.F['summary'])
    if ($d.Trigger) { $cmd += ' -symptom ' + (Q $d.Trigger) }
    if ($d.Root) { $cmd += ' -root ' + (Q $d.Root) }
    if ($d.Fix) { $cmd += ' -fix ' + (Q $d.Fix) }
    if ($o.F['evidence']) { $cmd += ' -verify ' + (Q $o.F['evidence']) }
    if ($d.Failed) { $cmd += ' -failed ' + (Q $d.Failed) }
    $cmd += ' -tags ' + ($tags -join ',')
    Write-Output $cmd
    Write-Output ('#    tags 是按文件名推的（' + ($tags -join ',') + '）；换成你以后会搜的词再跑')
    Write-Output ''
    Write-Output ('# 3) am doctor 查重复/缺字段；通过后删掉 ' + $o.Path + '（或改 x-/q-/v- 留在项目）')
}

function Show-Grep([string]$Pattern) {
    if (-not $Pattern) { Fail '用法：fact grep <关键词或正则>' }
    # 非法正则直接按字面找：LLM 常把 [ ( * 当普通字符打进来，报错只会让它盲目重试
    $literal = $false
    $raw = $Pattern
    try { [void][regex]::new($Pattern) } catch { $literal = $true; $Pattern = [regex]::Escape($Pattern) }
    $items = @(Get-Facts)
    $hits = @($items | Where-Object {
            ($_.Name -match $Pattern) -or ($_.F['summary'] -match $Pattern) -or ($_.F['detail'] -match $Pattern) -or ($_.F['evidence'] -match $Pattern)
        })
    if ($literal) { Write-Output ('（不是合法正则，按字面匹配：' + $raw + '）') }
    if (-not $hits.Count) {
        Write-Output ('no hit: ' + $raw)
        Write-Output '本项目 fact/ 里没命中。换更短或更通用的词再试：fact search <词>（IDF 排名，含同义词）。'
        Write-Output '别急着写在一条新的 —— 先查全局库：am search "<同一个词>"（可能是别的项目已经踩过的同一个坑）。'
        return
    }
    foreach ($o in $hits) {
        Add-Hit $o.Name
        Write-Output ("  {0,-8} {1,3}d  {2}" -f $o.Kind, $o.Age, $o.Name)
        if ($o.F['summary'] -match $Pattern) { Write-Output ('      summary  ' + (Trunc $o.F['summary'] 200)) }
        elseif ($o.F['detail'] -match $Pattern) { Write-Output ('      detail   ' + (Around $o.F['detail'] $Pattern 160)) }
        elseif ($o.F['evidence'] -match $Pattern) { Write-Output ('      evidence ' + (Around $o.F['evidence'] $Pattern 160)) }
    }
    Write-Output ''
    Write-Output ('hits ' + $hits.Count + '；全文：fact show ' + $hits[0].Name)
}

function Show-One([string]$Name) {
    if (-not $Name) { Fail '用法：fact show <name|slug>（可只给中间一段）' }
    $p = Join-Path $fact $Name
    if (-not (Test-Path $p)) {
        $hit = @(Get-ChildItem $fact -Filter *.md -File | Where-Object { $_.Name -like "*$Name*" })
        if ($hit.Count -eq 1) { $p = $hit[0].FullName }
        elseif ($hit.Count -eq 0) { Fail ('找不到：' + $Name) }
        else { Fail ('匹配多条，给全名：' + (($hit | ForEach-Object { $_.Name }) -join ' , ')) }
    }
    # 命中先记：管道被 Select-Object -First 1 提前关掉时，后面就来不及记了
    Add-Hit (Split-Path $p -Leaf)
    Write-Output ('# ' + $p)
    Get-Content -LiteralPath $p -Encoding UTF8 | ForEach-Object { Write-Output $_ }
    $o = Read-Fact $p
    $evPath = Resolve-Evidence $o.F['evidence']
    if ($evPath) {
        if (Test-Path -LiteralPath $evPath) {
            $evLines = @([IO.File]::ReadAllLines($evPath, [Text.Encoding]::UTF8))
            $take = 40
            if ($spec.evidence_ref -and $spec.evidence_ref.show_lines) { $take = [int]$spec.evidence_ref.show_lines }
            $n = [Math]::Min($take, $evLines.Count)
            Write-Output ''
            Write-Output ('--- evidence file: ' + $evPath + '  (' + $evLines.Count + ' lines, showing first ' + $n + ') ---')
            $evLines | Select-Object -First $take | ForEach-Object { Write-Output $_ }
            if ($evLines.Count -gt $take) { Write-Output ('... ' + ($evLines.Count - $take) + ' more lines in the file') }
        }
        else { Write-Output ('! evidence file missing: ' + $evPath) }
    }
}

function Test-All {
    $items = @(Get-Facts)
    $errs = 0; $warns = 0
    foreach ($o in $items) {
        $bad = @()
        foreach ($p in $o.Problems) { $bad += ('ERR  ' + $p); $errs++ }
        $conf = $o.F['confidence']
        if ($conf -and ($spec.confidence -notcontains $conf)) { $bad += "ERR  confidence 只能是 $($spec.confidence -join ' / ')（现在：$conf）"; $errs++ }
        if ($o.F.ContainsKey('confidence') -and $spec.prefix_requires_observed -contains $o.Prefix -and $conf -ne 'observed') {
            $bad += "ERR  $($o.Prefix)- 只允许 observed；推断或只试一次的走 q-"; $errs++
        }
        foreach ($k in $spec.required_nonempty) {
            if ($o.F.ContainsKey($k) -and -not $o.F[$k]) { $bad += "WARN $k 还空着"; $warns++ }
        }
        foreach ($k in $spec.fields) {
            if ($o.F[$k] -and $o.F[$k] -match '〔待填〕') { $bad += "WARN $k 还留着〔待填〕"; $warns++ }
        }
        $d = $o.F['detail']
        if ($d) {
            foreach ($m in $spec.detail_markers) { if ($d -notmatch [regex]::Escape($m)) { $bad += "ERR  detail 少了「$m」"; $errs++ } }
        }
        if ($spec.budget) {
            foreach ($k in @('summary', 'detail', 'evidence')) {
                $lim = [int]$spec.budget.$k
                $val = [string]$o.F[$k]
                if ($lim -gt 0 -and $val.Length -gt $lim) { $bad += "ERR  $k 超预算 $($val.Length) > $lim 字 → 拆条或压短"; $errs++ }
            }
        }
        $evPath = Resolve-Evidence $o.F['evidence']
        if ($evPath) {
            if (-not (Test-Path -LiteralPath $evPath)) { $bad += ('ERR  evidence 文件不存在：' + (Split-Path $evPath -Leaf)); $errs++ }
            elseif ($spec.evidence_ref.sha256 -and ($o.F['evidence'] -match 'sha256=([0-9a-fA-F]{8,64})')) {
                $want = $matches[1].ToLower()
                $raw = [IO.File]::ReadAllBytes($evPath)
                $sha = [Security.Cryptography.SHA256]::Create()
                $have = (($sha.ComputeHash($raw) | ForEach-Object { $_.ToString('x2') }) -join '')
                if (-not $have.StartsWith($want)) { $bad += 'WARN evidence sha256 不匹配（原文已改）→ 重新 fact evidence 或更新这一条'; $warns++ }
            }
        }
        if ($bad.Count) {
            Write-Output (($o.Name) + '  (' + $o.Kind + ', ' + $o.Age + 'd)')
            $shown = @($bad | Select-Object -First 4)
            foreach ($b in $shown) { Write-Output ('  ' + $b) }
            if ($bad.Count -gt $shown.Count) { Write-Output ('  … 其余 ' + ($bad.Count - $shown.Count) + ' 条同源（多半是值里「冒号+空格」或占位未填）') }
        }
    }

    # STATUS.md 与会话态
    $st = Get-Status
    if ($st) {
        foreach ($p in $st.Problems) { Write-Output ('STATUS  ' + $p); $errs++ }
        foreach ($k in @('updated', 'doing', 'next')) {
            if (-not $st.F[$k]) { Write-Output ('STATUS  缺 ' + $k); $errs++ }
        }
        foreach ($k in @('doing', 'next', 'blocked')) {
            if ($st.F[$k] -and $st.F[$k] -match '〔待填〕') { Write-Output ('STATUS  ' + $k + ' 还留着〔待填〕'); $warns++ }
        }
        if ($st.Age -ge $STALE_DAYS) { Write-Output ('STATUS  updated 已 ' + $st.Age + ' 天（做完了就改 next，仍在做就覆盖写）'); $warns++ }
    }

    # 派生索引会腐坏
    $idx = Join-Path $fact 'INDEX.md'
    if (Test-Path $idx) {
        $listed = @([regex]::Matches([IO.File]::ReadAllText($idx, [Text.Encoding]::UTF8), '\| \[([^\]]+\.md)\]') | ForEach-Object { $_.Groups[1].Value })
        $actual = @($items | ForEach-Object { $_.Name })
        $missing = @($actual | Where-Object { $listed -notcontains $_ })
        $extra = @($listed | Where-Object { $actual -notcontains $_ })
        if ($missing.Count -or $extra.Count) { Write-Output ('INDEX.md 落后：缺 ' + $missing.Count + ' 条，多余 ' + $extra.Count + ' 条 → 跑 fact index'); $warns++ }
    }
    else { if ($items.Count) { Write-Output 'INDEX.md 不存在 → 跑 fact index'; $warns++ } }

    # 项目 spec 与全局模板漂移
    $projSpec = Join-Path $fact '_spec.json'
    if ((Test-Path $projSpec) -and (Test-Path $TPL_SPEC)) {
        if ([IO.File]::ReadAllText($projSpec, [Text.Encoding]::UTF8) -ne [IO.File]::ReadAllText($TPL_SPEC, [Text.Encoding]::UTF8)) {
            Write-Output '项目 _spec.json 与全局模板不一致（项目这份生效；有意覆盖可忽略）'; $warns++
        }
    }

    $amBin = Join-Path $BIN 'am.mjs'
    if (Test-Path $amBin) {
        $dups = @()
        try { $dups = @(& node --no-warnings $amBin fact-dupes --project $proj 2>$null) } catch { $dups = @() }
        foreach ($ln in $dups) { if ($ln -and ([string]$ln).Trim()) { Write-Output ([string]$ln); $warns++ } }
    }

    Write-Output ''
    Write-Output ('check: ' + $items.Count + ' 条  err=' + $errs + '  warn=' + $warns + '  spec=v' + $spec.version)
    if ($errs -gt 0) { Write-Output '结构错误会让别人 parse 失败，先改再继续（fact show <name> 看原文）。'; exit 1 }
    exit 0
}

function New-Fact([string]$Slug) {
    if (-not $Slug) { Fail '用法：fact new <英文短横线 slug>，例如 new zip-entry-separator' }
    if ($Slug -cnotmatch $spec.slug) { Fail "slug 不合规（$($spec.slug)，全小写）：$Slug" }
    $p = Join-Path $fact ("pending-$Slug.md")
    if (Test-Path $p) { Fail "已存在：$p" }
    [IO.File]::WriteAllText($p, "---`r`nsummary:〔待填〕`r`nconfidence: inferred`r`ndetail:`r`nevidence:`r`n---`r`n", $UTF8)
    Write-Output ('new → ' + $p)
    Write-Index
    Write-Output ''
    Write-Output ('把下面这块填好，整段替换文件内容（规则源：' + $specPath + ' v' + $spec.version + '）')
    Write-Output ''
    Write-Output '---'
    Write-Output 'summary: 〔待填〕哪里、什么现象、怎么办（一句话）'
    Write-Output 'confidence: inferred'
    Write-Output 'detail: 触发条件是〔待填〕。根因是〔待填〕。正确做法是〔待填〕。试过但不行：① 〔待填〕'
    Write-Output 'evidence: $ 命令 → 关键输出；$ 命令 → 关键输出'
    Write-Output '---'
    Write-Output ''
    Write-Output ('字段 ' + ($spec.fields -join ' / ') + '；多余字段判错；值里不许出现「冒号+空格」（用全角：），值也不许以反引号开头')
    if ($spec.budget) { Write-Output ('预算（check 强制）：summary ≤ ' + $spec.budget.summary + ' 字；detail ≤ ' + $spec.budget.detail + ' 字；evidence ≤ ' + $spec.budget.evidence + ' 字；一条一主题，超了拆条') }
    Write-Output ('confidence ' + ($spec.confidence -join ' | ') + '；' + ($spec.prefix_requires_observed -join '/') + '- 只允许 observed')
    Write-Output '填完：fact check（ERR 清掉、WARN 尽量清）→ 完。am review 会自动晋升 observed 且四字段齐全的项，无需人工收尾。'
    Write-Output '查重：先 fact search <关键词>；check 报相似条目 WARN；am review 晋升前还会拦相似、证据形态与注入。'
}

switch ($Verb.ToLower()) {
    'brief' { Show-Brief }
    'list' { Show-List }
    'grep' { Show-Grep $Arg }
    'search' {
        $na = @('--no-warnings', (Join-Path $BIN 'am.mjs'), 'fact-search', $Arg, '--project', $proj)
        if ($Limit -gt 0) { $na += @('--limit', [string]$Limit) }
        if ($Json) { $na += '--json' }
        & node @na; exit $LASTEXITCODE
    }
    'used' { & node --no-warnings (Join-Path $BIN 'am.mjs') fact-used $Arg --project $proj; exit $LASTEXITCODE }
    'stale' {
        $na = @('--no-warnings', (Join-Path $BIN 'am.mjs'), 'fact-stale', '--project', $proj)
        if ($Days -gt 0) { $na += @('--days', [string]$Days) }
        if ($Json) { $na += '--json' }
        & node @na; exit $LASTEXITCODE
    }
    'consolidate' {
        $na = @('--no-warnings', (Join-Path $BIN 'am.mjs'), 'fact-consolidate', '--project', $proj)
        if ($Json) { $na += '--json' }
        & node @na; exit $LASTEXITCODE
    }
    'eval' {
        $na = @('--no-warnings', (Join-Path $BIN 'am.mjs'), 'fact-eval', '--project', $proj)
        if ($K -gt 0) { $na += @('--k', [string]$K) }
        if ($Json) { $na += '--json' }
        & node @na; exit $LASTEXITCODE
    }
    'show' { Show-One $Arg }
    'evidence' { New-Evidence $Arg }
    'promote' { Show-Promote $Arg }
    'review' { & node --no-warnings (Join-Path $BIN 'am.mjs') review --project $proj; exit $LASTEXITCODE }
    'status' { if ($Arg -and $Arg.ToLower() -eq 'new') { New-Status } else { Show-Status } }
    'check' { Test-All }
    'index' { Write-Index }
    'new' { New-Fact $Arg }
    'init' { Show-Init }
    default { Write-Output '用法：fact [brief [-All] | list | grep <正则> | search <词> [-Limit N] [-Json] | used <slug> | show <name> | stale [-Days N] [-Json] | consolidate [-Json] | eval [-K N] [-Json] | evidence <file> | promote <name> | review | check | index | new <slug> | init [DIR]] [-Project DIR]'; exit 1 }
}