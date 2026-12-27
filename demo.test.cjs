const {readFileSync}=require('node:fs');const vm=require('node:vm');const assert=require('node:assert/strict');
const html=readFileSync(__dirname+'/index.html','utf8');
const rotation=readFileSync(__dirname+'/rotation.mjs','utf8').replaceAll('export function','function');
const calendar=readFileSync(__dirname+'/waste-calendar.mjs','utf8').replaceAll('export const','const');
const script=html.match(/<script type="module">([\s\S]+?)<\/script>/)[1].replace("import {berlinMonday,shiftWeek,roomFor} from './rotation.mjs';",rotation).replace("import {wasteEvents,wasteSource} from './waste-calendar.mjs';",calendar);
const ids={};
function element(tag='div',initialId){const e={tag,hidden:false,textContent:'',value:'',children:[],dataset:{},files:[],append(...x){this.children.push(...x)},replaceChildren(...x){this.children=x},before(x){if(x.id)ids[x.id]=x},setAttribute(k,v){this[k]=v}};if(initialId)e.id=initialId;return e}
for(const m of html.matchAll(/id="([^"]+)"/g))ids[m[1]]=element('div',m[1]);
const nav=['plan','waste','docs','admin','damage','notifications'].map(t=>Object.assign(element('button'),{dataset:{tab:t}}));
let imports=0;
const ctx=vm.createContext({document:{getElementById:id=>ids[id],createElement:tag=>element(tag),querySelectorAll:()=>nav},location:{search:'?demo=1',protocol:'file:'},URLSearchParams,Intl,Date,console,crypto:globalThis.crypto,FormData:class{constructor(form){this.data=form.data;}get(k){return this.data[k]}getAll(k){return this.data[k]||[]}}});
new vm.Script(script,{importModuleDynamically(){imports++;throw new Error('Demo must not import SDK')}}).runInContext(ctx);
const tick=()=>new Promise(r=>setImmediate(r));
function find(root,predicate){if(predicate(root))return root;for(const c of root.children||[]){const result=find(c,predicate);if(result)return result;}}
const button=(root,text)=>find(root,n=>n.tag==='button'&&n.textContent===text);
(async()=>{
 await tick();assert.equal(ids.identity.textContent,'Vermieter');assert.equal(ids.nTasks.textContent,3);assert.equal(ids.nOpen.textContent,2);assert.equal(ids.wasteList.children.length,6);
 nav[3].onclick();assert.equal(ids.rooms.children.length,3);assert.equal(ids.residentList.children.length,2);
 let proof=ids.proofs.children[0];find(proof,n=>n.tag==='textarea').value='Bitte korrigieren';
 await button(proof,'Nachreinigung anfordern').onclick();assert.equal(ids.nOpen.textContent,3);
 nav[2].onclick();assert.equal(ids.docList.children.length,2);await button(ids.docList.children[0],'Archivieren').onclick();
 await ids.demoRoleToggle.onclick();assert.match(ids.identity.textContent,/Zimmer 1/);assert.equal(ids.adminTab.hidden,true);assert.equal(ids.taskList.children.length,3);nav[2].onclick();assert.equal(ids.docList.children.length,1);
 nav[0].onclick();let task=ids.taskList.children.find(c=>button(c,'Hinweis des Vermieters'));assert(task);
 await button(task,'Hinweis des Vermieters').onclick();assert(find(task,n=>n.textContent==='Bitte korrigieren'));
 let photo=find(task,n=>n.tag==='input');photo.files=[{type:'image/png',size:10}];await button(task,'Erledigt bestätigen').onclick();assert.equal(ids.nDone.textContent,1);
 await ids.demoRoleToggle.onclick();nav[3].onclick();await button(ids.proofs.children[0],'Freigeben').onclick();assert(find(ids.proofs,n=>n.textContent==='Freigegeben'));
 await ids.adminNext.onclick();assert.equal(ids.nTasks.textContent,3);ids.wasteMonth.value='2027-08';await ids.wasteMonth.onchange();assert.equal(ids.wasteList.children.length,9);assert.equal(imports,0);
 nav[4].onclick();assert.equal(ids.damageList.children.length,2);assert.equal(ids.damageResidentForm.hidden,true);
 let newReport=ids.damageList.children[0];find(newReport,n=>n.tag==='select').value='waiting';find(newReport,n=>n.tag==='textarea').value='Handwerker kontaktiert';
 await button(newReport,'Status speichern').onclick();
 await ids.demoRoleToggle.onclick();nav[4].onclick();assert.equal(ids.damageList.children.length,1);assert.equal(ids.damageResidentForm.hidden,false);assert(find(ids.damageList,n=>n.textContent==='Handwerker kontaktiert'));
 nav[5].onclick();assert.equal(ids.noticeList.children.length,1);assert.equal(ids.noticeTab.textContent,'Hinweise (1)');
 await button(ids.noticeList.children[0],'Meldung ansehen').onclick();assert.equal(ids.noticeTab.textContent,'Hinweise');
 const form={data:{title:'Fenstergriff locker',location:'Zimmer 1',description:'Griff locker',category:'Sonstiges',priority:'normal',photos:[]},querySelector:()=>null,reset(){}};
 await ids.damageForm.onsubmit({preventDefault(){},target:form});assert.equal(ids.damageList.children.length,2);
 await ids.demoRoleToggle.onclick();nav[5].onclick();assert.equal(ids.noticeList.children.length,2);assert.equal(ids.noticeTab.textContent,'Hinweise (2)');nav[4].onclick();assert.equal(ids.damageList.children.length,3);
 console.log('PASS offline demo: roles, room overview, rejection and resubmission, approval, document archive, week and month navigation, damage creation/status/private views and notifications; no external SDK import');
})().catch(e=>{console.error(e);process.exit(1)});
