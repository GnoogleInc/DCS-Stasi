// Inventory rendering tests; no DCS or browser required.
const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const context={assert,document:{querySelector:()=>({content:''}),getElementById:()=>({})}};
vm.runInNewContext(script+`
reference={goods:{gbu12:{kind:'weapon',label:'GBU-12',price:1500},avenger:{kind:'part',label:'Avenger crate'}}};
siteCatalogue=[{id:1,name:'RAYAK',kind:'airbase',owner:'blue'},{id:2,name:'Other airbase',kind:'airbase',owner:'red'}];
state={status:'recent',hook:'active',stock:{'Su-25T':2},depot:{gbu12:0},territory:{1:'blue',2:'blue'},
market:{orders:[{action:'supplier',status:'inbound',basket:{gbu12:3}},{action:'supplier',status:'complete',basket:{gbu12:9}},{action:'aircraft',status:'queued',kind:'Su-25T'}],stock:{avenger:4}}};
assert.strictEqual(stockCount('gbu12'),0);
assert.strictEqual(incoming('supplier','gbu12'),3);
assert.strictEqual(incoming('aircraft','Su-25T'),1);
assert(inventoryView().includes('Other airbase'));
assert(inventoryView().includes('not usable stock'));
assert(inventoryRows().find(r=>r.type==='Legacy CTLD').available===null);
assert(inventoryView().includes('Live native DCS warehouse'));
state.status='stale';state.checkpointInventory={seconds:60,ammo:{gbu12:8},fleet:{'Su-25T':1},orders:[],received:{}};
assert.strictEqual(stockCount('gbu12'),8);
assert(inventoryView().includes('Saved checkpoint'));
state.depot='blocked';assert(inventoryView().includes('Warehouse blocked'));
state.checkpointInventory=null;assert.strictEqual(stockCount('gbu12'),null);
`,context);
console.log('Inventory rendering passed');
