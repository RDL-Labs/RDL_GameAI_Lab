// Compare actual swept paths and the choices made before each motion.
const fs = require('node:fs'), path = require('node:path');
const {createCanvas} = require('@napi-rs/canvas');
const out = path.resolve(__dirname, '../../../outputs/peer-passage');
const file = path.join(out, 'pain.json');
const {diameter, runs} = JSON.parse(fs.readFileSync(
  fs.existsSync(file) ? file : path.join(__dirname, 'pain.json'), 'utf8'));
const modes = ['old', 'solid', 'pain'].map(mode => runs.find(r => r.mode === mode));
const frame = (run, t) => run.history.find(f => f.t === t);
const times = [25, 26, 27, 28, 29, 30];
const radius = diameter / 2;
const canvas = createCanvas(1620, 1350), c = canvas.getContext('2d');
c.scale(1.5, 1.5);
const ink = '#192f3b', slate = '#496370', base = '#f1f5f5', line = '#dce6e9';
const red = '#ad4035', teal = '#087362', colors = ['#007099', '#ba5416'];
const ids = ['npc_a', 'npc_b'];
function label(s, x, y, size = 16, col = ink, bold = false, align = 'left') {
  c.fillStyle = col;
  c.font = (bold ? 'bold ' : '') + size + 'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  c.textAlign = align;
  c.textBaseline = 'middle';
  c.fillText(s, x, y);
}
function rect(x, y, w, h, fill) {
  c.fillStyle = fill;
  c.fillRect(x, y, w, h);
}
function circle(p, r, col, start = false) {
  c.beginPath();
  c.arc(...p, r, 0, 2 * Math.PI);
  c.fillStyle = start ? '#ffffff00' : col + '24';
  c.fill();
  c.lineWidth = start ? 1.3 : 2;
  c.setLineDash(start ? [4, 4] : []);
  c.strokeStyle = start ? col + '87' : col;
  c.stroke();
  c.setLineDash([]);
}
function trajectory(points, col) {
  c.strokeStyle = c.fillStyle = col;
  c.lineWidth = 2.6;
  c.lineJoin = 'round';
  c.beginPath();
  c.moveTo(...points[0]);
  for (const p of points.slice(1)) c.lineTo(...p);
  c.stroke();
  c.beginPath();
  c.arc(...points[0], 3.5, 0, 2 * Math.PI);
  c.fill();
  const [x, y] = points.at(-1);
  const prev = points.findLast(([a, b]) => Math.hypot(x - a, y - b) > 1e-5);
  if (!prev) return;
  c.save();
  c.translate(x, y);
  c.rotate(Math.atan2(y - prev[1], x - prev[0]));
  c.beginPath();
  c.moveTo(0, 0);
  c.lineTo(-10, 5);
  c.lineTo(-10, -5);
  c.closePath();
  c.fill();
  c.restore();
}
function choice({turn, pace}) {
  if (pace == null || turn == null) return '—';
  if (pace === 0) return '停止';
  const heading = turn === 0 ? '直進' : (turn < 0 ? '左' : '右') + Math.abs(turn) + '°';
  return heading + (pace === 1 ? '' : pace === .5 ? ' 半歩' : ' ×' + pace);
}
// Each row shares a world origin across all modes. Keep a single physical scale.
const rows = times.slice(0, 2).map(t => {
  const frames = modes.map(run => frame(run, t));
  const points = frames.flatMap(f => f.paths.flat());
  const bounds = [0, 1].map(axis => {
    const v = points.map(p => p[axis]);
    return [Math.min(...v) - radius, Math.max(...v) + radius];
  });
  const [[x0, x1], [z0, z1]] = bounds;
  return {frames, x: (x0 + x1) / 2, z: (z0 + z1) / 2,
    scale: Math.min(292 / (x1 - x0), 152 / (z1 - z0))};
});
const scale = Math.min(...rows.map(row => row.scale));
rect(0, 0, 1080, 900, base);
label('AとBの接触   /   身体の重なりと次の一歩', 24, 31, 25, ink, true);
['A', 'B'].forEach((name, i) => {
  circle([923 + i * 75, 31], 9, colors[i]);
  label(name, 940 + i * 75, 31, 18, colors[i], true);
});
label('破線の円が開始時、実線の円が終了時の身体。矢印は実際の軌跡。上が北。中心間の距離が ' +
  diameter.toFixed(3) + ' LW 未満で重なる。', 24, 65, 15, slate);
