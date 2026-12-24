#Requires -Version 5.1
<#
.SYNOPSIS
    把一次 github-search / playwright-cli 的外部结论和查询串一次性落盘到 <cwd>/.github/searches/。

.DESCRIPTION
    写三处（省掉手拼四字段 + 表格行的成本）：
      1) <dir>/<slug>.md       四字段结论文件（-Slug - 时跳过）
      2) <dir>/_sessions.md    追加「查询串 | type | 结果数」到当天小节（日期节倒序）
      3) <dir>/INDEX.md        在表尾、"已失效 / 别再搜"之前插一行摘要

    幂等：结论文件已存在就不覆盖；INDEX 已有同样的 slug 行就不重复加。

.PARAMETER Slug
    结论文件名（不含 .md），惯例 <x|q|v>-<英文短横线主题>。
    传 '-' 表示只写 _sessions.md，不生成结论文件、不动 INDEX。

.PARAMETER Summary / -Detail / -Evidence
    四字段中的三个。

.PARAMETER Confidence
    observed = 本机实跑得来；inferred = 从外部材料读到、本机未复现（默认）。
    与文件名前缀对应：v- 用 observed，q- / x- 用 inferred。

.PARAMETER Index
    INDEX 表里那行的摘要。

.PARAMETER Queries
    字符串数组，每项形如 '查询串|type|结果数'，例如
        'nanohttpd in:name|repositories|121'
    playwright-cli 的页面结论可省略本参数，只写结论文件与 INDEX。

.PARAMETER Dir
    台账目录，默认 <cwd>/.github/searches。

