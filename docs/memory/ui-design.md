# UI Design And Development

## 功能与场景索引

<!-- project-memory:features:start -->
- [界面样式与资源](../rule/ui-style-assets.md) - HUD、九宫材质、组件状态、文字与边距
- [F10 布局编辑](../rule/ui-layout-editor.md) - 框选、拖动、布局保存和恢复
- [实机验收](../rule/runtime-acceptance.md) - 前台窗口、正式入口、截图与错误日志
- [图片缩放与画质](../rule/image-scaling-quality.md) - 缩略图、mipmap、离线分档与审计
<!-- project-memory:features:end -->

## 专题变更索引

<!-- project-memory:changes:start -->
- [固定背板与音乐盒](../change/ui-panel-kit-and-music-box-2026-11-12.md)
<!-- project-memory:changes:end -->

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

## 资源库存电量条（2026-11-26）

- 右上资源栏的每个 `ResourceValueBar` 在资源图标左侧显示五条自下而上点亮的短条。库存采用 `100` 为满格视觉参考，正数按 20 单位向上取整，超过 100 保持五格。这是读数提示，不影响经济系统的库存或仓储上限。
- 点亮一格使用红色，两至三格使用橙色，四至五格使用绿色，未点亮格使用深棕色。HUD 直接传入 Economy 的原始资源数量，居民条使用当前工人数量，因此资源信号和住房变化都会刷新对应读数。
- 隔离 APPDATA 下的 `smoke_resource_stock_meter`、`smoke_main_hud`、`smoke_hud_layout` 均通过，覆盖 0、1、21、60、61、100 以上及运行时资源变动。原 `smoke_hud_resources` 的资源排序与初始库存断言与当前经济配置不符，未在本任务中调整。前台 Godot 验收在重启运行时被手动 Escape 中止，未生成可提交的实际截图，需重新在正式入口完成可见窗口验收。
- 后续调整保留双列 93 × 46 单元格。库存条与图标共用垂直中线，单元格仅用淡色短线分隔共享边。实际库存增加或减少时，左侧分别显示绿色上箭头或红色下箭头，最后一次变化后 1.25 秒隐藏。箭头使用固定位置，避免挤动图标或数字。
- 正式场景 1980 × 1080 前台截图见 [资源栏方向箭头](../../artifacts/screenshots/resource-hud-stock-arrows-1980x1080.png)，截图临时触发两种箭头状态。库存扣减和入账信号由主 HUD 烟测验证，1000 × 720 逻辑布局烟测通过。


## 全局 HUD 看板风格纯统一工业矢量重构（2026-11-29）

- 技术路线决策：全面推行“纯统一工业风矢量样式系统”，所有面板底框、按钮、页签、进度条、开关、滚动条统一收口由 TownUiTheme 代码矢量绘制，彻底卸载旧位图厚涂面板（panel_status.png、panel_detail.png、button_action.png、ui.panel-kit-v2.*）；仅资源图标、建筑缩略图、分类小图标、工人头像保留位图，实现“图与框彻底解耦”。
- 视觉主题与色板（深岩蓝铁 + 矿灯暖金）：
  1) 主色调：深矿岩蓝灰底 PANEL_BG（#1E242CEB）、深炭蓝铁顶条 PANEL_HEADER_BG（#161B22F2）、深炭铁内凹槽 INSET_BG（#13171DF2）、次级金属信息条 SUBCARD_BG（#262E38EB）；
  2) 线条与高光：2px 冷铸铁主边框 BORDER_IRON（#4A5A6D）、1px 内嵌暗黄铜高光细线 BORDER_BRASS（#9A7B48）、矿灯琥珀金 ACCENT_AMBER（#E5B55A）、工坊钴蓝 ACCENT_COBALT（#2E5A82）；
  3) 文本高对比：主标题矿灯暖金 TEXT_TITLE（#F5D88E）、正文暖矿石白 TEXT_PRIMARY（#EAE4D7）、次级文本冷铸铁灰蓝 TEXT_MUTED（#9AA5B1）；兼容重映射 PAPER_INK 与 PAPER_MUTED。
- 工业双线铆钉框体工厂（draw_industrial_frame）：在各面板 CanvasItem 内部统一矢量绘制主体深岩底色填充 + 2px 冷铸铁外框 + 内缩 3px 的 1px 暗黄铜高光线 + 顶部钴蓝高光线 + 四角 3×3 哑光黄铜带阴影小铆钉，确保全分辨率下锐利利落零模糊。
- 核心交互与局部修整：
  1) 资源栏居民满员电量条语义修复：新增 set_capacity_meter(current, capacity)，在 10/10 满员时亮满 5 格铁锈红预警，彻底消除原本满员仅亮 1 格红的语义反错；
  2) 自动采集开关重构：宽度微调至 148px（保留 3.24px 物理安全间隙，与右侧资源栏零相交），改用深岩蓝铁底板 + 微倒角工业金属拨片轨道（36×18，开启苔绿 #4B8B56，关闭深炭 #13171D），彻底解决挤字与消除突兀手机胶囊绿；
  3) 工人监控列表末行裁切修复：滚动窗口底部增加 12px 留白 padding 并规范行高 34px，彻底消除末行在底边框被半截裁断的观感；保持 WorkersPage/Rows 层级兼容测试契约；
  4) 详情抽屉面板去位图化：卸载 panel_detail.png，类别徽章改钴蓝底金字，缩略图框改深炭内凹槽，信息行改次级金属条，存储槽改深炭金属槽，操作按钮统一切换为工业矢量按钮；
  5) 纯矢量滚动条重构：移除旧位图滑块，统一采用纯矢量深炭槽 + 蓝铁滑块（hover 矿灯金）；
  6) 建造分类栏五页签与矢量高光：保持基础/生产/存储/贸易/装饰五分类标准轨高（128px），选中页签左侧增加 3px 矿灯金高光竖条与钴蓝强调底。

## 基础建造链详情（2026-11-29）

- 建造托盘只显示基础和生产页签，沿用主场景给出的住宅、木材加工厂和矿井三张卡及解锁提示。矿井悬浮成本、放置成本和加工厂详情从现有快照显示木板。托盘缩略图继续读取清单的 `ui.build-tray.building.13.standard` / `compact` 两档。
- 任务广场详情将快照中全镇木材、石材和木板余额并列显示在同一行。加工厂按 `building_type == "sawmill"` 显示木材输入与木板输出，数量取自实时消耗和产出行。库存、配方与状态牌共用小尺寸资源图标。
- 矿井详情使用 `production_options` 的输出资源为石矿、铁矿、煤矿配图，以 `selected_production_id` 表示当前选择。只派发配方 ID，由经济系统切换并回推快照。库存和状态刷新时保留选项未变的矿种菜单，避免打断选择。
- 隔离临时 APPDATA 下，定向无窗口烟测通过两种逻辑画布、三种矿种切换、菜单打开时刷新、广场库存、加工配方和建造成本。使用进程内临时贴图代替尚未落地的矿井和木板素材后，`smoke_foundation_loop` 通过，含采集、施工、三种矿种及存档回读。正式资源和前台视觉验收由主会话复验。

