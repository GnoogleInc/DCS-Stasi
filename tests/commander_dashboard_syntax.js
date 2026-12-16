const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const file = path.join(__dirname, '..', 'src', 'Commander', 'Commander.html');
const html = fs.readFileSync(file, 'utf8');
const match = html.match(/<script>([\\s\\S]*?)<\\/script>/);
if (!match) throw new Error('Commander script element not found');
new vm.Script(match[1], { filename: file });
for (const feature of ['data-map-zoom', 'placementMap', 'pointerdown', 'wheel']) {
  if (!match[1].includes(feature)) throw new Error('Missing map feature: ' + feature);
}
console.log('Commander dashboard JavaScript syntax and map controls passed.');
