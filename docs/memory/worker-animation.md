# 专题受控记忆: 工人动作

## 功能与场景索引

<!-- project-memory:features:start -->
<!-- project-memory:features:end -->

## 工人在道路上奔跑

正式入口 `src/main.tscn` 的开局、招募和读档共用 `src/main.gd::_spawn_worker`。`avatar_index` 决定男女外观。工人出生时面向前方呼吸，行进后站定、受阻或到达工位时按最后显示的方向播放待机。存档记录 `facing_row`，缺少此字段的旧档按正面恢复。提起时保留待机姿势，拖动不累计步相。

`src/world/worker_manager.gd::_move_worker_toward` 统一处理正常路线、闲逛、进工位和归格。工人当前脚下有实体道路，或有仍有效的未成熟泥径，就使用奔跑。泥径过期或被建筑覆盖后，经过该地块时走路。寻路代价、道路形成和实际移动速度仍由原逻辑决定。动画根据每步的实际位移累积，每走 80 px 推进 14 张行走素材帧，每跑 160 px 推进 105 张奔跑素材帧。末段以实际到达距离计，站立时不推进。

每种外观共用一张 2736×672 图集。八行依次是前、右前、右、右后、后、左后、左、左前。每行 38 帧，素材采样率 60 fps。每帧 72×84，基准显示为 36×42。奔跑脚点为 (36, 69.07)，走路脚点为 (36, 72.07)，均从帧左上角量起。每个工人的 `AtlasTexture` 独立选区，按实际方向使用已烘焙的光照；拾取使用整张图集的透明遮罩和当前帧的坐标。引擎参考为本地 Godot_Docs 的 `classes/class_atlastexture.rst`。

干净检出后，在项目根目录运行 `python tools/import-foundation-mine-textures.py --worker-run`。此入口只导入男女两张跑步图集，在独立临时项目中启用 mipmaps，然后安装这两张图的导入设置与纹理缓存。发布文件见 [男工图集](../../assets/processed/main/role_anim/male-worker-run-8way.png) 和 [女工图集](../../assets/processed/main/role_anim/female-worker-run-8way.png)。

## 道路与步频的历史验收（当时的停步规则为行走定帧）

- 在 1980×1080 前台正式入口使用独立测试存档，男女工人反向沿路线穿过空地、未成熟道路和成熟道路。男工使用闲逛状态。固定 1/60 秒的采样在第 0、6、105、109 步分别记录到走、跑、走和停步定帧。八向区域、循环边界、固定脚点、两种分步长度走完同一 7 px、受阻、进工位和归格另由专项断言覆盖。前台截图之外的四个非网格移动朝向通过直接给定方向验证。[前台实录](../../artifacts/screenshots/worker-road-movement.webp) · [行走](../../artifacts/screenshots/worker-road-walk.png) · [奔跑](../../artifacts/screenshots/worker-road-run.png) · [停步](../../artifacts/screenshots/worker-road-stop.png)
- `tools/verify-worker-run.gd`、`tools/smoke_worker_speed.gd`、`tools/smoke_worker_idle_animation.gd` 和 `tools/verify-worker-appearances.gd` 均已用 Godot 4.7.1 RC1 的 `--headless --path . --script res://tools/<脚本名>` 入口通过。速度用例覆盖 80、88、120 和 160 px/s，另用测试道路验证实体路存在但速度加成为零时仍奔跑。正式道路数据中成熟实体路的加成固定为 1。
- 图片审计中两张新图集的比例均为 0.5，结果为 OK。已有 134 项违规、173 项需预缩放、27 项未知，与接入前一致。综合测试 `smoke_stutter_fixes.gd` 的工人断言通过；资源耗尽断言仍要求当场完成落盘，而当前资源代码将异步保存排至本帧之后。

## 八向待机、工人声音和详情头像

男女各有一张 576×672 的待机图集。行方向与跑步一致，每行 8 帧、4 fps。每格 72×84，脚点 (36, 72.07)。原有两组斜前向沿用已验收姿势和光照，其余六向分别用男女原生 Blender 工程的同一待机动作离线渲染。干净检出后用 `python tools/pack-worker-idle-sheets.py` 局部导入现有两张图；需重新制作时分别使用 `tools/render-worker-sprites.py -- --idle-eight <staging/male或female>`，再以共同的 staging 目录作为打包脚本参数。

