// node deer_move_groups.cjs ZONES_RUN BANKS_RUN > deer_move_groups.json
// Row n, column k (one-based): k of n survivors moved to the same zone that day.
// A shared origin, destination and release cohort cannot establish the path taken.
'use strict';
const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const rates = require('./deer_rates.json');

const cohortSize = 4;
const seasons = rates.seasons.map(() =>
  Array.from({length: cohortSize}, (_, i) => Array(i + 1).fill(0)));
const zeroRow = () => rates.zones.map(() => 0);
const totals = rates.seasons.map(() => ({
  exposure: zeroRow(), deaths: zeroRow(), moves: rates.zones.map(zeroRow)
}));

function observe(directory, label) {
  const source = rates.sources.find(entry => entry.label === label);
  function verified(file) {
    const bytes = readFileSync(join(directory, file));
    assert.equal(createHash('sha256').update(bytes).digest('hex'), source.sha256[file], join(directory, file));
    return bytes.toString('utf8');
  }
  const done = JSON.parse(verified('completed.json'));
  // Opposite banks in the same release zone are distinct founding cohorts.
  const cohorts = done.founders.map(f => f.reach + '/' + f.side);
  for (const cohort of new Set(cohorts)) assert.equal(cohorts.filter(c => c === cohort).length, cohortSize);
  const origins = done.founders.map(f => rates.zones.indexOf(f.reach));
  let day = 0;
  for (const line of verified('days.jsonl').trimEnd().split(/\r?\n/)) {
    const row = JSON.parse(line);
    assert.equal(row.day, ++day);
    const season = Math.floor(((day - 1) % rates.year_days) / (rates.year_days / seasons.length));
    const ledger = totals[season];
    const groups = new Map();
    for (const [id, origin] of origins.entries()) {
      if (origin === null) continue;
      ledger.exposure[origin]++;
      if (!row.bodies[id].alive) {
        ledger.deaths[origin]++;
        origins[id] = null;
        continue;
      }
      const key = cohorts[id] + '/' + origin;
      if (!groups.has(key)) groups.set(key, {origin, survivors: 0, movers: []});
      const group = groups.get(key);
      group.survivors++;
      const destination = row.locations[id].zone - 1;
      if (destination !== origin) group.movers.push(destination);
      origins[id] = destination;
    }
    for (const {origin, survivors, movers} of groups.values()) {
      if (!movers.length) continue;
      assert.equal(new Set(movers).size, 1, 'Multiple destinations in one cohort and origin');
      seasons[season][survivors - 1][movers.length - 1]++;
      ledger.moves[origin][movers[0]] += movers.length;
    }
  }
  assert.equal(day, done.target);
}

assert.equal(process.argv.length, 4, 'Usage: node deer_move_groups.cjs ZONES_RUN BANKS_RUN');
observe(process.argv[2], 'zones-390');
observe(process.argv[3], 'banks-390');
assert.deepEqual(totals, rates.seasons);
process.stdout.write(JSON.stringify({schema: 1, cohort_size: cohortSize, seasons}) + '\n');