## 右上资源栏接入木板展示（2026-11-29）

- 资源清单与排序：`SECONDARY_RESOURCE_ORDER` 于 `"stone"` 后加入 `"plank"`，总资源项扩充至 13 项。2 列网格中第 3 行为木材/石材，第 4 行左列为木板（正下方对应木材），符合 2 木转 1 板的加工流转直觉。
- 面板几何与尺寸扩展：维持 2 列网格（宽度 242px 不变，左侧与自动采集开关保留 3.24px 安全间距），单元格保持 93×46px 与 4px 间隙及 26px 边距。7 行内容总高 346px，`TopResourceBoard` 面板总高由 350px 扩展至 400px（`TownUiTheme.TOP_RESOURCE_SIZE = Vector2(242, 400)`），纯矢量框体自适应拉伸无失真。
- 奇数末行分隔线治理：`_draw_resource_dividers` 竖线绘制条件补充 `and i + 1 < strip.get_child_count()`，消除第 7 行第 1 格右侧无相邻单元格时的孤立悬空竖线。
- 零重叠与动态联动：右侧整列小地图、自动采集开关、音乐盒及工人监控均随资源栏底边动态推移，在 1980×1080 与 1000×720 下均留有安全余量，实现零重叠、零裁切。


## 游戏选项、资源稀缺度与放置网格（2026-12-02）

- 「设置 → 游戏选项」按共享配置定义分组显示参数、单位、范围及当前值。编辑即时持久化，恢复默认同步回显，稀缺度刷新周期可选 1 或 5 模拟秒。小窗口保留可点击的设置入口，弹窗滚动列表与固定底栏分开，Esc 返回设置。正式场景的画布缩小时，弹窗正文按显示像素保持可读。自动采集开关已从 HUD 及 F10 布局移除。
- 除人口外，资源五格读取经济模块每秒公布的 `level`。从充足到严重紧缺依次亮五至一格，颜色依次为苔绿、黄绿、琥珀、橙、红。无当前需求也显示绿色五格。库存收支箭头即时跟随广场余额变化。图标下方的净速率取最近十模拟秒全镇收入减消耗，图标悬浮提示同时列出全镇持有、广场可取、两项累计量和两项十秒毛流速。居民继续使用现有人口与住房容量。[经济快照约定](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)
- 放置和移动建筑时，网格按真实指针格及附近建筑、自然资源占地的几何中心向外淡出，默认半径 10 格。建筑占地用琥珀色，资源占地用蓝色，放置预览沿用可放绿色与冲突红色。每十格粗线使用带符号的全图坐标。资源占地按场景变更更新空间索引，相交网格边只绘制一次。
- 主会话在正式前台留存了设置页、放置网格和木材提示。木材快照为全镇 214 件、广场 200 件、净增 9.5 件/秒。速率数字按可用宽度排版，悬浮提示保留两位小数。设置页数字步进按钮与滚动条之间的控件净空为 6 像素。[游戏选项](../../artifacts/screenshots/town-resource-dispatch-20261202/01-game-options.png) · [放置网格](../../artifacts/screenshots/town-resource-dispatch-20261202/02-placement-grid.png) · [资源收支](../../artifacts/screenshots/town-resource-dispatch-20261202/03-resource-flow-1280.png)
- Godot 4.7.1 RC1 的定向烟测 `smoke_game_options`、`smoke_grid_hotspots`、`smoke_resource_stock_meter` 验证了窄窗布局、设置读回、正负坐标网格、人口独立和正式场景收支。另用两个独立进程验证了保存后重启的参数回显。较早的 HUD 综合回归仍含 12 项资源、建造卡结构、自动建造与厨房待办的旧断言。引擎参考为只读 Godot_Docs 下的 `classes/class_window.rst` 和 `classes/class_canvasitem.rst`。

### 木石阶段建造栏和读档时的库存动效

- 建造栏在原有轨道内垂直居中显示「基础」「生产」。基础页显示居民房，生产页依次显示木材加工厂、矿井。三张卡显示全彩建筑图及当前解锁提示。`smoke_foundation_loop` 验证了实际切页和建造流程，`smoke_hud_tabs` 验证旧分类动作会保留当前卡片，`smoke_ui_compact_hud` 验证了窄窗布局。
- 读档时，旧 HUD 离开场景树后仍可能收到最后一笔库存更新。资源栏记录该余额，只有箭头的 Timer 在树内才开始 1.25 秒的动效。离树更新、重新挂载后的收支箭头及在途运货的正式存档槽均通过回归，日志中没有 Timer 启动错误。引擎参考为 `Godot_Docs/classes/class_timer.rst` 的 `start()`。
- 本次综合 HUD 回归中，页签布局、三张卡的贴图和解锁提示均通过。两份综合脚本还按旧版 12 项资源断言，当前界面为 13 项。部分脚本在退出时仍报告对象或资源未释放。

### 工厂详情的实物库存（2026-12-02）

- 生产建筑详情直接显示主场景的「厂内原料」「待运成品」和运行状态。两行库存按物资显示图标、实有件数和悬浮说明，多种物资可横向滚动查看。右侧「独立货仓」只计普通货格占用。选中建筑后，收料、生产与提货均刷新当前详情。
- 正式前台读档后点击木材加工厂，1980×1080 画面显示工人 1/1、运行中、厂内 16 木、待运 1 板、独立货仓 0/20。保持详情打开时，物资数量随收发货更新。1280×720 窗口的截图可见两组完整标签、图标和数量，截图文件为 1280×698 像素。[宽屏截图](../../artifacts/screenshots/town-resource-dispatch-20261202/04-sawmill.png) · [窄窗截图](../../artifacts/screenshots/town-resource-dispatch-20261202/05-sawmill-1280.png) · [运行时数据](../../artifacts/screenshots/town-resource-dispatch-20261202/runtime.json)
- `smoke_inspection_layout` 在正式场景向已选加工厂送入 18 木，四个生产周期后核得 10 木、4 板。取走全部木板后显示 0 板，再向普通货仓送入 3 石后单独显示 3/20。此用例同时覆盖 1000×720 与 1280×720 的栏位边界。`smoke_inspection_alignment`、`smoke_foundation_loop` 和 `smoke_resource_stock_meter` 一并通过。资源栏回归使用测试专用静音夹具，详细退出日志无 MP3 播放实例遗留。

### 建筑操作与工地图标（2026-12-06）

