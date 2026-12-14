// Inventory list, aggregate selection, unknown stock and pending-order regression.
const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const context={assert,document:{querySelector:()=>({content:''}),getElementById:()=>({})}};
vm.runInNewContext(script+`
reference={goods:{gbu12:{kind:'weapon',label:'GBU-12',price:1500},mk82:{kind:'weapon',label:'Mk-82'},avenger:{kind:'part',label:'Avenger crate'}}};
siteCatalogue=[{id:1,name:'RAYAK',kind:'airbase',owner:'blue'},{id:2,name:'Other airbase',kind:'airbase',owner:'red'}];
state={status:'recent',hook:'active',stock:{'Su-25T':2},depot:{gbu12:0,mk82:0},territoryReady:true,territory:{1:'blue',2:'blue'},
market:{orders:[{action:'supplier',status:'inbound',basket:{gbu12:3}},{action:'supplier',status:'complete',basket:{gbu12:9}},{action:'aircraft',status:'queued',kind:'Su-25T'}],stock:{avenger:4}}};
assert.strictEqual(stockCount('gbu12'),0);
assert.strictEqual(incoming('supplier','gbu12'),3);
assert.strictEqual(incoming('aircraft','Su-25T'),1);
assert(inventoryView().includes('Other airbase'));
assert(inventoryView().includes('All locations — total stock'));
assert(inventoryView().includes('Total stock'));
assert(inventoryTable(filteredInventory()).includes('<th colspan="4">'));
assert(inventoryView().includes('Totals cover reported stock only'));
assert.strictEqual(filteredInventory()[0].name,'General supplies');
assert(filteredInventory().some(r=>r.name==='GBU-12'&&r.incoming===3));
assert(!filteredInventory().some(r=>r.name==='Mk-82'||r.name==='Avenger crate'));
assert(inventoryView().includes('Live native DCS warehouse'));
inventoryLocation='Rayak';
assert(inventoryView().includes('Total stock'));
assert.strictEqual(filteredInventory().find(r=>r.name==='GBU-12').available,0);
inventoryLocation='Other airbase';
assert(inventoryView().includes('Stock at this base is not reported'));
assert(filteredInventory().some(r=>r.name===airName('Su-25T')&&r.available===null));
assert.strictEqual(filteredInventory()[0].available,null);
assert(inventoryTable(filteredInventory()).includes('>2</td>'));
assert(inventoryView().includes('Total stock'));
inventoryLocation='all';
state.status='stale';state.checkpointInventory={seconds:60,ammo:{gbu12:8},fleet:{'Su-25T':1},orders:[],received:{}};
assert.strictEqual(stockCount('gbu12'),8);
assert(inventoryView().includes('Saved checkpoint'));
state.depot='blocked';assert(inventoryView().includes('Warehouse blocked'));
state.checkpointInventory=null;assert.strictEqual(stockCount('gbu12'),null);
`,context);
console.log('Inventory rendering passed');
