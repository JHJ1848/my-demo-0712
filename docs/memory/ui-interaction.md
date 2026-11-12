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

## LOOP-015 角色载荷与道路入口收口（2026-07-20）

- 建造栏保持五个建筑分类；UI 不派发手动道路动作。`minimap_control.gd` 绘制道路仅为
  世界状态投影，工人自主铺路仍由 `WorkerManager` 与 `RoadNetwork` 管理，玩家没有道路
  页签、卡片或模式入口。
- `main.gd` 在角色短按和普通点击时即时读取 `WorkerManager.get_worker_snapshot()`，而非
  使用精灵创建时的静态检视元数据。详情行投影真实 `cargo`，并由
  `WorkerManager.get_cargo_capacity()` 显示 `已用/总容量`；空载明确显示 `空` 和 `0/20`。
  HUD 继续只消费 `main.gd` 传入的只读快照，不直接写入世界状态。
- `InspectionPanel._make_label()` 统一设置 `font_outline_color=Color.BLACK` 与
  `outline_size=1`。空状态标签不存在额外的 2px 局部覆盖。
- 证据：`res://tools/smoke_ui_inventory_and_roads.gd` 先红后绿，覆盖黑色 1px 描边、无道路
  分类入口、角色有货 `农作物 7 / 7/20` 与空载 `空 / 0/20`。headless startup、建造页签、
  放置与升级烟测通过。操作按钮标签也不得在 `_make_label()` 后覆写描边颜色，烟测已覆盖。
- 2026-07-20 RC1 聚焦运行时：`--resolution 1280x720` 的正式 `Main` 通过 MCP 读取到五个
  建筑页签（基础、生产、存储、贸易、装饰），没有道路页签；以读取到的卡片坐标点击后提示
  进入建造模式，`Escape` 返回浏览模式。性能采样为 200 FPS、188 draw calls、795 nodes、
  0 orphan nodes。MCP 返回的运行时截图尺寸为 1280×698，画面中底部建造栏、左侧详情、资源栏
  和主场景均可见且无明显重叠；该图片未写入 `artifacts/`，不作为文件验收证据。运行时验收
  结束时已调用 `stop_project`，并停止本轮直接启动的 RC1 运行实例。
- 未通过/风险：`project.godot` 的逻辑画布仍固定为 1980×1080，`--resolution` 只改变物理
  窗口，且真实 `user://ui_layout.json` 会在默认布局后回放。因此本轮没有声称 1280×720 或窄屏
  响应式通过，也没有修改用户布局存档。完整点击矩阵、右键删除、以及角色在正式运行过程中
  携带真实非空库存的详情显示仍未完成。项目内置 MCP 启动器当前固定调用 Godot 4.7 stable，
  与要求的 RC1 不一致且稳定版实例会与 RC1 的 9090 竞争；RC1 运行实例本身用于截图/输入，
  但 MCP 的 `run_project` 调试日志仍包含该稳定版的端口错误，不能据此宣称“无 MCP 错误”。

## 紧凑 HUD 视觉收口（2026-07-20）

- 底部建造栏仍以中心底部锚点和安全边距贴住屏幕底部；源码高度由 `194` 缩至 `136`，五个
  分类页签由 `92×30` 缩至 `78×26`，建筑卡片由旧的 `139×170` 缩至 `78×60`。页签使用
  `14px` 图标、`10px` 标签和 `1px` 描边；卡片名称为 `9px`、预览图为 `66×42`。
- `InspectionPanel` 保持黑色 `1px` 描边，分类/标题/字段/操作文字分别为
  `12/22/13/14px`，并使用更深的羊皮纸文字颜色提升对比度；不改变快照来源、意图信号或
  建筑放置、页签和 Escape 契约。
- 新增 `res://tools/smoke_ui_compact_hud.gd`。变更前 7 项尺寸与文字阈值断言均失败；变更后
  使用 Godot `4.7.1.rc1.mono.official.17e2686e0` 运行全部通过：紧凑底栏、页签、卡片及详情
  分类、标题、字段和操作文本。
- 正式 `Main` 的集中 MCP 截图已输出为
  `artifacts/screenshots/ui-compact-hud.png`（1980×1080，2,578,788 bytes）。人工检查确认
  底栏贴底、占用高度明显下降、木质贴图风格完整，详情文字清晰，未见明显裁切或重叠。
- 已验证生产页签切换、卡片进入建造模式和 Escape 返回浏览模式。一次世界坐标点击未选中建筑，
  随后通过既有选择 setter 验证真实建筑详情投影；完整指针点击矩阵、性能采样和运行时错误日志
  未在本轮中断前完成。
- 限制：项目内置 MCP 启动器仍固定 Godot 4.7 stable，因此该正式截图不能表述为 RC1 运行时
  验收；RC1 仅用于本轮 headless smoke。固定 1980×1080 逻辑画布和用户布局回放风险仍适用。

## 建造预览提示与快捷键（2026-07-21）

