const {readFileSync}=require('node:fs');const vm=require('node:vm');const assert=require('node:assert/strict');
const html=readFileSync(__dirname+'/index.html','utf8');
const rotation=readFileSync(__dirname+'/rotation.mjs','utf8').replaceAll('export function','function');
const calendar=readFileSync(__dirname+'/waste-calendar.mjs','utf8').replaceAll('export const','const');
const script=html.match(/<script type="module">([\s\S]+?)<\/script>/)[1].replace("import {berlinMonday,shiftWeek,roomFor} from './rotation.mjs';",rotation).replace("import {wasteEvents,wasteSource} from './waste-calendar.mjs';",calendar);
const ids={};
function element(tag='div',initialId){const e={tag,hidden:false,textContent:'',children:[],dataset:{},files:[],append(...x){this.children.push(...x)},replaceChildren(...x){this.children=x},before(x){if(x.id)ids[x.id]=x},setAttribute(k,v){this[k]=v}};if(initialId)e.id=initialId;return e}
for(const m of html.matchAll(/id="([^"]+)"/g))ids[m[1]]=element('div',m[1]);
const nav=['plan','waste','docs','admin'].map(t=>Object.assign(element('button'),{dataset:{tab:t}}));
let imports=0;
const ctx=vm.createContext({document:{getElementById:id=>ids[id],createElement:tag=>element(tag),querySelectorAll:()=>nav},location:{search:'?demo=1',protocol:'file:'},URLSearchParams,Intl,Date,console,crypto:globalThis.crypto});
new vm.Script(script,{importModuleDynamically(){imports++;throw new Error('Demo must not import SDK')}}).runInContext(ctx);
const tick=()=>new Promise(r=>setImmediate(r));
(async()=>{await tick();assert.equal(ids.identity.textContent,'Vermieter');assert.equal(ids.nTasks.textContent,3);assert.equal(ids.nOpen.textContent,3);assert.equal(ids.wasteList.children.length,6);nav[3].onclick();assert.equal(ids.rooms.children.length,3);await ids.demoRoleToggle.onclick();assert.match(ids.identity.textContent,/Zimmer 1/);assert.equal(ids.adminTab.hidden,true);assert.equal(ids.taskList.children.length,3);await ids.next.onclick();assert.equal(ids.nTasks.textContent,3);ids.wasteMonth.value='2027-08';await ids.wasteMonth.onchange();assert.equal(ids.wasteList.children.length,9);assert.equal(imports,0);console.log('PASS: offline demo, role switch, three assignments, room overview, week navigation, no external SDK import')})().catch(e=>{console.error(e);process.exit(1)});
