#Requires -Version 5.1
# gs_dump.ps1 — 外部取证台账落盘（github-search + playwright-cli 共用）
# 四字段格式同 fact/_TEMPLATE.md：summary / confidence / detail / evidence
# 台账默认 <cwd>/.github/searches；锁=按目录哈希的命名 Mutex；写=临时文件+原子 Move

$script:GsUtf8 = New-Object System.Text.UTF8Encoding($false)

function Get-GsSlice {
    param([object[]]$Arr, [int]$From, [int]$ToExclusive)
    if ($ToExclusive -le $From) { return @() }
    return @($Arr[$From..($ToExclusive - 1)])
}

function Get-GsLedgerDir {
    <# 缺省台账目录：从 cwd 向上找最近的 .github/searches 或 .git 根；找不到才退回 cwd #>
    param([string]$Dir)
    if ($Dir) { return [IO.Path]::GetFullPath($Dir) }
    $d = (Get-Location).Path
    $probe = $d
    for ($i = 0; $i -lt 10; $i++) {
        if (Test-Path -LiteralPath (Join-Path $probe '.github\searches')) { return [IO.Path]::GetFullPath((Join-Path $probe '.github\searches')) }
        if (Test-Path -LiteralPath (Join-Path $probe '.git')) { return [IO.Path]::GetFullPath((Join-Path $probe '.github\searches')) }
        $parent = Split-Path $probe -Parent
        if (-not $parent -or $parent -eq $probe) { break }
        $probe = $parent
    }
    return [IO.Path]::GetFullPath((Join-Path $d '.github\searches'))
}

function Read-GsLedgerText {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) { return [IO.File]::ReadAllText($Path, $script:GsUtf8) }
    return ''
}

function Write-GsUtf8Atomic {
    param([string]$Path, [string]$Text)
    $tmp = "$Path.tmp-$PID-$([Guid]::NewGuid().ToString('N'))"
    try {
        [IO.File]::WriteAllText($tmp, $Text, $script:GsUtf8)
        Move-Item -LiteralPath $tmp -Destination $Path -Force
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

function ConvertTo-GsYamlScalar {
    param([string]$Value)
    if ($null -eq $Value) { return '""' }
    return (ConvertTo-Json -InputObject ([string]$Value) -Compress)
}

function Get-GsFrontMatter {
    param([string]$Path)
    $o = @{ summary = ''; confidence = ''; detail = ''; evidence = '' }
    $t = Read-GsLedgerText $Path
    if ($t -match '(?s)^---\r?\n(.*?)\r?\n---') {
        $fm = $Matches[1]
        foreach ($k in @('summary', 'confidence', 'detail', 'evidence')) {
            $m = [regex]::Match($fm, "(?m)^$k\s*:\s*(.*)$")
            if ($m.Success) {
                $v = $m.Groups[1].Value.Trim()
                if ($v.StartsWith('"')) { try { $v = [string]($v | ConvertFrom-Json) } catch { } }
                $o[$k] = $v
            }
        }
    }
    return $o
}

function Get-GsLedgerLockName {
    param([string]$Dir)
    $sha = [Security.Cryptography.SHA1]::Create()
    try {
        $h = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Dir.ToLowerInvariant()))
        return ('Local\gsledger-' + (($h[0..7] | ForEach-Object { $_.ToString('x2') }) -join ''))
    } finally { $sha.Dispose() }
}

function Enter-GsLedgerLock {
    param([string]$Dir, [int]$WaitMs = 15000)
    $script:GsLedgerMutex = [Threading.Mutex]::new($false, (Get-GsLedgerLockName $Dir))
    if (-not $script:GsLedgerMutex.WaitOne($WaitMs)) {
        $script:GsLedgerMutex.Dispose(); $script:GsLedgerMutex = $null
        throw "ledger busy: 另一条命令正写 $Dir（等 ${WaitMs}ms 未释放）"
    }
}

