# 主场景

## 功能与场景索引

<!-- project-memory:features:start -->
- [实机验收](../rule/runtime-acceptance.md) - 前台窗口、正式入口、截图与错误日志
- [存档持久化](../rule/save-persistence.md) - 注册表、稳定 ID、读档、恢复与原子写入
- [场景边界](../rule/scenario-boundaries.md) - 主镇、矿区、港口、输入归属
<!-- project-memory:features:end -->

实际入口为 `res://src/main.tscn`，场景脚本为 `res://src/main.gd`。

## 新资源结构

主场景只消费 `assets/processed/main/` 下经过确定性检测、连通域分割、alpha 边界框紧裁剪的 item：

- `background/background.png`：场景底图，天然像素尺寸同时定义世界边界。
- `building/item-*.png`：建筑库与可放置预览。
- `road/item-*.png`：道路贴图库；道路系统只用其中 5 张（直行 `item-001`、转弯 `item-004`、三叉 `item-007`、十字 `item-011`、路尽头 `item-012`）。
- `decoration/item-*.png`：环境装饰层。
- `role/item-*.png`：角色布设层。
- `assets/processed/manifest.json`：记录来源、像素边界框、输出尺寸和校验信息。

所有 item 在 Godot 中保持裁剪后的自然像素尺寸，以底部中心作为接地点；场景位置按背景尺寸归一化计算，不再依赖旧版 48 像素网格或手工显示框缩放。

## 道路系统（RoadNetwork autotile）

道路为单一布设对象：逻辑占地 1m = 1 格，经 `BuildGrid.place(cell, Vector2i.ONE, {"kind": "road"})` 占格，与建筑双向互斥；道路不计费、不注册产出。实现位于 `src/world/road_network.gd`（RefCounted，由 `main.gd` 持有实例，构造时传入 `World/Roads` 层与 grid，并开启 road_layer 的 y-sort）：

- 内部维护 `_road_cells`（Vector2i -> Sprite2D）；API：`place_road(cell)` / `remove_road(cell)` / `has_road(cell)` / `resolve(cell)`（返回 {texture, flip_h, flip_v, scale, position}）。放置/拆除后自动刷新本格与四邻居；越界或已占用返回 false。
- 四邻居位掩码选片：E(1,0)=1、W(-1,0)=2、S(0,1)=4、N(0,-1)=8；0 邻居→直行默认朝向，1 邻居→路尽头（开口朝连接方向），2 对向→直行，2 相邻→转弯，3 邻居→三叉（缺口朝无连接方向），4 邻居→十字。
- 朝向只用 flip_h/flip_v 组合（2:1 等距下格空间 90° 旋转不是屏幕刚体变换，禁止 `Sprite2D.rotation = PI/2`）。五片基准朝向与几何限制（{E,S}/{W,N} 转弯不在 flip 轨道内，最近朝向兜底）见 `history/road-autotile.md`。
- 视觉：每片型独立均匀缩放（包围盒 ≈ 1 格菱形 32×16px），路尽头开口锚到连接方向的共享边中点，其余片型中心锚格中心；相邻片端点互探衔接。片型清单：直行 `item-001`、转弯 `item-004`、三叉 `item-007`、十字 `item-011`、路尽头 `item-012`。
- 正式主场景不提供玩家铺路、道路预览、道路点击落格、右键拆路或道路热键入口；HUD「道路」页签保留为后续自动化系统的占位反馈，LOOP-015 再删除页签。`RoadNetwork` API 保留给角色/系统自动铺路。
- 除系统广场和其五名工人外，正式启动布局不创建 authored 建筑、角色或道路；不再恢复旧版固定布局或固定装饰点位。

## 场景树

`World` 下依次为 `Background`、`Roads`、`Buildings`、`Decorations`、`Roles` 与 `PlacementPreview`。道路、建筑、装饰和角色互相独立，便于后续切换 main/mine/port 套件。`Camera2D` 从背景真实尺寸计算平移边界和初始缩放，`HUD` 提供建筑选择和基础放置交互。

旧版 `assets/sprites/`、`assets/spritesheets/`、`assets/animations/` 及其专用 world/gameplay/ui 原型代码已经移除，源图库目录保持不变。

## 正式入口基线（2026-07-18）

- 正式入口保持 `project.godot` 的 `res://src/main.tscn`；HUD、Economy、BuildGrid、建筑放置/升级/删除均继续由 `src/main.gd` 持有。
- `src/main.tscn` 的场景树保留 `Roads`、`Buildings`、`Decorations`、`Roles` 与 `PlacementPreview` 分层；启动时四层分别由运行时初始化，未通过场景文件预置元素。
- 当前开局覆盖此前的空白世界切片：网格逻辑范围为 `[-150, 150)` 的 300×300 格，`(0,0)` 为中央四格公共顶点；运行时在中心放置系统广场并生成五名工人，除此之外不恢复旧 authored 布局。

## 自动道路（2026-07-19）

- 道路仍由 `RoadNetwork` 占用 1×1 格并与建筑双向互斥；玩家不直接铺设或拆除道路。当前工作树的流量计数、partial overlay、成熟阈值与窗口消散边界，以 [道路系统专题](road-system.md) 为准。
- 当前实现使用 `RoadTrafficTracker.WINDOW_SECONDS=60` 和 `TARGET_TRAFFIC=10` 的滚动样本；工人自主抵达空闲格才记录流量，手动拖拽不计入。离散窗口结算与未成熟道路清理尚未实现，详见道路专题的 P0 提案。

## LOOP-012 空白世界切片（2026-07-18）

- 新增独立专题场景 `src/scenarios/main/main_scenario.tscn` 与脚本 `src/scenarios/main/main_scenario.gd`；它复用 `BuildGrid`、`RoadNetwork` 和 `WorldElementRegistry`，不调用旧 `src/main.gd` 的 `_build_authored_layout`。
- 新世界启动时不创建建筑、角色或道路。道路层只构造 `RoadNetwork` 后端对象，场景没有道路页签、道路预览、道路点击落格或道路右键拆除入口；`place_road` / `remove_road` / `has_road` / `resolve` API 保留给后续自动化系统。
- 有效区域按 `300×300` 格扣除中央 `25×25` 主基地禁放区计算，共 `89,375 m²`；按每 `400 m²` 一个自然物，目标数量为 `223`。生成使用 `15×15` 分层采样，首轮确保 tree/stone/grass 三类均出现，元素登记到 `WorldElementRegistry` 后保存到 `user://main-scenario-world.json`。
- 装饰记录使用 `kind=decoration`、`cell`、`world_position`、`asset_id` 和 `metadata.display_kind`；装饰不调用 `BuildGrid.place`，因此不占建筑格。恢复只读取保存记录，不重新随机，视觉节点按保存 cell 重建并保持底部脚点与 y-sort。
- 专题场景保留农场、工厂、店铺三类最小建造入口与菱形 `BuildGrid` 预览；建筑落格可占格，装饰生成不会破坏后续建造。

## LOOP-012 独立切片验证证据

- 确定性烟测：`Godot_v4.7.1-rc1_mono_win64.exe --headless --path C:\jhj\Develop\Project\my-demo-0712 --script res://src/scenarios/main/main_scenario_smoke.gd`；输出 `MAIN_SCENARIO_SMOKE PASS target=223 kinds={ "tree": 72, "stone": 77, "grass": 74 } stable=true buildings=0 roads=0 roles=0`。首轮与二轮加载快照 JSON 完全一致。
- 一次成功的 Godot-MCP 专题场景运行使用 `res://src/scenarios/main/main_scenario.tscn`；截图为 `1280×720`，顶部状态显示 `建筑 0 · 道路 0 · 角色 0 · 自然物 223`，画面只有底图和稀疏自然物，`Roads` 与 `Buildings` 节点为空。
- Godot-MCP 性能快照：约 `303 FPS`、`42 draw calls`、`392` 个节点、`0` 孤儿节点；debug output 无资源导入/解析错误。错误通道仅有 `tools/mcp_interaction_server.gd` 的既有变量遮蔽/枚举警告；MCP 端口 `9090` 的旧编辑器游戏端点曾造成一次陈旧截图，已停止残留游戏后重新取专题证据。
- 静态检查：新专题文件无尾随空白；整数除法提示已改为显式 `floori`。未修改 `project.godot`、`src/main.*`、旧 HUD、`src/world/road_network.gd` 或其他场景；未提交。

