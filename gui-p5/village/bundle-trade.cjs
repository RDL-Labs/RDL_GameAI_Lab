// node gui-p5/village/bundle-trade.cjs path/to/trade.json [output.html]
const fs = require('node:fs');
const path = require('node:path');
const file = process.argv[2];
if (!file || !/\.json$/i.test(file)) throw Error('Supply a trade.json recording');
const data = JSON.parse(fs.readFileSync(file, 'utf8'));
if (!data.layout || !data.trials?.length) throw Error('Missing village layout or trials');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const scripts = ['vendor/three.min','kit','layout','huts','residents','props','district',
  'shore','orchard','outskirts','island','recording','stage','trade-cameras'];
const html = read('trade.html').replace('<!--VILLAGE-->', () =>
  '<script>/*\n' + read('vendor/LICENSE') + '*/\nconst tradeLog=' +
  JSON.stringify(data).replace(/</g, '\\u003c') + ';</script>\n' +
  scripts.map(s => '<script>\n' + read(s+'.js').replace(/<\/script/gi, '<\\/script') +
    '\n</script>').join('\n'));
const output = path.resolve(process.argv[3] ?? file.replace(/\.json$/i, '.html'));
if (!/\.html$/i.test(output)) throw Error('Output must be an HTML file');
fs.mkdirSync(path.dirname(output), {recursive:true});
fs.writeFileSync(output, html);
console.log(output);
