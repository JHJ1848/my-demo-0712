# AGENTS.md

## General Rules

1. 主会话只负责信息流通、节奏把控、任务编排、完成度反馈和调度状态，不参与业务实现或串行梳理大量子会话反馈。
2. 多个子会话返回结果，或需要证据归并、完成度核对、阻塞分类时，主会话优先创建临时反馈整理辅助会话，并显式使用 `gpt-5.6-terra` 与 `high`；该会话仅只读分析反馈，不修改业务文件。
3. 新建长期专题或子会话时，若接口支持模型选择，默认使用 `gpt-5.6-terra` 与 `high`。已存在会话保持当前模型与推理等级；对既有会话续发消息时省略模型与推理覆盖字段，除非用户明确要求修改该会话。
4. 实际开发由专题会话继续派发；主会话不得因等待单个子会话阻塞，等待期间应推进其他可并行的编排工作。
5. 模型可选接口不支持所需 `model` 与 `reasoning` 字段时，停止下发并报告，不得静默降级。
6. 当前项目身份固定为 `my-demo-0712`，根路径为 `C:\jhj\Develop\Project\my-demo-0712`；长期专题与临时子会话统一使用 `game-[xxx]` 或 `game-<中文模块>` 前缀。
7. `tpoa-` 属于 The-Price-of-Ascension，禁止在本项目新建或命名会话时使用；参考项目仅可只读迁移已明确批准的规则或素材。
8. 每次派发前校验 `projectId`、`cwd`、`thread_id`、标题前缀及模块映射；任一不匹配立即停止并报告 `CROSS_PROJECT_CONTEXT`，不得继续执行。
9. 本项目的 main-to-topic 快速路径必须优先使用 `.codex/hooks.json` 中的 `UserPromptSubmit` 脚本：脚本按 `session_id` 校验项目身份、主题路由、模型路由和 todo 预检，并生成不可由 LLM 改写的下发包。main 只执行脚本要求的 lease/状态操作和一次 `send_message_to_thread`；短时读取一次状态后立即继续其他编排，不得长时间轮询或重复用自然语言拼装同一任务契约。
10. 所有发往专题会话的请求必须显式区分 `GUIDE` 与 `QUEUE`。`GUIDE` 仅做引导、解释或澄清，不进入 todo、不启动实现；`QUEUE` 必须先登记到 Todo Loop，再按队首、lease、模块路由和 callback 规则执行，未进入 ready/dispatched 状态前禁止直接实现。
11. 用户可直接向已注册的 `game-` 专题会话提出本模块需求，但必须经过 hook 分类；未显式标记为 `GUIDE` 的可执行需求默认按 `QUEUE` 处理并强制进入 Todo Loop。跨出已注册模块时立即报告 `CROSS_PROJECT_CONTEXT`，由用户改投对应专题或 main。
12. `.codex/hooks.json` 是项目级配置，变更后须在 Codex `/hooks` 审核并信任后才会生效；不得为本项目修改用户级 `C:\Users\jinghongjie\.codex\hooks.json` 或 `config.toml`。
13. 新建会话默认 `gpt-5.6-terra/high` 只在创建阶段应用；现有会话不得因任务下发、hook 预检或 dispatch packet 被自动改模。
14. 游戏方向固定为「矿山 / 小镇」，核心玩法是涌现：用户只做简单操作（如建筑放置），角色行为全部自发执行（自动铺路、自动采集生产、自动搭建简易设施）；任何把玩法引向手工微操的需求或实现，先回报用户确认再执行。
15. `C:\Users\jinghongjie\.agents\skills\karpathy-guidelines` 是本项目的子代理下发指导文档：所有子代理派发必须遵循其准则（先想清再编码、最简实现、外科手术式修改、可验证的成功标准），并在下发提示中显式传达这些要求；重复且简单的任务强制使用子代理完成，主会话不得串行实现，避免占用主线程上下文。Codex 专题会话的派发协议与模板仍参考 `C:\Users\jinghongjie\.agents\skills\orchestrator`。
16. 本项目固定迭代工作流为 `.agents/skills/game-iteration`，以 **loop** 形式执行：任务快速评估/编排 → 子代理下发 → 截图验收（UI/性能/玩法/美术）→ 结合游戏主题/目标输出批判与优化建议（侧重主要功能与用户体验，尤其页面美观），批判结论作为下一轮编排输入；默认连续执行 3 轮。凡涉及游戏功能、修复或验收的任务必须走该流程；截图验收使用项目内置 godot-mcp（见 `docs/memory/godot-mcp.md`）。
17. 项目文档统一为：`./AGENTS.md`（规则文档）、`./docs/MEMORY.md`（唯一主记忆入口）、`./docs/memory/xxx.md`（专题模块文档）、`./docs/rule/xxx.md`（跨专题规则）；UI 相关规则见 [ui-style-assets.md](docs/rule/ui-style-assets.md)。
18. **Godot-MCP 端口接管授权**：为完成本项目强制的 MCP 运行时截图验收，Codex 可在启动受控验收实例前，精确终止占用 `127.0.0.1:9090` 的本项目 Godot **运行实例**，以及与其竞争端口的本项目遗留非编辑器运行/验证实例；必须先用只读命令确认其命令行包含项目根路径，或为本项目 `res://tools/` 验证脚本使用的 `--path .` 运行形式。严禁终止 `--editor` 编辑器进程、其他项目进程或非 Godot 进程；带 `--editor-pid` 的子进程属于可终止的运行实例，编辑器本身必须保留。接管完成后必须通过 MCP `run_project`、`game_screenshot` 等工具采集证据，并以 `stop_project` 收尾。

