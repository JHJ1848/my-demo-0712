# UI And Interaction

## Owner

`game-界面交互` owns input modes, HUD state projection, build catalog, inspection panel,
tooltips, and feedback. It does not mutate economy data directly.

## Stable Direction

- UI consumes read-only snapshots and sends intent commands to the state service.
- Interaction modes are explicit: inspect, build-preview, and remove. Escape returns to
  inspect; undo only applies to the last reversible accepted command.
- Build controls show cost, requirement, and unavailable reason before confirmation.
- The visual direction is a dense, quiet top-down work surface: dark neutral canvas,
  high-contrast resource figures, distinct accents for valid, invalid, and warning states,
  compact icon-first tools, and touch-safe targets. This is guidance only; no production
  art is included in this foundation.
- Keyboard, mouse, and touch mappings must not compete for the same gesture while a modal
  panel is active.

## Acceptance

Verify mode transitions, unavailable feedback, keyboard cancellation, and focus order.
At 1280x720 and a narrow window, inspect that labels do not overlap controls and the
selected cell remains visible while a side panel is open.

## Verified HUD Slice (2026-07-12)

- `Hud` remains a `CanvasLayer` above the world and is projected by
  `src/ui/hud.gd`. The script owns layout, view-only resource projection, pointer
  filtering, and intent signals; it does not mutate world or economy state.
- Stable signals are `build_requested(index: int)` for the three catalog entries and
  `resource_snapshot_changed(snapshot: Dictionary)` for future state-service wiring.
  `set_resource_snapshot()` accepts `{aurelite, capacity}` and updates the label and
  progress bar without changing gameplay data. `BuildSelection` remains the owner of
  catalog selection and snapped preview feedback.
- Catalog and preview textures resolve from scenario/category records in
  `assets/processed/manifest.json`; UI code must not restore deleted placeholder paths.
- `TopBar`, `ResourcePanel`, and `BuildPalette` use `MOUSE_FILTER_STOP`; labels and
  decorative controls ignore pointer input. This keeps HUD gestures from reaching
  `Camera2D._unhandled_input` while uncovered world space keeps middle-button pan and
  wheel zoom available through the existing Camera2D interface.
- Responsive layout uses a 24-40px horizontal safe margin, 72px top bar, and 112px
  bottom palette with a 24px bottom gap. The palette buttons resize down to 148px and
  detail text hides below 900px available width to avoid overlap. Verified captures:
  `artifacts/screenshots/ui-1280x720.png` (1280x720, 68,008 bytes) and
  `artifacts/screenshots/ui-1920x1080.png` (1920x1080, 129,103 bytes); both show the
  terrain, key buildings, resource bar, palette, and fabrication preview.
- Focused checks passed with Godot 4.7 headless (`--headless --path <project> --quit`)
  and `res://src/ui/hud_smoke.gd` (`hud smoke: PASS`). The smoke verifies signal-based
  build entry, resource snapshot projection, selection feedback, HUD stop filters, and
  Camera2D panning through the existing interface. `git diff --check` was clean.

## Risks And Handoff

- Resource values are still a replaceable local snapshot (`128 / 250` by default); a
  later economy/state topic should connect its read-only snapshot and consume
  `build_requested` without moving catalog logic into the HUD.
- Build placement, cost validation, and removal remain outside this slice. The current
  preview is visual feedback only and does not charge or mutate resources.
- The screenshots prove the final static composition and non-empty rendering, not the
  temporal animation cadence or OS-level pointer dispatch timing in a visible editor.

## LOOP-009 Detail Consolidation (2026-07-18)

- `InspectionPanel` is the sole runtime building-detail entry. It is anchored above the
  bottom build palette and renders only the selected building's LOOP-008 economy snapshot
  plus grid projection: `level`, `production`, `cost`, `upgrade_cost`, footprint, sprite,
  and cell origin. Its upgrade, move, and delete controls dispatch intents to `main.gd`;
  they do not mutate economy state directly.
- `main.gd` refreshes or clears this panel when a building is selected, placed, upgraded,
  deleted, moved, Escape is pressed, or build mode is entered. The former right-side
  building detail and operation-log panels are not instantiated, eliminating conflicting
  detail surfaces while status feedback remains in the existing hint.
- Resource cards remain limited to the real `wood` and `coal` economy fields. Existing
  minimap, shortcut, and build-tab actions remain mounted so the established click-action
  contract stays available; no new fake resource, XP, task, chat, or production values are
  introduced.
- HUD pointer isolation now tests visible control rectangles instead of using fixed top and
  bottom bands. Script validation and headless main-scene startup passed; live click and
  narrow-window visual verification still need a project MCP-enabled session.
- Final focused run evidence: `run_project` plus `game_get_ui` reported `ResourceStrip` spanning
  `0..1280`, `InspectionPanel` at `(16,396)`, and `SelectionLabel` at `(334,564)`; the latest
  `artifacts/screenshots/ui-1280x720.png` is `1280x720` and `1,638,744` bytes.
- The single `900x700` resize/eval attempt timed out and returned an injected-expression parser
  error before the runtime was stopped. No narrow screenshot, 28-action click matrix,
  HUD-to-world passthrough check, or performance sample is accepted from this run; these are
  the explicit re-entry checks for the next validation pass.

## Responsive Layout Pass (2026-07-18)

- Formal HUD and standalone scenario HUDs now use edge/center anchors, `MarginContainer`,
  and flow containers for screen-level layout. Fixed values are retained only for safe margins,
  compact component minima, and anchored offsets; the old viewport-sized manual placement pass
  was removed from `hud_controller.gd`.
