// node lighting_report.cjs DIR — read actual resident cameras after the run.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { crc32, deflateSync } = require('node:zlib');

const dir = process.argv[2];
assert(dir, 'Usage: node lighting_report.cjs DIR');
const { views } = JSON.parse(fs.readFileSync(path.join(dir, 'light_views.json'), 'utf8'));
const scenes = { square: '広場', edge: '村はずれ' };
const moonDays = [...new Set(views.filter(v => v.phase === 'below_horizon' && Number.isFinite(v.moon))
  .map(v => v.day))].sort((a, b) => a - b);
const lunar = moonDays.length !== 0;
if (lunar) assert(moonDays.length === 4 && moonDays.every(Number.isInteger));
const conditions = [
  ['high', 'all', '昼', '太陽が高いとき'],
  ['below_horizon', 'all', '夜', '焚き火と松明'],
  ['below_horizon', 'hearth', '夜', '焚き火だけ'],
  ['below_horizon', 'off', '夜', 'すべて消灯'],
  ['east_low', 'all', '朝', '東の低い太陽'],
  ['west_low', 'all', '夕', '西の低い太陽'],
];

const panelWidth = 128, height = 64, hfov = 110;
const width = 2 * Math.round(panelWidth * 90 / hfov);
const rad = Math.PI / 180, extent = Math.tan(hfov * rad / 2), down = 17 * rad;

// Invert camera.jl's pixel_ray at each original row. In the overlap around
// zero bearing, use the nearer optical axis without blending or double exposure.
function panorama(images) {
  assert.equal(images.length, 2);
  for (const { rgb } of images) {
    assert.equal(rgb.length, height);
    for (const row of rgb) {
      assert.equal(row.length, panelWidth);
      assert(row.every(v => Number.isInteger(v) && v >= 0 && v <= 0xffffffff));
    }
  }
  return Array.from({ length: height }, (_, y) => {
    const forward = Math.cos(down) + (.5 - (y + .5) / height) * extent * Math.sin(down);
    return Array.from({ length: width }, (_, x) => {
      const bearing = ((x + .5) / width - .5) * 180;
      const yaw = bearing < 0 ? -45 : 45;
      const u = .5 + forward * Math.tan((bearing - yaw) * rad) / (2 * extent);
      assert(u >= 0 && u < 1);
      return images[bearing < 0 ? 0 : 1].rgb[y][Math.floor(u * panelWidth)] & 0xffffff;
    });
  });
}

// Opaque RGB PNG, nearest-neighbor enlargement only. Keep dark pixels dark.
function png(rows, scale = 1) {
  function word(n) {
    const bytes = Buffer.alloc(4);
    bytes.writeUInt32BE(n);
    return bytes;
  }
  function chunk(name, data) {
    const body = Buffer.concat([Buffer.from(name), data]);
    return Buffer.concat([word(data.length), body, word(crc32(body))]);
  }
  const stride = 1 + 3 * width * scale;
  const scan = Buffer.alloc(stride * rows.length * scale);
  for (let y = 0; y < rows.length * scale; ++y) {
    const row = rows[Math.floor(y / scale)];
    for (let x = 0; x < width * scale; ++x)
      scan.writeUIntBE(row[Math.floor(x / scale)], y * stride + 1 + x * 3, 3);
  }
  const header = Buffer.concat([word(width * scale), word(rows.length * scale), Buffer.from([8, 2, 0, 0, 0])]);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', header),
    chunk('IDAT', deflateSync(scan)), chunk('IEND', Buffer.alloc(0))]);
}