- [透明 AI 原图](../../assets/source/ui/town-icons/actions-and-worksites.png)按三列两行排列。上排是升级、移动、删除，下排是增员、运行、停工。建筑详情通过 `PanelAssets.townIcon(key)` 取 24×24 图标，按钮仍为 96×36。广场招聘和地图缺工共用同一张矿工加号原画。地图通过 `townIcon(key, "world")` 取 48×48 增员贴图或 54×54 齿轮。增员图已含加号，勿再额外画圈或加号。
- 运行齿轮围绕原图轴孔 (767, 767) 顺时针转动，停工齿轮静止。在窗口外观和交互上，缺工仍优先于普通运行标识；选中时保留用料、产出和人数详情，缺工徽标显示在详情上方。
- 扩充时在 `assets/source/ui/town-icons/` 添加透明 PNG，在 [烘焙工具](../../tools/prepare_town_icons.py) 的 `SHEETS` 指定列数、行数、从零计数的格坐标、语义键和目标尺寸。需要旋转时填写轴孔的原图像素坐标。运行 `python tools/prepare_town_icons.py --import-textures`，会按透明边界裁切、等比居中、预乘 alpha 分步 Lanczos 缩小，更新清单记录并定向导入。HUD 关闭 mipmap，地图开启并继承世界层过滤。无需导入角色动作库。
- [原尺寸静态对照](../../artifacts/screenshots/town-icons-20261206/native-size.png)展示暗色按钮与草地上的贴图。七个变体的画质审计均为 1:1、OK，外缘透明，运行齿轮在成品上的轴心偏差为 0 像素。Godot 4.7.1 RC1 的 `smoke_town_icons`、`smoke_status_overlay_anchor`、`smoke_building_interaction` 定向回归通过，覆盖按钮宽度、动作、禁用、缺工优先级、旋转与选中详情。主会话在独立存档中固定三种状态，核对了 1600×872 的游戏画面和选中详情。[替换前](../../artifacts/screenshots/town-icons-20261206/before.png) · [替换后](../../artifacts/screenshots/town-icons-20261206/after.png)。详情布局和对齐回归也已通过。

### 六座生产与交易建筑（2026-12-06）

- 建造栏保留基础、生产、贸易三页。厨房与农场沿用编号 2、1，炼钢厂、市场、工作坊、牧场依次为 14 至 17。市场在贸易页。右上栏用三列六行容纳 17 项，肉类、羊毛、皮革、手工品也可用于仓储、工人携带、配方和选中状态牌。
- 详情用经济快照的每秒消耗与产出显示多项配方，用等级、上限、升级材料和在途状态显示升级进度。市场显示出售规则与最近成交。厂内原料、待运成品按图标和数量成对换行，普通货仓仍单列。状态栏禁用横滚，超高内容可纵滚。工作坊四项五位数和牧场三种产出在定向回归中均完整可见。
- [货物原图](../../assets/source/ui/town-icons/goods.png)按上排肉类、羊毛，下排皮革、手工品排列。运行 `python tools/prepare_town_goods.py --import-textures` 生成 64 和 36 像素图标，以及 120×108 和 64×58 建造卡，并登记六座建筑各四向静帧、工作图集。世界图由模型专题提供和导入。单帧 320×320，原点 (160, 202.16)，底座投影宽 284。工作图集 6 列 4 行，每秒 10 帧。[卡面和图标尺寸对照](../../artifacts/screenshots/town-six/hud-native-size.png)

### 分层木板与羊皮纸主题（2026-12-06）

- 本轮用户指定木板、纸张和多材质按钮，替代此前纯色面板要求。沿用已有内容安全区、交互节点和语义图标。纸面使用深墨，暗木与蓝底使用浅字，升级用金底深字，删除用红底。镇名矿徽、铆钉、包角、分隔饰件均为独立图层。
- 参考共享美术库的精灵图裁切和项目已有透明图烘焙方法。复用主会话生成的 [底材](../../assets/source/ui/town-skin/surfaces.png)与[配件](../../assets/source/ui/town-skin/fittings.png)，通过 [prepare_town_skin.py](../../tools/prepare_town_skin.py) 处理。新增材质时在 SURFACES 或 FITTINGS 定义源区、逻辑尺寸和切边宽度，独立饰件切边为零。运行 `python tools/prepare_town_skin.py --import-textures`，按透明边界裁切、预乘分步缩小、混合中心区相对边，生成两倍分辨率 PNG 并定向导入。清单键为 `ui.town-skin.<名称>`，记录源区、尺寸、切边像素和哈希。现有 16 个图层与六座建筑的 68 项资源均核对了实际文件、哈希、尺寸和导入结果。
- [TownSkin](../../src/ui/town_skin.gd) 通过 `PanelAssets.skinLayer` 取图，缓存纹理。各角固定尺寸，边条和底纹按接近原尺寸的完整块平分，使用连续目标边界逐块绘制，避免九宫平铺 UV 回绕处的亮线。装饰单独等比绘制。通过 `TownUiTheme.surface` 指定材质、内容边距和调色，添加组合面板时在 TownSkin 中定义各层次序。状态按钮、输入槽、滚动条和弹窗共用这套资源。
- HUD 监听逻辑画布变化，按当前安全边距重排，再恢复 F10 手动移动或缩放的根节点，保留抽屉开合。新布局用 `custom_transform` 区分默认停靠与手动坐标。旧布局没有标记时保留与当前默认值不同的坐标和缩放，旧档在其他画布保存过的默认位置也可能因此被保留，可用 F10 恢复默认。缩小窗口时临时夹紧手动位置，回切可恢复。小窗口将视口字形采样下限设为 1，按栏位空间增大正文、库存和详情，恢复高分屏后沿用原字号与自动采样。
- 游戏选项按窗口可用空间缩放内容根节点，数字微调采用深木底浅箭头。引擎参考为 Godot_Docs 下的 `classes/class_window.rst`、`classes/class_viewport.rst`、`classes/class_spinbox.rst`、`classes/class_stylebox.rst`、`classes/class_texture2d.rst` 和 `classes/class_flowcontainer.rst`。
- `smoke_hud_layout` 在同一实例依次切换 1280×720、1024×768、1440×900、1920×1080、2560×1440、3440×1440 并回切。超宽逻辑画布为 2580×1080，库存和地图右边距均为 24，日志与托盘无重叠。另测抽屉、F10 手动位置、旧格式、重置。 `smoke_game_options` 检查窗口内容覆盖、箭头底材和滚动可达性，`smoke_ui_theme` 检查材质导入、切片边界与纸面文字，`smoke_town_goods_ui` 覆盖六座真实建筑详情及多尺寸大数换行。这些是隔离脚本检查，实际像素观感由主会话前台验收。
- 主会话前台复验图中，1024×768 与 1280×720 的游戏选项纸面覆盖到窗口右下角，微调箭头在深木底上可辨。对照 3840×2160 工作坊，旧图中央的贯穿亮线已消失。该轮截图后又调整了详情内距，让放大字体后的四项五位数原料无需纵滚。最后的间距调整已通过脚本检查。主场景编译和 15 组定向回归通过，包括此前失败的贸易页、三列库存、广场 10 个住宿位、升级操作区、纸面文字和 F10 布局。测试夹具静音，正式音乐不变。