- At widths below 900 pixels, decorative secondary controls (resource strip, minimap, shortcuts,
  and subtitle) hide so the build palette, hint, and inspection controls retain usable space.
- `InspectionPanel` is bottom-left anchored above the palette and uses a container hierarchy for
  both its empty and selected states. The main, mine, and port scenario HUDs use the same anchor
  and flow approach.
- Evidence: Godot 4.7 headless project startup and validation of `hud_controller.gd` and
  `inspection_panel.gd` passed. Visual MCP evidence is pending because an unrelated running
  Godot instance held port 9090; its UI tree/screenshot reported the previous layout and was
  explicitly excluded from acceptance.

## F10 UI 布局编辑器（2026-07-19）

- `UiLayoutEditor` 仅在 F10 编辑模式工作，注册九个 HUD 根组件，并扫描其可见、非 `Container` 的子组件。根组件编辑全局变换；子组件编辑局部变换，因此父级缩放会传递给子级，子级单独调整不反向影响父级。
- 单选子组件时显示该子组件的实线边框与角点，以及其直接 `Control` 父级的虚线边界；子组件只能在该父级内移动，并同时服从所有裁剪祖先。支持拖动、角点等比缩放；双击 `Label` 以覆盖式输入框修改文本（支持中文 IME）。
- F10 工具栏外提供可拖动、视口内吸附的“贴图组件”目录；仅列出可编辑、可见的 `TextureRect`，锁定/隐藏贴图不出现。目录与画布单选同步，点击条目会展开定位并短暂高亮画布边框；空白左键拖拽可框选四角完全落入框内的可编辑组件，多选只显示一个组边界。
- `Ctrl+S` 以 v3 JSON 原子写入 `user://ui_layout.json`，工具栏显示未保存状态，Toast 显示成功/失败与绝对路径。真实工具栏和文本输入控件保留自己的 GUI 输入；F10 与编辑快捷键才会隔离游戏操作。
- 默认关闭运行时重父子化，重叠不会产生阻塞对话框。仅显式启用且标记放置目标时可调整层级。编辑 `Container` 的直系 `TextureRect` 时，编辑器会临时脱离自动排版但保留逻辑父级边界；位置可保存、撤回与加载，恢复默认会还原原始 Container 层级。
- 撤回/重做为会话内的完整布局快照，最多 256 步：`Ctrl+Z` 撤回，`Ctrl+Shift+Z` 重做；新编辑清空重做栈，保存不写入历史。清空选择必须同时结束拖动等临时状态；绘制路径不得把非泛型 `Array` 直接赋给 `Array[String]`。

具体实现与验收约束见[UI 布局编辑规则](../rule/ui-layout-editor.md)。

## 生产建筑世界状态牌（2026-07-19）

- `src/world/worksite_status_plate.gd` 是世界空间的只读经济投影，不接受输入，也不改变 HUD 布局。它紧贴生产建筑上方，以暗蓝描边面板显示“耗 / 产”和资源图标数量，并显示 `工 已分配/需求`。
- 资源图标严格复用 HUD 的稳定映射：金币 `icon_resource.png`、木材 `icon_resource_02.png`、煤炭 `icon_resource_03.png`；不以资源中文名称替代图标。

## 主 HUD 六区结构（2026-07-19）

- 主场景 HUD 的独立根为标题、左侧详情、底部建造、右上资源、右上小地图、右侧设置，另保留详情正下方的单行提示栏。设置入口只负责打开既有菜单表面。
- 建造的五个分类标签是底部木框内部的控件；标签切换既有目录，卡片仅呈现建筑名称与贴图。窄宽时收起资源、地图、设置和详情，建造框始终可用。

## 主场景页面交互现状基线（2026-07-20）

- 最新审计入口为正式 `res://src/main.tscn`，完整清单与逐项状态以
  `history/ui-main-interaction-baseline-2026-07-19.md` 为准；旧截图、演示场景和
  独立 UI 场景不得覆盖这份基线。
- 当前矩阵共 52 个单元：3 个通过、16 个明确失败、33 个未测。未测不视为通过；
  后续验证必须从报告中的未测项续跑，而不是重新以源码存在性推断交互可用。
- 已确认的运行环境是 Godot `4.7.1.rc1.mono.official.17e2686e0` 与正式 `Main`。
  `project.godot` 固定逻辑画布为 `1980x1080`，因此 `--resolution 1280x720` 和
  `--resolution 900x700` 只改变物理窗口，无法形成对应逻辑画布；两种目标布局均失败。
- 本机 `user://ui_layout.json` 保存了 1980x1080 根坐标、过期动态子路径和脱离
  `Container` 的贴图位置。它在 HUD 默认布局之后被回放，导致 1280x720 下详情面板
  覆盖建造托盘、页签和卡片越界；该结果是“当前持久布局覆盖态”，不能冒充源码默认布局。
- 当前视觉证据为 `artifacts/screenshots/ui-main-baseline-1280x720.png`。报告同时记录
  五类建造页签、建造卡、检视/升级/移动/删除、设置菜单、小地图、相机输入隔离及
  F10 非持久操作的期望契约、来源位置和当前状态。
- 重新验收前必须同时满足：9090 属于 RC1 正式 Main、目标逻辑画布真实匹配、真实
  `user://` 不被改写。满足后再跑玩家点击矩阵与 F10 非持久操作；保存按钮仍不属于
  自动验收范围。
