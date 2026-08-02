import cv2
import numpy as np
from pathlib import Path
import json

def process_slider():
    file_path = Path(r"C:\Users\jinghongjie\Desktop\UI\滑块.png")
    
    if not file_path.exists():
        print(f"File not found: {file_path}")
        return
        
    output_dir = Path(r"C:\jhj\Develop\Project\my-demo-0712\assets\processed\ui\components")
    output_dir.mkdir(parents=True, exist_ok=True)
    
    print(f"Processing {file_path}")
    # Use cv2.imdecode to handle unicode paths on Windows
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
    
    file_name = "slider.png"
    out_path = output_dir / file_name
    
    # Use cv2.imencode and tofile to handle unicode paths on Windows
    is_success, buffer = cv2.imencode(".png", crop_img)
    if is_success:
        buffer.tofile(str(out_path))
    
    main_manifest_path = Path(r"C:\jhj\Develop\Project\my-demo-0712\assets\processed\manifest.json")
    with open(main_manifest_path, "r", encoding="utf-8") as f:
        main_manifest = json.load(f)
        
    item = {
        "id": "ui.component.slider",
        "scenario": "ui",
        "category": "component",
        "semantic": "slider",
        "source": file_path.name,
        "output": f"assets/processed/ui/components/{file_name}",
        "crop_box": [int(x), int(y), int(x + w), int(y + h)],
        "output_size": [int(w), int(h)]
    }
    
    # remove old item if exists
    main_manifest["items"] = [item_obj for item_obj in main_manifest["items"] if item_obj.get("id") != item["id"]]
    main_manifest["items"].append(item)
    
    with open(main_manifest_path, "w", encoding="utf-8") as f:
        json.dump(main_manifest, f, indent=2, ensure_ascii=False)
        
    print(f"Successfully processed {file_path.name} and updated manifest.")

if __name__ == "__main__":
    process_slider()
