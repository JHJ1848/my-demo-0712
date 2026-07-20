---
name: game-iteration
description: my-demo-0712（Planar Builder，矿山/小镇涌现玩法）的固定迭代工作流，以 loop 形式执行。每轮四段：任务快速评估/编排 → 按 orchestrator 规则下发子代理 → godot-mcp 截图与运行时数据验收（UI/性能/玩法/美术）→ 结合游戏主题/目标给出批判与优化建议；批判结论作为下一轮编排输入。主会话不串行实现，重复且简单的任务强制子代理。
---

# Game Iteration 固定工作流

项目：`C:\jhj\Develop\Project\my-demo-0712`（Godot 4.7，2D 等距建造，主场景 `src/main.tscn`）。

## 游戏方向（验收的对齐基准）

- 题材固定为 **矿山 / 小镇**。
- 核心体验是**涌现**：用户只做简单操作（如建筑放置）；角色行为全部自发——自动寻路铺路、自动采集生产、自动搭建简易设施。
- 任何把玩法引向手工微操的实现都是方向性错误，验收时直接打回。

## 阶段 1：任务快速评估 / 编排

1. **模块归属**：对照 `docs/MEMORY.md` 的专题表（视角相机 / 静态资源 / 游戏数值 / 核心流程 / 界面交互 / 验证工具 / Godot-MCP），确定任务落在哪个 `game-` 专题；跨专题先命名归属再动手。
2. **对照技术债排优先级**（2026-07-17 批判结论，详见 `docs/memory/development-plan.md` 与主会话记录）：
   - P0 经济闭环缺失：建筑成本不扣费、无 tick 产出（`src/main.gd` `_place_selected`）
   - P1 `main.gd` 上帝对象 + placement 双数据源（grid 元数据 vs `_placed_buildings`/`_building_levels`）
   - P1 网格权威不一致：启动布局建筑不进 grid、道路不占格
   - P2 HUD 静态贴皮（`src/ui/hud_controller.gd` 硬编码演示数据）、假升级
3. **分类**：
   - 重复且简单的任务（CRUD、样板脚本、批量资源处理、按清单修改）→ **强制子代理**，主会话不实现。
   - 架构决策、跨模块契约、方向性变更 → 主会话先出方案，再拆给子代理。
4. **编排产物**：任务拆分、每个子任务的 OWN / READ-ONLY 文件清单、验收标准（含阶段 3 的证据要求）。

## 阶段 2：子代理任务下发

- **规则文档**：`C:\Users\jinghongjie\.agents\skills\orchestrator`（SKILL.md）——模板、角色路由、并行安全、token 效率以它为准，本流程不重复定义。
- 下发必须包含：CONTEXT（项目根 + 模块专题）、TASK、SKILLS、QUALITY GATES、OWN/READ-ONLY、RETURN（只要 1–5 行摘要，细节落 `history/`）。
- 并行子代理的文件归属不得重叠；git 操作、共享索引、配置文件由主会话负责，不下放。
- 质量门（子代理 RETURN 前必须自证）：
  - `Godot_v4.7-stable_win64_console.exe --headless --path . --quit` 退出码 0
  - 改动涉及的 `.gd` 通过 godot-mcp `validate_script`（或 `validate_scripts`）
  - 行为改动附阶段 3 的验收证据

## 阶段 3：截图验收（强制，缺一不可）

工具：项目已 vendor godot-mcp v3.1.0（`tools/godot-mcp/`，157 工具，维护说明见 `docs/memory/godot-mcp.md`）。游戏启动后 autoload `McpInteractionServer` 在 `127.0.0.1:9090` 接受 `game_*` 命令。

- Codex 会话：直接调用已注册的 `godotMCP` 工具。
- 其他客户端：以 `GODOT_PATH` 环境变量启动 `node tools/godot-mcp/build/index.js`，走 stdio JSON-RPC（initialize → notifications/initialized → tools/call）。

**标准验收序列**：

1. `run_project`（必要时带 `scene` 参数），等待约 10 秒让场景加载。
2. 采集证据：
   - `game_screenshot` → 解码 base64 存 `artifacts/screenshots/<主题>-<宽>x<高>.png`
   - `game_get_ui` → 控件树与绝对坐标（**注入输入前必须先取坐标**，不要盲猜像素）
   - `game_performance` → FPS / draw calls / 内存 / 节点数
   - `game_get_errors`、`game_get_logs`
   - 需要交互：`game_click` / `game_key_press`，再用 `game_eval` 读 HUD 文本确认状态切换
3. `stop_project` 收尾。

**验收检查清单**（任一不过 → 打回，附截图与数据）：

- **UI**：布局错位、遮挡、文字溢出；静态假数据是否已被真实数据替换（对照 P2 技术债）
- **性能**：基准约 274 FPS / 247 draw calls（RX 7800 XT）；明显下跌、draw calls 异常、孤儿节点 ≠ 0 都要解释
- **玩法**：符合涌现方向——角色行为自发，无新增手工微操；建筑放置/升级/产出是否真实生效（对照 P0/P1）
- **美术**：新 sprite 风格、尺度与现有资产一致（1 格 = 1m，等距投影宽度 = (w+d) × cell）

**判定**：通过 → 证据路径记入任务回报；不通过 → 子代理修复后重跑本阶段。

## 阶段 4：批判与优化建议（每轮必输出）

基于阶段 3 的截图/运行时数据和本轮代码实现效果，结合游戏主题（矿山/小镇）与目标（涌现玩法）给出批判：

- **批判侧重**（按优先级）：
  1. **主要功能**：本轮实现是否真实闭环（数值真的在变、状态真的持久），还是又是贴皮
  2. **用户体验**：操作反馈是否即时明确（放置成败、资源不足、产出跳字），新手能否不看文档玩懂
  3. **页面美观**：布局对齐、信息层级、配色对比、字体可读性、HUD 与场景的违和感——美术观感从严要求
- **输出格式**：按严重度排序的问题清单（每条附截图证据或代码位置）+ 下一轮可执行的优化建议（每条可独立成子任务）。
- **严禁** 空泛结论（"整体不错""建议持续优化"）；每条批判必须落到具体画面区域或代码文件。

## Loop 语义

- 阶段 4 的批判结论**直接作为下一轮阶段 1 的编排输入**，形成闭环；一轮只聚焦一个最高优先级主题，不膨胀范围。
- 默认连续执行 **3 轮**；每轮结束向用户汇报：本轮改动、验收证据路径、批判清单、下一轮主题。
- 任一轮验收打回两次仍不过，或批判发现方向性错误（违背涌现/题材），立即停下向用户报告，不自动进入下一轮。

## 参考

- 规则：`AGENTS.md`；子代理规则：`C:\Users\jinghongjie\.agents\skills\orchestrator`
- 记忆索引：`docs/MEMORY.md`；MCP 维护：`docs/memory/godot-mcp.md`
- 里程碑：`docs/memory/development-plan.md`