## LOOP-012 正式入口接入（2026-07-18）

- `src/main.gd` 的 `_ready()` 现在在创建 `RoadNetwork` 后创建 `WorldElementRegistry`，从 `user://main-scenario-world.json` 首次生成或恢复自然物；正式入口不再调用 authored 建筑/基地、固定装饰、角色或道路布局。
- 有效陆地区域为 `89,375 m²`，目标为 `223` 个自然物。生成仍使用分层采样、中央 `25×25` 禁放区和 tree/stone/grass 三类资源；装饰记录不调用 `BuildGrid.place`，不占建筑格。
- main 侧道路预览、铺路、拆路、道路热键和道路模式已移除；`RoadNetwork` 实例与 `place_road` / `remove_road` / `has_road` / `resolve` 后端 API 保留。HUD 道路页签暂保留为自动铺路占位反馈。
- 现有正式 HUD 和 Economy 建筑目录保持不变；现有建筑卡继续进入菱形网格建造预览和落格流程。`main_scenario_smoke.gd` 已改为实例化正式 `res://src/main.tscn`，不再只验证替代场景。

## LOOP-012 正式验证证据

- 确定性 smoke：`Godot_v4.7-stable_win64_console.exe --headless --path C:\jhj\Develop\Project\my-demo-0712 --script res://src/scenarios/main/main_scenario_smoke.gd`；输出 `MAIN_SCENARIO_SMOKE PASS target=223 kinds={ "tree": 72, "stone": 77, "grass": 74 } stable=true buildings=0 roads=0 roles=0`，首轮与二轮存档快照一致。
- 仅一次正式入口 Godot-MCP 运行，未指定替代 scene；启动日志为 `background=(1448, 1086) buildings=0 roads=0 decorations=223 roles=0`，运行时评估为 `buildings=0 roads=0 roles=0 decorations=223`，当前随机存档三类计数为 `tree=71 stone=71 grass=81`。截图为 `1280×720`，HUD 显示 `建筑 0 · 道路 0 · 角色 0 · 自然物 223`。
- 正式运行性能快照：`135 FPS`、`144` draw calls、`435` 个节点、`0` 孤儿节点。错误通道仅有既有 `tools/mcp_interaction_server.gd`、`src/economy/economy.gd` 和 `src/main.gd` 命名/枚举警告；没有 PNG、Texture、资源导入或主场景脚本解析错误。
- 交互抽查的点击已发送到建筑卡，但后续 MCP eval 误用了简化场景的旧控件路径，触发验证脚本 debugger 并结束运行；该条不是游戏业务错误，建筑放置链由 smoke 之外的静态保留代码覆盖，后续需用 `/root/Main/HUD/SelectionLabel` 路径补一次专门交互验收。

## 建筑网格投影对齐（2026-07-19）

- `src/world/build_grid.gd` 使用 `ISOMETRIC_HALF_HEIGHT_RATIO := 0.5773502691896257`（`tan(30°)`）；所有 cell/world 转换与网格绘制共享该比例。选择它作为全部建筑通用投影，而非仅为城镇广场像素拟合；广场基底源图地标约为左 `(42,765)`、右 `(1211,765)`、底 `(625,1120)`，观测斜率约 `0.607`。
- 源 PNG 不作修改，显示只做统一缩放。`src/main.gd` 保留从 `Texture2D.get_image().get_used_rect()` 推导可见底部 alpha 锚点的逻辑，以处理透明底部留白，并统一用于预览、新建落位、移动和恢复。
- 验证：最终运行时 MCP 网格叠加已目视复核；Godot `4.7.1 RC` headless 通过。

## 近期主场景视觉与音频收口（2026-08-01）

- **已完成/已验证：任务广场局部缩放。** 在既有 `_scale_for_width()` 结果上，仅 `TOWN_SQUARE_TEXTURE` 分支乘 `Vector2(1.0, 0.95)`；通用缩放函数及其他建筑/物件路径保持不变。
- **已完成/已验证：广场与工人排序/脚点。** 任务广场视觉精灵与工人共享 `Roles` 的 Y-sort 根；广场锚点使用占地菱形最低顶点 `footprint_anchor`，工人锚点使用双脚落地点。北侧工人自然位于广场后方，南侧工人自然位于前方，不使用固定 `z` 值覆盖排序。
- **BGM。** 正式主场景挂载 [BackgroundMusic](../../src/audio/background_music.gd)，保留四首内置曲目和默认 `-16 dB` 增益。收集曲与交接规则见下方 Mini 音乐盒音频接口。

## 交接与待办

- `static-assets` 交接：本切片只消费既有 `assets/processed/main/` RGBA 紧裁剪 PNG 和 manifest，不改原始图库；如资产库重建，必须保持 decoration item 编号与 manifest 输出稳定，或同步更新 `DECORATION_ASSETS`。
- `core-building-loop` 交接：注册表沿用 `src/world/world_element_registry.gd` 的 `version=1` JSON 字段约定；装饰明确无 footprint，不进入 BuildGrid/Economy。建筑放置仍以 BuildGrid 为几何占用权威；道路后端仍是自动化系统的唯一交接面。
- 待办：~~由 `core-building-loop` 决定建筑/经济存档与自然物存档的统一恢复顺序~~ **已完成（2026-07-27，恢复顺序见 core-building-loop 存档机制一节）**；由 LOOP-015 删除 HUD 道路页签，并将自动铺路系统接入保留的 `RoadNetwork` API。
- 风险：`user://main-scenario-world.json` 是主场景专用存档；未来若统一存档路径，需按 scenario 筛选并迁移已有 main 记录，不能直接覆盖其他场景数据。~~当前建筑与经济状态未持久化~~ **已持久化（2026-07-27）：建筑/道路以稳定 save_id 落注册表元素，经济与工位/工人状态写入 `main.system.game_state` 元数据槽，统一规范见 `docs/rule/save-persistence.md`**。
- 风险：自然物存档当前按目标数量、合法 cell、display kind 和已知 asset id 校验；资产编号变更会触发重新生成并改变旧世界视觉，`static-assets` 重建时必须同步保持编号或迁移映射。
- 验证证据占位：[ ] 用正确的正式 HUD 路径完成一次农场/工厂/店铺选择与落格截图；[ ] LOOP-015 移除道路页签后重跑一次正式入口截图。

## 在途货物恢复与建筑移动确认（2026-11-12）

- 读档先恢复经济账本，再重建空闲工人。旧恢复代码调用了不存在的 `Economy.add_resources()`，现使用 `Economy.refund()` 将在途货物归还全局库存。下次存档记录归还后的库存和工人的空货物，再次读档时不会重复入账。
- 建筑移动预览已忽略自身原占地，点击确认时的两处校验此前没有传入移动 ID。`_place_selected()` 现在为预览重算和占地确认传入同一个 `ignored_placement_id`，保持原有边界、其他建筑占地及道路覆盖规则。
- 新增 `tools/smoke_restore_move_contract.gd`，用独立存档覆盖货物精确入账、工人恢复空闲、再次读档不重复入账，以及原位确认、自身重叠微移、其他建筑冲突拒绝。主会话已用 RC1 可见窗口和隔离 APPDATA 执行，全部断言 PASS、退出 0。日志位置与退出清理限制见 [本轮验收](../change/ui-and-readiness-review-2026-11-12.md)。

## Mini 音乐盒音频接口（2026-11-12）

