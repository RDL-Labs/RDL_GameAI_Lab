// node deer_rates.cjs ZONES_RUN BANKS_RUN FAMILY_RESULTS > deer_rates.json
// Raw counts only. Daily snapshots resolve net changes of zone, not paths within a day.
'use strict';
const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const { join } = require('node:path');
const { createInterface } = require('node:readline');

const zones = ['north', 'alpine', 'west', 'east', 'south', 'coast'];
const yearDays = 360;
const regionalDays = 390;
const familyDays = 15 * yearDays;
const zeroRow = () => zones.map(() => 0);
const seasons = Array.from({length: 4}, () => ({
  exposure: zeroRow(), deaths: zeroRow(), moves: zones.map(zeroRow)
}));
const births = Array.from({length: yearDays}, () => ({exposure: 0, born: 0}));
const sources = [];

// Hash the original bytes, including line endings. Stream the long family log.
function source(directory, label, revision) {
  const sha256 = {};
  sources.push({label, revision, sha256});
  const summary = fs.readFileSync(join(directory, 'completed.json'));
  sha256['completed.json'] = createHash('sha256').update(summary).digest('hex');
  async function records(file, visit) {
    const hash = createHash('sha256');
    const input = fs.createReadStream(join(directory, file));
    input.on('data', chunk => hash.update(chunk));
    const lines = createInterface({input, crlfDelay: Infinity});
    for await (const line of lines) visit(JSON.parse(line));
    sha256[file] = hash.digest('hex');
  }
  return {done: JSON.parse(summary), records};
}

// IDs are one-based and never re-used. Births append to the census at day end.
async function daily(run, initial, days, children, observe) {
  let day = 0;
  const living = Array(initial).fill(true);
  let alive = initial;
  await run.records('days.jsonl', row => {
    assert.equal(row.day, ++day);
    const before = alive;
    for (const id of row.deaths) {
      assert.equal(living[id - 1], true, 'Death ID must be alive at day start');
      living[id - 1] = false;
      alive--;
    }
    const newborn = children.get(day) ?? [];
    for (const child of newborn) {
      assert.equal(child, living.length + 1);
      living.push(true);
      alive++;
    }
    assert.equal(row.alive, alive);
    assert.deepEqual(row.bodies.map(body => body.alive), living);
    observe(row, before, newborn.length);
  });
  assert.equal(day, days);
  assert.equal(alive, run.done.alive);
  return living.length - alive;
}

async function regional(directory, layout, revision) {
  const run = source(directory, layout + '-390', revision);
  const {done} = run;
  assert.equal(done.layout ?? 'banks', layout); // Original banks logs predate layout.
  assert.equal(done.from_day, 0);
  assert.equal(done.day, regionalDays);
  assert.equal(done.target, regionalDays);
  assert(done.whole_herd && done.plant && done.decay_config);
  assert(!done.events.some(event => event.kind === 'birth'));
  // Only the release uses reach. Thereafter the previous end-of-day location
  // is the origin, even when it differs from the founding cohort.
  const releases = layout === 'zones' ? zones : ['east', 'west', 'north'];
  const initial = releases.flatMap(zone => Array(layout === 'zones' ? 4 : 8).fill(zone));
  assert.deepEqual(done.founders.map(founder => founder.reach), initial);
  const origins = initial.map(zone => zones.indexOf(zone));
  await daily(run, initial.length, regionalDays, new Map(), (row, before) => {
    const season = seasons[Math.floor(((row.day - 1) % yearDays) / (yearDays / seasons.length))];
    assert.equal(row.locations.length, origins.length);
    let exposed = 0;
    for (const [id, origin] of origins.entries()) {
      if (origin === null) continue;
      exposed++;
      season.exposure[origin]++;
      if (!row.bodies[id].alive) {
        season.deaths[origin]++;
        origins[id] = null;
        continue;
      }
      const destination = row.locations[id].zone - 1;
      assert(Number.isInteger(destination) && destination >= 0 && destination < zones.length);
      if (destination !== origin) season.moves[origin][destination]++;
      origins[id] = destination;
    }
    assert.equal(exposed, before);
  });
}

async function family(directory) {
  const run = source(directory, 'family-5400', 'f12c3ed7');
  const {done} = run;
  assert(done.complete && done.layout === 'family' && done.comparison === 'early_stag_forage');
  assert.equal(done.initial, 4);
  assert.equal(done.days, familyDays);
  assert.equal(done.requested, familyDays);
  // The continuation includes years 1–10. Read this one history exactly once.
  const children = new Map();
  await run.records('events.jsonl', event => {
    if (event.kind !== 'birth') return;
    assert(Number.isInteger(event.day) && event.day >= 1 && event.day <= familyDays);
    if (!children.has(event.day)) children.set(event.day, []);
    children.get(event.day).push(event.child);
  });
  const deaths = await daily(run, done.initial, familyDays, children, (row, before, born) => {
    // No prior breeding season at initialization. Use years 2–15 only.
    if (row.day <= yearDays) return;
    const calendar = births[(row.day - 1) % yearDays];
    calendar.exposure += before;
    calendar.born += born;
  });
  assert.equal(deaths, done.deaths);
  assert.equal(done.initial + done.births - deaths, done.alive);
}

function rows(items, perLine = 1) {
  const lines = [];
  for (let i = 0; i < items.length; i += perLine) {
    lines.push(items.slice(i, i + perLine).map(item => JSON.stringify(item)).join(','));
  }
  return '[\n    ' + lines.join(',\n    ') + '\n  ]';
}

async function main(args) {
  assert.equal(args.length, 3, 'Usage: node deer_rates.cjs ZONES_RUN BANKS_RUN FAMILY_RESULTS');
  await regional(args[0], 'zones', '4fd78557');
  await regional(args[1], 'banks', '6259526d');
  await family(args[2]);
  process.stdout.write([
    '{', '  "schema": 1,', '  "zones": ' + JSON.stringify(zones) + ',',
    '  "year_days": ' + yearDays + ',', '  "sources": ' + rows(sources) + ',',
    '  "seasons": ' + rows(seasons) + ',', '  "births": ' + rows(births, 10), '}', ''
  ].join('\n'));
}

main(process.argv.slice(2)).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
