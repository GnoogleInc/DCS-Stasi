const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const context={assert,document:{addEventListener(){},getElementById(){return {}},querySelector(){return {content:'token'}}}};
vm.runInNewContext(script+`
const hq={id:1,name:'RAYAK',kind:'airbase',owner:'blue',x:0,z:0,radius:2000,shape:0};
const red={id:2,name:'OTHER',kind:'airbase',owner:'red',x:10000,z:0,radius:2000,shape:2,vertices:[[9000,-500],[11000,-500],[11000,500],[9000,500]]};
siteCatalogue=[hq,red];
state={status:'recent',admitted:true,hook:'active',territoryReady:true,territory:{1:'blue',2:'red'},fogOfWar:true,stock:{'Su-25T':4},market:{supplies:{hq:'1',incoming:100,sites:{1:{stock:1500,capacity:10000}}},orders:[]},unitMap:{units:[
 {side:2,category:'plane',type:'Example aircraft',x:100,z:100},
 {side:2,category:'ground',type:'Example ground',x:100,z:100},
 {side:2,category:'ground',type:'Example ground',x:150,z:200},
 {side:2,category:'plane',type:'Outside polygon',x:10000,z:1000}
]},enemy:{airframes:[{base:2,model:'Hidden reserve',available:true}],garrisonInventory:{2:{opening:37,remaining:35,models:{'Preset defender':35}}}}};
assert(insideSite(red,{x:9000,z:0}));
assert(!insideSite(red,{x:10000,z:1000}));
assert(insideSite(hq,{x:2000,z:0}));
const local=localUnitCounts(hq,mapUnitRows());
assert(local.length===2&&local.find(r=>r.type==='Example ground').count===2);
const h=sitePanel(hq,hq,[hq,red]);
assert(h.includes('1,500')&&h.includes('10,000')&&h.includes('Example aircraft')&&h.includes('Example ground')&&h.includes('Su-25T'));
assert(!h.includes('Nearby sites')&&!h.includes('Outside polygon'));
assert(!localSiteInventory(red,hq).includes('Hidden reserve'));
assert(!localSiteInventory(red,hq).includes('Preset defender'));
state.fogOfWar=false;
assert(localSiteInventory(red,hq).includes('Hidden reserve'));
assert(localSiteInventory(red,hq).includes('Preset defender'));
assert(!localSiteInventory(red,hq).includes('Outside polygon'));
state.territoryReady=false;state.checkpointInventory={territory:{1:'blue',2:'neutral'}};
assert(currentMapSites()[1].owner==='neutral');
assert(mapDetails([],[])==='');
`,context);
assert(!html.includes('id="siteList"'));
assert(!html.includes('id="mapGroup"'));
assert(!html.includes('id="mapUnit"'));
console.log('Location-first map inspector, inventory, boundaries and fog-of-war passed');
