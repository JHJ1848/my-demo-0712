# Static Assets

## Owner

`game-静态资源管理` owns source sprite sheets, exported sprites, animation definitions,
logical asset IDs, and licensing metadata. It does not decide gameplay costs or UI layout.

## Stable Direction

- Source sheets belong in `assets/building/`, `assets/decoration/`, `assets/road/`, and
  `assets/role/`; runtime-ready items and backgrounds belong under
  `assets/processed/<scenario>/`.
- Gameplay and scenes refer to stable outputs and IDs in
  `assets/processed/manifest.json`, never to vendor filenames or absolute paths.
- Each imported third-party asset requires source URL, author, license, commercial-use
  status, attribution requirement, and target path before it is referenced at runtime.
- The project starts without production art. The first visual baseline must specify
  top-down tile scale, palette, object silhouettes, animation frame cadence, and UI icon
  treatment before assets are accepted.
- `tools/remove_sprite_background.py` is an optional offline preprocess step. It does not
  modify sources in place and requires explicit input and output paths.

## Acceptance

Validate manifest JSON or resource data, confirm every referenced logical ID resolves,
and open one representative still sprite and animation in Godot. Record the license
evidence beside the asset manifest.

## Superseded Placeholder Baseline (2026-07-12)

- `docs/assets/image-animation-request-list.md` establishes the original 3/4 oblique
  strategy visual baseline, shared `S0`/`N0` prompt prefixes, 48px grid, transparent
  background rules, and P0/P1/P2 request entries for terrain, boundaries, buildings,
  decor, workers, effects, UI icons, and loop contracts.
- This section records the removed placeholder framework for historical context only.
  The active inventory and reproduction evidence are in `assets/processed/manifest.json`.
- The P0 manifest resolves 19 static logical IDs and 13 animation logical IDs. Each
  animation has a horizontal source sheet, `.tres` SpriteFrames definition, and frame
  PNGs; the definitions enumerate 82 frame paths in total.
- Pillow validation passed for 114 PNGs: every file is RGBA, manifest dimensions match,
  terrain tiles are opaque, and transparent overlays/objects retain an alpha channel.
  Animation validation passed for sheet width, frame size, frame count, FPS, loop, and
  every referenced path. Manifest path and cache scans passed; `git diff --check` was
  clean. Representative terrain and command-hub PNGs were visually opened.
- Godot `4.7.stable.official.5b4e0cb0f` headless import passed with exit code 0: all 114
  PNGs imported without resource errors; `building_command_hub.png` resolved as
  `CompressedTexture2D` and `worker_builder_walk.tres` as `SpriteFrames`. The temporary
  `.godot` cache created for this check was removed afterward.

## Import Cache Governance (2026-07-12)

The counts below describe the superseded placeholder import and are not the current
processed-library contract.

- The 114 PNG `.import` sidecars were generated metadata, not source assets. Each one
  pointed to a cache artifact under `res://.godot/imported/*.ctex`; with the cache absent,
  launching the scene before import produced texture, `AtlasTexture`, and `SpriteFrames`
  load errors while still returning exit code 0.
- The generated sidecars were removed from the workspace. A clean isolated copy must run
  Godot 4.7 headless import first (`--headless --path <copy> --editor --quit`) and only then
  start the main scene. That sequence regenerated 114 sidecars and 114 `.ctex` artifacts,
  with zero texture/atlas/SpriteFrames/parse errors and unchanged 114 PNG, 19 static ID,
  13 animation, and 82-frame contracts.
- Treat `.import` files and `.godot/` artifacts as disposable Godot import state: do not
  hand-edit or commit generated cache references, do not retain `.godot` in the workspace,
  and keep import and scene checks serial. Before acceptance, scan for `.import` files,
  stale `.godot/imported/*.ctex` references, cache directories, and temporary logs.

## Risks And Handoff

- These are scene-ready placeholders, not production art. Some animation frames reuse
  or simplify the base geometry; `building_extractor_production` intentionally keeps a
  static silhouette while preserving its import contract.
- New replacements must update `assets/processed/manifest.json` reproducibly and retain
  the consumed output paths, anchor recommendations, and transparency contract.
- Future Godot checks should remain serial to avoid the non-resource debug socket warning
  seen when two headless processes overlapped; the serial import result was clean.

## 主场景 Alpha 导入契约（2026-07-19）

- `assets/processed/main/{building,decoration,road,role}` 的 77 个 PNG 使用 Godot
  Lossless、关闭 Mipmaps、`Fix Alpha Border=true`、`Premult Alpha=false`。这是透明边缘在
  Linear 过滤下的统一导入基线，不以 Premultiplied Alpha 作为常规修复手段。
- 该设置不能抹除源图已写入的半透明白/灰像素；仍可见白点时应清理原始 RGBA 边缘，并保持透明像素 RGB 接近相邻主体颜色后再导出。
