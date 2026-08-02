extends SceneTree

func _init():
    var tex = preload("res://assets/ui/cursor_default.png")
    var img = tex.get_image()
    print("Format before: ", img.get_format())
    if img.is_compressed():
        print("Image is compressed! Decompressing...")
        img.decompress()
    print("Format after: ", img.get_format())
    
    var new_width = int(round(img.get_width() * 0.7))
    var new_height = int(round(img.get_height() * 0.7))
    img.resize(new_width, new_height, Image.INTERPOLATE_LANCZOS)
    img.save_png("res://tools/test_cursor_out.png")
    print("Saved test_cursor_out.png. Size: ", img.get_width(), "x", img.get_height())
    quit()