- 建造提示不再跟随鼠标右下角。`main.gd` 将预览精灵实际可见像素顶部通过
  `Camera2D.world_to_screen()` 投影到画布；`hud_controller.gd` 以该锚点水平居中，并让提示
  底边保持在顶部上方固定 `12px`。预览位置、相机平移或缩放改变时，该信息由预览刷新路径
  同步更新。
- `Q` 与既有 `Esc` 都只在未被 GUI 消费的建造预览输入中退出建造并隐藏提示；`H` 只切换
  `PlacementPreview.flip_h`，不改变占地、成本、有效性、存档或已放置建筑朝向。
- 新增 `res://tools/smoke_preview_hint_shortcuts.gd`，先红后绿。红测明确缺少预览顶部屏幕坐标、
  提示锚定刷新、H 镜像和 Q 取消；RC1 绿测验证提示底边与预览顶部相差 `12px`，相机平移后仍为
  `12px`，H 后占地和网格预览尺寸不变，Q 清除预览与 ConstructionInfo。
- MCP 正式 Main 曾取得真实底栏坐标并点击首个建筑卡；运行时读取到
  `preview_enabled=true`、`hint_visible=true`、`hint_bottom=707.7`、`preview_top=719.7`，差值为
  `12px`。随后内置 MCP 的 Godot 4.7 stable 启动器虽监听 9090，交互连接立即中断；H/Q 正式输入、
  截图和性能采样未获证据。RC1 headless viewport 回读写图在 50 秒内未返回，已终止且未留下
  `ui-preview-hint-shortcuts.png`。

## Unified UI Theme Contract (2026-07-21)

- `TownUiTheme` is the single source for shipped UI type sizes and semantic foregrounds.
  It deliberately relies on Godot's engine fallback font until a licensed project font is added;
  no platform-specific `SystemFont` is introduced.
- All migrated text uses `OUTLINE_COLOR = #17212b` and `OUTLINE_SIZE = 1`. Generic
  `StyleBoxFlat` helpers use `BORDER_WIDTH = 1`; texture-backed `StyleBoxTexture` and
  NinePatch content insets remain unchanged. Inspection parchment foreground variants remain
  semantic exceptions, but use the same shared outline helper.
- `res://tools/smoke_ui_theme.gd` was added test-first. RED command:
  `& $GodotCli --headless --path . --script res://tools/smoke_ui_theme.gd` exited `1` because
  the 1px tokens and helper were absent. GREEN with the same command exited `0` and printed
  `UI_THEME_SMOKE_OK`; it instantiates the reusable controls and checks their text overrides
  and generic style borders. `& $GodotCli --headless --path . --quit` and `git diff --check`
  also exited `0`.
- This pass did not capture a runtime screenshot. Both headless commands reported the existing
  MCP `9090` bind conflict; the focused smoke also emitted headless renderer resource-leak
  warnings after its successful exit, so neither output is visual acceptance evidence.

## 建造栏隐藏修复与设置审计（2026-08-01）

- **已完成/已验证：建造栏同步隐藏。** `set_construction_tray_visible()` 同步控制 `BottomPanel` 与脱离容器、挂在 HUD 根下的 `Backdrop`；`BuildTabs` 随 `Backdrop` 一起隐藏/恢复。设置菜单和 `B` 键共用该入口，避免只隐藏面板而残留背景或分类标签。
- **只读审计完成/功能未实现：设置入口目前只是快捷菜单开关。** 没有独立设置场景、控制器、设置模型或偏好持久化；现有菜单可执行仓库与重新开始，商店/科技仍是占位动作，菜单内“设置”只关闭菜单。当前没有玩家可调的音频、显示或按键设置，BGM 音量仍是固定值。
- **后续待产品决策：** 若保留“设置”入口，应先确定最小真实设置范围（例如 BGM 音量/静音）及独立持久化契约；在此之前不要把快捷菜单或 F10 布局编辑器当作设置系统，也不要宣称设置功能已验收。

## 即时悬浮提示与硬件光标避让（2026-11-12）

- 正式 HUD 的资源栏图标、建造预览资源图标、详情控件和建造卡共用 `TooltipOverlay/BuildCardTooltip`。面板使用 `TownUiTheme.card_panel()` 并忽略鼠标输入。文本提示从 Godot 当前命中的 GUI 控件读取说明，F10 编辑时隐藏。建造卡保留建筑名和图标成本行、优先在卡片上方居中，沿用离开、按下和重建时收起的绑定。
- `MousePointerManager.get_cursor_rect()` 按当前自定义光标形状取已缩放贴图及热点，通过视口变换将屏幕像素转换为 HUD 坐标。定位在视口内优先保留首选位置，冲突时尝试光标四侧；找不到完整可用位置时隐藏。
- `res://tools/smoke_tooltip_placement.gd` 收录常规卡片、缩放后的抓取光标、右上角资源图标、窄窗口和无空间的几何断言。主会话已执行 RC1 烟测，全部断言 PASS、退出 0；正式 1980×1080 前台木材名称和居民房名称/成本提示均避开硬件光标。窄窗仅通过几何测试，尚非完整视觉验收。当前接入范围限上述入口，快捷菜单等其余图标由后续任务处理。详见 [本轮验收](../change/ui-and-readiness-review-2026-11-12.md)。