工人走路、开拓泥路和跑步时均静音。移动步相只驱动动画。`src/audio/worker-sounds.gd` 通过 Workers 总线在说话与广场装料时播放空间声，实际取料件数决定木箱音量。音频参考见本机 Godot_Docs 的 `classes/class_audiostreamplayer2d.rst` 和 `classes/class_audioeffectrecord.rst`。

左侧详情追踪选中工人的 Sprite2D，共享其当前纹理和原地变化的 AtlasTexture 选区，逐帧同步水平、垂直翻转；网格帧及 region_rect 也有回归覆盖。货物变化仍刷新货格。切到建筑或资源详情后解除工人绑定。

以下是移除脚步声之前的存档、头像与声音验收记录。

正式入口的独立存档中，实际点击男工、换选女工，再点击广场。两条测试路线依次经过空地、道路和停留点，测试脚本布置路线并控制两次气泡的出现时间。录像共采集 176 张视口图；逐渲染帧检查选中者、纹理、翻转和货格身份，两段均零差异，男女分别覆盖八个待机列。读回手动存档后女工保留左前向（第 7 行）。录音由引擎 Workers 总线实际采集，含 49 次落脚与 4 次气泡发声，两个片段均在到位 0.3 秒后全静音。远处并发请求占用 0 声道，近处同时请求 10 组时实测 4 个脚步和 2 个人声。正常主场景采样一次为 260 fps、处理耗时 5.24 ms，非长期压力测试。[前台带声录像](../../artifacts/screenshots/worker-presentation.mp4) · [工人混音 WAV](../../artifacts/screenshots/worker-presentation-mix.wav) · [详情画面](../../artifacts/screenshots/worker-presentation-detail.jpg) · [逐事件时间与验收数值](../../artifacts/screenshots/worker-presentation-check.json)

专项回归 `verify-worker-run.gd`、`smoke_worker_idle_animation.gd`、`smoke_worker_speed.gd`、`verify-worker-appearances.gd`、`smoke_worker_detail_cargo_refresh.gd` 通过。两张待机图的图片比例审计均为 0.5、OK；全库仍有 134 项违规、173 项需预缩放、27 项未知。综合回归 `smoke_stutter_fixes.gd` 的工人检查通过，既有资源耗尽立即落盘断言仍失败。

最终代码再次从正式入口点击两名工人，两段各采 75 张视口图，两次逐帧核对均零差异。随后点击树木，详情切回树木贴图并解除工人跟随。该次复测的采样记录保存在上述 JSON 的 `final_build_recheck` 中。

### 携货不变时的位置刷新

巡检选中工人 10 林静后，55 次取样经过 33 个不同地格，其中 49 次位置文字落后。原先只有货物变化才刷新位置。现在详情在工人移动更新后直接读取所选工人已抵达的逻辑格；跨格时就地更新位置标签、悬浮提示和快照。货物单独比较，选中期间无需逐帧复制完整工人状态。切换工人、建筑或资源会解除旧绑定。[修复前巡检取样](../../artifacts/screenshots/town-review-20261202-1443/worker-position-before.json)

Godot 逻辑回归 `smoke_worker_detail_cargo_refresh.gd` 让工人携带五份木材依次到达 (9, 7)、(10, 7)。新增位置断言在修复前两次失败，修复后两次通过；位置标签、头像与货格保持原节点。换人、转建筑、转资源及从资源短按选回工人均已覆盖。

### 工人动作验收入口

`tools/verify-worker-presentation.gd` 继承 `Node`。在前台正式主场景的独立测试存档里实例化这个节点并挂到场景树，用 `prepare(main, round_index)` 布置路线、选中工人，再等待 `record_leg(worker_id, directory)` 采样。Godot 命令行的 `--script` 入口要求脚本继承 `SceneTree` 或 `MainLoop`。

移除脚步声后两名工人分别采到 74、75 张视口图，均覆盖行走、奔跑与待机。逐帧核对所选工人、动作贴图、翻转和货格节点，两次记录均为零差异。

## 专题变更索引

<!-- project-memory:changes:start -->
<!-- project-memory:changes:end -->