### 2026-12-06 分层主题前台复验

最终详情间距调整后，使用独立测试城镇，在可见的 Godot 主窗口依次切换 1024×768、1280×1024、1366×768、1440×900、1920×1080、2560×1440、3440×1440、3840×1080、3840×2160，并在切换前后检查 1280×720。每次均核对实际输出尺寸，默认布局的九个主面板没有越界或相互覆盖。游戏选项逐尺寸留图。4K 工作坊纸面无贯穿亮线。1024×768 的次要文字仍较小。此检查未覆盖不同显示器的系统 DPI 切换和所有手动布局。

[720p](../../artifacts/screenshots/town-integration-20261206/hud-1280x720.png) · [32∶9](../../artifacts/screenshots/town-integration-20261206/hud-3840x1080.png) · [4K](../../artifacts/screenshots/town-integration-20261206/hud-3840x2160.png) · [小窗口游戏选项](../../artifacts/screenshots/town-integration-20261206/options-1024x768.png)

### GD-NORM-006 · HUD 默认布局与 F10 恢复顺序（2026-12-06）

- 首次排版仍等标题脱离原容器后再居中缩放轴、计算默认布局并注册。注册会马上应用对应存档，因此先注册地图和设置入口，再计算音乐停靠点并注册音乐。抽屉以展开矩形注册，随后收起，窄屏继续隐藏。
- 画布变化时先保留开合状态，按新尺寸计算整套默认停靠点，供 F10 更新重置基准并恢复自定义变换。再用实际左缘恢复抽屉停靠点与开合。菜单切换和缩放后的右栏共用 `_dock_right_rail`，手动音乐只更新显隐，自动音乐跟随地图，最后按实际空间停靠工人监察栏。默认排版与恢复后两次停靠的输入不同，应保留顺序。布局编辑器、存档格式和延迟调用时机均未改。
- 使用 Godot 4.7.1 RC1 在独立临时工程和用户目录对照。前后各 187 项检查通过，16 份状态记录逐字节一致，覆盖初次进入、宽窄往返、F10 保存与重载、重建场景、抽屉、菜单及重置。手动音乐在逻辑画布 800×600 时夹至 (430.115, 482) 并隐藏，回宽后恢复 (920, 510)、缩放 1.134615 且可见。引擎参考为 Godot_Docs 下的 `classes/class_viewport.rst`。
- 前后 `smoke_hud_layout`、`smoke_ui_compact_hud`、`smoke_main_hud`、`smoke_game_options` 均退出 0。同期冻结版本的 `smoke_ui_layout` 均退出 1，147 项通过、11 项失败，涉及层级选择、拖拽、文字输入、保存反馈等，另有绘制时机和已释放对象报错。`smoke_town_hud` 均退出 1，自动建造开启状态与缺粮厨房建议两项失败。两组错误和断言清单前后一致，未修改测试。本轮核对逻辑布局，未做前台像素对照。

### GD-NORM-010 · 建造卡重建后的 F10 父级引用（2026-12-06）

- 正式 Main 在基础、生产之间切页会释放旧卡片。回到基础页时新卡片复用原路径，旧缓存仍指向已释放的父级。两张卡的 Artwork 和 ProgressLabel 共四项可稳定复现。直接载入时，生成撤销快照还可能先遇到已释放的子控件。
- `ui_layout_editor.gd` 在快照遇到已释放子控件时重新扫描。扫描清理失效实例对应的原父级和默认值，让同路径新控件按当前实例登记。存活控件继续保留换父级前的默认值。读取与恢复父级时先用 `is_instance_valid` 判断，避免先转换已释放对象。布局版本和保存键保持不变。引擎参考为 Godot_Docs 下的 `classes/class_object.rst` 与 `classes/class_@globalscope.rst`。
- 隔离工程同一组探针前后对照，重新进入 F10、直接加载、重建默认值三组分别从 9/6/11 项失败变为 28/24/31 项全通过，退出码均从 1 变为 0。新卡片默认字号设为 19 后，加载保存值显示 12，重置回到 19。另验存活标题恢复原父级、撤销重做、再次保存。重排 187 项检查前后通过，16 份状态逐字节一致。HUD 布局、紧凑 HUD 和主 HUD 回归均退出 0。
- 同期 009 带重建断言的布局回归中，失效转换报错从 7 次降为 0，卡面变换与显隐保存通过。该版仍有扫描范围、关闭时取消框选两项既有断言失败，退出码前后均为 1。本单未更改这两处交互规则或正式测试，未做前台画面对照。

### GD-NORM-012 · F10 可见扫描与隐藏布局（2026-12-06）

- `get_scanned_child_ids()` 和 `select_scanned_child()` 按原顺序只开放当前在树中可见的非 Container 子控件。扫描仍穿过容器，查询时用 `is_visible_in_tree()` 判断自身及父级显隐。父级重新显示后即可查到子项。目录在此基础上只列未锁定的 TextureRect。引擎参考为 Godot_Docs 下的 `classes/class_canvasitem.rst`。
- 内部索引保留隐藏项，保存、载入、撤销和重做继续包含其变换、文字与显隐。查询与快照共用 010 的失效实例检查，建造卡重建后可直接查询新实例。布局格式、画布点击和框选逻辑未改。
- 隔离工程对照中，显隐探针从 15/25 提升到 25/25，退出码从 1 变为 0。隐藏布局记录和 16 份重排状态前后逐字节一致。重建、直接加载、重排分别通过 28、24、187 项，三组 HUD 回归均退出 0。
- 同期 009 版 `smoke_ui_layout` 从 165/167 提升到 166/167，扫描由 142 项变为实际可见的 130 项，旧版布局与卡片重建通过。关闭 F10 时取消未完成框选仍失败，故前后均退出 1。本单未改正式测试，未做前台像素验收。

### GD-NORM-013 · 退出 F10 取消未完成框选（2026-12-06）

- 用户确认退出即取消框选。原来关闭编辑器只清选择、拖动和缩放，重新进入后移动或松开鼠标仍能提交旧矩形。`set_editing_mode(false)` 现在同时清空框选活动标记、起点、矩形和追加标记。正常松开、Ctrl/Shift 切换成员及布局存档保持原样。
- 隔离工程通过 `Viewport.push_input` 送入 F10、鼠标和修饰键事件，覆盖重开后移动再松开、直接松开、关闭期间松开，以及后续普通框选和追加选择。临时探针从 33/47 提升到 47/47，009 正式布局回归从 166/167 提升到 167/167，两者退出码均从 1 变为 0。由此关闭 012 遗留的框选问题。输入接口参考为 Godot_Docs 下的 `classes/class_viewport.rst`。
- 显隐、重建、直接加载、重排分别通过 25、28、24、187 项，三组 HUD 回归均退出 0。隐藏布局记录和 16 份重排状态前后逐字节一致。未改正式夹具，未做前台像素验收。

