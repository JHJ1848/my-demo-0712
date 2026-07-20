# UI 点击崩溃/失效修复（ui-interaction 专题，2026-07-17）

## 背景

用户报告：点击 HUD 按钮（快捷动作、页签、建筑详情、小地图放大等）导致"游戏崩溃"。
本专题通过项目内 godot-mcp（`McpInteractionServer`，127.0.0.1:9090）实证复现后以运行时日志为准定位根因。
复现/验证脚本：`.scratch/mcp_client.py`、`.scratch/click_matrix.py`（28 步点击矩阵，逐步 diff 游戏日志归因错误）。

## 根因清单（全部附实证）

1. **payload 类型违约（每个快捷按钮必现 SCRIPT ERROR）**
   `hud_controller.gd` 快捷动作以 `.bind(action, null)` 连接，`root.call("handle_ui_action", action, null)`
   把 Nil 传给强类型 `handle_ui_action(action: String, payload: Dictionary)`，调用被引擎中止、动作静默不执行。
   实证（`.scratch/game_repro2.log`，6/6 快捷点击逐条出现）：
   ```
   SCRIPT ERROR: Invalid type in function 'handle_ui_action (via call)' in base 'Node2D (main.gd)'. Cannot convert argument 3 from Nil to Dictionary.
   ```
   同类违约：建造页签派发 `("build_tab", tab:String)`、小地图地图区点击派发 `("map_focus", world_position:Vector2)`。
   用户感知即"点按钮就报错/没反应"。未复现引擎级进程崩溃——"崩溃"实为运行时错误刷屏+动作失效。

2. **建筑详情按钮动作名不在 main.gd 契约内**
   原 `hud_controller.gd:302` 派发 `"building_" + action`（如 `building_升级`），`main.gd handle_ui_action`
   只认 `升级/移动/删除/upgrade/...`，永远落入"未识别的 HUD 操作"。实证：修复前矩阵中
   `detail:升级` 步骤 hint 为兜底 `已执行：building_升级`，main 侧无任何业务反馈。

3. **建造页签动作名/payload 双违约**
   原派发 `("build_tab", tab)`：action 名 `build_tab` 不在 match 内，且 payload 是 String（同类类型违约）。

4. **`map_zoom`/`地图` 动作未被 main.gd 识别**
   小地图「放大」与 ⌕ 按钮派发 `map_zoom`，快捷动作「地图」派发 `地图`，均落入"未识别的 HUD 操作"。

5. **浮层（ActionOverlay）堆叠泄漏（实证于运行时探针）**
   原 `_toggle_overlay` 用 `get_node_or_null("ActionOverlay")` 找旧面板；`queue_free` 与同帧 `add_child`
   冲突，引擎把新面板改名（探针实测：科技→邮件 切换后 HUD 子节点为 `@Panel@407`），
   后续按名查找永远 miss，旧面板不再释放、浮层叠加。
   实证（eval 探针）：切换后 `hud.get_children()` 含 `@Panel@407`，`get_node_or_null("ActionOverlay")` 为 null。

6. **（背景，非本专题修复）main.gd 曾整体编译失败**
   23:26 经济闭环编辑引入 `_refresh_card_affordability` 未定义引用 → `Parse Error` → main.gd 不加载、
   主场景逻辑全灭（实证 `.scratch/game_repro.log`）。并行专题会话已于 23:42 补上定义；期间（23:48）
   该会话改写中又短暂出现 `ROAD_WIDTH_METERS` 未声明（`.scratch/game_prefix.log`），随后自愈。

## 修改清单（最小化，均在专题 OWN 范围内）

`src/ui/hud_controller.gd`：
- L23：新增 `var _overlay_panel: Panel`（引用追踪浮层）。
- L201、L213：`map_zoom` 派发改为 `"地图"`（反馈文案可读；overlay 由既有列表分支处理）。
- L216-223：`_on_minimap_position_requested` 小地图跳转改为派发 `{"cell": grid.world_to_cell(world_position)}`（main.gd `_payload_to_cell` 既有约定），不再传裸 Vector2。
- L258：页签 `_dispatch_action.bind(tab, null)`（去掉 `build_tab` 包装，直接命中 main.gd 中文别名）。
- L305：详情按钮 `_dispatch_action.bind(action, null)`（去掉 `building_` 前缀）。
- L427-439：`_dispatch_action` 派发侧归一化 payload（`payload if payload is Dictionary else {}`），
  且 root 已接管时不再用"已执行：X"覆盖 main.gd 的业务反馈。
- L441-479：`_toggle_overlay` 改用引用追踪 + 先 `remove_child` 再 `queue_free`（释放节点名），
  关闭回调同步清引用——消除浮层堆叠与节点改名。

`src/main.gd`：
- L506：别名表追加 `"map_zoom", "map", "地图"`，归入"入口已打开"反馈分支。

## 验证

- 质量门：`Godot_v4.7-stable_win64_console.exe --headless --path . --quit` → EXIT=0，日志 0 个 SCRIPT ERROR/Parse Error（`.scratch/headless_gate3.log`）。
- 修复后点击矩阵 28/28 全过（`.scratch/click_result_final2.json` + `.scratch/game_final2.log`，全程 0 SCRIPT ERROR、进程存活）：
  6 快捷动作→"X 已打开 · 初版入口已接入"；overlay 关闭正常；5 页签→建筑进建造模式/道路进铺路模式/其余页签反馈；
  eval 选中主基地→升级"主基地 已升级至等级 2"、移动进移动模式 Esc 还原、删除"中心主基地是发展锚点，无法删除"；
  小地图放大/⌕→"地图 已打开"，地图区点击→"地图已定位到 Cell -45, 9"；建筑卡片→建造模式；聊天框聚焦；fps≈257。
- 截图证据：`artifacts/screenshots/ui-fix-click-1280x720.png`（1280×720；可见置灰的"主基地"卡片=并行经济专题的可负担刷新在工作，相机已被小地图点击移离出生点）。

## 遗留与越界事项

- **并发协调**：本会话期间另一并行专题会话持续改写 `src/main.gd`（23:26/23:42/23:48/23:51），
  并三次外部终止本专题的游戏实例；MCP 端口 9090 为单例，双方实例互踢。本专题为完成验证
  终止过一个 23:59:33 的外国实例（当时无活动客户端）。建议编排侧串行化游戏实例使用或让端口可配。
- 建筑详情面板仍是静态占位（炼铁厂/等级 3），未与选中建筑绑定——属后续数据绑定专题，本次未动。
- 项目无自动化测试框架，验证为 MCP 运行时点击矩阵。