.EXAMPLE
    Gs-Dump -Slug q-pvz2-foo `
            -Summary "NanoHttpd 能内嵌但需新类" `
            -Detail "触发条件是……。来源是……。做法是……。试过但不行：① …" `
            -Evidence "https://github.com/search?q=nanohttpd+in%3Aname&type=repositories → 121" `
            -Index "进程内 HTTP 服务器都要新类" `
            -Queries @('nanohttpd in:name|repositories|121')

.EXAMPLE
    # 只补查询串，不建文件
    Gs-Dump -Slug - -Queries @('android fake server|repositories|38')

.EXAMPLE
    # playwright-cli 的页面结论（不传 Queries，不写 _sessions）
    Gs-Dump -Slug v-example-pw-wait `
            -Summary "example.com 是静态页" `
            -Detail "触发条件是……。来源是……。做法是……" `
            -Evidence "https://example.com → 标题 Example Domain" `
            -Index "example.com 静态页" -Confidence observed
#>
function Gs-Dump {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Slug,
        [string]$Summary,
        [string]$Detail,
        [string]$Evidence,
        [string]$Index,
        [ValidateSet('observed', 'inferred')][string]$Confidence = 'inferred',
        [string[]]$Queries = @(),
        [string]$Dir
    )

    $utf8 = New-Object System.Text.UTF8Encoding($false)
    function Write-Utf8([string]$Path, [string]$Text) {
        [System.IO.File]::WriteAllText($Path, $Text, $utf8)
    }
    # fact/_spec.json 形状：值里禁止半角「冒号+空格」与开头反引号，否则 YAML plain scalar 断行
    function Repair-Field([string]$v) {
        if ($null -eq $v) { return $v }
        $x = $v -replace ': ', '：'
        while ($x.StartsWith('`')) { $x = $x.Substring(1) }
        return $x
    }
    $Summary = Repair-Field $Summary
    $Detail = Repair-Field $Detail
    $Evidence = Repair-Field $Evidence
    function Format-GsQueryRow([string]$q) {
        # 查询串本身可能含 '|'（正则或 in:name|in:desc），从右往左取 type 与结果数
        $p = $q -split '\|'
        if ($p.Count -ge 3) {
            $cnt = $p[$p.Count - 1]; $typ = $p[$p.Count - 2]
            $qs = ($p[0..($p.Count - 3)] -join '|')
        } else {
            $qs = $q; $typ = ''; $cnt = ''
        }
        return "| ``$qs`` | $typ | $cnt |"
    }

    if (-not $Dir) { $Dir = Join-Path (Get-Location) '.github/searches' }
    if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Force -Path $Dir | Out-Null }

    $today = Get-Date -Format 'yyyy-MM-dd'

    # ---------- 1) 结论文件 ----------
    if ($Slug -ne '-' -and $Slug -ne '') {
        if (-not ($Summary -and $Detail -and $Evidence)) {
            throw "生成结论文件需要 -Summary / -Detail / -Evidence 三个字段"
        }
        $file = Join-Path $Dir ("$Slug.md")
        if (Test-Path $file) {
            Write-Output "[=] 结论文件已存在，跳过: $file"
        } else {
            $body = @"
---
summary: $Summary
confidence: $Confidence
detail: $Detail
evidence: $Evidence
---

见 [`../INDEX.md`](../INDEX.md)。
"@
            Write-Utf8 $file ($body + "`n")
            Write-Output "[+] 结论文件: $file"
        }

        # ---------- 3) INDEX ----------
        $idx = Join-Path $Dir 'INDEX.md'
        if (-not (Test-Path $idx)) {
            Write-Utf8 $idx "# .github/searches/ 索引`n`n| 文件 | 一句话结论 |`n|---|---|`n"
        }
        $lines = [System.IO.File]::ReadAllText($idx, $utf8) -split "`r?`n"
        if ($lines -match [regex]::Escape("($Slug.md)")) {
            Write-Output "[=] INDEX 已有该行，跳过"
        } else {
            $row = "| [``$Slug.md``]($Slug.md) | $Index |"
            # 插在「已失效 / 别再搜」之前；没有该节就追加到末尾
            $failIdx = -1
            for ($i = 0; $i -lt $lines.Count; $i++) {
                if ($lines[$i] -match '^##\s*已失效') { $failIdx = $i; break }
            }
            if ($failIdx -ge 0) {
                # 回退到最后一行的位置，跳过已失效节前的空行
                $insertAt = $failIdx
                while ($insertAt -gt 0 -and $lines[$insertAt - 1].Trim() -eq '') { $insertAt-- }
                $lines = $lines[0..($insertAt - 1)] + $row + $lines[$insertAt..($lines.Count - 1)]
            } else {
                # 追加到末尾，但先去掉尾部空行，否则会插在空行之后、把表格断开
                $body = ($lines -join "`n").TrimEnd()
                $lines = @($body -split "`n") + $row
            }
            Write-Utf8 $idx (($lines -join "`n").TrimEnd() + "`n")
            Write-Output "[+] INDEX 增行: $Slug"
        }
    }

    # ---------- 2) _sessions ----------
    if ($Queries.Count -gt 0) {
        $sess = Join-Path $Dir '_sessions.md'
        if (-not (Test-Path $sess)) {
            Write-Utf8 $sess "# 检索会话`n"
        }
        $text = [System.IO.File]::ReadAllText($sess, $utf8)
        $head = "## $today"

        if ($text -match [regex]::Escape($head)) {
            # 当天小节已存在：把行追加到该小节末尾（下一个 ## 之前）
            $lines = $text -split "`r?`n"
            $start = -1
            for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq $head) { $start = $i; break } }
            $end = $lines.Count
            for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^##\s') { $end = $i; break } }
            # 退掉小节尾部的空行
            $tail = $end
            while ($tail -gt $start + 1 -and $lines[$tail - 1].Trim() -eq '') { $tail-- }
            $seen = @{}
            for ($i = $start + 1; $i -lt $tail; $i++) { $seen[$lines[$i]] = $true }
            $new = @()
            foreach ($q in $Queries) {
                $row = Format-GsQueryRow $q
                if (-not $seen.ContainsKey($row)) { $seen[$row] = $true; $new += $row }
            }
            $lines = $lines[0..($tail - 1)] + $new + $lines[$tail..($lines.Count - 1)]
            Write-Utf8 $sess (($lines -join "`n").TrimEnd() + "`n")
            Write-Output "[+] _sessions 追加 $($Queries.Count) 行（合并进已有 $today 节）"
        } else {
            # 新建当天小节：日期节倒序，插在最上面
            $block = @("", $head, "", "| 查询串 | type | 结果数 |", "|---|---|---|")
            $seenNew = @{}
            foreach ($q in $Queries) {
                $row = Format-GsQueryRow $q
                if (-not $seenNew.ContainsKey($row)) { $seenNew[$row] = $true; $block += $row }
            }
            $firstSection = $text.IndexOf("`n## ")
            if ($firstSection -ge 0) {
                $before = $text.Substring(0, $firstSection).TrimEnd()
                $after = $text.Substring($firstSection + 1)
                $text = $before + "`n" + ($block -join "`n") + "`n`n" + $after
            } else {
                $text = $text.TrimEnd() + "`n" + ($block -join "`n") + "`n"
            }
            Write-Utf8 $sess $text
            Write-Output "[+] _sessions 新建 $today 节（倒序置顶），$($Queries.Count) 行"
        }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    # 直接执行文件时给一句提示，不自动跑（参数是调用方决定的）
    Write-Output "gs_dump.ps1: 用法 -> . `"$PSCommandPath`"; Gs-Dump -Slug <slug> -Summary .. -Detail .. -Evidence .. -Index .. [-Confidence observed] -Queries @('q|type|n')"
}
