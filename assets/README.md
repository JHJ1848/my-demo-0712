# 美术资源

`building/`、`decoration/`、`road/`、`role/`、`main_scenario/`、`mine_scenario/` 和 `port_scenario/` 保存未经修改的源图库，禁止由运行时直接引用。

`processed/` 是确定性资源管线的输出目录：

- `main/`、`mine/`、`port/` 分别保存三套场景资源。
- 每套资源按 `background/`、`building/`、`decoration/`、`road/`、`role/` 分类。
- item 使用稳定文件名 `item-001.png` 起顺序编号。
- `processed/manifest.json` 记录检测算法、来源哈希、裁剪框、输出尺寸、alpha 边界框、推荐锚点和输出哈希。

重新生成命令：

```powershell
python tools/split_image_library.py
```

运行时保持 item 的自然像素尺寸，并使用 manifest 中的 `anchor_recommendation`。旧版 `sprites/`、`spritesheets/` 和 `animations/` 像素框架已移除。
