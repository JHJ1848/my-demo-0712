# 矿镇人形角色的 3D 预渲染工作流

新建、续做与复用均按[三维制作](static-modeling.md)逐步核验 Forma。下列 Blender 文件仅用于追溯旧资产，不构成切换工具的许可。动作运行时归[工人动作](worker-animation.md)。

旧工程目录为 [assets/source/blender/workers/](../../assets/source/blender/workers/)。男、女基础绑定分别保存在 `miner-humanoid-v1.blend` 和 `female-worker-humanoid-v1.blend`。编辑 60 fps 动作时打开 `miner-motion-60fps-eyes-1129.blend`，动作审阅工程为 `miner-motion-review-1126.blend`。两份动作工程通过同目录相对路径记录女工模型来源。

## 从三视图到动作库

男女工人现共用 Humanoid.v1 的 idle、walk 动作和固定相机。正常生成与读档按持久化 avatar_index 选择外观，奇数使用女性帧库。详见[女性工人绑定与验收](../change/prerender-sprites/2026-11-26-female-worker.md)。

当前工人已由修正虹膜的 Miner 人形骨架导出，生产参数见[统一相机与光照](../rule/prerender-camera-light.md)。正式入口已加载 52 张新帧，10 名工人的待机贴图在同一脚点连续换帧。[正式入口截图](../../artifacts/screenshots/worker-prerender-runtime.png)

1. 两张角色设定图各含正、侧、背正交视图。统一 A 姿势、肩肘膝高度、地面线与身高标尺，工具单独交付。用户用外接服务生成两款正式 GLB，每款回传可绑定网格、UV、贴图、单位、正面方向和使用授权。保留高模作为细节源，用关节处可弯折的低模绑定和烘焙法线。验收以游戏显示尺寸下的轮廓为准。
2. 保留一份可编辑的主骨架。根骨位于两脚之间地面，骨盆控制身体起伏。固定骨名、父子关系、局部轴、左右约定与绑定姿势。材质换色直接复用权重。服装或几何轮廓改变时，把新网格绑定同一骨架，转移权重后检查肩、肘、膝。帽子等刚性件可直接跟骨。
3. 手脚比例明显变化时，保留目标角色自己的绑定姿势。建立源骨与目标骨映射，对齐局部轴、身高和静止姿势，通过 IK 固定支撑脚和双手接触点，将结果烘焙到目标骨架。保留主动作供下次重烘，不修改主曲线迁就某个角色。参考 [Blender 蒙皮](https://docs.blender.org/manual/en/latest/modeling/modifiers/deform/armature.html) 与 [glTF 交付](https://docs.blender.org/manual/en/latest/addons/scene_gltf2.html)。

| 主动作 | 循环及检查点 |
| --- | --- |
| idle 待机 | 呼吸循环，双脚固定 |
| walk 行走 | 原地循环，左右脚着地各一次，步幅与游戏速度匹配 |
| run 奔跑 | 原地循环，保留腾空阶段，根骨无平移 |
| mine 挖掘 | 抬镐、击中、回收，镐头触点标记 impact |
| chop 砍伐 | 侧向挥斧，斧刃触点标记 impact |
| craft 制作 | 锁定台面高度，工具接触时标记 contact |
| research 研究 | 视线朝书桌，记录翻页或落笔时刻 |

每项保存一个命名 Action。主手挂工具柄原点，副手 IK 跟随柄上第二握点。事件保存为动作中的时间标记，导出时换算为采样帧号，驱动声音与特效。工作进度和资源结算仍归自动任务系统。

## 渲染与验收

固定正交相机、仰俯角、灯光、曝光、每米像素数和画布。绕竖轴旋转角色采方向，先验收一个方向再扩展。非对称工具按方向实拍。用地面根骨投影作全序列脚点，预留挥镐、腾空与帽檐的范围。逐帧独立裁切时同时记录裁切偏移。输出透明 PNG，循环末尾省略与首帧重复的采样，登记角色、动作、方向、帧率、脚点、事件、来源和显示尺寸。

正式接入沿用工人 Sprite2D 纹理序列，由任务状态选择动作。新帧使用导出脚点，腾空或工具低于脚底时按最低可见像素对齐会引入抖动。预览也可用 SpriteFrames，见本地 Godot_Docs 的 tutorials/2d/2d_sprite_animation.rst。正式资源遵循[图片缩放规则](../rule/image-scaling-quality.md)。

验收顺序为两款外形共用同一主动作 → 抽查支撑脚与握点 → 逐动作检查循环及事件 → 导出帧清单 → Godot 正式入口按目标分辨率检查脚点、方向和遮挡。占位模型验证导出机制，正式模型另验肩膝变形、穿模及七项动作。

### 3D预渲染角色工作流 v1

- 摘要: 共骨架、动作集与固定相机预渲染契约，正式模型待用户回传。
- 确认类型: legacy_flag
- 信任级别: trusted_project
- 价值评估: high
- 有效性: active
- 最近核验: 2026-11-24
- 复核日期: 未注明
- 替代关系: 无
- 关联记录: 无
- 关联API: 无
- 替代变更: 无
- 依赖记录: 无
- 证据草稿: .agents/project-memory/temp/LOOP-001/children/prerender-sprites/decisions.md, .agents/project-memory/temp/LOOP-001/children/prerender-sprites/evidence.md
- 路径摘要: 无
- 检索词: 无
- 归档授权: 调用方提供 --confirmed；运行时不验证用户确认 (legacy_flag)。。

#### 一、问题/需求

建立同类角色共用动作的3D预渲染工作流，不生成正式模型。

#### 二、原因分析

现有工人待机帧已采用共享底部中心锚点；正式GLB尚未提供。

#### 三、测试结果

用 Blender 的后台渲染模式运行 `blender -b --factory-startup --python-exit-code 1 -P tools/prerender-sample.py -- <空目录>`。输出目录是可用 Godot 打开的独立工程，包含四张透明帧和并排自动播放的 preview.tscn。两种占位外形共享一个两帧动作，均已完成渲染与资源导入。正式验收仍需两款外接 GLB、七项生产动作及前台观察。

#### 四、备注

固定相机、七项动作、工具握点和事件由专题文档定义；正式接入后需要前台截图。

## 功能与场景索引

<!-- project-memory:features:start -->
- [图片缩放与画质](../rule/image-scaling-quality.md) - 缩略图、mipmap、离线分档与审计
- [预渲染相机与光照](../rule/prerender-camera-light.md) - 正交投影、视角、灯位与脚点
<!-- project-memory:features:end -->

## 专题变更索引

<!-- project-memory:changes:start -->
- [女工模型与绑定](../change/prerender-sprites/2026-11-26-female-worker.md)
- [3D预渲染角色工作流归档](../change/prerender-sprites/2026-11-24_3d预渲染角色工作流.md) - 记录外接模型回传、共骨架动作与Blender到Godot的验收边界。
- [Blender 工人奔跑制作与视口跳帧排查](../change/prerender-sprites/2026-12-01_工人奔跑制作与视口跳帧排查.md) - 从当前绑定工程制作大步奔跑，验证交叉摆臂与触地，再用同一视口实测播放帧率。
<!-- project-memory:changes:end -->