- 正式主场景的 `BackgroundMusic` 节点提供 `music_state_changed`（无参数）和 `get_music_state()`。UI 在节点 ready 后读取初值，并在收到信号时重新读取 `title`、从 0 开始的 `index`、`count`、`paused` 和 `0..1` 的线性 `volume`。
- `toggle_playback()` 用 `stream_paused` 暂停和继续当前进度。`next_track()` / `previous_track()` 按列表循环并保留暂停状态。`set_music_volume()` 调整单个 BGM 节点的增益。无收集曲时仍由四首内置曲目随机开播和接续，避免连续重复。
- GEMINI-MUSIC-1212-6 播放器初始化时只读 `res://assets/audio/bgm/collected/library.json`，只认同目录 64 位小写十六进制 ID 对应的 MP3。H01 供首页循环并延续至加载页。进镇首播优先清单末尾的有效收集曲，B01～B04 每槽保留最新一首，BGM 允许多首，均与内置曲轮播。坏项跳过，未导入的 MP3 按需用 `AudioStreamMP3.load_from_file` 读取。参考本机 Godot_Docs `classes/class_audiostreammp3.rst`。
- Godot 4.7.1 RC1 隔离 Dummy 下原音乐盒改动前后均通过 29 项，清单、切曲和跨页交接专项通过 66 项。未向正式曲库写入示意曲，真实听感待用户确认。
- 主会话用 Godot 4.7.1 RC1 在无 autoload 的临时项目以可见窗口和 Dummy 音频运行 `tools/smoke_music_playback.gd`。状态通知、暂停进度、切歌环绕、结束选曲和音量隔离共 8 项断言全部通过，退出码 0。引擎属性见本地 `Godot_Docs/classes/class_audiostreamplayer.rst` 的 `stream_paused` 与 `volume_linear`。
- 原回归脚本释放节点后立即退出，日志报出 14 个 ObjectDB 实例和 4 个资源仍在使用。数量与该用例创建的 10 个播放实例和 4 首 MP3 一致。RC1 的音频服务在混音时移除已停止的播放，随后在主线程清理。测试现显式停止和释放节点，按对象 ID 检查播放和音频资源都已回收，再退出。
- 主会话在同一隔离环境复跑，9 项断言全部通过，包含退出前的音频对象回收检查。退出码为 0，`retest.err.log` 为 0 字节。证据见 `%TEMP%/my-demo-music-check-b7b7f87f-61ea-4d31-b77c-263731be2a69/retest.out.log`。

## 手动存档位与小镇成长（2026-11-12）

- 活动自动档为 `user://main-scenario-world.json`。三个可覆写手动位在同目录使用 `main-scenario-world.slot-1.json` 到 `main-scenario-world.slot-3.json`。手动保存从同一帧取世界元素、经济、工位、工人及在途货物快照，保留活动注册表的脏标记。重新开始仅清理活动档。
- HUD 用 `Main.get_save_slots()` 读取三个条目，每项有 `slot`、`exists`、`valid`、`town_name`、`modified_at`（Unix 秒）。`handle_ui_action("save_slot", {"slot": n})` 和 `handle_ui_action("load_slot", {"slot": n})` 接入保存、载入和日志。脚本可直接调用 `save_game_slot(n)`、`load_game_slot(n)` 读取结果。
- 手动读档先校验世界几何、资产、账本和工人等恢复数据。通过后排空活动异步写入，发布新活动档，再切换已配置相同存档路径的主场景。旧场景停止存档计时器并跳过退出保存。注册表先将写完的 `.tmp` 重命名为 `.commit`，再归并至原路径，归并中断时优先读提交文件。场景切换时序见本地 `Godot_Docs/classes/class_scenetree.rst`。
- `main.system.game_state` 保存镇名、等级、当前经验和首建记录。旧档以默认镇名、Lv.1 和 0 EXP 载入，只把已完工的非系统建筑类型迁入首建记录。在建类型在首次完工时获得目录经验（35–150 EXP）。普通采集成功扣除资源点库存时每单位 +1 EXP。果实交付厨房或最终归入全局库存时每单位 +1 EXP，取消后返还果树不发放经验。HUD 用 `Economy.get_town_snapshot()` 和 `town_info_changed` 读取或订阅 `town_name`、`town_level`、`town_exp`、`exp_to_next`。
- Godot 4.7.1 RC1 使用隔离 APPDATA 与无 MCP autoload 的临时项目运行 `smoke_game_save_slots.gd`、`smoke_game_save.gd`、`smoke_restore_move_contract.gd` 和 `smoke_placement.gd`，均退出 0。新烟测 50 项断言覆盖手动位隔离与覆写、坏档预检、异步写入后读档、库存精确恢复、旧档成长、果实返还与入账及重新开始。旧存档和放置烟测仍可能在进程退出时报告 ObjectDB 或资源残留。

## 基础小镇正式入口（2026-11-29）

- 新默认活动档改为 `user://foundation-town.json`，新局只有既有任务广场和 10 名工人，木材、石材、木板均从零开始。原 `main-scenario-world.json` 不自动导入、不改写。三个手动位优先新路径，对应新位不存在时仍可从原路径读取；自定义 `save_path` 只访问自身路径，不查用户正式档。
- 新地图沿用 480 个资源点与现有种子机制，只生成树/石；四片近郊资源簇各保证至少一棵树和一处石材。新树点 80 木、新石点 40 石，生成时保存 `resource_capacity` 和 `resource_remaining`，旧档显式余量/容量不截断。树木不再生成旧厨房果实库存。自动采集默认关闭，零库存不自动标记；手动标记、取消和工人运输继续使用既有资源点/工人服务。
- 底部托盘按目录分类筛选基础链。基础页为 `residence(0)`，生产页为 `sawmill(13)`、`underground_mine(10)`。数字键按当前页卡片顺序选取，资源变更和完工只刷新当前页状态。下一步引导按首次完工记录注明建筑所在页签。旧 `0..12` 目录编号继续用于存档，选择与直接放置均验证经济层基础链和解锁条件，旧厨房建议、自动建造开关与旧分类入口不能绕过。
- 放置只设工地，提示“需材料，工人将领料施工”，实际扣料仍发生在工人领取施工材料时。基础模式使用可选元数据 `foundation_mode=true`；清场不发放木石，保存成功后撤销被清除资源点的任务和标记，已携走的货物继续返回广场。缺少该字段的旧档保留原清场收益与失败回滚。
- 工人元数据增加可选布尔 `marked_cargo`。新存的 `returning_marked_resource` 重载后调用 `WorkerManager.restore_marked_delivery()`，继续到广场才入账；缺少该标识的旧货物仍走原库存兼容恢复。手动槽校验允许该字段，首次完工记录 `completed_building_ids` 同快照保存。
- 主场景统一通过 `FoundationArt.building_path(index, production_id)` 查询住宅、加工厂和三种矿井。施工仍使用既有服务/进度条，但基础建筑保持静态原画，不被通用 4×2 动画覆盖。矿井详情传出 `id`、`production_options`、`selected_production_id`，切换矿种同步更新世界、详情与存档资产，并调用工人自动补员刷新，让饱和石材切至低库存铁矿时能重新到岗；编号 13 纳入槽校验、移动与恢复。
- 广场详情的“全镇木材/石材/木板”直接读取统一经济账本，库存变化刷新当前详情；加工厂沿用经济快照的每秒消耗与产出行。右上角资源面板与工人面板布局由原 HUD 保持。
- 定向自测：Godot 4.7.1 RC1、无窗口、无 MCP autoload、隔离临时 APPDATA，`foundation_boundary.gd` 共 27 项断言通过、退出 0、无脚本错误。覆盖隐藏/系统建筑入口拒绝、新资源 80/40、清场不获利且撤标、货物保存重载继续运输和不重复入账、槽校验、自定义路径隔离、切换饱和矿种后自动补员及显式旧库存不截断。证据目录为 `%TEMP%/main-foundation-1c6052e4-a771-4666-9241-f0e8e99d6162/`，脚本和日志分别为 `foundation_boundary.gd`、`boundary-logic3.log`。
- 上述逻辑验收在仓库外使用临时素材夹具。正式查询已落在 `src/world/foundation_art.gd`，编号 0 返回 `item-001.png`，编号 13 返回 `lumberjack.png`，编号 10 按配方返回 `assets/processed/mine/foundation/` 下的三种矿图，默认与旧铜矿配方均返回石矿。隔离无窗口检查通过 7 项路径断言及正式主脚本解析。实图载入、缩略图和正式窗口目视验收由统筹继续。

## 资源点按占格分级与距离梯度重构（2026-11-29）

