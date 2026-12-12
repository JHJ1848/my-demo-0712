# Static Assets

## 功能与场景索引

<!-- project-memory:features:start -->
- [资源管线](../rule/asset-pipeline-architecture.md) - 母版、发布库、缓存及清单
- [图片缩放与画质](../rule/image-scaling-quality.md) - 缩略图、mipmap、离线分档与审计
- [建筑美术流程](../rule/building-art-workflow.md) - 母模、四向、四时代、货位与入口
<!-- project-memory:features:end -->

## 专题变更索引

<!-- project-memory:changes:start -->
- [分辨率缓存与资产目录](../change/static-assets/2026-11-08_按需多分辨率图层缓存与资产目录治理规范.md)
<!-- project-memory:changes:end -->

## Owner

`game-静态资源管理` owns source sprite sheets, exported sprites, animation definitions,
logical asset IDs, and licensing metadata. It does not decide gameplay costs or UI layout.

## 施工分件图集（2026-12-12）

- BUILD-IMPL-1212-02 使用 [分件帧](../../assets/source/forma/construction/frames/) 的 `00.png` 至 `24.png`，按 5×5 行优先原像素打成 [8 张四向图集](../../assets/processed/main/building/construction/)。清单键为 `main.building.construction.<成品文件名去扩展>`。居民房单帧 320×320，地面中心 (160,202.16)，投影宽 284。木材厂单帧 320×272，成品底边 y=266。沿用同向成品的缩放与偏移，收料 0–5、搭建 6–23、竣工 24。
- [打包工具](../../tools/pack_construction_stages.py) 先用 `python -B tools/pack_construction_stages.py --stage <隔离工程根目录>`，隔离导入时启用无损、mipmaps 和修复透明边缘，原命令追加 `--publish` 复核源帧、导入参数及缓存 MD5 后发布。工具不写共享缓存。本机另按授权仅补缺失的 8 组缓存，缓存不入库。
- 隔离副本未经重导入，用 `ConstructionView.sheet` 直接读取全部 200 帧，原级与前两级 mipmap 均保留透明边界，8 套末帧在三档均与成品一致。缩放审计 8 项通过。全部同时解码含 mipmaps 为 96.35 MiB，按在建朝向共享加载。

## 水利设施（2026-12-12）

- [水利母模和出图脚本](../../assets/source/forma/waterworks/)由建模专题维护。清单用 `waterworks.<文件名去扩展>` 对应 [12 张世界图](../../assets/processed/main/waterworks/)。四向水车每张 4×4 帧，单帧 256×256，锚点 (128,176)。两材质、两轴的桥段及桥头均为 96×128，锚点 (48,64)。世界层按 0.5 倍显示。
- [离线工具](../../tools/prepare_waterworks_assets.py)取 +X 水车首帧，沿 +X 拼接两端桥头和两节桥面。用 `python -B tools/prepare_waterworks_assets.py --publish` 重烤[三枚图标](../../assets/ui/processed/waterworks/)并登记，导入后去掉 `--publish` 核对清单、哈希和 mipmaps。菜单使用 `ui.waterworks.wheel`、`ui.waterworks.wood_bridge`、`ui.waterworks.stone_bridge`，100×92 图对应 50×46 控件，紧凑显示复用 mipmaps。
- HYDRO-ASSET-1212 缩放审计 15 项均为 0.50。核对 PNG 和导入描述的 SHA-256 后，仅补齐本机缺失的 15 组 `.ctex` 与 `.md5`，源文件和缓存 MD5 均匹配，缓存不入库。界面专题已在 `PanelAssets._entry` 放行 `ui.waterworks.`。隔离工程直接使用这批缓存，无需重新导入，12 张世界图与 `PanelAssets.texture` 读取的 3 枚图标均通过尺寸和 mipmaps 检查。

## 林木与石料（2026-12-13）

- TREE-ART-1213-02 及用户追加石料替换。用 imagegen 的[第二版树木母图](../../assets/source/tree-art-1213/trees-final.png)与[岩石母图](../../assets/source/tree-art-1213/rocks.png)原位更新主地图 002–005、016–017 和矿区 008。[旧图和原标定](../../assets/source/tree-art-1213/previous/)可恢复。首版 `trees.png` 保留作参考。005 沿用果树 ID 和玩法，外观改为成熟阔叶树。树桩、桥梁、矿井及资源图标未改。
- [加工工具](../../tools/prepare_tree_art_1213.cjs) 用 Sharp 对透明母图分切、分步 Lanczos 等比缩小，`node tools/prepare_tree_art_1213.cjs --publish` 发布。新地皮中心、宽度和树根见 [ResourceArt](../../src/world/resource_art.gd)，树干近根半径按 002–005 估测为 11/256、7/256、18/384、13/384。四款树冠横向余量均大于 3.6%。地皮按左右角对齐，纵深依原图。7 张缩放审计通过，原导入描述开启无损、mipmaps 和透明边缘修复。编辑器重新导入后待用户视觉确认。

## 林木、石材与食材（2026-12-12，旧版标定）

- 采用 imagegen 两张独立母图和 Sharp 分切。第一批部分树梢碰到画布边缘，完整树木均改取第二批。母图、两张食材候选和七张旧版及原清单条目在 [resources-1212](../../assets/source/main/resources-1212/)。复用现有入口，未修改玩法或存档。清单以 `main.decoration.NNN` 定位，运行路径为 `assets/processed/main/decoration/item-NNN.png`。
- FIELD-1212-2 · `001/002/003/004/005/016/017` 依次为树桩、松树、杨树、常青雪松、苹果树、浅花岗岩、深板岩。清单的 `anchor_recommendation` 保留树干入土点或旧石基中心。`ResourceArt.tree_root` 仅对 001–005 返回斧击用入土点的源像素坐标，其他纹理返回 `Vector2.INF`。
- TREE-FEEDBACK-1212-2 · [ResourceArt](../../src/world/resource_art.gd) 按母图地皮左右角标定，`ground_center` 返回两角中点，`ground_width` 返回水平间距，随纹理尺寸换算为源像素。其他纹理分别返回 `Vector2.INF` 和 0。256 宽图按上列顺序地皮宽为 236、169、157、146.5、137.5、243、244.5。场景以占地投影宽除以地皮宽等比缩放，中点对齐占地中心。树冠可外伸，手绘地皮纵深与网格存在差异。待用户视觉验收。
- 沿用 [原分切工具](../../tools/prepare_meadow_resources.cjs) 的裁切框、透明度处理和 Lanczos，直接从 390–498 像素宽母图区域缩至 256 宽，高度取 `2 × round(128 × 裁切高 / 裁切宽)`。旧工具的 `--publish` 会恢复 128 宽及旧底边锚点，不能直接重发本批。清单按 128 像素显示宽登记（4 格常规或 2 格双倍），小格使用 mipmaps。隔离 Godot 读回 7 张图均有 8 级 mipmaps，三档共 21 组中心换算通过。新局 4 格树只选 002–005。
- 旧档通过 `crop_remaining` 表示果实存量，无独立成熟或耗尽贴图。苹果图只代表树种，树莓和南瓜保留在 `candidates/`，不新增资源点。石材与树木正式版均为静态。
- [风动小样](../../output/tree-1212/spruce-loop.webp)和 [Blender 工程](../../output/tree-1212/spruce/spruce.blend)独立于正式游戏。使用 Blender 5.3 实体枝条和针叶，固定正交相机、主光、根干及地面，按枝条连接点分相位摆动。48 帧、16 fps、3 秒，实测第 49 帧与第 1 帧全部变换相同。未验收游戏内动画性能。
- `output/tree-1212/.gdignore` 为空文件，隔离试作工程和预览帧。后续独立试作沿用此约定，在各自目录放置标记。正式贴图仍从 `assets/processed/main/decoration/` 加载。

