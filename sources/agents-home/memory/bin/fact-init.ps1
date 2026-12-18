#Requires -Version 5.1
<#
  兼容旧入口：fact-init.ps1 -> fact init。
  规则、模板、校验全在 fact.ps1 + template/fact/_spec.json；本文件不再携带任何约定文本。
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Path = '.',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$target = (Resolve-Path $Path).Path
& (Join-Path $PSScriptRoot 'fact.ps1') -Project $target init
exit $LASTEXITCODE