### InspectionPanel 工作音效紧凑行与仓满预警高亮（2026-12-11）

- 在 `src/ui/inspection_panel.gd` 中保持 `STATUS_KEYS`（3 项）与 `FACTORY_STATUS_KEYS`（5 项）行数不变，不改动 `_long_rows` 槽位契约（`_long_rows.get_child_count() == 3`）。
- 独立紧凑行 `_work_sound_row`（`WorkSoundRow`，高 `24px`）挂在 `_details` 内、`_actions_box` 之前，默认隐藏；仅当快照包含非空 `work_sound_label`（去除首尾空白后非空）时显示。左侧 `Label` 展示 `工作音效：<work_sound_label>` 并启用 `clip_text`、`OVERRUN_TRIM_ELLIPSIS` 与完整悬浮提示；右侧 `WorkSoundPreviewButton` 采用 `TownUiTheme.apply_button_theme(..., "wood")` 工业按钮样式（`50×24px`，`12px` 字号，垂直居中），点击发出 `action_requested.emit("preview_sound")`。隐藏或 `clear_inspection()` 时同步清空文案与悬浮提示。
- 安全区高度保护：当 `_work_sound_row` 显示时将 `_details` 的 `separation` 由 `TownUiTheme.GAP_SMALL`（`4px`）动态收紧至 `2px`（隐藏时恢复 `4px`），确保市场双行交易区、工作坊四项五位数原料与 `200` 货仓在 `1024×768` 缩放放大字号下仍完整落在 `382×442` 面板的 `330×390` 安全区内，底边零溢出且无 `work_sound_label` 时保持既有零像素差异。
- 状态预警高亮：`_make_detail_row` 对归一化键名 `"状态"` 的值包含 `"独立货仓空间不足"`、`"仓库空间不足"`、`"缺少独立仓库"` 或 `"已停产"` 时，在羊皮纸浅底上使用深铁锈红 `TownUiTheme.PAPER_LOSS`（`#a12a1d`）保证高对比度（替代此前过浅的 `TownUiTheme.TEXT_DANGER`），其余状态保持 `DETAIL_INK`。
- 隔离 `APPDATA` 无头校验结果：
  - `tools/smoke_inspection_alignment.gd` 退出码 `0`（`INSPECTION_ALIGNMENT_SMOKE_OK`）。
  - 定向压力验证（覆盖无/空白/超长 `work_sound_label`、试听信号、两类预警高亮及 `1280×720`、`1024×768` 缩放、`3840×2160` 下的市场与工作坊 `382×442` 安全区边界）退出码 `0`。
  - `tools/smoke_inspection_layout.gd` 在并行修改 `src/economy/economy.gd` 前退出码 `0`（`INSPECTION_LAYOUT_SMOKE_OK`）；经济专题落盘独立仓库停产规则与 `FOUNDATION_BUILDING_INDICES` 新增索引 `5` 后，该烟测第 246 行在无独立仓库的旧矿井夹具中因经济停产断言石材数量失败，且 `main.gd` 尚未同步索引 `5` 资源路径，待主会话联调经济与主场景后统一复跑。

### 底部建造托盘补回存储页签（2026-12-11）

- 在 `src/ui/hud_controller.gd` 将 `BUILD_TABS` 更新为 `{"基础": "base", "生产": "production", "存储": "storage", "贸易": "trade"}`，顺序固定为基础、生产、存储、贸易，露出独立仓库（`WAREHOUSE_INDEX = 5`，`category = "存储"`）分类入口。
- 几何与图标核算：4 项页签按钮保持 `114×24px` 与 `2px` 竖向间距，总高度 `4×24 + 3×2 = 102px <= BUILD_RAIL_SIZE.y (128px) <= 托盘安全区高度 (132px)`，在 `BuildTabRail`（`ALIGNMENT_CENTER`）内垂直居中且不溢出底部托盘安全区；图标通过 `PanelAssets.categoryIcon("storage", _compact_build_art)` 自动读取 `manifest.json` 的 `ui.build-tray.category.storage.standard / compact` 两档资源，选中态与缩略图切换沿用既有动态遍历逻辑。
- 隔离 `APPDATA` 无头校验结果：
  - `Godot --headless --check-only --script res://src/ui/hud_controller.gd` 退出码 `0`。
  - `tools/smoke_ui_layout.gd` 退出码 `0`（`ui layout smoke: PASS`）。
  - `tools/smoke_hud_layout.gd` 在 `1980×1080`、`1000×720` 及多档分辨率缩放下，4 个页签的 `24×24` 图标加载、图文净空、托盘安全区与卡片滚动窗断言全部通过，仅在旧第 179 行硬编码 `rail.get_child_count() == 3` 处触发 2 次旧断言失败（交由 `validation-tools` 专题统一适配 4 页签烟测）。

### 右上角资源卡建造选址与升级悬浮双色高亮（2026-12-11）

- `src/ui/resource_value_bar.gd` 新增 `COST_HIGHLIGHT_NONE (0)`、`COST_HIGHLIGHT_SUFFICIENT (1)`、`COST_HIGHLIGHT_INSUFFICIENT (2)` 与 `set_cost_highlight(state, required_amount)`、`get_cost_highlight()`、`get_stock_amount()`。高亮采用 `_draw()` 在 `Rect2(Vector2(1, 1), size - Vector2(2, 2))` 纯背景绘制底衬与 `2px` 边框，不增删子节点且不改变 `93×46` 单元格几何：充足态为琥珀金框（边框 `#c67d10`、底衬 `Color(0.92, 0.72, 0.22, 0.24)`）并维持基色文字；不足态为铁锈红框（边框 `TownUiTheme.STOCK_METER_LOW`、底衬 `Color(0.76, 0.19, 0.13, 0.22)`）并将数值文字高亮为 `TownUiTheme.PAPER_LOSS`。`set_amount_color()` 记录 `_base_amount_color`，确保清除高亮时恢复基色而不覆盖居民满员红字。
- `src/ui/inspection_panel.gd` 新增 `upgrade_hover_changed(cost: Dictionary)` 信号：`_show_upgrade()` 绑定升级按钮（含缺料禁用态）的 `mouse_entered` / `mouse_exited`，满级不亮，运输中（`upgrade_pending`）仅取尚未送达的剩余缺口；`show_inspection()` 重建动作按钮前保留悬停状态并屏蔽旧按钮离树触发的 `mouse_exited`，重建后经 `call_deferred("_sync_upgrade_hover_state")` 无缝保活防闪烁；`clear_inspection()`、`set_expanded(false)` 与 `NOTIFICATION_VISIBILITY_CHANGED` 不可见时立即发射 `{}` 清零。
- `src/ui/hud_controller.gd` 公开 `set_build_cost_highlight(cost)`、`clear_cost_highlights()` 与 `get_active_cost_highlight()`，并连接 `_inspection_panel.upgrade_hover_changed`。合并规则为升级悬浮优先覆盖建造选址，离开升级按钮后自动恢复建造高亮。库存判定优先读取 `_economy.get_snapshot()`（未绑定时回退 `bar.get_stock_amount()`），在 `bind_economy()` 监听 `resources_changed` 并在 `set_resource_scarcity()` 同步重算，实现库存增减实时跳色。
- 隔离 `APPDATA` + `--headless --audio-driver Dummy` 校验结果：
  - `resource_value_bar.gd`、`inspection_panel.gd`、`hud_controller.gd` 三脚本 `--check-only` 均退出码 `0`。
  - `tools/smoke_hud_layout.gd`、`tools/smoke_ui_layout.gd`、`tools/smoke_hud_resources.gd`、`tools/smoke_resource_stock_meter.gd`、`tools/smoke_inspection_alignment.gd` 五项全量 PASS，退出码 `0`。
  - 临时定向脚本验证（已清理）：覆盖双色切换、几何零抖动、`resources_changed` 实时跳色、禁用态升级按钮悬浮、刷新重建防闪烁与 `upgrade_pending` 剩余缺口、升级优先覆盖及离开恢复、满级不亮、收起/隐藏/清空自动归零、居民满员红字保护及无 `Economy` 回退，输出 `COST_HIGHLIGHT_VERIFY_OK` 并退出 `0`。