- 资源点按占单元格尺寸重构为 `1×1`、`2×2`、`4×4` 三档。储量严格映射：木材为 `200 / 2000 / 50000`，石矿为 `200 / 2000 / 20000`，草/食物等旧类型保持兼容。视觉缩放统一复用 `_building_projection_width(footprint)`（`1×1 -> 32px`、`2×2 -> 64px`、`4×4 -> 128px`），接地点为 `grid.footprint_anchor(cell, footprint)`，静态深度采用 `_apply_static_render_depth(sprite, cell, footprint)`。详情面板补充展示 `["占地", "%d×%dm" % [footprint.x, footprint.y]]`，地面悬停高亮展开返回 `footprint` 全部占格。
- 出生点近郊首屏（切比雪夫距离 `<= 25`，位于 `(18, -6)` 与 `(-18, 6)` 附近，基地 25×25 清空区外缘）显式保底生成 1 个 `4×4` 大型木材（50000，避开树桩素材 `item-001.png`，选用 `item-002`~`item-005` 完整大树）和 1 个 `4×4` 大型石矿（20000）。
- 全图 480 个点位按距家切比雪夫距离分梯度采样：近区 `d < 50`（1x1 85% / 2x2 15%）、中区 `50 <= d < 85`（1x1 45% / 2x2 50% / 4x4 5%）、远区 `85 <= d < 115`（1x1 10% / 2x2 55% / 4x4 35%）、极远区 `d >= 115`（1x1 0% / 2x2 25% / 4x4 75%）。簇内先大后小排列，维护已占格子集合做多格防重叠检查，扩圈平滑搜索（半径 3~22），全局兜底补齐 480 个点位，保证离家越远平均尺寸与储量严格单调递增。
- 几何安全与交互：`_clear_decorations_in_footprint` 改为矩形相交判定 `Rect2i(origin, footprint).intersects(Rect2i(cell, deco_footprint))`，杜绝建筑压到多格资源点局部漏清；`_find_auto_kitchen_origin` 保护标记/选中资源点的全部占格；`ResourceNodeService` 顶层快照解析并输出 `"footprint": footprint`（默认 `Vector2i.ONE`）供调度与工人寻路使用。
- 存档向后兼容：未设顶层 `footprint` 的旧存档校验通过并默认回退 `Vector2i.ONE`，旧档已有显式 `resource_remaining` 绝对不截断、不覆盖。
- 验证事实：Godot 4.7.1 RC1 隔离无窗口无头执行验证，点位合法性与两两矩形零重叠（480 点）、出生点首屏保底（1 木 1 石 4x4）、距离梯度（平均尺寸 `1.18 -> 1.54 -> 2.65 -> 3.55`，平均储量 `517.6 -> 1711.1 -> 12775.2 -> 28480.8`）、服务快照字段、多格清场判定及旧档兼容等全部断言 PASS；种子确定性与精灵缩放（`1x1=0.154 < 2x2=0.292 < 4x4=0.595`）PASS；既有回归 `tools/smoke_hover_pick.gd` 12 项断言全部 PASS，退出码 0，零临时文件残留。

## 建筑登记签名整理（2026-12-06）

- `_register_building_element()` 使用明确类型签名。新落位省略末尾的 `save_id`，按原序号分配稳定 ID。完工和移动传入原 ID，更新同一记录的资产和元数据，并维持双向映射。存档冒烟夹具继续使用 `_register_player_building()`。
- Godot 4.7.1 RC1 在独立临时工程与 APPDATA/LOCALAPPDATA 中无窗口对照验证。`smoke_placement_rollback.gd` 的 16 项、`smoke_building_facing.gd` 的 59 项和 `smoke_game_save.gd` 的 118 项在修改前后均通过，六次退出码均为 0。朝向测试两次均主动触发 `open_temp_failed` 并通过回滚断言。基线和日志见 `%TEMP%/GD-NORM-20261206-main-scenario-002/`。

## 工人状态读取边界（2026-12-06）

- 主场景通过 `WorkerManager.export_workers_for_save()` 取得独立工人存档记录。记录沿用稳定工人 ID、广场格和实时格、姓名、头像与朝向、货物和运单，以及旧的 `fruit_cargo`、`marked_cargo` 字段。重载的在途货物仍在交付时入账一次。
- 选中详情通过 `has_worker()` 确认工人仍在登记表，`get_worker_detail()` 只在打开详情或货物变化时返回货物副本和位置读取函数。面板逐帧读取同一工人实例的逻辑格，走格不重建货格。工人移除后，尚未释放的头像仍能读取该实例的最后一格，随后释放详情绑定。
- Godot 4.7.1 RC1 使用独立临时工程、APPDATA 与 LOCALAPPDATA 无窗口前后对照。存档 118 项、手动槽 59 项、在途恢复 9 项、标记采集 31 项、基础小镇整链 239 项、扩充后的工人详情 21 项，前后均全通过且退出 0。临时序列化夹具的工人 JSON 前后一致，新增接口的两项副本隔离检查通过。只读基线与日志见 `%TEMP%/GD-NORM-20261206-main-scenario-004/`。

## 工厂详情库存字段（2026-12-06）

- 主场景一次按经济资源目录顺序选出厂内原料和待运成品，保留当前配方的零值及旧配方余货。`factory_stock` 为两行提供有序的资源 ID 与整数数量，`rows` 从相同的数据生成既有摘要。详情用 `factory_stock` 渲染图标和数值，用 `rows` 显示提示与「无需原料」。只有 `rows` 的旧快照仍按旧格式显示图标和文字。
- Godot 4.7.1 RC1 独立临时工程前后对照，七个原回归均退出 0。实物生产 452 项、矿种选择 13 项、商品界面 153 项、工人详情 21 项、存档 118 项及槽位 59 项前后均通过。详情布局由 186 项扩充至 193 项，覆盖资源图标与文字独立、零值、无原料、矿种切换余货顺序和悬浮说明。扩充后的夹具在旧代码上如预期仅因缺少结构化显示失败两项，修改后全部通过。证据见 `%TEMP%/GD-NORM-20261206-main-scenario-007/`。

## 手动槽世界预检（2026-12-06）

- 手动槽通过 `SaveSlotValidator.is_world_valid()` 只读校验建筑和道路占格、各类引用、资源点、工人、交通及账本。Main 提供现用几何与角色数量，建筑资产继续通过同一个判断入口接受旧贴图和有效矿种。自然启动与手动槽共享的装饰检查、旧厨房 4×4 兼容、槽元数据和先预检再排空异步写入、安装活动档、切换场景的顺序均按原路径执行。保存和载入的 UI 槽号均使用预检的整数范围规则。
- Godot 4.7.1 RC1 独立工程、独立 APPDATA/LOCALAPPDATA 的前后对照中，手动槽 59 项、存档 118 项、在途恢复 9 项、基础小镇 239 项、产业兼容 255 项、注册表 14 项和建筑朝向 59 项均通过、退出 0。临时边界脚本 39 项在基线、修改后和全新导入均通过、退出 0，覆盖坏档保留活动场景和文件、网格与账本边界、旧工人字段及 UI 槽号。全新导入生成脚本 UID，正式入口在三个环境都写出版本 1 的新局。
- HUD 前后均为 38 项通过、2 项失败、退出 1，失败项仍是旧自动建造开关和缺粮厨房建议。朝向脚本的写档报错来自预设的回滚故障。基线、临时脚本和日志在 `%TEMP%/GD-NORM-20261206-main-scenario-016/`。

## 主动拖路修删、独立货仓接入与建筑工作音效串联（2026-12-10）

