// Offline figure for the initial paired exposures. Read after timing has stopped.
// node godot_eyes.cjs DIR [prefix]   (defaults to start_npc_{a,b,c,d}.json)
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
const { deflateSync, crc32 } = require('node:zlib');
const [folder, prefix = 'start'] = process.argv.slice(2);
assert(folder && /^[a-z0-9_-]+$/i.test(prefix), 'Expected run folder and optional exposure prefix');

function word(value) {
  const bytes = Buffer.alloc(4);
  bytes.writeUInt32BE(value);
  return bytes;
}
function chunk(kind, bytes) {
  const data = Buffer.concat([Buffer.from(kind), bytes]);
  return Buffer.concat([word(bytes.length), data, word(crc32(data))]);
}
// Lossless opaque 8-bit RGB PNGs. No remote resources or client-side scripts.
function png(width, height, colors) {
  const scanlines = Buffer.alloc((3 * width + 1) * height);
  let offset = 0;
  for (let y = 0; y < height; ++y) {
    ++offset; // PNG filter 0
    for (let x = 0; x < width; ++x) {
      scanlines.writeUIntBE(colors[y * width + x], offset, 3);
      offset += 3;
    }
  }
  const header = Buffer.concat([word(width), word(height), Buffer.from([8, 2, 0, 0, 0])]);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', header),
    chunk('IDAT', deflateSync(scanlines)), chunk('IEND', Buffer.alloc(0))]).toString('base64');
}

// Same display threshold as godot_audit.jl. No bearing on LW observations.
const depthMarkLW = 0.01;
const counts = { pixels: 0, rgb: 0, missing: 0, depth: 0, marked: 0, known: 0 };
let timestamp, width, height;
function exposure(backend, actor) {
  const file = path.join(folder, backend, prefix + '_' + actor + '.json');
  const { a, t, images } = JSON.parse(fs.readFileSync(file, 'utf8'));
  assert.equal(a, actor, file);
  assert(Number.isFinite(t) && t >= 0, file);
  timestamp ??= t;
  assert.equal(t, timestamp, file);
  if (prefix === 'start') assert.equal(t, 0, file);
  assert.equal(images.length, 2, file);
  width ??= images[0].rgb[0].length;
  height ??= images[0].rgb.length;
  assert(width === 2 * height && height > 0, file);
  return images.map(({ rgb, depth }) => {
    for (const channel of [rgb, depth]) {
      assert(channel.length === height && channel.every(row => row.length === width), file);
    }
    const colors = rgb.flat(), distances = depth.flat();
    assert(colors.every(c => Number.isInteger(c) && c >= 0 && c <= 0xffffff), file);
    assert(distances.every(d => Number.isFinite(d) && d >= 0), file);
    return { colors, distances };
  });
}

// Identical brightness mapping to views.cjs. Compare saved numbers before display conversion.
function shade(d) { return d > 0 ? Math.round(255 / (1 + d / 3)) * 0x010101 : 0; }
const headings = ['OpenCL · 色', 'Godot · 色', 'OpenCL · 奥行き', 'Godot · 奥行き', '差の位置'];
function row(letter) {
  const actor = 'npc_' + letter;
  const ref = exposure('gpu', actor), test = exposure('godot', actor);
  const panels = headings.map(() => []);
  let maxDepthDiff = null, rgbDiff = 0;
  for (const side of [0, 1]) {
    const baseline = ref[side], other = test[side];
    const diff = baseline.colors.map((color, i) => {
      const a = baseline.distances[i], b = other.distances[i];
      const rgb = color !== other.colors[i];
      const missing = (a === 0) !== (b === 0);
      ++counts.pixels;
      if (rgb) { ++counts.rgb; ++rgbDiff; }
      if (missing) ++counts.missing;
      if (a && b) {
        ++counts.known;
        if (a !== b) ++counts.depth;
        if (Math.abs(a-b) > depthMarkLW) ++counts.marked;
        maxDepthDiff = Math.max(maxDepthDiff ?? 0, Math.abs(a - b));
      }
      return missing ? 0xffcf62 : rgb ? 0xff746e : Math.abs(a-b) > depthMarkLW ? 0x51bac9 : 0x192934;
    });
    [baseline.colors, other.colors, baseline.distances.map(shade), other.distances.map(shade), diff]
      .forEach((colors, index) => {
        const sideLabel = side === 0 ? '左' : '右';
        panels[index].push(`<img alt="${actor} ${headings[index]} ${sideLabel}" src="data:image/png;base64,${png(width, height, colors)}">`);
      });
  }
  return `<section><h2>${letter.toUpperCase()}</h2>${panels.map((pair, index) =>
    `<figure><figcaption>${headings[index]}</figcaption>${pair.join('')}</figure>`).join('')}
    <small>色の差 ${rgbDiff} 画素　 最大奥行き差 ${maxDepthDiff === null ? '―' : Number(maxDepthDiff.toPrecision(3)) + ' LW'}</small></section>`;
}

