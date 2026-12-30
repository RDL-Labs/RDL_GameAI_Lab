// Optional, for copying the viewer to a machine without the repository.
const fs = require('node:fs');
const path = require('node:path');
const read = file => fs.readFileSync(path.join(__dirname, file), 'utf8');
const directory = path.join(__dirname, '../../outputs');
const output = path.join(directory, 'four-houses.html');
const html = read('index.html')
  .replace('<link rel="stylesheet" href="village.css">', () => '<style>\n' + read('village.css') + '</style>')
  .replace(/<script src="([^"]+)"><\/script>/g, (_, file) => {
    const license = file === 'vendor/three.min.js' ? '/*\n' + read('vendor/LICENSE') + '*/\n' : '';
    return '<script>\n' + license + read(file).replace(/<\/script/gi, '<\\/script') + '\n</script>';
  });
fs.mkdirSync(directory, {recursive:true});
fs.writeFileSync(output, html);
console.log(output);
