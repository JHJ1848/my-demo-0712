// Run with Node and Sharp. Preview first, then pass --publish after checking the contact sheets.
const fs = require('node:fs')
const { createHash } = require('node:crypto')
const sharp = require('sharp')
const sourceDir = 'assets/source/main/resources-1212'
const preview = 'output/tree-1212'
const manifest = 'assets/processed/manifest.json'
const sha = bytes => createHash('sha256').update(bytes).digest('hex')
// Box centers align the trunk or stone base with the middle of the footprint.
const parts = [
  ['001', 'stump', 'meadow', [10, 156, 400, 412]],
  ['002', 'pine', 'trees', [154, 7, 546, 603]],
  ['003', 'poplar', 'trees', [685, 7, 1081, 605]],
  ['004', 'cedar', 'trees', [89, 612, 587, 1216]],
  ['005', 'apple', 'trees', [644, 612, 1132, 1218]],
  ['016', 'granite', 'meadow', [414, 890, 830, 1226]],
  ['017', 'slate', 'meadow', [837, 890, 1254, 1227]],
  [null, 'raspberry', 'meadow', [844, 495, 1242, 843]],
  [null, 'pumpkin', 'meadow', [0, 897, 411, 1234]]
]

async function bake([slot, name, sheet, box]) {
  const source = sourceDir + '/' + sheet + '.png'
  const [left, top, right, bottom] = box
  let width = right - left, height = bottom - top
  const input = fs.readFileSync(source)
  let data = await sharp(input).extract({ left, top, width, height }).raw().toBuffer()
  // Remove the diffuse colored matte without filling the sky gaps between branches.
  for (let i = 3; i < data.length; i += 4) {
    data[i] = Math.round(255 * Math.min(1, Math.max(0, (data[i] - 76) / 156)))
  }
  const targetHeight = 2 * Math.round(64 * height / width)
  while (width > 128 || height > targetHeight) {
    const w = Math.max(128, Math.ceil(width / 2)), h = Math.max(targetHeight, Math.ceil(height / 2))
    data = await sharp(data, { raw: { width, height, channels: 4 } })
      .resize(w, h, { kernel: 'lanczos3', fit: 'fill' }).raw().toBuffer()
    width = w
    height = h
  }
  // Remove ringing outside the silhouette so the last visible row anchors the sprite.
  let x0 = width, y0 = height, x1 = 0, y1 = 0, visible = 0, opaque = 0
  for (let i = 3; i < data.length; i += 4) {
    if (data[i] < 9) {
      data.fill(0, i - 3, i + 1)
      continue
    }
    const x = (i >> 2) % width, y = Math.floor((i >> 2) / width)
    x0 = Math.min(x0, x)
    x1 = Math.max(x1, x + 1)
    y0 = Math.min(y0, y)
    y1 = Math.max(y1, y + 1)
    visible++
    if (data[i] === 255) opaque++
  }
  const png = await sharp(data, { raw: { width, height, channels: 4 } }).png().toBuffer()
  const record = {
    source, crop_box: box, output_size: [width, height], anchor_recommendation: [64, y1],
    source_sha256: sha(input), output_sha256: sha(png), alpha_bbox: [x0, y0, x1, y1],
    visible_alpha_pixels: visible, opaque_alpha_pixels: opaque, display_px: [64, height / 2],
    filter: 'linear_mipmap', mipmaps: true
  }
  console.log(name, record.output_size, record.alpha_bbox, record.anchor_recommendation)
  return { slot, name, record, png }
}

async function previewSheets(sprites) {
  fs.mkdirSync(preview, { recursive: true })
  const width = 9 * 152
  const layers = []
  for (const [i, sprite] of sprites.entries()) {
    for (const [size, base] of [[128, 211], [128, 431], [128, 657], [64, 771], [32, 837]]) {
      const { data, info } = await sharp(sprite.png).resize(size).png().toBuffer({ resolveWithObject: true })
      layers.push({ input: data, left: 152 * i + (152 - size) / 2, top: base - info.height })
    }
  }
  const dark = await sharp({ create: { width, height: 220, channels: 3, background: '#19232b' } }).png().toBuffer()
  const grass = await sharp('assets/processed/main/background/background.png')
    .extract({ left: 24, top: 220, width, height: 414 }).png().toBuffer()
  await sharp({ create: { width, height: 854, channels: 3, background: '#fcfbf6' } })
    .composite([{ input: dark, top: 220, left: 0 }, { input: grass, top: 440, left: 0 }, ...layers])
    .png().toFile(preview + '/resources.png')
}

function publish(sprites) {
  const original = fs.readFileSync(manifest, 'utf8')
  const nl = original.includes('\r\n') ? '\r\n' : '\n'
  const encode = item => JSON.stringify(item, null, 2).split('\n').map(l => '    ' + l).join(nl)
  const items = JSON.parse(original).items
  const previous = sourceDir + '/previous'
  const backups = []
  const updates = []
  let text = original
  for (const { slot, name, png, record } of sprites) {
    if (!slot) {
      updates.push([sourceDir + '/candidates/' + name + '.png', png])
      continue
    }
    const old = items.find(item => item.id === 'main.decoration.' + slot)
    const { id, scenario, category, semantic, output } = old
    if (output !== 'assets/processed/main/decoration/item-' + slot + '.png' ||
        sha(fs.readFileSync(output)) !== old.output_sha256 || !text.includes(encode(old))) {
      throw Error('Check existing decoration ' + slot)
    }
    if (old.source !== record.source) backups.push(old)
    // Historical splitter metrics belong only to the archived sheet.
    text = text.replace(encode(old), encode({ id, scenario, category, semantic, output, ...record }))
    updates.push([output, png])
  }
  if (backups.length) {
    fs.mkdirSync(previous, { recursive: true })
    fs.writeFileSync(previous + '/records.json', JSON.stringify(backups, null, 2), { flag: 'wx' })
    for (const old of backups) fs.copyFileSync(old.output, previous + '/' + old.output.split('/').pop(), fs.constants.COPYFILE_EXCL)
  }
  fs.mkdirSync(sourceDir + '/candidates', { recursive: true })
  if (fs.readFileSync(manifest, 'utf8') !== original) throw Error('Manifest changed during bake')
  for (const [path, png] of updates) fs.writeFileSync(path, png)
  if (original !== text) fs.writeFileSync(manifest, text)
}

async function main() {
  const sprites = await Promise.all(parts.map(bake))
  await previewSheets(sprites)
  if (process.argv.includes('--publish')) publish(sprites)
}

main()