## 公会界面资源（2026-12-12）

- [母图](../../assets/ui/source/guild-skin/)经 [Sharp 分切工具](../../tools/prepare_guild_skin.cjs) 清理半透明底、保留纹章与车轮轮廓，分步 Lanczos 缩放。14 项使用 `ui.town-skin.guild-` 前缀，通过 `PanelAssets.skinLayer` 和 `TownSkin.layer` 加载。两块背板 480×302，`slice_px=52`，目标角约 26 像素。六枚按钮 200×76，`slice_px=26`，目标角约 13 像素。九宫中段一次伸展，保留原有高光渐变。
- 纹章、滑块头、关闭、齿轮、分隔线、矿车依次为 63×64、18×18、30×30、32×32、120×26、40×35。按 `smoke_ui_theme.gd` 的多尺寸皮肤约定启用 mipmaps，14 项在隔离工程读回有效且有 mipmaps。连同七张资源点和三张背景，24 张运行图均通过尺寸审计。全库另有历史违规 134 项。

## 小镇资产库（2026-12-12）

- SCENE-1213-2 · 资产库 `scene_bridge.py` 复用音乐鉴权。用 `GET /api/scenes` 查已导入项，`POST /api/scene?slot=…&name=…` 上传单个 MP4、MOV、WebM 或 OGV（≤256 MiB）。响应和 `assets/source/video/scenes.json` 记录槽位、原名及原件 SHA-256。原件按哈希存入同目录 `originals/`，替换前把旧片按哈希留在 `backups/<槽位>/`，清单发布失败则恢复旧片。源目录用 `.gdignore` 隔离。
- 静音 Theora OGV 沿用 24 fps、质量 8，等比限制在 1920×1080 内。V01、V04 对应 `assets/video/loading-miner.ogv`、`loading-carpenter.ogv`，V03、V02 对应 `assets/video/gallery/title.ogv`、`town-08.ogv`，G01–07、G09、G10 对应同目录 `town-XX.ogv`。原静态图和视频 UID 保留。服务端已核对 Theora 编码和带密钥的查询，正式上传由主会话执行，画面待用户确认。

