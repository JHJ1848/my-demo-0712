// From the repository root, run node tools/prepare_guild_skin.cjs with sharp on NODE_PATH.
const fs = require('node:fs')
const sharp = require('sharp')
const { createHash } = require('node:crypto')

const dir = 'assets/ui/processed/guild-skin'
const manifest = 'assets/processed/manifest.json'
const digest = data => createHash('sha256').update(data).digest('hex')
// Exclusive bounds measured against the two 1536 × 1024 sheets. Cuts are in texture pixels.
const frames = [
  ['paper', [25, 52, 750, 508], 480, 302, 52],
  ['slate', [784, 52, 1510, 508], 480, 302, 52],
  ['wood', [19, 579, 508, 766], 200, 76, 26],
  ['teal', [522, 579, 1010, 766], 200, 76, 26],
  ['gold', [1025, 579, 1516, 766], 200, 76, 26],
  ['red', [19, 815, 510, 1003], 200, 76, 26],
  ['iron', [523, 815, 1010, 1003], 200, 76, 26],
  ['coffee', [1025, 815, 1516, 1003], 200, 76, 26]
]
const ornaments = [
  ['crest', [31, 33, 482, 491], 63, 64],
  ['knob', [580, 74, 951, 456], 18, 18],
  ['close', [1088, 73, 1480, 459], 30, 30],
  ['gear', [56, 559, 456, 962], 32, 32],
  ['divider', [520, 707, 1017, 813], 120, 26],
  ['cart', [1083, 587, 1478, 930], 40, 35]
]

// The frame sheet has a translucent cream matte. Keep its contour only near the
// measured rim, with fully opaque paper and enamel. The fittings have real cutouts.
function cleanAlpha(data, width, height, edge) {
  const radius = edge === 52 ? 47 : 57
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const i = 4 * (y * width + x) + 3
      let coverage = (data[i] - 24) / 216
      if (edge) {
        const dx = radius - Math.min(x, width - 1 - x) - 0.5
        const dy = radius - Math.min(y, height - 1 - y) - 0.5
        const inside = radius - Math.hypot(Math.max(0, dx), Math.max(0, dy))
        coverage = inside > 4 ? 1 : inside < -3 ? 0 : (data[i] - 190) / 48
      }
      data[i] = Math.round(255 * Math.min(1, Math.max(0, coverage)))
    }
  }
}

async function bake(source, [name, box, width, height, edge = 0]) {
  const [left, top, right, bottom] = box
  let w = right - left, h = bottom - top
  const input = fs.readFileSync(source)
  let pixels = await sharp(input).extract({ left, top, width: w, height: h }).ensureAlpha().raw().toBuffer()
  cleanAlpha(pixels, w, h, edge)
  // Sharp premultiplies RGBA for resize. Materialize every step to cap reduction at 2:1.
  while (w > width || h > height) {
    const nextW = Math.max(width, Math.ceil(w / 2)), nextH = Math.max(height, Math.ceil(h / 2))
    pixels = await sharp(pixels, { raw: { width: w, height: h, channels: 4 } })
      .resize(nextW, nextH, { fit: 'fill', kernel: 'lanczos3' }).raw().toBuffer()
    w = nextW
    h = nextH
  }
  const output = dir + '/guild-' + name + '.png'
  const png = await sharp(pixels, { raw: { width, height, channels: 4 } }).png().toBuffer()
  fs.writeFileSync(output, png)
  const id = 'ui.town-skin.guild-' + name
  return {
    id, logical_id: id, scenario: 'ui', category: 'component', source, source_path: source,
    output, runtime_path: output, crop_box: box, output_size: [width, height],
    display_px: edge === 52 ? [380, 360] : edge ? [105, 38] : [width, height],
    source_sha256: digest(input), output_sha256: digest(png), filter: 'linear_mipmap', mipmaps: true, slice_px: edge
  }
}

async function main() {
  fs.mkdirSync(dir, { recursive: true })
  const rows = []
  for (const [sheet, parts] of [['frames', frames], ['ornaments', ornaments]]) {
    for (const part of parts) rows.push(await bake('assets/ui/source/guild-skin/' + sheet + '.png', part))
  }
  // Replace only these records. Other contributors own the rest of the manifest.
  const original = fs.readFileSync(manifest, 'utf8')
  const nl = original.includes('\r\n') ? '\r\n' : '\n'
  const tail = nl + '  ],' + nl + '  "backgrounds": ['
  const existing = JSON.parse(original).items
  let text = original
  for (const row of rows) {
    const old = existing.find(item => item.id === row.id)
    const encode = item => JSON.stringify(item, null, 2).split('\n').map(s => '    ' + s).join(nl)
    const marker = old ? encode(old) : tail
    if (!text.includes(marker)) throw Error('Check manifest formatting for ' + row.id)
    text = text.replace(marker, old ? encode(row) : ',' + nl + encode(row) + tail)
  }
  JSON.parse(text)
  if (text !== original) fs.writeFileSync(manifest, text)
}

main()
