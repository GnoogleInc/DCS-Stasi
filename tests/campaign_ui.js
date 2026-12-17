// Minimal DOM and HTTP simulation of the shipped Commander script.
const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const release=fs.readFileSync(__dirname+'/../rebuild/release.py','utf8').match(/CURRENT = '([^']+)'/)[1];
const elements={};
const doc={getElementById:k=>elements[k]??={dataset:{}},querySelector:()=>({content:'token'}),addEventListener:()=>{}};
const current={history:[{id:'original/save-000000000002.json',active:true,valid:true,time:10,seconds:90,orders:2,available:12,protected:'Latest active checkpoint',token:'current'},
 {id:'original/save-000000000001.json',active:true,valid:false,time:1,token:'delete-me'}, {id:'archive/06a1/original/save-000000000001.json',active:false,older:true,release:'06a1',valid:true,time:2,token:'old-release'}],revision:'v1',session:'abc',loaded:true,message:'Ready',release,active:'original',saveDirectory:'C:/StasiCampaign/Syria/'+release,archiveDirectory:'C:/StasiCampaign/Syria'};
let calls=[];
const context={document:doc,assert,release,confirm:()=>true,fetch:async(url,req)=>{
 const q=JSON.parse(req.body);calls.push(q);
 return {ok:true,headers:{get:()=> 'application/json'},json:async()=>q.action==='status'?current:{request:'request1'}};
}};
vm.runInNewContext(script+`
(async()=>{
 tab='Campaign';state={status:'recent',release,elapsed:90,hook:'active',startup:'ready'};
 state.market={weapon_spent:19,weapon_debt:0};assert(warehouseView().includes('19')&&warehouseView().includes('Unlimited'));
 state.market={orders:[{id:'a',kind:'C-130',basket:{truck:1},cost:6000,status:'complete'}],transports:{a:'outbound'}};
 assert(ordersView().includes('outbound')&&ordersView().includes('complete'));
 await refreshCampaign();
 const el=$('campaignDetail');
 for(const text of ['00:01:30','Save now','Time of day · next host','Night','Set time…','New campaign','Import save','Load','Export','Verified','Unreadable','Save location','All saves','Delete','Previous releases','Latest active checkpoint','C:/StasiCampaign/Syria/'+release,'original/save-000000000002.json'])assert(el.innerHTML.includes(text),text);
 assert(!el.innerHTML.match(/data-operation="save"[^>]*disabled/));
 state.release='old';drawCampaign();assert(el.innerHTML.match(/data-operation="save"[^>]*disabled/));
 state.release=release;drawCampaign();
 await campaignAction('delete','original/save-000000000002.json');
 await campaignAction('delete','original/save-000000000001.json');
 await campaignAction('delete','archive/06a1/original/save-000000000001.json');
 await campaignAction('time','22:00');
 await campaignAction('save','');
 assert(el.innerHTML.includes('Waiting for a verified checkpoint'));
})()`,context).then(()=>{assert(calls.filter(q=>q.action==='delete').length===2);assert(calls.some(q=>q.action==='delete'&&q.token==='old-release'));assert(calls.some(q=>q.action==='time'&&q.seconds===79200&&q.session==='abc'));assert(calls.some(q=>q.action==='save'&&q.session==='abc'));console.log('Campaign UI simulation passed')}).catch(e=>{console.error(e);process.exitCode=1});