- **建筑工作音效模块（`src/audio/building_sounds.gd`）**：新增 `BuildingSounds`（继承 `Node2D`），建立独立音频总线 `&"Buildings"`，内置 4 声道 `AudioStreamPlayer2D` 空间环境音池（相机监听范围 760px，超距不占声道）与 1 个专用 `AudioStreamPlayer` 选中试听播放器（切选或重试自动先 `stop_preview()` 防叠加）。按 `Economy.BUILDING_CATALOG` 下标 `0..17` 加载全部 18 个 `res://assets/audio/sfx/buildings/<id>.wav` 音频并维护中文音效名称表。
- **主场景音效与试听串联（`src/main.gd`）**：`_setup_building_sounds()` 挂载 `BuildingSounds` 节点；`_update_building_ambient_sounds()` 每 1.8~2.5 秒温和轮询视野内 1~2 座运行中的建成建筑播放空间环境音（生产建筑检查 `is_operational`，非生产建成未暂停建筑轻柔播报）。左键选中建筑时自动试听其专属工作音，点空地或切换至非建筑清空 `_selected_placed_id` 时自动 `stop_preview()`；`_building_inspection_snapshot()` 为全部在建与建成建筑写入 `"work_sound_label"`；`handle_ui_action()` 响应 `"preview_sound"` 动作重播试听音。
- **主动道路左右键拖拽修建与删除（`src/main.gd`）**：浏览模式下（非建造预览、非拖工人/建筑、非移动建筑、指针不在 UI 上）在已有道路格按下左键记录起点，位移未超 `DRAG_MOVE_THRESHOLD_PIXELS` 松开保持原短按反馈，超阈值后锁定相机并实时调用 `RoadNetwork.find_build_route()` 与 `show_route_preview(..., "build", valid)` 预览，松开后 `build_route()` 免费铺设、逐格 `_register_world_element` 落盘、播放落成音效并调用 `_worker_manager.refresh_assignments()`，拖路中右键/Q/Esc 即时取消。右键在非资源点/非建筑的已有道路格按下并拖动时，实时调用 `find_delete_route()` 与 `show_route_preview(..., "delete", true)` 红显，松开后保持红显并弹出 `RoadRemovalDialog`（标题「删除道路」，确认按钮「确认删除」，默认聚焦取消）；确认后 `remove_route()`、`_unregister_roads()`、清理 `_road_traffic_tracker` 流量与叠加层并刷新工人寻路，取消或 Esc 清预览。
- **独立货仓开放与仓满停产预警（`src/main.gd`）**：修复 `_building_asset_path()` 对 `FOUNDATION_BUILDING_INDICES` 中无专属四向原画的索引 5（`warehouse`）返回空串导致 `_setup_build_palette()` 提前退出及 `_building_definitions` 越界的问题，空串时回退 `BUILDING_ASSET_PATHS[definition_index]`；同步调整 `_view_flip()`（无四向图建筑走正面镜像）与 `_build_category_for_function_key()` 补齐 `KEY_F3 -> "存储"`。连接 `_economy.warehouse_storage_blocked` 信号至 `_on_warehouse_storage_blocked()`，写入日志并通过提示栏红闪醒目预警。注：`src/ui/hud_controller.gd` 的 `BUILD_TABS` 尚未加入 `"存储": "storage"` 按钮（属 `ui-design` 专题范围，待按需补齐）。
- **无头自测证据**：Godot `4.7.1-rc1` 在隔离临时 `APPDATA`/`LOCALAPPDATA` + `--audio-driver Dummy` 下执行：
  1. `--script res://src/audio/building_sounds.gd --check-only` 退出码 0；
  2. `--script res://src/main.gd --check-only` 退出码 0；
  3. `--quit` 完整加载 `src/main.tscn` 退出码 0（`buildings=1 roads=0 decorations=480 roles=11`，无 SCRIPT ERROR）；
  4. 临时集成脚本验证 18 种音频全量非空、目录 ID 与中文名对齐、`RoadRemovalDialog` 配置、索引 5 资产与存储页签/放置、左键 5 格拖路修建与右键 4 格拖路删除确认及注册表同步、`work_sound_label` / `preview_sound` / 空间环境音与 `warehouse_storage_blocked` 预警，96 项断言全部通过（`passed=96 failed=0`，退出码 0），临时脚本测完即删。

## 建造选址右上角资源消耗高亮串联（2026-12-10）

- **单点同步接口（`src/main.gd`）**：新增 `_sync_build_cost_highlight(cost: Dictionary)`，经 `is_instance_valid(hud) and hud.has_method("set_build_cost_highlight")` 转发至 `HUDController.set_build_cost_highlight(cost)`，保持与并行开发的 `ui-design` 专题契约兼容。
- **全生命周期覆盖**：
  1. `_select_building(index)` 成功进入建造选址（含建筑卡点击、数字键、吸管 `Q` 与页签切换）后下发 `_building_definitions[index].get("cost", {})`，切换建筑自动覆盖为新成本；
  2. `_exit_build_mode()`（含放置成功、右键/Q/Esc 取消、切页签及 `_cancel_moving_building()` 收尾）统一传 `{}` 清空高亮；
  3. `_begin_selected_building_move()` 进入已有建筑移动态时主动传 `{}` 清空高亮，确保零消耗搬迁不残留新建高亮。
- **无头自测证据**：Godot `4.7.1-rc1` 隔离 `APPDATA`/`LOCALAPPDATA` + `--audio-driver Dummy` 下执行：`--script res://src/main.gd --check-only` 退出码 0、`--quit` 启动 `res://src/main.tscn` 退出码 0（无脚本错误）；临时桩脚本验证选址进入、切换、退出、由选址直切移动与取消移动全流程下发序列，9 项断言全部通过（`passed=9 failed=0`，退出码 0），临时脚本已删除。

## 本厂独立货仓停产提示与引导口径同步（2026-12-10）

- **停产预警口径对齐（`src/main.gd`）**：生产厂房/工坊产物直接存入本建筑自带独立货仓（20×level）并由工人自动搬空；`_on_warehouse_storage_blocked()` 提示文案由“请建造或扩建独立仓库”同步修正为 `"【%s】%s，请等待工人搬空货仓或升级建筑扩容"`。
- **基础生产引导纠偏（`src/main.gd`）**：`_foundation_next_step()` 跳过 `EconomyClass.WAREHOUSE_INDEX`（索引 5 仓库仍保留在「存储」页签与 `F3` 入口按需建造），移除强引导先造大仓库的误导分支，避免阻塞基础生产链。
- **验证状态**：本次两处文本/分支改动已完成；隔离 `APPDATA` 无头执行 `main.gd --check-only` 与 `--quit` 时，因同期白名单外文件 `res://src/world/worker_manager.gd:1869` 存在 `Parse Error: Expected indented block after "while" block.` 导致 `main.gd:18` preload 失败，需待 `worker_manager.gd` 修复后复跑无头校验。

## 首页入口、音乐与新镇名称（2026-12-12 · MAIN-1212）

- 默认入口为 `src/ui/title_screen.tscn`，经加载页进入 `src/main.tscn`。仍可单独运行主场景。首页新建和手动读档由加载页先用临时路径启动、验证并发布。Main 仅在注册表确认无档时把 `pending_town_name` 给 Economy，沿用其名称规范化和首次完整快照。继续、已有档、重新开始及游戏内读档都不继承待用名称。
- 首页、加载页以及主场景重启和读槽切换前调用 `BackgroundMusic.capture_handoff()`，只保存曲目路径、位置、节点增益和暂停标志并停止旧播放器。新节点在选首曲前一次性消费，切场失败时原节点也可消费。同曲按路径续播，进镇换掉首页专曲时从头播放并保留音量和暂停。音乐独立于世界暂停，Master 总音量由设置模块管理。
- Godot 4.7.1 RC1 隔离无窗口自测通过首页加载 61 项、音乐 29 项、存档 140 项、手动槽 59 项。另验旧槽识别、损坏槽拒绝、新建保留手动档、播放与暂停两次切场、静音重启和读档。新 HUD 按钮信号实测设置及读档确认期间暂停，重启与读档后恢复，Main 不改写全局暂停。首页烟测退出曾提示 1 个 RefCounted 残留，扩展连续切场探针也有 ObjectDB 警告，未定位来源。

## 启动与音效事件（2026-12-12 · AUDIO-2）

- `启动游戏.bat` 使用 Godot 4.7.1 RC1 Mono 游戏程序，按引擎参数中的完整 `--path` 判断同项目实例，跳过编辑器、脚本、导入和无头任务。发现已有游戏时只提示并退出，不终止进程。
- [音效来源与运行时路径](../../assets/audio/sfx/town-foley.md)记录 10 个试听包文件。选中建筑、两个低语和物料提货复用资产库槽位。旧文件与 Git `0c64351` 逐项一致。首页在创建音乐节点时挂载页面级 `UiSoundEffects`，主场景使用原节点。按钮只听 `button_down`，弹窗按可见性、设置外层按遮罩、抽屉按真实展开状态切换。UI 在暂停中可播放，音乐盒增益只影响音乐，全部声音受 Master 总线控制。
- 本次覆盖此前「选中建筑自动试听」的约定。点击建筑或角色各有短音，完整工作音只在点击「试听」时播放，试听优先于环境声。环境声每 7–12 秒轮询一座可见运行建筑。闲聊跟随气泡，木石实采入包时才发出 `resource_gathered`，沿用广场实提信号和负重增益。多人同批采集、提货依实际播放进度分别限频，不改采集量、货运和入账逻辑。
- 隔离无头验证通过界面及实体音效 26 项、实采节奏 12 项、首页 69 项、音乐 29 项、工人 173 项、世界存档 140 项和手动槽 59 项。启动脚本只用模拟进程与替代启动命令验证。原道路烟测仍断言选中即试听，临时副本改成按需试听并等待混音器释放后 77 项通过。设置烟测 61 项失败日志在替换音效前后相同，广场和逐件物流烟测原有字典键错误也可在基线复现。正式导入、真实听感及前台验收由统筹处理。