const headings = ['従来', '重なり防止', '重なり防止 ＋ 痛み'];
for (const [i, heading] of headings.entries()) {
  const x = 99 + i * 322;
  rect(x, 91, 313, 38, i === 2 ? teal : ink);
  label(heading, x + 156, 110, 17, 'white', true, 'center');
  for (const [j, row] of rows.entries()) {
    const y = 129 + j * 238, f = row.frames[i];
    if (!i) label(f.t + '秒目', 24, y + 85, 17, ink, true);
    rect(x, y, 313, 230, 'white');
    const paths = f.paths.map(poly => poly.map(([u, v]) =>
      [x + 156.5 + (u - row.x) * scale, y + 86 - (v - row.z) * scale]));
    paths.forEach((p, k) => circle(p[0], radius * scale, colors[k], true));
    paths.forEach((p, k) => circle(p.at(-1), radius * scale, colors[k]));
    paths.forEach((p, k) => trajectory(p, colors[k]));
    const gap = f.closest - diameter;
    const status = gap < -1e-8 ? '重なり' : gap <= 1e-8 ? '接触' : '接触なし';
    label(status, x + 15, y + 181, 15, gap < -1e-8 ? red : teal, true);
    label('最小 ' + f.closest.toFixed(3) + ' LW', x + 298, y + 181, 17, ink, true, 'right');
    rect(x + 13, y + 196, 287, 1, line);
    ids.forEach((id, k) => {
      const actor = f.actors.find(a => a.id === id);
      label('AB'[k] + '  ' + choice(actor), x + 15 + k * 144, y + 213, 14, colors[k], true);
    });
  }
}
label('痛みあり   /   1秒ごとの衝突と選択', 24, 627, 19, ink, true);
const speeds = modes.slice(1).map(run => frame(run, 26).impact.toFixed(4));
label('角度は予定方向からの補正。26秒目の衝突速度は、痛みで ' +
  speeds.join(' → ') + ' LW/s。', 1056, 627, 14, slate, false, 'right');
const trace = times.map(t => frame(modes[2], t));
const metrics = [
  ['衝突速度の最大値（LW/s）', ink, f => f.impact],
  ...['pain', 'paid'].flatMap(field => ids.map((id, k) => [
    'AB'[k] + (field === 'pain' ? ' の痛み' : ' の痛みによる減点'),
    colors[k], f => f.actors.find(a => a.id === id)[field]
  ]))
];
rect(24, 651, 1031, 201, 'white');
times.forEach((t, j) => label(t + '秒目', 329 + j * 132, 669, 15, slate, true, 'center'));
metrics.forEach(([name, col, get], i) => {
  const y = 702 + 33 * i;
  rect(36, y - 17, 1007, 1, line);
  label(name, 38, y, 15, col, true);
  trace.forEach((f, j) => {
    const v = get(f), x = 329 + j * 132;
    if (v > 0) rect(x - 64, y - 16, 128, 32, col + '10');
    const s = v === 0 ? '0' : v < .0001 ? '< 0.0001' : v.toFixed(4);
    label(s, x, y, 16, v ? col : slate, !!v, 'center');
  });
});
label('衝突速度は接触時に両者の中心が近づく速さ。減点は選んだ動きの得点から痛みによって引かれた量。', 24, 877, 15, slate);
fs.mkdirSync(out, {recursive: true});
fs.writeFileSync(path.join(out, 'pain.png'), canvas.toBuffer('image/png'));
