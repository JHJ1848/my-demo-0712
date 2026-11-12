# UI Design And Development

## Owner

`game-UI设计开发` owns the UI visual system: visual layout, safe content rectangles,
NinePatch/`StyleBoxTexture` slicing, theme tokens, reusable large/medium/small window
and button components, typography baselines, text wrapping/clipping, and visual
acceptance.

`game-界面交互` retains behavior, signals, input modes, focus behavior, and state
projection. `game-静态资源管理` retains source and processed asset provenance, logical
asset IDs, imports, and manifest changes. This topic consumes approved asset records;
it does not replace source artwork or add asset records directly.

## Baseline And Constraints

- The supplied 1280x720 reference shows a mine/town work surface with a framed top
  resource bar, left information window, right minimap and shortcut rail, central mode
  tabs, and a bottom construction palette. It is a visual reference, not a finalized
  coordinate specification.
- Preserve source texture dimensions and visible borders. Before any component value is
  finalized, measure the real texture border thickness and usable center rectangle from
  the approved texture, then record the resulting patch margins and content inset.
- The current UI atlas metadata identifies candidate source components including
  `panel_top_resource_bar` (751x109), `panel_task` (264x454), `panel_detail`
  (382x442), `panel_task_02` (943x275), and the `button_action` / `button_shortcut`
  families. Their crop dimensions alone do not authorize a NinePatch margin.
- Use anchors, containers, and margins relative to the containing safe region. Maintain
  stable aspect ratios and component minimum sizes; do not stretch source textures,
  place viewport-absolute controls, or allow content to overflow its parent.
- Define typography, colors, spacing, and state styling in shared theme tokens.
  Reusable components must consume those tokens rather than copy local font, palette,
  or margin values.
- Every text-bearing component needs a defined content rectangle, baseline, wrapping
  policy, and clipping policy before it is introduced into a scene.

## Initial Handoff

1. `game-静态资源管理` confirms the approved logical IDs and provenance for every UI
   texture proposed for reuse; this topic measures its borders and usable center without
   changing the manifest.
2. This topic defines the theme tokens and large/medium/small window and button
   components, including state visuals and measured `StyleBoxTexture` patch margins.
3. `game-界面交互` mounts those components and keeps signals, state projection, input
   modes, and action semantics in its own scope.
4. Visual acceptance captures the default entry at exactly 1280x720 and one narrow
   viewport. It checks safe regions, aspect ratios, wrapping, clipping, texture
   stretching, overlap, and all supported visual states; interaction acceptance remains
   with `game-界面交互`.

## Risks

- Existing atlas crops include transparent padding and ornate corners. Guessing patch
  margins from crop size would distort frames or reduce the usable text area.
- The reference composition is dense. A layout that only matches 1280x720 can hide or
  overlap content at narrow widths unless minima, hierarchy, and collapse rules are
  established before scene integration.
- Theme migration can accidentally duplicate behavior-owned focus or state logic. Keep
  visual state definitions here while the interaction owner remains authoritative for
  when those states are selected.

## Completion Criteria

- Each reusable component has recorded source texture ID, measured border and center
  rectangle, minimum size, supported visual states, safe content inset, and typography
  rules.
- Layouts use container/anchor responsiveness and preserve source-image proportions;
  labels remain inside their assigned content rectangles through wrapping or clipping.
- Runtime evidence includes exact 1280x720 and one narrow viewport screenshot, plus the
  relevant enabled, disabled, selected, hover, pressed, and focus states where supported.
- Evidence records screenshot paths, measured values, and any resolution limitation.
  It does not claim behavior, input, state projection, or asset provenance work owned by
  the neighboring topics.

## 顶栏标题牌基线（2026-07-19）

- 顶栏使用独立 `TitlePlaque`，`panel_status.png` 保持原始 `326×65` 比例；内容安全内边距为左右 18px、上下 8px。标题不得依赖全宽木纹底图或通过非等比拉伸填充视口。
- 资源牌独立置于右上安全区；窄宽（`<=900px`）时收起资源、地图与设置，标题保持左上。旧的场景尺寸副标题已移除。

