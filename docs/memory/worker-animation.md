# 专题受控记忆: 工人动作

## 功能与场景索引

<!-- project-memory:features:start -->
- [实机验收](../rule/runtime-acceptance.md) - 前台窗口、正式入口、截图与错误日志
- [资源管线](../rule/asset-pipeline-architecture.md) - 母版、发布库、缓存及清单
- [图片缩放与画质](../rule/image-scaling-quality.md) - 缩略图、mipmap、离线分档与审计
- [预渲染相机与光照](../rule/prerender-camera-light.md) - 正交投影、视角、灯位与脚点
- [建筑分阶段施工](development-plan/construction-stages.md) - 住宅、木材加工厂、双人到岗与工时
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

## 工人横向伐木与纵向采石（CHOP-1212）

横斧取代第一版纵向伐木。工人认领资源、抵达入口并靠近目标后，木材用横斧，石材、煤、铁矿和铜矿用铁镐。采果和其他任务沿用原动作。横斧由髋部转动带动肩臂，侧身蓄力后扫过树干。铁镐举过头顶，屈膝前倾下劈，触地后回弹。两套动作各一秒 16 帧，使用模拟时钟与本次采集起点之差。提起、取消、受阻改道和装满都收起工具。没有新增存档字段，产出与成功音效仍由采集事件控制。

每名工人按需创建各自动作的 `AtlasTexture`，沿用整图遮罩拾取与 `facing_row`。`_gather_action()` 按作业对象分类。岩石始终用铁镐，树木只在采木时挥斧，采果和草地不使用工具。缺少对象类型的旧节点按资源键区分木材和矿石。真实窗口抽样中两名采石工均显示 `mine`。隔离测试将两类岩石的产出字段设为木材才复现错用斧头，修复前四项失败，修复后全部通过。没有修改资源数据。

调度器维护 `_claimed_resource_nodes` 认领名单，人数上限在派工侧处理。到位时 `_tool_work_spot()` 调用 `_reserve_tool_slot()` 选取同目标工人尚未占用的方向，保存到 `worker.tool_slot`。离开或更换任务由 `_clear_tool_action()` 释放。同伴增减不重排其余站位。站位、工具朝向与前后层级共用目标锚点，随精灵平移。树木 002–005 优先用 `tree_root`，按[新版树图标定](static-assets.md)将斧击处树干半径设为各自图宽的 11/256、7/256、18/384、13/384，随地图显示比例缩放。石矿和缺少树根标定的旧图沿用 `ground_center`。未校准的旧图仍按脚点向上取显示宽度的 22%（树）或 28.5%（石）。靠近对面站位时绕开中心，按脚点与中心纵坐标将工人画在目标前或后。层级参考本机 Godot_Docs 的 `classes/class_canvasitem.rst`。

TREE-FEEDBACK-1212-11 · 男女横斧在 [动作源](../../tools/render-worker-chop.py) 的 `tips[10]` 命中，即每轮第 0.625 模拟秒。到位后按 `_elapsed - tool_started_at` 的绝对轮次发出 `tree_chop_impact(resource_node_id)`。连续挥斧跨帧补发，重复显示不重发，接近和提起期间的旧击不补。仅对仍有木材的 002–005 生效。原 `resource_gathered`、采集收益与音效不变。参考本机 Godot_Docs 的 `classes/class_signal.rst`。待用户视觉验收，进镇标记一棵树，观察斧刃接触时树摆、提起后停摆，采石不触发。

专项回归另覆盖同一组工人连续采木、采石、再采木，以及 1×1、2×2、4×4 树木的八向分站、前后层级、离开不挪位。[站位与动作预览](../../assets/source/blender/workers/worker-chop-site.webp) 根据隔离主场景 2×2 松树、岩石的实测脚点、方向和层级，用 Blender 原始帧合成。前台与限员联合复验由发起方负责。

[双动作对照预览](../../assets/source/blender/workers/worker-chop-mine.webp) 为原始渲染帧配合 1×1 资源图的四倍地图尺寸合成预览。四份可编辑工程位于 `assets/source/blender/workers/{male,female}-worker-{chop,mine}.blend`。运行时只加载 `assets/processed/main/role_anim/{male,female}-worker-{chop,mine}-8way.png`。图集 2176×1024，显示 1088×512，16 列 8 行，每格 136×128，显示 68×64，脚点 (68, 108.07)，方向同跑步。主清单由发起方统筹。

| 动作 | 帧图 | 八向循环 | 哈希、边距与骨架实测 |
| --- | --- | --- | --- |
| 横斧 | [帧图](../../assets/source/blender/workers/worker-chop-poses.png) | [动画](../../assets/source/blender/workers/worker-chop-loop.webp) | [伐木记录](../../assets/source/blender/workers/worker-chop.json) |
| 铁镐 | [帧图](../../assets/source/blender/workers/worker-mine-poses.png) | [动画](../../assets/source/blender/workers/worker-mine-loop.webp) | [采石记录](../../assets/source/blender/workers/worker-mine.json) |

