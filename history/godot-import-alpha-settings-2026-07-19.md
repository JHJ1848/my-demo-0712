# Godot alpha-import verification — 2026-07-19

## Runtime scope

- `assets/processed/main/building`: 12 PNG files
- `assets/processed/main/decoration`: 17 PNG files
- `assets/processed/main/road`: 32 PNG files
- `assets/processed/main/role`: 16 PNG files
- Total: 77 PNG files

`src/main.gd` dynamically loads the building, decoration, road, and role directories. The road network also directly preloads five road textures, so the whole road directory is kept in scope for consistent future use.

## Import settings (read-only verification)

All 77 corresponding `.png.import` configurations contain the requested Godot values:

| Import panel field | Stored value |
| --- | --- |
| Compress / Mode | `compress/mode=0` (Lossless) |
| Mipmaps / Generate | `mipmaps/generate=false` |
| Process / Fix Alpha Border | `process/fix_alpha_border=true` |
| Process / Premult Alpha | `process/premult_alpha=false` |

No `.import` file was edited for this verification. The Godot Editor was already open, but its internal FileSystem and Import controls did not accept Computer Use input after the required controlled-app setup, so an additional editor-panel reimport was not performed.

## Validation

- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --quit`: exit 0.
- The existing Godot debug process held port `9090`; the headless validation reported the MCP listener conflict but still loaded the complete main item library successfully. The existing process was not terminated.

## Nearest-versus-Linear conclusion

A nonpersistent Sprite2D filter diagnostic could not be safely applied because the same editor-control issue prevented selecting a Sprite2D or changing its local filter. The import configuration already eliminates the usual transparent-RGB sampling cause. A read-only RGBA scan nevertheless found 1,566 near-white, partially transparent pixels immediately adjacent to fully transparent pixels across 28 scoped files (notably building `item-004`, `item-005`, `item-009`, `item-011`; role `item-003`, `item-016`). Therefore remaining white points cannot be attributed solely to missing import settings; they are material edge pixels that should be cleaned in the source PNGs if still visible under Nearest filtering.
