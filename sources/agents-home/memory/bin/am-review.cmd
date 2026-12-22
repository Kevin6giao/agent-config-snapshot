@echo off
rem Scheduled auto-review: promote observed+complete pending drafts into global memory.
"D:\tools\node 22\node.exe" --no-warnings "%~dp0am.mjs" review --quiet