function Exit-GsLedgerLock {
    if ($script:GsLedgerMutex) {
        try { $script:GsLedgerMutex.ReleaseMutex() } catch { }
        try { $script:GsLedgerMutex.Dispose() } catch { }
        $script:GsLedgerMutex = $null
    }
}

function Format-GsSessionRow {
    param([string]$Raw, [string]$Slug = '')
    $p = $Raw -split '\|'
    if ($p.Count -ge 3) {
        $cnt = $p[$p.Count - 1]; $typ = $p[$p.Count - 2]
        $q = ($p[0..($p.Count - 3)] -join '|')
    } else { $q = $Raw; $typ = ''; $cnt = '' }
    return "| ``$q`` | $typ | $cnt | $Slug |"
}

function Get-GsSessionKey {
    param([string]$Line)
    if ($Line -match '^\|\s*`(.+?)`\s*\|\s*([^|]*?)\s*\|\s*([^|]*?)\s*\|') {
        return ($Matches[1] + '|' + $Matches[2] + '|' + $Matches[3])
    }
    return $null
}

function Update-GsSessionsFile {
    <# 内部（无锁）：把行并进当天小节，同 key 去重；返回新增行数 #>
    param([string]$Dir, [string[]]$Rows, [string]$Slug = '')
    if (-not $Rows -or $Rows.Count -eq 0) { return 0 }
    $path = Join-Path $Dir '_sessions.md'
    $text = Read-GsLedgerText $path
    if (-not $text) { $text = "# 检索会话`n" }
    $today = Get-Date -Format 'yyyy-MM-dd'
    $head = "## $today"
    $lines = @($text -split "`r?`n")
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq $head) { $start = $i; break } }

    $newRows = @()
    foreach ($q in $Rows) { $newRows += (Format-GsSessionRow -Raw $q -Slug $Slug) }

    if ($start -lt 0) {
        $seen = @{}; $add = @()
        foreach ($r in $newRows) {
            $k = Get-GsSessionKey $r
            if ($k -and -not $seen.ContainsKey($k)) { $seen[$k] = $true; $add += $r }
        }
        $block = @('', $head, '', '| 查询串 | type | 结果数 | slug |', '|---|---|---|---|') + $add
        $idx = $text.IndexOf("`n## ")
        if ($idx -ge 0) {
            $text = $text.Substring(0, $idx).TrimEnd() + "`n" + ($block -join "`n") + "`n`n" + $text.Substring($idx + 1)
        } else {
            $text = $text.TrimEnd() + "`n" + ($block -join "`n") + "`n"
        }
        Write-GsUtf8Atomic $path $text
        return $add.Count
    }

    $end = $lines.Count
    for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s') { $end = $i; break } }
    $tail = $end
    while ($tail -gt $start + 1 -and $lines[$tail - 1].Trim() -eq '') { $tail-- }
    $seen = @{}
    for ($i = $start + 1; $i -lt $tail; $i++) { $k = Get-GsSessionKey $lines[$i]; if ($k) { $seen[$k] = $true } }
    $add = @()
    foreach ($r in $newRows) {
        $k = Get-GsSessionKey $r
        if ($k -and -not $seen.ContainsKey($k)) { $seen[$k] = $true; $add += $r }
    }
    if ($add.Count) {
        $out = (Get-GsSlice $lines 0 $tail) + $add + (Get-GsSlice $lines $tail $lines.Count)
        Write-GsUtf8Atomic $path (($out -join "`n").TrimEnd() + "`n")
    }
    return $add.Count
}

function Add-GsSessionRows {
    <# 独立追加 _sessions（search -Log / Gs-Dump -Slug - 都走这里）；自带锁 #>
    param([Parameter(Mandatory)][string[]]$Rows, [string]$Dir, [string]$Slug = '')
    $Dir = Get-GsLedgerDir $Dir
    if (-not (Test-Path -LiteralPath $Dir)) { New-Item -ItemType Directory -Force -Path $Dir | Out-Null }
    Enter-GsLedgerLock -Dir $Dir
    try { return (Update-GsSessionsFile -Dir $Dir -Rows $Rows -Slug $Slug) }
    finally { Exit-GsLedgerLock }
}