## 背景音乐合集（筹划中）

2026-12-12 · BGM-ALBUM-1212 · 本专题讨论入口。暂名《一盏炉火》。用户已选 **B，四首共用标志性的前四音，后半句各自发展**。下方音型为待试听草案，配器和速度仍在讨论。未生成音频或调整播放列表、音量。

### 现有四首能保留什么

按 [BackgroundMusic 的 PLAYLIST](../../src/audio/background_music.gd) 顺序列出。点曲名可对照本地原曲。表中为文件本身的综合响度、响度范围（LRA）和起音周期估计，未叠加游戏增益。

| 现曲 | 时长 | LUFS / LRA（LU） | 脉冲候选与可借鉴之处 |
| --- | --- | --- | --- |
| [Early Light at the Forge](../../assets/audio/bgm/early-light-at-the-forge.mp3) | 2分57秒 | −12.4 / 12.0 | 约 80 BPM，低频占比最高，强弱跨度最大。可对听 1分54秒和 2分34秒各八秒，炉火起落适合留给段落变化。 |
| [Morning in the Green](../../assets/audio/bgm/morning-in-the-green.mp3) | 2分55秒 | −11.6 / 7.6 | 四个等长段落均在约 80 BPM 处有强周期。适合作为小镇日常的步速参考。 |
| [Morning at the Workbench](../../assets/audio/bgm/morning-at-the-workbench.mp3) | 2分39秒 | −11.9 / 4.0 | 约 60 和 90 BPM 都突出，分组有歧义。起伏较小，适合借鉴工坊持续工作的稳定感。 |
| [Slow Work by the Window](../../assets/audio/bgm/slow-work-by-the-window.mp3) | 2分42秒 | −11.8 / 3.6 | 约 80 BPM，频谱重心最低、强弱最平，适合做安静版的音色参考。 |

- 本机 art-reference 用音乐、配乐、音频、BGM、FFmpeg 等词检索，未见专门条目。用本机 imageio-ffmpeg 的 FFmpeg 7.1 解码及 EBU R128 测量，NumPy / SciPy 对 22.05 kHz 单声道做频谱和起音强度自相关。三首已共享近似脉冲，四首响度相差仅 0.8 LU。建议先统一旋律轮廓。周期有倍速和拍组歧义，分析不能确定实际拍号、主奏乐器或旋律关系，未做扬声器听审。
- 四个 MP3 可追溯至项目提交 `93b16ae`。仅 Workbench 带专辑 `Notes from the Hillside` 和流派 `Chamber Folk` 标签。仓内和相邻资产库未查到四曲作者、来源页或改编授权凭据，音效的 CC0 记录只覆盖对应音效。保留现曲，先独立写主题。如选旧旋律再核对原始来源与授权范围。分析全程本地完成。

### 先试一条能哼出来的旋律

以 D 为 1，四四拍两小节，试写 **1 5 6 5 ｜ 3 2 1**（D4 A4 B4 A4 ｜ F♯4 E4 D4）。时值按四分音符计为 **1、半、半、2 ｜ 1、1、2**。开头从低音跳到五度，再往上探一级，落回五度停一停，尾句逐级走回家。四首保留前四音的次序和中间两音较短的节奏，后半句可以交给另一件乐器回答。

| 暂定曲名与场景联想 | 速度与节奏 | 配器和变奏 |
| --- | --- | --- |
| 《广场初灯》· 首页与小镇日常 | 四四拍，四分音符 80 BPM | 鲁特琴轻拨，木笛完整唱两小节，中提琴拖住 D、A。作为听辨基准。 |
| 《林间小径》· 林地与采集 | 六八拍，附点四分音符 72 BPM | 竖琴分解和弦与柔和木笛轮答。前四音用 2、1、1、2 个八分音符，后句跨小节舒展。 |
| 《锯台午后》· 加工与建造 | 四四拍，四分音符 96 BPM | 曼陀林在弱拍补短音，拨弦中提琴先给出前四音，大提琴答后三音。避开真实锯木、敲击和提示音。 |
| 《炉火未眠》· 矿井与晚归 | 四四拍，四分音符 68 BPM，每两拍落一次低音 | 大提琴低八度起句，低音单簧管回答。少量毡槌金属余音放在句尾，最后一次回归明亮的原句。 |

### 循环、接续与下一次试听

- 场景名只描述气氛。现行首曲随机、结束随机避重、跨页续播，音乐盒可手动切歌。四首均须能独立开场、任意相接，不绑定进矿或采集事件。
- 每首约两至三分钟。前 8 小节交代一次主题，中段只偶尔露出前四音，末段回来一次，避免整首反复哼同一句。共用相近的房间残响和 D、A 空五度，最后两小节撤去节拍，留自然收尾。另留可整小节回接的中段和混响尾音供未来循环测试。现播放器关闭单曲循环，先听完整曲随机衔接。
- 待确认后先用同一件乐器给出两小节，再试《广场初灯》和《炉火未眠》各约 30 秒，先验证最大音色反差下能否认出同一句。盲听后能哼回开头、又能分清两版气氛，再扩到林地和工坊。拉齐样稿听感后复核双向换曲、连续三轮循环、十分钟游戏内与闲聊和采集声同听，检查是否突兀、疲劳或遮住提示。
- 下一步讨论《广场初灯》的主题主奏用木笛还是鲁特琴拨弦，之后再定矿井版偏暖意还是更深的神秘感。

## 小镇暂停与模拟倍速（2026-12-12 · TIME-1212）

- Main 创建本场景独有的 [模拟时钟](../../src/world/simulation_speed.gd) 和 [速度条](../../src/ui/simulation_speed_bar.gd)。默认 1× 沿用工人和经济原生更新，2×、3× 由同一时钟分步推进经济秒拍与工人移动、采集、施工和运输。经济计时器保留当前秒的剩余时间，存档格式不变。全局 `Engine.time_scale` 和音频速率均不改动，相机、界面、音效及音乐继续使用正常时间。
- 暂停冻结工人、生产及建筑层，仍能操作 HUD、相机和音乐盒。点击「继续」恢复上次速度，也可直接选任一倍速。设置及其子窗口继续由原遮罩暂停场景树，关闭后保留当前档位。成功读档或重新开始时新镇场景从 1× 运行，速度不写入存档。
- 经验条下沿到详情抽屉约 43 像素，速度条改停靠在经验条右侧，复用公会木色与金色选中态，未新增快捷键。1980×1080 实测左上角约 (444, 118)，尺寸 268×48。参考本机 Godot_Docs 的 `classes/class_engine.rst`、`classes/class_timer.rst`、`classes/class_node.rst`、`classes/class_control.rst`。
- [倍速烟测](../../tools/smoke_simulation_speed.gd) 在 Godot 4.7.1 RC1 两个独立工程、隔离用户目录、无头 Dummy 下分别限制 90 和 30 FPS，均通过 92 项。覆盖五种视口、鼠标点击、空格不改速、工人及生产计时、嵌套设置、存档确认、读档剩余秒和重启。存档位 59 项、音乐 29 项及 HUD 布局回归通过，退出码均为 0。前台视觉和扬声器听感由统筹复核。

## 世界输入与回城（2026-12-12 · INPUT-1212）

- [主场景](../../src/main.gd) 先判角色、建筑、资源和道路。实体路与脚印路都能起拖修路。浏览时仅在按下前没有选择且起点为空地时授权相机平移，有选择时首次点空仅清除选择。切换工具、取消操作和打开全图会中断手势。浏览 H 按当前广场对角格中心的中点定位，建造 H 仍翻转，输入框、F10 编辑和独占弹窗优先。
- 全图由 HUD 的 `town_map_visibility_changed` 通知 Main 清除拖动、预览和悬停，锁定相机输入，保留地图主动定位。HUD 隐藏时速度条随之隐藏，倍率不变。缩放、拖动、Esc 和关闭由地图处理，返回后恢复世界输入。参考本机 Godot_Docs 的 `tutorials/inputs/inputevent.rst`、`classes/class_viewport.rst`、`classes/class_node.rst`。
- Godot 4.7.1 RC1 隔离工程与独立用户目录下执行 [世界输入烟测](../../tools/smoke_world_input.gd)，同版依赖配旧 Main 有 9 项失败（退出 1），接线后 33 项通过（退出 0），含广场异地定位。道路 39、相机 20、倍速 92 项及地图、建造预览、采集限员回归通过。限员和树后遮挡维持工人侧处理。未操作前台或玩家存档。
- 另行复核时，建筑朝向烟测在变更前后均于 `smoke_building_facing.gd:150` 读取空站位失败。建筑交互断言通过，但同版地图搭配新旧入口均在 `town_map_art.gd` 的 `_paint` 报已释放实例，需地图专题排查。河道仅核对持久化、进场与手动槽预检入口，未改版本规则。