重建时使用 Blender 5.3 与独立临时目录 `STAGE`。从仓库根目录运行 `blender -b --factory-startup --python-exit-code 1 -P tools/render-worker-chop.py -- male STAGE chop`，分别替换为 `male`、`female` 和 `chop`、`mine` 的四种组合。脚本复制原工程，在副本内调整握拳网格。两手分别以柄上固定握点为目标，按前臂和手掌的总长求解肘腕，双足按各自骨架锁定。第 17 帧仅用于闭环。固定世界光和镜头，角色转向渲染 1 至 16 帧。通过 `python tools/pack-worker-chop.py --stage STAGE` 预乘透明度缩小、统一裁区并查重。干净检出后运行 `python tools/pack-worker-chop.py --import-only`，仅为四张图集导入 mipmaps。

2026-12-12 验收以 `0c64351` 上已接入第一版纵斧的未提交工作区为基线。四个动作工程的双脚骨端最大漂移 0.00196 毫米，掌骨握点最大误差 0.0004 毫米。512 格全部不同，横斧最小边距 7 像素，铁镐 4 像素。三个 WebP 各 16 帧共 1000 毫秒。隔离工程与独立用户目录下执行 `--headless --path . --script res://tools/verify-worker-chop.gd`，从主场景依次标记木材和石材，核对男女同目标、16 帧回绕、暂停、合并时间步、提起、取消、满载和采果。两名工人一秒各采四件，木材及石材各测得 8 次原采集信号。分别移动目标精灵验证两套八向与像素拾取。工位、待机、标记采集和速度回归通过。外观读档第一次功能断言通过但退出报告资源未释放，开启详细日志复跑两次均未复现。正式前台画面由发起方验收。

两处既有回归问题在修改前后均复现。`verify-worker-run.gd` 在停步后靠近工位的首格断言失败，走跑停取样一致。`smoke_unit_gather_and_haul.gd` 虽退出 0，仍有第 389 行 `plank` 和第 182 行 `stone` 缺键错误。未修改这两份测试或相关业务逻辑。

## 建筑朝向与到岗站位（FACING-1212）

2026-12-12 对照 CHOP-1212 前的工人脚本，工位与施工仍沿用门内第一格。物流入口在门外。旧 `smoke_building_facing.gd` 只改工人副本，未过门就读取空站位的 `position`。现用两名在册工人分别从旋转加工厂的左前门和镜像矿井的右前门出发，经生产任务选位、接单和移动跨过门槛，核对门外无驻留点、门内脚点、出口和实际到岗人数。仅改测试，保留原有建筑动画、堵门、回滚和读档断言。

隔离工程与独立用户目录两次运行 `--headless --path . --script res://tools/smoke_building_facing.gd` 均为 69 项通过。故意将存档路径设为文件下的子路径仍会输出 `open_temp_failed`，对应同址移动失败回滚断言。工位、满员、标记采集和砍伐采石专项均通过。前台由主会话验收。

## 资源遮挡与绕行（FIELD-1212-11、TOWN-1212-11）

[工人管理器](../../src/world/worker_manager.gd) 为每名工人挂接一个[遮挡提示节点](../../src/world/worker_occlusion.gd)。移动、换帧和切层后，以头、躯干、腰、腿四点查询装饰拾取格，采样原点随实际显示脚点移动。只检查更靠前的可见树木与矿石，复用角色当前帧和资源的透明遮罩。提示显示在遮挡物最高层之上一层，保留本体深度。工具图集在初始化时预热遮罩，无逐帧纹理读回。脚圈使用地格投影的双色圆弧，无新增位图。引擎参考为本机 Godot_Docs 的 `classes/class_node.rst`、`classes/class_node2d.rst` 和 `classes/class_canvasitem.rst`。

行走、拖放、闲逛、改道和采集边格均遵守 `BuildGrid.is_resource_cell()`。存量道路与资源重叠时保留道路，采空后随导航版本更新恢复。工人离开工具站位先回到入口格再走后续四邻路线。此项不改变玩家操作、任务归属、货物或存档字段。

2026-12-12 在隔离工程运行 [smoke_worker_occlusion.gd](../../tools/smoke_worker_occlusion.gd)，换回本轮原工人脚本复现 7 项失败，接入后两次各 110 项通过。从占地外横穿投影时，树后 23/50、石后 11/50 个样本触发。两名工人同时采集时完整 16 帧保持提示。新城采木、读档采石各 2 件送达广场。10 名工人、482 个资源、300 次脚圈逻辑更新的两轮中位数为 0.165 和 0.161 毫秒，p95 为 0.316 和 0.334 毫秒，无新增贴图读回。实机画面与整帧性能由前台验收复核。

