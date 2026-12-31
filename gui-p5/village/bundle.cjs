// Optional, for copying the viewer to a machine without the repository.
const fs = require('node:fs');
const path = require('node:path');
const read = file => fs.readFileSync(path.join(__dirname, file), 'utf8');
const directory = path.join(__dirname, '../../outputs');
const isEyes = process.argv.includes('--eyes');
const isOuting = process.argv.includes('--outing');
if (isEyes && isOuting) throw Error('Choose --eyes or --outing');
const output = path.join(directory, isEyes ? 'four-houses-eyes.html' :
  isOuting ? 'four-houses-outing.html' : 'four-houses.html');
const css = isEyes ? 'eyes.css' : 'village.css';
const html = read(isEyes ? 'eyes.html' : 'index.html')
  .replace('<body>', isOuting ? '<body data-start="outing">' : '<body>')
  .replace('<link rel="stylesheet" href="' + css + '">', () => '<style>\n' + read(css) + '</style>')
  .replace(/<script src="([^"]+)"><\/script>/g, (_, file) => {
    const license = file === 'vendor/three.min.js' ? '/*\n' + read('vendor/LICENSE') + '*/\n' : '';
    return '<script>\n' + license + read(file).replace(/<\/script/gi, '<\\/script') + '\n</script>';
  });
fs.mkdirSync(directory, {recursive:true});
fs.writeFileSync(output, html);
console.log(output);
