@echo off
rem fact entry point, global (this dir is on PATH).
rem Two separate powershell calls: fix BOM, then -File so args pass as native args
rem (embedding "%*" inside -Command breaks on non-ASCII paths).
setlocal
set "PSModulePath="
set "PS1=%~dp0fact.ps1"
if not exist "%PS1%" goto nofile
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p='%PS1%'; $b=[System.IO.File]::ReadAllBytes($p); if(-not($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)){ $t=[System.IO.File]::ReadAllText($p,[System.Text.Encoding]::UTF8); [System.IO.File]::WriteAllText($p,$t,(New-Object System.Text.UTF8Encoding($true))); Write-Host '[fix] BOM added' }"
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
set "RC=%ERRORLEVEL%"
exit /b %RC%
:nofile
echo fact.ps1 not found: %PS1%
exit /b 1