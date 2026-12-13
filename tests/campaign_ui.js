// Minimal DOM and HTTP simulation of the shipped Commander script.
const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const elements={};
const doc={getElementById:k=>elements[k]??={dataset:{}},querySelector:()=>({content:'token'})};
const current={history:[{id:'original/save-000000000002.json',active:true,valid:true,time:10,seconds:90,orders:2,available:12},
 {id:'original/save-000000000001.json',active:true,valid:false,time:1}],revision:'v1',session:'abc',loaded:true,message:'Ready'};
let calls=[];
const context={document:doc,assert,confirm:()=>true,fetch:async(url,req)=>{
 const q=JSON.parse(req.body);calls.push(q);
 return {ok:true,headers:{get:()=> 'application/json'},json:async()=>q.action==='status'?current:{request:'request1'}};
}};
vm.runInNewContext(script+`
(async()=>{
 tab='Campaign';state={status:'recent',release:'05e',elapsed:90,hook:'active'};
 state.depot={mk82:19};assert(warehouseView().includes('19'));
 state.depot='blocked';assert(warehouseView().includes('failed'));
 state.market={orders:[{id:'a',kind:'C-130',basket:{truck:1},cost:6000,status:'complete'}],transports:{a:'outbound'}};
 assert(ordersView().includes('outbound')&&ordersView().includes('complete'));
 await refreshCampaign();
 const el=$('campaignDetail');
 for(const text of ['00:01:30','Save now','New campaign','Import save','Load','Export','Verified','Unreadable'])assert(el.innerHTML.includes(text),text);
 await campaignAction('save','');
 assert(el.innerHTML.includes('Waiting for a verified checkpoint'));
})()`,context).then(()=>{assert(calls.some(q=>q.action==='save'&&q.session==='abc'));console.log('Campaign UI simulation passed')}).catch(e=>{console.error(e);process.exitCode=1});
