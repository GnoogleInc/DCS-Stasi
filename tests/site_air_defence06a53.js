const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const context={assert,document:{addEventListener(){},getElementById(){return {}},querySelector(){return {content:'token'}}}};
vm.runInNewContext(script+`
const test=[{id:'example',label:'Example game preset',category:'Air defence',components:['a','a','b']}];
assert(airDefenceChecklist([{type:'a'}],test)[0].missing.length===2);
assert(airDefenceChecklist([{type:'a'},{type:'a'},{type:'b'}],test)[0].missing.length===0);
assert(airDefenceChecklist([{type:'unrelated'}],test).length===0);
`,context);
console.log('Site game preset checklist passed');