## 河道版本与旧镇恢复（2026-12-12 · RIVER-SAVE-1212）

- [主场景](../../src/main.gd) 在恢复地物前和手动槽安装前共用 [TownRiver.resolve_layout](../../src/world/town_river.gd)。首页探测与继续游戏沿用同一个只读预检。保存时保留 `west_river` 并写 `west_river_version`，0 表示无河，1 表示单河，2 表示新镇双泉。旧档未开启河道则保持无河，仅有开启标志时依据建筑、道路和自然物完整占地选择兼容河形。已有版本必须与占地相容。两版均冲突或版本无效时拒绝安装，直接进入 Main 也阻止退出保存覆盖冲突档。
- 在隔离工程复放 `town-goods-ui-1459009.json` 副本。变更前按双泉铺水，农场 41 的 25 格全被覆盖，恢复失败（退出 1）。变更后恢复 794 格单河，农场仍在 (-44, 6)，压水 0 格。原档与自动保存、手动槽 1 的 7 座建筑和 480 个自然物逐项等值，16 类库存一致。含旧路的无版本手动档可加载，两版都压水的档位在安装前被拒绝，当前场景与文件保持原状（退出 0）。
- Godot 4.7.1 RC1 无头 Dummy 验证通过。临时河道版本及拒绝覆盖检查 55 项，[河道](../../tools/smoke_town_river.gd) 20 项，[手动槽](../../tools/smoke_game_save_slots.gd) 59 项，[存档](../../tools/smoke_game_save.gd) 127 项，[首页](../../tools/smoke_title_loading.gd) 130 项，自动化 31 项、世界输入 33 项均退出 0。故意直接加载错误河道的用例会记录预期错误。首页烟测前后均有 1 个 ObjectDB 实例退出警告。参考本机 Godot_Docs 的 `classes/class_json.rst` 与 `classes/class_node.rst`。未操作前台或真实玩家档。

## 广场货位及旗帜试作（civic-sprites，未接线）

- 按用户先看布局的要求保留现有主场景、建筑图及清单。独立 [广场展示组件](../../src/world/task_plaza_display.gd) 作为广场 Sprite2D 的子节点使用。构造参数依次为经济实例、货位图集、木材/石材/木箱的三个裁切原点、旗帜图集和旗帜裁切原点。坐标统一相对底图左上角，使用未缩放像素。正式裁切原点和美术仍待确认。
- 取 `Economy.get_snapshot()` 初始化，仅响应 `resources_changed`，与广场可领库存一致。木材、石材单列，其余非金币合计到木箱。0 隐藏，1、100、400、1000 对应四档，只在跨档时更新。货位图集 4 列 3 行，每格 192×160。旗帜 8 列 1 行，每格 128×112，8 FPS 循环。没有新增库存、派工、存档字段或正式素材引用。
- [隔离测试](../../tools/smoke_task_plaza_display.gd) 使用真实经济模块和占位纹理，覆盖档位边界、提货与送达、排除金币和未入库实物、缩放下裁切位置、旗帜步进与组件释放。Godot 4.7.1 RC1 无头 Dummy 通过 37 项，退出 0。参考本机 Godot_Docs 的 `classes/class_sprite2d.rst`、`classes/class_array.rst` 和 `classes/class_placeholdertexture2d.rst`。正式素材叠放、住宅烟口及前台效果待布局确定后验收。
- 后续接线需留意住宅四向静帧与生产建筑工作图集分开处理。现有 `BuildingActivity` 会为 `FoundationArt.MODELS` 的每一项加载工作图，住宅旧烟口按原图标定。建造栏和地图图例分别复用清单键 `ui.build-tray.building.0.standard`、`ui.build-tray.building.0.compact` 两档缩略图，尺寸 120×108 和 64×58，目录为 `assets/ui/processed/build-tray/`。

## 15×15 广场通行试作（civic-sprites，未接线）

- [布局组件](../../src/world/task_plaza_layout.gd) 只收录试作广场局部格 0 至 14。大厅、柜台、告示旗杆及三处货位固定阻挡 91 格，即使货物售空也不开放。其余 134 格铺地按道路代价 1 寻路，外围空地代价 8。`isPaved(cell - origin)` 查询铺地，`setNavigation(navigation, origin, occupied)` 只对传入的工人导航网格成对登记和撤销，避免重复累计道路行列计数。整个 15×15 仍是一个不可叠建的建筑，不创建实体道路。
- [隔离测试](../../tools/smoke_task_plaza_layout.gd) 使用项目 WorkerNavigationGrid 做四邻寻路。限定在广场内时 134 格全部连通，柜台与木箱之间、告示与木材之间均有直通道。扩大一格后四条边各 15 个向外步均双向可达，共 60 条跨界连接，角格有两个方向。BuildGrid 与 RoadNetwork 实测所有格均不可盖房、铺路、起拖延伸或拆路。Godot 4.7.1 RC1 无头 Dummy 两次各 1010 项通过，广场货位、道路延伸、工人速度及道路步态回归均退出 0。参考本机 Godot_Docs 的 `classes/class_astargrid2d.rst` 与 `classes/class_rect2i.rst`。
- 正式广场保持原 10×10 和原存档。后续如接入，需同步导航初建和增量占地、工人逐格可行检查与道路速度，复核出生、交付及旧镇周边占地。局部中心 (7, 7) 在大厅内，不能直接作为工人目标。修路预览也复用工人寻路，须避免把穿过广场的路线当成可铺路路线。试作没有改变这些正式行为。

## 水利施工与存读档（HYDRO-LIFE-1212）

- [主场景](../../src/main.gd) 通过 `select_waterwork(kind)` 和 `waterwork_status()` 对接 HUD。[水利控制器](../../src/world/waterworks_controller.gd) 复用水网规划、工人寻路和公会确认框，按整条路线一次扣料，工人到可达干岸累计施工 4 工秒。完工桥通行，完工水车由经济秒拍每座入库 1 水。右键轮面或渠格可具名删除整座水车与引水渠，桥面占用在弹窗前和确认时各查一次，删除不退料且保留交叉道路。
- `main.system.game_state.waterworks` 仅保存 `next_id` 和 `records`，编号从 1000000000 递增，保留有序桥面、渠线和进度。旧档缺省为空。[预检](../../src/world/save_slot_validator.gd) 在河型解析后复用其只读河床掩码，逐条试装。读档重派在建工单、重算通水数，不再扣料或补发。放置、完工、拆除即时提交，失败恢复库存流水、工地或设施。
- 水利页数字 1～3 按卡片顺序选择水车、木桥、石桥，4～9 不透传。右键优先用当前帧透明遮罩与绘制层级拾取轮面，再查占格。删除确认框最小 400×168，具名确认与材料提示分两行，默认焦点为取消。仅指定 `popup_centered` 入参仍会收缩，需设置 `Window.min_size`。
- Godot 4.7.1 RC1 隔离无头 Dummy 通过[主城专项](../../tools/smoke_waterworks_world.gd) 89 项与[联调](../../tools/smoke_waterworks_integration.gd) 224 项，含键盘分派、轮面第 0/7/15 帧、透明角、桥面及渠尾、真实写盘失败、坏档拒载、无河和单河旧档、双泉、过桥施工及 94 格远岸渠。农场按工人实际在岗且未满仓时取样，仍为一级每拍 2 作物、不耗水。前台视觉由统筹复核。参考本机 Godot_Docs 的 `tutorials/inputs/inputevent.rst`、`classes/class_sprite2d.rst`、`classes/class_window.rst`、`classes/class_confirmationdialog.rst` 与 `classes/class_json.rst`。

## 2026-12-12 存档目录与历史

