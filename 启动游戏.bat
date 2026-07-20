@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem Resolve the project from this script's own directory.
for %%I in ("%~dp0.") do set "PROJECT_DIR=%%~fI"
set "GODOT=C:\Dev\etc\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64.exe"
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
for /f "usebackq delims=" %%P in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$project = [IO.Path]::GetFullPath($env:GAME_PROJECT); $projectName = [regex]::Match((Get-Content -Raw (Join-Path $project 'project.godot')), 'config/name=\x22([^\x22]+)\x22').Groups[1].Value; foreach ($process in (Get-CimInstance Win32_Process)) { if ($process.Name -like 'Godot*') { $target = $process.CommandLine -and $process.CommandLine -match [regex]::Escape($project); if (-not $target -and -not $process.CommandLine) { $window = Get-Process -Id $process.ProcessId -ErrorAction SilentlyContinue; $target = $window -and $window.MainWindowTitle -like ('*' + $projectName + '*DEBUG*') }; if ($target) { $process.ProcessId } } }"`) do (
  set "RUNNING_PIDS=!RUNNING_PIDS! %%P"
)

if defined RUNNING_PIDS (
  echo [INFO] A Godot process already targets this project:%RUNNING_PIDS%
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