### 2026-12-12 首页、加载、游戏选项与公会主题（UI-1212 / DESIGN-2）

- 首页保留继续与载入入口，缺档时禁用。新建显示女木匠海报，载入显示男矿工海报，取消或 Esc 恢复原画。弹窗按主画布的实际比例居中。首页和加载页暗角用单个插值四边形，避免分段透明矩形叠出深色线。嵌入窗口的确定和读档在本次输入处理完后切场景，修复真实鼠标松开时视口提前离树。
- 按主场景的地图、角色和经济规则只读校验。手动位优先 foundation-town.slot-N.json，缺失才查 main-scenario-world.slot-N.json，均认可 .commit。损坏的现行档不被旧档替代。新建和手动恢复先用独立路径启动，Main 就绪并复核快照后才发布到自动档。写入失败保留原档、清理暂存并回到首页。两次场景交接沿用 BGM 播放状态。
- 加载页优先静音视频，目标就绪满 0.5 秒才能点击或按键跳过，自动进入需已就绪且累计展示至少 3 秒。长加载在约 7.8 秒冻结视频，0.85 秒内用模糊过渡至同构图静帧，保留底图不透明。退出只稍微压暗画面。
- 游戏选项沿用 Window、open()、_fields。40 项共用配置范围与步长，使用对齐滑轨和真实读数，范围移入提示。派工刷新只取 1 或 5 秒，保留三项流量不能全零的保护，四分之一步长完整显示。首页负责自己的遮罩，游戏中沿用 HUD 的暂停和遮罩。总音量 master_volume 默认 100%，零值静音。首页和直接进镇均在面板初始化时应用 Master，不修改音乐盒增益。拖动即时更新，松开、停顿 0.35 秒、关闭或离树时合并写入 town-game-options.cfg。
- 复用 PanelAssets.skinLayer 与 TownSkin.layer 的 ui.town-skin.guild-* 清单。两种背板与六种按钮使用连续九宫，角宽约为 slice_px 的一半，窄栏按实际内边距收缩。共用 apply_slider_theme、标题、徽章、分隔件、矿车与关闭图标。参考共享库 interface、sprites 的可复用分层与手工核对方式，保留已交付封面和视频。Godot_Docs 对照 classes/class_slider.rst、class_window.rst、class_audioserver.rst、class_scenetree.rst、class_texture2d.rst、class_canvasitem.rst 和 class_string.rst。
- Godot 4.7.1 RC1 隔离无头、Dummy 音频验证。正式选项 235 项与首页加载 69 项通过。两条嵌入窗口真实鼠标路径修复前各报一次 viewport.cpp:3632，修复后 10 项通过且无该错误。独立参数与布局 504 项、缩放交互 30 项、海报与数值 245 项、存读档与进入 29 项、历史位与跳过 7 项、拒绝写入 6 项通过。使用 14 张实际 PNG 在临时工程开启 mipmap 导入，主题烟测及 172 项九宫、贴图与控件检查通过。首页烟测退出有 1 个 RefCounted 警告，HUD 布局断言通过但退出时 panel-open.ogg 偶有残留。正式导入由素材专题负责，像素效果和听感由主会话前台验收。

- 前台增量复核记录：手动位窗口 1600×900 下有约 95×67 像素的右、下留黑，新建窗口 1920×1080 下有约 14×8 像素。无头检查发现底板逻辑尺寸正确，嵌入 Window 却继承了 0.808 / 0.970 的主视口采样。_fit_poster_dialog 改为先设置物理尺寸，再设置逻辑尺寸、独立采样与居中，沿用游戏选项窗口的顺序。七档宽高下同一探针由 289 项中 10 项采样失败降为 0，覆盖底板、居中、取消和读数。鼠标新建和手动载入两条路径通过。无头不能代替前台像素复查。引擎参考 Godot_Docs/classes/class_window.rst 和 classes/class_viewport.rst。
- 共享工程 14 张公会贴图已导入，已移除到图前的旧材质替代逻辑。用正式贴图重跑主题、172 项控件、235 项选项、69 项首页与加载均通过，首页退出仍报 1 个对象残留。

### 2026-12-12 首页轮播、加载抖动与视频徽章（ALBUM / JITTER / LOGO）