## Figma Design Source

主场景 HUD 设计：

- File name: Planar Builder - 主场景 HUD 效果稿
- File key: `AHmk0vd20McRcJjPOjtBhd`
- Page root node: `0:1`
- Main HUD frame: `2:2`
- Frame name: `Planar Builder / 主场景 HUD / 1280×720`
- Target stack: Godot + GDScript
- Resolution: 1280 × 720

读取设计时：

1. 使用 Figma MCP 的 `get_design_context`。
2. 优先读取节点 `2:2`。
3. 不要通过文件名称搜索工作区。
4. 不要直接使用返回的 React/Tailwind 代码。
5. 将设计转换为 Godot Control、Container、Theme 和 Resource。
6. 优先复用项目现有 UI 组件和资源。

# Repository Guidelines

## Technical Reference Docs

Godot 官方文档（godot-docs）是本项目的引擎技术参考文档，只读使用，禁止修改、提交或同步到本仓库：

- 路径：`C:\Dev\etc\Godot_v4.7.1-rc1_mono_win64\Godot_Docs`（对应 Godot `4.7.1-rc1`，master 分支浅克隆）。
- 引擎版本：Godot `4.7.1-rc1` mono（可执行文件位于同目录）。
- 遇到 Godot API、节点、GDScript/C#、导出、渲染等引擎相关问题时，优先检索该文档再作答；引用具体结论时注明文档相对路径。
- 需要更新文档时，在该目录执行 `git pull` 即可，不得将其内容复制进 `docs/`。

## Project Structure & Module Organization

Current layout (Godot 4.7, main scene `src/main.tscn`):

- `src/` — game code: `main.gd` entry plus `camera/`, `world/`, `ui/`, `scenarios/` (mine scenario lives here).
- `assets/` — source art by category; runtime-loaded files under `assets/processed/`.
- `tools/` — developer utilities, including the vendored godot-mcp server (`tools/godot-mcp/`, see `docs/memory/godot-mcp.md`) and the `McpInteractionServer` autoload script.
- `docs/MEMORY.md` — the single global memory entry and topic index.
- `docs/memory/` — scoped durable decision records; `docs/memory/development-plan.md` holds milestones.
- `docs/rule/` — cross-topic implementation rules, including [UI style and asset rules](docs/rule/ui-style-assets.md).
- `artifacts/screenshots/` — visual acceptance evidence; `history/` — exploration and audit notes.
- `.agents/skills/` — project workflow skills (the fixed iteration loop lives in `game-iteration`).

Document new top-level directories here. Do not commit generated output, caches, IDE metadata, or local environment files.

## Build, Test, and Development Commands

No build system is configured yet. When adding one, expose a predictable command set and update this section in the same pull request. Prefer conventional entry points such as:

- `npm run dev` for local development.
- `npm test` for the complete automated test suite.
- `npm run build` for a production build.
- `mvn clean compile` for Java/Maven compilation checks.

Only document commands that work from the repository root.

## Coding Style & Naming Conventions

Commit formatter and linter configuration at the repository root. Use spaces unless the language standard requires tabs. Use `PascalCase` for types, `camelCase` for functions and variables, and lowercase hyphenated names for documentation and assets. Avoid unrelated formatting or refactoring. Add short comments only around key logic that is not self-explanatory.

代码必须简洁：避免过多的空值检查与异常处理，禁止随意添加兜底/回退逻辑；关键逻辑给出代码注释说明。所有编码行为（含主会话与子代理）严格遵循 Karpathy 编程指导文档 `C:\Users\jinghongjie\.agents\skills\karpathy-guidelines`。

## Critical Code Recovery

关键代码在没有可恢复依据时禁止直接删除。至少满足以下一项后才可移除：

1. 变更已存在于可用的 Git 提交记录中。
2. 原逻辑暂时保留为注释，并说明替代原因和恢复方式。

涉及场景结构、资源绑定、数据存档、输入行为和运行时布局的关键逻辑，优先使用第二种方式，待验证并提交后再清理注释。

## Testing Guidelines

Add tests for every behavior change once a framework is configured. Name tests after the unit or scenario, such as `profile-service.test.ts` or `ProfileServiceTest.java`. Tests must be deterministic and independent of local paths, credentials, and network state. Run the full test command before opening a pull request.

## Commit & Pull Request Guidelines

There is no Git history in the current workspace from which to infer conventions. Use the project convention `<type>[<module>]: <feature> - <change 1> / <change 2>`, for example `feat[user]: profile page - add editor / validate input`. Common types include `feat`, `fix`, `chore`, and `docs`.

Pull requests should explain the problem and solution, list verification commands, link relevant issues, and include screenshots for visible UI changes. Keep each pull request scoped to one coherent change and call out configuration or migration impacts explicitly.

## Security & Configuration

Never commit secrets. Provide sanitized examples such as `.env.example`, keep real values in ignored local files, and document every required variable in the project README.
