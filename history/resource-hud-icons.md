# Resource HUD icon provenance

- Current source: built-in image-generation foreground atlas at
  `C:\Users\jinghongjie\.codex\generated_images\019f7a8e-27af-7483-b27c-1b8a0f5e2ccd\exec-35ac1371-fe0a-4872-b093-5761b3e3e3aa.png`, sliced in existing HUD order (4×3, final cell empty).
- Shared backing source: `C:\Users\jinghongjie\.codex\generated_images\019f7a8e-27af-7483-b27c-1b8a0f5e2ccd\exec-c5a17971-a2bf-4bff-86d3-34e0b4c3863d.png`.
- `resource-icon-*.png` are transparent foreground-only symbols; `resource-icon-frame.png` is the sole reusable backing, layered at runtime by `ResourceValueBar`.
