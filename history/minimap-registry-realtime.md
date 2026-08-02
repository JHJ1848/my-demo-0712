# 实时注册表驱动小地图(2026-07-26)

## 变更

- `src/world/world_element_registry.gd`:新增 `element_registered/element_updated/element_removed/registry_reloaded` 信号;新增 `transient` 字段(运行时实体,不落盘、不置脏标记,VERSION 保持 1);新增 `get_element/has_element/elements_by_kind` 查询;`snapshot(include_transient)`。
- `src/main.gd`:`_register_runtime_world_elements` 在装饰加载后执行;主基地/玩家放置/移动/删除登记 `building_<placement_id>`;`road_built` 信号→登记 `road_<x>_<y>`;`worker_cells_changed`→按索引维护 `role_<index>`;全部 transient;`hud.bind_registry(_registry, SCENARIO_ID)`。
- `src/world/worker_manager.gd`:新增 `road_built(cell)` 信号(修路完成时发射)。
- `src/ui/hud_controller.gd`:`bind_registry` 转发小地图并传 `grid.cell_size`。
- `src/ui/minimap_control.gd`:删除硬编码占位地形/道路/建筑,改为订阅注册表信号按 kind 绘制真实标记(building 按 footprint 换算矩形、road 方块、decoration 绿点、role 亮点最上层);保留木框、相机框、点击导航、放大按钮。

## 验证

- `tools/smoke_minimap_registry.gd` 23 项断言 PASS;headless 启动 exit 0;smoke_world_state / smoke_main_hud / smoke_placement / smoke_ui_compact_hud 无回归。
- 运行时(1280×720):截图 `artifacts/screenshots/minimap-registry-1280x720.png`,小地图可见 219 个装饰点、主基地矩形、相机框。
- 游戏内 eval 实测注册表:building=1 / role=5 / decoration=219 / road=0,`is_dirty()==false`(transient 未污染持久化)。
