# UI Style And Asset Rules

## Scope

This rule defines shared UI presentation, asset-reference, layout, and visual acceptance
requirements. Interaction ownership and UI state behavior remain in
`docs/memory/ui-interaction.md`; asset provenance, import, and manifest implementation
remain in `docs/memory/static-assets.md`.

## Style And Layout

- Preserve approved texture aspect ratios and visible borders. Size a container around
  the source or use an approved prepared variant; do not stretch it to fit.
- The shared visual language is a mine/town wooden-board sticker layer: icon-first,
  compact, and readable over the world. Do not substitute pure text where an established
  resource, action, or status icon is required.
- Categories use an icon tab plus square name/art card. Selection is shown inside that
  card; mouse and keyboard shortcuts must dispatch to the same selection source.
  Tooltips and previews carry the extended text rather than making the card text-heavy.
- Use anchors, containers, and margins that are relative to the containing UI region.
  Do not use arbitrary viewport-positioned controls, manual absolute placement, or
  layouts that can overflow their parent.
- Centralize fonts, text styles, colors, theme overrides, and measured NinePatch content
  margins in the shared UI theme. Components must consume them instead of carrying local
  font, palette, or unmeasured inset copies.
- Define visible normal, hover, pressed, disabled, selected, and focus states where the
  component supports them. Keyboard focus order, contrast, readable text, and touch-safe
  targets are required accessibility checks.

## UI Asset References

- UI images, icons, and textures resolve through logical IDs in
  `assets/processed/manifest.json`; add or change manifest records through the asset
  workflow rather than embedding vendor filenames or absolute paths.
- Do not restore deleted placeholder paths. A replacement must preserve the consuming
  logical ID or update every approved consumer through the manifest contract.
- Use approved or produced bitmap assets for status variations when those variations need
  artwork; this does not require generating a new bitmap for every possible state.

## Acceptance

- Capture visual evidence at each supported target and the required narrow layout. Verify
  backgrounds exist; text, images, focus indicators, and state changes have enough inset
  and remain inside their containers without overlap, clipping, stretching, or overflow.
- A grid/card highlight must not cover or duplicate the item's art. Test the component's
  relevant normal, hover, pressed, disabled, selected, and focus states where supported.
- Record screenshot paths and any resolution-specific limitation with the task evidence.

## 图层层级规范 (Z-Index Hierarchy)

所有贴图与场景元素的图层层级必须遵循统一的标准规范：
1. **最底层（底图/地板块/道路）** (`z_index <= -2`): Background (`-20`), BuildGrid (`-5`), Roads (`-2`)。
2. **第二层（自然装饰物）** (`z_index = 0`): Decorations 节点组（开启 Y-sorting）。
3. **第三层（建筑与实体角色）** (`z_index = 10`): Buildings 与 Roles 节点组（统一开启 Y-sorting，实现正确的伪 3D 前后遮挡）。
4. **第四层（浮动 UI/状态标识/建造虚影）** (`z_index >= 100`):
   - 建造进度条 `_progress_bar_root` (`z_index = 100`, `z_as_relative = false`)
   - 生产建筑工位状态牌 `WorksiteStatusPlate` (`z_index = 100`, `z_as_relative = false`)
   - 资源采集标记图标 `GatherMarkStatusIcon` (`z_index = 100`, `z_as_relative = false`)
   - 建造预览虚影 `PlacementPreview` (`z_index = 110`)

## 常见失误与防复发

- 不把 headless、旧/错误场景或独立演示当作正式 UI 视觉证明；视觉结论以正式入口的
  运行时证据为准。
- 交互前先读取真实 UI rect，禁止猜测坐标；截图须非空、非黑并人工检查，单帧不能证明
  动态状态。发生错误或修复后必须重新验收，不能沿用旧截图。

## 详情面板规范 (Inspection Panel)

- **操作按钮布局**：底部操作按钮栏（如升级、移动、删除等）无论显示多少个功能按钮，都必须保留统一的排版布局和等宽的预留占位。即使当前只有一个可用按钮，也不能将其横向拉伸铺满全屏，必须留出空位保持整体UI框架的一致性。
- **术语与样式统一**：所有涉及移除、摧毁实体功能的操作，统一规范术语为“删除”，禁止混用“拆除”等异名。所有的交互按钮必须采用统一的标准UI背景材质板（如 `button_action.png`）配合文字说明，禁止使用代码硬编码的纯色黑底白边（FlatBox）或其他临时样式。

## 建造栏与跟随悬浮面板规范 (Build Tray & Placement Info)

- **建造栏卡片**：底部建造托盘中的建筑项彻底移除卡片背板 UI（保持背景透明），直接使用建筑原画贴图并将贴图尺寸放大 1.5 倍（120×108）展示，不在卡面上叠加文字标题；建筑卡片不做任何置灰/变暗处理（包括资源不足场景），始终保持全亮度显示。
- **建造卡悬浮提示**：鼠标悬浮在建筑贴图上时立即（无延迟）显示自制提示面板（`HUD/BuildCardTooltip`），不使用系统 `tooltip_text`；面板锚定在卡片正上方居中、避开光标遮挡，内容为建筑名称 + 建造材料（每项材料使用对应资源 ICON + 数量，不使用文字资源名）。
- **跟随鼠标信息盘**：进入建造模式选中建筑后，跟随鼠标放置虚影的悬浮面板整体适度缩小收紧，面板高度必须根据实际展示的信息行数 $x$ 动态计算调整（公式 $a \cdot x + b$），严禁使用固定大高度导致底部留出大量空白；内容统一居左定格对齐：
  1. 标题：建筑名称保持原有字体大小，居左显示。
  2. 建造材料与占地：显示“建造材料 <icon> 数量 · 占地 4×4”（去除 `m` 单位，文本字体加大为 Body 档位）。
  3. 详细功能：使用“消耗”与“产出”替代原本的“输入/输出”（如 `消耗 <icon> 1/s`、`产出 <icon> 20/s`、`功能 工人上限 <icon> +5` / `存储 20单位`）。
  4. 移除放置可行性状态文字提示（不显示 `可放置` / `不可放置` 底部文本）。
