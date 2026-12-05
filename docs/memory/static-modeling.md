# 静态建模与 AI 工具选型

## 项目默认流程

用户只要说明要做什么，Agent 就主动完成下列选型与制作。以用户认可的矿车为范例，优先组合已经验证的工具。项目风格、可编辑性和最终显示效果决定取舍。

1. **查已有工作**。读取全局工具库索引、相关条目和案例。按任务检索 Skill、Plugin、MCP、开源工具及其本地入口。检查项目原画、旧模型、脚本、资产用途和目标尺寸。能复用的几何、材质、相机和检查步骤优先复用。区分文档参考、已安装和可实际调用。
2. **确定范围**。试作可按现有参考和明确标注的假设独立出样。正式建筑遵循[建筑制作流程](../rule/building-art-workflow.md)，先确认布局和选图，按工位、活动件、升级层拆分。Demo 不自动确定玩法、工位或升级方案。
3. **建模与检查**。建筑、硬表面道具和机械默认用 [Forma](https://github.com/wrong-nebula/forma/releases/tag/v0.4.5) MCP。先定尺度、朝向和大轮廓，再做重复件、倒角和细节。保留可编辑的建模描述。使用独立场景，保护已有会话内容。多件导出用 eval 的 strict=true、scene=true 和 out，同时生成 GLB 与预览。检查数量、边界、装配接触和运动余量。单件闭合检查不保证整机无穿插。批处理可用同版 CLI。
4. **Blender 精修**。回读 GLB，核对颜色空间、单位、法线和部件完整性。按用途分集合，给活动件设置轴心。处理木纹、磨损、材质、遮挡和光照。需要有机造型、骨骼、动作或已有 Blender 工程时直接使用相应工具，避免丢失原有数据。
5. **出图与复核**。按[项目相机与光照](../rule/prerender-camera-light.md)输出透明正交图。对照原画和目标尺寸检查剪影、亮暗、边缘、脚点及关键动作可读性，发现问题后迭代。展示视角另存。交付可编辑源、实际预览、使用过的工具和未验证项。可复用经验回填工具条目，项目决定留在这里。
6. **正式接入**。遵循[资产分层](../rule/asset-pipeline-architecture.md)、[画质](../rule/image-scaling-quality.md)和[运行时验收](../rule/runtime-acceptance.md)。在可见游戏窗口确认尺寸、遮挡、工位和状态。单独试作不改运行时清单。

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

### 矿车出井与整车起吊（当前动作 Demo）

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
