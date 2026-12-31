// One cell per matched seed. A–B is a subset of the all-pairs count.
const fs = require('node:fs'), path = require('node:path');
const {createCanvas} = require('@napi-rs/canvas');
const out = path.resolve(__dirname, '../../../outputs/peer-passage');
const file = path.join(out, 'space_outings.json');
const {seeds, seconds, runs} = JSON.parse(fs.readFileSync(
  fs.existsSync(file) ? file : path.join(__dirname, 'space_outings.json'), 'utf8'));
const conditions = [
  ['control', '親密度の補正なし'], ['stranger', '全員  低'], ['all_middle', '全員  中'], ['all_close', '全員  高'],
  ['middle', 'A・B 双方  中'], ['close', 'A・B 双方  高'], ['a_close', 'A → B のみ高い'], ['b_close', 'B → A のみ高い']
];
if (seeds.length !== 6 || new Set(seeds).size !== seeds.length || runs.length !== seeds.length * conditions.length)
  throw Error('Expected eight conditions and six matched seeds');
const rows = conditions.map(([mode, title]) => {
  const trials = seeds.map(seed => {
    const matched = runs.filter(r => r.mode === mode && r.seed === seed);
    if (matched.length !== 1) throw Error('Missing or duplicate run ' + mode + ' ' + seed);
    const r = matched[0];
    if (![r.contacts, r.ab_contacts, r.returns, r.departures, r.loaded, r.unloaded]
      .every(n => Number.isSafeInteger(n) && n >= 0) || r.ab_contacts > r.contacts ||
      r.loaded > r.returns || r.returns > r.departures) throw Error('Invalid run ' + mode + ' ' + seed);
    return r;
  });
  const total = k => trials.reduce((n, r) => n + r[k], 0);
  return {title, cells: trials.map(r => r.contacts), contacts: total('contacts'), ab: total('ab_contacts'),
    returns: total('returns'), departures: total('departures'), loaded: total('loaded'), unloaded: total('unloaded')};
});
const peak = Math.max(1, ...runs.map(r => r.contacts));
const canvas = createCanvas(1920, 1230), c = canvas.getContext('2d');
c.scale(1.5, 1.5);
const ink = '#192f3b', slate = '#496370', faint = '#dce6e9', green = '#087362', blue = '#006991';
function text(value, x, y, size = 16, color = ink, bold = false, align = 'center') {
  c.font = (bold ? 'bold ' : '') + size + 'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  c.fillStyle = color;
  c.textAlign = align;
  c.textBaseline = 'middle';
  c.fillText(String(value), x, y);
}
function rect(x, y, w, h, color) {
  c.fillStyle = color;
  c.fillRect(x, y, w, h);
}
function tint(n) {
  return 'rgba(10, 132, 170, ' + (n === 0 ? .035 : .07 + .29 * n / peak) + ')';
}
rect(0, 0, 1280, 820, '#f1f5f5');
text('親しさによる接触と帰還の違い', 28, 37, 29, ink, true, 'left');
text('四軒村   /   4人   ×   6シード   ×   各' + seconds + '秒', 1251, 38, 19, slate, true, 'right');
text('出発時から比較。どの条件でも身体のすり抜けを防ぎ、接触の痛みを次の一歩に反映。', 29, 79, 16, slate, false, 'left');
text('接触が多いほど濃い青', 1085, 79, 15, slate, false, 'right');
for (let j = 0; j < 5; j++) rect(1100 + j * 31, 70, 28, 17, tint(peak * j / 4));

rect(24, 112, 1232, 612, '#ffffff');
for (const [x, w, title, col] of [[24, 191, '親密度', ink], [216, 510, 'シード別の接触場面（全6組）', ink],
  [727, 179, '接触の合計', blue], [907, 349, '帰還と荷下ろしの合計', green]]) {
  rect(x, 112, w, 40, col);
  text(title, x + w / 2, 132, 17, '#ffffff', true);
}
text('条件', 43, 173, 15, slate, true, 'left');
seeds.forEach((seed, j) => text(seed, 258.5 + 85 * j, 173, 15, slate, true));
for (const [x, title] of [[766, '全組'], [854, 'うちA・B'], [972, '帰還 / 出発'], [1089, '食料あり'], [1197, '荷下ろし']])
  text(title, x, 173, 15, slate, true);
for (const [group, heading] of [
  '全員の初期の親密度をそろえて比較',
  'AとBの間だけ変更　　ほかの5組と、矢印の逆向きは低い状態から開始'
].entries()) {
  const top = 194 + group * 268;
  rect(24, top, 1232, 37, '#e5eff1');
  text(heading, 43, top + 18, 16, ink, true, 'left');
  rows.slice(group * 4, group * 4 + 4).forEach((r, i) => {
    const y = top + 65 + i * 56;
    text(r.title, 43, y, 17, ink, true, 'left');
    r.cells.forEach((n, j) => {
      const x = 216 + 85 * j;
      rect(x + 1, y - 26, 83, 52, tint(n));
      text(n, x + 42.5, y, 22, n ? ink : slate, n > 0);
    });
    text(r.contacts, 766, y, 24, blue, true);
    text(r.ab, 854, y, 20, slate);
    text(r.returns + ' / ' + r.departures, 972, y, 21, green, true);
    text(r.loaded + '回', 1089, y, 18);
    text(r.unloaded + '個', 1197, y, 18);
    rect(906, y - 28, 1, 56, faint);
    rect(35, y + 27, 1210, 1, faint);
  });
}
text('接触は同じ2人が触れ続けた間を1場面とし、離れて再び触れたら別に数える。A・Bの接触は全組の内数。', 28, 757, 16, slate, false, 'left');
text('帰還は探索に出て拠点へ戻った回数。「食料あり」はそのうち食料を持って戻った回数。荷下ろしは実際に降ろした個数。', 28, 789, 16, slate, false, 'left');
fs.mkdirSync(out, {recursive: true});
fs.writeFileSync(path.join(out, 'space_outings.png'), canvas.toBuffer('image/png'));