function Get-GsLedgerMatch {
    <# 台账查重：在 _sessions / INDEX / 结论文件里找 query 子串（原串未中时退到去限定词后的词串；不再退到单个实词）；每文件每 query 最多 3 条；text 截断 120 字符 #>
    param([Parameter(Mandatory)][string[]]$Query, [string]$Dir)
    $Dir = Get-GsLedgerDir $Dir
    $hits = @()
    if (-not (Test-Path -LiteralPath $Dir)) { return @() }
    $files = @(Get-ChildItem -LiteralPath $Dir -File -Filter '*.md' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne 'README.md' })
    foreach ($q0 in $Query) {
        $q = $q0 -replace '\|(repositories|issues|pullrequests|users|commits|discussions|topics|code|packages|wikis|registrypackages|marketplace|bing|baidu)\|[^|]*$', ''
        if (-not $q) { continue }
        $cands = @($q)
        $toks = @($q -split '\s+' | Where-Object { $_ -and $_ -notmatch ':' -and $_ -notmatch '[<>="()]' -and $_ -notmatch '^(and|or|not)$' })
        if ($toks.Count -gt 0) {
            $joined = ($toks -join ' ')
            if ($joined -ne $q) { $cands += $joined }
        }
        $found = $false
        foreach ($cand in $cands) {
            foreach ($f in $files) {
                $lines = (Read-GsLedgerText $f.FullName) -split "`r?`n"
                $n = 0
                for ($i = 0; $i -lt $lines.Count -and $n -lt 3; $i++) {
                    if ($lines[$i].IndexOf($cand, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        $hitText = $lines[$i].Trim()
                        if ($hitText.Length -gt 120) { $hitText = $hitText.Substring(0, 120) + '…' }
                        $hits += [pscustomobject]@{ query = $q0; match = $cand; file = $f.Name; line = $i + 1; text = $hitText }
                        $n++; $found = $true
                    }
                }
            }
            if ($found) { break }
        }
    }
    return @($hits)
}
function Test-GsLedger {
    <# 台账一致性检查；ok = 四字段齐 + INDEX 覆盖齐 + 已失效节在 #>
    param([string]$Dir, [switch]$Json)
    $Dir = Get-GsLedgerDir $Dir
    $o = [ordered]@{
        dir = $Dir; ok = $true; resultFiles = 0; indexRows = 0; missingInIndex = @()
        fieldIssues = @(); deadEndSection = $false; sessionRows = 0; prefixConfidenceMismatch = 0
    }
    if (-not (Test-Path -LiteralPath $Dir)) { $o.ok = $true; $o.empty = $true }
    else {
        $idx = Read-GsLedgerText (Join-Path $Dir 'INDEX.md')
        $o.indexRows = ([regex]::Matches($idx, '(?m)^\|\s*\[')).Count
        $o.deadEndSection = [bool]($idx -match '(?m)^##\s*已失效')
        $files = @(Get-ChildItem -LiteralPath $Dir -File -Filter '*.md' |
            Where-Object { $_.Name -notin @('INDEX.md', '_sessions.md', 'README.md') })
        $o.resultFiles = $files.Count
        foreach ($f in $files) {
            if ($idx.IndexOf($f.Name, [StringComparison]::OrdinalIgnoreCase) -lt 0) { $o.missingInIndex += $f.Name }
            $fm = Get-GsFrontMatter $f.FullName
            foreach ($k in @('summary', 'confidence', 'detail', 'evidence')) {
                if (-not $fm[$k]) { $o.fieldIssues += ("{0}: 缺 {1}" -f $f.Name, $k) }
            }
            if ($f.Name.StartsWith('v-') -and $fm['confidence'] -ne 'observed') { $o.prefixConfidenceMismatch++ }
        }
        $sess = Read-GsLedgerText (Join-Path $Dir '_sessions.md')
        $o.sessionRows = ([regex]::Matches($sess, '(?m)^\|\s*`')).Count
        $o.ok = ($o.missingInIndex.Count -eq 0 -and $o.fieldIssues.Count -eq 0 -and ($o.deadEndSection -or $o.resultFiles -eq 0))
    }
    if ($Json) { return (ConvertTo-Json -InputObject $o -Depth 5 -Compress) }
    return [pscustomobject]$o
}

