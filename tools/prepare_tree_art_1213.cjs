// Run at the project root with Node + Sharp. Pass --publish to replace the seven approved sprites.
const fs = require('node:fs')
const crypto = require('node:crypto')
const sharp = require('sharp')

const dir = 'assets/source/tree-art-1213'
const manifest = 'assets/processed/manifest.json'
const sha = data => crypto.createHash('sha256').update(data).digest('hex')
const round = v => Math.round(v * 2) / 2
// Source rectangle, resized content width, grass left/right corners and trunk entry point.
// Keep the canvas and transparent swing margin independent of the crown silhouette.
const parts = [
  [2, [156, 122, 480, 576], 234, [209, 509, 437, 509], [328, 498]],
  [3, [812, 86, 1048, 574], 178, [829, 511, 1031, 512], [928, 509]],
  [4, [44, 744, 588, 1160], 360, [194, 1087, 452, 1086], [318, 1074]],
  [5, [704, 770, 1140, 1158], 363, [803, 1086, 1049, 1085], [926, 1075]],
  [16, [0, 24, 768, 568], 250, [11, 383, 760, 379]],
  [17, [768, 42, 1536, 568], 250, [773, 382, 1525, 379]],
  [8, [315, 534, 1205, 1020], 205],
]

async function prepare([slot, box, width, ground, trunk], item) {
  const source = dir + (trunk ? '/trees-final.png' : '/rocks.png')
  const input = fs.readFileSync(source)
  const [left, top, right, bottom] = box
  // The wide crowns need more than 256 texels to cover a four-cell plot at native scale.
  const [cw, ch] = item.output_size.map(n => slot === 4 || slot === 5 ? n * 1.5 : n)
  const sw = right - left, sh = bottom - top
  const height = Math.round(width * sh / sw)
  const dx = Math.floor((cw - width) / 2), dy = Math.floor((ch - height) / 2)
  const crop = await sharp(input).extract({ left, top, width: sw, height: sh }).ensureAlpha().raw().toBuffer()
  // The two rock rows overlap vertically only in the empty space between silhouettes.
  for (let i = 3; i < crop.length; i += 4) {
    const pixel = (i - 3) / 4
    const x = left + pixel % sw, y = top + Math.floor(pixel / sw)
    const adjacent = !trunk && y >= 530 && y < 568 && ((x > 590 && x < 970) !== (slot === 8))
    crop[i] = adjacent ? 0 : Math.max(0, Math.min(255, Math.round((crop[i] - 66) * 255 / 169)))
  }

  // Sharp resizes RGBA in premultiplied space. Do not shrink more than 2x per pass.
  let w = sw, h = sh, buf = crop
  while (w > width || h > height) {
    const nw = Math.max(width, Math.ceil(w / 2)), nh = Math.max(height, Math.ceil(h / 2))
    buf = await sharp(buf, { raw: { width: w, height: h, channels: 4 } })
      .resize(nw, nh, { fit: 'fill', kernel: 'lanczos3' }).raw().toBuffer()
    w = nw
    h = nh
  }
  const raw = { width: cw, height: ch, channels: 4 }
  const padded = await sharp(buf, { raw: { width, height, channels: 4 } })
    .extend({ left: dx, right: cw - width - dx, top: dy, bottom: ch - height - dy,
      background: { r: 0, g: 0, b: 0, alpha: 0 } }).raw().toBuffer()
  let x0 = cw, y0 = ch, x1 = 0, y1 = 0, visible = 0, opaque = 0
  for (let i = 3; i < padded.length; i += 4) {
    if (padded[i] < 8) { padded[i] = 0; continue }
    const index = (i - 3) / 4
    const x = index % cw, y = Math.floor(index / cw)
    x0 = Math.min(x0, x); y0 = Math.min(y0, y)
    x1 = Math.max(x1, x + 1); y1 = Math.max(y1, y + 1)
    visible++
    if (padded[i] === 255) opaque++
  }
  if (!opaque || Math.min(x0, cw - x1) < (trunk ? cw * 0.036 : 2) || y0 < 2 || y1 > ch - 2)
    throw new Error('Check silhouette ' + item.id)
  const png = await sharp(padded, { raw }).png().toBuffer()
  const xy = (x, y) => [round((x - left) * width / sw + dx), round((y - top) * height / sh + dy)]
  const center = ground && xy((ground[0] + ground[2]) / 2, (ground[1] + ground[3]) / 2)
  const anchor = trunk ? xy(...trunk) : center || [Math.round(cw / 2), y1]
  const base = ground && round((ground[2] - ground[0]) * width / sw)
  const scale = base ? 128 / base : 1
  console.log(item.id, 'bounds', [x0,y0,x1,y1], 'base', center, base, 'anchor', anchor)
  const record = { id: item.id, scenario: item.scenario, category: item.category, semantic: item.semantic,
    output: item.output, source, crop_box: box, output_size: [cw,ch], anchor_recommendation: anchor,
    source_sha256: sha(input), output_sha256: sha(png), alpha_bbox: [x0,y0,x1,y1],
    visible_alpha_pixels: visible, opaque_alpha_pixels: opaque,
    display_px: [Math.round(cw * scale), Math.round(ch * scale)], filter: 'linear_mipmap', mipmaps: true,
    anchor_type: trunk ? 'tree_root' : ground ? 'ground_center' : 'bottom_center' }
  if (ground) Object.assign(record, { ground_center: center, ground_width: base })
  return {record, png}
}

async function run() {
  const previous = fs.readFileSync(manifest, 'utf8')
  const data = JSON.parse(previous)
  // Replace only approved entries. Keep unrelated numeric precision and whitespace intact.
  let next = previous
  const line = previous.includes('\r\n') ? '\r\n' : '\n'
  const entry = r => JSON.stringify(r, null, 2).replace(/\n/g, line + '    ')
  const saved = ['records','rock-records'].flatMap(file => JSON.parse(fs.readFileSync(dir + '/previous/' + file + '.json')))
  const pending = []
  for (const part of parts) {
    const id = (part[0] === 8 ? 'mine' : 'main') + '.decoration.' + String(part[0]).padStart(3, '0')
    const index = data.items.findIndex(r => r.id === id)
    const prior = saved.find(r => r.id === id)
    const {record, png} = await prepare(part, prior)
    const current = data.items[index]
    if (![prior, record].some(r => JSON.stringify(r) === JSON.stringify(current)) ||
        sha(fs.readFileSync(current.output)) !== current.output_sha256 ||
        sha(fs.readFileSync(dir + '/previous/item-' + id.slice(-3) + '.png')) !== prior.output_sha256)
      throw new Error('Asset or archive changed: ' + id)
    if (!next.includes(entry(current))) throw new Error('Unexpected entry format ' + id)
    next = next.replace(entry(current), entry(record))
    pending.push({record, png})
  }
  if (!process.argv.includes('--publish') || next === previous) return
  if (fs.readFileSync(manifest, 'utf8') !== previous) throw new Error('Manifest changed')
  for (const {record, png} of pending) fs.writeFileSync(record.output, png)
  fs.writeFileSync(manifest, next)
}

run().catch(e => { console.error(e); process.exitCode = 1 })
