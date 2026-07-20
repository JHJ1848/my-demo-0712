# UI layout controller R3

- The HUD now replaces the scene's legacy build backdrop at runtime with `panel_build_tray_hd.png`, keeps it at its native 1075×152 size, and uses `KEEP_ASPECT_CENTERED`.
- Title, resources, minimap, shortcut, and menu use uniform root scale defaults after detaching from layout containers; these exact authored defaults are then captured by the F10 editor and remain user-editable.
- The build tabs and hint move into the compact tray's immediate upper band. Card summaries remain building names only, with cost and footprint retained in existing tooltips.
- The mouse-ignoring construction board now carries the selected name, formatted cost, footprint, and current placement validity.
- Before layout-editor registration, inspection uses a 0.70 left-side default and the hint is placed below its measured global rectangle; the controller asserts the two controls do not overlap in debug runs.
- `InspectionPanel` now mounts the native 382×442 `panel_detail.png`; its controller-owned 0.70 default presents it at roughly 267×309 from x16, y154 without texture stretching.
