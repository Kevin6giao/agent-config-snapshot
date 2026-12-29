#Requires -Version 5.1
# research.ps1 — 外部取证工作流唯一入口（github-search + playwright-cli）
# dot-source 一次，拿到全部函数：
#   . "$env:USERPROFILE\.agents\skills\research.ps1"
# 通道: Gs-Search / Gs-Read / Gs-Pages / Gs-SelfTest / Pws-Search / Pws-Read / Pws-SelfTest / Pwc-*
# 台账: Get-GsLedgerMatch / Add-GsSessionRows / Gs-Dump / Test-GsLedger / Repair-GsIndex
if ($MyInvocation.InvocationName -ne '.') {
    Write-Output "dot-source 本文件: . `"$PSCommandPath`""
    return
}
$__skillRoot = $PSScriptRoot
. (Join-Path $__skillRoot 'github-search\gs_net.ps1')     # 自动 dot-source playwright-cli\pwc.ps1
. (Join-Path $__skillRoot 'github-search\gs_dump.ps1')
. (Join-Path $__skillRoot 'playwright-cli\pws.ps1')
Remove-Variable __skillRoot -ErrorAction SilentlyContinue
