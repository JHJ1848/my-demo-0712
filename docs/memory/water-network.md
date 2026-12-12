# 专题受控记忆: [23]-[水网]

## 功能与场景索引

<!-- project-memory:features:start -->
- [存档持久化](../rule/save-persistence.md) - 注册表、稳定 ID、读档、恢复与原子写入
- [场景边界](../rule/scenario-boundaries.md) - 主镇、矿区、港口、输入归属
- [图片缩放与画质](../rule/image-scaling-quality.md) - 缩略图、mipmap、离线分档与审计
<!-- project-memory:features:end -->

- [西河与水域占格](#西河与水域占格) · [水车引渠与过桥](#水车引渠与过桥) · [河形版本与读档](#河形版本与读档) · [岸景精灵](#岸景精灵) · [实机与回归](#实机与回归) · [长期规划](#长期规划)

## 西河与水域占格

本专题负责小镇的水体、岸线、水流表现和水域占格。新建小镇后，从广场向西北看可见两处泉眼。西侧小泉流出支流，汇入主河后向南穿过地图边界。水流、岸线和植被自动播放，不需要玩家铺设河道。当前采用固定河形，未模拟蓄水量或季节涨落。界面重构和小地图绘制另由 UI 专题负责。

- [河道断面](../../src/world/town_river.gd)中的 `MAIN` 和 `TRIBUTARY` 按上游到下游排列。每条数据依次为地平面位置、曲线切线和该处全宽（米）。主河 3.6–11 米，支流从 5.5 米的泉池收至 1.9 米，再以 3.2 米宽汇入主河。相邻断面间平滑过渡。宽度随河段变化，水线的小幅动画不改变可通行范围。
- [水面材质](../../src/world/town_river.gdshader)沿河弯推进水光、细浪和漂叶。窄段较快，潭面较慢。两处泉眼的涟漪周期不同。浅滩、湿土、砾石和岸草固定在地面，汇口共用岸距以消除交界处横穿水面的土边。
- [小镇入口](../../src/main.gd)在生成自然物之前创建 `World/WestRiver`。主、支流共用 [BuildGrid.water_cells](../../src/world/build_grid.gd)，按河心和宽度采样，岸边留出半格。水面不计入建筑数，禁建、道路覆盖、工人寻路和自然物完整占地都要避水。工人可从上游陆地绕行。

## 水车引渠与过桥

2026-12-12 · HYDRO-1212。[水利选址](../../src/world/waterworks_network.gd)沿悬停格横纵检查连续水面和两端紧邻的干岸，取合法短跨，等长优先 X 轴。木桥最多 8 个水格，石桥 20 个。水车吸附当前河段最近的可用岸，同距优先广场侧。引渠按四邻寻路，包含上岸格和广场外缘格，绕开水域、建筑、资源及其他水利设施。恢复先用 `validate` 核对原路径与当下的广场和实体，再逐条安装，不重算渠线。

[BuildGrid](../../src/world/build_grid.gd) 单独登记湿格、桥头和渠格。干岸与浅渠允许通行和道路盖板，禁盖建筑。施工不开放桥面，完工和拆除同步工人寻路及版本，始终保留水格。渠网首次按需创建，建筑与水利占用增量更新。引擎依据见本地 Godot_Docs 的 `classes/class_astargrid2d.rst`。

[隔离回归](../../tools/smoke_waterworks_network.gd)覆盖无河、单河、双泉、占格冲突、断渠和拆桥。双泉从 (-40, 5) 到 (-40, 16) 的路径点数从 34 降至 12，拆后恢复 34。另用种子 712 和 4371 个资源占格核对，(-9, 16) 可建 8 格木桥，(-22, 11) 需 9 格石桥，(29, 83) 需 20 格石桥，(-6, 18) 的水车自动接出 14 格渠。另见[实机验收与过桥录像](development-plan/visual-review.md#水车人工水渠木桥与石桥)。

## 河形版本与读档

2026-12-12 · RIVER-SAVE-1212。早期单河和后来的双泉都只存了 `west_river = true`。用早期存档的只读副本复现时，旧预检接受了存档，随后 41 号农场 `main.building.b001` 在 (-44, 6) 的 5×5 占地全部落入支流，恢复建筑失败。禁止清空存档、裁掉水格或移走建筑来避开冲突。

[水网模块](../../src/world/town_river.gd)提供 `TownRiver.resolve_layout(registry, metadata)`。返回 `DRY = 0`、`SINGLE = 1`、`CURRENT = 2` 或 `INVALID = -1`。不含西河标记的旧镇仍为陆地。单河按原来的六个控制点、半径函数和末端潭口重建。布尔水网档缺版本时，先用双泉检查建筑、道路和自然物的完整占地，冲突时再查单河。两版都能容纳全部地物时无法从布尔值判断年代，选择双泉。明确版本只接受对应河形，未知版本、类型错误或两版都冲突时停止安装。

**[06] 主场景接入清单**。以下接线已在隔离工程验证，仍需由主场景专题合入共享 `src/main.gd`。

1. Main 保存 `_river_layout`，新建时赋 `TownRiver.CURRENT`。成功读到注册表后、清空或重建任何地物之前，传入注册表和 `main.system.game_state.metadata` 调用 `TownRiver.resolve_layout`。返回 `INVALID` 时中止启动、禁止退出保存，避免按新局处理。
2. 仅对 `SINGLE` 或 `CURRENT` 执行 `river.build(grid, _river_layout)`。在 `_persist_game_meta` 同时保存 `west_river = _river_layout != TownRiver.DRY` 和 `west_river_version = _river_layout`。下一次正常存档才固化判别结果。
3. 在 `_read_save_slot` 的已有结构检查通过后增加 `TownRiver.resolve_layout(candidate, metadata) == TownRiver.INVALID` 的拒绝分支。首页继续、加载页和镇内手动槽共用该检查，必须在安装快照前完成。预检不改候选档或当前镇。

隔离验收用 Godot 4.7.1 RC1、独立用户目录及关闭交互服务的副本。历史单河与双泉分别逐格比对 794 和 2268 格，全部一致。双泉两张河面网格及 107 个岸景实例缓冲一致。早期样本 `town-goods-ui-1459009.json` 的 7 栋建筑、480 个资源点和 41 号农场原址恢复，手动保存后写入版本 1，再载入成功。增加 (-45, 3) 道路的未标版手动槽恢复原路。另在两版共有河心放一段路，预检拒绝安装，当前档哈希与场景均未改变。旧河形的前台视觉验收和共享入口回归由主规划完成。

## 岸景精灵

沿用项目的[正交预渲染](../rule/prerender-camera-light.md)和[图片缩放规范](../rule/image-scaling-quality.md)。查阅共享工具库的 Forma、Blender 和精灵图制作条目后，考虑到叶片弯曲、花瓣起伏和石面断裂，用 Blender 直接制作六组可编辑模型。游戏只加载透明图集。母模、材质、形态键和光照保留在 [river-bank.blend](../../assets/source/blender/river/river-bank.blend)。

| 图集索引（从 0 开始） | 内容 | 动作 |
| --- | --- | --- |
| 0–15 | 浅金色芦花与棕色棒穗香蒲混生 | 根部固定，穗头随叶片轻摆 |
| 16–31 | 贴水短草 | 叶片各自弯曲回弹 |
| 32–47 | 睡莲 | 花叶起伏，向周围扩散小圈波纹 |
| 48–50 | 三组苔石 | 石身固定，水线碎浪沿当地流向拉开 |

[运行图集](../../assets/processed/main/water/river-bank.png)登记为 `main.water.river-bank`，768×672，8 列 7 行，单格 96×96，水线锚点为左上角起算的 (48, 60)。[岸景材质](../../src/world/river_bank.gdshader)按实例错开播放起点和速度，植物每轮 16 帧，每秒 7.5–10.5 帧。精灵按根部纵坐标排序，放进一个批次。检查时注意根部应在水线，穗头朝上，石头尾流向下游。

在仓库根目录使用 Blender 5.3 和带 Pillow 的 Python。直接编辑母模后，按以下顺序重新渲染并打包。第二步复用项目的透明边缘处理、分步 Lanczos 预缩放和局部纹理导入，只更新水网图集与对应清单项。

```powershell
& "$env:USERPROFILE/Apps/Blender/blender-5.3.0-windows-x64/blender.exe" --background assets/source/blender/river/river-bank.blend -a
python -B assets/source/blender/river/pack.py
python -B tools/audit_image_scale.py
```

[render.py](../../assets/source/blender/river/render.py) 可从原始几何参数重建并渲染。仅在需要重新生成母模时用 Blender 的 `--background --factory-startup --python-exit-code 1 --python assets/source/blender/river/render.py`，会覆盖同名工程。中间渲染帧保留在本机的 `frames/`。

## 实机与回归

2026-12-12 在 Godot 4.7.1 RC1 可见窗口中，从正式首页点击「开始新游戏」，确认镇名，经加载页进入小镇。使用独立预览存档。1980×1080 实机证据包括[12 秒无声录像](../../artifacts/screenshots/water-network-20261212/river.mp4)、[完整界面](../../artifacts/screenshots/water-network-20261212/town.png)、[双泉汇口](../../artifacts/screenshots/water-network-20261212/confluence.png)、[浅滩](../../artifacts/screenshots/water-network-20261212/shallows.png)和[地图南端](../../artifacts/screenshots/water-network-20261212/outlet.png)。录像临时隐藏界面，以 24 fps 采集 288 帧。

- 107 个岸景实例。固定相机于 (-510, -145)，缩放 1.5 倍，隐藏界面并暂停主场景逻辑，交替显隐西河五次。初版香蒲每帧绘制次数依次为 63、60、63、60、63。混生芦花版在另一个新镇测得 114、111、114、111、114。两次均新增 3 次绘制，未做多河道或低端设备压力测试。运行日志中有其他脚本的既有警告，未发现水网脚本或着色器错误。
- [水网专项](../../tools/smoke_town_river.gd) 20 项通过，覆盖河道和版本识别。2268 个水域格从支流泉眼连通至地图末行，测试路线绕行 128 个路径点。检查了禁建、道路、站位、480 个陆地资源点、重载一致和旧镇道路恢复。隔离工程接入版本判别后，另通过手动存档 59 项、存档恢复 127 项、小镇自动化 31 项。
- `smoke_game_save.gd`、`smoke_placement.gd`、`smoke_town_automation.gd` 均通过。放置测试主动触发写盘失败并核对回滚。固定种子 9173 的无河对照与原分布一致。有河时 88 个区域中 85 个符合紧凑条件，近郊仍有 15 个点，三种尺寸的数量为 76、178、226。封锁选址测试改为逐格占用候选点，避免测试障碍因跨水被整块拒绝。
- 在独立 `APPDATA` 和 `LOCALAPPDATA` 中，用项目的 Godot 控制台程序运行 `--headless --audio-driver Dummy --path . --quit-after 180 --script res://tools/smoke_town_river.gd`。其他三项替换脚本名即可。无窗口脚本只验证逻辑。图集缩放审计比例 0.5，结果 OK。同期全库有 134 项其他贴图违规。
- 本地 Godot_Docs 对应参考为 `classes/class_curve2d.rst`、`classes/class_arraymesh.rst`、`classes/class_multimesh.rst`、`tutorials/shaders/shader_reference/canvas_item_shader.rst` 和 `classes/class_astargrid2d.rst`。

## 长期规划

以下为建议次序，后续阶段尚未实现。里程碑入口见[开发计划](development-plan.md)。

| 阶段 | 设计方向 | 验收重点 |
| --- | --- | --- |
| 河网扩展前 | 保留无河旧镇和两版西河，统计桥梁对跨岸采集、运输路程的影响。 | 各版重载保持占地，只在完工桥面放通寻路。 |
| 湖泊与湿地 | 从一处入湖口和一处出湖口开始。湖心以缓慢风波为主，入口保留水流，浅岸复用水草、睡莲和苔石。 | 湖岸闭合，入湖处无土线，湖心无贯穿式流纹。孤岛资源不能引发反复派工。 |
| 海岸与河口 | 在[独立港口场景](port-scenario.md)试制潮线、斜向浪带和河口混色。港口专题负责可建码头边界，水网专题提供岸线和材质。 | 涨落先只影响视觉，码头占地与寻路稳定。远景平移缩放时不露接缝。 |
| 生态与性能 | 依据岸坡和水深分布装饰，拉远时减少微小水花，按可见水域测试分批绘制。 | 比较同机位开关水域的帧时间与绘制次数，复查近景根部、远景闪烁和读档一致性。 |

## 专题变更索引

<!-- project-memory:changes:start -->
<!-- project-memory:changes:end -->
