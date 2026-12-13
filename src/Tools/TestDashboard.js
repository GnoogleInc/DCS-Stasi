// Node.js smoke test of the actual embedded script with simulated fetch and DOM.
const fs=require('node:fs'), path=require('node:path'), vm=require('node:vm');
const assert=require('node:assert/strict');
const html=fs.readFileSync(path.join(__dirname,'../Commander/Commander.html'),'utf8');
const script=html.split('<script>')[1].split('</script>')[0];
new vm.Script(script);
const pending=[],requests=[],body={replaceChildren(){this.cleared=true}};
const document={activeElement:{matches:()=>true},getElementById:id=>id==='body'?body:{}};
const sandbox={assert,location:{hash:'#example'},document,requests,pending,body,
 fetch:(url,opts)=>new Promise((resolve,reject)=>{requests.push(url);pending.push({resolve,reject})})};
vm.runInNewContext(script.split('nav();refresh(true);setInterval')[0]+`
(async()=>{
 let renders=0;
 render=()=>{renders++;assert(!busy)};
 const response=campaign=>({ok:true,json:async()=>({campaign,hq:'Home',connected:true})});
 const earlier=refresh(),later=refresh(true);
 pending[1].resolve(response('new'));await later;
 pending[0].resolve(response('old'));await earlier;
 assert.equal(state.campaign,'new');assert(body.cleared);assert.equal(renders,1);
 const poll=refresh();await refresh();assert.equal(requests.length,3);
 pending[2].resolve(response('another'));await poll;assert.equal(renders,2);
 const submit=order('truck',1);pending[3].resolve({ok:true,json:async()=>({id:'abcdefgh'})});
 await Promise.resolve();await Promise.resolve();await Promise.resolve();await Promise.resolve();
 assert.equal(requests[4],'/api/state');pending[4].resolve(response('another'));await submit;
 assert.equal(renders,3);
 state.connected=false;await order('truck',1);assert.equal(requests.length,5);
})()`,sandbox).then(()=>console.log('PASS: refresh ordering, focused control reset, poll overlap, post-order redraw and offline guard')).catch(e=>{console.error(e);process.exitCode=1});