function Repair-GsIndex {
    <# 补 INDEX 缺失行（摘要取 frontmatter summary）+ 确保「## 已失效 / 别再搜」节存在；保留已有行 #>
    param([string]$Dir)
    $Dir = Get-GsLedgerDir $Dir
    if (-not (Test-Path -LiteralPath $Dir)) { throw "ledger dir not found: $Dir" }
    Enter-GsLedgerLock -Dir $Dir
    try {
        $idxPath = Join-Path $Dir 'INDEX.md'
        $idx = Read-GsLedgerText $idxPath
        if (-not $idx) { $idx = "# .github/searches/ 索引`n`n| 文件 | 一句话结论 |`n|---|---|`n" }
        $seenText = $idx
        $files = @(Get-ChildItem -LiteralPath $Dir -File -Filter '*.md' |
            Where-Object { $_.Name -notin @('INDEX.md', '_sessions.md', 'README.md') } | Sort-Object Name)
        $addRows = @()
        foreach ($f in $files) {
            if ($seenText.IndexOf($f.Name, [StringComparison]::OrdinalIgnoreCase) -ge 0) { continue }
            $fm = Get-GsFrontMatter $f.FullName
            $sum = [string]$fm['summary']
            if (-not $sum) { $sum = '(缺 summary)' }
            $sum = (($sum -replace '\s+', ' ').Trim()) -replace '\|', '\|'
            if ($sum.Length -gt 150) { $sum = $sum.Substring(0, 150) + '…' }
            $addRows += "| [``$($f.Name)``]($($f.Name)) | $sum |"
            $seenText = $seenText + "`n" + $f.Name
        }
        $lines = @($idx -split "`r?`n")
        $deIdx = -1
        for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s*已失效') { $deIdx = $i; break } }
        if ($deIdx -ge 0) {
            $before = Get-GsSlice $lines 0 $deIdx
            $after = Get-GsSlice $lines $deIdx $lines.Count
        } else {
            $before = $lines
            $after = @('', '## 已失效 / 别再搜', '', '| 查询 / 说法 | 为什么 |', '|---|---|')
        }
        while ($before.Count -gt 0 -and [string]$before[$before.Count - 1] -eq '') { $before = Get-GsSlice $before 0 ($before.Count - 1) }
        $newLines = @($before) + @($addRows) + @('') + @($after)
        Write-GsUtf8Atomic $idxPath (($newLines -join "`n").TrimEnd() + "`n")
        return [pscustomobject]@{ added = $addRows.Count; dir = $Dir; deadEndSection = $true }
    } finally { Exit-GsLedgerLock }
}

function Add-GsDeadEndRows {
    <# 内部（无锁）：往「## 已失效 / 别再搜」追加行，返回新增行数 #>
    param([string]$Dir, [string[]]$DeadEnd, [string]$Reason = '')
    $idxPath = Join-Path $Dir 'INDEX.md'
    $idx = Read-GsLedgerText $idxPath
    if (-not $idx) { $idx = "# .github/searches/ 索引`n`n| 文件 | 一句话结论 |`n|---|---|`n" }
    $lines = @($idx -split "`r?`n")
    $deIdx = -1
    $changed = $false
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s*已失效') { $deIdx = $i; break } }
    if ($deIdx -lt 0) {
        $lines = @($lines) + @('', '## 已失效 / 别再搜', '', '| 查询 / 说法 | 为什么 |', '|---|---|')
        for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s*已失效') { $deIdx = $i; break } }
        $changed = $true
    }
    $hasHeader = $false
    $lim = [Math]::Min($lines.Count, $deIdx + 6)
    for ($i = $deIdx + 1; $i -lt $lim; $i++) { if ($lines[$i] -match '^\|\s*-+') { $hasHeader = $true; break } }
    if (-not $hasHeader) {
        $tailPart = Get-GsSlice $lines ($deIdx + 1) $lines.Count
        $lines = (Get-GsSlice $lines 0 ($deIdx + 1)) + @('', '| 查询 / 说法 | 为什么 |', '|---|---|') + $tailPart
        $changed = $true
    }
    $existing = ($lines -join "`n")
    $added = 0
    foreach ($d in $DeadEnd) {
        if (-not $d) { continue }
        if ($existing.IndexOf($d, [StringComparison]::OrdinalIgnoreCase) -ge 0) { continue }
        $lines += ("| ``$d`` | $Reason |")
        $added++
        $changed = $true
    }
    if ($changed) { Write-GsUtf8Atomic $idxPath ((((@($lines) -join "`n").TrimEnd())) + "`n") }
    return $added
}