## 主 HUD 安全区（2026-07-19）

- `TopResourceBoard` 是单一木牌背景，三个资源组均为图标、名称、数量，并以 40px 源内图标和 18px 字体呈现放大层级。
- `BottomPanel` 固定为单一 `1075×152` 木框，页签位于框内左上，卡片列在其下；卡片尺寸不得撑高外框。`HintPanel` 与详情栏左/右边界一致，位于详情下方且与底栏留间隙；提示文本单行、居中、溢出省略。

## InspectionPanel 视觉细化（2026-07-20）

- 正式 `src/main.tscn` 的详情板保持 `382×442` 原生木框、`106×106` 预览、双列 `112×34` 紧凑贴纸，以及 `224×34` 宽贴纸。类别、名称、贴纸行、按钮文字分别为 `12 / 22 / 13 / 14px`；紧凑键区为 `26px`，防止类别和值在缩放后贴边。
- 行动栏保留既有 `50px` 高背板、等比图标和资产映射：升级 `button_action_07.png`（`73×77`）、移动 `button_action_02.png`（`110×107`）、删除 `button_action_06.png`（`79×78`）。主广场禁用态使用原有深灰背板、灰化图标与灰字，不改变交互所有权。
- 已验收证据：`artifacts/screenshots/inspection-pass3-enabled-1280x720.png`、`inspection-pass3-town-square-disabled-1280x720.png`、`inspection-pass3-enabled-hover-1280x720.png`、`inspection-pass3-enabled-focus-1280x720.png`，均为已测量的 `1280×720` PNG。禁用升级动作强制发出 `pressed` 后，`action_requested` 计数为 `0`。
- 窄窗证据为 `artifacts/screenshots/inspection-pass3-town-square-disabled-narrow-window-1000x720.png`：运行窗口实际设为无边框 `1000×720`，但固定 `1980×1080` 逻辑画布按宽度等比输出，MCP 内容帧为 `1000×545`；面板仍可见且无裁剪。该限制不代表 `1000×720` 的逻辑布局验收。

## 世界空间生产状态牌（2026-07-21）

- 选中生产建筑使用 `production-status-frame-v2.png` 的 `298×70` 源框：左右固定端帽各 `16px`，源中心区为 `266px`。目标牌固定为 `194×70`，中心区域从源图 `x=68` 起居中裁取 `162px`，不得水平拉伸端帽或木纹。
- 输入、输出与资源状态使用 `18px` `Sprite2D` 图标；可用资源仅为 `resource-icon-crop.png`、`resource-icon-food.png`、`resource-icon-wood.png`、`resource-icon-coal.png` 与 `resource-icon-gold.png`。图标与数量在同一行排列，不得用文本替代资源种类。
- 已验收选中态证据为 `artifacts/screenshots/worker-production-worksite-1280x720.png`：在 2026-07-21 07:47 的实际 `1280×720` 运行帧中，铁匠铺上方可见完整紧凑状态牌、煤炭输入 `1`、黄金输出 `1` 与工人 `1/1`，无拉伸、重叠或裁剪。已验收未选中态证据为 `artifacts/screenshots/worker-production-worksite-unselected-1280x720.png`：受控农场已确认 `assigned_workers=1`、`required_workers=1`、`is_operational=true` 后取消选择，世界空间齿轮状态标识可见。
- 直接无头采集受 Dummy renderer 限制，`get_viewport().get_texture().get_image()` 返回 `null`。可接受的运行时采证方式是在相机已聚焦状态牌后，经 MCP 临时设置逻辑内容尺寸与无边框窗口为 `1280×720`；该设置仅用于采证，不修改项目配置或玩家布局。

## 左下角历史消息栏重构（2026-11-08）

