# 道路系统重构：单一布设对象 + 四邻居 autotile

日期：2026-07-17/18 · 专题：main-scenario · 状态：r2 修正版已验收

## 目标与契约

- 道路为单一布设对象：逐格（1m = 1 格）铺/拆，按四邻居连通状态自动选贴图（autotile）。
- 只用 5 张贴图（`assets/processed/main/road/`）：`item-001` 直行、`item-004` 转弯、`item-007` 三叉、`item-011` 十字、`item-012` 路尽头。
- 朝向只允许 `flip_h` / `flip_v` 组合；禁止 `Sprite2D.rotation = PI/2`（2:1 等距下格空间 90° 旋转不是屏幕刚体变换）。
- 道路经 `BuildGrid.place(cell, Vector2i.ONE, {"kind": "road"})` 占格；r2 起与建筑**双向互斥**。

## 实现（r2 终版）

`src/world/road_network.gd`（RefCounted，`main.gd` 持有实例）：

- `_road_cells`（Vector2i -> Sprite2D）；`place_road / remove_road / has_road / resolve`；place/remove 后刷新本格与四邻居。
- 位掩码 E=1,W=2,S=4,N=8；16 项掩码表 → 片型 + flip + 每片型独立 scale + 锚点。
- `resolve(cell)` 返回 `{texture, flip_h, flip_v, scale, position}`，预览与落子共用同一解析。
- 每片型独立均匀缩放：包围盒 ≈ 1 格菱形（32×16px），`min(32/w, 16/h)` 故不外溢：
  SCALE_STRAIGHT=16/72≈0.222（25.1×16）、SCALE_CORNER=16/124≈0.129（15.7×16）、
  SCALE_T=16/137≈0.117（20.9×16）、SCALE_CROSS=16/111≈0.144（23.9×16）、SCALE_END=16/82≈0.195（20.1×16）。
- 锚点：路尽头以开口中心（texture(44,80)）锚到连接方向的共享边中点（目标 (±8,±4)），其余片型以贴图中心锚格中心；锚移经 `position` 施加（`offset` 会改变 flip 镜像轴，禁用）。
- `_init` 开启 `road_layer.y_sort_enabled`：屏幕下方格的道路压住上方格。

`src/main.gd`：

- HUD「道路」页签 → 道路模式（1×1 半透明预览逐帧 `resolve`）；左键铺路、右键拆路、Esc 退出；与建造/移动模式互斥（`_select_building` / `_begin_selected_building_move` / `_exit_build_mode` 复位 `_road_mode` 与 preview flip）。右键删除先判道路格再走原建筑逻辑。
- 启动布局（在建筑与基地占地登记之后布设，冲突格 `place_road` 返回 false 静默跳过）：
  - y=±10 两行 x∈[-18,18]；x=±12 两列 y∈[-11,11]（伸出 1 格，交叉处成十字路口）。
    注：派发原文为两列 y∈[-8,8]，但那样与两行不相交、无法产生十字路口；按意图延长为 [-11,11]。
  - y=x 对角线改为阶梯线（(-8,-8) 起交替 +x/+y 步进至 (8,8)）：原对角逐格在四邻居逻辑下全是孤立格，是"自动贴图看起来没生效"的主因；穿越基地 5×5 的格子静默跳过，基地边界自然形成路尽头。
  - 启动建筑 20 处全部 `grid.place(origin, footprint, {"kind":"building","authored":true})` 登记占地（双向互斥），不进 `_placed_buildings`（保持不可选中/删除）；与道路线重叠的 4 个点位微调避开：(-10,-9)→(-10,-14)、(8,-10)→(13,-9)、(10,7)→(14,11)、(-10,8)→(-10,13)。
- `src/ui/hud_controller.gd` 未改动（现行 `_dispatch_action` 已把页签名作为 action 转发）。

## 标定结论（运行时截图实测）

基准朝向（原图连接关系；引擎内加载贴图 PCA 主轴与源图一致）：

