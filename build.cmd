@echo off
setlocal EnableDelayedExpansion
del /q C:\madistore\build.log 2>nul
for /l %%i in (1,1,8) do (
  echo === build attempt %%i ===>> C:\madistore\build.log
  call C:\madistore\fc.cmd build apk --release --target-platform android-arm64 >> C:\madistore\build.log 2>&1
  if !errorlevel! equ 0 (
    echo BUILD_OK>> C:\madistore\build.log
    exit /b 0
  )
  echo exitcode !errorlevel!>> C:\madistore\build.log
)
exit /b 1