- 尺寸与框体基线：$HintPanel 逻辑尺寸定为 412.56×162.0，逻辑宽度与上方详情折叠面板（382×1.08=412.56）完全一致。缩放方式取消原本导致字体模糊的 hint_scale 粗暴拉伸，统一采用 Vector2.ONE * layout_scale。
- 零重叠安全走廊：在基准画布 1980×1080 下，上方详情折叠面板 Y 范围恒为 [216.0, 693.36]，底部建造栏 Y 范围恒为 [874.0, 1056.0]。消息栏放置于 Y=[706.0, 868.0]，上方留 12.64px 呼吸间距，下方留 6.0px 间距，在详情展开/收起与建造栏展开/收起全部 4 种组合下实现 100% 零重叠。
- 消息栏使用 `ui.panel-kit-v2.messages` 的原生 412×162 整图，在 412.56×162 根节点内居中，内容使用四向 29px 安全边距。
- `$HintPanel/Hint` 保留为主场景写入状态的隐藏节点。可见 `HintContent` 依次分配标题、历史滚动区与底部单行状态。瞬态模式提示只更新状态行。历史带 `[MM:SS]` 时间戳，最多保留 80 条，仅在接近底部时自动滚底。滚动区拦截滚轮。

## 右上角小地图机制重构与 UI 帧耗治理（2026-11-08）

- 等距菱形几何投影：小地图抛弃矩形拉伸草地，采用 tan(30°)=0.577350269 等距投影。视窗内绘制暗褐底衬与等距菱形草地多边形，点击与连续拖拽反算出的世界坐标自动双向钳制在有效菱形域内。
- 事件驱动增量缓存：彻底消除 _draw() 中每帧 60FPS 调用 elements_by_kind 的全表深拷贝；重构为监听 element_registered/updated/removed/registry_reloaded 信号驱动的增量缓存字典 _cached_elements。相机移动设置距离阈值防抖，未显著位移时不触发 queue_redraw()。
- 语义图元分层：1) 道路（暖黄土色方块）；2) 自然资源（树木翠绿圆点、矿石青灰方块、草丛浅黄绿点）；3) 采集标记点（醒目亮红带金边双圆，呼应世界红色箭头）；4) 建筑（普通砖红带亮边、在建工地琥珀橙半透、主广场亮金菱形地标）；5) 工人（象牙白金黄圆点带深色外圈）；6) 真实相机视口框（由 viewport_size / camera.zoom 实时投影并随缩放动态张缩，水平正向矩形）。
- 等距投影与契约修正（2026-11-08）：针对世界空间原生等距坐标，小地图采用相对世界中心归一化偏移与曼哈顿范数约束，杜绝 45 度二次投影畸变；相机视口框绘制为真实水平正向矩形；在建工地与主广场接入 is_constructing、under_construction 及 definition_index 契约；全量接入 elements_by_kind_readonly 只读接口消除深拷贝。
- 完整交互支持：支持左键点击立即移屏、按住连续平滑拖拽移屏、鼠标滚轮切换 1x/2x 局部缩放倍率，以及顶部矿镇全图标题条、倍率切换和回城定位按钮。
- UI 帧耗治理：建造预览 show_construction_info 增加建筑定义与占地签名脏比对，定义未变时仅更新跟随坐标，杜绝每帧销毁重建子节点；详情面板仓库存储槽位 _update_storage 采用节点池复用，杜绝每次刷新销毁重建 200 个 cell 节点。

## 建造托盘滚动窗口几何（2026-11-12）

