# Recruitment Center (招聘中心)

## 功能与场景索引

<!-- project-memory:features:start -->
- [居民自主行为](../rule/emergent-town-simulation.md) - 放置、采集、调度与生产
<!-- project-memory:features:end -->

## Owner

`game-招聘中心` owns worker recruitment mechanics, candidate pool generation, recruitment cost and capacity validation, Town Square recruitment UI popup, and recruited worker identity persistence.

`game-界面交互` retains HUD and inspection panel button integration. `game-游戏数值机制` retains global resource ledger (gold) and housing capacity rules.

## Mechanics And Constraints

1. **招聘成本 (Recruitment Cost)**:
   - 招聘名单中的单名工人固定消耗 `50 金币`（`{"gold": 50}`）。
   - 金币不足时无法发起招聘，招聘按钮置灰或进行清晰的文字反馈。

2. **工人上限 (Worker Limit)**:
   - 招聘的前提是当前已招聘/存在工人总数未达到系统的工人上限（Housing Capacity）。
   - 工人上限由全局经济规则 `_economy.get_housing_capacity()` 计算，开局任务广场提供 `10` 名工人容量，居民房每级提供 `5` 名工人容量。
   - 当 `worker_count >= housing_capacity` 时阻断招聘。

3. **任务广场入口与弹窗 (Town Square & Recruitment Dialog)**:
   - 玩家在地图上选中主广场（任务广场 `task_square`）时，详情面板（`InspectionPanel`）展示“招聘工人”操作按钮。
   - 点击“招聘工人”触发打开 `WorkerRecruitmentDialog` 弹窗。
   - 弹窗严格遵循 `TownUiTheme` 视觉规范，使用 `panel_detail` / 九宫格木质底板风格、黑色描边文字与羊皮纸对比高亮。
   - 弹窗顶部包含可筛选分类的下拉框 (`OptionButton`)，中间为可滑动的候选人列表 (`ScrollContainer`)。
   - 候选人列表一行展示一名工人候选者：包含工人图标、随机姓名、职业描述、招聘费用（50金币）与“招聘”按钮。

4. **随机姓名库 (100-Name Pool)**:
   - 每个工人设置独立随机姓名，选自专门建立的 100+ 常用中文姓名库（`WorkerNamePool`）。
   - 招聘弹窗每次打开或刷新时随机生成一组（3-5名）候选人。
   - 招聘成功后，工人的随机姓名固化并随 `WorkerManager` 注册表文档写入持久化存档，跨会话恢复时保留原姓名。

## Data & Persistence Flow

- **招聘事务 (Recruitment Transaction)**:
  1. 玩家在 `WorkerRecruitmentDialog` 中选中候选人并点击“招聘”。
  2. `main.gd` 校验金币 (`validate_affordability({"gold": 50})`) 与工人上限 (`get_worker_count() < get_housing_capacity()`)。
  3. 校验通过后扣除 50 金币，刷新资源快照。
  4. 调用 `_spawn_worker` 在主广场周围生成新工人精灵，赋予其 `display_name`，并登记到 `WorkerManager`。
  5. 标记存档 dirty，并在下一次写盘时将工人的 `display_name` 与位置写入注册表元数据。

## Completion Criteria

- 100 姓名库配置完整，候选人生成算法不崩溃且重复率极低。
- 任务广场详情面板提供“招聘工人”按钮，点击正常调起 recruitment modal 弹窗。
- 下拉框与滑动列表无裁切、错位或重叠，显示清晰。
- 金币不足或满员时正确拦截，招聘成功扣除 50 金币并生成新工人。
- 自动化 Headless 烟测通过，验证 recruitment transaction 与持久化导出/恢复。
