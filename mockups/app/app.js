const $=s=>document.querySelector(s), $$=s=>[...document.querySelectorAll(s)]
const esc=s=>s.replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]))
const D=(d,h,m=0)=>new Date(2026,11,d,h,m)
const EX='Scrivere a club entro domani alle 2. Molto importante.'
const SCREENS={
 'Every day':{notes:'Notes',flood:'A bad day',empty:'No notes',menu:'Menu',add:'Add a note',open:'Open a note',finished:'Finished notes'},
 'Interruptions':{morning:'First unlock',yell:'It yells',later:'Later',doing:'Doing it',ask:'After 25 minutes',call:'On a call'},
 'Setting up':{hello:'First start',settings:'Settings',trouble:'No access'},
 'iPhone':{phone:'Add from iPhone',lock:'iPhone reminder'}}
const FLAT=Object.assign({},...Object.values(SCREENS)), KEYS=Object.keys(FLAT)
const STEPS=[D(10,22,15),D(11,9,30),D(11,12,30),D(11,13,40)]
let uid=0
const N=(t,due,x,y,o={})=>({id:'n'+uid++,t,due,x,y,body:'',...o})
let notes=[
 N('Chiamare la segreteria',D(11,12),4,9),
 N('Scrivere a club',D(11,14),50,12,{imp:true,body:'Chiedere la sala per il 20 e dire quanti siamo.'}),
 N('Restituire il libro di analisi',D(11,18),44,56),
 N('Rispondere a Marta',D(12,10),60,68),
 N('Consegnare la relazione di chimica',D(14,23,59),40,40),
 N('Comprare il latte',null,40,40), N('Cambiare la lampadina',null,40,40),
 N('Video sui font PostScript',null,40,40,{quiet:true}), N('Regalo per papà',D(20,18),40,40)]
const flood=[N('Chiamare la segreteria',D(11,12),3,8),N('Scrivere a club',D(11,14),36,5,{imp:true}),N('Pagare la bolletta',D(11,11),66,26),N('Mandare il video a Luca prima della riunione',D(11,13,30),9,44),N('Prenotare il treno',D(11,15,30),46,58),N('Restituire il libro di analisi',D(11,18),30,44)]
let finished=[{t:'Mandare il modulo',w:'Thu 10 Dec, 18:10'},{t:'Prenotare il dentista',w:'Wed 9 Dec, 11:32'}]
let screen='notes',theme='light',step=2,level=1,cur=notes[1],draft='',got=null,picking=null,secs=1478,undoFn=null,access=false

