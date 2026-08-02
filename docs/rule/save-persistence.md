# 存档持久化统一规范

任一功能的开发和改动必须遵守本规范，保证整个项目的存档行为一致、可统一管理。

## 唯一权威

- `WorldElementRegistry`（`src/world/world_element_registry.gd`）是唯一的持久化权威，所有需要跨会话保留的世界数据都必须经它序列化，禁止另开存档文件或私有落盘通道。
- 存档文档为 version 1 JSON（`{version, elements}`），tmp+rename 原子写；视图必须能从注册表记录完整重建（数据驱动视图）。

## 两类数据，两条路径

1. **世界元素**（建筑、道路、装饰等离散实体）：
   - 以稳定 save_id 登记为注册表元素（如 `main.building.b%03d`、`main.road.%d_%d`），运行时 id 经 `metadata` 回填映射。
   - 纯运行时实体（如小地图 role 条目）标记 `transient: true`，永不落盘。
2. **游戏状态**（经济账本、建筑等级/库存、工位、工人、交通候选等连续状态）：
   - 统一写入 `main.system.game_state` 元数据槽，与元素记录同事务落盘；由各子系统的 `export_state()` / `import_state()` 提供整表快照。

## 落盘时机

- **关键事务即时落盘**：放置、移动、删除、升级、配方切换、修路等低频离散操作，在事务成功末尾调用 `_mark_game_meta_dirty(); _save_world_if_dirty()`。
- **周期全量存档**：高频变动数据（工人实时位置、经济 tick 计数等）不触发即时落盘，由 5 分钟 Timer 统一全量落盘一次。
- 新开局在世界生成完成后立即落盘一次，保证存档从启动起就是完整世界，杜绝"半份世界"。

## 新功能接入检查清单

- 新增需要持久化的实体 → 走 `_register_world_element`（稳定 id）或 system 元数据槽（状态），二选一，不要两边各写一份。
- 新增子系统状态 → 实现 `export_state()` / `import_state()` 并接入 `_persist_game_meta()` 与 `_restore_from_registry()`。
- 恢复时任务/运输等瞬态统一归为空闲/默认态，不持久化进行中的任务。
- 恢复流程对缺失数据按目录/几何兜底重建（参考工位 4.5 步），对旧档字段做向后兼容（参考工人 cell 回退 plaza_cell）。
- 改动前先阅读相关调用链；结论必须基于代码或可执行结果。
