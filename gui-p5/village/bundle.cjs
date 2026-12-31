// Optional, for copying the viewer to a machine without the repository.
// node gui-p5/village/bundle.cjs --obstacles [outputs/village-obstacles/connected.json]
const fs = require('node:fs');
const path = require('node:path');
const read = file => fs.readFileSync(path.join(__dirname, file), 'utf8');
const directory = path.join(__dirname, '../../outputs');
const isEyes = process.argv.includes('--eyes');
const isOuting = process.argv.includes('--outing');
const obstacles = process.argv.indexOf('--obstacles');
const highlights = process.argv.includes('--highlights');
const povIndex=process.argv.indexOf('--pov');
const pov=povIndex<0?'':process.argv[povIndex+1];
if(povIndex>=0 && (!/^[A-D]$/.test(pov)||obstacles<0||highlights))
  throw Error('Use --obstacles recording.json --pov A|B|C|D');
const atIndex=process.argv.indexOf('--at');
const at=atIndex<0?null:Number(process.argv[atIndex+1]);
if(at!==null && (!pov||!Number.isInteger(at)||at<0))throw Error('Expected --pov A|B|C|D --at second');
if (highlights && obstacles<0) throw Error('Use --obstacles recording.json --highlights');
if ([isEyes, isOuting, obstacles >= 0].filter(Boolean).length > 1)
  throw Error('Choose --eyes, --outing or --obstacles');
let outingScript;
let output = path.join(directory, isEyes ? 'four-houses-eyes.html' :
  isOuting ? 'four-houses-outing.html' : 'four-houses.html');
if (obstacles >= 0) {
  const {extractObstacles} = require('./extract-outing.cjs');
  const input = process.argv[obstacles+1] ?? path.join(directory, 'village-obstacles/connected.json');
  if (!/\.json$/i.test(input)) throw Error('Expected --obstacles [path/to/connected.json]');
  const outing = extractObstacles(JSON.parse(fs.readFileSync(input, 'utf8')));
  if(at!==null&&at>=outing.frames.length)throw Error('Start second outside recording');
  const timing=path.join(path.dirname(input),'timing.json');
  if(outing.cognition && fs.existsSync(timing)){
    const c=JSON.parse(fs.readFileSync(timing,'utf8')).conditions;
    const start=c?.phase_boundaries_us?.[2]/1e6;
    if(c?.geometry_sha===outing.geometry_sha && c.source_sha===outing.source_sha &&
       c.day_us===outing.frames.length*1e6 && start>0 && start<outing.frames.length)
      outing.nightStart=start;
  }
  const geometry = path.join(path.dirname(input), 'geometry.json');
  if (fs.existsSync(geometry)) {
    const bytes = fs.readFileSync(geometry);
    const sha = require('node:crypto').createHash('sha256').update(bytes).digest('hex');
    if (sha !== outing.geometry_sha) throw Error('Obstacle geometry SHA-256 mismatch');
    const scene = JSON.parse(bytes);
    if (scene.schema === 2) {
      if (!outing.layout) throw Error('Missing recording layout for schema 2 geometry');
      if (!scene.layout) throw Error('Missing layout in schema 2 geometry');
      const {villageLayout} = require('./layout.js');
      require('node:assert/strict').deepEqual(villageLayout(scene.layout), outing.layout,
        'Obstacle geometry and recording layouts do not match');
    } else if (scene.schema !== 1 || outing.layout || Object.hasOwn(scene, 'layout')) {
      throw Error('Unexpected obstacle geometry schema or layout');
    }
  } else if (outing.layout ||
    outing.geometry_sha !== require('../../experiments/island_lw/village_obstacles/comparison.json').geometry_sha) {
    // A detached historical recording is recognizable by its original hash.
    // A custom recording with a missing layout must not fall back to that view.
    throw Error('Expected geometry.json beside the obstacle recording');
  }
  // Keep embedded JSON out of the HTML parser, including strings in trial data.
  outingScript = 'const villageOuting = ' + JSON.stringify(outing).replace(/</g, '\\u003c') + ';';
  const suffix=pov ? '-pov-'+pov+(at===null?'':'-'+at) : highlights ? '-scenes' : '';
  output = path.resolve(input.replace(/\.json$/i, suffix+'.html'));
}
const css = isEyes ? 'eyes.css' : 'village.css';
const html = read(isEyes ? 'eyes.html' : 'index.html')
  .replace('<body>', pov ? '<body data-start="outing" data-pov="'+pov+'"'+(at===null?'':' data-at="'+at+'"')+'>' : highlights ? '<body data-start="highlights">' :
    isOuting || outingScript ? '<body data-start="outing">' : '<body>')
  .replace('<link rel="stylesheet" href="' + css + '">', () => '<style>\n' + read(css) + '</style>')
  .replace(/<script src="([^"]+)"><\/script>/g, (_, file) => {
    const license = file === 'vendor/three.min.js' ? '/*\n' + read('vendor/LICENSE') + '*/\n' : '';
    const script = file === 'outing-data.js' && outingScript ? outingScript : read(file);
    return '<script>\n' + license + script.replace(/<\/script/gi, '<\\/script') + '\n</script>';
  });
fs.mkdirSync(directory, {recursive:true});
fs.writeFileSync(output, html);
console.log(output);
