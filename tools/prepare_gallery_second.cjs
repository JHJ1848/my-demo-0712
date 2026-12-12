// Run at the repository root with sharp available on NODE_PATH. Source paintings stay intact.
const fs = require("node:fs")
const sharp = require("sharp")

async function bake(index) {
  const name = "town-" + String(index).padStart(2, "0") + ".png"
  const src = "assets/ui/source/town-gallery/" + name
  const dst = "assets/ui/processed/town-gallery/" + name
  const {width, height} = await sharp(src).metadata()
  // The largest exact 16:9 crop avoids both fractional stretching and artificial upscaling.
  const unit = Math.floor(Math.min(width / 16, height / 9))
  const w = 16 * unit, h = 9 * unit
  const left = Math.floor((width - w) / 2), top = Math.floor((height - h) / 2)
  let bytes = await sharp(src).extract({left, top, width: w, height: h}).png().toBuffer()
  let scale = unit
  while (scale > 120) {
    scale = Math.max(120, Math.ceil(scale / 2))
    bytes = await sharp(bytes).resize(16 * scale, 9 * scale, {kernel: sharp.kernel.lanczos3}).png().toBuffer()
  }
  fs.writeFileSync(dst, bytes)
  console.log(JSON.stringify({src,dst,input:[width,height],crop_box:[left,top,left+w,top+h],output:[16*scale,9*scale]}))
}

async function main() {
  fs.mkdirSync("assets/ui/processed/town-gallery", {recursive:true})
  for (let index = 6; index <= 10; ++index) await bake(index)
}
main()
