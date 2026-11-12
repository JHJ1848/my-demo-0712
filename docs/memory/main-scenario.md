# 主场景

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
- **已完成/已验证：BGM。** 正式主场景挂载 `BackgroundMusic`，按 `PLAYLIST` 随机轮播音频曲目（`early-light-at-the-forge.mp3`、`morning-in-the-green.mp3`、`morning-at-the-workbench.mp3`、`slow-work-by-the-window.mp3`）；启动自动播放并在单曲结束后随机切换下一首，默认 `volume_db = -16.0`。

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
- `toggle_playback()` 用 `stream_paused` 暂停和继续当前进度。`next_track()` / `previous_track()` 按列表循环并保留暂停状态。`set_music_volume()` 调整单个 BGM 节点的增益。四首曲目随机开播，单曲结束随机接续且不连续重复，场景默认 `-16 dB`。
- 主会话用 Godot 4.7.1 RC1 在无 autoload 的临时项目以可见窗口和 Dummy 音频运行 `tools/smoke_music_playback.gd`。状态通知、暂停进度、切歌环绕、结束选曲和音量隔离共 8 项断言全部通过，退出码 0。引擎属性见本地 `Godot_Docs/classes/class_audiostreamplayer.rst` 的 `stream_paused` 与 `volume_linear`。
- 原回归脚本释放节点后立即退出，日志报出 14 个 ObjectDB 实例和 4 个资源仍在使用。数量与该用例创建的 10 个播放实例和 4 首 MP3 一致。RC1 的音频服务在混音时移除已停止的播放，随后在主线程清理。测试现显式停止和释放节点，按对象 ID 检查播放和音频资源都已回收，再退出。
- 主会话在同一隔离环境复跑，9 项断言全部通过，包含退出前的音频对象回收检查。退出码为 0，`retest.err.log` 为 0 字节。证据见 `%TEMP%/my-demo-music-check-b7b7f87f-61ea-4d31-b77c-263731be2a69/retest.out.log`。

## 手动存档位与小镇成长（2026-11-12）

- 活动自动档为 `user://main-scenario-world.json`。三个可覆写手动位在同目录使用 `main-scenario-world.slot-1.json` 到 `main-scenario-world.slot-3.json`。手动保存从同一帧取世界元素、经济、工位、工人及在途货物快照，保留活动注册表的脏标记。重新开始仅清理活动档。
- HUD 用 `Main.get_save_slots()` 读取三个条目，每项有 `slot`、`exists`、`valid`、`town_name`、`modified_at`（Unix 秒）。`handle_ui_action("save_slot", {"slot": n})` 和 `handle_ui_action("load_slot", {"slot": n})` 接入保存、载入和日志。脚本可直接调用 `save_game_slot(n)`、`load_game_slot(n)` 读取结果。
- 手动读档先校验世界几何、资产、账本和工人等恢复数据。通过后排空活动异步写入，发布新活动档，再切换已配置相同存档路径的主场景。旧场景停止存档计时器并跳过退出保存。注册表先将写完的 `.tmp` 重命名为 `.commit`，再归并至原路径，归并中断时优先读提交文件。场景切换时序见本地 `Godot_Docs/classes/class_scenetree.rst`。
- `main.system.game_state` 保存镇名、等级、当前经验和首建记录。旧档以默认镇名、Lv.1 和 0 EXP 载入，只把已完工的非系统建筑类型迁入首建记录。在建类型在首次完工时获得目录经验（35–150 EXP）。普通采集成功扣除资源点库存时每单位 +1 EXP。果实交付厨房或最终归入全局库存时每单位 +1 EXP，取消后返还果树不发放经验。HUD 用 `Economy.get_town_snapshot()` 和 `town_info_changed` 读取或订阅 `town_name`、`town_level`、`town_exp`、`exp_to_next`。
- Godot 4.7.1 RC1 使用隔离 APPDATA 与无 MCP autoload 的临时项目运行 `smoke_game_save_slots.gd`、`smoke_game_save.gd`、`smoke_restore_move_contract.gd` 和 `smoke_placement.gd`，均退出 0。新烟测 50 项断言覆盖手动位隔离与覆写、坏档预检、异步写入后读档、库存精确恢复、旧档成长、果实返还与入账及重新开始。旧存档和放置烟测仍可能在进程退出时报告 ObjectDB 或资源残留。
