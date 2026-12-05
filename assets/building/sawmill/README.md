# 木材加工厂

沿用住宅与矿井的木框、浅灰石基和瓦片体量，采用生产建筑的蓝灰瓦顶。厂房内侧布置动力设备，外侧锯床沿 X 轴送料，+X 端设成板堆与高出地面的装卸台。木材由堆场进入夹持架，沿辊架经过圆锯。默认出板端朝屏幕右下，母模依次顺时针旋转 90° 得到其余三个朝向。相机和太阳始终锁在世界坐标。

## 接入

- `assets/processed/main/building/lumberjack{,-r90,-r180,-r270}.png` 为停机图。各自对应的 `-working.png` 为 2560×272 横排图集，每格 320×272。8 FPS，每秒循环一次。第 0 格与停机图像素相同。
- [sawmill.json](sawmill.json) 登记每向的地面原点和烟口中心。UV 以**单格完整画布左上**为 (0,0)，包含透明边距。所有状态与朝向共用地面原点 (160,175.66) px。运行时烟雾粒子应附着在对应行的 `smoke_uv`。
- [四向静帧](four-views.png) 和[四向工作循环](working.webp) 按默认、r90、r180、r270 从左到右、从上到下排列。`renders/` 保留 640×544 的静帧源。托盘两档使用默认方向单独预缩放。

离线核验中，每向都有 8 个不同的像素帧，8 帧的透明轮廓外接框在同一方向上恒定，各向地面原点也一致。按项目既有 160 px 基准等比宽度登记时，单格显示尺寸为 160×136，整条为 1280×136。旧审计常量按旧图的 160×116 计算；正式接入方需登记新图的显示尺寸，并在可见游戏中验证粒子与烟口对齐。

## 可编辑源与重建

Forma 的分件描述、GLB 和 Blender 母模位于 `assets/source/blender/sawmill/`。Blender 母模中 `rig_saw`、`rig_drive`、`rig_rear` 分别控制锯片、前飞轮与后带轮，`rig_feed` 控制原木和夹持架。时间轴 1–8 帧是工作循环，第 9 帧是闭合关键帧；第 1 帧对应停机。烟口标记名为 `FX | flue opening`。

制作使用本地 Forma 0.4.5、Blender 5.3.0 和 Pillow。Forma 分件采用独立场景，GLB 整组导出使用 `strict` 校验。Blender 固定正交相机 (+1, −1, +1)、白色太阳 (0, −1, +1)、强度 3 和角直径 12°。源帧按预乘透明 Lanczos 分步缩放。重建会更新同名母模与贴图，先保存手工修订。在仓库根目录使用以下命令，`$stage` 指向本次独立暂存目录。

```powershell
$src = 'assets/source/blender/sawmill'
python tools/model-sawmill.py
& $forma eval --strict --scene --out "$src/sawmill.glb" "$src/sawmill.forma"
& $blender -b --factory-startup --python-exit-code 1 -P tools/render-sawmill.py -- $stage
python tools/pack-sawmill.py $stage static
& $blender -b --factory-startup --python-exit-code 1 -P tools/render-sawmill.py -- $stage working
python tools/pack-sawmill.py $stage working
```
