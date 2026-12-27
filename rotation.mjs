export function berlinMonday(now=new Date()){
  const parts=new Intl.DateTimeFormat('en-CA',{timeZone:'Europe/Berlin',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(now);
  const get=t=>Number(parts.find(p=>p.type===t).value);
  const day=new Date(Date.UTC(get('year'),get('month')-1,get('day')));
  day.setUTCDate(day.getUTCDate()-((day.getUTCDay()+6)%7));
  return day.toISOString().slice(0,10);
}
export function shiftWeek(monday,offset){
  const day=new Date(monday+'T00:00:00Z');
  day.setUTCDate(day.getUTCDate()+7*offset);
  return day.toISOString().slice(0,10);
}
export function roomFor(area,monday){
  const offsets={Bad:0,'Küche':1,Flur:2};
  if(!Object.hasOwn(offsets,area))throw new Error('Unbekannter Aufgabenbereich');
  const weeks=(Date.parse(monday)-Date.parse('2026-12-28'))/604800000;
  if(!Number.isInteger(weeks))throw new Error('Montag erforderlich');
  return ((weeks+offsets[area])%3+3)%3+1;
}
