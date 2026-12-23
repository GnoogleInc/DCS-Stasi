const fs=require('fs'),assert=require('assert'),vm=require('vm');
const html=fs.readFileSync(__dirname+'/../rebuild/Commander.html','utf8');
const script=html.split('<script>')[1].split('nav();header();render();loadReferences();poll();')[0];
const document={activeElement:null,addEventListener(){},getElementById(){return null},querySelector(q){return q.startsWith('meta')?{content:'token'}:null}};
const sent=[];
let resolveRequest;
const fetch=(path,options)=>{sent.push(JSON.parse(options.body));return new Promise(resolve=>{resolveRequest=()=>resolve({ok:true,json:async()=>({id:'req'+sent.length})})})};
(async()=>{
 await vm.runInNewContext(script+`
(async()=>{
 render=()=>{};
 state={status:'recent',admitted:true,groundControl:{session:'a',enabled:true},deployZones:[]};
 groundZone=1;zoneEditId=1;groundMode='zone_add';
 submitZonePoints(1,[{x:0,z:0}]);
 const first=pumpZoneSync();
 assert(groundSubmitting&&sent.length===1);
 submitZonePoints(1,[...zonePoints(zoneReport(1)),{x:100,z:0}]);
 submitZonePoints(1,[...zonePoints(zoneReport(1)),{x:100,z:100}]);
 assert(zonePoints(zoneReport(1)).length===3&&zoneReport(1).vertices.length===3);
 assert(!zoneCanDeploy(zoneReport(1),null)&&zoneReport(1).local);
 finishHTTP();await first;
 state.groundControl.enabled=false;
 submitZonePoints(1,[...zonePoints(zoneReport(1)),{x:0,z:100}]);
 assert(zonePoints(zoneReport(1)).length===4&&groundMode==='zone_add');
 await pumpZoneSync();assert(sent.length===1);
 const next={...state,groundControl:{session:'a',enabled:true,last:{id:'req1',result:'applied'}},deployZones:[{id:1,site:0,revision:5,points:[{corner:1,x:0,z:0}],vertices:[]}]};
 checkGroundResult(next);state=next;
 assert(zonePoints(zoneReport(1)).length===4&&zoneLocal.get(1).baseRevision===5&&!groundRequest);
 const second=pumpZoneSync();assert(sent.length===2&&sent[1].revision===5&&sent[1].points.length===4);
 // Can edit another zone and drag the current one without an adding mode during sync.
 groundMode='';zoneEditId=0;submitZonePoints(2,[{x:300,z:300}]);
 assert(newZoneId()===3&&deployZoneShapes((x,z)=>[x,z]).includes('data-zone-id="2"'));
 finishHTTP();await second;
 const settled={...state,groundControl:{session:'a',enabled:true,last:{id:'req2',result:'applied'}},deployZones:[{id:1,site:1,revision:6,points:sent[1].points.map((p,i)=>({...p,corner:i+1})),vertices:zoneHull(sent[1].points)}]};
 checkGroundResult(settled);state=settled;
 assert(!zoneLocal.has(1)&&zoneLocal.has(2)&&zoneReport(1).site===1);
 // External F10 edits must not be silently overwritten.
 state.deployZones.push({id:2,site:1,revision:9,points:[{corner:1,x:9,z:9}],vertices:[]});
 await pumpZoneSync();
 assert(zoneLocal.get(2).blocked&&sent.length===2&&zonePoints(zoneReport(2))[0].x===300);
 checkGroundResult({...state,groundControl:{session:'b',enabled:true}});
 assert(!zoneLocal.size);
 state={...state,groundControl:{session:'b',enabled:true},deployZones:[]};
 submitZonePoints(1,[{x:0,z:0}]);
 const third=pumpZoneSync();
 submitZonePoints(2,[{x:20,z:30}]);
 submitZonePoints(1,[{x:10,z:10}]);
 finishHTTP();await third;
 // A different tab has since issued another command.
 state.groundControl.last={id:'other',result:'applied'};
 state.groundControl.results={req3:{result:'applied'}};
 state.deployZones=[{id:1,revision:1,points:sent[2].points}];
 checkGroundResult(state);
 assert(!groundRequest&&zoneLocal.get(1).baseRevision===1);
 const fourth=pumpZoneSync();
 assert(sent[3].zone===2);
 finishHTTP();await fourth;
 // Expired receipts must preserve drafts and never replay the order.
 checkGroundResult(state);checkGroundResult(state);
 assert(!groundRequest&&zoneLocal.get(2).blocked&&sent.length===4);
 const fifth=pumpZoneSync();
 assert(sent[4].zone===1&&sent[4].revision===1);
 finishHTTP();await fifth;
})()
`,{assert,document,sent,fetch,finishHTTP:()=>resolveRequest()});
 console.log('Rapid local corners, background coalescing, independent zones, direct handles and conflict retention passed');
})().catch(e=>{console.error(e);process.exitCode=1});