- **资源 Icon 替代与悬浮提示**：涉及任何资源名称处，必须统一采用对应的资源 Icon 图标替代文字名称，并且 Icon 必须开启悬浮提示（`tooltip_text`），让玩家悬浮在图标上时能明确查看资源中文名称。

## 全局图标优先与悬浮提示框规范 (Icon-First & Hover Tooltip Rule)

- **全局图标优先原则**：全局 UI 界面尽最大可能使用和复用项目现有的纯净 Icon 图标替代纯文字说明；仅在现有图标库无法表达核心语义时，才按需少量生成新图标以节约生成额度。
- **全量悬浮文本框说明**：凡使用 Icon 图标承载资源、状态或功能入口的位置（如右上角资源栏中的木材、石材、食物等图标及各类快捷功能图标），均须支持鼠标悬浮即显的自制文本框提示（例如悬浮在木材图标上显示 `木材`）。
- **提示框最高渲染层级与防光标遮挡**：所有悬浮提示框（Tooltip）必须挂载于高于软件光标/常规 HUD 面板的最顶层 UI 层级，且提示框锚点必须相对鼠标热区（`32x32` 自定义光标范围）做避让偏移，严禁提示框图层位于鼠标 ICON 下方导致文字被鼠标指针遮挡。

## 矿镇工业矢量 UI 主题规范（2026-11-29 定版，替代旧木板/羊皮纸混搭）

- **彻底终结位图面板与矢量混搭**：所有 HUD 面板底框、二级弹窗、按钮、页签、进度条、开关、滚动条统一由 `src/ui/ui_theme.gd`（`TownUiTheme`）的程序化工业矢量样式系统绘制，禁止再在面板/按钮底板上混用 `panel_status.png`、`panel_detail.png`、`button_action.png`、`inspection_row_sticker_*.png`、`ui.panel-kit-v2.*` 等手绘位图底板。仅资源图标、建筑缩略图、分类小图标、工人头像与自定义鼠标指针保留位图，实现“图与框彻底解耦”。
- **统一矿山工业色板（深岩蓝铁 + 矿灯暖金）**：呼应主场景蓝瓦工坊、锻铁矿车、石砖底座与暖黄矿灯。
  1. 主面板底色：深矿岩蓝灰 `#1E242CEB`（压暗收拢，不与地图争抢焦点）；顶栏深炭蓝铁 `#161B22F2`；内嵌凹槽 `#13171DF0`；次级卡片 `#262E38EB`。
  2. 双线工业框体：外框冷铸铁 `#4A5A6D`（`2px`）+ 内嵌极细暗黄铜高光 `#9A7B48`（`1px`）+ 四角极简哑光铜铆钉，选中/悬停激活亮矿灯琥珀金 `#E5B55A`。
  3. 按钮与强调色：常规按钮深蓝铁 `#283647F0`（边 `#4E6985`），悬停 `#334A63F5`（金边 `#E5B55A`），主强调呼应蓝瓦顶 `#2D5A82F5`。
  4. 文本与信号色：标题矿灯暖金 `#F5D88E`，正文暖矿石白 `#EAE4D7`，次要石板灰 `#9AA5B1`；状态色保持低饱和工矿质感（苔绿 `#56A864`、熔炉橙 `#DC8B35`、铁锈红 `#D1544B`）。
- **布局与节点兼容**：重构仅替换视觉样式与细节排版修整，保持既有 HUD 面板屏幕位置、相对比例及 `TopResourceBoard/Artwork`、建造卡 `Artwork` 等关键节点结构不被破坏。
- **开关控件升级**：右上角“自动采集”开关摒弃现代手机嫩绿圆胶囊，统一改为工矿指示拨片开关并留足文字宽度防止右侧“开/关”裁切；居民卡电量条按 `现有人口 / 住房上限` 显示负荷（满员 `10/10` 满 5 格红，低负荷绿色）。

## 开关控件规范 (Toggle & Slider Switches)

- **自动采集开关**：右上角“自采”开关保留统一的标准 UI 材质背板（`button_action.png`），内部集成标准的 40×20 胶囊形状轨道 + 16×16 Y 轴垂直居中圆形滑块组成的滑块开关（Slider Switch），包含 0.15s 平滑滑块位移与绿/棕颜色切换，右侧带有清晰的“开/关”状态说明。

## 2D 地图遮挡与 Y-Sort 层级规范 (Isometric Depth Y-Sorting)

- **动态层级管线**：`$World` 根节点及其子容器（`Buildings`、`Roles`、`Decorations`）统一开启 `y_sort_enabled = true`，且同层容器 `z_index` 统一恢复为 `0`（`Roads` 保持 `-10` 沉底）。
- **脚底基准锚点**：建筑的 Y 轴排序锚点定位在网格占地菱形的最下角顶点（`footprint_anchor`）；工人的 Y 轴排序锚点位于其双脚着地点。使得工人移动到建筑北侧时自然被遮挡，移动到南侧时自然呈现于建筑上方。