function section([scene, label]) {
  function frame(phase, mode, time, description, day) {
    const matches = views.filter(v => v.scene === scene && v.phase === phase && v.mode === mode &&
      (day === undefined || v.day === day));
    assert.equal(matches.length, 1, `${scene}/${phase}/${mode}/${day}`);
    const [view] = matches;
    assert(/^npc_[a-z0-9_]+$/i.test(view.actor));
    assert.equal(typeof view.camp, 'boolean');
    for (const n of [view.pixels, view.peers, view.foods, view.torches])
      assert(Number.isInteger(n) && n >= 0);
    return { time, description, view, rows: panorama(view.images) };
  }
  // Keep the original three-panel daylight/night comparison at the
  // previous maximum moonlight level, even when day one is dark.
  const frames = conditions.map(([phase, mode, time, description]) =>
    frame(phase, mode, time, description, phase === 'below_horizon' ? moonDays[2] : undefined));
  const actor = frames[0].view.actor;
  assert(frames.every(f => f.view.actor === actor), `Different residents at ${scene}`);
  const [day, night, , dark] = frames;
  const gap = Array.from({ length: 2 }, () => Array(width).fill(0x475661));
  const strip = [...day.rows, ...gap, ...night.rows, ...gap, ...dark.rows];
  fs.writeFileSync(path.join(dir, `lighting-${scene}.png`), png(strip, 4));

  const photo = ({ time, description, rows }) =>
    `<img alt="${label}の住人視点　${time}・${description}" width="${width}" height="${height}"
           src="data:image/png;base64,${png(rows).toString('base64')}">`;
  let nights = '';
  if (lunar) {
    const darkFrames = [];
    const columns = ['新月', '上弦', '満月', '下弦'].map((title, index) => {
      const number = moonDays[index];
      const off = frame('below_horizon', 'off', title, '消灯', number);
      const lit = frame('below_horizon', 'all', title, '焚き火と松明', number);
      const { shape_lw, color_lw } = off.view;
      assert(Number.isFinite(shape_lw) && Number.isFinite(color_lw));
      assert(off.view.actor === actor && lit.view.actor === actor);
      darkFrames.push(off.rows);
      const sample = (f, caption) => `<figure>
        <figcaption>${caption}</figcaption>${photo(f)}
        <div>他の住人 ${f.view.peers}人　食料 ${f.view.foods}件</div>
      </figure>`;
      return `<div class="phase">
        <h3><i class="phase-${index}" aria-hidden="true"></i>${title}<small>${number}日目</small></h3>
        <div class="range">形 ${shape_lw.toFixed(2)}　色 ${color_lw.toFixed(2)} LW</div>
        ${sample(off,'消灯')}${sample(lit,'焚き火と松明')}
      </div>`;
    });
    const [newMoon, first, full] = darkFrames;
    fs.writeFileSync(path.join(dir, `moon-${scene}.png`),
      png([...newMoon, ...gap, ...first, ...gap, ...full], 4));
    nights = `<div class="moon-grid">${columns.join('')}</div>`;
  }
  const cards = frames.map(f => {
    const { time, description, view } = f;
    return `
    <article>
      ${photo(f)}
      <div>
        <h3><span>${time}</span>${description}</h3>
        <dl>
          <div><dt>深度画素</dt><dd>${view.pixels.toLocaleString('ja-JP')}</dd></div>
          <div><dt>他の住人</dt><dd>${view.peers}</dd></div>
          <div><dt>食料</dt><dd>${view.foods}</dd></div>
          <div><dt>松明</dt><dd>${view.torches}</dd></div>
          <div><dt>拠点の手がかり</dt><dd>${view.camp ? 'あり' : 'なし'}</dd></div>
        </dl>
      </div>
    </article>`;
  }).join('');
  const detail = lunar ? `<details><summary>朝・昼・夕・満月の夜と焚き火だけの条件を詳しく見る</summary>${cards}</details>` : cards;
  return `<section id="${scene}"><h2>${label}　<small>住人 ${actor.slice(4).toUpperCase()}</small></h2>${nights}${detail}</section>`;
}

const html = `<!doctype html>
<html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>四軒村の明かりと住人の視界</title>
<style>
*{box-sizing:border-box}body{max-width:1400px;margin:auto;padding:18px;background:#11191f;color:#edf2f2;font:16px/1.6 system-ui,sans-serif}
h1{font-size:clamp(1.4rem,4vw,2rem);margin:.5em 0}h2{margin:1.4em 0 .45em}p,small,dt{color:#b2c5ce}small{font-size:.7em}
a{color:#ffcf80;text-underline-offset:4px;margin-right:1.4em}
article{display:grid;grid-template-columns:1.5fr minmax(342px,1fr);gap:20px;align-items:center;background:#1d2a32;margin:10px 0;padding:12px;border-radius:10px}
img{width:100%;height:auto;image-rendering:pixelated;display:block}
h3{font-size:1.1rem;margin:0 0 .7em}span{display:inline-block;padding:0 .55em;background:#ffcf80;color:#25200f;border-radius:5px;margin-right:.7em}
dl{display:grid;grid-template-columns:1.25fr repeat(3,1fr) 1.1fr;margin:0;text-align:center;gap:3px}
dt{font-size:.8rem}dd{font-size:1.12rem;font-variant-numeric:tabular-nums;margin:0}
.moon-grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px}
.phase{font-variant-numeric:tabular-nums;border-radius:12px;background:#1a252d;border:1px solid #34434d;padding:14px 0 10px;overflow:hidden}
.phase h3{margin:0;display:flex;align-items:center;gap:10px;padding:0 14px}
.phase small{margin-left:auto;font-weight:400}
.phase i{display:inline-block;border-radius:50%;width:24px;height:24px;border:1px solid #abbccd;background:#0b141d}
.phase .phase-1{background:linear-gradient(90deg,#0b141d 50%,#fff0cc 50%)}
.phase .phase-2{background:#fff0cc}
.phase .phase-3{background:linear-gradient(90deg,#fff0cc 50%,#0b141d 50%)}
.range{padding:8px 14px 4px;color:#c6d9ea}
figure{margin:10px 0 0;font-size:.84rem;color:#bdced9}
figcaption,figure div{padding:4px 14px}
figcaption{color:#d9e3ec}figure+figure figcaption,summary{color:#ffcf80}
summary{cursor:pointer;padding:12px 0}footer{font-size:.87rem;border-top:1px solid #34434d;margin-top:20px}
@media(max-width:1020px){.moon-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:480px){.moon-grid{grid-template-columns:1fr}}
@media(max-width:760px){article{grid-template-columns:1fr;gap:12px;padding:9px}body{padding:10px}dt{font-size:.73rem}}
</style>
<main><h1>四軒村の明かりと住人の視界</h1>
<nav><a href="#square">広場</a><a href="#edge">村はずれ</a></nav>
${lunar ? '<p>距離は、火の光が届かない場所で形や色を見分けられる範囲の目安です。月の図は明るい側を示しています。</p>' : ''}
${Object.entries(scenes).map(section).join('\n')}
<footer>
<p>住人の左右の視野を正面でつなぎ、水平180°で表示しています。縦は元の64行を維持し、明るさは補正していません。
深度画素数は左右各128 × 64画素の合計で、正面付近の重複を含みます。</p>
<p>各地点で住人の位置と向きを固定し、光の条件を変えました。食料の件数には、足元の確認が必要なドングリを含めていません。</p>
</footer>
</main></html>`;
fs.writeFileSync(path.join(dir, 'lighting.html'), html);
