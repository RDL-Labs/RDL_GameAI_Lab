'use strict';
// Observer only. Split action transition intervals using each run's world clock.
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
const [beforeRoot, afterRoot, output] = process.argv.slice(2);
const read = file => JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
const add = (map, key, value) => {map[key] = (map[key] || 0) + value;};
function summarize(root) {
  const input = read(path.join(root, 'input.json'));
  const result = read(path.join(root, 'run/result.json'));
  const dayUs = input.clock.day_us, nightStart = input.clock.phase_boundaries_us[2];
  const actors = input.scene.experimental_actor_ids;
  const totals = {daylight: {}, night: {}, night_actions: {}, night_cognition: {}, night_distance: 0, night_outside_ticks: 0};
  const rows = [];
  for (const actor of actors) {
    const events = result.events.filter(e => e.actor === actor && e.action !== 'assist_feed');
    for (let day = 1; day <= result.daily.length; day++) {
      const start = (day - 1) * dayUs, dark = start + nightStart, end = start + dayUs;
      const row = {actor, day, daylight: {}, night: {}, night_actions: {}, home_scan_windows: []};
      for (let i = 0; i < events.length; i++) {
        const event = events[i], next = events[i + 1]?.us ?? result.ended_us;
        const from = Math.max(start, event.us), to = Math.min(end, next);
        if (to <= from) continue;
        const key = `${event.action}|${event.purpose_family ?? 'none'}`;
        const lightSeconds = Math.max(0, Math.min(to, dark) - from) / 1e6;
        const darkSeconds = Math.max(0, to - Math.max(from, dark)) / 1e6;
        if (lightSeconds) {add(row.daylight, key, lightSeconds); add(totals.daylight, key, lightSeconds);}
        if (darkSeconds) {add(row.night, key, darkSeconds); add(totals.night, key, darkSeconds); add(row.night_actions,event.action,darkSeconds);}
        if (key === 'scan|home') row.home_scan_windows.push({from_second:(from-start)/1e6,to_second:(to-start)/1e6,seconds:(to-from)/1e6});
      }
      const savedNight = result.daily[day-1].night_activity[actor];
      const normalized = {};
      for (const [key, count] of Object.entries(savedNight.counts)) add(normalized,['sleep','post_return_idle','house_idle'].includes(key)?'rest':key,count);
      assert.deepEqual(row.night_actions,normalized,`${root}: day ${day} ${actor} night count mismatch`);
      for (const [key, count] of Object.entries(savedNight.counts)) add(totals.night_actions,key,count);
      for (const [key, count] of Object.entries(savedNight.cognition)) add(totals.night_cognition,key,count);
      totals.night_distance += savedNight.distance;
      totals.night_outside_ticks += savedNight.outside_ticks;
      row.night_record = savedNight;
      row.home_scan_span = {first_second:row.home_scan_windows[0]?.from_second,last_second:row.home_scan_windows.at(-1)?.to_second,intervals:row.home_scan_windows.length};
      delete row.home_scan_windows;
      rows.push(row);
    }
  }
  return {root,clock:input.clock,verified_actor_days:rows.length,totals,rows};
}
assert(!fs.existsSync(output),'output already exists');
const baseline=summarize(beforeRoot),current=summarize(afterRoot);
assert.deepEqual(baseline.clock,current.clock);
const largestHomeScan = current.rows.map(row=>({actor:row.actor,day:row.day,daylight_home_scan:row.daylight['scan|home']||0,night_home_scan:row.night['scan|home']||0,...row.home_scan_span})).sort((a,b)=>b.daylight_home_scan-a.daylight_home_scan).slice(0,8);
const report={schema:'forecast-margin-night-audit-v1',baseline,current,largestHomeScan,notes:['No replay or source changes. Night starts at the recorded clock boundary; sensory ambient illumination is a step at the same boundary, with local torch/fire lighting separate.','Night action totals from event intervals match stored night_activity for all 80 actor-days after mapping sleep/idle modes to rest.','Timing correlation does not establish that darkness caused an action or an interruption.']};
fs.writeFileSync(output,JSON.stringify(report,null,2),{flag:'wx'});
console.log(JSON.stringify({verified_actor_days:baseline.verified_actor_days+current.verified_actor_days,baseline:baseline.totals,current:current.totals,largestHomeScan},null,2));
