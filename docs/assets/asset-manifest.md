# 新资源清单

机器可读清单为 `assets/processed/manifest.json`，该文件是所有运行时 item 尺寸、裁剪边界与锚点的唯一事实来源。

当前资源总量：227 个透明 item 与 3 张完整背景。其中 main 为 77 个 item（12 building、17 decoration、32 road、16 role），mine 为 73 个 item，port 为 77 个 item。

资源由 `tools/split_image_library.py` 使用背景平面拟合、RGB 距离分割、形态学开运算、连通域检测和 alpha 边界框紧裁剪生成。输出顺序固定为从上到下、同行从左到右；同一源图与脚本重复执行会得到一致的 manifest 与文件哈希。

Godot 场景只引用 `assets/processed/<scenario>/<category>/`，不得重新引用旧版像素目录或直接从源图库按目测区域裁剪。
