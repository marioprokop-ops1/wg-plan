const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const manifest = JSON.parse(fs.readFileSync('manifest.webmanifest'));
assert.equal(manifest.display,'standalone');
assert.equal(manifest.start_url,'./index.html');
for(const icon of [...manifest.icons,{src:'icons/apple-touch-icon.png',sizes:'180x180'}]){
 const png=fs.readFileSync(icon.src);
 assert.equal(png.subarray(1,4).toString(),'PNG');
 assert.equal(png.readUInt32BE(16),Number(icon.sizes.split('x')[0]));
 assert.equal(png.readUInt32BE(20),Number(icon.sizes.split('x')[1]));
}
const events={}, stored=new Map(), deleted=[], scope='https://example.test/wg/';
const cache={addAll:async requests=>{for(const r of requests)stored.set(r.url,'static:'+r.url)},match:async r=>stored.get(typeof r==='string'?r:r.url)};
let online=true, networkCalls=[];
vm.runInNewContext(fs.readFileSync('sw.js','utf8'),{
 self:{registration:{scope},clients:{claim:async()=>{}},addEventListener:(name,fn)=>events[name]=fn},
 URL,Request,Response,caches:{open:async()=>cache,keys:async()=>['other-app','wg-plan-static:/wg/:old'],delete:async k=>deleted.push(k)},
 fetch:async(req,options)=>{networkCalls.push([req.url,options]);if(!online)throw Error('offline');return 'network';}
});
(async()=>{
 let task;events.install({waitUntil:p=>task=p});await task;
 assert.equal(stored.size,6);assert(![...stored.keys()].some(url=>url.endsWith('index.html')));
 events.activate({waitUntil:p=>task=p});await task;assert.deepEqual(deleted,['wg-plan-static:/wg/:old']);
 function fetchEvent(url,method='GET',mode='navigate'){let result;events.fetch({request:{url,method,mode},respondWith:p=>result=p});return result}
 assert.equal(await fetchEvent(scope+'index.html'),'network');assert.equal(networkCalls[0][1].cache,'no-store');
 online=false;
 assert.equal(await fetchEvent(scope+'index.html'),'static:'+scope+'offline.html');
 assert.equal(await fetchEvent(scope),'static:'+scope+'offline.html');
 assert.equal(await fetchEvent(scope+'icons/icon-192.png','GET','cors'),'static:'+scope+'icons/icon-192.png');
 for(const [url,method,mode] of [[scope+'index.html?demo=1','GET','navigate'],[scope+'index.html','POST','navigate'],[scope+'documents/private.pdf','GET','cors'],['https://db.example.test/rest/v1/tenants','GET','cors'],[scope+'icons/icon-192.png?private=1','GET','cors']]) assert.equal(fetchEvent(url,method,mode),undefined);
 console.log('PWA: manifest, PNG dimensions, offline fallback, cache isolation, private request exclusions OK');
})().catch(e=>{console.error(e);process.exitCode=1});
