extends SceneTree

## Offline only. Run in an imported staging project, then reimport the three PNGs.
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const LEGEND := ["ui.build-tray.category.base", "ui.worker-portrait.0", "ui.worker-portrait.1"]


func _initialize() -> void:
    for key: String in LEGEND:
        var record := PanelAssets._entry(key + ".standard")
        var source := load("res://" + record.source_path) as Texture2D
        var box: Array = record.crop_box
        var region := Rect2i(box[0], box[1], box[2] - box[0], box[3] - box[1])
        # Negative portrait bounds describe transparent headroom outside the source.
        var image := Image.create_empty(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
        var crop := region.intersection(Rect2i(Vector2i.ZERO, source.get_size()))
        image.blit_rect(source.get_image(), crop, crop.position - region.position)
        image.fix_alpha_edges()
        if region.size.x > 96:
            image.resize(region.size.x / 2, region.size.y / 2, Image.INTERPOLATE_LANCZOS)
        var path: String = "res://" + PanelAssets._entry(key + ".map").runtime_path
        var error := image.save_png(path)
        if error == OK:
            error = configureImport(path + ".import")
        if error != OK:
            push_error("Could not bake %s: %s" % [path, error_string(error)])
            quit(1)
            return
        print(key + ".map ", image.get_size(), " ", path)
    quit()


## Color bleeding already ran before Lanczos. Reapplying it changes translucent pixels.
func configureImport(path: String) -> Error:
    var config := ConfigFile.new()
    if FileAccess.file_exists(path):
        var error := config.load(path)
        if error != OK:
            return error
    config.set_value("remap", "importer", "texture")
    config.set_value("params", "mipmaps/generate", true)
    config.set_value("params", "process/fix_alpha_border", false)
    return config.save(path)
