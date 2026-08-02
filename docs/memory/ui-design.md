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
