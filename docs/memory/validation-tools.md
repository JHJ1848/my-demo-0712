# Validation Tools

## Owner

`game-验证工具` owns repeatable checks and evidence collection. It does not own gameplay
rules or content.

## Stable Direction

- Run Godot headless startup after any scene or project configuration change.
- Add focused `SceneTree` smoke scripts as systems gain deterministic contracts.
- Headless success proves parsing and scripted invariants, not camera framing or UI quality.
- Visual acceptance runs the game at target resolutions and records the command output or
  screenshot path with the task result.
- Offline asset tools must accept explicit paths and must not write to source assets by
  default.

## Acceptance

The baseline command is the Godot 4.7 console binary with `--headless --path <project>
--quit`. Later smoke scripts must return nonzero on invariant failure and name the failed
contract.

## Placement and save smoke tests (2026-11-12)

- `tools/smoke_placement.gd` now checks deferred material charges, exact decoration yields,
  moving without earning a second yield, and a confirmed decoration save failure that
  leaves the grid, buildings, decoration sprites, and ledger intact. Its decoration fixture
  preserves the plaza and game metadata.
- `tools/smoke_game_save.gd` checks the 10-worker start and 10 plaza housing slots, explicitly
  finishes construction and reaches town Lv.4 before upgrading, then compares saved worker IDs,
  building positions and level, inventory, resources, roads, decorations, and restored staffing.
- Both scripts pause simulation, disable auto gathering, and use a unique save file per process.
  Failures retain that file for inspection. The HUD reads its layout on startup, so use a
  separate Windows `APPDATA` for the whole process. Direct runs in the normal `APPDATA` read the
  real layout and use the default engine log directory. The scripts invoke no layout write actions.
- The visible placement run exited 0. The first save run failed only at dictionary equality.
  Its retained save had empty cargo for all 10 workers and the expected balances, including
  700 wood. Godot parses JSON numbers as floats (`Godot_Docs/classes/class_json.rst`), so the
  updated check requires the same resource keys and compares each amount exactly, reporting
  both values and types. The final visible rerun passed every assertion and exited 0.
  The HUD callback-after-free error is gone; texture/RID and ObjectDB cleanup errors remain
  at shutdown. This is a functional PASS, not an error-free process log. See
  [the final acceptance record](../change/ui-and-readiness-review-2026-11-12.md).
- Run the following from a visible terminal at the project root after the current game exits,
  since the project autoload listens on port 9090.

```powershell
$engine = 'C:\Dev\etc\Godot_v4.7.1-rc1_mono_win64\Godot_v4.7.1-rc1_mono_win64_console.exe'
$priorAppData = $env:APPDATA
$smokeAppData = Join-Path ([System.IO.Path]::GetTempPath()) ('my-demo-0712-smoke-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $smokeAppData | Out-Null
try {
    $env:APPDATA = $smokeAppData
    foreach ($script in 'smoke_placement.gd', 'smoke_game_save.gd') {
        & $engine --path $PWD.Path --script "res://tools/$script"
        Write-Host "$script exit code $LASTEXITCODE"
    }
} finally {
    $env:APPDATA = $priorAppData
}
Write-Host "Smoke data and logs: $smokeAppData"
```

## Screenshot Chain

- `tools/validate-core-scene.ps1` is the reproducible capture entry point. It copies the
  project to a temporary directory (excluding `.git`, `.godot`, `.codex`, and `artifacts`),
  then runs editor import, headless runtime, and a windowed Godot `--write-movie` capture.
- Each stage has a timeout, redirected logs, process-tree cleanup, and a nonzero failure
  path. Movie frames are validated before an atomic publish, so a failed run cannot replace
  an existing screenshot. Temporary copies are removed unless `-KeepTemp` is supplied.
- Verified command (PowerShell):
  `powershell -NoProfile -ExecutionPolicy Bypass -File tools/validate-core-scene.ps1 -OutputPath artifacts/screenshots/core-scene-1280x720.png`
- Verified result on 2026-07-12: exit code `0`; PNG `1280x720`, `67801` bytes, `2327`
  full-image colors, luminance range `17.526-255`, and non-background ratio `0.820615`.
  An independent Luna/Max read-only review confirmed visible terrain, brown grid/road
  boundary, three building classes, flag/crate decorations, shadows, and the current
  construction/blueprint animation frame.

## Failed Capture Methods

- `PrintWindow` produced a uniformly dark image and is not an acceptance path.
- `CopyFromScreen` timed out in this environment.
- Computer Use against the editor's embedded game view also produced no independent game
  window; the editor remained a single Godot process and the embedded view was a black
  placeholder. Do not treat that result as a valid screenshot.

## Reuse and Risks

- For a second viewport, reuse the same script with explicit `-Width`, `-Height`, and a
  separate `-OutputPath`; keep the source scene unchanged and compare the same pixel and
  visual contracts.
- A single movie frame proves the rendered state at capture time, not animation over time.
  The current scene's autoplay/loop configuration was checked separately; multi-frame
  capture should be used when temporal evidence is required.
- The user-owned Godot editor may remain open after validation. The script cleans all
  child/temp Godot processes; close the editor separately when a zero-process workspace
  gate is required.