function Gs-Dump {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Slug,
        [string]$Summary,
        [string]$Detail,
        [string]$Evidence,
        [string]$Index,
        [ValidateSet('observed', 'inferred')][string]$Confidence,
        [string[]]$Queries = @(),
        [string]$Dir,
        [switch]$Update,
        [string[]]$DeadEnd = @(),
        [string]$DeadEndReason = '',
        [switch]$Close
    )

    $Dir = Get-GsLedgerDir $Dir
    $msgs = New-Object System.Collections.Generic.List[string]
    Enter-GsLedgerLock -Dir $Dir
    try {
        if (-not (Test-Path -LiteralPath $Dir)) { New-Item -ItemType Directory -Force -Path $Dir | Out-Null }

        if (-not $PSBoundParameters.ContainsKey('Confidence')) {
            $Confidence = if ($Slug -match '^v-') { 'observed' } else { 'inferred' }
        }

        $readme = Join-Path $Dir 'README.md'
        if (-not (Test-Path -LiteralPath $readme)) {
            $readmeText = @'
# .github/searches/ — 外部检索结论台账（github-search + playwright-cli 共用）

四字段格式同 fact/_TEMPLATE.md：summary / confidence / detail / evidence；一条结论一个文件 <v|q|x>-<slug>.md。
confidence: observed = 本机跑到/亲眼看到；inferred = 文档读到/推断。前缀是判断：v 可行 / q 存疑 / x 封路。

- INDEX.md：一行一条结论摘要；末尾「## 已失效 / 别再搜」表。
- _sessions.md：查询串 | type | 结果数 | slug；日期节倒序。
- 工具：dot-source ~/.agents/skills/research.ps1 后用 Gs-Search/Gs-Read/Gs-Pages/Pws-Search/Pws-Read；
  落盘 Gs-Dump（-Update 修订、-DeadEnd 记失效查询、-Close 收尾）；查重 Get-GsLedgerMatch；
  校验 Test-GsLedger；补索引 Repair-GsIndex。
- 本项目做法归 fact/；这里只记外部事实。
'@
            Write-GsUtf8Atomic $readme (($readmeText -replace "`r`n", "`n").TrimEnd() + "`n")
        }

        if ($Slug -ne '-' -and $Slug -ne '') {
            if (-not ($Summary -and $Detail -and $Evidence)) {
                throw '生成结论文件需要 -Summary / -Detail / -Evidence 三个字段'
            }
            $file = Join-Path $Dir ("$($Slug).md")
            if ((Test-Path -LiteralPath $file) -and -not $Update) {
                $msgs.Add("[=] 结论文件已存在（未 -Update，跳过）: $file")
            } else {
                $body = @"
---
summary: $(ConvertTo-GsYamlScalar $Summary)
confidence: $Confidence
detail: $(ConvertTo-GsYamlScalar $Detail)
evidence: $(ConvertTo-GsYamlScalar $Evidence)
---

见 [``../INDEX.md``](../INDEX.md)。
"@
                Write-GsUtf8Atomic $file (($body -replace "`r`n", "`n").TrimEnd() + "`n")
                $msgs.Add("[+] 结论文件: $file")
            }

            $idxPath = Join-Path $Dir 'INDEX.md'
            $idx = Read-GsLedgerText $idxPath
            if (-not $idx) { $idx = "# .github/searches/ 索引`n`n| 文件 | 一句话结论 |`n|---|---|`n" }
            $rowSrc = if ($Index) { $Index } else { [string]$Summary }
            $rowDesc = [string]$rowSrc -replace '\|', '\|'
            $row = "| [``$($Slug).md``]($($Slug).md) | $rowDesc |"
            $lines = @($idx -split "`r?`n")
            $hitAt = -1
            for ($i = 0; $i -lt $lines.Count; $i++) {
                if ($lines[$i] -match ('^\|[^|]*' + [regex]::Escape("$($Slug).md"))) { $hitAt = $i; break }
            }
            if ($hitAt -ge 0) {
                if ($Update) {
                    $lines[$hitAt] = $row
                    Write-GsUtf8Atomic $idxPath ((($lines -join "`n").TrimEnd()) + "`n")
                    $msgs.Add("[+] INDEX 更新: $Slug")
                } else { $msgs.Add('[=] INDEX 已有该行（未 -Update，跳过）') }
            } else {
                $failIdx = -1
                for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s*已失效') { $failIdx = $i; break } }
                if ($failIdx -ge 0) {
                    $insertAt = $failIdx
                    while ($insertAt -gt 0 -and $lines[$insertAt - 1].Trim() -eq '') { $insertAt-- }
                    $lines = (Get-GsSlice $lines 0 $insertAt) + $row + (Get-GsSlice $lines $insertAt $lines.Count)
                } else {
                    $tailLines = @($lines)
                    while ($tailLines.Count -gt 0 -and [string]$tailLines[$tailLines.Count - 1] -eq '') { $tailLines = Get-GsSlice $tailLines 0 ($tailLines.Count - 1) }
                    $lines = @($tailLines) + $row
                }
                Write-GsUtf8Atomic $idxPath ((($lines -join "`n").TrimEnd()) + "`n")
                $msgs.Add("[+] INDEX 增行: $Slug")
            }
        }

        # 新台账自动建「## 已失效 / 别再搜」节，省掉 Test-GsLedger ok=false 后再 Repair 的一步
        $null = Add-GsDeadEndRows -Dir $Dir -DeadEnd @()

        if ($Queries.Count -gt 0) {
            $slugForRow = if ($Slug -ne '-') { $Slug } else { '' }
            $n = Update-GsSessionsFile -Dir $Dir -Rows $Queries -Slug $slugForRow
            $msgs.Add("[+] _sessions 追加 $n 行")
        }

        if ($DeadEnd.Count -gt 0) {
            $n = Add-GsDeadEndRows -Dir $Dir -DeadEnd $DeadEnd -Reason $DeadEndReason
            $msgs.Add("[+] 已失效表 +$n 行")
        }
    } finally { Exit-GsLedgerLock }

    if ($Close) {
        try {
            if (-not (Get-Command Pwc-Done -ErrorAction SilentlyContinue)) {
                $p = Join-Path $env:USERPROFILE '.agents\skills\playwright-cli\pwc.ps1'
                if (Test-Path -LiteralPath $p) { . $p }
            }
            if (Get-Command Pwc-Done -ErrorAction SilentlyContinue) {
                Pwc-Done -Quiet -Fast | Out-Null
                $msgs.Add('[+] Pwc-Done -Fast')
            }
        } catch { $msgs.Add('[warn] Pwc-Done: ' + $_.Exception.Message) }
    }
    return ($msgs -join [Environment]::NewLine)
}

if ($MyInvocation.InvocationName -ne '.') {
    Write-Output "gs_dump.ps1: 用法 -> . `"$PSCommandPath`"; Gs-Dump -Slug <slug> -Summary ... -Detail ... -Evidence ... -Index ... [-Queries @('q|type|n')] [-Update] [-DeadEnd @('...')] [-Close]"
}