- GEMINI-MUSIC-1212-2 · 双击相邻资产库的 `启动小镇资产库.cmd`，打开[素材录制清单](http://127.0.0.1:8765/#recording)。[02] 的 `music_bridge.py` 由资产库 `app.py` 同端口加载，原下载页的 `启动音乐导入.cmd` 也启动它。集成页使用服务内存密钥，无需保留下载目录。原下载页存在时，正式端口复用或创建该页专用 `bridge-key.js`，密钥不入库。[09] 维护清单页面，[06] 负责游戏播放。
- 支持 MP3、WAV、M4A、FLAC、OGG、AAC，单首最多 128 MiB、20 分钟。原件按 SHA-256 留在 `assets/source/audio/gemini/`，运行版为 `assets/audio/bgm/collected/<id>.mp3`，48 kHz 双声道。两份文件就绪后原子更新同目录 `library.json`。H01 和 B01–B04 各留一条当前记录，BGM 可追加，同曲换槽不重复，替换保留旧文件。隔离验证覆盖六格式、重复、换槽、并发、鉴权与写入失败。未导入正式音乐，拖入及游戏试听待用户验收。

- [02] 静态资源负责音源授权和加工。[09] 负责[小镇资产库 · 网页试听切换与验收](validation-tools.md)。在相邻目录 `C:/jhj/Develop/Project/my-demo-0712-asset-desk/` 运行 `python -B app.py`，打开[本机音频库](http://127.0.0.1:8765/#audio)按固定编号试听对比。切换正式资产和备份流程见[网页试听、切换与验收](validation-tools.md)。
- 网站 `audio/library.json` 以 `id` 定位 `SFX-001` 至 `SFX-026`，跨会话引用使用编号。查 `file` 取站内文件，查 `origin` 和 `source` 溯源，查 `target` 取游戏槽位。编号不随排列改变。
- 按 SHA-256 对照，合辑 0–9 秒的建筑、工人、按钮、展开、收起、低语低声、低语高声、采石、采木、广场取货依次对应 `SFX-001/004/006/010/012/015/017/019/022/024`。
- [十段试听和来源表](../../output/town-foley-1212/README.md)记录 Kenney、rubberduck、Cici Fyre、themightyglider、Delta12 Studio 的六组 CC0 音源及逐段采样。通过截段变速、滤波和叠混制作五段 Vorbis 与五段 PCM WAV，三段点击主峰均在 17 毫秒内，低语取无词元音。已验证解码及资产页格式，未在此专题写入游戏音频。采集声跟成功获得物料，广场取货单独发音。

## 首页与加载素材（2026-12-12）

- `ui.title.screen-bg`、`ui.loading.carpenter-still`、`ui.loading.miner-still` 已有清单记录，母图与成品哈希相符。三张图按 1920×1080 显示，比例 1.0，新增违规为零。已从隔离工程补齐三份 PNG 导入描述和本机缓存。原工程忽略 `*.import` 与缓存，其他机器需先导入。
- Godot 4.7.1 RC1 无头加载三图成功。女木匠静帧右下角木纹有局部修补，未见白色星形残留。`assets/video/loading-carpenter.ogv` 为无音轨的 1920×1080 Theora，24 fps 共 190 帧，Godot 实播至结束，报告 7.917 秒。最初 34,584,919 字节版本已备份，后续稳像见下。

### 13 个场景稳像（SCENE-1213-STAB）

- 相邻资产库 `stabilize_scenes.py` 使用 `scan`、`process`、`publish` 三步。13 份原件与导入片共对应 2590 帧，逐帧时间戳均为 24 fps。每帧按 38 个区域跟踪，鲁棒拟合排除局部运动，只校正背景平移。从原件一次采样，最大水平 2.57、垂直 0.72 像素，边缘延拓，未裁切、插帧或变焦。
- 保留 V01、V03，替换其余 11 片。替换组背景帧间位移 RMS 均值 0.706 → 0.127 像素，首尾背景偏差均值 0.763 → 0.084 像素。局部形变及主体动作未消除。[逐片数据与哈希](../../assets/source/video/stabilization-1213/report.json)中 `previous` 对应 `assets/source/video/backups/<槽位>/<previous>.ogv`，13 份均可恢复。该批离线处理，后续新上传不会自动稳像。

### 女木匠视频稳像（JITTER-1212）

- 压缩包内 `5ab3d3bf` 原片与旧正式片在约 2.88 秒同时出现 2.54 像素的背景横跳。[处理脚本](../../tools/stabilize-loading.py) 从原 MP4 追踪七处背景，保留慢变化，仅校正快速平移。直接对原生 YUV 平面各采样一次，最多水平 2.29、垂直 0.41 像素，边缘延拓，不裁切、不变焦。视频标识和镇徽图层均保留。
- [独立区域跟踪复测](../../output/town-stabilize-1212/motion.json)显示中央 640×420 像素范围的相邻帧位移峰值从 2.33 降至 0.41 像素，均方根从 0.615 降至 0.146 像素。画面中人物转头等独立动作保留。正式片 31,592,611 字节，隔离 Godot 4.7.1 RC1 播放至结束，原分辨率、帧率、时长、静音均不变。
- [原片备份、复核数据和复现说明](../../output/town-stabilize-1212/README.md)。直接重跑 `prepare_loading_media.py` 的视频转码步骤会覆盖稳像结果。前台联验关注第 2.8–3.0 秒、镇徽和末段转场。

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

## 工人待机动画资源 Phase 1 / 集成计划（2026-08-01）

- **Phase 1 已完成/已验证（仅资源）：** 保留原始 `assets/role/worker-idle-sheet.png`，通过 `tools/pack_worker_idle.py` 生成有序的 8 帧 `assets/processed/main/role_anim/idle/001.png`–`008.png` 与 `idle-animation.json`。帧使用共享 `210×329` 画布、`bottom_center` 锚点 `[0.5, 1.0]`，输出 `77×120`，元数据记录 `fps=4`、循环和源/帧哈希；本阶段未改运行时脚本。
- **Phase 2 已完成/已验证（运行时）：** `main` 将 8 帧挂到每名工人的 `idle_frames`，`WorkerManager` 仅在路由完成的待机路径播放；行走仍使用既有素材，反向朝向通过水平翻转复用，不新增另一套待机方向资源。当前帧的透明底边仍按脚点契约对齐。
- **后续计划：** 若将待机资源纳入正式逻辑资产/manifest 维护，必须保持帧序、`fps`、共享底部中心锚点和来源记录；除非有新的验收依据，不再逐帧最小裁剪或改动既有行走画布。

## UI 点击音效延期计划（2026-08-01）

- **暂缓/未集成：** 已完成可免费使用的 CC0 点击音效候选调研，但本轮未下载音频、未新增运行时 SFX 播放逻辑，也未把候选当作已安装资源。
- **后续计划：** 按语义事件归档到 `assets/audio/sfx/ui/{click,navigation,panel,placement,deploy,notification,feedback}`，同时保留来源/许可证与处理后音频清单；运行时通过统一 UI 音频层提供音量、静音和变体选择。等待后续明确选材后再接入。

## 图片缩放审计（2026-11-07）

### 1. 审计背景与分级标准
遵循 [image-scaling-quality.md](../rule/image-scaling-quality.md) 规范，对项目全部 503 张 PNG 资产执行运行时显示尺寸推导与缩放比例审计。
分级判定标准（单边缩放比 = min(display_w / src_w, display_h / src_h)）：
- **OK**（比例 >= 0.5）：允许运行时缩放，采用 Linear 过滤。
- **需预缩放**（0.25 <= 比例 < 0.5）：必须离线预缩放，仅在无法预缩放时记录豁免。
- **违规**（比例 < 0.25，即缩小超过 4:1）：严禁运行时直接缩放，必须离线预缩放。
- **未知**：未在 manifest 或代码中直接作为位图显示的原始母图与生成源素材。

### 2. 全量位图资产分级统计
全项目扫描位图总数：**503** 张
- **OK**：91 项（18.1%）
- **需预缩放**：155 项（30.8%）
- **违规**：233 项（46.3%）
- **未知**：24 项（4.8%）

### 3. 违规项 TOP 清单（比例 < 0.25）
以下为缩小倍率最严重的代表性业务违规资源（缩小 4 倍至 85 倍）：

| 资源路径 | 源图尺寸 | 目标显示尺寸 | 缩放比例 (缩放倍数) | 归属分层 | 依据代码与说明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `assets/ui/processed/resource-icon-stone.png` | 1536×1024 | 18×18 | 0.0117 (1:85.5) | UI层 | `src/world/worksite_status_plate.gd:24` (RESOURCE_ICON_SIZE=18.0) |
| `assets/ui/processed/resource-icon-frame.png` | 1254×1254 | 22×22 | 0.0175 (1:57.1) | UI层 | `src/ui/hud_controller.gd:950` (资源栏外框 custom_minimum_size=22×22) |
| `assets/processed/common/selected.png` | 1024×1024 | 32×32 | 0.0312 (1:32.1) | 世界层 | `src/world/gather_mark_status_icon.gd:6,27` (ICON_WORLD_SIZE=32.0，旋转正方形) |
| `assets/ui/processed/production-status-stopped-v2.png` | 1024×1536 | 36×54 | 0.0352 (1:28.4) | UI层 | `src/world/worksite_status_plate.gd:20,134` (target_bounds=54×54等比) |
| `assets/ui/processed/production-status-operating-v2.png` | 1024×1536 | 36×54 | 0.0352 (1:28.4) | UI层 | `src/world/worksite_status_plate.gd:19,134` (target_bounds=54×54等比并旋转) |
| `assets/ui/processed/icon-resource-*.png` (14张 clean 版) | 361×363 | 18×18 | 0.0496 (1:20.2) | UI层 | `src/world/worksite_status_plate.gd:24` (RESOURCE_ICON_SIZE=18.0) |
| `assets/ui/processed/resource-icon-*.png` (12张常规版) | 362×362 | 18×18 | 0.0497 (1:20.1) | UI层 | `src/world/worksite_status_plate.gd:24` (RESOURCE_ICON_SIZE=18.0) |
| `assets/processed/main/building/building_anim.png` | 1448×1086 | 128×96 | 0.0884 (1:11.3) | 世界层 | `src/main.gd:2528` (4×4建筑投影宽128px，单帧源图362×271.5) |
| `assets/processed/main/building/lumberjack.png` | 1536×1024 | 160×107 | 0.1042 (1:9.6) | 世界层 | `src/main.gd:181,2507` (footprint 5×5 -> 160px宽等比) |
| `assets/processed/mine/road/item-*.png` (25张) | 约 275×190 | 32×22 | 0.1119~0.1553 (1:6~9) | 世界层 | `src/world/road_network.gd:21` (单格菱形宽32高16) |
| `assets/processed/main/road/item-*.png` (32张) | 约 140×100 | 32×24 | 0.0994~0.2473 (1:4~10) | 世界层 | `src/world/road_network.gd:21` (单格菱形宽32高16) |
| `assets/processed/port/decoration/item-*.png` (17张) | 约 210×180 | 48×41 | 0.2170~0.2443 (1:4~5) | 世界层 | `src/scenarios/port/port_scene.gd:248` (装饰宽度48px等比) |
| `assets/processed/ui/icons/desktop_icon_*.png` (约120张) | 约 105×105 | 24×24 | 0.1176~0.2376 (1:4~8) | UI层 | `assets/processed/manifest.json` (UI 图标标准规范 24×24) |
| `assets/ui/processed/icon_resource*.png` (3张) | 125×117 | 28×28 | 0.2222~0.2240 (1:4.5) | UI层 | `src/ui/inspection_panel.gd:24` (DETAIL_ICON_SIZE=28.0) |

### 4. 未知项清单说明（共 24 项）
全部为非运行时直接加载的离线原始大图、生成母图与模板资产：
- `assets/building/`: 3 项 (`building.png`, `building-mine.png`, `building-port.png`，源大图 1448×1086)
- `assets/decoration/`: 3 项 (`decoration.png`, `decoration-mine.png`, `decoration-port.png`，源大图 1448×1086)
- `assets/road/`: 3 项 (`road.png`, `road-mine.png`, `road-port.png`，源大图 1448×1086)
- `assets/role/`: 4 项 (`role.png`, `role-mine.png`, `role-port.png` 1448×1086，`worker-idle-sheet.png` 1536×1024)
- `assets/main_scenario/`: 1 项 (`ChatGPT Image 2026714 22_12_22.png` 1448×1086)
- `assets/mine_scenario/`: 1 项 (`base_map.png` 1536×1024)
- `assets/port_scenario/`: 1 项 (`base_map.png` 1536×1024)
- `assets/ui/`: 3 项 (`building_status.png` 1536×1024, `cursor.png` 1536×1024, `ui-atlas-source-v1.png` 1536×1024)
- `assets/ui/generated/`: 5 项 (`panel_build_tray_hd_source.png` 1952×806，以及 4 张 `action-*.png` 256×256 生成源)

### 5. 阶段 2 批量预缩放实施顺序建议
针对违规项建议分为四批逐步处理，确保每次变更可孤立验证：
1. **第一批（UI 根因重灾区，比例 0.01~0.05）：**
   - 目标：解决用户直接反馈的闲置状态红色图标、采集标记、资源栏图标严重毛刺麻点。
   - 资产：`production-status-stopped-v2.png` (预缩放到 36×54)、`selected.png` (预缩放到 32×32)、`production-status-operating-v2.png` (预缩放到 36×54)、`resource-icon-*.png` 与 `icon-resource-*.png` (预缩放到 18×18)。
2. **第二批（世界层独立大图与建筑，比例 0.08~0.15）：**
   - 目标：解决主场景建筑与伐木场缩放锯齿。
   - 资产：`building_anim.png`、`lumberjack.png`、`town-square.png`。
3. **第三批（世界层网格道路与装饰切图，比例 0.10~0.25）：**
   - 目标：将 200~300px 的道路与装饰切图预缩放到 32~72px 目标基准。
   - 资产：`main/road/*`、`mine/road/*`、`port/road/*`、`mine/decoration/*`、`port/decoration/*`。
4. **第四批（UI 桌面图标集，比例 0.12~0.24）：**
   - 目标：将 100px 左右的 desktop_icon 系列预缩放到 24×24 / 32×32。
   - 资产：`assets/processed/ui/icons/desktop_icon_*.png`。

### 6. 阶段 2 备份与可逆性方案
严格遵守 AGENTS.md 关键代码与资产恢复规则：
1. **前置 Git 锚点：** 实施阶段 2 批量覆盖前，必须在 Git 中创建独立的分支或阶段性 Commit 锚点（如 `backup/assets-pre-scale`）。
2. **影子输出与原子替换：** `tools/prescale_images.py` 强制要求 `--input` 与 `--output` 路径分离。批处理脚本必须先输出到独立临时目录（如 `assets/processed_staged/`），全量通过尺寸与透明通道校验后，再原子同步覆盖到 `assets/processed/`。
3. **免污染原则：** 预缩放不触碰与不生成 `.import` 文件，由引擎或测试脚本串行触发导入缓存更新，杜绝幽灵缓存。

## 图片缩放治理 阶段2：批次A执行记录（2026-11-08）

### 1. 实施范围与目标
本批次（批次A）聚焦于用户直接反馈视觉缺陷最强烈的 UI 状态牌与资源栏小图标（共 31 项），通过离线 Lanczos 分步平滑预缩放、Alpha Bleeding 边缘颜色扩展与轻度微锐化（UnsharpMask），彻底消除缩小 20~85.5 倍引发的边缘毛刺、锐角走样与透明边杂色。

### 2. 目标尺寸与处理策略（2x 视网膜清晰度）
为兼顾高分屏抗锯齿与极致清晰度，采用 2x 目标尺寸输出（运行时缩放比统一为 0.5，完全落入安全 OK 分级区间）：
- `assets/processed/common/selected.png`：源图 1024×1024 -> 4步缩小至 64×64（显示 32×32，运行时缩放比 0.5）。
- `assets/ui/processed/production-status-stopped-v2.png`：源图 1024×1536 -> 4步缩小至 72×108（显示 36×54，运行时缩放比 0.5）。
- `assets/ui/processed/resource-icon-frame.png`：源图 1254×1254 -> 5步缩小至 44×44（显示 22×22，运行时缩放比 0.5）。
- `assets/ui/processed/resource-icon-stone.png`：源图 1536×1024 -> 6步缩小至 36×36（显示 18×18，运行时缩放比 0.5）。
- `assets/ui/processed/resource-icon-*.png` 与 `icon-resource-*.png`（其余 27 张）：源图 361×363 / 362×362 -> 4步缩小至 36×36（显示 18×18，运行时缩放比 0.5）。

### 3. 可逆性备份与自测证据
- **安全备份**：覆盖前将 31 张原图完整归档于 `assets/backup_batch_a/`。
- **物理通道验证**：31 张处理后图片全部通过 PIL 校验，均为有效 RGBA PNG，透明边缘平滑过渡无白/黑杂边。
- **审计分级门禁验证**：
  - 运行 `python tools/audit_image_scale.py`：
  - 违规项由 233 项下降为 **202 项**（减少 31 项，该 31 项全部转为 OK）；
  - OK 项由 91 项上升为 **122 项**（增加 31 项）；
  - 待处理违规项仅余世界层切图与大图，UI 状态牌与资源栏毛刺混叠已彻底根治。

## 系统级资产分层与按需烘焙架构（2026-11-08）

依据 `docs/rule/asset-pipeline-architecture.md` 规则确立：
1. **三层物理目录**：
   - 第一层：`assets/source/` 存放无损母图源图，游戏运行时代码严禁直接加载；
   - 第二层：`assets/processed/` 存放分发必需的基础轻量贴图，通过 `manifest.json` 登记管治；
   - 第三层：`user://cache/textures/` 客户端按需异步烘焙多分辨率本地缓存，不占安装包体积。
2. **首次加载按需烘焙**：
   - 避免初始包庞大；针对高精图层与自适应分辨率，在首次加载时异步分步 Lanczos 降采样并 Alpha Bleeding 缓存至本地，带 Hash 校验防过期。

## 右上角资源图标高清化与世界层 Mipmaps 抗混叠治理（2026-11-08）

### 1. 业务背景与问题根因
- **右上角资源图标发糊**：之前为消除世界层状态牌 `18x18` 图标混叠将资源图标统一缩至 `36x36`，但顶栏 `src/ui/hud_controller.gd:49` 渲染尺寸为 `51x51`，图标被拉大 1.42x 导致模糊，且 `resource-icon-stone.png` 存在全画幅微弱噪点导致有效主体过小。
- **世界层镜头缩放闪烁走样**：全项目世界层 260+ 张 `.png.import` 文件中 `mipmaps/generate` 原均为 `false`，且 `building_anim.png`（`1448x1086`）、`lumberjack.png`（`1536x1024`）、道路贴图（200~300px）远超显示尺寸，缩放与移动时产生高频像素走样。

### 2. 双档解耦设计与母图归档
- **母图安全归档**：在 `assets/source/ui/` 归档 12 张高清母图。对 `resource-icon-stone.png` 过滤 `alpha < 16` 噪点、截取主体（535×406）并按 8% 安全留白居中放入正方形画布（636×636），与其余 11 张图标视觉饱满度完全对齐。
- **顶栏高清档**：`assets/ui/processed/resource-icon-<key>.png` 统一输出为 `64x64`（缩放比 51/64 = 0.797 >= 0.5），顶栏渲染彻底告别放大发糊。
- **状态牌微缩档**：`assets/ui/processed/resource-icon-<key>-sm.png` 统一输出为 `36x36`（缩放比 18/36 = 0.50），在 `src/world/worksite_status_plate.gd` 中将 `RESOURCE_ICON_TEXTURES` 切换为 `-sm.png`，彻底消除大比例缩小混叠。

### 3. 主场景超规巨图离线预缩放与母图归档
- 将 68 项世界层违规贴图原图无损备份至 `assets/source/` 对应子目录。
- 执行 `alpha_bleed` + 分步 Lanczos + 微锐化下采样至 2.0x 目标尺寸：
  - `building_anim.png`：由 `1448x1086` 精确缩至 `512x384`（满足 4x2 帧切分整除，128×192 单帧）。
  - `lumberjack.png`：由 `1536x1024` 缩至 `320x214`（满足 160×107 显示）。
  - `main/road/item-*.png`（32张）与 `mine/road/item-*.png`（25张）：由 200~300px 缩至 64px 宽。
  - `port/decoration/item-*.png`（7张）：缩至 96px 宽。
  - `mine/decoration/item-007.png`：缩至 144px 宽。

### 4. 全量世界层开启硬件 Mipmaps 与无头重建
- 扫描 `assets/processed/main/`、`mine/`、`port/`、`common/` 目录下全部 261 个 `.png.import` 文件，将 `mipmaps/generate=false` 批量更新为 `mipmaps/generate=true`（严格排除 UI 目录）。
- 串行执行 Godot 无头编辑器导入命令，全量重建带 Mipmap 金字塔的 `.ctex` 缓存。
- 更新 `tools/audit_image_scale.py`：区分 `-sm.png`（18×18）与顶栏图标（51×51），并将母图源库标记免审，世界层贴图违规项实现 100% 清零。
- 执行 `Godot --headless --quit` 验证零脚本与资源加载错误，正常退出。

## 全局 UI 复用图标集拆切与矢量补齐（2026-11-10）

### 1. 任务目标与零外部消耗策略
遵循 `docs/rule/ui-style-assets.md` 全局图标优先改造要求与 `docs/rule/image-scaling-quality.md` 缩放规范，通过本地无损拆切、既有精绘图标分步 Lanczos 预缩放与 256×256 超采样矢量补齐，零外部生图额度消耗地在 `assets/ui/processed/` 下落地 14 枚透明 RGBA UI 图标（保持既有 `button_shortcut_03.png` 与 `assets/processed/ui/icons/desktop_icon_*.png` 原图不动）。

### 2. 图标产出台账与尺寸契约
1. **双徽章无损拆切（64×64，适配 >=32×32 显示，缩放比 >=0.5）**：
   - `assets/ui/processed/icon-settings.png`：拆切自 `button_shortcut_03.png` 上半区（设置银齿轮）。
   - `assets/ui/processed/icon-save-seal.png`：拆切自 `button_shortcut_03.png` 下半区（火漆信封）。
2. **既有图标库预缩放复用（48×48，适配 24×24~36×36 显示，缩放比 >=0.5）**：
   - `icon-cat-base.png` <- `desktop_icon_033.png`（木柄重锤，基础建造分类）
   - `icon-cat-production.png` <- `desktop_icon_055.png`（双齿轮组，生产分类）
   - `icon-cat-storage.png` <- `desktop_icon_035.png`（木货箱，存储分类）
   - `icon-cat-trade.png` <- `desktop_icon_046.png`（红白篷摊位，贸易分类）
   - `icon-cat-decoration.png` <- `desktop_icon_014.png`（浆果木篮，装饰分类）
   - `icon-tech.png` <- `desktop_icon_050.png`（蓝图卷轴，科技图标）
   - `icon-warehouse.png` <- `desktop_icon_048.png`（木屋仓库，仓库快捷图标）
   - `icon-gather.png` <- `desktop_icon_037.png`（矿镐，采集标记图标）
   - `icon-recruit.png` <- `desktop_icon_040.png`（金币堆，招聘/市场金币图标）
3. **本地超采样补齐缺口徽章（256×256 绘后 Lanczos 降至 48×48）**：
   - `icon-lock.png`：金边古铜立体挂锁（未解锁建筑卡片角标）。
   - `icon-restart.png`：深木圆底+暖金色顺时针刷新箭环（重新开始图标）。
   - `icon-town-star.png`：深棕金属嵌金边盾徽+立体折面暖金五角星（小镇等级牌与升级弹窗）。

### 3. 导入与审计门禁验证
- 在 `tools/audit_image_scale.py` 补全新增 UI 图标的尺寸规则（`64×64` 按 `>=32×32`、`48×48` 按 `>=24×24` 审计），运行全库审计确认 14 枚产物全部为 `OK`，零新增缩放违规。
- 串行运行 `Godot --headless --editor --quit` 完成 14 枚图标首次导入，确认对应 `.png.import` 保持 `mipmaps/generate=false`（UI 层防九宫格渗色规则）；执行 `Godot --headless --quit` 验证零报错退出。

## 固定比例矿镇 UI 背板 v2（2026-11-12）

- 内置 imagegen 单次生成五件素材的 1536×1024 RGBA 母图。母图、原始提示词、裁切矩形、透明度处理、等比缩放参数和安全内边距见 [panel-kit-v2 源库](../../assets/source/ui/panel-kit-v2/)。运行 `python -B tools/prepare_ui_panel_kit.py` 可重建发布图。烘焙使用分步 Lanczos 和透明边缘颜色扩展，直边在离线拼接，护角保持等比。
- [发布库](../../assets/ui/processed/panel-kit-v2/) 有九张原生 1× PNG。manifest 的逻辑 ID 使用 `ui.panel-kit-v2.<用途>`，登记 `display_px` 和按左、上、右、下排列的 `safe_insets`。布局按原生尺寸使用整图，随 UI 整体缩放时保持宽高比。96×36 操作按钮的安全区为 78×20 px，容纳 20 px 图标。
- 九张发布图在临时目录重建后与交付 PNG 逐字节一致，角像素全透明，安全区全不透明。全库缩放审计中本批九张均为 1.00、OK，既有 134 项 UI 违规无增量。游戏内布局与可读性留待 HUD 和详情集成后验证。

## 全图图例（LEGEND-1212）

- 通过 `PanelAssets.texture` 读取 `ui.build-tray.category.base.map`、`ui.worker-portrait.0.map`、`ui.worker-portrait.1.map`。对应 `assets/ui/processed/map-legend-{hammer,worker-00,worker-01}.png`，尺寸分别为 48×48、68×68、75×75。全图在 1600×900 下按约 44×44 显示，沿用带 mipmaps 的线性过滤。
- [离线烘焙工具](../../tools/prepare-map-legend.gd)读取同名 `.standard` 记录的母图和裁区，保留负坐标形成的透明留白。仅在裁切后做一次透明边缘颜色扩展，头像再用 Lanczos 缩半。导入时关闭重复的 `fix_alpha_border`。在已导入母图的隔离副本运行 `--script res://tools/prepare-map-legend.gd` 后执行 `--import`，工具会设置三份导入参数。
- Godot 4.7.1 RC1 隔离复测，三张纹理首层和全部 mipmap 层与原 `_legendArt` 输出逐字节一致。深浅底检查通过。男工帽顶原有的小块透明区域保持原样。增量审计三项 OK，其余审计记录未变。参考本机 Godot_Docs 的 `classes/class_image.rst`、`classes/class_configfile.rst`。

## 建造托盘与工人头像两档资源（2026-11-12）

- ROSTER-1213-2 · [男女头像](../../assets/ui/processed/worker-portraits/) `male.png`、`female.png` 按约定保留 128×128。用 imagegen 透明轮廓辅助原图去白底、去边缘白色，保留五官和肤色，[附件及轮廓归档](../../assets/source/worker-portraits-1213/)由 `.gdignore` 隔离。清单未登记，按工人列表 32×32 审计为 0.25「需预缩放」。因接口固定原尺寸，采用 Godot 导入时预生成 32 档 mipmap，列表用线性多级过滤。两图无损导入并修正透明边，已核对本机缓存 MD5，列表视觉由用户确认。
- TOWN-1212-2 · [居民房四向成图](../../assets/source/forma/town-civic/finish/sprites/)按原像素同步到 `assets/processed/main/building/item-001{,-r90,-r180,-r270}.png`。320×320 画布的地面中心为 (160, 202.16)，投影宽约 284。[住宅烟口](../../src/world/building_activity.gd)按四向开口重新标定，隔离 Godot 实测含镜像 8 种状态的中心偏差均小于 0.06 源像素。
- `python -B tools/prepare_hud_thumbnails.py --town-buildings --output-root <临时目录> --manifest-records` 只烤当前 10 类建筑。按 [FoundationArt](../../src/world/foundation_art.gd) 正面静帧取图，仓库 5 使用 `item-006.png`，矿井 10 使用默认石矿。住宅和木材加工厂两档已更新，其余 16 张逐像素一致。更换图时核对清单来源和哈希，保留现有逻辑 ID。
- 建造卡标准 120×108、紧凑 64×58。源贴图轮廓按等比缩放后居中，视觉底边距分别为 6 和 3 px。分类图标沿用 base、production、storage、trade、decoration，标准 24×24、紧凑 14×14。两类均输出到 [build-tray](../../assets/ui/processed/build-tray/)，水利图标单独维护。
- 工人头像按保存的 `avatar_index` 0–15 对应立绘 `item-001.png`–`item-016.png`。逐个裁取头肩，标准 32×32、紧凑 18×18，输出到 [worker-portraits](../../assets/ui/processed/worker-portraits/)。
- [PanelAssets](../../src/ui/panel_assets.gd) 通过 `buildingThumbnail(definitionIndex, compact)`、`categoryIcon(categoryKey, compact)`、`workerPortrait(avatarIndex, compact)` 返回 `Texture2D`。`compact` 默认为 `false`。逻辑 ID 分别为 `ui.build-tray.building.<index>.<tier>`、`ui.build-tray.category.<key>.<tier>`、`ui.worker-portrait.<index>.<tier>`，`tier` 为 `standard` 或 `compact`。HUD 按实际画布缩放选择档位，槽位几何保持由布局控制。
- `python -B tools/prepare_hud_thumbnails.py` 可重建 66 张 RGBA PNG。临时目录重建逐字节一致，缩放审计本批全部 1.00、OK，既有 134 项 UI 违规无增量。Godot 4.7.1 RC1 在隔离临时项目中导入并通过三种查询读取全部纹理，尺寸正确且无 Mipmaps。游戏内绑定与验收留待 HUD 集成。

## 资源图标边缘残留杂点清理（2026-11-28）

### 1. 业务背景与问题定位
- **悬浮噪点缺陷**：顶栏与世界状态牌中资源图标边缘偶现孤立悬浮像素，典型如 `resource-icon-copper-ore.png`（64x64）正下方 `y=62..63` 处存在明显的 `alpha=20..223` 孤立暗色横条残余噪点，在深浅色游戏底板上呈现断续黑线。
- **排查范围**：对 12 种资源（`coal`, `copper-ingot`, `copper-ore`, `crop`, `food`, `gold`, `iron-ingot`, `iron-ore`, `residents`, `stone`, `water`, `wood`）的 64x64 顶栏档与 36x36 微缩档（`-sm.png`）共 24 张贴图进行了全量连通域普查。

### 2. 清理方案与执行
- **连通域去噪策略**：使用 `scipy.ndimage.label` 提取有效前景连通域，锁定核心矿石/物品最大连通主体，将所有断开分离的孤立细碎噪点物理置为全透明 `(0, 0, 0, 0)`。
- **物理尺寸契约**：严格保留 64x64 与 36x36 原始画布边界，杜绝任何位移或画布裁切。
- **清理结果清单**：
  - `resource-icon-copper-ore.png` (64x64)：清除底边 `y=62..63` 处 17 个悬浮暗色像素（包含最大 alpha=223 噪点），主体完整保留在 `y=10..51`。
  - `resource-icon-copper-ore-sm.png` (36x36)：清除底边 `y=35` 处 9 个悬浮暗色像素，主体完整保留在 `y=5..28`。
  - 其余伴生边缘孤立噪点清洗：`coal.png` (1px), `crop.png` (5px), `crop-sm.png` (3px), `food-sm.png` (1px), `iron-ore.png` (1px), `residents.png` (3px), `residents-sm.png` (2px), `stone.png` (3px), `stone-sm.png` (2px), `wood.png` (1px), `wood-sm.png` (2px)。

### 3. 门禁验证与交付状态
- **像素与连通域复检**：全量 24 张资源图标再次执行多阈值连通域扫描，全部 100% 呈现单一连通域（Clean, 1 component），悬浮像素完全清零。
- **引擎导入与 Mipmaps 校验**：通过 `Godot --headless --editor --quit` 完成资产重建，对应 `.import` 文件中 `mipmaps/generate=false` 严格保持，引擎无异常报错。
- **缩放审计门禁**：执行 `python tools/audit_image_scale.py`，全量资源图标全部保持 OK 评级，无新增违规。

## 伐木场世界建筑贴图紧凑裁剪与高清缩放（2026-11-29）

### 1. 业务背景与问题定位
- **透明白边致主体缩水偏位**：原 `assets/processed/main/building/lumberjack.png`（320x214）由源图全幅等比缩放产生，未裁剪源图四周不对称透明白边（左23px、右35px、上8px、下18px），导致世界层按 320 宽映射至 5x5 地块菱形网格时，建筑主体横向缩水约 18% 且偏左，垂直高度偏矮且网格上方露出大片多余空隙。

### 2. 处理方案与执行细节
- **源图紧凑包围盒裁切**：从母图 `assets/source/main/building/lumberjack.png`（1536x1024）中，基于 `alpha >= 16` 阈值提取紧凑边界框 `x=[107, 1365]`（宽 1259px）、`y=[37, 948]`（高 912px），裁切尺寸严格为 1259x912。
- **等比 LANCZOS 降采样**：严格保持原图纵横比（912/1259），按目标宽 320px 等比缩放到 320x232（`round(912 * 320 / 1259) = 232`），输出贴图完全符合 2x 世界渲染清晰度规范。
- **孤立噪点清洗与四周边界对齐**：
  - 在缩放图像中执行连通域分析，清除 2 处孤立脱节微小噪点（各 1px），确保单一前景主体（Clean, 1 component）。
  - 四周边界像素足迹覆盖 `x=[0, 319]`、`y=[0, 231]`，上、下、左、右四边界均有前景像素紧密贴合，彻底清除四周不对称透明白边。

### 3. 门禁验证与交付状态
- **像素足迹与连通域复检**：生成的 320x232 PNG 经多阈值扫描确认四周 0 冗余白边，主体连通域数量为 1，零杂点孤岛。
- **引擎无头重建与 Mipmaps 校验**：执行 `Godot --headless --editor --quit` 完成资源重新导入，退出码 0；确认 `assets/processed/main/building/lumberjack.png.import` 严格保持世界建筑贴图规范 `mipmaps/generate=true`。
- **缩放审计门禁**：执行 `python tools/audit_image_scale.py` 验证通过，无新增画质与缩放违规。

## 矿井贴图高清重制、井架镂空去白边与 320px 三矿种烘焙（2026-12-01）

### 1. 业务背景与问题定位
- **分辨率不足**：主场景矿井（`definition_index = 10`，5×5 占地，1× 基准投影宽 160 px）加载的 `assets/processed/mine/foundation/{stone,iron,coal}-mine.png` 原先被压缩至 160×138（1× 密度），在相机最大缩放 `max_zoom = 2.0` 下明显模糊，像素密度仅为居民房与伐木场的一半左右。
- **井架镂空白边残留**：原矿井复用旧底图 `assets/processed/main/building/item-011.png`（329×284），其右上方木质井架桁架与缆绳之间的封闭镂空区域未抠通，残留大面积亮白/半透明杂边。

### 2. 重制方案与产出契约
- **高清母图归档与无白边抠图**：沿用小镇手绘微缩暖红陶瓦石木画风与旧矿井构图（双层工坊 + 右上木质井架 + 堆叠木箱 + 东南向双轨空矿车 + 菱形碎草基座），生成 1024×1024 高清原图归档至 `assets/source/main/building/underground-mine-raw.jpg`；对外背景及井架全部内部封闭纯白镂空执行抠图、边缘白底去色溢、紧裁剪与 `alpha_bleed`，输出无损高清透明母图 `assets/source/main/building/underground-mine.png`（1014×938 RGBA）。
- **320×296（2× 清晰度）三矿种合成与烘焙**：更新 `tools/compose-foundation-mine-sprites.py`，在 1014×938 高清透明母图上按矿车车斗内沿精确标定三矿料位置与前框遮挡多边形（`front_poly`），将 `assets/source/ui/resource-icon-{stone,iron-ore,coal}.png` 合成入车斗并由前铁框/挡板自然遮挡，随后以预乘 Alpha 分步 Lanczos + 双重 `alpha_bleed` 统一烘焙输出 4 张共享轮廓与脚点的 320×296 世界贴图：
  - `assets/processed/main/building/item-011.png`（空车基础版）
  - `assets/processed/mine/foundation/stone-mine.png`
  - `assets/processed/mine/foundation/iron-mine.png`
  - `assets/processed/mine/foundation/coal-mine.png`
- **建造栏缩略图与清单同步**：从新版 `item-011.png` 同步重烤 `assets/ui/processed/build-tray/building-10-standard.png`（120×108）与 `building-10-compact.png`（64×58），并在 `assets/processed/manifest.json` 同步全部 6 项的 `source`、`output_size`、`display_px`（世界层 `[160, 148]`，缩略图原寸）、`anchor_recommendation` 与 `output_sha256`。

### 3. 门禁验证与交付状态
- **像素与视觉复检**：草地、纯黑、纯白三底色合成及井架/矿车 3× 特写确认井架内部镂空全通无白晕，石材/铁矿/煤炭饱满装入车斗且被前框遮挡自然。
- **引擎无头导入与 Mipmaps 校验**：执行 `python tools/import-foundation-mine-textures.py` 与 `Godot --headless --editor --quit` / `--headless --quit` 均退出码 0、主场景零加载报错；4 张世界图保持 `mipmaps/generate=true`、`fix_alpha_border=true`、`premult_alpha=false`，2 张 UI 缩略图保持 `mipmaps/generate=false`。
- **缩放审计门禁**：执行 `python tools/audit_image_scale.py`，6 张目标贴图全部为 `OK`（世界层 `scale = 0.50`，UI 缩略图 `1.00`），违规数保持 134 零新增。

## 建筑专属工作音效程序化合成与导入（2026-12-11）

### 1. 产出范围与合成入口
- 参照 `tools/make-worker-sounds.py` 的 `numpy + scipy.signal` 程序化 Foley 合成方案（查阅 `C:/jhj/Develop/Project/art-reference/README.md` 后沿用项目现有本地音频脚本体系，无外部依赖），新增确定性生成脚本 `tools/make-building-sounds.py`（支持全量生成与 `--only <id>` 单项重建）。
- 严格对应 `src/economy/economy.gd` `BUILDING_CATALOG` 全部 18 种建筑，输出至 `assets/audio/sfx/buildings/<building_id>.wav` 并完成 Godot 4.7.1 RC1 导入：
  - `residence.wav`（1.80s，温暖壁炉柴火轻爆与木屋静谧）
  - `farm.wav`（1.75s，镰刀割麦沙沙与微风）
  - `kitchen.wav`（1.70s，锅铲翻炒滋滋与炖煮沸腾）
  - `blacksmith.wav`（1.80s，铁砧清脆打铁铛铛与风箱）
  - `ironworks.wav`（1.85s，高炉轰鸣与铁水嘶响）
  - `warehouse.wav`（1.75s，木箱码放沉闷撞击与推车木轮）
  - `retail_shop.wav`（1.65s，门铃铜铃清响与钱币轻碰）
  - `water_tower.wav`（1.80s，木水箱汩汩流水与抽水声）
  - `chemical_plant.wav`（1.80s，玻璃烧瓶咕嘟气泡与蒸汽轻泄）
  - `copper_smelter.wav`（1.85s，坩埚熔铜低频嗡鸣与冷却嘶声）
  - `underground_mine.wav`（1.85s，矿镐凿石与绞车铁链齿轮）
  - `tool_shop.wav`（1.75s，砂轮打磨金属沙沙与工具轻敲）
  - `task_square.wav`（1.90s，广场柔和集市环境与公告牌木铃）
  - `sawmill.wav`（1.80s，圆锯/往复锯拉木嘶嘶与木料轻响）
  - `foundry.wav`（1.90s，重型锻压闷锤与蒸汽喷射）
  - `market.wav`（1.85s，热闹集市轻语与算盘钱袋）
  - `workshop.wav`（1.75s，木工推刨沙沙与手工皮锤轻敲）
  - `ranch.wav`（1.80s，木栏轻响与草料沙沙牧场气息）

### 2. 技术契约与门禁验证
- **音频规格**：全部 18 个 WAV 为 `32000Hz`、`16-bit PCM`、单声道未压缩，时长 `1.65s~1.90s`（均位于 `1.4s~2.0s` 目标区间）；每项采用独立固定随机种子（`71201~71218`），经去直流、高频防刺耳低通、软限幅及头尾半余弦平滑淡入淡出处理。
- **质量与复现校验**：全部 18 个文件非空无削波（峰值 `22936~27196`，即 `0.70~0.83` 满量程；RMS 集中在 `-13.6~-17.7 dBFS`；首末采样点均为 `0`），二次重跑脚本 SHA-256 逐字节一致。
- **引擎导入校验**：串行执行 `Godot --headless --editor --path C:\jhj\Develop\Project\my-demo-0712 --quit` 退出码 `0`，零错误生成全部 18 个 `.wav.import`（`AudioStreamWAV`）。
