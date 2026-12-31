// The single-step and whole-approach experiments have different starting conditions.
const fs = require('node:fs'), path = require('node:path');
const {createCanvas} = require('@napi-rs/canvas');
const out = path.resolve(__dirname, '../../../outputs/peer-passage');
const file = path.join(out, 'space.json');
const {diameter, runs} = JSON.parse(fs.readFileSync(
  fs.existsSync(file) ? file : path.join(__dirname, 'space.json'), 'utf8'));
const conditions = [
  ['stranger', '双方とも低い'], ['middle', '双方とも中程度'], ['close', '双方とも高い'],
  ['control', '親密度の補正なし'], ['a_close', 'A→B 高   /   B→A 低'], ['b_close', 'A→B 低   /   B→A 高']
].map(([mode, title]) => {
  const history = from => runs.find(r => r.mode === mode && r.from === from).history;
  const early = history(1).filter(f => f.t >= 1 && f.t <= 30);
  const step = history(25).find(f => f.t === 25);
  if (!step || early.length !== 30 || early.some((f, i) => f.t !== i + 1))
    throw Error('Incomplete space comparison for ' + mode);
  return {mode, title, step, early};
});
const canvas = createCanvas(1620, 1620), c = canvas.getContext('2d');
c.scale(1.5, 1.5);
const ink = '#192f3b', slate = '#496370', faint = '#dce6e9', teal = '#087362', red = '#b23c32';
const colors = ['#007099', '#ba5416'];
function label(s, x, y, size = 16, color = ink, bold = false, align = 'left') {
  c.font = (bold ? 'bold ' : '') + size + 'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  c.fillStyle = color;
  c.textAlign = align;
  c.textBaseline = 'middle';
  c.fillText(s, x, y);
}
function rect(x, y, w, h, color) {
  c.fillStyle = color;
  c.fillRect(x, y, w, h);
}
function circle([x, y], r, color, outline = false, dashed = false) {
  c.beginPath();
  c.arc(x, y, r, 0, Math.PI * 2);
  c.fillStyle = outline ? color + (dashed ? '00' : '20') : color;
  c.fill();
  if (!outline) return;
  c.lineWidth = dashed ? 1.3 : 2;
  c.setLineDash(dashed ? [4, 4] : []);
  c.strokeStyle = dashed ? color + '95' : color;
  c.stroke();
  c.setLineDash([]);
}
function polyline(points, color, width) {
  c.strokeStyle = color;
  c.lineWidth = width;
  c.lineJoin = 'round';
  c.beginPath();
  c.moveTo(...points[0]);
  for (const p of points.slice(1)) c.lineTo(...p);
  c.stroke();
}
function pathArrow(points, color) {
  polyline(points, color, 2.6);
  circle(points[0], 3.5, color);
  const [x, y] = points.at(-1);
  const prev = points.findLast(([u, v]) => Math.hypot(x - u, y - v) > 1e-5);
  if (!prev) return;
  c.save();
  c.translate(x, y);
  c.rotate(Math.atan2(y - prev[1], x - prev[0]));
  c.beginPath();
  c.moveTo(0, 0);
  c.lineTo(-10, -5);
  c.lineTo(-10, 5);
  c.closePath();
  c.fillStyle = color;
  c.fill();
  c.restore();
}
function choice({turn, pace}) {
  if (pace == null || turn == null) return '—';
  if (!pace) return '停止';
  const side = !turn ? '直進' : (turn > 0 ? '右' : '左') + Math.abs(turn) + '°';
  return side + (pace === 1 ? '' : pace === .5 ? ' 半歩' : ' ×' + pace);
}
const speed = v => v < .0001 ? '<0.0001' : v.toFixed(4);

// Shared world origin and physical scale across all six cards.
const points = conditions.flatMap(({step}) => step.paths.flat());
const [[x0, x1], [z0, z1]] = [0, 1].map(axis => {
  const values = points.map(p => p[axis]);
  return [Math.min(...values), Math.max(...values)];
});
const scale = Math.min(299 / (x1 - x0 + diameter), 148 / (z1 - z0 + diameter));
rect(0, 0, 1080, 1080, '#f1f5f5');
label('親密度とパーソナルスペース   /   AとBの25秒目', 24, 32, 25, ink, true);
colors.forEach((col, i) => {
  circle([924 + i * 74, 31], 9, col, true);
  label('AB'[i], 941 + i * 74, 31, 18, col, true);
});
label('開始時の中心間距離は共通で ' + conditions[0].step.before.toFixed(3) +
  ' LW。破線が開始時、実線が終了時の身体。矢印は実際の移動で、角度は予定方向からの補正。', 24, 68, 14, slate);
