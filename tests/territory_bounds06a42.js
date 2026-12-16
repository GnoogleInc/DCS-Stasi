const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const context={assert,document:{addEventListener(){},getElementById(){return {}},querySelector(){return {content:'token'}}}};
vm.runInNewContext(script+`
const site={id:131,kind:'airbase',owner:'neutral',x:500,z:0,shape:0,radius:2000};
state={admitted:true,airbaseBounds:{131:{x:0,z:0,shape:2,radius:1700,vertices:[[-1500,-500],[1500,-500],[1500,500],[-1500,500]]}}};
const xy=(x,z)=>[x,z],bound=mapSiteGeometry(site);
assert(bound.x===0&&bound.shape===2);
const base=mapZoneShape(bound,xy,1,true);
assert(base.startsWith('<polygon')&&base.includes('stroke="#a3a3a3"'));
const zone=mapZoneShape({...site,id:122,kind:'outpost'},xy,1,true);
assert(zone.startsWith('<circle')&&zone.includes('stroke="#a3a3a3"'));
networkError=true;assert(mapSiteGeometry(site).x===500);
`,context);
console.log('Commander neutral zone and live base footprint passed');
