# 专题受控记忆: 工人动作

## 功能与场景索引

<!-- project-memory:features:start -->
<!-- project-memory:features:end -->

## 工人在道路上奔跑

正式入口 `src/main.tscn` 的开局、招募和读档共用 `src/main.gd::_spawn_worker`。已有存档的 `avatar_index` 决定男女外观。新建精灵以正面行走首帧站立。行走、奔跑之后停下时保留最后移动朝向，显示该方向的行走首帧。受阻、拖起、落地、工位驻留和归位均遵守这一约定。旧待机素材保留在素材库中，主场景不加载或播放。

`src/world/worker_manager.gd::_move_worker_toward` 统一处理正常路线、闲逛、进工位和归格。工人当前脚下有实体道路，或有仍有效的未成熟泥径，就使用奔跑。泥径过期或被建筑覆盖后，经过该地块时走路。寻路代价、道路形成和实际移动速度仍由原逻辑决定。动画根据每步的实际位移累积，每走 80 px 推进 14 张行走素材帧，每跑 160 px 推进 105 张奔跑素材帧。末段以实际到达距离计，站立时不推进。

每种外观共用一张 2736×672 图集。八行依次是前、右前、右、右后、后、左后、左、左前。每行 38 帧，素材采样率 60 fps。每帧 72×84，基准显示为 36×42。奔跑脚点为 (36, 69.07)，走路脚点为 (36, 72.07)，均从帧左上角量起。每个工人的 `AtlasTexture` 独立选区，按实际方向使用已烘焙的光照；拾取使用整张图集的透明遮罩和当前帧的坐标。引擎参考为本地 Godot_Docs 的 `classes/class_atlastexture.rst`。

干净检出后，在项目根目录运行 `python tools/import-foundation-mine-textures.py --worker-run`。此入口只导入男女两张跑步图集，在独立临时项目中启用 mipmaps，然后安装这两张图的导入设置与纹理缓存。发布文件见 [男工图集](../../assets/processed/main/role_anim/male-worker-run-8way.png) 和 [女工图集](../../assets/processed/main/role_anim/female-worker-run-8way.png)。

## 2026-12-02 验收

- 在 1980×1080 前台正式入口使用独立测试存档，男女工人反向沿路线穿过空地、未成熟道路和成熟道路。男工使用闲逛状态。固定 1/60 秒的采样在第 0、6、105、109 步分别记录到走、跑、走和停步定帧。八向区域、循环边界、固定脚点、两种分步长度走完同一 7 px、受阻、进工位和归格另由专项断言覆盖。前台截图之外的四个非网格移动朝向通过直接给定方向验证。[前台实录](../../artifacts/screenshots/worker-road-movement.webp) · [行走](../../artifacts/screenshots/worker-road-walk.png) · [奔跑](../../artifacts/screenshots/worker-road-run.png) · [停步](../../artifacts/screenshots/worker-road-stop.png)
- `tools/verify-worker-run.gd`、`tools/smoke_worker_speed.gd`、`tools/smoke_worker_idle_animation.gd` 和 `tools/verify-worker-appearances.gd` 均已用 Godot 4.7.1 RC1 的 `--headless --path . --script res://tools/<脚本名>` 入口通过。速度用例覆盖 80、88、120 和 160 px/s，另用测试道路验证实体路存在但速度加成为零时仍奔跑。正式道路数据中成熟实体路的加成固定为 1。
- 图片审计中两张新图集的比例均为 0.5，结果为 OK。已有 134 项违规、173 项需预缩放、27 项未知，与接入前一致。综合测试 `smoke_stutter_fixes.gd` 的工人断言通过；资源耗尽断言仍要求当场完成落盘，而当前资源代码将异步保存排至本帧之后。

## 专题变更索引

<!-- project-memory:changes:start -->
<!-- project-memory:changes:end -->