conditions.forEach(({mode, title, step}, i) => {
  const x = 24 + (i % 3) * 348, y = 94 + Math.floor(i / 3) * 285;
  rect(x, y, 336, 273, 'white');
  rect(x, y, 336, 37, mode === 'control' ? slate : i < 3 ? ink : teal);
  label(title, x + 168, y + 18, 17, 'white', true, 'center');
  const paths = step.paths.map(poly => poly.map(([u, v]) =>
    [x + 168 + scale * (u - (x0 + x1) / 2), y + 120 - scale * (v - (z0 + z1) / 2)]));
  paths.forEach((p, k) => circle(p[0], scale * diameter / 2, colors[k], true, true));
  paths.forEach((p, k) => circle(p.at(-1), scale * diameter / 2, colors[k], true));
  paths.forEach((p, k) => pathArrow(p, colors[k]));
  ['npc_a', 'npc_b'].forEach((id, k) => {
    const actor = step.actors.find(a => a.id === id);
    label('AB'[k] + '  ' + choice(actor), x + 15 + k * 159, y + 214, 15, colors[k], true);
  });
  rect(x + 14, y + 232, 308, 1, faint);
  label('最小 ' + step.closest.toFixed(3) + ' LW', x + 15, y + 252, 16, ink, true);
  const hit = step.impact > 0;
  label(hit ? '衝突 ' + speed(step.impact) + ' LW/s' : '衝突なし',
    x + 321, y + 252, 14, hit ? red : teal, true, 'right');
});

label('1秒目から適用した場合   /   30秒間の距離と衝突', 24, 690, 20, ink, true);
label('1区間は1秒。赤い点は衝突を含む区間、縦線は25秒目。', 1056, 690, 14, slate, false, 'right');
rect(24, 719, 1032, 306, 'white');
label('親密度', 42, 741, 14, slate, true);
const headings = [['毎秒の最小距離', 350], ['最小距離', 582], ['最接近', 690],
  ['衝突を含む区間', 808], ['最大衝突速度', 964]];
for (const [name, x] of headings) label(name, x, 741, 14, slate, true, 'center');
const maxGap = Math.max(...conditions.flatMap(({early}) => early.map(f => f.closest)));
conditions.forEach(({title, early}, i) => {
  const y = 784 + 43 * i;
  rect(40, y - 22, 1000, 1, faint);
  label(title, 42, y, 15, ink, true);
  const trace = early.map(f => [205 + (f.t - 1) * 10,
    y + 13 - 26 * (f.closest - diameter) / (maxGap - diameter || 1)]);
  rect(205, y + 13, 290, 1, faint);
  rect(trace[24][0], y - 16, 1, 32, '#9cb5be');
  polyline(trace, teal, 1.85);
  early.forEach((f, k) => { if (f.impact > 0) circle(trace[k], 3.25, red); });
  const minGap = Math.min(...early.map(f => f.closest));
  const firstMin = early.find(f => f.closest <= minGap + 1e-9).t;
  const hits = early.filter(f => f.impact > 0);
  label(minGap.toFixed(3) + ' LW', 582, y, 15, ink, true, 'center');
  label(firstMin + '秒目', 690, y, 15, ink, false, 'center');
  label(hits.length + '区間', 808, y, 15, hits.length ? red : teal, true, 'center');
  label(hits.length ? speed(Math.max(...hits.map(f => f.impact))) + ' LW/s' : '—',
    964, y, 15, ink, false, 'center');
});
label('中心間距離が ' + diameter.toFixed(3) +
  ' LW で身体が触れる。衝突速度は接触時に中心間距離が縮む速さ。最接近は最小距離を最初に記録した秒。', 24, 1052, 14, slate);
fs.mkdirSync(out, {recursive: true});
fs.writeFileSync(path.join(out, 'space.png'), canvas.toBuffer('image/png'));
