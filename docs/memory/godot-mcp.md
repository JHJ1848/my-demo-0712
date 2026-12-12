# Godot MCP 维护

## 功能与场景索引

<!-- project-memory:features:start -->
- [实机验收](../rule/runtime-acceptance.md) - 前台窗口、正式入口、截图与错误日志
<!-- project-memory:features:end -->

## 引擎参考

本机为 Godot 4.7.1-rc1 mono。API、节点、脚本、导出和渲染问题优先查 `C:/Dev/etc/Godot_v4.7.1-rc1_mono_win64/Godot_Docs`，答复注明文档相对路径。引擎在其父目录。官方文档为独立只读浅克隆，禁止修改、提交或复制进本项目。需要更新时只在该文档目录执行 `git pull`。

## Scope

This topic owns the project-local tugcantopaloglu/godot-mcp server (vendored build), the runtime
interaction autoload, and their verification evidence for `my-demo-0712`.

## Project Boundary

- Project root: `C:\jhj\Develop\Project\my-demo-0712`
- Reference-project files, settings, ports, and processes are out of scope.
- Do not start a second Godot GUI editor for this project during MCP maintenance.
- Never spawn hidden background GUI game instances inside isolated sandbox desktops (`exebox-*`); always interact with user-visible foreground windows via MCP (`127.0.0.1:9090`), application window controls, or desktop mouse actions.

## Installed Components

- Upstream: `https://github.com/tugcantopaloglu/godot-mcp` (MIT, fork of Coding-Solo/godot-mcp),
  v3.1.0 snapshot taken 2026-07-17 via `git clone --depth 1`; git metadata removed. Vendored at
  `tools/godot-mcp/`; `node_modules/` and `build/` are git-ignored. Rebuild:
  `cd tools/godot-mcp && npm install && npm run build` (Node.js `v24.14.0`, requires `>=18`).
- Server entry: `tools/godot-mcp/build/index.js`. `.codex/config.toml` keeps the server name
  `godotMCP` and the existing `GODOT_PATH`
  (`C:\Dev\etc\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe`), plus the
  `stop_project` / `get_debug_output` approval modes. `DEBUG` and `GODOT_MCP_ALLOWED_DIRS` unset.
- Runtime channel: `tools/mcp_interaction_server.gd` (verbatim copy of
  `tools/godot-mcp/build/scripts/mcp_interaction_server.gd`) registered in `project.godot` as
  autoload `McpInteractionServer`. It listens on `127.0.0.1:9090` whenever the game runs
  (including headless runs) and accepts newline-delimited JSON commands; all `game_*` tools
  require it. Fixed port — a second concurrent game instance logs a listen error and continues
  without MCP control.
- Supersedes the previous `npx @coding-solo/godot-mcp@0.1.1` registration (14 tools, no
  screenshot capability). The old `tools/capture_main.tscn` in-engine capture path remains
  available as a fallback but is no longer required for screenshots.

## Tool Surface

157 tools verified via `tools/list` on 2026-07-17: project management, scene file read/modify,
project settings, runtime input (click/key/scroll/drag/touch), runtime inspection
(scene tree, UI dump, node info), `game_eval` code execution, node/signal/animation manipulation,
file I/O, error/log capture, physics, audio, UI controls, and `game_screenshot` (base64 PNG).

## Usage Guide (based on upstream README, adapted to this project)

### Requirements

- Godot **4.4+** (headless ops and UID features); this project runs 4.7 stable.
- Node.js **>= 18** (vendored server built with v24.14.0).
- MCP-capable AI client (Claude Code, Cline, Cursor, Codex, etc.).

### Rebuild After Re-vendoring

```bash
cd tools/godot-mcp && npm install && npm run build
```

Server entry: `tools/godot-mcp/build/index.js`. Tests: `npm test` (Vitest, 446 tests).

### Configuration

Registered in `.codex/config.toml` as server `godotMCP`:

