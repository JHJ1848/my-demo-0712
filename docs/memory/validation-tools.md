# Validation Tools

## 功能与场景索引

<!-- project-memory:features:start -->
- [实机验收](../rule/runtime-acceptance.md) - 快速视觉验收、用户自验、前台窗口、正式入口、截图与错误日志
- [测试选择](../rule/skip-heavy-test-verification.md) - 定向烟测、重测范围、基线对照
<!-- project-memory:features:end -->

## 专题变更索引

<!-- project-memory:changes:start -->
- [小镇实机与工人动作复验](../change/validation-tools/2026-12-02_小镇实机巡检.md)
<!-- project-memory:changes:end -->

## 主责

09 负责可重复的测试与证据，玩法由所属专题裁定。[本轮验收清单](development-plan/visual-review.md)汇总实机图册、录像、原有 74 项与新增 7 项的逐轮结果。

## Windows x64 内测安装器（2026-12-13）

- `project.godot` 标明 0.1.0，保留应用名与原有存档路径。参考本机 Godot_Docs `classes/class_projectsettings.rst` 的 `application/config/version`。
- 主会话先导出 `output/release-010/game/PlanarBuilder.exe` 和同名 PCK，再从项目根目录运行 `python -B tools/release/build_installer.py`，得到 `output/release-010/PlanarBuilder-0.1.0-Windows-x64-Setup.exe`。脚本检查 AMD64、GDPC 文件头和资源包大小，用 SHA-512 核对缓存的便携 NSIS 3.0.4.1，首次缺缓存时从 electron-builder-binaries 获取。
- `tools/release/installer.nsi` 标注未上线，当前用户离线安装到 `%LOCALAPPDATA%/Programs/PlanarBuilder`，创建开始菜单快捷方式和 HKCU 卸载项。只删除安装文件及快捷方式，不递归、不处理存档。小样编译通过，未运行安装器或游戏。正式封装与 Git 由主会话负责。

## 素材录制清单（2026-12-12）

- 2026-12-13 用户授权场景动画正式接入。资产库 #recording → 场景动画，13 张卡用 IndexedDB 的 town-scene-clips / clips 按卡号存候选，浏览器及 file 与 HTTP 来源不互通。点击单卡导入或批量导入，通过 /api/scenes 与 /api/scene 比对原件 SHA-256，成功才标为已导入。浏览器预览仍是用户原件。初批 13 原件哈希一致，11 首页和 2 加载 OGV 落盘，原木匠片与 13 静帧另存资产库 backups/scene-before-1213，旧木匠片哈希与项目备份一致。未开游戏，视觉用户自验。