- 首页开场沿用 title-screen-bg.png，依序播放 town-01 至 town-10 再回到原画。title_gallery.gd 只常驻当前画和下一画两层，约第 2 秒异步请求下一张，单幅 12 秒，末 1.6 秒叠入。慢盘时等到资源就绪才淡化，底层一直不透明。title_gallery.gdshader 围绕中心改变采样范围，最大缓推 1.8%，菜单与背景矩形不缩放。新建、载入或设置弹窗暂停时钟，关闭后接着原进度。离开首页时保留读图协程到取回请求，避免纹理被加载器长期持有。
- 参考共享库 interface、sprites 的背景与界面分层做法，保留项目画风和原始视频，不引入额外运行时依赖。06 至 10 分别是午后锯木工坊、黄昏炼钢、山谷高架铁路、初雪松林与石屋、星夜水坝。用内置 ImageGen 分别创作，1672×941 母图归档到 assets/ui/source/town-gallery。项目根运行 node tools/prepare_gallery_second.cjs（需要 sharp），从 (4, 2) 取 1664×936，保持原生像素，不放大或锐化。五张运行图在 assets/ui/processed/town-gallery，独立工程按同一路径导入，启用 mipmap。清单统一由素材专题管理。
- 加载视频与静帧共用一个 16∶9 居中覆盖矩形，静帧只在布局变化时更新中心，最大呼吸缩放 1.012，模糊峰值 5 像素。跳过提示行预留高度。六档尺寸（1024×768 至 3840×2160，含超宽）每档模拟 1200 帧，提示显隐时矿车、进度条、百分比纵向位移由 15 逻辑像素降至 0，视频与静帧的控件边界差归零。原女木匠视频 190 帧背景特征跟踪中，第 69、70 帧连续横移约 −2.43 和 +1.48 像素，末帧约 −2.58 像素。此处只修界面，原片未改动。
- TownSeal 在独立媒体层按原片 (1740, 900) 和直径 136 像素投影，跟随画面裁切，不跟窗口右下角走。仅对木匠视频启用，视频及溶解阶段保持不透明，转静态后用 0.35 秒淡出。徽标不接收输入。参考 Godot_Docs/classes/class_resourceloader.rst、classes/class_videostreamplayer.rst、classes/class_viewport.rst、tutorials/shaders/shader_reference/canvas_item_shader.rst。
- 阶段验证使用独立用户目录及 Godot 4.7.1 RC1 无头脚本。首图和 06 至 10 实际纹理循环、弹窗、缓存、mipmap 共 13562 项通过，9 档徽标几何与状态 54 项、选项 235 项、弹窗 289 项和真实鼠标输入新建与读档 10 项通过。三次预载期间离树，修复前均残留，下次读取后仍在缓存，修复后均释放。此时 01 至 05 和徽章 PNG 尚未交付，首页正式回归 80 项唯一失败是缺少前五幅，退出仍有 1 个 RefCounted 警告。待合并后复验整套循环和徽章遮盖。全库初次审计仍有 134 项违规，06 至 10 在 1024×768、1280×720、1920×1080 的保守比例下界均高于 0.5，最终登记与前台验收由统筹汇总。

### 2026-12-12 加载页镇徽宽窄屏联验（LOGO-1212）

- 此项替代上文“跟随画面裁切”的旧处理。已使用正式稳像视频和 160×160 镇徽。原方案在 1024×768 只显示了 5.69 像素宽的徽章，3840×1080 下完全看不到。按共享库 interface、sprites 的分层与透明边缘检查方式复用原图，不修改原片。
- 木匠视频按 1920×1080 源坐标取景，16∶9 和 16∶10 保持原位置。其余比例若可避开白星半径 60 像素的区域，则把星完整裁出并把完整镇徽放在右下。否则校正裁切，让星留在徽章不透明圆心下。实际导入贴图按 136 像素显示时不透明半径约 65.68 像素。视频、溶解与第一帧静图使用同一矩形，静帧淡出徽章不重排。只有缩放窗口跨过取景分界时才会切换裁切策略。小视口必要时收窄 780 宽的居中托盘，避开徽章。矿工静图保持居中。
- 只读基线和当前实现运行同一版 tools/smoke_title_loading.gd，188 项从 11 处失败变为全通过，包含正式十幅海报轮播、徽章、进镇和存档路径。两次退出均有原有的单个 ObjectDB 残留警告。另用项目 canvas_items + expand 在 14 档分辨率采样完整 0.85 秒溶解，785 项全通过。无头检查验证几何、时序和导入纹理，前台观感由主会话复核。引擎参考 Godot_Docs/classes/class_control.rst、classes/class_vector2.rst、classes/class_rect2.rst。

### 2026-12-12 水利设施等距显示（HYDRO-DRAW-1212）

- WaterworksController 在道路同级接入 src/world/waterworks_view.gd。configure 采用 BuildGrid 格心和两轴投影，sync 按设施 ID 更新，变更路径才重建。preview 支持整条有效路线、缺料红色方案、无效光标格及空字典清除。施工显示轮廓、进度和干渠，完工后切换水流。空场和纯桥场停止处理，仅在导航版本变化时复核既有渠格的道路盖板。
- 参考共享库 sprites、dimensional-drawing 的锚点与投影方法。复用模型专题在 assets/processed/main/waterworks 的 12 张正式贴图，均按 0.5 倍显示。木石桥按轴从远至近铺设，两端干岸各一桥头。四向水车单帧 256×256，(128,176) 对准湿格格心，深度按单格实体计算。石渠沿路线共用转角顶点，waterworks_flow.gdshader 沿入镇方向流动，与 16 帧水车的 10 FPS 动画共用 set_rate 控制的模拟时间。引擎参考 Godot_Docs 下 classes/class_sprite2d.rst、classes/class_arraymesh.rst、classes/class_canvasitem.rst 和 tutorials/shaders/shader_reference/canvas_item_shader.rst。
- 独立工程导入正式图，水车四方向可见宽 81 至 81.5 世界像素。木石两轴组合各采样 45591 点，通行带最低合成不透明度 0.997，接缝中心均为 1。Godot 4.7.1 RC1 无头 smoke_waterworks_view.gd 全部 335 项通过，含连续转角、锚点、建拆道路、暂停与三倍速。水网专项和 Main 编译通过。验证专题改按实际到岗周期采样后，完整联测 224 项通过，最终退出码 0。前台渲染、镜头缩放下的水岸遮挡与动态观感由统筹验收。

### 2026-12-12 水利实机观感续修（HYDRO-DRAW-1212）

- 对照统筹的 hydro1/canal.png、bridges.png，沿用共享库 sprites 的实际尺寸核对方法，取现有 town_river.gdshader 的深浅水色。槽宽从 0.68 格增至 0.92 格，保留 0.96 格盖板。石沿分顶面与侧壁，两岸错缝。反光改成两组顺流水丝，与局部入水碎浪共用水车的模拟秒。桥下软影按整跨静态绘制，接触层仅在完工后出现，位于河面与道路之间。贴图、镜头和玩法未动。
- Godot 4.7.1 RC1 隔离显示专项 352 项、完整联测 224 项全过。按水心两侧 UV.y 在 ±0.25 内的 258048 个点计算着色公式，亮度第 99 百分位由 0.842 降至 0.689。此值为混合前的数学采样，实际缩放下的石槽、桥影与水花由统筹前台复验。参考 Godot_Docs 下 classes/class_canvasitem.rst、classes/class_shader.rst 和 tutorials/shaders/shader_reference/shader_functions.rst。

### 2026-12-12 首页标题牌（TITLE-CLEAN-1212）

- 首页标题牌仅保留镇徽、「开拓者小镇」和分隔装饰。镇名下不加玩法说明、需求描述或占位空行。沿用容器居中，1980×1080 下牌高由 160 收至 128，菜单间距保持 22。参考 Godot_Docs 下 classes/class_boxcontainer.rst。
- 隔离工程四档尺寸 52 项布局和菜单检查、首页加载回归 188 项通过。加载回归退出仍有既有的单个 ObjectDB 残留警告。已有游戏窗口和 MCP 占用，本次未做前台截图。

### 2026-12-12 首页存档目录与弹窗（SAVE-1212-01）

