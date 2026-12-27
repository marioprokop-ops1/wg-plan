import assert from 'node:assert/strict';
import {berlinMonday,shiftWeek,roomFor} from './rotation.mjs';
assert.equal(berlinMonday(new Date('2026-12-27T23:30:00Z')),'2026-12-28');
assert.equal(berlinMonday(new Date('2027-01-03T22:30:00Z')),'2026-12-28');
assert.equal(berlinMonday(new Date('2027-03-28T22:30:00Z')),'2027-03-29');
const base='2026-12-28';
for(let n=-52;n<53;n++){
 const week=shiftWeek(base,n);
 const rooms=['Bad','Küche','Flur'].map(a=>roomFor(a,week));
 assert.equal(new Set(rooms).size,3);
 assert.deepEqual(rooms,['Bad','Küche','Flur'].map(a=>roomFor(a,shiftWeek(week,3))));
}
assert.deepEqual(['Bad','Küche','Flur'].map(a=>roomFor(a,base)),[1,2,3]);
assert.throws(()=>roomFor('Bad','2026-12-29'));
console.log('PASS: 105 rotations, 3-week cycles, year crossing, DST, Monday validation');
