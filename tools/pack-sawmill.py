"""Pack the fixed camera frames. Run STAGE static before STAGE working."""
import argparse
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT/"assets/building/sawmill"
WORLD = ROOT/"assets/processed/main/building"
TRAY = ROOT/"assets/ui/processed/build-tray"
SIZE = (320,272)
ANGLES = (0,90,180,270)


def resize_rgba(image, size):
    """Downsample premultiplied RGB in steps no greater than 2:1."""
    image = image.convert("RGBa")
    while image.width > size[0]*2 or image.height > size[1]*2:
        image = image.resize((max(size[0], (image.width+1)//2),max(size[1], (image.height+1)//2)),Image.Resampling.LANCZOS)
    return image.resize(size, Image.Resampling.LANCZOS).convert("RGBA")


def tray_icon(full, dimensions):
    crop = full.crop(full.getchannel("A").getbbox())
    scale = min(dimensions[0]*.91/crop.width, dimensions[1]*.91/crop.height)
    icon = resize_rgba(crop,(round(crop.width*scale),round(crop.height*scale)))
    frame = Image.new("RGBA",dimensions)
    frame.paste(icon, ((frame.width-icon.width)//2, frame.height-icon.height-round(frame.height*.05)))
    return frame


def pack(stage, mode):
    SOURCE.mkdir(parents=True,exist_ok=True)
    highres = SOURCE/"renders"
    highres.mkdir(exist_ok=True)
    overview = Image.new("RGBA",(640,544))
    preview = [Image.new("RGBA",(640,544),(57,62,59,255)) for _ in range(8)]
    for index,angle in enumerate(ANGLES):
        stem = "lumberjack" + (f"-r{angle}" if angle else "")
        still = WORLD/f"{stem}.png"
        xy = ((index%2)*320,(index//2)*272)
        if mode=="static":
            raw = Image.open(stage/f"r{angle}-1.png").convert("RGBA")
            raw.save(highres/f"{stem}.png")
            image = resize_rgba(raw,SIZE)
            image.save(still)
            overview.paste(image,xy)
            if angle==0:
                for key,sz in (("compact",(64,58)),("standard",(120,108))):
                    tray_icon(raw,sz).save(TRAY/f"building-13-{key}.png")
        else:
            sheet = Image.new("RGBA",(SIZE[0]*8,SIZE[1]))
            for frame in range(8):
                image = resize_rgba(Image.open(stage/f"r{angle}-{frame+1}.png"),SIZE)
                assert image.getchannel("A").getextrema() == (0,255)
                if frame==0:
                    assert image.tobytes()==Image.open(still).convert("RGBA").tobytes()
                sheet.paste(image,(frame*SIZE[0],0))
                preview[frame].alpha_composite(image,xy)
            sheet.save(WORLD/f"{stem}-working.png")
    if mode=="static":
        overview.save(SOURCE/"four-views.png")
        metadata={"frame_px":SIZE,"fps":8,"columns":8,"loop":True,"first_cell_is_still":True,
                  "coordinates":"UV from top left of an uncropped frame","directions":json.loads((stage/"projection.json").read_text())}
        (SOURCE/"sawmill.json").write_text(json.dumps(metadata,indent=2)+"\n")
    else:
        preview[0].save(SOURCE/"working.webp",save_all=True,append_images=preview[1:],lossless=True,duration=125,loop=0,method=6)


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage",type=Path)
    parser.add_argument("mode",choices=["static","working"])
    args=parser.parse_args()
    pack(args.stage,args.mode)
