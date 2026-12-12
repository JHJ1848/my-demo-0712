# 小镇视觉验收与待办核对

2026-12-12，Godot 4.7.1 RC1。可在[本地对照图册](../../../artifacts/screenshots/town-1212/index.html)按主题浏览。先看[过桥与通水实录](../../../artifacts/screenshots/town-1212/waterworks.mp4)，再看[地图近景](../../../artifacts/screenshots/town-1212/water-map.png)和[整镇界面](../../../artifacts/screenshots/town-1212/town.png)。下表把运行画面、专项测试和试作分开。截图来自分次开启的独立测试镇，比较相同功能时请同时看分辨率和机位。

## 工人透视与分件施工

12 月 12 日追加。打开[四向逐帧对照](../../../artifacts/screenshots/construction-1212/index.html)拖动进度，或直接看[两栋建筑装配动画](../../../artifacts/screenshots/construction-art-1212/assembly.gif)。离线预览用于检查组件顺序，实际工期和开局变化见[施工试点](construction-stages.md)。

[采石画面](../../../artifacts/screenshots/construction-1212/tool-22.png)中左侧男工在石前，右侧女工在石后。两人同时挥镐，后方人物轮廓内仍能看到岩面。这张图拍于修正待机腰部遮挡前，窗口可见，系统键盘焦点未确认。最终前台复录已按用户要求停止，以下视觉项留给玩家现场确认。

| 复验入口 | 观察点 |
| --- | --- |
| [工人遮挡](../../../tools/smoke_worker_occlusion.gd) | 先标记矿石或树，再看前后两侧工人。空闲或路过时，树冠和矿石遮住身体才显示白圈与轮廓。石顶遮到腰部也应触发。采果、砍树、采石时即使站在前面也要显示。提起隐藏，返程按实际遮挡重新判断 |
| [两人施工](../../../tools/smoke_construction_workers.gd) | 两人同时到岗后沿门面分开，手动提起或离岗时解除偏移。检查镜像和背向门的选取位置，逻辑仍按门内格计时 |
| [施工流程](../../../tools/smoke_construction_stages.gd) | 住宅一趟收齐 20 木时从空场直接到齐料。分批送达时木堆增加。加工厂允许石料先到。检查暂停、换人、搬迁和跨阶段读档，详情和悬浮条一致，竣工只发一次经验 |
| [产业回归](../../../tools/smoke_town_industry.gd) | 补足现行目录中仓库的 150 木，按实际产出的独立货仓组织搬运。旧测试中断的交易、升级和存档断言重新执行，共 256 项通过。下文水利批次的记录保留当时结果 |

## 存档、采集、道路和建造复验

12 月 12 日接收 8 个专题的 17 项交付。[隔离联验](../validation-tools.md)共 11 个入口、1,573 项检查通过。[21 张截图](../../../artifacts/screenshots/save-1212/)使用同轮隔离工程。下方水利回归保留当时的基线。

