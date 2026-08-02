# 性能基线与 main.gd 可靠性重构

## Owner

`game-性能基线` owns 帧循环性能热点（纹理回读、拾取遍历）、main.gd 事务一致性与存档可靠性改动的决策与证据记录。
边界交接：工人派遣节流归 `game-任务队列`（task-scheduler.md）；存档格式与注册表语义归 `game-主场景`（main-scenario.md）。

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

## 后续改动约束

- 帧循环（`_process`/hover/预览）禁止直接 `get_image()`，一律走 `TextureMetricsCache`；新增运行期贴图需确认缓存命中路径。
- 装饰类精灵注册进拾取索引时必须传 `_cells_covered_by_sprite` 的全覆盖格列表，禁止单格注册。
- placement_id 变化点（放置/移动/还原/删除/读档）必须同步维护双向映射与注册表条目。
- 放置/移动涉及多步状态变更时沿用事务模式：先收集回滚所需信息，失败路径完整还原（含注册表）。
