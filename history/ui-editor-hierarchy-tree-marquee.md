# UI Editor Hierarchy Tree And Marquee

## Scope

F10 layout editor only; authored HUD layout and gameplay input remain unchanged.

## Delivered

- Child edits show only the child plus its immediate parent guide, and clamp movement to the parent/cropping intersection.
- Added a collapsible real `Tree` for registered roots and descendant `Control` nodes. Tree selection and canvas selection share one state; fixed hierarchy colors identify root, level one, and deeper levels.
- Blank-canvas drag selects controls whose complete bounds are enclosed. Multi-select draws one group box and group drag preserves offsets in one undo entry.

## Evidence

- Godot 4.7.1 RC1 headless editor startup passed.
- `res://tools/smoke_ui_layout.gd` passed, including tree selection, parent guide, marquee, and grouped undo coverage.