## 左侧详情面板排版（2026-11-12）

- `InspectionPanel` 通过 `PanelAssets` 读取 382×442 的详情木框和四向 26 px 安全区。内容依次为标题、缩略图与双列摘要、可选的独立配方行、并排的状态与库存、操作区。完整字段值通过 HUD 悬浮提示查看，资源数量保留独立数值。库存继续复用格子节点，容量为零时收起，超过四行可滚动。
- 操作区保留三个 96×36 原生按钮槽，单个按钮保持原尺寸。禁用状态兼容快照中的 `enabled` 和 `disabled`，允许查询禁用原因，禁用按钮不会发出操作。刷新详情时旧控件立即从容器移出，延迟释放，支持操作信号内同步刷新。
- 新增 `res://tools/smoke_inspection_layout.gd`，样例包含主广场、长名称多配方建筑及 200 格库存、工人与资源点，检查素材加载、区块边界、按钮禁用与派发、配方 ID、库存复用和抽屉位置。Godot 4.7.1 RC1 解析检查通过。主会话在隔离 `APPDATA` 下用可见 RC1 窗口运行烟测，输出 `INSPECTION_LAYOUT_SMOKE_OK`，退出码为 0，标准错误为空。正式场景的前台视觉验收由主会话接续。旧 `smoke_inspection_alignment.gd` 的贴纸尺寸断言对应旧结构。
- 正式 `_building_inspection_snapshot()` 当前未传入 `production_options` 和 `selected_production_id`。多配方下拉框可由测试快照触发，正式入口显示静态产出行，待主场景接通配方字段。
- 前台验收发现展开后的详情框左缘为 `x=0`，与消息框的 `x=24` 错位。HUD 现于设置根控件缩放、中心轴和位置后、注册 F10 布局前，调用 `set_drawer_dock_x()` 传入可见左缘。抽屉按画布 X 坐标移动，后续应用的 F10 位置可保留到再次展开，独立面板仍露出 28 px。
- 主会话复跑详情面板烟测，缩放、动画展开和 F10 位置保留断言通过，输出 `INSPECTION_LAYOUT_SMOKE_OK`，退出码为 0，标准错误为空。接线后 HUD 烟测覆盖 1980×1080 和 1000×720，输出 `0 failure(s)`，退出码为 0。HUD 进程退出时仍有渲染资源泄漏诊断。

## 详情抽屉、纸面排版与 Mini 音乐盒（2026-11-12）

- 详情抽屉收起时，纸板右缘滑至视口左缘，纸板外侧的 24 px 拉手保留。沿用 `set_drawer_dock_x()` 及 F10 展开位置契约。标题、缩略图与类别摘要、配方或静态产出、状态、库存、操作区按固定栏位排布。资源点的标记状态填入预留槽，未标记时留空。实际库存显示占用/容量和独立边框，20 px 格子使用现有的小尺寸图标，四行以上可滚动，继续复用最多 200 格的既有节点池。
- 详情标签和消息记录旧代码均调用 `TownUiTheme.apply_label()`，实际启用了 `#17212b` 的 1 px 描边。详情纸面已切换到共享 `apply_paper_label()` 的深墨、零描边样式。HUD 的 `INSPECTION_DEFAULT_SCALE` 原为 `1.08`，详情原生尺寸为 382×442，现有消息木框为 412×162。原生倍率与两者对齐需由 HUD 专题协调。
- Mini 音乐盒仍由 HUD 停靠在小地图下方，沿用 326×104 木框。`BackgroundMusic` 通过 `AudioStream.get_length()` 提供总时长，音乐盒播放时读取真实播放位置，横条与分秒只读。暂停立即刷新并停止推进，切歌同步曲名、总时长及新播放头。音量改为可拖动的竖向 `VSlider`，写入 BGM 自身音量，滚轮输入保留在 HUD 内。
- Godot 4.7.1 RC1 隔离 headless 门禁通过。详情烟测覆盖标记前后栏位、库存及操作包含关系、零描边、1000×720 下收起和点击拉手、F10 坐标保留。音乐烟测用 Dummy 音频驱动覆盖空态、原生最小尺寸、实时进度、暂停/继续/切歌、拖动音量及音量总线隔离。正式场景视觉与系统音频由主会话前台验收。
- 整合门禁发现固定 0.3 秒等待可能先于抽屉 Tween 结束。10 FPS 探针中，定时器触发时 Tween 仍在运行，累计 0.20 秒，纸板右缘还在 `x=2.724`。烟测改为等 `Tween.finished` 再经过一帧检查，保留 `0.001 px` 边界容差和原运行时代码。隔离 `APPDATA` 下，详情烟测默认帧率及 10 FPS 各通过两次，建筑交互和双视口 HUD 烟测各通过两次。建筑交互验证了同建筑复点、被动刷新和 F10 位置，其中一次退出记录 ObjectDB 和资源清理诊断。
