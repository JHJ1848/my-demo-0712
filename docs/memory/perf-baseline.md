# 性能基线

各模块在开发时检查自身热路径。此处登记可复现对照和跨模块结论。优化仍由原模块实施。工人派遣归[任务调度](task-scheduler.md)，存档和生命周期归[主场景](main-scenario.md)。

## 2026-12-12 工人透视

[工人遮挡专项](../../tools/smoke_worker_occlusion.gd)在 482 个资源点、10 名工人下采样 300 步。补腰部遮挡判定前，十人的逻辑更新 P95 为 195 微秒，补后两轮为 304、307 微秒，未增加贴图读回。此项不含轮廓着色器绘制。采样位置和极窄遮挡限制见[工人动作](worker-animation.md#工人透视轮廓field-xray-1212-11)。

## 2026-12-12 分件施工

- [两座试点](development-plan/construction-stages.md)只加载在建朝向。Godot 4.7.1 RC1 隔离读取正式缓存，含 mipmaps 的单向解码数据量为住宅 13,653,260 字节，木材加工厂 11,605,128 字节。八张合计 96.35 MiB。这个数字只计算解码后的图集，显存还取决于加载的朝向和驱动。
- [主场景](main-scenario.md)在五处同向住宅工地手动推进 300 次，每次 0.01 模拟秒。新旧版本均无额外图像回读，同向工地共享一张纹理。单轮五处更新中位数 754 → 643 微秒，P95 为 1,170 → 1,131 微秒。此项只测脚本推进，终点进度分别为 75% 和 12.5%，不据此推断整帧提速。

## 2026-12-12 小地图与建筑悬停

依据[性能调研](performance-research.md)比较两处热点。先改[小地图](ui-interaction.md)，相机平移仅更新视野框，地物变化再刷新相应层。纯平移每帧重复分类从 572 项降至 0。保留建筑拾取策略。

Windows 前台，Godot 4.7.1 RC1、Compatibility、RX 7800 XT、1980×1080。广场和 81 栋住宅、480 个资源点、10 名工人。冻结模拟，固定步长 60，关闭垂直同步和帧率上限，按实际耗时统计。旧版与地图分层版各三轮，每段预热 20 帧再采 360 帧。存档摘要 `7348e1d7a0e0`，路径、拾取坐标和命中 ID 一致。

| 指标（毫秒，p50 / p95 / p99） | 改前 | 分层后 |
| --- | --- | --- |
| 1× 平移整帧 | 7.055 / 8.990 / 9.759 | 1.740 / 2.682 / 3.073 |
| 1× 地图绘制 | 4.112 / 5.366 / 6.041 | 0.034 / 0.050 / 0.070 |
| 2× 平移整帧 | 5.517 / 7.173 / 7.808 | 1.798 / 2.870 / 3.441 |
| 2× 地图绘制 | 3.076 / 3.964 / 4.427 | 0.025 / 0.040 / 0.051 |
| 密集建筑拾取 | 0.221 / 0.347 / 0.656 | 0.212 / 0.323 / 0.419 |

每个倍率下均有 1,080 次相机框刷新。含主动重建正例和缺刷新反例。以上为水利接入前的分层快照，不能据此推断动态全镇帧率。另见[无头对照和测量方法](validation-tools.md#小地图平移与建筑悬停对照2026-12-12)。

## 2026-12-12 静态林木与风动

1280×720 前台，种子 9173，冻结模拟，0.5× 可见 98 棵。静态与 16 Hz 换帧模拟的 p95 分别为 5.890 与 5.479 ms，绘制调用均为 1,820。五套 16 帧测试图集的纹理峰值增加约 23.34 MiB。差异不足以说明风动提速。[48 帧松树小样](../../output/tree-1212/spruce-loop.webp)仍在素材库，未测其正式场景开销。暂保留静态树石，农场遮罩、花粉与风摆按独立试验评估。

## 基线数据（2026-08-02，优化前）

工具：`tools/profile_hover_pick.gd`（无头，seed=9173，镇中心一带 6 点 ×40 次拾取、预览 ×60 帧）。

- `hover_pick`：avg=711us p50=628us max=17409us —— 每次 hover 全层遍历 + `get_image()` GPU 回读。
- `preview_frame`：avg=3557us p50=3607us —— 建造预览每帧重算贴图透明底边（再次 `get_image()`）。

## 本轮改动（2026-08-02，main_gd 极致性能与高可靠重构指导 阶段 0+1+2）

性能（全部位于 `src/main.gd`，除注明外）：

1. `src/world/texture_metrics_cache.gd`（新，`class_name TextureMetricsCache`）：贴图透明底边与 BitMap 逐像素命中一次性缓存，帧循环 `get_image()` 回读清零；`get_image_calls` 静态计数供基准断言。
2. hover 事件驱动：`_hover_dirty` 脏标记 + 摄像机位置/缩放变化检测，仅鼠标移动或镜头变化时才跑 `_update_item_hover`。
3. `src/world/decoration_hit_index.gd`（新，`class_name DecorationHitIndex`）：装饰拾取格索引，hover 不再全层遍历。
   - **装饰按精灵可视矩形覆盖的全部格子注册**（`_cells_covered_by_sprite`）：树冠向上溢出数格，单格注册会导致树冠像素拾取落空（已踩坑修复）。
4. `_get_placed_building_at` 改走 `grid.get_placement_at(cell)` O(1) 查询，替代 `_placed_buildings` 全表扫描。

事务与存档可靠性：

- `_place_selected` / `_complete_building_move` 道路拆除事务化：`_remove_roads_in_footprint` 返回被拆格列表，后续任一步失败按列表 `_restore_roads` 完整回滚；成功路径 `_unregister_roads` 同步注销注册表条目（顺带修复读档后道路在建筑占地内复活的一致性 bug）。
- placement_id ↔ save_id 双向映射（`_save_id_by_placement` / `_placement_by_save_id`），`_building_save_id` 从注册表全扫降为 O(1)；注册、移动、还原、删除、读档恢复各路径同步维护映射。
- `_register_building_element` 重排为先注册后保存（仅新生成 save_id 时落盘）；清除 6 处与 `_save_world_if_dirty()` 成对的冗余 `_mark_game_meta_dirty()`。
- `_exit_tree` 改调 `_save_world_if_dirty()`：正常退出捕获最终元数据快照 + 注册表落盘（含未到期库存脏数据）。

## 已验证（2026-08-02）

- `src/main.gd` `--check-only` 语法检查通过。
- `tools/smoke_hover_pick.gd`（新）全部通过：已知格建筑/装饰/角色拾取正确；连续 100 次拾取 `get_image_calls` 不增长（=28）；预览稳态 30 帧零增长。
- `tools/smoke_map_item_click.gd` 修复：该用例自初始提交起引用从未存在的 `MapItemClickFeedbackClass.pick_sprite`（先天损坏），删除失效断言，聚焦点击反馈比例恢复；像素拾取改由 smoke_hover_pick 覆盖。

## 代办：用户手动验证（2026-08-02 移交）

应用户要求取消自动烟测轮次，以下验证由用户手动执行，结果回填本节：

1. 回归烟测：`smoke_mouse_pointer`（自动轮已 PASS）、`smoke_worker_worksites`、`smoke_marked_resource_collection`、`smoke_worksite_saturation`、`smoke_game_save`（本轮改了保存顺序/退出保存/道路注册表注销，存档回归重点）。
2. 窗口模式截图取证（`tools/capture_main.tscn`，无头截图会挂）。
3. 性能复测：重跑 `tools/profile_hover_pick.gd` 对比基线，预期 hover p50 从 628us 降至 <50us、预览帧从 3607us 大降、`get_image_calls` 有界。
4. 手动游玩回归：放置/移动建筑覆盖道路后取消与失败的回滚表现；读档后建筑占地下不复活道路。

## 本轮改动（2026-11-08，WASD 相机移动卡顿锁帧根治与渲染过滤基线对齐）

### 1. 根因分析
- **P0 偶发巨型锁帧**：工人自动铺路（`main.gd:1350`）、资源采完注销（`main.gd:1695`）、果树采摘（`main.gd:1882`）、自动采集切换（`main.gd:1852`）与经济 tick（`1.0s` 尾沿合并）在主线程同步调用 `WorldElementRegistry.save()`，执行 `snapshot(false)` 全量深拷贝、`JSON.stringify`、`FileAccess.flush()`（NTFS 磁盘强制阻塞）与原子替换，造成 20ms~150ms+ 主线程定格锁帧。
- **P0 GPU 回读顿挫**：工人行走动画（`role_walk_front`、`role_walk_back`、`role_idle` 等）未在启动阶段预热注册进 `TextureMetricsCache`，当相机平移使得鼠标首次扫过工人时，当帧在 `gl_compatibility` 下触发同步 `CompressedTexture2D.get_image()` 与 BitMap 构建，引发瞬时丢帧。
- **P1 帧内高频冗余开销**：
  - WASD 相机持续平移时，无条件每帧运行全量逐像素拾取；
  - 建造预览悬浮窗无条件每帧重绘与刷新，缺乏原点与索引变化脏检查；
  - 建筑状态标牌 `WorksiteStatusPlate` 每帧全量查询经济快照并重排 UI；
  - `RoadNetwork.get_road_cell` 对道路精灵进行 `O(R)` 线性扫描；
  - `MapItemClickFeedback` 为每个高亮精灵各自 `Shader.new()` 重复编译源码。

### 2. 实施方案与改动细节
1. **`src/world/world_element_registry.gd` 异步无锁落盘与只读查询**：
   - 保留同步 `save(path)` 与 `save_if_dirty(path)` 签名与语义不变，入口处先排空后台任务；
   - 新增 `save_async_if_dirty(path)`：主线程提取不可变快照后清除脏标记，通过 `WorkerThreadPool.add_task` 提交后台工作线程执行 JSON 序列化、文件写入、`flush()` 与 Windows 安全原子替换（先安全删除已存在目标再重命名，杜绝已存在报错）；并发保护：若有任务在跑，仅标记待写路径，防止并发写冲突；
   - 新增 `flush_async_saves()`：退出前或同步写前排空后台队列，100% 线程安全；
   - `update()` 中对 `kind == "system"` 的元数据更新，跳过广播 `element_updated` 信号，避免小地图视图无端惊群与全量深拷贝；
   - 新增 `elements_by_kind_readonly()` 免深拷贝只读接口，供视图层高效消费。
2. **`src/main.gd` 性能热路径与渲染管线优化**：
   - 运行期落盘全面异步化：新增 `_save_world_async_if_dirty()`，周期保存（`_save_timer`）、连续库存合并（`_flush_pending_resource_stock`，防抖时间由 1.0s 放宽至 3.0s）、自动铺路（`_on_worker_road_built`）、资源耗尽注销、采摘、自动采集命令与建筑增删等全部切换为异步落盘；退出树（`_exit_tree`）与显式保存保持同步排空落盘；
   - 贴图预热清零：新增 `_warmup_texture_metrics()`，启动阶段一次性预热注册角色走行动画全帧、待机帧、建筑与装饰贴图进 `_texture_metrics`，漫游期间 `TextureMetricsCache.get_image_calls` 保持零增长；
   - WASD 漫游 Hover 拾取节流：区分鼠标自身移动与仅相机平移，鼠标移动立即拾取；按住 WASD 漫游期间按 `0.06s`（约 16fps）轻量节流，相机停稳的一帧立即补刷精确高亮；
   - 建造预览脏守卫：仅在 `origin`、选定索引、移动 placement_id 或资源快照实质变更时才调用 `_refresh_preview_construction_info()`；
   - 选定建筑详情同步脏对比：快照内容无变更时跳过每秒 tick 冗余 UI 刷新；
   - 世界层渲染过滤基线对齐：`$World.texture_filter` 显式设置为 `LINEAR_WITH_MIPMAPS_ANISOTROPIC`；移除 `_setup_background` 中草地瓦片的硬编码 `NEAREST` 过滤。
3. **局部热点模块重构**：
   - `src/world/road_network.gd`：创建道路精灵时写入 `set_meta("road_cell", cell)`，`get_road_cell` 实现 `O(1)` 反查并保留线性遍历兜底；
   - `src/world/map_item_click_feedback.gd`：将 hover glow Outline Shader 提升为静态共享单例，杜绝重复编译；
   - `src/world/worksite_status_plate.gd`：状态快照按选中与否分级节流（0.1s / 0.25s），增加建筑位置脏检查，避免每帧重复重绘与锚点计算；
   - `src/world/texture_metrics_cache.gd`：优化动态纹理缓存键生成，增强无路径资源支持。

### 3. 验证结果（2026-11-08）
- 语法检查：全量涉及脚本通过 Godot `--check-only`，0 Parse/Script Error。
- 拾取与纹理回读验证：`tools/smoke_hover_pick.gd` 全部 PASS，漫游拾取 100 次与预览稳态 30 帧 `get_image_calls` 严格为 0（预热后固定在 108）。
- 异步落盘与线程安全验证：`scratch/test_async_save.gd` 全部 PASS，异步落盘文件生成、排空等待、免深拷贝查询与同步恢复完全正常。

## 后续改动约束

- 帧循环（`_process`/hover/预览）禁止直接 `get_image()`，一律走 `TextureMetricsCache`；新增运行期贴图需确认缓存命中路径。
- 装饰类精灵注册进拾取索引时必须传 `_cells_covered_by_sprite` 的全覆盖格列表，禁止单格注册。
- placement_id 变化点（放置/移动/还原/删除/读档）必须同步维护双向映射与注册表条目。
- 放置/移动涉及多步状态变更时沿用事务模式：先收集回滚所需信息，失败路径完整还原（含注册表）。
