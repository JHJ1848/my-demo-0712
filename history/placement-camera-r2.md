# R2 放置体验修复：落点 / 相机 / 建筑卡成本

日期：2026-07-17 · 模块：game-核心流程 + game-视角相机

## 背景与接手时状态

R1 验收发现三问题（证据见任务书：点击 (550,300) 放置却落在屏幕另一头、两次启动相机分别 (0,949.5) 与 (-4160,0)、卡片无成本）。接手时工作区已含上一轮未完成的半成品修改：

- `_placement_origin_for_screen`（screen→origin 单一换算入口）与 `camera.focus_world_position` 锚定已存在于 `src/main.gd`，但未经验证；
- `_ready` 第 73-74 行已连接并调用 `_refresh_card_affordability`，**函数本体不存在** → `connect` 失败且 `_ready` 在第 74 行运行时报错中断（`_exit_build_mode()` 与加载完成打印均不执行）。

## P0 放置落点与点击位置脱节

**根因**（对照旧证据复原）：旧路径的预览落点基于 `_process` 里的 `get_viewport().get_mouse_position()`，MCP 注入点击不含前置 mouse move，光标位置滞后/无关，导致 origin 与点击点不在同一坐标基准；且 stretch 为 canvas_items（1280×720 与窗口一致，缩放 1）并非根因。

**现状修复**（本轮验证，代码已在位）：`_place_selected` 以点击事件坐标为准，与 `_process` 预览共用 `_placement_origin_for_screen`（`src/main.gd:120`）：

```
pointer_cell = grid.world_to_cell(camera.screen_to_world(screen_position))
origin = clamp_origin(pointer_cell - footprint/2, footprint)
sprite → grid.footprint_anchor(origin, footprint)
```

**验收**：
- 探针（plan-r2）注入：点"工坊" → game_click (550,300) → `origin=(-9,-3) world=(-96,-16) 投影 screen=(544,344) delta=(-6,44) PASS`（底顶点锚定向下偏 footprint 半高 40px + 单格取整，属预期锚定偏差），扣费 700→440，截图 `r2-placement.png` 目测建筑在点击处、不被 HUD 遮挡。
- headless 交叉验证 `tools/smoke_placement.gd`：同一 `_place_selected` 链路 delta=(-6,44) 完全一致，exit 0。

## P1 相机启动位置不确定

**根因**：旧代码直接 `camera.global_position = grid.world_origin`，未清理相机内部状态（`_pan_velocity` / `_zoom_in_progress` / 导出默认 map_rect 的 `_clamp_camera_position`），首帧 clamp 目标矩形与后续 configure 的矩形不同，叠加键盘/惯性状态使落点随机。

**现状修复**（已在位并验证）：`_setup_world_grid` 先 `camera.configure_grid(world_bounds...)` 统一钳制矩形，再 `focus_world_position(grid.world_origin)`（清零平移速度与缩放状态）+ `set_zoom_level(1.0)`。

**验收**：探针两次无输入启动 12s 后均为 `cam=(0.0, 0.0) zoom=(1.0,1.0)`；`smoke_placement` 两个独立进程均断言启动 600 帧后 `==(0,0)` 且再 300 帧不漂移。

## P2 建筑卡片成本与购买力置灰（本轮实现）

- 补齐 `_refresh_card_affordability(_snapshot)`（`src/main.gd:432`）：可用性统一走 `economy.validate_affordability`（单一数据源，不新写成本表），不足时卡片 `modulate=(0.45,0.45,0.45,0.75)`，恢复即还原；`_ready` 的既有 connect/调用自此生效。
- 卡片文本加第三行紧凑成本（`src/main.gd:315`）：`工坊\n5×5m\n木260`；`_format_cost_short` 取 `RESOURCE_NAMES` 首字（木/煤），完整成本仍在 tooltip。卡片高 68→88、icon_max_width 44→36。
- **验收**：探针 eval 开局 主基地卡（木500 煤100，coal 60<100）置灰、其余白色；放工坊（440 木）后置灰状态刷新正确；截图两张目测文本无溢出。

## 附带调查：放一个建筑 render_total_objects 732→5408

运行时实测（plan-r2 eval）：浏览模式 objects=875 → 点"工坊"进建造模式 objects=4442（+3567）→ 完成放置 objects=4446（**仅 +4**）；`canvas_items` 恒 379→380、`OBJECT_NODE_COUNT` 恒 385。第二次启动浏览模式甚至也采到 4446。结论：**跳变发生在进入建造模式（BuildGrid 网格线族/预览菱形的逐条 draw 命令被 GL Compatibility 渲染器按对象计数），与放置建筑无关；放置只 +1 Sprite2D**。该监控是逐帧瞬时值且随采样帧大幅波动（同状态 875 vs 4446），732→5408 不构成泄漏或回归。无需修复。

## 环境干扰备忘（重要）

- 9090 是全局单客户端端口。验收期间存在**并行会话**（unknown，会连接任意 9090 实例跑 `CALIBRATION placed=[true×30]` 之类 eval，并以 `--path . --resolution 1280x720` 反复启动游戏）与用户的编辑器 play 实例（4.7.1-rc1 mono, --editor-pid 8972），导致两次探针复跑因连接被抢而失败。
- 因此 P0/P1 的窗口级证据取自首个探针（其目标实例经截图证实运行本盘新代码：卡片成本文本、置灰、扣费 440、放置 hint 均在现场）；不可复跑的窗口级步骤由 headless `smoke_placement.gd`（不占用 9090）双进程复验。
- 昨日遗留的 4 个 headless `capture_main` 僵尸进程（PID 22960/38376/42152/39436，不占用 9090）未处理，建议主会话决定清理。

## 改动文件

- `src/main.gd`：新增 `_card_buttons`、`_format_cost_short`、`_refresh_card_affordability`；`_setup_build_palette` 卡片三行文本+尺寸微调。
- `tools/smoke_placement.gd`：新增 headless 自验脚本（R2 放置/相机门控，不走 9090）。
- `.scratch/plan-r2.json`：探针计划（gitignored）。
- 截图：`artifacts/screenshots/r2-startup.png`、`artifacts/screenshots/r2-placement.png`。

## 门控结果

- `--headless --path . --quit` → exit 0（`_ready` 全程无报错，加载完成打印出现）。
- `--headless --path . --script tools/smoke_economy.gd` → 14×PASS exit 0。
- `--headless --path . --script tools/smoke_placement.gd` ×2 → 5×PASS exit 0，相机 (0,0) 两次一致，delta=(-6,44) 两次一致。
- 探针（窗口级）：放置投影 PASS、两次启动相机 (0,0)、卡片置灰正确、截图已存。

## 遗留

- HUD `_set_button_pressed` 的按压反馈会把置灰卡片临时刷回白色，下一次 resources_changed（≤2s）自愈；本轮不展开。
- 并行会话/编辑器 play 实例对 9090 的争抢使窗口级探针不可稳定复跑；后续验收优先用 `smoke_placement.gd` 这类 headless 自验脚本。
