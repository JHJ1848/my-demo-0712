# 女性工人绑定与验收

20261124002307_de997cc5.glb 的 37 个分件保留各自网格和材质。以男性绑定工程为输入，在副本中调整腿部骨位并生成归一化权重。女性工程保存为 Downloads/female-worker-humanoid-v1.blend，含 idle 与 walk。

导出双向待机和四向行走共 52 帧，沿用男性脚点、方向、画布和速度。尺寸审计 52 帧通过。独立打开工程后移动根骨，37 个分件全部随动。行走第 1 与第 8 帧间，21 个分件检测到顶点位移。

正式主场景生成 5 名女性和 5 名男性。存档后切换到读档场景，逐工人比对帧库一致。测试入口为 tools/verify-worker-appearances.gd。[读档后游戏截图](../../../artifacts/screenshots/female-worker-runtime.png)