| 观察点 | 复核结果 | 实机对照 |
| --- | --- | --- |
| 首页 | 只留镇名和镇徽。1280×720、同批旧档、系统确认前台，从点击到弹窗首帧，新游戏 1,203 → 142 毫秒，载入 1,165 → 33 毫秒。这里只计弹窗显示时间 | [首页](../../../artifacts/screenshots/save-1212/title.png) · [新镇](../../../artifacts/screenshots/save-1212/NewGameButton.png) |
| 两组存档 | 上方每 5 分钟自动快照，最多 10 份并受 64 MiB 限制，至少保留最新一份。下方 5 个固定档，镇内覆盖需确认。两组分别滚动。修正首页载入按钮与滚动条重叠后留出 8 像素。末轮窗口可见，系统未确认前台焦点 | [首页载入](../../../artifacts/screenshots/save-1212/LoadSlotButton.png) · [末行](../../../artifacts/screenshots/save-1212/title-scroll.png) · [镇内](../../../artifacts/screenshots/save-1212/town-slots.png) · [滚动](../../../artifacts/screenshots/save-1212/town-scroll.png) |
| 倍速与自动采集 | 消息和建造栏之间一排。自动采集默认开启，显式选择随档。关闭后保留手动采集与在途货物 | [开启](../../../artifacts/screenshots/save-1212/speed-on.png) · [关闭](../../../artifacts/screenshots/save-1212/speed-off.png) · [窄窗](../../../artifacts/screenshots/save-1212/speed-narrow.png) |
| 资源落点 | 七种贴图由 128 宽提升到 256。按根部或石座对齐占地中心。480 个点经脚本核对。真实遮挡时显示脚圈 | [树桩](../../../artifacts/screenshots/save-1212/resource-001.png) · [4×4 松树](../../../artifacts/screenshots/save-1212/resource-002.png) · [苹果树](../../../artifacts/screenshots/save-1212/resource-005.png) · [浅矿](../../../artifacts/screenshots/save-1212/resource-016.png) · [深矿](../../../artifacts/screenshots/save-1212/resource-017.png) · [树后](../../../artifacts/screenshots/save-1212/worker-behind.png) · [树前](../../../artifacts/screenshots/save-1212/worker-front.png) |
| 建造栏 | 居民房四向贴图和缩略图已同步。锁定时显示黑色轮廓，悬停见前置和费用，建成牧场后厨房可选。缺材料时保留放置操作 | [居民房](../../../artifacts/screenshots/save-1212/residence.png) · [锁定](../../../artifacts/screenshots/save-1212/kitchen-locked.png) · [解锁](../../../artifacts/screenshots/save-1212/kitchen-unlocked.png) |

道路与工人另做同场景逻辑对照。U 形路上左拖扩路走 8 步，工人仍沿旧路走 14 步。存活资源阻挡移动和铺路，采空后恢复。旧档被困在 4×4 资源内圈的工人恢复至连通广场的边格，携货只入库一次。见[道路](../road-system.md)、[工人](../worker-animation.md)和[主场景](../main-scenario.md)。

本轮未重跑全部历史入口。自动建造和厨房建议、加工厂搬运旧断言在变更前后均有失败，标题脚本间歇出现退出残留提示。隔离窗口使用静音驱动，未验真实混音。

## 水车、人工水渠、木桥与石桥

启动首页进入有河小镇，点底部「水利」，选卡片或按 1、2、3。指向河面查看路径与总价，左键开工，右键、Q 或 Esc 取消预览。工人从可达干岸施工，完工才通行或供水。已有设施右键需确认删除，材料不退回。未生成河道的老镇保留原地图。

| 操作 | 首版取值与复测 | 实机 |
| --- | --- | --- |
| 水车 | 每台 20 木、10 石。自动引水到广场外缘，渠道每 4 格加 1 石，不足 4 格向上取整。实测 14 格共 20 木、14 石 | [报价](../../../artifacts/screenshots/town-1212/wheel-preview.png) · [水渠](../../../artifacts/screenshots/town-1212/canal.png) |
| 木桥 | 自动找两岸，最多 8 个水格，每格 2 木。8 格扣 16 木，9 格拒绝且不扣款 | [8 格](../../../artifacts/screenshots/town-1212/wood-preview.png) · [9 格拒绝](../../../artifacts/screenshots/town-1212/bridge-limit.png) |
| 石桥 | 最多 20 个水格，每格 1 木、3 石。9 格扣 9 木、27 石。20 和超限由脚本另验 | [9 格](../../../artifacts/screenshots/town-1212/stone-preview.png) · [施工](../../../artifacts/screenshots/town-1212/waterworks-site.png) · [两桥完工](../../../artifacts/screenshots/town-1212/bridges.png) |
| 地图 | 小图保留可认的定位符号，全图放大复用实际方向与桥头贴图。3 座设施对应 14 个渠格和 17 个桥面格 | [首轮粗色带](../../../artifacts/screenshots/town-1212/water-map-before.png) · [复验 8×](../../../artifacts/screenshots/town-1212/water-map.png) |
| 远岸 | 对岸水车绕行 94 格接入广场。工人越过石桥，站在桥上时删除被拦截。两台完工后 3 个模拟秒增加 6 水，暂停时转轮与库存不动 | [远岸报价](../../../artifacts/screenshots/town-1212/long-canal.png) · [桥上工人](../../../artifacts/screenshots/town-1212/bridge-crossing.png) · [通水](../../../artifacts/screenshots/town-1212/dual-wheel.png) |
| 读档和删除 | 槽 2 恢复 4 座设施、全部库存、21 水和第 25 拍。默认焦点为取消。确认删除一座水车后整段配套水渠消失，库存不变 | [恢复](../../../artifacts/screenshots/town-1212/water-reloaded.png) · [确认框](../../../artifacts/screenshots/town-1212/water-delete.png) |
| 窄屏 | 1024×768 放置和跨河，1600×900 核对最后的轮面点选、数字键、地图、删除与存读 | [窄屏报价](../../../artifacts/screenshots/town-1212/compact-quote.png) · [过桥](../../../artifacts/screenshots/town-1212/compact-crossing.png) |

