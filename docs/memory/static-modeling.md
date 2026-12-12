# 三维建模与预渲染（Forma 优先）

## 功能与场景索引

<!-- project-memory:features:start -->
- [图片缩放与画质](../rule/image-scaling-quality.md) - 缩略图、mipmap、离线分档与审计
- [建筑美术流程](../rule/building-art-workflow.md) - 母模、四向、四时代、货位与入口
- [预渲染相机与光照](../rule/prerender-camera-light.md) - 正交投影、视角、灯位与脚点
<!-- project-memory:features:end -->

专题 `static-modeling` 负责三维母模、分件、动作与精灵交付。简单任务直接用 Forma，复杂任务逐步核实能力。仅在确认具体步骤有缺口且用户同意后，该步骤才使用 Blender。工具变更沿用本专题，实际会话 ID 由项目会话索引维护。

## 项目默认流程

遵循[项目规则](../../AGENTS.md)。三维任务默认用 Forma，按步骤检查支持情况，能用 Forma 完成的步骤一律用 Forma。此规则涵盖角色、动作、材质、装配、灯光和出图，也适用于派单与旧资产迭代。下文的旧工程命令与性能对照仅用于复现历史结果。

1. **查已有工作**。读取全局工具库索引、相关条目和案例。按任务检索 Skill、Plugin、MCP、开源工具及其本地入口。检查项目原画、旧模型、脚本、资产用途和目标尺寸。能复用的几何、材质、相机和检查步骤优先复用。区分文档参考、已安装和可实际调用。
2. **确定范围**。试作可按现有参考和明确标注的假设独立出样。正式建筑遵循[建筑制作流程](../rule/building-art-workflow.md)，先确认布局和选图，按工位、活动件、升级层拆分。Demo 不自动确定玩法、工位或升级方案。
3. **建模与检查**。建筑、硬表面道具和机械默认用 [Forma](https://github.com/wrong-nebula/forma/releases/tag/v0.4.5) MCP。先定尺度、朝向和大轮廓，再做重复件、倒角和细节。保留可编辑的建模描述。使用独立场景，保护已有会话内容。多件导出用 eval 的 strict=true、scene=true 和 out，同时生成 GLB 与预览。检查数量、边界、装配接触和运动余量。单件闭合检查不保证整机无穿插。批处理可用同版 CLI。
4. **装配与精修**。优先在 Forma 中按功能分件，核对颜色空间、单位、法线、轴心、材质、遮挡和光照。若本机能力说明或最小实测确认某步无法完成，先列出该步、依据与影响范围，经用户确认后才可仅在该步使用 Blender。保留原始母模和可编辑的 Forma 源文件，不因已有 .blend 或旧脚本自动切换工具。
5. **出图与复核**。按[项目相机与光照](../rule/prerender-camera-light.md)输出透明正交图。对照原画和目标尺寸检查剪影、亮暗、边缘、脚点及关键动作可读性，发现问题后迭代。展示视角另存。交付可编辑源、实际预览、使用过的工具和未验证项。可复用经验回填工具条目，项目决定留在这里。
6. **正式接入**。遵循[资产分层](../rule/asset-pipeline-architecture.md)、[画质](../rule/image-scaling-quality.md)和[运行时验收](../rule/runtime-acceptance.md)。在可见游戏窗口确认尺寸、遮挡、工位和状态。单独试作不改运行时清单。

## 居民房与木材加工厂分件施工 · BUILD-IMPL-1212-25

[施工源](../../assets/source/forma/construction/)中 `mothers/` 固定十栋审阅版的两份 Forma 配方。用本机 Forma 0.4.5、Node.js、Python（NumPy、SciPy、Pillow）在该目录运行 `python -B render.py` 和 `python -B verify.py`。前者会重建施工源帧，附加 `--sample` 只出默认方向样帧并更新分件清单。临时现场由 `assembly.py` 生成，两个 JSON 记录地面和累计节点顺序。住宅先装壁炉、床桌和灯具，木材厂先装工作台、辊轴和飞轮。封墙后铺瓦，按高度从檐口向屋脊分批安装。

- `frames/{item-001|lumberjack}[-r90|-r180|-r270]/00.png…24.png` 每向 25 帧，交 02 按 5×5 行优先打包。00–05 按已送材料选状态，住宅从空到齐木，木材厂为空、少木、齐木、仅石、木石未齐、齐备。05 也是施工起点，06–23 共 18 步，施工期 `min(23,5+floor(19*p))`，24 仅在竣工后启用。24、36 工秒由玩法定义。
- 住宅 320×320 地面中心 (160,202.158)，木材厂 320×272 地面中心 (160,175.658)。保持各自正式图整帧定位。Forma 生成几何，离线软件投影按三角面深度计算遮挡、近似日照与接触阴影，仅同一可见件借用正式图表面颜色。2 倍预乘 Lanczos 缩小。24 直接复制正式图，独立完整模型投影只用于校验轮廓。
- [四向抽查](../../artifacts/screenshots/construction-art-1212/views.png) · [施工演示](../../artifacts/screenshots/construction-art-1212/assembly.gif) · [离线检查](../../artifacts/screenshots/construction-art-1212/measurements.json)。200 帧边界、相邻像素变化、正式末帧及木材厂工作首帧通过。演示速度仅供观察顺序。未做运行时导入和前台验收。

## 建筑精模与三维审阅

2026-12-12，先看三维装配和动作，待用户确认后再出精灵图。已将检查方法写入[建筑制作流程](../rule/building-art-workflow.md)。[离线审阅页](../../artifacts/screenshots/model-review/review.html)支持拖动旋转、缩放、右键平移、动作时间轴、整装、拆顶、内构、日光与暮色。H 隐藏界面，空格暂停。另有[母模包](../../artifacts/screenshots/model-review/assemblies.zip)、[全组总览](../../artifacts/screenshots/model-review/overview.png)和[十座内构](../../artifacts/screenshots/model-review/inside.png)。

已对用户给出的 rainy-corner.html 做隔离观察和代码检查。正面可透过玻璃看到分层陈列，转到侧后方仍有电缆、机组和花槽，灯下与背光面明暗分区。反射按相机变化与时间间隔更新，另有亮部合成。矿镇借鉴可绕看的实物陈设、分材质光泽、功能照明和局部动态，保留矿镇时代、日照、屋色与材质语言。未引入便利店题材、雨景或整场动态反射。

对原有 35 份 Blender 工程做只读场景统计，含动作、旧版、合并展示和着色副本。按功能归并为 16 个审阅项，统计文件为 `assets/source/forma/model-review/stage/inventory.json`。水车展示一轴连续转动，木石桥各一段双桥头实拼，河岸为六组植被石块，男女工为基础网格顶点采样色。后六项用于对照，未重制工人动作、河岸或水利资产。旧矿井和矿车以最近一次分篮方案为基线。

| 试作 | 本轮装配与动作 | 下一轮重点 |
| --- | --- | --- |
| 矿井 | 装货篮独立起吊，轨道层上设备件、调度阁楼、侧窗和检修梯 | 侧翻卸料与下层净空 |
| 任务广场 | 沿用招募和金库，补档案、账桌、钱币及摆钟铃体 | 高等级塔楼内部、库存分层 |
| 居民房 | 去除实心内核，门扇绕铰链转动，床、书桌、壁炉和烟道分件 | 门廊净空与窗后可读性 |
| 锯木厂 | 锯片、传动轮同相位，送料架独立，木工台和料架入室 | 切缝与出料衔接 |
| 炼钢厂 | 炉砖、炉箍、炭箱、铸模和枢轴落锤 | 炉料流向与工位间距 |
| 工作坊 | 染料架、织台、线轴与压机，螺杆每转位移 0.271 | 导向套与压板接触 |
| 市场 | 遮棚桁架、分果格、后场货架、账桌，天平两侧秤盘随梁升降 | 过道与秤盘净空 |
| 农场 | 育苗台、种罐、畦边、风轮偏心销联动泵杆 | 水槽出水和作物差异 |
| 牧场 | 双畜栏、草垫、水桶、草捆与羊只低头 | 羊毛形态与采食距离 |
| 厨房 | 备料、储物、炉灶和锅沿，汤勺绕锅心转动 | 炉膛与烟道连续性 |

复现入口在[model-review](../../assets/source/forma/model-review/)。复用同级 mine-transfer 的 stage/mine.forma 和 tracks.json、town-civic/finish 两份 Forma 源、waterworks/stage、原锯木厂及 town-six 生成器。在项目根执行 `python assets/source/forma/model-review/build.py`，然后执行同目录 `check_motion.py`。Forma CLI strict 生成零件，rig.py 给 GLB 编排父子节点、轴心和运动轨道。每座保留 .forma、带动画的 .glb 和 assemblies.json。重建会覆盖本机试作目录，手改先另存。

审阅页另需 Python NumPy、SciPy 和 Three.js 0.160.1。用 Blender 后台加 `--disable-autoexec` 执行 inventory.py 只读检查原工程。将 three 包的 build/three.min.js 与 LICENSE 保留在 `artifacts/screenshots/model-review/package/` 下，执行 gallery.py，再用安装了 Playwright 和 Chrome 的环境执行 verify.py。审阅页的程序木纹、矿物斑驳、灯光和屏幕空间接触阴影属于浏览器着色，GLB 保留几何、基础材质和动作。

10 份 GLB 通过 glTF Validator。逐个检查 97 个采样点的闭环和数值，并对提篮、秤盘、泵杆、螺杆与锯轮检查联动。网页抽查 16 项、十座内构、明暗切换与时间轴。尚未完成逐件碰撞和全工序仿真、四级逐层拆装与用户美术验收。未生成新精灵图，未替换正式游戏资源。

## 水车与木石桥 · HYDRO-ART-1212

[Forma 水利源](../../assets/source/forma/waterworks/)按地图 +X 右下、+Y 左下建模，单格投影 32×18.475。依次运行 `python model.py`、`& $blender -b --factory-startup --python-exit-code 1 -P render.py --` 和 `python pack.py $godot`（在该源目录执行）。Forma 生成固定件及 16 相位的轮体、水花，Blender 仅做程序着色和正交出图。中间母模保存在本机 `stage/`。

- [正式贴图](../../assets/processed/main/waterworks/)共 12 张，显示比例 0.5。水车 xp/xm/yp/ym 从水格指向干岸，单格 256×256、锚点 (128,176)，4×4 行优先、10 FPS，投影宽 80.75–81.5 世界像素。木石桥面和两岸桥头各分 x/y 两轴，96×128、锚点 (48,64)，按屏幕 Y 由小到大拼接。浅渠由场景按路径绘制。
- [显示尺寸试拼](../../artifacts/screenshots/waterworks-art/display.gif)检查两轴桥面连续性和水轮动作。隔离 Godot 导入回读 12 张尺寸及 mipmap，缩放审计均为 OK。导入参考本地 Godot_Docs 的 `tutorials/assets_pipeline/importing_images.rst`。河岸衔接、人物遮挡仍需可见游戏验收。

## 任务广场与居民房试作 · 2026-12-12

采用[建筑制作流程](../rule/building-art-workflow.md)的四时代和库存分层。用户选定前场分货、后场招募，中央通道接 +X。广场 15×15，居民房 5×5，同一地图比例。旧 `town-square` 和四张 `item-001` PNG 均保留。正式接入前须核实旧档扩建空间和系统建筑升级限制，不能把建筑等级与最高五级的城镇经验混用。

- [可编辑源](../../assets/source/forma/town-civic/)包含参数化脚本、Forma 分件、GLB、中间帧与独立精灵。Forma 0.4.5 MCP 验证实体，CLI 严格导出主基地 1,369 件和民宅 764 件。姿态和材质都在 Forma 完成。其内置等轴视角与项目不符，用户仅批准本次用 Blender 5.3 后台出图。
- 蓝瓦大厅、告示、金库、空货位常驻。木材期叠钟楼和雨棚，石材期加柱脚及地面铺装，铁器期加齿轮钟、金属箍和加固件。四级无须重做货堆和旗帜。红瓦居民房按地图顺时针输出四向 320×320，地面中心 (160, 202.16)，投影宽约 284。
- [广场坐标表](../../assets/source/forma/town-civic/sprites/layout.json)使用 960×960 画布，地面中心 (480, 606.48)，宽约 852。地坪和铺装在人物下方，大厅、告示、货位分开。四列三行库存图集按木、石、箱排列，每格 192×160。旗帜为八列 160×144、8 FPS。实际升级需按当前等级显示增量，与库存独立。
- [通行布局](../../src/world/task_plaza_layout.gd)维护障碍矩形。局部格原点在北角，模型 +X 对应地图 +X，模型 −Y 对应地图 +Y。铺地 134 格可走，实体和预留货位 91 格不可走。柜台前可用 (10, 7)，中心 (7, 7) 在建筑内。原正式 10×10 建筑的出生、寻路、存档和遮挡不能照搬。
- [交互试作](../../artifacts/screenshots/town-civic/review.html)可检查四时代、四向、空满仓及通行格。[同尺度对照](../../artifacts/screenshots/town-civic/scale.png)、[分级图](../../artifacts/screenshots/town-civic/eras.png)、[库存动画](../../artifacts/screenshots/town-civic/stock.gif)供复核。隔离 Godot 导入解码 13 张图，尺寸和 mipmap 通过。全部纹理按 RGBA8 含 mipmap 约 10.28 MiB，未测正式游戏帧耗。分层重组与整模重渲因阴影和降噪存在小幅差异。

复现时在该源目录运行 `python build.py task-plaza` 和 `python build.py residence`，可加 `--roof RRGGBB` 重生成配色。每次重新出图前按项目规则确认工具能力和 Blender 授权。此次依次以 `blender -b --factory-startup --python-exit-code 1 -P render.py -- 模式` 运行 `plaza`、`layers`、`stock`、`residence`，随后执行 `python pack.py` 和 `python verify.py <Godot控制台程序路径>`。这些脚本只更新试作文件，不发布正式资源。

### 半写实材质与局部动作试作

沿用上述占地和通行格。用户批准本轮用 Blender 做程序材质和出图。Forma 0.4.5 的 `spec` 和 `spec --topic uv` 支持材质参数和 UV 展开，未提供此处所需的程序纹理与凹凸节点。新增屋面、构件、灯笼、旗帜和钟针姿态由 Forma 创建。GLB 保存基础材料，带节点的材质在单独的渲染工程中。

- [材质脚本](../../assets/source/forma/town-civic/finishes.py)按部件材质名、尺寸和长轴区分用途。沿梁柱长轴拉伸木纹，油漆层局部露木底，错缝砖墙压低灰缝，粉饰以细颗粒表现，石砖和板瓦分别控制色差、粗糙度与凹凸。窗玻璃用低粗糙度、局部透射、斜向亮带和室内暖色。复用新模型时先核实材质命名，避免同色食物、屋顶和墙体共用错误表面。
- [独立预览](../../artifacts/screenshots/town-finish/review.html)支持上一版和半写实版切换。[十座建筑的渲染工程与精灵](../../assets/source/forma/town-civic/finish/)单独存放。主基地和居民房分别为 1,552、772 个 Forma 分件和姿态实例。主基地吊灯 16 帧、8 FPS、64×84，铁器时代钟针 12 帧、2 FPS、52×56，连续曲面旗帜 8 帧、8 FPS。钟针为装饰循环，不读取游戏时间。库存和通行交互沿用试作逻辑。
- [旧建筑材质样片](../../artifacts/screenshots/town-finish/heritage.png)涵盖矿井、伐木场、炼钢厂、厨房、农场、牧场、工作坊和市场。各保留单独的着色工程与一帧透明样片，未批量替换旧四向或工作图集。原工程只读。试作未修改正式项目引用或升级规则。
- 复现时保留上一版预览及精灵，两个 `build.py` 命令加 `--finish`。按上面的 Blender 命令对 `render.py` 运行 `plaza`、`layers`、`stock`、`ornaments`、`proof` 和 `residence`，每个模式名后加 `--finish`。旧建筑用 `blender -b --factory-startup --python-exit-code 1 -P render-heritage.py --` 后运行 `python gallery.py`。最后用 `python pack.py --finish` 和 `python verify.py <Godot控制台程序路径> --finish` 验证。新主基地与民宅共 15 张纹理，RGBA8 含 mipmap 估算约 10.91 MiB，未测游戏实机帧耗。

## 矿井外观 Demo · 2026-12-05

项目内未找到可续改的矿井三维母模。本次按[井架参考图](../../assets/building/underground-mine/reference.png)重建，采用蓝灰瓦、木井架、侧轮、卷筒和吊斗。保留线上使用的红瓦矿井图。两套外观的取舍、矿车与吊斗的作业关系、升级方案均未定案。

- [Forma 源](../../assets/source/blender/underground-mine-demo/mine.forma)按名称前缀区分九组。整组导出后，由[Blender 制作脚本](../../assets/source/blender/underground-mine-demo/render.py)整理集合、轴心、程序材质和相机。实际渲染以 Blender 工程为准，GLB 保存基础色。
- 本机母模在 `assets/source/blender/underground-mine-demo/mine.blend`。预览在 `artifacts/screenshots/underground-mine-demo/`。mine.png 为项目视角，small.png 为直接渲染的 160 像素辨识度检查，reference-view.png 仅供造型比对。
- 共 896 件。将侧轮外移以避开屋檐，补足侧撑落脚处和地表碎石，收窄矿道衬墙以消除外墙穿插。保持项目灯位，用少量材质自发光提亮阴影。主视图的地面原点约在画布左上起算的 (50%, 68.48%)。静态母模另有下述动作试作，吊运净空、三级拆分和游戏验收仍待完成。

复现时从项目根使用下面的 PowerShell 命令。将两个可执行文件变量设为本机工具库登记的路径。先另存手工修改，重建会写入同名工程与预览。

```powershell
$src = 'assets/source/blender/underground-mine-demo'
$out = 'artifacts/screenshots/underground-mine-demo'
New-Item -ItemType Directory -Force $out | Out-Null
& $forma eval --strict --scene --out "$out/mine.glb" --render "$out/native.png" --view iso "$src/mine.forma"
& $blender -b --factory-startup --python-exit-code 1 -P "$src/render.py" -- $out
```

### 矿车进出与独立装货篮（当前动作试作，2026-12-12）

空车携空篮入洞，在遮挡区装矿，满载出井停车。固定卷扬机收放绳，夹爪扣住提梁，只提装货篮。篮体绕耳轴侧翻至收料槽，回正落座后松爪收绳。水平位移归车架，轮轴按行程滚动。空闲为车停在井口、篮中无矿。矿石落槽为视觉演示，未接库存。

[源目录](../../assets/source/forma/mine-transfer/)内依次运行 `python model.py`、`& $blender -b --factory-startup --python-exit-code 1 -P render.py --` 和 `python pack.py`。复用相邻共享库的 `examples/mine-cart/mine-cart.forma` 及原矿井井架。Forma CLI 分件，motion.py 给导出的 GLB 分组写运动轨道，Blender 仅负责着色和正交输出。重建前另存手工修改。

本机 `stage/mine-transfer.glb` 和 `stage/mine-transfer.blend` 可编辑。[预览及图集包](../../artifacts/screenshots/mine-transfer/mine-transfer.zip)为 +X 单向，320×320、脚点 (160,219.3)，12 列 8 行、12 FPS、96 帧共 8 秒。已校验底盘停靠、轮轴、吊绳、落矿范围和首尾闭环。保留旧作和正式游戏资产，未切换运行时资源。

### 矿车出井与整车起吊（旧版对照）

复用矿井的轨道、卷扬机和共享工具库的矿车母模。在 Blender 中将轨道延伸进洞，按轨距调整车宽，增加吊架和夹爪。矿车、车轮和矿石全程保留，靠洞口遮挡进出。按实际网格中心匹配前后轴，逐帧检查四轮相对车身的位置，避免静止时装配正确、滚动后偏轴。

- 可编辑工程 `mine-cart-motion.blend` 默认循环工作段。空闲为第 1–16 帧，无工人，车在洞内，空夹爪轻摆。工作为第 17–80 帧。矿车沿轨驶出，到位停车，夹爪下降并锁住吊架，卷扬机提升整车，短暂停留后落轨、松爪、收绳，矿车退回。车轮只随沿轨位移转动。为演示循环保留原载荷，未做卸矿、工人或游戏接入。
- `artifacts/screenshots/underground-mine-demo/cart-motion/` 下的 `mine-sprites.zip` 包含透明合图、两张独立图集、JSON 和左右对照 GIF。每格 320×320，10 FPS，固定地面锚点。合图 8 列 10 行，按行读取，前两行空闲，后八行工作。
- 沿用上方变量。仅重新生成工程时需要相邻工具库的矿车源文件。执行前另存手工改动。

```powershell
& $blender -b --factory-startup "$src/mine.blend" --python-exit-code 1 -P "$src/cart-motion.py" -- "../art-reference/examples/mine-cart/mine-cart.blend" "$out/cart-motion"
python "$src/pack-motion.py" "$out/cart-motion" --cart
```

### 初版吊斗动作（保留对照）

独立工程 `mine-motion.blend` 保留静态原件。时间轴 1–32 帧为空闲，空斗轻摆，轮轴静止。33–64 帧为工作，侧轮与卷筒同轴转动，装矿吊斗随收放绳升降。两个循环均为 10 FPS，不含工人、装卸或产量逻辑。默认预览范围为工作段。

沿用上面的变量，运行[动作制作](../../assets/source/blender/underground-mine-demo/animate.py)和[打包脚本](../../assets/source/blender/underground-mine-demo/pack-motion.py)。重建会覆盖动作工程和同名预览。

```powershell
& $blender -b --factory-startup "$src/mine.blend" --python-exit-code 1 -P "$src/animate.py" -- "$out/motion"
python "$src/pack-motion.py" "$out/motion"
```

合图 mine-actions.png 为 8 列 8 行，按行从左至右读取，上半空闲、下半工作。每格 320×320，地面锚点相对左上角约 (160,219)。同目录含独立图集、播放参数和预览动图。维持固定画布，禁止逐帧紧裁导致建筑跳动。

## 六座生产建筑的 Blender 试作 · 2026-12-06

打开 `assets/source/blender/town-six/town-gallery.blend`，在时间轴按空格同时查看六组动作。总览是独立副本，修改单体后需重新生成。各单体同目录，按下表文件名打开。第 1 帧是静止待机，第 2–25 帧为循环工作动作，第 26 帧仅用于闭合曲线。

| 位置 | 工程 | 本轮布局和工作动作 |
| --- | --- | --- |
| 上左 | foundry.blend | 炼钢厂，左侧煤和矿石、右侧炉膛，前院锻锤敲击热铁，旁边堆放铁锭 |
| 上中 | market.blend | 市场，条纹棚下陈列商品，前柜用双盘秤称重，柜面放金币 |
| 上右 | workshop.blend | 工作坊，羊毛筐、布卷、皮料和木板围绕手动螺杆压机，旋柄带动压板 |
| 下左 | farm.blend | 农场，后侧风车转动，前侧排列麦畦、菜畦和水槽 |
| 下中 | ranch.blend | 牧场，羊在围栏内先后低头进食，草捆放在棚边 |
| 下右 | kitchen.blend | 厨房，左侧备料，右侧锅灶，长柄勺沿锅内搅动 |

本轮只试作基础外观和代表动作，不含工人、完整生产物流、升级分层或运行时接入。布局与设备是展示假设。四级设想尚未落实到模型。沿用矿井的碎石底座、木纹材质、正交方向和日光。Forma CLI 批量生成分件，Blender 继续处理有机形状、转轴、材质和动画。

输出在 `artifacts/screenshots/town-six/`。总览 PNG 和 GIF、独立工程包、精灵图包均可重新生成。每座含静止待机和 6 列 4 行的透明工作图集，单格 320×320，10 FPS，地面原点距左上角约 (160,202.16)。以下命令从项目根执行，重建前另存手工修改。仅需重渲染已编辑工程时跳过前两条制作命令。

```powershell
$src = 'assets/source/blender/town-six'
$out = 'artifacts/screenshots/town-six'
$blender = "$HOME/Apps/Blender/blender-5.3.0-windows-x64/blender.exe"
python "$src/build.py" $out
& $blender -b --factory-startup --python-exit-code 1 -P "$src/render.py" -- $out study
& $blender -b --factory-startup --python-exit-code 1 -P "$src/render.py" -- $out animate
& $blender -b --factory-startup --python-exit-code 1 -P "$src/gallery.py"
python "$src/pack.py" $out
```

### 六座建筑的四向游戏贴图

单体工程是母模。独立总览和初版 Demo 保留原始朝向，对应地图 r90。正式贴图以门或摊位朝地图 +X（画面右下）为默认方向。保持相机和太阳固定，整体绕 Z 轴转 90°、0°、−90°、−180°，分别输出默认、r90、r180、r270。背向工位有真实遮挡。

市场 r270 的秤被棚布完全挡住，方向渲染脚本额外让后侧 11 片棚沿绕缝线轻摆，保持静帧不变。这段补充动作仅存在于该视角的渲染脚本。厨房和牧场背面的勺柄、羊头动作可见范围较小。底座主体按 Alpha ≥ 8 测得宽 284 像素，含极淡的滤波边缘宽 288 像素。

- 目录为 `assets/processed/main/building/`。文件名用 farm、kitchen、foundry、market、workshop、ranch，加可选方向后缀和可选 `-working` 后缀。静帧与工作首帧对齐。工作图集 1920×1280，逐行播放 24 帧，10 FPS。单格 320×320，地面中心 (160,202.16)，可见底座约宽 284 像素。对齐占地时按底座宽度换算。
- 480 像素透明渲染保留在母模旁的 `directions/`，可重建。对预乘颜色做 Lanczos 缩放，再逐格扩展透明边缘颜色。仅相同姿势共享渲染结果。使用独立临时 Godot 项目按同一资源路径导入，回读尺寸和 Mipmap，仅同步相应纹理的导入描述和缓存。游戏逻辑、清单、缩略图及游戏内验收由接入专题负责。
- 方向对照在 `artifacts/screenshots/town-six/directions-still.png` 和 `directions-work.gif`。列按地图顺时针排列，行按上述文件名顺序排列。下列命令使用上文变量。默认从母模重渲染全部方向。只有在初版逐帧图和当前母模一致时，才可在两条 Blender 命令末尾追加 `reuse-demo` 复用 r90。

```powershell
$engine = 'C:/Dev/etc/Godot_v4.7.1-rc1_mono_win64/Godot_v4.7.1-rc1_mono_win64_console.exe'
& $blender -b --factory-startup --python-exit-code 1 -P "$src/directions.py" -- still
python "$src/publish.py" still $engine
& $blender -b --factory-startup --python-exit-code 1 -P "$src/directions.py" -- work
python "$src/publish.py" work $engine
python tools/audit_image_scale.py
```

## 本机对照

Windows x64，i5-12600KF，Blender 5.3.0 出厂设置后台模式，Forma 0.4.5 原生优化构建。同一块 4 × 2 × 0.4 板件，用半径 0.5、32 边圆柱贯穿中心并导出 GLB。各预热一次，取中位数。

| 指标 | Blender | Forma |
| --- | ---: | ---: |
| 新进程建模、导出至退出，交替测 7 次 | 991.44 ms | 16.37 ms |
| 新进程峰值工作集采样 | 182.53 MiB | 4.85 MiB |
| 保持进程，重复建模和导出 10 次 | 29.06 ms | 1.59 ms |

新进程测试保留系统文件缓存，Blender 耗时范围 877–1728 ms。常驻对比为 Blender 内部 Python 计时与 Forma MCP 往返计时。内存只采样主进程，可能漏掉末尾峰值。结果仅代表此板件。

Blender 回读自身、Forma CLI 和 MCP 三份 GLB，合并重合顶点后均为 144 个三角面，尺寸一致、体积约 2.887856，封闭流形且欧拉特征数为 0。未验证复杂材质、骨骼或游戏内表现。

## AI 调用

Forma 示例为 `plate = box(4,2,0.4) | cut(cyl(0.5,1,segs=32))`。MCP 暴露 eval、inspect、tx、export。实测能在拼写错误时建议正确函数，修正后返回包围盒、体积和拓扑，inspect 检查通过。适合自动迭代。尚无多模型成功率、Token 费用或复杂资产质量的本地对照。
