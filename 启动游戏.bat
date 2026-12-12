@echo off
setlocal EnableExtensions DisableDelayedExpansion

rem Resolve the project from this script's own directory.
for %%I in ("%~dp0.") do set "PROJECT_DIR=%%~fI"
set "GODOT=C:\Dev\etc\Godot_v4.7.1-rc1_mono_win64\Godot_v4.7.1-rc1_mono_win64.exe"
set "GAME_PROJECT=%PROJECT_DIR%"

if not exist "%PROJECT_DIR%\project.godot" (
  echo [ERROR] Godot project not found: "%PROJECT_DIR%\project.godot"
  pause
  exit /b 1
)

if not exist "%GODOT%" (
  echo [ERROR] Godot GUI not found: "%GODOT%"
  pause
  exit /b 1
)

set "RUNNING_PIDS="
rem Match an exact --path in engine arguments only. Editors and test scripts may share that path.
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "$p = $env:GAME_PROJECT; $ids = foreach ($proc in (Get-CimInstance Win32_Process)) { if ($proc.Name -notlike 'Godot*.exe' -or -not $proc.CommandLine) { continue }; $argsLine = ($proc.CommandLine -split '\s+--\s+', 2)[0]; if ($argsLine -match '(?:^|\s)(?:--(?:editor|project-manager|headless|import|script|check-only|display-driver(?:=|\s+)headless)|-[eps])(?=\s|$)') { continue }; if ($argsLine -match '(?:^|\s)--path(?:=|\s+)(?:\x22([^\x22]+)\x22|(\S+))') { $dir = ($Matches[1] + $Matches[2]).Replace('/', '\').TrimEnd('\'); if ($dir -eq $p) { $proc.ProcessId } } }; $ids -join ' '"`) do (
  set "RUNNING_PIDS=%%P"
)

if defined RUNNING_PIDS (
  echo [INFO] A Godot game already targets this project: %RUNNING_PIDS%
  echo [INFO] Existing processes were left running; launch canceled.
  exit /b 0
)

echo [INFO] Starting Godot game:
echo        "%GODOT%"
echo        --path "%PROJECT_DIR%"
start "" "%GODOT%" --path "%PROJECT_DIR%"
if errorlevel 1 (
  echo [ERROR] Failed to start Godot.
  exit /b 1
)
echo [INFO] Godot game launch requested.
exit /b 0