隔离测试镇「双泉湾」用种子 712 和预置的 100 木、100 石，正常新局仍从零起步。经首页「继续游戏」入镇。工具在窗口内投递控件和世界点击，按同一格投影调用预览，未移动系统鼠标。视频直接录制 271 个渲染帧，24 帧/秒，无声。首段加速到 3×，工人上桥后切回 1×。不以录像帧率推断性能。路径规则见[水网](../water-network.md)，入账与农场对照见[数值](../game-numbers.md)和[集成测试](../../../tools/smoke_waterworks_integration.gd)。建模和动作使用 Forma，水利素材仅材质与正交出图使用获准的 Blender 步骤。

## 前期需求对比

| 位置 | 实际结果 | 复查入口 |
| --- | --- | --- |
| 首页与存档 | 原封面加 10 幅轮播，12 秒一幅，末 1.6 秒淡入。支持命名、继续、载入，暂停选项冻结背景。旧图为三槽，当前档位见本页首节 | [原首页](../../../artifacts/screenshots/town-1212/title.png) · [下一幅](../../../artifacts/screenshots/town-1212/poster.png) · [命名](../../../artifacts/screenshots/town-1212/new-town.png) · [原手动档](../../../artifacts/screenshots/town-1212/slots.png) |
| 转场 | 当前有视频的女木匠主题优先，约 7.92 秒，右下镇徽覆盖原标识。男矿工只有静帧，视频可用时不会随机切到他的静帧。中央相邻帧位移峰值 2.33 → 0.41 像素 | [窄屏画面](../../../artifacts/screenshots/town-1212/loading.png) · [稳像测量](../../../output/town-stabilize-1212/motion.json) · [选择逻辑](../../../src/ui/loading_screen.gd) |
| 游戏选项与相机 | 居中遮罩、总音量、数值滑块、平滑开关与速度、拖图和 WASD 灵敏度已接入。空白处左拖平移。暂停与 1/2/3 倍可切换 | [原菜单](../../../artifacts/screenshots/town-1212/before-menu.png) · [原选项](../../../artifacts/screenshots/town-1212/before-settings.png) · [现选项](../../../artifacts/screenshots/town-1212/options.png) · [暂停](../../../artifacts/screenshots/town-1212/paused.png) |
| 地图和输入 | 浏览按 H 回城，建造中保留 H 翻转。全图隐藏其他 HUD，可定位、拖动、缩放、Esc 返回。F10 退出清除未完成框选 | [全图](../../../artifacts/screenshots/town-1212/map.png) · [移图](../../../artifacts/screenshots/town-1212/map-pan.png) · [交互专题](../ui-interaction.md) |
| 镇内界面 | 镇名、经验、等级、工人列表、音乐进度及竖向音量可见。详情按固定栏位展示，抽屉收齐后只留拉手。工位提示和删除确认可复查。工厂独立货仓和「存储」页签按后续决定保留 | [详情](../../../artifacts/screenshots/town-1212/detail.png) · [收齐](../../../artifacts/screenshots/town-1212/folded.png) · [重开](../../../artifacts/screenshots/town-1212/reopened.png) · [删除](../../../artifacts/screenshots/town-1212/delete.png) |
| 采集与角色 | 480 个资源点近疏远密。小中大分别 1、2、4 人，采用后续限员决定。男女八向伐木、采石各 16 帧/秒，按树根和脚点判前后 | [原图](../../../artifacts/screenshots/town-1212/before-chop.png) · [实机](../../../artifacts/screenshots/town-1212/chop.png) · [动作对照](../../../assets/source/blender/workers/worker-chop-mine.webp) |
| 道路 | 从已有路面按住左键拖到终点，现用独立四邻等成本路线。工人寻路和自动踏路保留，成熟度 0%、50%、100% 对应 80、120、160 像素/秒 | [原绕障图](../../../artifacts/screenshots/town-1212/road.png) · [道路规则](../road-system.md) |
| 声音 | 点击、面板、建筑与工人、闲聊、采集和搬运共 10 段已接入并限频。独立资产库可对比 26 段。此次前台用静音驱动，未复听实际混音 | [试听合辑](../../../output/town-foley-1212/00-town-foley-preview.wav) · [本机音频库](http://127.0.0.1:8765/#audio) · [音乐筹划](../main-scenario.md#背景音乐合集筹划中) |
| 性能与老档 | 水利前的同机位 1× 平移，整帧 P95 从 8.990 降至 2.682 毫秒，重复地物分类 572 → 0。保留单河镇原有 7 座建筑与资源，用双泉镇测新设施 | [测试条件](../perf-baseline.md) · [单河旧档](../../../artifacts/screenshots/town-1212/west.png) |

## 已复现的缺口

- **自动建造待办**。食物为零、没有厨房，点击「自动建造」后仍为关，建议为空。[实机](../../../artifacts/screenshots/town-1212/todo.png)与 [Main](../../../src/main.gd) 的 `_refresh_town_automation`、`toggle_auto_build` 一致。自动采集已能独立切换。旧版厨房规则没有沿用，恢复时须尊重现有前置建筑。
- **仍在试作或筹划**。[资源贴图](../../../output/tree-1212/resources.png)有 7 张静态替换。住宅 finish 版已接入。[树冠风摆](../../../output/tree-1212/spruce-loop.webp)、树莓和南瓜、[广场新方案](../../../artifacts/screenshots/town-civic/review.html)、[新矿井](../../../artifacts/screenshots/mine-transfer/cycle.gif)未按正式资源验收。[建筑分阶段施工](construction-stages.md)处于技术评估阶段。背景音乐合集只在主场景专题筹划。其他目标见[开发计划](../development-plan.md#仍需推进)。
- **环境和范围**。引擎退出偶有一个 RefCounted 残留警告。此轮不以现有截图推断所有界面、分辨率或声音均已验收。未覆盖玩家存档，未清理无关文件，未提交或推送。

## 回归核对

以下为水利交付时的历史结果。最新定向复测见本页首节，建造页签已按现行仓库契约通过 40 项。

[四轮逐项对照](../../../artifacts/screenshots/town-1212/regression.tsv) · [专项证据](../validation-tools.md)。合计 81 个入口，68 个通过、9 个失败、4 个无效。水利新增 7 个入口均通过。原 74 个入口最终各项结果与接入前相同。

| 水利入口 | 通过的检查数 | 重点 |
| --- | ---: | --- |
| network | 37 | 岸线、占格、拆桥后恢复阻挡 |
| economy | 29 | 成本、入账、停机与农产不变 |
| workers | 36 | 自动施工、路线、过桥、恢复和取消 |
| view | 352 | 桥段、遮挡、动画、渠线和盖板 |
| ui | 42 | 图标、卡片、缩放、地图和 F10 |
| world | 89 | 报价、输入、保存失败回滚和坏档 |
| integration | 224 | 新旧河形、真实施工、库存、供水、读档与删除 |

交互修订轮多出一次 `smoke_main_hud` 失败。新旧版本均在 10 帧时复现自动采集已标记首个木材点。用仍有存量且未标记的点验证手动操作后，保留 81 项断言，24 次条件对照和 12 次未插桩复跑通过，两次故障注入都正确返回 1。

- 9 个失败入口包括经济、木材厂物流、旧存储页签、厨房配方、主场景类型、矿井选择、自动建造、产业施工和加权派工。存储页签预期与现状冲突，自动建造已经实机复现，其余按具体断言复核。
- 4 个无效入口中，开局和招聘中心超时，广场物流和单位采运有脚本错误。即使进程退出 0 也不算通过。
