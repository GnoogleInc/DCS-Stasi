const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const context={assert,document:{addEventListener(){},getElementById(){return {}},querySelector(){return {content:'token'}}}};
vm.runInNewContext(script+`
state={admitted:true,elapsed:100,redIntelligence:{seconds:95,observers:3,checked:3,available:2,contacts:1,located:1,identified:1,shots:0,hits:0,rows:[{id:7,age:2,type:'Test radar',source:'<sensor>',visible:false,ranged:true,x:12,z:34}]},enemy:{seconds:90,intelligence:[{name:'Test site',airframe:'000000000000',air:1,ground:1,airDefence:1,age:1,fresh:true}]}};
let output=intelligenceView();
for(const text of ['Test radar','&lt;sensor&gt;','Surface network','Test site','Candidate AI decisions','Range known','Remembered game contacts','Live objective decisions'])assert(output.includes(text),text);
assert(!output.includes('<sensor>'));
networkError=true;
output=intelligenceView();
assert(!output.includes('Test radar'));
assert(output.includes('No recent Red native sensor report'));
assert(tabs.includes('Intelligence'));
`,context);
console.log('Commander intelligence view verified');
