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

## 常见失误与防复发

- 不把 headless、旧/错误场景或独立演示当作正式 UI 视觉证明；视觉结论以正式入口的
  运行时证据为准。
- 交互前先读取真实 UI rect，禁止猜测坐标；截图须非空、非黑并人工检查，单帧不能证明
  动态状态。发生错误或修复后必须重新验收，不能沿用旧截图。
