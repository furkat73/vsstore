@echo off
setlocal EnableDelayedExpansion
del /q C:\madistore\test.log 2>nul
for /l %%i in (1,1,6) do (
  echo === attempt %%i ===>> C:\madistore\test.log
  call C:\madistore\fc.cmd test >> C:\madistore\test.log 2>&1
  if !errorlevel! equ 0 (
    echo TEST_OK>> C:\madistore\test.log
    exit /b 0
  )
  echo exitcode !errorlevel!>> C:\madistore\test.log
)
exit /b 1