资源碰撞、工人涉水、速度、闲逛、工位、满员、标记采运和八向工具回归通过。同期共享工程中，住宅后向烟口与加工厂产出各一条断言失败，替换回本轮原工人脚本亦复现。工人到岗的朝向断言通过。

### 工人透视轮廓（FIELD-XRAY-1212-11）

`WorkerOcclusion/Outline` 与原脚圈同时显隐。采果的 `gathering` 和采木、采矿、普通采集的 `gathering_marked_resource` 在目标仍存在时始终显示。提起隐藏，放回重新判断。其他状态包括接近、返程、施工、待命均只在被资源遮住时显示。作业结束或资源移除时仍受其他树矿遮挡的工人保留提示。

每人有独立裁区，共用[轮廓着色器](../../src/world/worker_occlusion.gdshader)。按当前贴图、图集区域、偏移和翻转同步，用八个方向的透明度采样向外画浅边及深色衬边。所有动作格宽高均可被 4 整除。采样范围在当前帧内按 mip 级别内收半个纹素，最多取二级。参考本机 Godot_Docs 的 `classes/class_sprite2d.rst`、`classes/class_atlastexture.rst` 和 `tutorials/shaders/shader_reference/canvas_item_shader.rst`。

2026-12-12 同一隔离工程运行 [smoke_worker_occlusion.gd](../../tools/smoke_worker_occlusion.gd)，仅脚圈版本 175 项中失败 62 项，接入后两轮全部通过。10 名工人、482 个资源、300 步逻辑采样，旧版 p50/p95 为 166/392 微秒，两次新版为 121/206 和 135/251 微秒。该数据有运行波动，不含屏幕绘制。离线 ANGLE 测试将同一片段算法接入 GLES 3.0，八张图集共 1248 帧各测三档缩放，行走另测 432 组缩放和镜像，12 组相邻格干扰测试均无串帧。

前台复查从正式入口观察男女工人绕到树、矿后方，再看前侧和背侧采集的完整循环。镜头在 0.5、1、2 倍观察，检查轮廓内部仍能看到岩面或树冠，悬停与提起后无重复脚圈，返程离开遮挡时提示消失。离线结果不覆盖正式窗口的像素混合和整帧开销。

09 前台 XR2 发现 4×4 石矿原点 (13,-1) 后方的女工半身被挡仍无提示。隔离复现时层级为 1241 和 1260，正面待机 8 帧全部漏判。胸口高于石顶，腿部中轴落在透明空隙。增加局部坐标 (0,-24) 的腰部双遮罩判断后，两轮专项各 188 项通过，覆盖放到石前、透明角与无额外图像读回。10 名工人、482 个资源、300 步逻辑 p50/p95 从 131/195 微秒变为 194/304 和 183/307 微秒。仍是离散取样，极窄的边缘遮挡可能不触发。

## 双人施工站位（BUILD-IMPL-1212-11）

住宅和木材加工厂复用 `ConstructionStages.is_staged`。第二名工人实际跨过门槛后，`_pair_builders` 取门外格与门内格之差为朝向，沿墙面切线按工号分站，每侧一格。只把投影差折算成精灵局部 `builder_offset`。两人 `sprite.position` 仍精确等于同一门内中心，`_at_work_door`、路线、工时、派工和存档不变。后向门在进入当帧就使用施工精灵层级加一。

悬停与透明命中使用同一绘制偏移，脚圈和遮挡采样移动到新脚点，轮廓扣除父节点已应用的偏移。提起、重定向、离岗或竣工立即解除双人偏移，取消提起时重新核对到岗。其他建筑、生产工位和水利不使用此分站。引擎参考为本机 Godot_Docs 的 `classes/class_sprite2d.rst` 中的 `offset` 和 `get_rect()`。

2026-12-12 同一隔离工程运行 [smoke_construction_workers.gd](../../tools/smoke_construction_workers.gd)。旧版 290 项中失败 52 项，接入后两轮全部通过。覆盖四种门向、镜像、单人工时、第二人到达、透明拾取、提起放回、替换工人、竣工与旧矿井。住宅、加工厂和矿井分别恰好用 24、36、4 工秒。施工时钟 136 项、朝向 69 项、水利工人 36 项、工位 20 项、满员 59 项通过。朝向用例仍主动触发一次保存失败回滚。09 前台复查应在前后门分别观察双人进站首帧、悬停、提起、换人及最后一帧转成品，并重测 XR2 女工。

## 专题变更索引

<!-- project-memory:changes:start -->
<!-- project-memory:changes:end -->
