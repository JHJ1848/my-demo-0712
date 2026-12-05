# Validation Tools

## Owner

`game-验证工具` owns repeatable checks and evidence collection. It does not own gameplay
rules or content.

## 小镇实机对照

角色动作、角色详情、自动建镇与读档沿用同一套独立存档复验。记录里附有可执行烟测入口、修复前后的同路线抽样和下一轮的通过条件。[2026-12-02 实机巡检](../change/validation-tools/2026-12-02_小镇实机巡检.md)

## 资源物流与调度回归（2026-12-02）

八个已有入口在 Godot 4.7.1 RC1 无窗口模式下共通过 489 项断言。每个进程使用独立临时 `APPDATA`、`LOCALAPPDATA` 和 `user://`，以 `--headless --audio-driver Dummy --path <隔离工程> --script res://tools/<脚本>.gd` 启动。以下记录对应本轮[资源物流与调度约定](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)。

| 验收入口 | 通过 | 核对内容 |
| --- | ---: | --- |
| `smoke_game_save` | 91 | 从旧农场和仓库工地读档，工人完成施工、升级和 10 木分仓订单。再次读档后逐项核对资源、建筑、道路、工人和装饰。 |
| `smoke_game_save_slots` | 59 | 覆盖坏槽、异步存盘、覆写、重启保槽和散料堆。旧档无运单的 4 份果实随工人回广场，新档工人携带的 10 石恢复原运单并送到加工厂工地。 |
| `smoke_foundation_loop` | 207 | 从零木石板和十名工人开局，同时使用自主采集和额外手动标记。验证在途重载、两页真实建造卡、住宅→加工厂→矿井、十批 2 木制 1 板、矿种选择及实际卸货、40 木运抵后住宅升至 2 级。 |
| `smoke_marked_resource_collection` | 31 | 有限来源按剩余量分配背包，取消单个标记后保留已采货物，另一个手动标记继续交付。 |
| `smoke_kitchen_fruit_flow` | 31 | 经正式读档恢复旧厨房，核对两个工位的果树预约、厨房卸货与加工、取消返仓和拆除后散料回收。 |
| `smoke_town_automation` | 31 | 验证固定种子 480 个木石点的占地、标记、居民任务、解锁和 223 点旧地图的恢复。旧档的采集关闭字段不再控制派工。 |
| `smoke_town_task_priority` | 13 | 验证可执行工种的名额、认领失败后的重选、工位确认及实际库存从 119 木经两趟运回增至 144 木。 |
| `smoke_placement` | 26 | 清场时 21 木、10 石留在散料堆，广场余额保持原值。覆盖放置与移动坐标、重复清场、读档及落盘失败回滚。 |

守恒检查分别读取天然点余量、工人背包、厂内库存、广场余额和累计收支。同期自主采集可增加总量，搬运只改变货物位置。存档槽按 JSON 的数值和结构核对整张运单，包括来源、目的地、阶段及背包。

八个进程均以 0 退出。放置用例故意用文件充当保存目录，引擎产生一次预期的 `open_temp_failed`，随后核对占地、装饰、散料和账本回滚。最终日志没有脚本异常或退出时的资源泄漏报告。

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

## Foundation loop smoke (2026-11-29)

- `tools/smoke_foundation_loop.gd` uses the real Main scene, generated resource nodes,
  collection actions, worker simulation, construction delivery and production selection.
  It checks the zero-stock start, manual marking, cargo conservation, a save/reload during
  wood transport, exact building costs, completion prerequisites, 2 wood to 1 plank, mine
  recipes and persistence. After building the mine, it collects another real tree and
  invokes the residence detail upgrade button, checking level 2 and an exact 40-wood debit.
  The legacy economy fixture is separate from the resource loop.
- The smoke uses the actual build tabs to check that 基础 shows `[0]` and 生产 shows
  `[13, 10]`. It presses each visible card in its own tab before placing the building.
  `BuildTabRail` must expose only `base` and `production` in that order, so a legacy
  tab with no cards cannot pass on category content alone.
- The independent default-path check creates old-path and old-slot copies inside the
  isolated user directory. It checks that the new default creates only a plaza and preserves
  those copies byte for byte, and that old indices and the old slot remain readable.
- Each wait is limited to 6,000 worker steps of 0.2 seconds. The script has a 120-second
  wall-clock watchdog and returns nonzero on assertion failure. It retains its test save.
- This dispatch explicitly authorizes bounded headless checks with isolated `APPDATA`.
  Run from the repository root with the registered Godot console binary, `--headless
  --audio-driver Dummy --path <project> --script res://tools/smoke_foundation_loop.gd`.
  Set `APPDATA` to a new temporary directory before starting the process and restore the
  caller's environment afterwards. The real user directory is outside this test's scope.
- The optional user argument `-- --capture-foundation` is for the coordinating chat's
  visible run. It uses the real build-card and selector rectangles to open cost and recipe
  UI, then writes `artifacts/screenshots/foundation-gathering.png`,
  `artifacts/screenshots/foundation-plank-cost.png` and
  `artifacts/screenshots/foundation-mine-recipes.png` from the real project viewport.
  It keeps simulation advancement under script control. Gathering capture waits for the
  drawer animation to finish and the full inspection rectangle to enter the viewport.
  The mine selector must have
  a stable rectangle before the click. Key navigation and confirmation enter through
  the root window in the same frame so the embedded menu receives them and the row
  focus stays on the intended option. The list screenshot requires coal selected.
- With the final assets imported, the isolated headless smoke passed 200 checks and
  the 1980×1080 foreground capture passed 216 checks, both with zero failures. The
  foreground log is `capture-1904c73701c44bdda3fd3002d5923bb4/engine.log`. It confirms
  the full [marked-tree panel](../../artifacts/screenshots/foundation-gathering.png),
  [mine plank cost](../../artifacts/screenshots/foundation-plank-cost.png), and
  [open recipe list with coal selected](../../artifacts/screenshots/foundation-mine-recipes.png).
  These counts precede the visible-tab assertion added after the screenshots revealed
  three legacy empty tabs.
- Before the UI fix, the new assertion was the only failure in the isolated smoke
  (200 passed, exit 1). It reported `base`, `production`, `storage`, `trade`, and
  `decoration` as visible.
- The coordinating chat also verified the normal 1000×720 player window using the
  mouse. All three mining recipes switched successfully, iron stock rose from 2 to 4,
  double-clicking a tree marked it for collection, and the plaza and sawmill each
  displayed their plank icon. See the [narrow mine capture](../../artifacts/screenshots/foundation-mine-narrow.png).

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

## Inspection Panel Vector UI Smoke Contracts

- `tools/smoke_inspection_layout.gd`: verifies the vector inspection panel geometry (382x442),
  dynamic industrial frame drawing, and Flat button skinning without static texture dependencies.
- `tools/smoke_inspection_alignment.gd`: verifies row slot allocation (`STATUS_KEYS`), value label
  overrun protection, and object-pooled inventory cells (checking `icon.visible` rather than node
  presence). Both scripts pass headless execution cleanly.
