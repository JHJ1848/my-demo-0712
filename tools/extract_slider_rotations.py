import cv2
import numpy as np
from pathlib import Path
import json
import os

def process_slider_rotations():
    file_path = Path(r"C:\Users\jinghongjie\Desktop\UI\滑块.png")
    
    if not file_path.exists():
        print(f"File not found: {file_path}")
        return
        
    output_dir = Path(r"C:\jhj\Develop\Project\my-demo-0712\assets\processed\ui\components")
    output_dir.mkdir(parents=True, exist_ok=True)
    
    print(f"Processing {file_path}")
    img_array = np.fromfile(str(file_path), np.uint8)
    img = cv2.imdecode(img_array, cv2.IMREAD_UNCHANGED)
    if img is None or img.shape[2] != 4:
        print("Failed to load or no alpha channel")
        return
        
    alpha = img[:, :, 3]
    coords = cv2.findNonZero(alpha)
    if coords is None:
        print("Image is fully transparent")
        return
        
    x, y, w, h = cv2.boundingRect(coords)
    crop_img = img[y:y+h, x:x+w]
    
    # Determine which is horizontal/vertical based on aspect ratio
    if w >= h:
        img_horizontal = crop_img
        img_vertical = cv2.rotate(crop_img, cv2.ROTATE_90_CLOCKWISE)
    else:
        img_vertical = crop_img
        img_horizontal = cv2.rotate(crop_img, cv2.ROTATE_90_COUNTERCLOCKWISE)
        
    def save_image_unicode(image_mat, out_path_str):
        is_success, buffer = cv2.imencode(".png", image_mat)
        if is_success:
            buffer.tofile(out_path_str)
            
    name_horiz = "slider_horizontal.png"
    name_vert = "slider_vertical.png"
    
    path_horiz = output_dir / name_horiz
    path_vert = output_dir / name_vert
    
    save_image_unicode(img_horizontal, str(path_horiz))
    save_image_unicode(img_vertical, str(path_vert))
    
    # Cleanup old slider if exists
    old_slider_path = output_dir / "slider.png"
    if old_slider_path.exists():
        os.remove(str(old_slider_path))
        
    main_manifest_path = Path(r"C:\jhj\Develop\Project\my-demo-0712\assets\processed\manifest.json")
    with open(main_manifest_path, "r", encoding="utf-8") as f:
        main_manifest = json.load(f)
        
    h_w, h_h = img_horizontal.shape[1], img_horizontal.shape[0]
    v_w, v_h = img_vertical.shape[1], img_vertical.shape[0]
    
    item_horiz = {
        "id": "ui.component.slider_horizontal",
        "scenario": "ui",
        "category": "component",
        "semantic": "slider_horizontal",
        "source": file_path.name,
        "output": f"assets/processed/ui/components/{name_horiz}",
        "crop_box": [0, 0, h_w, h_h], # since they are rotated, original crop box from source is complicated. Setting relative 0,0 is standard for generated crops.
        "output_size": [h_w, h_h]
    }
    
    item_vert = {
        "id": "ui.component.slider_vertical",
        "scenario": "ui",
        "category": "component",
        "semantic": "slider_vertical",
        "source": file_path.name,
        "output": f"assets/processed/ui/components/{name_vert}",
        "crop_box": [0, 0, v_w, v_h],
        "output_size": [v_w, v_h]
    }
    
    # remove old items including the 'slider' one
    main_manifest["items"] = [item_obj for item_obj in main_manifest["items"] if item_obj.get("id") not in ["ui.component.slider", "ui.component.slider_horizontal", "ui.component.slider_vertical"]]
    main_manifest["items"].extend([item_horiz, item_vert])
    
    with open(main_manifest_path, "w", encoding="utf-8") as f:
        json.dump(main_manifest, f, indent=2, ensure_ascii=False)
        
    print(f"Successfully processed rotated versions and updated manifest.")

if __name__ == "__main__":
    process_slider_rotations()
