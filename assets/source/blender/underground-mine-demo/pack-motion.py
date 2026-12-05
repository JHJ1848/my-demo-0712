"""Pack the two Blender clips without trimming their shared ground anchor."""
import json
import sys
import zipfile
from pathlib import Path
from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[4]/'tools'))
from prescale_images import alpha_bleed

out=Path(sys.argv[1]).resolve()
counts=(16,64) if '--cart' in sys.argv[2:] else (32,32)
rows=sum(counts)//8
atlas=Image.new('RGBA',(2560,rows*320))
clips={}
meta=dict(frame_size=[320,320],columns=8,rows=rows,fps=10,loop=True,
          anchor_top_left_px=[160,219.15],order='row-major',clips={})
first=0
for name,count in zip(('idle','work'),counts):
    frames=[]
    sheet=Image.new('RGBA',(2560,count//8*320))
    for i in range(count):
        with Image.open(out/'frames'/f'{name}-{i:02}.png') as src:
            assert src.mode=='RGBA' and src.size==(480,480)
            # Premultiply before filtering and extend edge colour for linear sampling.
            frame=src.convert('RGBa').resize((320,320),Image.Resampling.LANCZOS).convert('RGBA')
        frame=alpha_bleed(frame)
        x,y,r,b=frame.getchannel('A').getbbox()
        assert min(x,y,320-r,320-b)>0
        frames.append(frame)
        sheet.paste(frame,(i%8*320,i//8*320))
    assert len({f.tobytes() for f in frames})>=count//2
    sheet.save(out/f'{name}.png')
    atlas.paste(sheet,(0,first//8*320))
    clips[name]=frames
    meta['clips'][name]=dict(first_frame=first,count=count,sheet=name+'.png')
    first+=count
atlas.save(out/'mine-actions.png')
(out/'mine-actions.json').write_text(json.dumps(meta,indent=2),encoding='utf8')

# Only the viewing GIF uses a background and a common palette to avoid colour flicker.
pairs=[]
for i,right in enumerate(clips['work']):
    left=clips['idle'][i%len(clips['idle'])]
    panel=Image.new('RGB',(640,320),'#eee8da')
    panel.paste(left,(0,0),left)
    panel.paste(right,(320,0),right)
    pairs.append(panel)
palette=pairs[8].quantize(colors=256)
gif=[p.quantize(palette=palette,dither=Image.Dither.NONE) for p in pairs]
gif[0].save(out/'preview.gif',save_all=True,append_images=gif[1:],duration=100,loop=0,optimize=False)
with Image.open(out/'preview.gif') as preview:
    assert preview.n_frames==len(clips['work']) and preview.info['loop']==0
with zipfile.ZipFile(out/'mine-sprites.zip','w',zipfile.ZIP_DEFLATED) as bundle:
    for f in ['idle.png','work.png','mine-actions.png','mine-actions.json','preview.gif']:
        bundle.write(out/f,f)