const clock=()=>({add:STEPS[0],phone:STEPS[0],morning:D(11,8,5),yell:D(11,13,(level-1)*10),later:D(11,13),doing:D(11,13,24),ask:D(11,13,25),call:D(11,13),flood:D(11,13,40),lock:D(11,13)})[screen]||STEPS[step]
const hm=d=>d.getHours()+':'+String(d.getMinutes()).padStart(2,'0')
const day=d=>d.toLocaleDateString('en-GB',{weekday:'short',day:'numeric',month:'short'}).replace(',','')
const fmt=d=>day(d)+', '+hm(d)
const hours=n=>n.due?(n.due-clock())/36e5:Infinity
function span(h){const m=Math.round(Math.abs(h)*60),H=Math.floor(m/60),M=m%60;return[H?H+' h':'',M?M+' min':''].filter(Boolean).join(' ')||'0 min'}
function when(n){if(!n.due)return n.quiet?'Just a note':'';const h=hours(n);return h<0?'Late by '+span(h):h<24?hm(n.due)+', '+span(h)+' left':fmt(n.due)}
const size=n=>{const h=hours(n);return h<=.5?3:h<=3?2:h<=24?1:0}
/* Reads the sentence. Mockup only: the app will use Apple's date finder. */
const WD = [['domenica','sunday'],['lunedì','lunedi','monday'],['martedì','martedi','tuesday'],['mercoledì','mercoledi','wednesday'],['giovedì','giovedi','thursday'],['venerdì','venerdi','friday'],['sabato','saturday']]
function parse(text){
  const NOW=clock(), by=/\s(entro|by|before)\s/i.test(' '+text); let s=' '+text.trim()+' ', d=null, h=null, m=0, x
  const cut=re=>{const x=s.match(re); if(x) s=s.replace(re,' '); return x}
  const not=cut(/(non|not)\s+(è\s+)?(molto\s+)?(importante|urgente|important|urgent)/i)
  const imp=!!cut(/(molto|very)?\s*(importantissim[oa]|importante|urgente|important|urgent)/i)&&!not
  const add=n=>{d=new Date(NOW);d.setDate(d.getDate()+n)}
  if(x=cut(/\s(?:fra|tra|in)\s+(un[a']?|\d+)\s*(ora|ore|hours?|minuti|minutes?)(?=[\s.,])/i)||s.match(/\s(?:fra|tra)\s+(un)'(ora)(?=[\s.,])/i)){
    s=s.replace(x[0],' '); const n=+x[1]||1; d=new Date(+NOW+n*(/min/i.test(x[2])?6e4:36e5)); h=d.getHours(); m=d.getMinutes()
  } else if(x=cut(/\s(entro|per|by|before)?\s*(dopodomani|domani|oggi|stasera|tomorrow|today|tonight)(?=[\s.,])/i)){
    const w=x[2].toLowerCase(); add(w=='dopodomani'?2:/domani|tomorrow/.test(w)?1:0); if(/stasera|tonight/.test(w))h=20
  } else if(x=cut(new RegExp('\\s(entro|per|by|on)?\\s*('+WD.flat().join('|')+')(?=[\\s.,])','i'))){
    const i=WD.findIndex(a=>a.includes(x[2].toLowerCase())); add(((i-NOW.getDay()+7)%7)||7)
  } else if(x=cut(/\s(entro|per)?\s*il\s+(\d{1,2})(?=[\s.,])/i)){
    d=new Date(NOW.getFullYear(),NOW.getMonth(),+x[2]); if(d<NOW)d.setMonth(d.getMonth()+1)
  }
  if(h==null&&(x=cut(/\s(entro\s+)?(alle|le|at)\s+(\d{1,2})([:.](\d\d))?\s*(am|pm)?(?=[\s.,])/i))){
    h=+x[3]; m=+(x[5]||0); if(x[6]?/pm/i.test(x[6])&&h<12:h>=1&&h<=7)h+=12
    if(!d) add(h*60+m>NOW.getHours()*60+NOW.getMinutes()?0:1)
  } else if(h==null&&(x=cut(/\s(mattina|pomeriggio|sera|morning|afternoon|evening)(?=[\s.,])/i))) h=/mat|mor/i.test(x[1])?9:/pom|aft/i.test(x[1])?15:20
  if(d) d.setHours(h??18,m,0,0)
  const t=s.replace(/[\s.,]+/g,' ').trim()
  return {t:(t[0]||'').toUpperCase()+t.slice(1),due:d,imp,by}
}
function plan(g){
  if(!g.due) return g.quiet?'Stays on screen and never interrupts you.':'Stays on screen and interrupts you once a day.'
  if(g.by===false) return 'Yells '+(g.due.toDateString()==clock().toDateString()?'':'on '+day(g.due)+' ')+'at '+hm(g.due)+', then every 10 minutes until you act.'
  const awake=x=>x.getHours()<8?D(x.getDate()-1,23):x
  const t=[...new Set((g.imp?[5,2,1]:[1]).map(n=>+awake(new Date(g.due-n*36e5))))].map(x=>new Date(x)).filter(x=>x>clock())
  return (t.length?'Yells '+[...new Set(t.map(day))].map(d=>(d==day(g.due)?'at ':'on '+d+' at ')+t.filter(x=>day(x)==d).map(hm).join(', ')).join(' and ')+', then every 10 minutes':'Yells every 10 minutes')+' until you act.'
}



/* ---- faces ---- */
function face(z){
 const eyes=z==0?'<path class="ln" d="M18 26q12 9 24 0M58 26q12 9 24 0"/>':`<circle class="eye" cx="30" cy="26" r="${12+z*2}"/><circle class="eye" cx="70" cy="26" r="${12+z*2}"/><g class="pup"><circle cx="30" cy="26" r="${8-z}"/><circle cx="70" cy="26" r="${8-z}"/></g>`
 const brow=z<2?'':`<path class="ln" style="stroke-width:${z+4}" d="M12 ${z==3?2:8}L46 ${z==3?16:15}M88 ${z==3?2:8}L54 ${z==3?16:15}"/>`
 const mouth=['<path class="ln" d="M40 48q10 5 20 0"/>','<path class="ln" d="M38 54h24"/>','<ellipse class="hole" cx="50" cy="60" rx="15" ry="10"/>','<path class="hole" d="M16 56q34-14 68 0q2 38-34 38T16 56z"/><path class="tooth" d="M24 53q26-8 52 0l-2 9q-24-6-48 0z"/><path class="tong" d="M34 88q16-16 32 0q-16 9-32 0z"/>'][z]
 return `<svg viewBox="0 0 100 ${[56,62,74,96][z]}" aria-hidden="true">${eyes}${brow}${mouth}</svg>`}
const happy='<svg viewBox="0 0 100 66" aria-hidden="true"><circle class="eye" cx="30" cy="24" r="15"/><circle class="eye" cx="70" cy="24" r="15"/><g class="pup"><circle cx="30" cy="24" r="8"/><circle cx="70" cy="24" r="8"/></g><path class="ln" d="M36 52q14 12 28 0"/></svg>'
const icon='<svg class="icon" viewBox="0 0 120 120" aria-hidden="true"><rect width="120" height="120" rx="28" fill="#ff5242"/><g transform="translate(12 8) scale(.96)"><circle class="eye" cx="32" cy="30" r="17"/><circle class="eye" cx="68" cy="30" r="17"/><circle cx="35" cy="32" r="7" fill="#1f1014"/><circle cx="65" cy="32" r="7" fill="#1f1014"/><path class="ln" style="stroke-width:8" d="M12 8L46 20M88 8L54 20"/><path class="hole" d="M8 62q42-16 84 0q2 48-42 48T8 62z"/><path class="tooth" d="M18 59q32-10 64 0l-3 12q-29-8-58 0z"/><path class="tong" d="M30 102q20-20 40 0q-20 12-40 0z"/></g></svg>'
const tiny='<svg viewBox="0 0 18 18" aria-hidden="true"><path fill="currentColor" fill-rule="evenodd" d="M5 1h8a4 4 0 0 1 4 4v8a4 4 0 0 1-4 4H5a4 4 0 0 1-4-4V5a4 4 0 0 1 4-4zM6 4.6a1.6 1.6 0 1 0 0 3.2 1.6 1.6 0 0 0 0-3.2zm6 0a1.6 1.6 0 1 0 0 3.2 1.6 1.6 0 0 0 0-3.2zM4.5 10h9c0 3-2 5-4.500 5s-4.500-2-4.500-5z"/></svg>'
const bigEyes=()=>{const s=[0,8,16,24][level];return `<svg class="eyes" viewBox="0 0 400 130" aria-hidden="true"><circle class="eye" cx="120" cy="82" r="46"/><circle class="eye" cx="280" cy="82" r="46"/><g class="pup big-p"><circle cx="120" cy="82" r="${22-level*3}"/><circle cx="280" cy="82" r="${22-level*3}"/></g><path class="ln" style="stroke-width:20" d="M48 ${38-s}L176 ${46+s}M352 ${38-s}L224 ${46+s}"/></svg>`}

/* ---- desktop and notes ---- */
const lights='<i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i>'
function desk(){
 const l=list(),hot=l.filter(n=>size(n)>1).length
 const label=screen=='call'?'1 waiting':hot?hot+' urgent':''
 return `<div class="menubar"><b class="hide">Pages</b><span class="hide">File</span><span class="hide">Edit</span><span class="sp"></span><button data-go="${screen=='menu'?'notes':'menu'}" aria-label="Urlo menu" aria-expanded="${screen=='menu'}">${tiny}${label}</button><span>${day(clock())} ${hm(clock())}</span></div>
<section class="desk w1" aria-hidden="true"><header>${lights}<span>Orario delle lezioni</span></header><div><h4>Orario, primo semestre</h4><p>Lunedì: Analisi 8:30, Chimica 11:30</p><p>Martedì: Informatica 10:00, Analisi 14:30</p><p>Mercoledì: Chimica 8:30, laboratorio 13:00</p><p>Giovedì: Informatica 8:30</p><p>Venerdì: Analisi 10:00, tutorato 16:00</p></div></section>
<section class="desk w2" aria-hidden="true"><header>${lights}<span>Relazione di chimica</span></header><div><h4>Titolazione acido-base</h4><p>Lo scopo dell'esperienza è determinare la concentrazione di una soluzione di acido cloridrico, usando una soluzione di idrossido di sodio a titolo noto e la fenolftaleina come indicatore.</p><p>Dopo aver avvinato la buretta, abbiamo azzerato il livello e aggiunto la base goccia a goccia, agitando la beuta fino al viraggio.</p><p>Abbiamo ripetuto la misura tre volte, scartando la prima perché il volume aggiunto superava il punto di equivalenza.</p></div></section>`}
const list=()=>['empty','hello','trouble'].includes(screen)?[]:screen=='flood'?[...flood,...notes.filter(n=>size(n)==0)]:notes
const busy=()=>screen=='doing'||screen=='ask'
const meta=n=>when(n)?`<span class="m">${esc(when(n))}</span>`:''
function wall(){
 const l=list(),calm=l.filter(n=>busy()?n!==cur:size(n)==0)
 const out=l.filter(n=>!calm.includes(n)).map(n=>{
  const at=`left:min(${n.x}%,calc(100% - var(--w) - 12px));top:${n.y}%`
  if(screen=='ask')return `<div class="n doing ask" role="alertdialog" aria-label="Is it finished?">${happy}<span class="t">Is it finished?</span><p>You've been on "${esc(n.t)}" for 25 minutes.</p><div class="row"><button class="btn onink" data-do="done">Finished</button><button class="btn out" data-go="doing">Still on it</button></div></div>`
  if(screen=='doing')return `<div class="n doing" style="${at}">${happy}<span class="t">${esc(n.t)}</span><div class="clock">${time()}</div><span class="m">Asks if you've finished at 25:00</span><div class="row"><button class="btn onink" data-do="done">Finished</button><button class="btn" data-do="stop">Stop</button></div></div>`
  const z=size(n);return `<button class="n z${z}" data-id="${n.id}" style="${at}">${z>1?face(z):''}<span class="t ${n.t.length>26?'long':''}">${esc(n.t)}</span>${meta(n)}</button>`}).join('')
 return out+(calm.length?`<aside class="pile" aria-label="Notes that can wait"><header>${face(0)}${busy()?'After this one':calm.length+' can wait'}</header>${calm.map(n=>`<button data-id="${n.id}">${esc(n.t)}${meta(n)}</button>`).join('')}</aside>`:'')}
const time=()=>Math.floor(secs/60)+':'+String(secs%60).padStart(2,'0')

/* ---- pieces ---- */
function pickView(none){const c=clock(),o=[['In 15 minutes',new Date(+c+9e5)],['In 1 hour',new Date(+c+36e5)]];if(c.getHours()<19)o.push(['Tonight at 20:00',D(c.getDate(),20)]);o.push(['Tomorrow at 9:00',D(c.getDate()+1,9)])
 return `<div class="pick"><div class="row ${screen=='later'?'mid':''}">${o.map(([l,d])=>`<button class="chip" data-pick="${+d}">${l}</button>`).join('')}${none?'<button class="chip" data-pick="none">No time</button>':''}</div><input class="say" id="say" aria-label="Say when" placeholder="Or say when, like tomorrow at 9" autocomplete="off"></div>`}
const chips=n=>`<div class="row"><button class="chip" data-do="time" aria-expanded="${picking=='time'}">${n.due?esc(fmt(n.due)):'No time set'}</button><button class="chip ${n.imp?'on':''}" data-do="imp">${n.imp?'Very important':'Normal'}</button>${n.due?'':`<button class="chip ${n.quiet?'on':''}" data-do="quiet" aria-pressed="${!!n.quiet}">Just a note</button>`}</div>${picking=='time'?pickView(true):''}<p>${plan(n)}</p>`
const gotView=()=>!got||!got.t?'<p>Say or type what you have to do, and when.</p>':`<h2>${esc(got.t)}</h2>${chips(got)}`
const V={
 add:()=>`<div class="over scrim"><form class="panel" role="dialog" aria-label="Add a note"><textarea class="field big" id="in" rows="1" aria-label="New note" placeholder="What do you have to do?">${esc(draft)}</textarea><div class="got" id="got">${gotView()}</div><div class="row end"><button type="button" class="btn" data-go="notes">Cancel</button><button type="button" class="btn pri" data-do="save">Save note</button></div></form></div>`,
 open:()=>`<div class="over scrim"><form class="panel" role="dialog" aria-label="Note"><textarea class="field big" id="et" rows="1" aria-label="Note">${esc(cur.t)}</textarea><textarea class="field" id="eb" rows="2" aria-label="Details" placeholder="Details">${esc(cur.body)}</textarea><div class="got">${chips(cur)}</div><div class="row between"><button type="button" class="btn danger" data-do="del">Delete</button><span class="row"><button type="button" class="btn" data-go="notes">Close</button><button type="button" class="btn pri" data-do="start">Do it now</button></span></div></form></div>`,
 menu:()=>`<div class="menu" role="menu"><button role="menuitem" data-go="add">Add a note<kbd>⌃⌥N</kbd></button><button role="menuitem" data-go="finished">Finished notes</button><hr><button role="menuitem" data-go="settings">Settings<kbd>⌘,</kbd></button><button role="menuitem" data-do="quit">Quit Urlo</button></div>`,
 empty:()=>`<div class="blank">${face(0)}<b>Nothing to do</b><p>Add a note and Urlo wakes up when it's time.</p><button class="btn pri" data-go="add">Add a note</button></div>`,
 finished:()=>`<div class="over scrim"><div class="panel"><h2>Finished notes</h2><div>${finished.map((f,i)=>`<div class="fin"><div>${esc(f.t)}<br><small>${f.w}</small></div><button class="btn out" data-back="${i}">Put back</button></div>`).join('')||'<p>Notes you finish appear here.</p>'}</div><div class="row end"><button class="btn pri" data-go="notes">Close</button></div></div></div>`,
 morning(){const l=notes.filter(n=>!n.due&&!n.quiet);return `<div class="over morning">${l.length?face(0):happy}<h1>${l.length?'When will you do these?':'Every note has a plan'}</h1><div class="cards">${l.map(n=>`<article><h2>${esc(n.t)}</h2>${picking==n.id?pickView():`<div class="row"><button class="btn pri" data-m="start" data-k="${n.id}">Do it now</button><button class="btn out" data-m="pick" data-k="${n.id}">Pick a time</button><button class="btn" data-m="quiet" data-k="${n.id}">Just a note</button><button class="btn danger" data-m="del" data-k="${n.id}">Delete</button></div>`}</article>`).join('')}</div><button class="btn onink" data-go="notes">${l.length?'Ask me tomorrow':'Close'}</button></div>`},
 yell(){const t=cur.t;return `<div class="mug l${level} ${screen}" role="alertdialog" aria-label="${esc(t)}">${bigEyes()}<div class="mouth"><span class="m">${!cur.due?'No time set':hours(cur)<0?when(cur):span(hours(cur))+' left, due '+fmt(cur.due)}</span><h1 class="${t.length>26?'long':''}">${esc(t)}</h1>${screen=='later'?pickView()+'<button class="btn" data-do="unlater">Back</button>':`<div class="row mid"><button class="btn go" data-do="start">Do it now</button><button class="btn out" data-do="later">Later</button><button class="btn" data-do="done">Already done</button></div>`}<span class="esc">Emergency exit: ⌃ ⌥ ⌘ Esc</span></div></div>`},
 later:()=>V.yell(),
 call:()=>`<div class="call" aria-hidden="true"><div>Marta</div><div>You</div></div>`,
 hello:()=>`<div class="over scrim"><div class="window"><header>${lights}<span>Urlo</span></header><div class="in hello">${icon}<h1>I'll yell until you do it</h1><div class="steps"><div class="line"><span>Let Urlo use Reminders<small>Your notes are saved there, so they reach your iPhone.</small></span>${access?'<span class="ok">Allowed</span>':'<button class="btn pri" data-do="allow">Allow</button>'}</div><div class="line"><span>Open when the Mac starts</span><input type="checkbox" checked aria-label="Open when the Mac starts"></div><div class="line"><span>Hear how loud it gets</span><button class="btn out" data-do="test">Yell at me</button></div></div><button class="btn pri" data-go="add">Add your first note</button></div></div></div>`,
 settings:()=>`<div class="over scrim"><div class="window"><header>${lights}<span>Urlo settings</span></header><div class="in set"><h3>Sleep</h3><div class="line"><span>Stay quiet from</span><input type="time" value="00:00" aria-label="Quiet from"></div><div class="line"><span>to</span><input type="time" value="08:00" aria-label="Quiet until"></div><h3>Yelling</h3><div class="line"><span>Voice</span><span class="row"><select aria-label="Voice"><option>Match the note's language</option><option>Alice (Italian)</option><option>Samantha (English)</option></select><button class="btn out" data-do="voice">Listen</button></span></div><div class="line"><span>Loudest volume</span><input type="range" min="0" max="100" value="100" aria-label="Loudest volume"></div><div class="line"><span>Wait while I'm on a call<small>When another app uses the microphone or the camera.</small></span><input type="checkbox" checked aria-label="Wait while I'm on a call"></div><div class="line"><span>Ask if I've finished after</span><select aria-label="Ask after"><option>25 minutes</option><option>45 minutes</option><option>1 hour</option></select></div><h3>Shortcuts</h3><div class="line"><span>Add a note</span><button class="key">⌃ ⌥ N</button></div><div class="line"><span>Emergency exit</span><button class="key">⌃ ⌥ ⌘ Esc</button></div><h3>General</h3><div class="line"><span>Open when the Mac starts</span><input type="checkbox" checked aria-label="Open when the Mac starts"></div><div class="line"><span>Reminders list</span><select aria-label="Reminders list"><option>Urlo</option><option>Reminders</option></select></div></div></div></div>`,
 trouble:()=>`<div class="trouble" role="alert">${face(2).replace('<svg','<svg style="width:84px"')}<b>Urlo can't see your notes</b><p>It needs access to Reminders, where your notes are saved. Turn it on in System Settings, under Privacy & Security.</p><div><button class="btn pri" data-go="notes">Open System Settings</button></div></div>`,
 phone:()=>`<div class="over scrim"><div class="iphone"><div class="bar"><span>22:15</span></div><div class="apps"><span><i></i>Mail</span><span><i></i>Photos</span><span><i></i>Maps</span><span data-x>${icon}Urlo</span></div>${got&&got.saved?`<div class="dialog" style="background:none;padding:40px 0 0"><div class="banner" role="status" style="margin:0 12px;display:flex">${icon}<div><b>${esc(got.t)}</b><span>${got.due?esc(fmt(got.due)):'No time set'}${got.imp?', very important':''}</span></div></div></div>`:`<div class="dialog"><div><b>What do you have to do?</b><textarea class="field" id="in" rows="3" aria-label="New note">${esc(draft)}</textarea><div class="row end"><button class="btn pri" data-do="psave">Done</button></div></div></div>`}</div></div>`,
 lock:()=>`<div class="over scrim"><div class="iphone"><div class="bar"><span></span></div><div class="lock">13:00</div><div class="banner"><svg viewBox="0 0 40 40" aria-hidden="true"><rect width="40" height="40" rx="10" fill="#fff"/><g stroke="#b5b5b5" stroke-width="2.5"><path d="M16 11h18M16 20h18M16 29h18"/></g><circle cx="9" cy="11" r="3" fill="#2f6bff"/><circle cx="9" cy="20" r="3" fill="#ff5242"/><circle cx="9" cy="29" r="3" fill="#ffb340"/></svg><div><b>Scrivere a club</b><span>Reminders, today at 14:00</span></div></div></div></div>`
}
function render(focus){
 document.documentElement.dataset.theme=theme
 const bare=['yell','later'].includes(screen)
 $('#stage').innerHTML=(bare?'':desk())+(bare||['call','phone','lock'].includes(screen)?'':wall())+(V[screen]?V[screen]():'')+'<div id="toast" role="status"></div>'
 const extra={notes:['pass','Make time pass'],add:['demo','Dictate the example'],phone:['demo','Dictate the example'],yell:['ignore',level==3?'Ignore it (start over)':'Ignore it'],call:['hang','End the call']}[screen]
 $('#bar').innerHTML=`<button data-do="prev" aria-label="Previous screen">Back</button><select id="pickscreen" aria-label="Screen">${Object.entries(SCREENS).map(([g,s])=>`<optgroup label="${g}">${Object.entries(s).map(([k,v])=>`<option value="${k}" ${k==screen?'selected':''}>${v}</option>`).join('')}</optgroup>`).join('')}</select><button data-do="next" aria-label="Next screen">Next</button>${extra?`<button data-do="${extra[0]}">${extra[1]}</button>`:''}<span class="sp"></span><button data-do="theme">${theme=='light'?'Show dark':'Show light'}</button>`
 history.replaceState(null,'',`#${screen}-${theme}${screen=='notes'&&step!=2?'-'+step:screen=='yell'&&level>1?'-'+level:''}`)
 if(focus)$(focus)?.focus()}
const hush=()=>window.speechSynthesis?.cancel()
function speak(){if(!window.speechSynthesis)return;hush();const u=new SpeechSynthesisUtterance(cur.t+['','.','. Adesso.','! Adesso! Muoviti!'][level]);u.lang='it-IT';u.volume=[0,.35,.7,1][level];u.rate=[1,1,1.05,1.15][level];speechSynthesis.speak(u)}
function go(s,keep){hush();clearInterval(typing);if(['yell','later','doing','ask','open'].includes(s)&&!keep&&!notes.includes(cur))cur=notes.find(n=>n.imp)||notes[0]||N('Scrivere a club',D(11,14),50,12,{imp:true}),notes.includes(cur)||notes.unshift(cur)
 screen=s;picking=null;level=1;if(s=='add'||s=='phone'){draft='';got=null}if(s=='doing')secs=1478
 render(s=='add'||s=='phone'?'#in':'');if(s=='yell')speak()}
function toast(m,undo){const t=$('#toast');undoFn=undo;t.innerHTML=`<span>${esc(m)}</span>${undo?'<button data-do="undo">Undo</button>':''}`;t.classList.add('on');clearTimeout(toast.x);toast.x=setTimeout(()=>$('#toast').classList.remove('on'),6000)}
const drop=n=>{for(const a of [notes,flood]){const i=a.indexOf(n);if(i>=0)a.splice(i,1)}}
function finish(n){const end=()=>{const f={t:n.t,w:fmt(clock()),n};drop(n);finished.unshift(f);go('notes');toast('Finished: '+n.t,()=>{finished.splice(finished.indexOf(f),1);notes.unshift(n);cur=n})};const el=$('.doing');if(el){el.classList.add('bye');setTimeout(end,360)}else end()}
function remove(n,s){drop(n);go(s);toast('Deleted: '+n.t,()=>notes.push(n))}
function applyPick(d){
 if(screen=='later'){const n=cur,c=clock();go('notes');toast(`${n.t} yells again ${d.getDate()==c.getDate()?'at '+hm(d):'on '+fmt(d)}`);return}
 if(picking=='time'){const n=screen=='open'?cur:got;n.due=d;if(d){n.quiet=false;n.by=false}picking=null;render();return}
 const n=notes.find(x=>x.id==picking);if(n){n.due=d;picking=null;render();toast(n.t+': '+fmt(d))}}
let typing
const live=()=>{const g=$('#got');if(g)g.innerHTML=gotView()}
const redo=()=>screen=='open'?render():live()
const A={
 theme(){theme=theme=='light'?'dark':'light';render()},pass(){step=(step+1)%4;render()},prev(){go(KEYS[(KEYS.indexOf(screen)-1+KEYS.length)%KEYS.length])},next(){go(KEYS[(KEYS.indexOf(screen)+1)%KEYS.length])},
 ignore(){level=level%3+1;render();speak()},later(){go('later',1)},unlater(){go('yell',1)},start(){go('doing',1)},stop(){go('notes')},done(){finish(cur)},del(){remove(cur,'notes')},hang(){go('yell')},
 time(){picking=picking=='time'?null:'time';redo()},imp(){const n=screen=='open'?cur:got;n.imp=!n.imp;redo()},quiet(){const n=screen=='open'?cur:got;n.quiet=!n.quiet;redo()},
 demo(){clearInterval(typing);if(!$('#in'))go(screen);let i=0;typing=setInterval(()=>{const e=$('#in');if(!e){clearInterval(typing);return}draft=EX.slice(0,++i);e.value=draft;got=parse(draft);live();if(i==EX.length)clearInterval(typing)},24)},
 save(){if(!got||!got.t){$('#in').focus();return}const n=N(got.t,got.due,30,36,{imp:got.imp,by:got.by,quiet:got.quiet});notes.push(n);step=2;go('notes');toast('Saved: '+n.t,()=>drop(n))},
 psave(){if(!got||!got.t){$('#in').focus();return}clearInterval(typing);got.saved=true;render()},
 allow(){access=true;render()},test(){cur=notes.find(n=>n.imp)||cur;go('yell',1)},voice(){speak()},quit(){go('notes');toast('This closes Urlo')},undo(){undoFn?.();undoFn=null;render()}}
document.addEventListener('submit',e=>e.preventDefault())
document.addEventListener('click',e=>{const b=e.target.closest('button');if(!b)return;const s=b.dataset
 if(s.moved){delete s.moved;return}
 if(s.id){cur=[...notes,...flood].find(n=>n.id==s.id);const st=step;go('open',1);step=st}
 else if(s.pick)applyPick(s.pick=='none'?null:new Date(+s.pick))
 else if(s.back){const f=finished.splice(+s.back,1)[0];notes.push(f.n||N(f.t,null,40,40));render();toast('Put back: '+f.t)}
 else if(s.m){const n=notes.find(x=>x.id==s.k);if(s.m=='start'){cur=n;go('doing',1)}else if(s.m=='pick'){picking=n.id;render('#say')}else if(s.m=='quiet'){n.quiet=true;render()}else remove(n,'morning')}
 else if(s.go)go(s.go,s.go=='doing')
 else if(s.do)A[s.do]()})
document.addEventListener('change',e=>{if(e.target.id=='pickscreen')go(e.target.value)})
document.addEventListener('input',e=>{const t=e.target;if(t.id=='in'){clearInterval(typing);draft=t.value;got=parse(draft);live()}if(t.id=='et')cur.t=t.value.replace(/\n/g,' ')||'Untitled';if(t.id=='eb')cur.body=t.value})
document.addEventListener('keydown',e=>{const t=e.target
 if(e.key=='Enter'&&t.id=='in'){e.preventDefault();screen=='phone'?A.psave():A.save()}
 if(e.key=='Enter'&&t.id=='et')e.preventDefault()
 if(e.key=='Enter'&&t.id=='say'){e.preventDefault();const d=parse(t.value).due;if(d)applyPick(d);else{t.value='';t.placeholder="I didn't catch a time. Try tomorrow at 9"}}
 if(e.key=='Escape'&&['add','open','finished','menu','settings'].includes(screen))go('notes')
 if(e.ctrlKey&&e.altKey&&e.code=='KeyN'){e.preventDefault();go('add')}})
let drag
document.addEventListener('pointerdown',e=>{const s=e.target.closest('.n[data-id]');if(s)drag={s,x:e.clientX-s.offsetLeft,y:e.clientY-s.offsetTop,sx:e.clientX,sy:e.clientY}})
document.addEventListener('pointermove',e=>{
 $$('.pup').forEach(p=>{const r=p.getBoundingClientRect(),dx=e.clientX-r.x-r.width/2,dy=e.clientY-r.y-r.height/2,d=Math.hypot(dx,dy)||1,k=p.classList.contains('big-p')?22:5,f=Math.min(1,d/90);p.style.setProperty('--ex',dx/d*k*f+'px');p.style.setProperty('--ey',dy/d*k*f+'px')})
 if(!drag||(Math.hypot(e.clientX-drag.sx,e.clientY-drag.sy)<6&&!drag.on))return;drag.on=1;drag.s.classList.add('drag')
 const r=$('#stage').getBoundingClientRect(),n=[...notes,...flood].find(n=>n.id==drag.s.dataset.id);n.x=(e.clientX-drag.x)/r.width*100;n.y=Math.max(4,(e.clientY-drag.y)/r.height*100);drag.s.style.left=n.x+'%';drag.s.style.top=n.y+'%'})
document.addEventListener('pointerup',()=>{if(drag?.on){drag.s.dataset.moved=1;drag.s.classList.remove('drag')}drag=null})
setInterval(()=>{if(screen!='doing')return;secs++;if(secs>=1500){go('ask',1);return}const c=$('.doing .clock');if(c)c.textContent=time()},1000)
const h=location.hash.slice(1).split('-');if(FLAT[h[0]])screen=h[0];if(h[1]=='dark')theme='dark';if(h[2]){if(screen=='yell')level=Math.min(3,+h[2]||1);else step=Math.min(3,+h[2]||0)}
render()