- 修复前，正式入口 `1980×1080` 的 `ItemBarScrollerWrapper` 实测为 `(194, 910, 868, 0)`，滚动窗口却为 `(340, 923, 868, 108)`。普通 `Control` 无法向上报告滚动窗口的最小高度，内容边距裁掉了卡片，重挂还沿用了旧全局位置。现场用户目录未发现 `ui_layout.json`，仅有旧备份，缺少主文件时加载器不会读备份。
- Wrapper 使用 `MarginContainer` 传递 `108px` 行高，重挂后由容器定位，横向滚动及空分类占位使用同一窗口。托盘缩放时分类栏跟随同一倍率，卡片重排后以缩放后的托盘高度定位。`1980×1080` 的默认布局预期滚动窗口为 `(194, 910, 868, 108)`，与分类栏相隔 `16px`。
- `main.gd` 的 `_activate_ui_tab()` 会主动选择目标分类首项，这条行为路径独立于 HUD 的鼠标命中范围，由主场景专题处理。待主会话在正式入口复测默认与窄窗的分类和卡片命中、横向裁切、空分类占位及单击建筑进入建造，并留存截图。
- 隔离存档烟测销毁 HUD 时，建造卡重排的 `await process_frame` 曾恢复已释放的脚本实例。重排改用绑定到 HUD 方法的 `CONNECT_ONE_SHOT`，多个请求共用一条帧回调，最后一次重排后连续三帧校正托盘位置。首次稳定后仍只重新注册一次 `BottomPanel`，由布局编辑器重新应用保存的变换。最终隔离存档烟测 PASS、退出 0，不再出现该回调错误；仍有纹理与 ObjectDB 退出清理报错，不能声明日志零错误。
- 主会话正式前台 1980×1080 验收：基础分类的居民房和厨房卡片均可见，居民房名称/成本提示可读，单击进入建造、Q 取消正常。窄窗、空分类和横向裁切尚未完成全量视觉回归。截图与日志见 [本轮验收](../change/ui-and-readiness-review-2026-11-12.md)。

## 小地图下方音乐盒（2026-11-12）

- `/root/Main/HUD/MusicPlayer` 使用原生 `326×104` 木质面板，F10 注册名为 `MusicPlayer`。默认左边对齐小地图，顶部距小地图底边一个 HUD 中号间距，右侧给同排设置按钮保留空间。按实际地图、设置和可用视口等比收缩。设置面板打开或进入既有 `<=900px` 紧凑布局时随小地图收起。
- 内部节点为 `Content/TrackTitle`、`Content/Controls/{PreviousTrack,PlaybackToggle,NextTrack}`、`Content/VolumeRow/Volume`。曲名保持单行，超长时省略。播放控件采用短文字。按钮和滑杆使用统一即时悬浮提示，拦截世界点击和滚轮。
- HUD 延迟绑定同级 `BackgroundMusic`，读取一次状态后监听 `music_state_changed`。滑杆直接使用线性 `0–1`，后端默认 `−16 dB` 对应约 `15.85%`，读取快照时不写回音量。主会话已在正式前台验证暂停、暂停时切歌和恢复播放。隔离烟测通过音量范围、初始音量同步及音乐盒与设置命中区互不重叠的断言。

## HUD 原尺寸背板与内容安全区（2026-11-12）

- `src/ui/panel_assets.gd` 按完整清单逻辑 ID 提供 `texture(id)`、`size(id)` 和 `insets(id)`。资源、小地图、消息、建造托盘、音乐、设置与仓库使用 `ui.panel-kit-v2.*` 的整图。设置和仓库共用 `480×320` 对话板，内部动作采用 `96×36` 木钮。长度随内容变化的悬浮提示继续使用可调整大小的现有样式。
- 资源板安全区为 `190×298`，按两列六行排布，库存上方和产消率下方分别使用 `18/17px` 与 `12px` 起始字号。产消率以深绿、深红和中性色表示正、负和零，住房满员沿用数值预警。建造托盘使用原生 `1075×182` 背板，安全边距四向 `25px`。五个分类显示等比 `24×24` 图标加文字，卡片保留 `120×108` 与横向滚动。
- 设置或仓库可见时，HUD 隐藏 `ConstructionInfo`，继续接收建造预览的内容与位置更新。两层都关闭后按最新建造状态恢复，已取消的预览不会恢复信息牌。烟测覆盖设置开关、设置切换到仓库，以及仓库期间取消建造。
- `tools/smoke_hud_layout.gd` 首次前台运行仅详情对齐断言失败。抽屉展开改用 HUD 提供的可见左边界，折叠按实际缩放保留拉手，消息栏在切换时停留原位。主会话在隔离配置下使用可见 Godot 4.7.1 RC1 窗口复跑，`1980×1080` 和 `1000×720` 两种逻辑画布均通过，合计 `0 failure(s)`，退出码为 0。覆盖展开时左右对齐、折叠拉手、资源网格、音乐盒与设置命中区、首张建造卡片及建造信息牌在弹层开合时的可见性。
- HUD 退出日志仍报告既有的 3 个纹理 RID 清理错误，并报告 2 个 CanvasItem RID 和 4 个 ObjectDB 实例未释放。详情独立烟测输出 `INSPECTION_LAYOUT_SMOKE_OK`，退出码为 0，标准错误为空。复跑日志位于临时目录 `my-demo-ui-check-20261112` 中的 `smoke_hud_layout.final.*.log` 与 `smoke_inspection_layout.final.*.log`。正式场景最终截图由主会话接续。