- [目录](../../src/world/save_catalog.gd)只读 v1 文件首行的系统摘要，旧档分块定位镇名，缺创建时间显示未知。固定 5 格，新槽按格优先于旧槽，覆盖保留创建时间。以 `.commit` 为准，载入仍走完整世界预检。每 300 秒[注册表](../../src/world/world_element_registry.gd)另发一次后台历史，与事件热档和脏标记独立。仅成功后轮换本热档归属的历史，最新 10 份、约 64 MiB，至少 1 份。
- 隔离无头复测 3 个 4.39 MB 档的六次查询从 386～502 ms 降至 1.2～2.6 ms。存档 127 项、手动槽 68 项、标题 208 项、历史专项 30 项通过，7 MiB 测例保留 9 份。标题退出有 ObjectDB 警告，前台另验。本机 Godot_Docs 参考 `classes/class_fileaccess.rst`、`classes/class_diraccess.rst`、`classes/class_workerthreadpool.rst`。

## 2026-12-12 自动采集与资源定位

- `auto_gather_enabled` 随小镇保存，新镇和缺值开启。关闭重置[自动选点](../../src/world/auto_gather_coordinator.gd)版本并批量撤自动标记，保留手动标记，已采货物沿用返程入库。重新开启立即重选。
- 隔离无头 480 点七图底座、命中、阻挡与开关在途专项 1461 项，自动化 35 项、标记 32 项、遮挡 64 项通过。参考本机 Godot_Docs `classes/class_sprite2d.rst`，透明边界复用项目缓存，未改原图。
- TREE-FEEDBACK-1212-6 沿用七张原图，按 [ResourceArt](../../src/world/resource_art.gd) 地皮宽度等比对格。世界地皮中心存 `ground_center`，工具接触用 `tree_root`。红标按点击复位后的高度定位。拾取索引覆盖外伸树冠和回弹余量，透明区只回退到占地。
- TREE-IMPACT-1213-6 · `tree_chop_impact` 只在真实落斧时让[目标树冠](../../src/world/resource_tree_motion.gd)横向轻震，最大偏移为图宽的 1.6%，0.12 模拟秒内单向回正。落斧当帧保留峰值，多人不叠幅。树根和地皮固定，[柔光](../../src/world/resource_tree_motion.gdshader)、拾取和遮挡共用位移。参考 Godot_Docs `classes/class_engine.rst`、`tutorials/shaders/shader_reference/canvas_item_shader.rst`。

## 2026-12-12 建造卡、住宅投影与旧档资源通行

- 卡下仅建筑名，`disabled` 与悬停的 `lock_reason` 来自解锁校验。材料不足仍能设工地。四向住宅沿用 item-001 系列及原存档 ID，320×320 图按底座 (160, 202.16) 与投影宽 284 对齐预览、施工、完工及移动。住宅没有工作图集，仅在 [FoundationArt.is_model](../../src/world/foundation_art.gd) 共用投影，勿加入驱动工作图集的 MODELS。
- 新镇生成后同步活资源。读档先保留原道路，再同步资源，随后恢复工地入口、工人和物流。仅四邻无路的资源内圈工人沿相连资源按上右下左广搜，选最近可走且连通广场的边格。能自行走出者原位恢复。保留永久归宿、工位门和运单。旧路采空或清场后恢复通行，扩路按独立等成本路线预览。
- 隔离专项 59 项含四向投影、卡片、4×4 困人、旧路、携货及二次读档。真实 1 木背包只入账一次。资源碰撞 31 项、工位 20 项、饱和与撤离 59 项、水利 89 和 224 项、历史 50 项、档位 69 项通过。旧朝向烟测仍断言旧烟口，隔离副本按新背面图 (174.6, 78.5) 检验 69 项通过。参考本机 Godot_Docs `classes/class_sprite2d.rst`。

## 2026-12-12 分件施工首批接入（BUILD-IMPL-1212-06）

- [主场景](../../src/main.gd)只在放置与恢复时传入建筑编号。[施工精灵](../../src/world/animated_building_sprite.gd)按签收物料和实际工时选帧，[工时表](../../src/world/construction_stages.gd)中住宅 24 工秒、加工厂 36 工秒。原档仍存成品路径、已投材料和连续进度。存读、搬迁和切朝向不触发竣工。旧档在建 100% 需首次正工时才结算。
- [施工显示](../../src/world/construction_view.gd)按每个方向的成品图确定缩放和偏移。同向按需共享图集。加工厂四向均为 320×272，底部透明 6 像素，原缩放 0.525。微调通用动画不改变试点投影。落尘仅挂在实际竣工的成品下，随建筑层暂停，结束释放。沿用原有音效、耗料、经验和解锁入口。
- Godot 4.7.1 RC1 隔离无头正式图集检查 616 项，八套末帧均与成品逐像素一致。收料、搬迁、落尘及一次结算 212 项，跨版本恢复 14 项，工时 136、交互 69、朝向 69、存档 135、槽位 69、水利工人 36 项通过。连续建镇 550 模拟秒通过。五处同向工地 300 次手动推进中位耗时 754→643 微秒、P95 1170→1131 微秒，未新增图像回读，仅为逻辑计时。视觉与听感由 09 前台复验。参考本机 Godot_Docs 的 `classes/class_sprite2d.rst`、`classes/class_resourceloader.rst`、`classes/class_cpuparticles2d.rst`。
- 施工详情的刷新判断、状态文字与悬浮条共用 ConstructionStages.display_percent，仅吸收显示尾差，不改工时或存档。住宅 23.616 + 0.144 工秒、加工厂 35.424 + 0.216 工秒，当帧、次帧及读档后均显示 99%，未完工不提前显示 100%。同版工时表隔离对照 83 项从 4 项失败至全通过，另通过工时 145、施工 212、建筑交互 69 项。

## 2026-12-13 首页与加载视频（SCENE-1213-6）

- [首页轮播](../../src/ui/title_gallery.gd)按开场图和 town-01～10 的静帧名匹配 `assets/video/gallery/title.ogv`（V03）与 `town-XX.ogv`（08 为 V02，其余为同号 G 槽）。SCENE-1213-FILM 每段静音播一次，末帧保留至下一幅淡入，整组循环。缺片仍用原 12 秒静帧缓推。新建、载入、设置同步暂停。[暖调与边缘柔焦](../../src/ui/shaders/title_film.gdshader)仅挂首页视频，颗粒固定在屏幕像素。静态解析通过，片尾与听感待用户确认。参考 Godot_Docs `classes/class_videostreamplayer.rst`、`tutorials/shaders/shader_reference/canvas_item_shader.rst`。
- [加载页](../../src/ui/loading_screen.gd)按可用片源随机选择 loading-miner（V01）和 loading-carpenter（V04），与首页共用原生 OGV 读取。新文件可直接用 `VideoStreamTheora.file`，无需导入缓存。参考本机 Godot_Docs `tutorials/io/runtime_file_loading_and_saving.rst`、`tutorials/animation/playing_videos.rst`。首页入口隔离静态解析通过，画面待用户确认。

## 2026-12-13 固定岗位、升级与产出（ROSTER / LEVEL / YIELD-1213-6）

- [主场景](../../src/main.gd)从列表按工号接手拖拽，与地面共用提起、跟随和落点。GUI 分发前处理松键，失焦、界面遮挡、取消或满员退回。双击只开关兼职招募，旧建筑元素的 is_paused 沿用为停招标记。详情和列表读取真实占位，固定人员取料仍占岗。
- 登记、搬迁、恢复及升级按实际等级给工位容量，保留经济开工门槛。工位按建筑稳定 ID 存 fixed_workers，先恢复指派再恢复工人和运单。[预检](../../src/world/save_slot_validator.gd)兼容旧档缺项，拒绝无效工号、重复、非生产或在建指派和超员。直接启动遇坏引用也禁止重建覆盖。
- 市场详情传 last_sale。升级目标和未送达量按订单及工地实收展示，最后一车交齐才增岗。[产出飘字](../../src/world/production_popup.gd)按单栋实际入账事件绘制，复用现有图标、字体和可见顶边，随建筑暂停及释放。参考 Godot_Docs 的 classes/class_node.rst、classes/class_canvasitem.rst、classes/class_font.rst。隔离静态解析通过，交互和视觉由用户确认。

## 2026-12-13 发行包素材枚举（RELEASE-010-06）

- [主场景](../../src/main.gd)和[独立场景](../../src/scenarios/main/main_scenario.gd)用 ResourceLoader.list_directory 取得 PCK 内原始资源名，排序后跳过子目录及非 PNG 文件。主场景仍排除 -working.png。原先 DirAccess 枚举得到 .png.import，导致整类素材被过滤。参考 Godot_Docs 的 classes/class_resourceloader.rst。