- 首页沿用公会主题和标题牌约束。当前进度由 SaveCatalog.probe 探测，载入列表分别读取 auto_slots 与 manual_slots，只有历史也可载入。上方为最新优先的自动历史，下方为五个固定档位。两组独立滚动、跟随焦点，显示镇名、本地创建与上次保存时间，旧档未知时间标「未知」。空位和坏档不可载入。选档复用 LoadingScreen.read_world 完整校验，历史先复查所属目录，沿现有快照暂存流程恢复到热档。
- 新建只查当前进度文件是否存在。弹窗先显示，首次使用才异步请求对应海报，同一首页内复用，快速切换不会串图。目录不变时复用行。参考共享库 interface、dimensional-drawing 的分组与边距检查，以及 Godot_Docs 下 classes/class_resourceloader.rst、classes/class_scrollcontainer.rst、classes/class_time.rst。
- Godot 4.7.1 RC1 隔离无头下，同一热档和三份旧格式真实存档（每份约 199 KB）单次对照，首页入树 1738→139 ms，新建首次回调 671→2.4 ms，载入 745→15.2 ms，后续各五次均低于 8 ms。仅为脚本回调，未计显示帧和海报就绪。独立历史恢复与六档布局检查 174 项、正式首页加载回归 208 项通过。退出有 33～34 个 ObjectDB 残留提示，隔离对照提前加载 Main 时降为 1 个。未在首页引入主场景预载，前台由验证专题复核。

### 2026-12-12 左下倍速与自动采集（FIELD-1212-1）

- 消息框上移，暂停、1×、2×、3×、自动采集同排停靠建造栏上方。1980×1080 时消息和倍速同宽 382，倍速行位于 (24,820)，高 48，上下各约 6 像素。窄窗保留倍速和开关。勾选框独立发 toggle_auto_gather，复用主场景自动化快照无信号同步，暂停和变速都不会改勾选状态。
- Godot_Docs 下 classes/class_basebutton.rst、classes/class_checkbox.rst、classes/class_control.rst。隔离 smoke_simulation_speed 109 项、含关闭采集后存档再开启和读回的扩展检查 116 项、smoke_hud_layout 和 smoke_ui_compact_hud 通过。smoke_town_hud 的自动建造开启、缺粮提示两项在修改前 HUD 同样失败。

### 2026-12-12 建筑卡剪影和前置提示（TOWN-1212-1）

- 建筑热区 120×108，上方 84 高等比显示缩略图，底部 24 高只写建筑名。refresh_build_card_art 仅对 Artwork.self_modulate 乘黑或恢复白色，保留原图透明轮廓，标准和紧凑档共用判定。悬停读主场景的 lock_reason 和材料费用，解锁时同步移除悬停中的旧条件，缺材料不锁卡。沿用 PanelAssets 两档图，参考共享库 sprites 与 Godot_Docs 下 classes/class_canvasitem.rst。
- 新缩略图 20 张尺寸和透明通道通过。隔离 smoke_hud_tabs 40 项和 10 栋建筑四档分辨率往返 434 项通过，含真实鼠标事件悬停厨房、补入牧场完工记录后缺料解锁。旧 smoke_main_hud 仍有 8 项要求在名称行显示前置原因，与本单冲突。前台视觉由验证专题统一核对。

### 2026-12-12 首页存档行右侧间距（SAVE-1212-01 复验）

- 首页两个 ScrollContainer 与镇内存档面板一致，使用 SCROLL_MODE_RESERVE，并按主题滚动条宽度加 GAP_SMALL 设置 scrollbar_h_separation。参见 Godot_Docs 下 classes/class_scrollcontainer.rst。仅在建组时设置，保持原目录和读档逻辑。
- 1280×720 隔离坐标投影，原自动按钮右缘约 x=922，滚动条左缘 x=916，固定按钮右缘 x=926。调整后两组右缘均为 x=908，留缝 8 像素。六档窗口、0/1/6/10 份历史、滚动条四种显隐组合、双时间和 Tab/Esc 探针 604 项通过，首页回归 208 项通过，退出仍有原 34 个 ObjectDB 残留警告。前台由验证专题复核。

### 2026-12-13 工人列表拖拽与生产岗位（ROSTER-1213-1）

- [工人列表](../../src/ui/worker_monitor_panel.gd)整行捕获左键，按下保存工人 ID 和画布坐标，超过主场景拖动阈值一次性交接 begin_monitor_worker_drag。列表更新不改按下时的工号，滚轮继续交给滚动容器。跟随、取消、落点及固定派工由主场景和调度处理。
- [PanelAssets](../../src/ui/panel_assets.gd) 按世界人物 avatar_index 偶男奇女复用透明头像。沿用静态资源专题离线导入的 128×128 及其 mipmap，列表与岗位用线性多级过滤取 32 档，紧凑布局不再换回旧头像。共享库 sprites 和 interface 用于核对透明边缘、原有材质与交互状态。
- [生产岗位](../../src/ui/worksite_slots.gd) 在详情缩略图右侧复用最多四个按钮，按 worker_capacity 开放，按 worker_slots 标示金色「驻」、蓝绿「兼」和空位。悬停见姓名，点击固定岗通过 HUD 发往 release_fixed_worker，按下后换人则不解除。双击建筑的兼职呼叫仍走原入口。参考 Godot_Docs 下 classes/class_control.rst、classes/class_inputeventmouse.rst、classes/class_basebutton.rst、classes/class_button.rst。

### 2026-12-13 市场成交与升级（LEVEL-1213-1）

- [建筑详情](../../src/ui/inspection_panel.gd)的市场成交复用配方流式排版，主场景向详情根传 last_sale，其中 goods 为卖出货物数量字典，gold 为本次所得。每组图标和数量整体换行，名称、交易规则由 HUD 即时提示优先在抽屉外展示。
- 升级按当前等级 → 目标等级显示。材料读取 upgrade_cost，配送后按 materials 显示送达量/总需求并区分送齐与未齐，悬停升级仍按余量高亮资源。锁定原因用主场景操作提示，已满级不展示下一档成本。控件缓存与检查方式见 Godot_Docs 下 classes/class_flowcontainer.rst、tutorials/editor/command_line_tutorial.rst。
- 锁定时显示 upgrade_unlock_level，配送时优先按 upgrade_remaining 高亮尚未送达的材料。两单均已与主场景字段对照，隔离 Godot 4.7.1 RC1 对 HUD 及依赖执行 --check-only 通过。未启动游戏，列表拖入、岗位解除、成交和升级展示待用户确认。

### 2026-12-13 地图工人图例（CONTINUE-1213-01）

- [PanelAssets](../../src/ui/panel_assets.gd) 的清单过滤必须保留 `ui.worker-portrait.` 前缀。[地图图例](../../src/ui/minimap_control.gd) 通过 texture 读取 0.map、1.map，独立于列表与岗位的 workerPortrait。隔离资源检查修复前两项图例均缺索引，恢复后图例 68×68、75×75 和两张 128×128 头像全部实际加载，4/4 通过。未启动游戏，展开地图目验待用户确认。