const rows = [...'abcd'].map(row).join('\n');
const html = `<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>四軒村　住人の視覚比較</title>
<style>
*{box-sizing:border-box}body{max-width:1500px;margin:auto;padding:2.3vw 3vw;background:#f6f4ed;color:#1f3937;font:15px/1.6 "Yu Gothic UI",Meiryo,sans-serif;font-variant-numeric:tabular-nums}
h1{font-size:clamp(21px,2vw,30px);margin:0}p{margin:.4em 0 .9em}header,section{display:grid;grid-template-columns:2.4rem repeat(5,minmax(0,1fr));gap:6px 1vw;align-items:center}
header{margin:1.2em 0 .6em;text-align:center;font-weight:bold}
section{border-top:1px solid #ced8ce;padding:12px 0}h2{margin:0;font-size:23px}figure{margin:0;display:grid;grid-template-columns:1fr 1fr;gap:2px}
figcaption{display:none}img{width:100%;image-rendering:pixelated}small{grid-column:2/-1;text-align:right;color:#49645e}
aside{display:flex;flex-wrap:wrap;gap:.35em 1.6em;background:#192934;color:white;padding:10px 16px;border-radius:6px}
span:before{content:"";display:inline-block;width:10px;height:10px;background:var(--swatch);margin-right:.55em}
footer{border-top:1px solid #ced8ce;padding-top:1em;color:#49645e;font-size:14px}
@media(max-width:880px){header{display:none}section{grid-template-columns:1fr 1fr;gap:10px}h2,small{grid-column:1/-1}figcaption{display:block;grid-column:1/-1;font-weight:bold;font-size:13px}small{text-align:left}aside{font-size:13px}}
</style>
<h1>四軒村　住人の目に映った景色</h1>
<p>開始から ${timestamp} 秒　各組の左が左向き45°、右が右向き45°。片側 ${width} × ${height} 画素、水平画角110°。中央には重複があります。</p>
<aside><b>全 ${counts.pixels.toLocaleString('ja-JP')} 画素</b><span style="--swatch:#ff746e">色が異なる ${counts.rgb}</span>
<span style="--swatch:#51bac9">奥行き差が ${depthMarkLW} LW 超 ${counts.marked} / 両方で取得 ${counts.known}</span>
<span style="--swatch:#ffcf62">片方だけ奥行き不明 ${counts.missing}</span></aside>
<header><b></b>${headings.map(h => '<div>' + h + '</div>').join('')}</header>
${rows}
<footer>奥行きは撮影方向に沿った距離で、近い面ほど明るく、黒は不明。丸めによる微差まで含めると ${counts.depth} 画素で奥行きが異なります。<br>
差分図では黄色、赤、水色の順に優先し、色が同じで奥行き差が ${depthMarkLW} LW 以下の画素と両方とも不明な同色画素は濃紺で示します。</footer></html>`;
const file = path.join(folder, prefix === 'start' ? 'eyes.html' : 'eyes-' + prefix + '.html');
fs.writeFileSync(file, html);
console.log(file, { timestamp, width, height, ...counts });