```json
{
  "mcpServers": {
    "godot": {
      "command": "node",
      "args": ["tools/godot-mcp/build/index.js"],
      "env": { "GODOT_PATH": "C:\\Dev\\etc\\Godot_v4.7-stable_win64.exe\\Godot_v4.7-stable_win64_console.exe" }
    }
  }
}
```

Environment variables:

| Variable | Description |
|----------|-------------|
| `GODOT_PATH` | Godot executable path (overrides auto-detection); set in this project |
| `DEBUG` | `"true"` enables detailed server-side logging; unset here |
| `GODOT_MCP_ALLOWED_DIRS` | Restrict `run_project` to given roots (`;`/`,`/`:` separated); unset here |

### Runtime Tools Setup (`game_*`)

Already done for this project: `tools/mcp_interaction_server.gd` (verbatim copy of
`tools/godot-mcp/build/scripts/mcp_interaction_server.gd`) is registered as autoload
`McpInteractionServer` in `project.godot`. It listens on `127.0.0.1:9090` while the game runs
and accepts newline-delimited JSON over TCP. To set up in another project: copy the script,
register as autoload named `McpInteractionServer`.

### Architecture

Two channels:

1. **Headless CLI** — scene read/modify, resource creation, validation. Runs Godot with
   `--headless --script godot_operations.gd <operation> <json_params>`; no running game needed.
2. **TCP socket (port 9090)** — all `game_*` runtime tools, via the autoload above.

### Tool Categories (157 tools)