- 用户明确要求避免过度验收。能直接看到的改动交用户视觉确认，给最短入口与观察点。默认只查必要逻辑和数据安全，不为看效果另跑自动化、截图或录屏。
- [小镇资产库 · 素材录制清单](http://127.0.0.1:8765/#recording) 与音频库同级。站点在 `C:/jhj/Develop/Project/my-demo-0712-asset-desk/`，由 `app.js` 接入 `recording/music.js`、`music.css` 与 `data.json`。保留 `C:/Users/jinghongjie/Downloads/town-gemini-1212/index.html` 静态入口和同目录「启动音乐导入.cmd」。仅共用 8765 服务。两入口共享曲库，验收键 `town1212-<编号>` 按浏览器来源分开，S01–06 老组状态只在子项未独立设置时继承。
- 5 张音乐卡、20 条独立音效、18 项动画。勾编号批量复制与勾已验收分开。拖到指定曲位优先，配乐区按 H01、B01–04 前缀识别，其余追加，拦截 S/A 音效。用户可主动拖入示意曲。切换分类停止试听。服务及导入归 [02]，游戏播放归 [06]。
- 音乐卡用具体场景作主标题，下方保留原曲名。场景与曲名均可搜索，批量复制和导出沿用原名。H01 从首页延续至加载页，B01–04 的经营、采集、建造和矿山夜班是创作场景，进镇后共同轮播。
- 点击「首页 BGM」「转场 BGM」「游戏 BGM」「各种音效」展开现有素材及对应需求。首页和转场共用 H01，未设置时列共用曲库。四首内置曲按 `src/audio/background_music.gd` 的 PLAYLIST 列名，导入曲可试听。资产库入口按真实槽位列现用音效，用音频哈希识别已采用的库内素材，其余列为备选。本地文件入口通过音频库链接查看现有音效。
- 上传记录默认在拖放区上方展开，按实际文件名显示用途和试听。指定曲卡区分「已上传」「待上传」，手动「已验收」单独保存。重新进入清单刷新曲库，音频库有直达入口。两份清单 43 条提示词、20 处参考图链接和脚本语法已核对。后续只读核对本机曲库与磁盘，两处均有 H01、B01，未写测试曲。画面和操作由用户确认。

## 分阶段施工与工人透视（2026-12-12）

- [施工联验](../../tools/smoke_construction_stages.gd) 190 项通过。居民房、木材加工厂分别 24、36 工秒，按签收量切换收料帧。核验到岗、暂停、换人、双人同门、3×、18 步搭建、旋转镜像、搬迁读档、材料和经验只结一次。进度条跨排版和缓存命中再次核宽，住宅 23.76 工秒的 99% 同步核对详情。把末帧故意错写成 23 的隔离反例退出 1。旧版 4 工秒真实存档中的加工厂 25%、住宅 50% 恢复为第 9、14 帧，余下 27、12 工秒准确。两类四向共 200 帧逐像素匹配分件源图，各末帧匹配正式成品。
- [建筑交互](../../tools/smoke_building_interaction.gd) 原本把住宅阴影当成底座，现按底座中心与成品投影检查，69 项通过。[产业](../../tools/smoke_town_industry.gd) 原夹具新增仓库后缺木且取错成品货仓，首轮 38 项失败。补仓库用木后新旧版均余 21 项失败，按现行独立货仓实际派单后 256 项通过。[朝向](../../tools/smoke_building_facing.gd) 69、[槽位](../../tools/smoke_game_save_slots.gd) 69、[建造提示](../../tools/verify_build_card_tooltip.gd) 36、施工时钟 145、施工工人 290、透视 188、基础链 242、水利工人 36 及状态条锚点通过。朝向保留原有故意触发的 `open_temp_failed` 回滚日志。
- 隔离无图对照，按每秒 30 步、从首人到岗算入第二人迟到时间，两人 1× 住宅及加工厂从约 2.17 秒变为 12.13、18.13 秒，3× 从 0.73 秒变为 4.07、6.07 秒。广场备齐 20 木时住宅可整批签收，从第 0 帧直达 5。零库存开局首块木板从第 59 到第 95 模拟秒。5 栋同向住宅并建共用一张图集，首次指标读取一次、180 帧追加读取零次。五次推进合计 p50/95/99 从 1414/6104/6647 变为 788/4315/5339 微秒，无图帧间隔从 6910/8437/9620 变为 6898/6980/9374 微秒。静态内存增量约 0.92→13.89 MiB，无图不可测显存。按 RGBA8 加完整 mipmaps 估算住宅单图集约 13.02 MiB。参考本机 Godot_Docs 的 `classes/class_performance.rst`、`classes/class_panelcontainer.rst`、`classes/class_sprite2d.rst`。本轮取证目录为 `%TEMP%/BUILD-IMPL-1212-09-1797073497932`，详见 `before.json`、`final1/frozen.json`、`regression.tsv`、`frames.json` 与 `final2/`。

- 2× 同路双人工期从各 1.10 秒变为 6.10、9.07 秒。[连续建镇](../../tools/smoke_town_industry_progression.gd) 使用地图种子 23、派工种子 37，前后各 3 次无图运行，均退出 0。首宅 31→47、首板 59→95、首次铁矿 94→140–144、首次金币到广场 317.5–334.5→361.75–368.875、全链终点 425–589→460–511 模拟秒。末段本身有波动，取证目录的 `progression.tsv` 留逐轮数据。

- 用户选择人工视觉验收，已停自动录制。[施工逐帧对照](../../artifacts/screenshots/construction-1212/index.html) 可在本机切四个朝向、拖动 25 帧。[男女工人前后采石试拍](../../artifacts/screenshots/construction-1212/tool-22.png) 原样取自 XR2，窗口可见但系统键盘焦点未确认，摄于补待机腰部采样前。最终画面、连续动作与声音仍待人工体验。取证目录中的 `Review-Town.cmd` 由用户手动双击，使用独立工程及每次新建的隔离存档。首页点「继续游戏」可查看住宅 50%、加工厂 25% 的工地。该入口按用户要求未自动启动。

## 存档、采集和建造验收 SAVE / FIELD / TOWN-1212（2026-12-12）

- [首页](../../tools/smoke_title_loading.gd) 210、[固定档](../../tools/smoke_game_save_slots.gd) 69、[历史](../../tools/smoke_save_history.gd) 50。覆盖无副标题、命名、继续、旧槽、损坏正文、越界路径、五格、创建时间与上次保存时间。历史测试检查重复计时器 300 秒并触发正式超时信号，排空真实后台队列后核对第 11 份轮换和 64 MiB 容量限制。九份各略大于 8 MiB 的档保留七份，外来文件与长期档未被轮换。首页六份历史滚到底，固定列表保持原位。滚动条修正前新增列对齐断言失败一项，修正后按钮距滚动条 8 像素。
- [速度](../../tools/smoke_simulation_speed.gd) 109、[自主采集](../../tools/smoke_town_automation.gd) 38、[HUD](../../tools/smoke_main_hud.gd) 92、[资源对齐](../../tools/smoke_resource_alignment.gd) 618。开关在 3× 右侧，旧档显式关、新镇与缺值默认开，关闭时保留手动标记和已采运输。种子 712 的 480 个资源实测底座到占地中心最大偏差 0.000008 世界单位以内。用 1×1 树桩及 4×4 松树、杨树、雪松、苹果树、浅深石核对红标、蓝色占地和相邻绿色预览。将现有工人拖至树后和树前，脚圈按遮挡显隐。前台附加参数 `-- --capture-alignment` 输出图证。
- [建造分类](../../tools/smoke_hud_tabs.gd) 40、[建造提示](../../tools/verify_build_card_tooltip.gd) 36、[基础链](../../tools/smoke_foundation_loop.gd) 242、[朝向](../../tools/smoke_building_facing.gd) 69。仅名称、锁定轮廓与费用通过。夹具经工地收料和完工加速前置，悬停厨房提示需先建成牧场，完工后点击可放置。种子 23 的 1×1 松树 (-18,5) 拒绝铺路，工人绕行、采尽并送回广场后可铺。住宅后视按 320 像素原图烟口 (174.6,78.5) 独立对照。
- 隔离合计 11 个入口 1573 项退出 0，无脚本错误。只复跑受末次滚动条改动影响的首页。朝向用例主动写入无效路径产生一次预期 `open_temp_failed` 并核实回滚。三份故障副本分别改错周期、松树锚点和提示，均退出 1。独立默认首页限帧退出旧版有 MP3 持有告警，新版该次未见。标题脚本中途有间歇性对象释放告警，最终详细轮无此告警。隔离副本两版均提示未加载 .NET 工程程序集。
- [截图目录](../../artifacts/screenshots/save-1212/) 21 张，含[首页载入](../../artifacts/screenshots/save-1212/LoadSlotButton.png)、[镇内档位](../../artifacts/screenshots/save-1212/town-slots.png)、[开关](../../artifacts/screenshots/save-1212/speed-narrow.png)、[底座](../../artifacts/screenshots/save-1212/resource-002.png)、[遮挡](../../artifacts/screenshots/save-1212/worker-behind.png)、[锁定](../../artifacts/screenshots/save-1212/kitchen-locked.png)与[解锁](../../artifacts/screenshots/save-1212/kitchen-unlocked.png)。以 Godot 视口实际矩形投递事件并在绘制后读取窗口，不使用系统鼠标。两版同为 1280×720、四份各约 576 KB 的真实旧档，含 480 个资源点、3200 格道路。Win32 确认前台轮，开始新游戏和载入首帧分别从 1203、1165 毫秒降至 142、33 毫秒，随后各五次中位数为 18、20 毫秒。末次留缝复测 22、33 毫秒，系统核实可见未最小化，Godot 报焦点，系统未确认前台焦点。正式入口未测真实音频，用 Dummy 隔离。资源与卡片截图副本停用着色器磁盘缓存，避免自建 user:// 与缓存目录冲突。
- 本机 Godot_Docs 查阅 `classes/class_viewport.rst`、`classes/class_time.rst`、`classes/class_scrollcontainer.rst`、`classes/class_sprite2d.rst`。本次清单、缓存校验和日志保存在 `%TEMP%/SAVE-1212-09-1797070071687/` 的 `final.tsv`、`frames.tsv`、`frozen.json`、`imports.json` 及对应子目录。

## 水利集成 HYDRO-QA-1212（2026-12-12）

- [水利整链](../../tools/smoke_waterworks_integration.gd) 用种子 712 的真实 Main、独立存档与 1980×1080 视口。按控件矩形点击水利页、卡片、变速、取消和确认。无头环境按相机投影调用控制器的预览入口，放置与拆除由视口投递，工人和秒拍由正式倍速节点分步推进。参考本机 Godot_Docs 的 `classes/class_viewport.rst`、`classes/class_window.rst`。
- 前台对照可依次选水车 (-6,18)、木桥 (-9,16)、石桥 (-22,11)、对岸水车 (-30,10)。水渠分别为 14、94 格，桥面为 8、9 格，后者拒绝木桥。两座桥和两座水车合计扣 65 木、75 石。检查旧档无河、单河与双泉，工地和完工读槽，工人实际过桥、占桥拒拆、拆渠保路，暂停与三倍速供水、在岗农场每拍两作物且不耗水。
- 隔离工程独跑与合并复测均 224 项通过，退出 0。副本把总木材期望改成 66，准确失败一项并退出 1。同版水网 20、槽位 59、水利经济 29、工人 36 项通过。运行前需有 15 张水利贴图导入缓存，本次副本按源文件、导入参数与缓存摘要核对后复用。无头结果不覆盖前台动作与画质。
- 高倍地图落地后，以同一冻结副本重跑 80 个 smoke 和 verify-worker-chop，68 通过、9 失败、4 无效。原 74 项脚本摘要、退出码、脚本错误数及归一化失败内容均未变。新增水利 7 项均退出 0 且日志无异常，含界面 41 项、显示 352 项、场景 69 项和整链 224 项。独立读档对照按 2×→4×→8×→4×→2× 切换，确认 17 段桥面、4 个桥头、一车一渠及缩回释放。首页 188 项通过，两轮均有退出时单个对象泄漏警告，独立详细复跑未复现。
- 最终交互版本再次冻结 81 项，67 通过、10 失败、4 无效。水利 7 项全过，界面增至 42 项，场景增至 89 项，覆盖 F10 恢复报价、数字键、轮面拾取和删除确认。与原 74 项及上一轮相比仅 `smoke_main_hud.gd:134` 转失败。首次采集标记断言在上轮副本 10 次中失败 3 次，本轮 10 次中失败 8 次，随后图标及重标均通过。固定 120 帧时两版各 3 次全过，固定 10 帧时两版均复现。该用例未排除首个资源点已有自动标记，复验需保留时序与标记状态。未改原用例。
- HYDRO-HUD-CHECK-1212 复验确认夹具竞态。固定种子 712、10 帧时，两版首个木材点均剩 50000 且已自动标记，重复请求返回 false。[HUD 测试](../../tools/smoke_main_hud.gd) 改选首个有余量且未标记的资源，模拟照常运行。三种种子、快慢帧率及两版共 24 次对照与未插桩 12 次均通过全部 81 项断言。两次故意抢先标记均只失败一项并退出 1。独立全量复扫恢复为 68 通过、9 失败、4 无效，原 74 项结果与基线一致，新增水利 7 项全过。

## 整合回归 QA-FINAL-1212（2026-12-12）

| 验收范围 | 通过 | 失败 | 无效 |
| --- | ---: | ---: | ---: |
| 同名基线 63 项 | 49 | 9 | 5 |
| 首轮全量 72 项 | 56 | 11 | 5 |
| 商品、朝向、地图整合后全量 72 项 | 58 | 10 | 4 |
| 道路定向复测后汇总，沿用整合轮其余结果 | 59 | 9 | 4 |

- 两份隔离工程各跑 71 个 `tools/smoke_*.gd` 和 `tools/verify-worker-chop.gd`。Godot 4.7.1 RC1 使用 `--headless --audio-driver Dummy`，逐入口隔离 APPDATA、LOCALAPPDATA 与临时文件，副本 MCP 端口设为 0。整合清单 SHA-256 前缀 `015c5919e93c`，`town_map_art.gd` 从 `38cfc99484a8` 更新到 `c7d48547da30`，`minimap_control.gd` 为 `ef46e1eab444`，`town_river.gd` 为 `c0ebdf10bd47`。完整日志与逐项对照见本机临时目录 `VAL-1212-1797043795664/final-qa/` 的 `integration/full/`、`final-results.tsv`、`final-report.json` 和 `road/`。
- `smoke_town_goods_ui` 用真实存档重建六栋 5×5 建筑。种子 0、河道布局 2 下原 x=-30 各占水 14、25、17、25、25、12 格，Main 在恢复前报 `saved river conflicts with occupied terrain`。仅把 x 移到 16，原类型、编号、纵坐标、间距和断言不变，六处均无水且可建，复测恢复七栋并通过。
- 对照 `base-suite` 的 63 个同名入口，48 个持续通过，朝向专题修订后 `smoke_building_facing` 通过 69 项。无同名基线的相机、采集容量、小镇地图、道路扩建、倍速、标题加载、河道、世界输入及伐木九项全部通过。
- 整合轮唯一新增失败 `smoke_road_drag_warehouse_sfx` 在同哈希独立工程复现 9/79 项失败，退出 1。1280×720 下道路两端投影 (608,572)、(672,609) 均被 HUD 拦截。夹具将镜头对准路线中点，投影移至 (608,342)、(672,378)，用正式 `_road_pointer_blocked` 分别校验两端，原 79 项检查全部保留。独跑、与道路扩建和世界输入并跑均通过 81 项，退出 0，后两项分别通过 39 和 33 项。副本移除居中步骤后新增两项及原九项都失败，退出 1。
- 同名旧失败均退出 1，去掉 `smoke_` 前缀后为 `economy`、`foundation_haul`、`hud_tabs`、`kitchen_fruit_flow`、`main_type_safety`、`production_selector`、`town_hud`、`town_industry`、`weighted_dispatch`。`town_industry` 还含 17 条脚本错误。四个无效入口也在旧日志报错。`plaza_haul:47` 缺 amount、`unit_gather_and_haul:389/182` 缺 plank 和 stone，均自然退出 0。`initial_play:34` 缺 worker_id、`recruitment_center:31` 初始金币断言中断，外层 120 秒超时记 124，首轮加 `--quit-after 900` 均退出 0 且仍有脚本错误。
- 朝向和放置特意触发的 `open_temp_failed` 属于回滚检查。整合轮 `main_hud`、`ui_compact_hud`、`title_loading` 断言通过，退出时有 ObjectDB 泄漏提示，独立详细日志复跑未复现。`plaza_haul` 的脚本错误和资源未释放均可复现。判读时同时检查退出码、断言、脚本错误及退出警告。

## 小地图平移与建筑悬停对照（2026-12-12）

- 分层地图复测使用 `wind/run2.py map2 <新运行名> first`。主桌面可追加 `--visible`，`WIND_N=360`，以 `compare2.py mainBase1 <新运行名>` 对比前台。脚本预热后主动刷新分层并更新相机框，要求 `get_map_stats()` 的六项计数同时增加，独立测量 `_paint`、`_rebuild` 和 `_draw_camera_frame`。删去预热刷新后，即使相机框仍更新，也会退出 1。参考本地 `classes/class_canvasitem.rst`。
- 旧版用 `base` 的副本跑，新版用独立快照，两侧各 3 轮，每轮每段 360 帧。真实同档及镜头路径、悬停点、命中 ID 完全相同，1× 投影反算相差 0.0003 世界单位。无头固定步长，按微秒 p50/p95/p99 记录。1× 绘制 1914/2811/3536 → 6/10/17，整帧 2015/2985/3654 → 17/28/71。2× 绘制 1568/2039/2819 → 6/10/15，整帧 1645/2174/2946 → 21/34/71。新版两档各 1080 次框重画，平移无图层重绘或扫描。预热每轮扫描 572 项，资源层实测 979–1077 微秒。悬停候选两版均为 85,116 次，拾取 104/194/369 → 112/235/464，不能据此声称拾取提速。无头对照未包含 GPU 和工人移动负载。
- WIND 使用 `perf-before/src` 旧地图冻结版本与当时工作区资源，临时副本插桩，无共享业务代码变更。真实 Main 读同一档，81 栋住宅加广场、480 装饰、11 角色，1980×1080。暂停模拟，手动同步镜头及小地图，直接调用真实拾取与悬停反馈。空闲、1× 平移、密集悬停、2× 平移四段各预热 20 帧再采 240 帧，三轮含一次反序。存档 SHA-256 前缀 `7348e1d7a0e0`，相机轨迹与逐帧命中 ID 相同。每轮命中建筑 233/240，检查了两档投影反算、镜头同步与悬停清空。
- 无头 Dummy，固定模拟步长，墙钟测量每段累计 720 帧。微秒 p50/p95/p99 分别为 1× 小地图绘制 1834/2346/2687，含重新分类 178/291/393，平移整帧 1912/2446/2793；2× 绘制 1618/2397/2843，整帧 1700/2558/3145。两档均每帧重画 572 项。悬停累计 57,072 次建筑候选，拾取 101/175/226，含反馈的整帧 226/457/576。优先验证 1× 仅更新相机框。无头数字不能推定前台帧率。参考本地 `classes/class_time.rst`、`tutorials/editor/command_line_tutorial.rst`。
- 测试入口在临时 `wind/run.py`，`base <新运行名> first` 使用冻结档，主桌面前台可追加 `--visible`。每次使用独立 APPDATA 和 LOCALAPPDATA，结果在 `runs/<运行名>/metrics.json` 与 `engine.log`。新地图旧档不兼容时先用 `new` 生成新档，再让新版优化前后使用同档。分层后须重新核对静态层与镜头框的计时边界。
- 西河旧档例证保留在隔离诊断 `river_diag_1797046349869/evidence/qa_west`。原 794 格水面下农场 41 在 (-44, 6) 的 5×5 占地全干，支流版 2268 格水面下占地 25 格全湿，`cross_west` 读档报 `main.building.b001` 恢复失败。复测使用原 `town-goods-ui-1459009.json` 的副本，勿取失败退出后已覆写的 `old.json`。

## 首页轮播与加载镇徽验收（2026-12-12）

- `python -B tools/register-title-gallery.py` 默认只校验母图与运行图，按实物后缀配对 `town-01` 至 `town-10`，记录源图和成品的 SHA-256、实际尺寸及设计视口。加 `--with-seal` 包含 `ui.title.town-seal`。只有 `--write` 会合并清单，须先协调好其他清单写入者。隔离副本验证了重复执行、旧字段保留、异后缀、缺图、路径或 ID 冲突以及写入前清单变化时拒写。
- `tools/smoke_title_loading.gd` 复用首页真实时间推进与线程加载，按原首页 → 十幅新图 → 原首页检查渐变、缩放、中心、可见范围、菜单稳定和上一幅纹理释放。设置在淡入中途打开，新建与手动载入分别验证弹窗海报暂停和关闭释放。隔离副本将右边与下边各缩进 2 像素并持有旧纹理，触发 32 项失败并退出 1。
- 视频与静帧在 1980×1080、1000×720、1365×769、1280×720 检查同一覆盖区域，按 1920×1080 原片坐标 (1740, 900) 校验镇徽中心、可见时机和退出。无窗口验收只覆盖几何和状态，实际黑边、采样抖动与动态遮盖由前台验收。参考本地 Godot 文档 `classes/class_texturerect.rst`、`classes/class_canvasitem.rst`、`classes/class_resourceloader.rst`。
- 交付时从最新清单的 588 条追加十幅海报和镇徽至 599 条，原有内容逐项相同，重复运行无变化。核对 11 对源图和输出的 SHA-256、成品与导入缓存的 MD5、隔离副本缓存 SHA-256。十图均为 1664×936、10 级 Mipmaps。画质审计本批运行图 11 项 OK，全库既有 134 项违规仍在。
- 镇徽原图保留在 `assets/ui/source/town-seal.png`。以金边内切圆排除外围杂点，预乘 Alpha 后按 1240 → 620 → 310 → 160 分步 Lanczos 缩放，恢复颜色并扩展透明边缘。160×160 成品中心半径 77 像素内全不透明，边缘 480 个过渡像素，实读 7 级 Mipmaps。参考本地 `classes/class_image.rst` 与 `tutorials/assets_pipeline/importing_images.rst`。按原片坐标叠加抽帧，固定白星被覆盖，约第 7 秒另有浅色残影向上移到卷纸处，需前台复核。原片保持不变。
- 正式十图及镇徽在隔离工程复验，含请求下一张图时切入 Main 后释放纹理。Godot 4.7.1 RC1 无窗口 Dummy 130/130，退出 0，强制首项失败退出 1，默认档哨兵无变化。导入描述和缓存为本机生成物，其他环境复验时需核实 Mipmaps 设置。

## 建筑短按与详情试听（2026-12-12）

- `tools/smoke_road_drag_warehouse_sfx.gd` 原来直接刷新详情并要求自动播放工作声，在新规则下 77 项中该项失败。现将相机移至真实农场，向视口投递左键按下和松开，核对命中、播放 `entity-select.ogg` 短反馈且工作声播放器保持停止。主动点「试听」才发出一次 `preview_sound` 并播放农场工作声。18 种建筑音效、仓储、道路和高亮检查保留。
- 隔离副本分别禁用短反馈、恢复自动长播、禁用主动试听，均只报对应一项失败并退出 1。一次复跑退出时出现资源残留提示，夹具释放 Main 后给混音线程留出 0.15 秒。Godot 4.7.1 RC1 无窗口 Dummy 连续三轮 79/79，均退出 0，无脚本错误或退出警告。未验收实际扬声器听感。

## 小镇资产库（2026-12-12）

- DESK-1212 复查时 8765 无监听，按原入口恢复，仅监听回环地址。首页、脚本、样式与卡片接口可读，13 张卡片、26 个唯一音效 ID，逐条 GET 的音频与清单 SHA-256 一致并可完整解码，站点 55 个文件校验不变。未设置开机启动。
- [02] [小镇资产库 · 音源授权加工](static-assets.md) 负责原始音源、许可与混音加工。十段候选的游戏侧交接目录为 `output/town-foley-1212/`。[09] 验证工具负责网页试听、切换与验收，网站独立放在 `C:/jhj/Develop/Project/my-demo-0712-asset-desk/`，不随游戏运行。
- 在网站目录运行 `python -B app.py`，打开 [小镇资产库 · 音频库](http://127.0.0.1:8765/#audio)。按用途筛选，点播放或「听现用」，用「对比替换」试听候选后再点「更新并导入」。相同文件标明正在使用，未接入的槽位只允许试听和下载。备份保存在网站的 `backups/`。
- 26 段声音的固定编号 `SFX-001` 至 `SFX-026` 保存在网站 `audio/library.json` 每条记录的 `id`。收到编号按该字段定位，`file` 为库内文件，`origin` 和 `source` 追溯原音，`target` 是对应游戏槽位。例如 `SFX-019`「矿石碎裂」指向网站 `audio/stone-0.wav`。新增素材登记新编号，不按列表位置重新分配。
- 支持按 ID 搜索、单条复制及跨筛选多选。工具栏显示结果外数量，全选只追加当前结果，清空作用于所有勾选。复制文本按清单顺序每行一个 ID。网站 `verification/check_ids.py` 通过模拟剪贴板测试单条和批量、拒绝权限、键盘、窄屏、刷新和试听对比。截图见 `preview-audio-id.png` 与 `verification/mobile-id.png`。
- 10 段原混音与 16 段备选对应 10 个真实槽位。授权与加工见网站 `audio/SOURCES.md` 和 `audio/library.json`。七个来源页已核对 CC0，Impact Sounds 仅提供选材链接。浏览器解码 26 段候选和 10 段现用，核对互斥播放、移动端、图片和动画预览。临时项目执行 OGG 与 WAV 两次实际导入、备份和旧版本拒写，正式音效与清单校验值不变。证据见网站 `verification/proof.json`、`preview-audio.png` 和 `preview-audio-compare.png`。

## 首页加载与暂停设置验收（2026-12-12）

- `tools/smoke_title_loading.gd` 在独立 user:// 验证首页空档、坏档、命名、自动档与旧版 `main-scenario-world.slot-3.json`，用真实视频和静帧检查约 8 秒溶解，异步进入 Main，核对 3 秒保底、就绪后 0.5 秒按键或鼠标跳过、镇名与 BGM。Main 入树后保留四帧供 HUD 完成延迟布局。提前移除的反例可复现视口为空，场景回调错误现在会让测试失败。
- `tools/smoke_game_options.gd` 使用一次性配置目录，核对六键命中、暗幕、暂停与原暂停恢复、Esc、全量滑块及读数、离散 1 或 5 秒、写盘重置和 Master 静音不改独立音乐。存档子页关闭后先回暂停菜单，`tools/smoke_hud_layout.gd` 再通过关闭键验证恢复原建造预览。
- Godot 4.7.1 RC1，无窗口、Dummy、独立 APPDATA 和 LOCALAPPDATA。标题 69/69、设置 194/194、布局 0 失败，均退出 0。两入口各强制一条断言失败均退出 1，默认目录哨兵未改。标题普通模式退出偶见一个 ObjectDB 残留警告，verbose 复测未定位。`smoke_town_hud` 的自动建造和厨房提示两项在修改前已失败，保留原断言。
- 下一轮主题验收在 `smoke_ui_theme.gd` 加入 14 个 guild 图层登记、切片和透明角检查。素材尚未合入时 14 项明确失败。旧主题和道路仓储音效基线分别为 0 失败、77/77，新增美术和点击防叠播待集成验收。
- 红框精简后设置旧用例为 194 项中 61 失败。现按独立单位表逐字核对数值与单位，每行仅标题和当前值，无量纲不显示「权重／系数」后缀，另测 1.25 与 2.75 像素。保留范围、步长、重置、写盘等检查。隔离复跑 235/235，退出 0，强制首项失败退出 1。

## 道路拖拽、本厂独立货仓 0/20、建筑音效、双色高亮与静态锚点烟测同步（2026-12-11）

针对 4 页签建造栏（基础/生产/存储/贸易）、生产建筑与厨房非金币物理产物写入本厂自带独立货仓（`storage_inventory`，0/20）、满仓停产报「独立货仓空间不足（已停产）」并以羊皮纸深铁锈红（`TownUiTheme.PAPER_LOSS`）高亮、工人自动搬空腾位复产、18 种建筑专属工作音效及详情试听、左右键拖路修删与确认弹窗、门内第一格非道路工作/施工站位、建造选址与升级悬浮右上角资源双色高亮，以及静态建筑贴图顶边透明留白扣除，完成受影响旧烟测最小定向适配并新增端到端专项烟测 `tools/smoke_road_drag_warehouse_sfx.gd`。

```json
[
  {
    "script": "tools/smoke_hud_layout.gd",
    "summary": "建造纵轨适配 4 页签（纳入 BuildTab_storage 居中与边界检查）",
    "result": "PASS (0 failures, exit 0)"
  },
  {
    "script": "tools/smoke_main_hud.gd",
    "summary": "激活分类列表更新为 [基础, 生产, 存储, 贸易]",
    "result": "PASS (exit 0)"
  },
  {
    "script": "tools/smoke_ui_compact_hud.gd",
    "summary": "纵轨预期标签更新为 4 项（含存储）",
    "result": "PASS (exit 0)"
  },
  {
    "script": "tools/smoke_status_overlay_anchor.gd",
    "summary": "静态 Sprite2D 顶边期望按 TextureMetricsCache.get_frame_used_rects 扣除顶部透明留白",
    "result": "PASS (exit 0)"
  },
  {
    "script": "tools/smoke_foundation_economy.gd",
    "summary": "FOUNDATION_BUILDING_INDICES 补入索引 5；基础经济与旧档往返校验全部通过",
    "result": "PASS (98 checks, 0 failures, exit 0)"
  },
  {
    "script": "tools/smoke_worker_worksites.gd",
    "summary": "农场产出校验对齐本厂独立货仓 storage_inventory（output_inventory 为 0），配合门内第一格工作站位契约",
    "result": "PASS (exit 0)"
  },
  {
    "script": "tools/smoke_inspection_layout.gd",
    "summary": "_check_open_sawmill 校验木板/石材直入本厂独立货仓（4/20、2/20）并支持从本厂提货与普通存仓独立显示",
    "result": "PASS (exit 0)"
  },
  {
    "script": "tools/smoke_foundation_loop.gd",
    "summary": "保留 4 页签校验；加工厂与矿井物理产物直入本厂独立货仓，由工人自动回广场及直供下游建矿井/升级住宅",
    "result": "PASS (exit 0)"
  },
  {
    "script": "tools/smoke_physical_production.gd",
    "summary": "全目录生产建筑与厨房的非金币物理产物校验写入本厂 storage_inventory（金币及其他沿用 output_inventory），保留全量物流搬运与守恒断言",
    "result": "PASS (452 checks, 0 failures, exit 0)"
  },
  {
    "script": "tools/smoke_road_drag_warehouse_sfx.gd",
    "summary": "端到端专项烟测：左/右键拖路修删与 RoadRemovalDialog 取消/确认、门内工作/施工站位、无大仓库直入本厂 0/20 货仓与 20/20 满仓停产/batch=1 急搬/PAPER_LOSS 深红预警/搬空复产、18 种建筑音频流与试听、静态贴图顶边留白扣除与缓存零重复回读、建造选址与升级悬浮双色高亮",
    "result": "PASS (77 checks, exit 0)"
  }
]
```

所有脚本均在隔离临时 `APPDATA`/`LOCALAPPDATA`（通过 `[System.IO.Path]::GetTempPath()` 完整长路径避免 Windows 8.3 短路径不匹配）下以 `--headless --audio-driver Dummy` 执行，全部退出码 0。

## 经济与矿港烟测的退出码（GD-NORM-014，2026-12-06）

旧经济入口执行了 28/35 个断言，其中 9 条通过。第 75 行在农场未登记时读取空快照的 `level`，脚本没走到收尾。在有界运行器中，它到达帧上限后以 0 退出。现入口分组执行检查并要求每组返回完成结果，然后统一决定退出码。空快照会触发检查失败，分组内出现运行错误也会以 1 结束。正常运行通过 55 项。隔离副本强制一项断言失败、注入空快照读取异常，两次均退出 1，且无成功标记。

旧断言中，广场 8 床改为目录的 10 床，住宅每级仍增加 5 床。农场即时放置扣费、余额不足直接拒绝升级、立即存取仓、拆除直接返还广场、仅登记派工即生产等旧预期，按[现行建造和经济契约](core-building-loop.md#2026-12-06-六座建筑四级升级与窗口适配)改为实际领货、到货、扣料和结算。保留混存 20/200、供水塔只存水 200、非法与超容原子拒绝、拒绝部分支付、搬迁保存库存与派工、拆除后停止生产、半额回收向下取整、一级/二级每周期 2/4 作物。农场需先建住宅和加工厂，费用为 15 木与 5 板。升级等最后一批材料送达才同时扣料、升等。

矿、港持久化入口各自只退出一次，保留注册、保存、新注册表载入、快照全等、五类元素与坐标投影。正例分别从 10/10、13/13 增至 11/11、14/14，新增一次成功清理文件的检查，退出 0。旧版强制快照比对失败后仍打印成功并退出 0，新版均退出 1 且无成功标记。烟测档采用每进程独立文件名，结束清理自身的正文、`.tmp` 和 `.commit`。在共用模拟玩家目录的并发试验中，矿和港各运行正例、断言失败、运行异常三种情况，共写入并清理六份不同的测试档。13 个模拟正式档、旧烟测档及副本的 SHA-256 未变，监测到零触碰事件。

`smoke_town_hud` 的两条旧失败仍可复现，涉及待办页的自动建造开态和缺粮时的厨房建议。当前主场景清空建议，收到旧动作时提示去建造页。待办面板仍展示该开关，产品是否继续保留这个入口待确认。该入口保留独立诊断，矿港场景的可见画面与物理交互未纳入验收。

## F10 布局夹具复查（GD-NORM-009，2026-12-06）

接续 GD-NORM-001 的 147/158 基线。旧用例误点了工具栏下的标题和另一张同名插画，在未进入编辑模式时读取辅助边框，把物理窗口尺寸当作画布尺寸，并在提示到期后抢先检查可见性。修正后的夹具通过视口投递真实输入，核对焦点输入框实际收到的字符、完整目录面板的边界、直属父级辅助边框与选中子控件。局部位置存读使用父级内的非默认坐标。绘制观察器只记录原方法在真实绘制回调中的返回值。临时负面对照停用绘制回调后，三条绘制检查均如期失败。

| 布局入口的运行条件 | 通过 / 执行 | 退出码 | 观察结果 |
| --- | ---: | ---: | --- |
| 改前夹具，已含 005 | 147/158 | 1 | 11 条失败，另有 25 条绘制时机错误和 3 次已释放对象异常。 |
| 仅改夹具，同一运行时 | 164/167 | 1 | 原有 11 条失败中 10 条通过。保留扫描失败，新增中断框选和重建卡片落盘两条失败。 |
| 合入 010 的运行时 | 165/167 | 1 | 真实切换建造页后，居住房卡片的插画重新保存了位置、缩放和显隐。未再出现绘制时机或已释放对象异常。 |
| 再合入 012 的可见性修正 | 166/167 | 1 | 扫描结果与九个 HUD 根下可见子控件的集合完全相同。仍能复现退出 F10 后框选未取消。 |
| 最终集成，含 011、013 | 167/167 | 0 | 按住鼠标再退出 F10，活动框选清除。小地图 MapClip 为内部节点，目录和重建卡片落盘检查全部通过。 |

改动前，九个 HUD 根下有 130 个可见的非 Container 子控件，扫描 API 返回 142 个，多出的 12 个都隐藏。纹理目录自己的隐藏与锁定过滤一直通过。框选问题另用真实视口输入复现，鼠标按住空白画布开始框选，按 F10 退出后检查其状态。这两项按现行[布局编辑规则](../rule/ui-layout-editor.md)保留断言。

最终临时工程的文件集合 SHA-256 为 `cb14b90e6edfefc2c6b28d89c8ed816996ad6ccc40d6b9e770ee5927553c2a67`。该快照按 005 的交付哈希核对了工人和加权派工脚本，同时确认 011 的 `MapClip` 为内部节点、013 在退出 F10 时清除框选。32 个正式入口中 30 个通过。相对改前，布局从 147/158 提升至 167/167，小地图从 29/29 增至 32/32。其余入口的断言通过数与退出码一致。旧 `smoke_town_hud` 仍为 38/40、退出 1，涉及自动建造状态与缺粮建议，最终日志还记录了退出时背景音乐资源未释放。旧 `smoke_economy` 仍为 9/28，因第 75 行读取缺失的 `level` 字段中断，退出码 0 来自运行帧数上限。

在同版临时工程中直接运行布局、同时运行 HUD 与布局、同时运行两个布局进程，所有进程均退出 0。共享模拟玩家目录的七个哨兵文件 SHA-256 一致，运行中没有文件事件。每个进程各自生成场景档并清理自身目录。此次使用无窗口模式，前台像素与物理鼠标交互未纳入核对。

## HUD 与布局烟测的存档隔离（2026-12-06）

`smoke_main_hud.gd` 和 `smoke_ui_layout.gd` 在创建 Main 前，用当前进程的 Godot 项目设置为 `user://` 分配新目录。目录已存在或无法创建时以 1 退出。HUD 与布局用例分别写 `hud-smoke-town.json` 和 `layout-smoke-town.json`。测试先释放 Main，让场景完成退出存档，再清理本次目录。真实编辑器继续使用自己的默认布局路径及原有读写流程。

| 直接运行的入口 | 改前 | 改后独跑与并发 |
| --- | --- | --- |
| `smoke_main_hud.gd` | 76/76，退出 0。默认布局曾被临时删除，模拟玩家场景档被改写。 | 76/76，退出 0。 |
| `smoke_ui_layout.gd` | 原入口只跑 20 项就以 0 退出。临时副本等待两个协程完成，并用实际画布范围框选后，147/158 通过，退出 1。 | 147/158，退出 1。与完整基线逐条同序同结果。 |

两个用例原有的 43 和 125 个断言位置均已执行，断言表达式保持不变。完整布局测试仍有 11 条既有失败，涉及层级扫描、选择、变换、文字输入、面板边界与保存提示。此外，直接调用绘制函数会产生绘制时机错误，释放测试控件后恢复原父节点还会触发三次已释放对象转换错误，位于 `RuntimeUILayoutEditor._restore_original_child_parents()`。布局功能的整体通过状态仍待单独验收。

无窗口验证使用临时工程及隔离的 `APPDATA`、`LOCALAPPDATA`，覆盖单独启动、两个入口同时启动和同一入口开两份。模拟玩家目录里的布局和当前场景各有主文件、`.tmp`、`.bak`，另有一份旧场景档，共七个哨兵，SHA-256 均保持不变。Windows 文件事件同时核对了运行途中的改写和重命名。各测试进程都生成了自己的场景档，正常退出和断言失败退出时均清理了本次目录。

## 小镇实机对照

角色动作、角色详情、自动建镇与读档沿用同一套独立存档复验。记录里附有可执行烟测入口、修复前后的同路线抽样和下一轮的通过条件。[2026-12-02 实机巡检](../change/validation-tools/2026-12-02_小镇实机巡检.md)

## 资源物流与调度回归（2026-12-02）

八个已有入口在 Godot 4.7.1 RC1 无窗口模式下共通过 489 项断言。每个进程使用独立临时 `APPDATA`、`LOCALAPPDATA` 和 `user://`，以 `--headless --audio-driver Dummy --path <隔离工程> --script res://tools/<脚本>.gd` 启动。以下记录对应本轮[资源物流与调度约定](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)。

| 验收入口 | 通过 | 核对内容 |
| --- | ---: | --- |
| `smoke_game_save` | 91 | 从旧农场和仓库工地读档，工人完成施工、升级和 10 木分仓订单。再次读档后逐项核对资源、建筑、道路、工人和装饰。 |
| `smoke_game_save_slots` | 59 | 覆盖坏槽、异步存盘、覆写、重启保槽和散料堆。旧档无运单的 4 份果实随工人回广场，新档工人携带的 10 石恢复原运单并送到加工厂工地。 |
| `smoke_foundation_loop` | 207 | 从零木石板和十名工人开局，同时使用自主采集和额外手动标记。验证在途重载、两页真实建造卡、住宅→加工厂→矿井、十批 2 木制 1 板、矿种选择及实际卸货、40 木运抵后住宅升至 2 级。 |
| `smoke_marked_resource_collection` | 31 | 有限来源按剩余量分配背包，取消单个标记后保留已采货物，另一个手动标记继续交付。 |
| `smoke_kitchen_fruit_flow` | 31 | 经正式读档恢复旧厨房，核对两个工位的果树预约、厨房卸货与加工、取消返仓和拆除后散料回收。 |
| `smoke_town_automation` | 31 | 验证固定种子 480 个木石点的占地、标记、居民任务、解锁和 223 点旧地图的恢复。旧档的采集关闭字段不再控制派工。 |
| `smoke_town_task_priority` | 13 | 验证可执行工种的名额、认领失败后的重选、工位确认及实际库存从 119 木经两趟运回增至 144 木。 |
| `smoke_placement` | 26 | 清场时 21 木、10 石留在散料堆，广场余额保持原值。覆盖放置与移动坐标、重复清场、读档及落盘失败回滚。 |

守恒检查分别读取天然点余量、工人背包、厂内库存、广场余额和累计收支。同期自主采集可增加总量，搬运只改变货物位置。存档槽按 JSON 的数值和结构核对整张运单，包括来源、目的地、阶段及背包。

八个进程均以 0 退出。放置用例故意用文件充当保存目录，引擎产生一次预期的 `open_temp_failed`，随后核对占地、装饰、散料和账本回滚。最终日志没有脚本异常或退出时的资源泄漏报告。

## Stable Direction

- Run Godot headless startup after any scene or project configuration change.
- Add focused `SceneTree` smoke scripts as systems gain deterministic contracts.
- Headless success proves parsing and scripted invariants, not camera framing or UI quality.
- Visual acceptance runs the game at target resolutions and records the command output or
  screenshot path with the task result.
- Offline asset tools must accept explicit paths and must not write to source assets by
  default.

## Acceptance

The baseline command is the Godot 4.7 console binary with `--headless --path <project>
--quit`. Later smoke scripts must return nonzero on invariant failure and name the failed
contract.

## Placement and save smoke tests (2026-11-12)

- `tools/smoke_placement.gd` now checks deferred material charges, exact decoration yields,
  moving without earning a second yield, and a confirmed decoration save failure that
  leaves the grid, buildings, decoration sprites, and ledger intact. Its decoration fixture
  preserves the plaza and game metadata.
- `tools/smoke_game_save.gd` checks the 10-worker start and 10 plaza housing slots, explicitly
  finishes construction and reaches town Lv.4 before upgrading, then compares saved worker IDs,
  building positions and level, inventory, resources, roads, decorations, and restored staffing.
- Both scripts pause simulation, disable auto gathering, and use a unique save file per process.
  Failures retain that file for inspection. The HUD reads its layout on startup, so use a
  separate Windows `APPDATA` for the whole process. Direct runs in the normal `APPDATA` read the
  real layout and use the default engine log directory. The scripts invoke no layout write actions.
- The visible placement run exited 0. The first save run failed only at dictionary equality.
  Its retained save had empty cargo for all 10 workers and the expected balances, including
  700 wood. Godot parses JSON numbers as floats (`Godot_Docs/classes/class_json.rst`), so the
  updated check requires the same resource keys and compares each amount exactly, reporting
  both values and types. The final visible rerun passed every assertion and exited 0.
  The HUD callback-after-free error is gone; texture/RID and ObjectDB cleanup errors remain
  at shutdown. This is a functional PASS, not an error-free process log. See
  [the final acceptance record](../change/ui-and-readiness-review-2026-11-12.md).
- Run the following from a visible terminal at the project root after the current game exits,
  since the project autoload listens on port 9090.

```powershell
$engine = 'C:\Dev\etc\Godot_v4.7.1-rc1_mono_win64\Godot_v4.7.1-rc1_mono_win64_console.exe'
$priorAppData = $env:APPDATA
$smokeAppData = Join-Path ([System.IO.Path]::GetTempPath()) ('my-demo-0712-smoke-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $smokeAppData | Out-Null
try {
    $env:APPDATA = $smokeAppData
    foreach ($script in 'smoke_placement.gd', 'smoke_game_save.gd') {
        & $engine --path $PWD.Path --script "res://tools/$script"
        Write-Host "$script exit code $LASTEXITCODE"
    }
} finally {
    $env:APPDATA = $priorAppData
}
Write-Host "Smoke data and logs: $smokeAppData"
```

## Foundation loop smoke (2026-11-29)

- `tools/smoke_foundation_loop.gd` uses the real Main scene, generated resource nodes,
  collection actions, worker simulation, construction delivery and production selection.
  It checks the zero-stock start, manual marking, cargo conservation, a save/reload during
  wood transport, exact building costs, completion prerequisites, 2 wood to 1 plank, mine
  recipes and persistence. After building the mine, it collects another real tree and
  invokes the residence detail upgrade button, checking level 2 and an exact 40-wood debit.
  The legacy economy fixture is separate from the resource loop.
- The smoke uses the actual build tabs to check that 基础 shows `[0]` and 生产 shows
  `[13, 10]`. It presses each visible card in its own tab before placing the building.
  `BuildTabRail` must expose only `base` and `production` in that order, so a legacy
  tab with no cards cannot pass on category content alone.
- The independent default-path check creates old-path and old-slot copies inside the
  isolated user directory. It checks that the new default creates only a plaza and preserves
  those copies byte for byte, and that old indices and the old slot remain readable.
- Each wait is limited to 6,000 worker steps of 0.2 seconds. The script has a 120-second
  wall-clock watchdog and returns nonzero on assertion failure. It retains its test save.
- This dispatch explicitly authorizes bounded headless checks with isolated `APPDATA`.
  Run from the repository root with the registered Godot console binary, `--headless
  --audio-driver Dummy --path <project> --script res://tools/smoke_foundation_loop.gd`.
  Set `APPDATA` to a new temporary directory before starting the process and restore the
  caller's environment afterwards. The real user directory is outside this test's scope.
- The optional user argument `-- --capture-foundation` is for the coordinating chat's
  visible run. It uses the real build-card and selector rectangles to open cost and recipe
  UI, then writes `artifacts/screenshots/foundation-gathering.png`,
  `artifacts/screenshots/foundation-plank-cost.png` and
  `artifacts/screenshots/foundation-mine-recipes.png` from the real project viewport.
  It keeps simulation advancement under script control. Gathering capture waits for the
  drawer animation to finish and the full inspection rectangle to enter the viewport.
  The mine selector must have
  a stable rectangle before the click. Key navigation and confirmation enter through
  the root window in the same frame so the embedded menu receives them and the row
  focus stays on the intended option. The list screenshot requires coal selected.
- With the final assets imported, the isolated headless smoke passed 200 checks and
  the 1980×1080 foreground capture passed 216 checks, both with zero failures. The
  foreground log is `capture-1904c73701c44bdda3fd3002d5923bb4/engine.log`. It confirms
  the full [marked-tree panel](../../artifacts/screenshots/foundation-gathering.png),
  [mine plank cost](../../artifacts/screenshots/foundation-plank-cost.png), and
  [open recipe list with coal selected](../../artifacts/screenshots/foundation-mine-recipes.png).
  These counts precede the visible-tab assertion added after the screenshots revealed
  three legacy empty tabs.
- Before the UI fix, the new assertion was the only failure in the isolated smoke
  (200 passed, exit 1). It reported `base`, `production`, `storage`, `trade`, and
  `decoration` as visible.
- The coordinating chat also verified the normal 1000×720 player window using the
  mouse. All three mining recipes switched successfully, iron stock rose from 2 to 4,
  double-clicking a tree marked it for collection, and the plaza and sawmill each
  displayed their plank icon. See the [narrow mine capture](../../artifacts/screenshots/foundation-mine-narrow.png).

## Screenshot Chain

- `tools/validate-core-scene.ps1` is the reproducible capture entry point. It copies the
  project to a temporary directory (excluding `.git`, `.godot`, `.codex`, and `artifacts`),
  then runs editor import, headless runtime, and a windowed Godot `--write-movie` capture.
- Each stage has a timeout, redirected logs, process-tree cleanup, and a nonzero failure
  path. Movie frames are validated before an atomic publish, so a failed run cannot replace
  an existing screenshot. Temporary copies are removed unless `-KeepTemp` is supplied.
- Verified command (PowerShell):
  `powershell -NoProfile -ExecutionPolicy Bypass -File tools/validate-core-scene.ps1 -OutputPath artifacts/screenshots/core-scene-1280x720.png`
- Verified result on 2026-07-12: exit code `0`; PNG `1280x720`, `67801` bytes, `2327`
  full-image colors, luminance range `17.526-255`, and non-background ratio `0.820615`.
  An independent Luna/Max read-only review confirmed visible terrain, brown grid/road
  boundary, three building classes, flag/crate decorations, shadows, and the current
  construction/blueprint animation frame.

## Failed Capture Methods

- `PrintWindow` produced a uniformly dark image and is not an acceptance path.
- `CopyFromScreen` timed out in this environment.
- Computer Use against the editor's embedded game view also produced no independent game
  window; the editor remained a single Godot process and the embedded view was a black
  placeholder. Do not treat that result as a valid screenshot.

## Reuse and Risks

- For a second viewport, reuse the same script with explicit `-Width`, `-Height`, and a
  separate `-OutputPath`; keep the source scene unchanged and compare the same pixel and
  visual contracts.
- A single movie frame proves the rendered state at capture time, not animation over time.
  The current scene's autoplay/loop configuration was checked separately; multi-frame
  capture should be used when temporal evidence is required.
- The user-owned Godot editor may remain open after validation. The script cleans all
  child/temp Godot processes; close the editor separately when a zero-process workspace
  gate is required.

## Inspection Panel Vector UI Smoke Contracts

- `tools/smoke_inspection_layout.gd`: verifies the vector inspection panel geometry (382x442),
  dynamic industrial frame drawing, and Flat button skinning without static texture dependencies.
- `tools/smoke_inspection_alignment.gd`: verifies row slot allocation (`STATUS_KEYS`), value label
  overrun protection, and object-pooled inventory cells (checking `icon.visible` rather than node
  presence). Both scripts pass headless execution cleanly.