## 正式 HUD 收尾（2026-11-12）

- `TitlePlaque` 显示 Economy 快照的小镇名称，标题下方 `TownProgress` 随标题位置和缩放移动，显示等级、阶段、当前经验及下一阈值，满级显示满格。HUD 监听 `town_info_changed`，恢复存档后读取真实小镇状态。
- `1980×1080` 基准下详情使用 `1.0` 倍原生尺寸。展开后，消息栏以 `412×162` 原图等比缩放，使左右边缘与详情对齐。收起后详情正文滑出视口，仅保留拉手，消息栏停在原位。详情与消息仍使用原有 F10 编辑入口。
- 右下 `WorkerMonitor` 每 `0.45s` 读取 Main 的工人快照与自动化状态，复用工人和建议行。工人页显示头像、姓名、任务与目标并可滚动。待办页显示后端的自动建造开关、建议原因与状态，放置按钮进入普通建造预览。自动采集开关显示后端的开关值，读档后立即同步，仍可用键盘操作。
- 设置的 `存档` 打开 `读取存档`，固定三行显示槽位名称、时间与空位或损坏状态。空位可直接保存，覆盖和载入使用独占确认弹窗并默认聚焦 `取消`。Esc 优先取消确认，再关闭列表。建筑删除共用确认样式与默认焦点。全局仓库弹层与独立采集脚本已移除，仓库建筑详情继续显示自身库存。
- 建筑缩略图、分类图标和工人头像经 `PanelAssets` 从清单读取。窗口输出变换与控件变换的合成倍率不高于 `0.6` 时选择小图，否则用标准图。两档分别为建筑 `120×108 / 64×58`、分类 `24×24 / 14×14`、头像 `32×32 / 18×18`。建筑卡片命中区维持 `120×108`，保留全彩图、选中态边框、自定义即时提示和横向滚动。物理倍率读取参考 `Godot_Docs/classes/class_viewport.rst` 的 `get_final_transform()`。
- 隔离 APPDATA 下以 Godot 4.7.1 RC1 无窗口执行 10 项烟测，均退出 0。新增 `tools/smoke_town_hud.gd` 覆盖经验信号、工人行复用与滚动、两类自动化、两档源图随窗口切换及真实存档覆盖和读档。`smoke_hud_layout` 在 `1980×1080` 与 `1000×720` 逻辑画布均为零失败。其余通过项为 `smoke_main_hud`、`smoke_ui_compact_hud`、`smoke_ui_inventory_and_roads`、`smoke_ui_layout`、`smoke_inspection_layout`、`smoke_music_playback`、`smoke_game_save_slots`、`smoke_building_interaction`。修复建造信息未使用的功能行泄漏后，部分运行仍出现 ObjectDB 和资源退出清理诊断。正式前台视觉与鼠标验收由主会话接续。
