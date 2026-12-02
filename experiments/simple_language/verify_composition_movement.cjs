// Saved-output verification only. Preserve the original exit status and raw report.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),util=require('node:util');
const [base,replay]=process.argv.slice(2);assert.ok(base&&replay,'BASE REPLAY required');
const load=p=>JSON.parse(fs.readFileSync(p,'utf8'));
const raw=load(path.join(replay,'verification.json')),original=load(path.join(base,'run/result.json'));
const observed=load(path.join(replay,'run/result.json')),day=raw.day;
const dayUs=load(path.join(base,'input.json')).clock.day_us;
const excluded=[],unexpected=[];
const timingPaths=[
 /^\/social_relationships\/[^/]+\/gradient_maps\/records\/\d+\/deliberation\/seconds$/,
 /^\/social_relationships\/[^/]+\/aid_deliberation\/records\/\d+\/seconds$/,
 /^\/social_relationships\/[^/]+\/aid_deliberation\/seconds_total$/,
 /^\/social_relationships\/[^/]+\/aid_deliberation\/receipts\/[^/]+\/selected\/aid_deliberation_trace\/seconds$/
];
function compare(a,b,p=''){
 if(util.isDeepStrictEqual(a,b))return;
 if(a&&b&&typeof a==='object'&&typeof b==='object'){
  for(const k of new Set([...Object.keys(a),...Object.keys(b)]))compare(a[k],b[k],p+'/'+k);return;
 }
 const row={path:p,original:a,replay:b};
 if(timingPaths.some(x=>x.test(p))&&typeof a==='number'&&typeof b==='number'&&Number.isFinite(a)&&Number.isFinite(b)&&a>=0&&b>=0)excluded.push(row);else unexpected.push(row);
}
compare(original.daily[day-1],observed.daily[day-1]);
const checks={...raw.verification};
delete checks.full_daily;delete checks.daily_social_relationships;
checks.saved_daily_except_named_wall_times=unexpected.length===0;
checks.saved_events=util.isDeepStrictEqual(observed.events,original.events.filter(e=>e.us<day*dayUs));
const report={scope:'Read-only saved-output re-verification; no simulation rerun',day,
 raw_full_daily_match:raw.verification.full_daily,excluded_wall_clock_fields:excluded,
 unexpected_differences:unexpected,checks,verified:Object.values(checks).every(x=>x===true),
 note:'Original raw verification.json and worker exit remain unchanged. Only explicit aid deliberation runtime fields are excluded. No full internal-state/RNG equality claim.'};
fs.writeFileSync(path.join(replay,'analysis_verification.json'),JSON.stringify(report,null,2));
assert.equal(report.verified,true,JSON.stringify(unexpected));console.log(JSON.stringify(report));