| Category | Key tools |
|----------|-----------|
| Project management (7) | `run_project`, `stop_project`, `get_debug_output`, `get_godot_version`, `get_project_info`, `launch_editor`, `list_projects` |
| Scene management (7) | `create_scene`, `add_node`, `load_sprite`, `save_scene`, `get_uid`, `update_project_uids`, `export_mesh_library` |
| Headless scene ops (5) | `read_scene`, `modify_scene_node`, `remove_scene_node`, `attach_script`, `create_resource` |
| Project settings (3) | `read_project_settings`, `modify_project_settings`, `list_project_files` |
| Runtime input (4) | `game_screenshot`, `game_click`, `game_key_press`, `game_mouse_move` |
| Enhanced input (8) | `game_key_hold`/`game_key_release`, `game_scroll`, `game_mouse_drag`, `game_gamepad`, `game_touch`, `game_input_state`, `game_input_action` |
| Runtime inspection (3) | `game_get_ui`, `game_get_scene_tree`, `game_get_node_info` |
| Runtime code execution (1) | `game_eval` (arbitrary GDScript, `await` support, works while paused) |
| Runtime node ops (7) | `game_get_property`/`game_set_property`, `game_call_method`, `game_instantiate_scene`, `game_remove_node`, `game_change_scene`, `game_reparent_node` |
| Signals (5) | `game_connect_signal`, `game_disconnect_signal`, `game_emit_signal`, `game_list_signals`, `game_await_signal` |
| Animation (5) | `game_play_animation`, `game_tween_property`, `game_animation_tree`, `game_animation_control`, `game_skeleton_ik` |
| Utilities (5) | `game_pause`, `game_performance`, `game_wait`, `game_get_nodes_in_group`, `game_find_nodes_by_class` |
| File I/O (4) | `read_file`, `write_file`, `delete_file`, `create_directory` |
| Errors & logs (2) | `game_get_errors`, `game_get_logs` (incremental — new entries since last call) |
| Project creation (5) | `create_project` (`dotnet: true` for C#), `create_csharp_script`, `manage_autoloads`, `manage_input_map`, `manage_export_presets` |
| Advanced runtime (24) | `game_get_camera`/`game_set_camera`, `game_raycast`, `game_spawn_node`, `game_tilemap`, `game_serialize_state`, `game_create_timer`, `game_set_particles`, `game_debug_draw`, etc. |
| Networking (4) | `game_http_request`, `game_websocket`, `game_multiplayer`, `game_rpc` |
| System & window (6) | `game_script`, `game_window`, `game_os_info`, `game_time_scale`, `game_process_mode`, `game_world_settings` |
| 3D (13) / 2D (7) | `game_light_3d`, `game_gridmap`, `game_procedural_mesh`, `game_sky`, `game_canvas`, `game_canvas_draw`, `game_parallax`, etc. |
| Audio (4) | `game_get_audio`, `game_audio_play`, `game_audio_bus` + bus effects/layout/spatial |
| Editor & project (14) | `create_script`, `validate_script`, `validate_scripts`, `manage_shader`, `manage_theme_resource`, `set_main_scene`, `manage_scene_structure`, etc. |
| UI controls (8) | `game_ui_control`, `game_ui_text`, `game_ui_popup`, `game_ui_tree`, `game_ui_item_list`, `game_ui_tabs`, `game_ui_menu`, `game_ui_range` |
| Rendering & export (3) | `game_render_settings`, `game_resource`, `export_project` |

Full per-tool table: `tools/godot-mcp/README.md` ("All 157 Tools").

### Typical Workflows (verified in this project)

- Headless check: `get_godot_version` → `get_project_info` → `list_project_files` → `read_scene`
  → `validate_script`; no game instance required.
- Runtime acceptance: `run_project` → `game_get_ui` (get control rects) → `game_click(x, y)` →
  verify via `game_eval` / `game_get_ui` → `game_screenshot` → `game_get_errors` → `stop_project`.
- Input coordinates are **window pixels** — always query `game_get_ui` for rects before clicking.

### Example Prompts

```text
"Run my Godot project and check for errors"
"Eval this in my running game: return get_tree().current_scene.name"
"Read src/main.tscn and show me the node tree"
"Validate src/main.gd for errors"
"Get performance metrics - FPS and draw calls?"
"Pause the game and take a screenshot"
"Hold the W key for 2 seconds to test walking"
```

## Verification Evidence (2026-07-17)

- `Godot_v4.7-stable_win64_console.exe --headless --path . --quit` exits `0` with the autoload
  registered; log shows `McpInteractionServer: Listening on 127.0.0.1:9090` then `Stopped`.
- Headless tools: `get_godot_version` → `4.7.stable.official.5b4e0cb0f`; `get_project_info` →
  name/scene/script counts; `list_project_files` (.gd) → 19 files; `read_scene` (`src/main.tscn`)
  → full node tree JSON; `validate_script` (`src/main.gd`) → `valid: true, errors: []`.
- Runtime tools over one `run_project` session: `game_get_scene_tree`, `game_eval`
  (`get_tree().current_scene.name` → `Main`), `game_performance` (274 FPS, 247 draw calls),
  `game_get_ui` (all HUD buttons with absolute rects), `game_click(347,638)` on the 木屋 palette
  button → HUD switched to 建造模式 (verified via `game_eval` on the hint label),
  `game_screenshot` → valid 1280×720 PNG (evidence:
  `artifacts/screenshots/mcp-build-mode-1280x720.png`), `game_get_errors` / `game_get_logs`,
  `stop_project` — all `success: true`.

## Known Issues and Usage Notes

- `tools/mcp_interaction_server.gd` emits ~10 compile warnings (local `name` shadowing
  `Node.name`, int-as-enum) on every game start; they appear in `game_get_errors`. Upstream
  noise, not project defects; do not "fix" by hand — the file is a verbatim copy, re-vendor to
  update.
- Click/input coordinates are window pixels. Query `game_get_ui` for control rects first —
  a blind click at (330,695) missed the 木屋 button (actual rect: position (288,604),
  size 118×68).
- `list_project_files` and `validate_scripts(scope=all)` also match the vendored server's own
  `.gd` files under `tools/godot-mcp/`; filter by `subdirectory` (e.g. `src`) when needed.
- The vendored snapshot does not auto-update; upgrades require re-cloning and rebuilding.
  `.codex/config.toml` changes need Codex `/hooks`-style review/reload to take effect in new
  Codex sessions.
- Two stale `Godot_v4.7-stable_win64_console.exe` processes (PIDs 22960, 42152, started
  2026-07-17 ~00:06) predate this integration and were left untouched; they hold no MCP port.