- `item-001` 直行：连接 **S↔N**（屏幕左下↔右上，/ 轴，斜率 -0.47）；`flip_h` → E↔W 轴。
- `item-004` 转弯：连接 **E+N**（开口朝屏幕右）；`flip_h` → S+W（开口朝屏幕左）。
- `item-007` 三叉：连接 **E+W+S**，缺口朝 N；flip 组合覆盖全部 4 个缺口。
- `item-011` 十字：四向对称，无需 flip。
- `item-012` 路尽头：开口朝 **S**、圆头封口朝 N；flip 组合覆盖全部 4 向。

几何限制（契约遗留）：identity/flip_h/flip_v/flip_h+flip_v 构成 Klein 群，转弯 4 朝向分裂为 {{E,N},{S,W}} 与 {{E,S},{W,N}} 两条轨道——单张转弯贴图只能精确覆盖 2 朝向。mask 5（E|S）与 mask 10（W|N）以最近朝向兜底（分别用 E+N / S+W，接通一侧）。其余片型完整覆盖。手绘贴图出射角（≈-0.19）与网格轴（±0.5）不完全一致，连接端点与共享边中点存在 ≤4px 固有偏差，相邻片端点互探形成连续衔接。

## 验证记录（本机并发环境问题与解法）

- godot-mcp 的 MCP server 只能驱动自己 spawn 的进程；交互端口 9090 硬编码独占，任务期间另一会话反复占用。解法：Python 直连游戏内 `McpInteractionServer`（127.0.0.1:9090，换行 JSON `{"command","params","id"}`，`.scratch/game_client.py`），实例生命周期由 bash 自持；`eval` 返回值经代码末尾 `return <expr>` 取得；多行 eval 代码块会与包装器产生 tab/空格混排解析错误，一律用单行语句。
- GDScript 字典字面量中常量标识符键会被求值（`{BIT_E: ...}` ≡ `{1: ...}`），掩码表键无 StringName 陷阱（`.scratch/dictkeys.gd` 实证）。
- 相机 `max_zoom=2.0`；`configure_grid` 的 map_rect 按 cell_size=16 计算（y∈[-2400,2400]），聚焦测试区不受钳制。

## 验收数据（r2）

- `Godot_v4.7-stable_win64_console.exe --headless --path . --quit`：退出码 0，主场景正常加载。
- godot-mcp `validate_script`：`src/world/road_network.gd`、`src/main.gd` 均 valid, 0 errors。
- 启动即截图（无任何操作）：路网连续，两行两列交叉处呈十字路口，阶梯线绕开基地（`road-r2-startup-1280x720.png`）。
- 交互实证（道路页签 → game_click 逐格布设，`road-r2-click-*.png`）：
  - 连点 3 格成直线：中间格 `item-001` 直行、两端 `item-012` 路尽头（eval 确认 + 截图）。
  - L 弯：拐角格 `item-004`；T 叉：`item-007`；十字：`item-011`（eval 确认 + 截图）。
  - 右键拆掉中间格：相邻格自动重解析（十字→三叉、端部→路尽头），截图 + eval 确认。
- 双向互斥：`place_road` 到启动建筑格 → false；`can_place` 建筑到道路格 → false；建造模式点击道路格 → 拒绝提示「当前位置不可放置」（`road-r2-mutual-reject.png`）。
- y-sort：上下相邻道路格，下方格 sprite 压住上方格（`road-r2-ysort.png`）。
- 性能：draw calls 131–195；FPS 203（前台）/ 25–32（窗口被遮挡时限帧，非游戏负载）。
- 错误：游戏代码 0 错误（日志中 2 条 SCRIPT ERROR 为验收 eval 脚本自身的 tab/空格混排，非游戏代码）；`mcp_interaction_server.gd` 既有告警忽略。

## 遗留问题

- mask 5 / mask 10 转弯兜底（几何限制，见上）；如需消除：新增反向转弯贴图，或特批 rotation+各向异性 scale。
- 装饰/角色仍是纯 sprite 不进 grid（既有技术债，不在本任务范围）。
- 道路片较窄（横截面 4–7px 不等，各片型路宽不完全一致）：贴图非精确等距绘制所致，当前视觉可接受；如需统一路宽，应按路宽而非包围盒标定缩放并允许部分片型外溢。
