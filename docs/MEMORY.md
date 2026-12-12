# 开拓者小镇 · 项目记忆

[项目规则](../AGENTS.md) → [派单与交接](rule/development-workflow.md) → 按关键词读下方专题，沿专题的功能索引查规则与验收。编号用于识别，实际绑定查 `.agents/task-loop/sessions.json`。

Godot 等距矿山小镇。居民自主工作，网格裁定占地，业务层校验后原子更新，场景与 UI 展示结果。启动、存档和资源契约分别见 06、02。

<!-- project-memory:main-index:start -->
agents_file: ../AGENTS.md
topics: memory/
change_records: change/
apis: api/
<!-- project-memory:main-index:end -->

## 专题索引

<!-- project-memory:topics:start -->
- [01 界面与场景布局](memory/ui-design.md) - UI、HUD、首页海报、背板、建造栏、资源栏、F10
- [02 静态资源管理](memory/static-assets.md) - 贴图、底座标定、树根锚点、图标、缩略图、清单、视频、音源授权、小镇资产库
- [03 建造与生产循环](memory/core-building-loop.md) - 工地、施工工期、收集建材、自动采集、建造待办、加工与实物物流
- [04 任务调度与自动分配](memory/task-scheduler.md) - 工人派工、岗位、资源点限员、改派与释放
- [05 游戏数值与资源机制](memory/game-numbers.md) - 供需、稀缺、账本、等级经验、成本与产出
- [06 主场景与运行时](memory/main-scenario.md) - 启动、镇名、输入、倍速、存档、资源对齐、砍伐摇晃、悬浮光晕、BGM 与音效接入
- [07 界面交互与反馈](memory/ui-interaction.md) - 小地图、全屏地图、详情栏、设置、弹窗与悬停
- [08 道路与流量](memory/road-system.md) - 踩路、透明度、移速、寻路、拖路
- [09 验证工具与验收](memory/validation-tools.md) - 快速视觉验收、用户自验、烟测、隔离、回归、小镇资产库网页试听与切换
- [11 工人动作](memory/worker-animation.md) - 男女工人、行走、奔跑、砍树、遮挡、透视边框、白圈与脚点
- [12 矿区场景与采集](memory/mine-scenario.md) - 独立矿区、进出与恢复
- [13 港口与贸易](memory/port-scenario.md) - 港区、货物与场景切换
- [14 视角相机](memory/camera.md) - 平滑、缩放、鼠标拖图与 WASD
- [15 招聘中心](memory/recruitment-center.md) - 招募、候选人与入职
- [16 Godot MCP](memory/godot-mcp.md) - 引擎参考、9090、连接与运行控制
- [17 项目治理与代码规范](memory/README.md) - 派单、目录、工程规范、提交与记忆维护
- [18 开发规划与里程碑](memory/development-plan.md) - 待办、阶段目标、施工动画、视觉验收与对比清单
- [19 性能基线](memory/perf-baseline.md) - 各模块共用，帧时间、热点与对比方法
- [20 Claude Code 会话迁移](memory/claude_sessions_migration.md) - 历史专题映射
- [21 历史迁移边界](memory/migration-record.md) - 来源、许可与只读范围
- [23 水网](memory/water-network.md) - 西河、双泉、水利、水车、人工水渠、木桥、石桥与旧档河形
- [25 三维建模与预渲染](memory/static-modeling.md) - Forma、建筑母模、分件与渲染
- [角色预渲染参考](memory/prerender-sprites.md) - 共骨架、动作导出，接入归 11
- [性能调研参考](memory/performance-research.md) - 风摆、图集、拾取与地图试验
- [蒙版驱动的局部动效](memory/masked-motion.md) - 灰度遮罩、Shader、麦浪、树冠风摆、局部流光与拾取对齐
<!-- project-memory:topics:end -->

## 全局变更索引

<!-- project-memory:changes:start -->
- [收支、物流与派工](change/core-building-loop/2026-12-02_资源物流与调度约定.md)
- [小镇自动化与 HUD 验收](change/town-automation-hud-acceptance-2026-11-12.md)
- [固定背板与音乐盒](change/ui-panel-kit-and-music-box-2026-11-12.md)
- [界面美术与开发就绪复核](change/ui-and-readiness-review-2026-11-12.md)
- [分辨率缓存与资产目录](change/static-assets/2026-11-08_按需多分辨率图层缓存与资产目录治理规范.md)
- [角色预渲染流程](change/prerender-sprites/2026-11-24_3d预渲染角色工作流.md)
- [女工模型与绑定](change/prerender-sprites/2026-11-26-female-worker.md)
- [工人奔跑与视口跳帧](change/prerender-sprites/2026-12-01_工人奔跑制作与视口跳帧排查.md)
- [小镇实机与工人动作复验](change/validation-tools/2026-12-02_小镇实机巡检.md)
- [工人熟练度设计提案](change/task-scheduler/工人熟练度_2026-12-11_初版机制设计.md)
<!-- project-memory:changes:end -->

## 接口契约索引

<!-- project-memory:apis:start -->

<!-- project-memory:apis:end -->
