@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM Resolve the script directory without a trailing backslash.
REM Node.js on Windows treats a backslash before a closing quote as an escaped quote.
for %%I in ("%~dp0.") do set "PROJECT_DIR=%%~fI"
set "STARTER_HOME=%CLAUDE_STARTER_HOME%"
if not defined STARTER_HOME set "STARTER_HOME=D:\Dev\tools\project-manager"

where node >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Node.js not on PATH. Open a fresh PowerShell and check: node --version
  pause
  exit /b 1
)
where claude >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Claude Code not on PATH. Check: claude --version
  pause
  exit /b 1
)

set "PM_ARGS="
if exist "%STARTER_HOME%\bootstrap.cjs" (
  node "%STARTER_HOME%\bootstrap.cjs" "%PROJECT_DIR%"
  if errorlevel 1 goto :blocked
  for /f "usebackq delims=" %%A in (`node "%STARTER_HOME%\launch-args.cjs" "%PROJECT_DIR%" --with-settings`) do set "PM_ARGS=%%A"
) else (
  echo [NOTE] Starter not found at %STARTER_HOME%; memory hooks only, no toolkit skills.
  REM Hooks normally come from .claude\settings.json; --settings only covers an unmerged project.
  findstr /c:"auto-memory.cjs" "%PROJECT_DIR%\.claude\settings.json" >nul 2>&1
  if errorlevel 1 if exist "%PROJECT_DIR%\.claude\auto-memory.settings.json" set PM_ARGS=--settings "%PROJECT_DIR%\.claude\auto-memory.settings.json"
)
cd /d "%PROJECT_DIR%"
if errorlevel 1 exit /b 1

echo ===========================================================
echo  CLAUDE CODE + PROJECT AUTO MEMORY
echo  Project: %CD%
echo  No automatic git commit, push, pull, merge or deploy.
echo ===========================================================
echo.
call claude %PM_ARGS%
set "CLAUDE_EXIT=%ERRORLEVEL%"

if exist "%CD%\.claude\hooks\auto-memory.cjs" (
  node "%CD%\.claude\hooks\auto-memory.cjs" launcher-exit <nul
)
echo.
echo Session ended. Code: %CLAUDE_EXIT%
echo Technical snapshot saved locally; semantic notes are in docs\AI-HANDOFF.md.
echo GitHub sync happens only when you commit and push.
pause
exit /b %CLAUDE_EXIT%

:blocked
echo [BLOCKED] Project was not prepared. No files were overwritten; see the message above.
pause
exit /b 1
