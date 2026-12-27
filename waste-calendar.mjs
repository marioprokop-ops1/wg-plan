// Source: Abfallkalender_2027_Dammstrasse_69.pdf, page 1.
// Standard calendar matching district 1, not an individualized address export.
export const wasteSource = 'Städtischer Standardkalender 2027, Sammelbezirk 1; Adresszuordnung bitte bestätigen. Restmüll nur bei Bedarf.';
const rows = [
 [1,'04 18','11 25','08','14'],
 [2,'01 15','08 22','04','11'],
 [3,'01 15 30','08 22','04','11'],
 [4,'12 26','05 19','02 29','08'],
 [5,'10 24','03 18 31','28','07'],
 [6,'07 14 21 28','14 28','24','03'],
 [7,'05 12 19 26','12 26','22','01 29'],
 [8,'02 09 16 23 30','09 23','19','26'],
 [9,'06 13 20 27','06 20','16','23'],
 [10,'04 11 18 25','04 18','14','21'],
 [11,'08 22','02 15 29','11','18'],
 [12,'06 20','13 27','09','16'],
];
const types=['Biomüll','Restmüll','Papier','Gelbe Tonne'];
export const wasteEvents=rows.flatMap(([month,...dates])=>dates.flatMap((days,i)=>days.split(' ').map(day=>({waste_type:types[i],collection_date:'2027-'+String(month).padStart(2,'0')+'-'+day,optional:i===1})))).sort((a,b)=>a.collection_date.localeCompare(b.collection_date)||types.indexOf(a.waste_type)-types.indexOf(b.waste_type)).map((e,i)=>({...e,assigned_room:i%3+1}));
