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
