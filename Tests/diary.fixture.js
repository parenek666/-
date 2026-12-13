'use strict'
// Shared by the scene and diary. No timer owns or replaces the actual text.
class MotionEngine {
 constructor(){
  this.media=matchMedia('(prefers-reduced-motion: reduce)')
  this.out='cubic-bezier(.16,.76,.19,1)'
  this.spring='cubic-bezier(.18,.83,.25,1.105)'
  this.live=new Set()
  this.byElement=new WeakMap()
  this.heading=-1
  this.types=['Печать','Подъём','Барабан','Резкость','Волна','Раздвижка','По словам','По строкам','Поворот','Оттиск','Пружина','Справа']
  this.media.addEventListener('change',()=>this.settle())
 }
 get off(){return this.media.matches||document.body.classList.contains('quiet')}
 play(node,frames,options={},key='base'){
  if(!node||!node.animate)return null
  let slots=this.byElement.get(node)
  if(!slots){slots=new Map();this.byElement.set(node,slots)}
  const last=slots.get(key)
  if(last)last.cancel()
  if(this.off)return null
  const animation=node.animate(frames,{duration:620,easing:this.out,fill:'backwards',...options})
  this.live.add(animation);slots.set(key,animation)
  const clean=()=>{this.live.delete(animation);if(slots.get(key)===animation)slots.delete(key)}
  if(key==='press'&&options.fill==='forwards')animation.finished.catch(clean);else animation.finished.then(clean,clean)
  return animation
 }
 settle(root=null){
  for(const a of this.live){
    if(!root||root.contains(a.effect.target))a.cancel()
  }
 }
 // A symmetric stretch matrix keeps diagonals parallel to the travel vector.
 strain(dx,dy,amount){
   const r=dx*dx+dy*dy
   if(r<.001||Math.abs(amount)<.00001)return 'matrix(1,0,0,1,0,0)'
   const a=1+Math.min(.42,Math.max(-.155,amount)),b=1/Math.pow(a,.78),q=(a-b)/r
   return 'matrix('+(b+dx*dx*q).toFixed(5)+','+(dx*dy*q).toFixed(5)+','+(dx*dy*q).toFixed(5)+','+(b+dy*dy*q).toFixed(5)+',0,0)'
 }
 impulse(t){
   // Anticipation, extension under acceleration, contact, rebound, rest.
   const bell=(u,start,end)=>u<=start||u>=end?0:Math.sin(Math.PI*(u-start)/(end-start))**2
   return -.22*bell(t,0,.15)+bell(t,.085,.625)-.36*bell(t,.51,.814)+.095*bell(t,.744,.975)
 }
 fly(node,x,y,delay=0,duration=700,options={}){
   if(!node||this.off)return
   const strength=options.strength??.085
   const frames=Array.from({length:39},(_,i)=>{
    const t=i/38,u=1-t
    const f=u**4*(1+4*t)-.038*Math.sin(t*Math.PI)**2
    const sy=this.strain(x,y,this.impulse(t)*strength)
    return {transform:'translate3d('+(x*f).toFixed(2)+'px,'+(y*f).toFixed(2)+'px,0) '+sy,opacity:1-(1-(options.min??.17))*Math.max(0,1-t*2.7)**2}
   })
   return this.play(node,frames,{duration,delay,easing:'linear'},'fly')
 }


 // Analytic step response of a damped oscillator, independent of screen Hz.
 springAt(t,w=11,z=.68){
   if(t<=0)return 0
   if(t>=1)return 1
   const a=Math.sqrt(1-z*z),b=w*a*t
   const k=1-Math.exp(-w*z*t)*(Math.cos(b)+z/a*Math.sin(b))
   return k+(1-k)*Math.max(0,(t-.86)/.14)**2
 }
 track(project,n=38){
   return Array.from({length:n+1},(_,i)=>project(i/n,this.springAt(i/n)))
 }
 press(node,pushed){
   if(!node||this.off)return
   const a=getComputedStyle(node).scale
   const raw=a==='none'?[1,1]:a.split(' ').map(Number)
   const x=raw[0]||1,y=raw[1]||x,goal=pushed?[1.018,.929]:[1,1]
   const frames=this.track(t=>{
     const k=this.springAt(t,pushed?8:12,pushed?.86:.56)
     return {scale:(x+(goal[0]-x)*k).toFixed(5)+' '+(y+(goal[1]-y)*k).toFixed(5)}
   },pushed?14:32)
   this.play(node,frames,{duration:pushed?238:610,easing:'linear',fill:pushed?'forwards':'none'},'press')
 }
 rebound(node,dx,dy,power=.08,delay=0){
   if(this.off||!node)return
   const size=Math.hypot(dx,dy)||1
   this.play(node,this.track((t,k)=>{
     const q=Math.sin(Math.PI*t)*Math.exp(-2*t),v=power*this.impulse(t)
     return {translate:(dx/size*q*9)+'px '+(dy/size*q*9)+'px',scale:(1+v*(Math.abs(dx/size)-.48))+' '+(1+v*(Math.abs(dy/size)-.48))}
   }),{duration:677,delay,easing:'linear'},'impact')
 }
 springPanel(node,x,y,sx,sy,flip=false,back=false){
   const frames=this.track(t=>{
    const u=back?1-t:t
    const k=this.springAt(u,9.3,.792),q=1-k
    const strain=this.strain(x,y,.098*this.impulse(u))
    const turn=flip?'perspective(1220px) rotateY('+(x<0?56:-56)*q+'deg) rotateZ('+q*5+'deg) ':''
    const a=1-(1-sx)*q,b=1-(1-sy)*q
    return {transform:'translate3d('+x*q+'px,'+y*q+'px,0) '+turn+strain+' scale('+a+','+b+')',borderRadius:Math.max(0,Math.min(120,85*q+12*Math.sin(u*Math.PI)))+'px',opacity:Math.min(1,.15+u*5.7)}
   },56)
   return this.play(node,frames,{duration:back?762:flip?1260:1060,easing:'linear'},'launch')
 }


 textFrames(i,j,n){
  const final={opacity:1,transform:'none'},r=n<2?0:j/(n-1)-.5
  const start=(transform,opacity=.03)=>({opacity,transform})
  switch(i){
   case 0:return [{opacity:0,clipPath:'inset(0 100% 0 0)'},{opacity:1,clipPath:'inset(0 0 0 0)'}]
   case 1:return [start('translateY(.49em)'),final]
   case 2:return [start('perspective(310px) translateY(-45%) rotateX(68deg)'),final]
   case 3:return [{...start('scale(1.13)'),filter:'blur(3px)'},{...final,filter:'blur(0px)'}]
   case 4:return [start('translateY('+(.54*Math.sin(j*1.1+1))+'em)'),{opacity:1,transform:'translateY(-.05em)',offset:.74},final]
   case 5:return [start('translateX('+r*1.52+'em) scaleX(.68)'),final]
   case 6:return [start('translate(-.38em,.12em)'),final]
   case 7:return [{clipPath:'inset(100% 0 0 0)',transform:'translateY(25%)'},{clipPath:'inset(0% 0 0 0)',transform:'none'}]
   case 8:return [start('perspective(260px) rotateY(-83deg) rotateZ(-8deg)'),final]
   case 9:return [start('scale(.46,1.51)',.11),{transform:'scale(1.07,.95)',offset:.69,opacity:1},final]
   case 10:return [start('scale(.44)'),{transform:'scale(1.14)',offset:.59,opacity:1},{transform:'scale(.98)',offset:.8},final]
   default:return [start('translateX(.82em) skew(-15deg)'),final]
  }
 }
 text(node,style=0,delay=0,preview=false){
  if(!node||this.off||node.querySelector('input,button,svg,textarea,a,[contenteditable]'))return
  const text=node.textContent
  if(!text.trim()||text.length>52||node.childElementCount||node.matches?.('input,textarea,[contenteditable]'))return
  const id=this.heading<0||preview?style:this.heading
  const words=text.split(/(\s+)/u)
  if(words.some(w=>w.length>19))return
  let list=[],units=document.createDocumentFragment()
  const spanNode=(t,cls)=>{let b=document.createElement('span');b.textContent=t;b.className=cls;return b}
  for(let w of words){
    if(!w)continue
    if(/^\s+$/u.test(w)){units.append(document.createTextNode(w));continue}
    const word=spanNode('','motion-word')
    if(id===6||id===7){word.textContent=w;list.push(word)}
    else{
      for(let part of this.segmenter?this.segmenter.segment(w):Array.from(w)){
        let q=spanNode(part.segment??part,'motion-letter')
        word.append(q);list.push(q)
      }
    }
    units.append(word)
  }
  if(!list.length)return
  const previousLabel=node.getAttribute('aria-label')
  if(previousLabel===null)node.setAttribute('aria-label',text)
  node.replaceChildren(units)
  const n=list.length,tops=id===7?list.map(el=>el.offsetTop):[],lines=Array.from(new Set(tops))
  const total=id===0?Math.min(675,n*47):Math.min(391,n*45)
  const jobs=list.map((q,j)=>{
   const rank=n===1?0:id===7?lines.indexOf(tops[j])/Math.max(1,lines.length-1):id===11?1-j/(n-1):id===5?Math.abs(2*j/(n-1)-1):j/(n-1)
   return this.play(q,this.textFrames(id,j,n),{easing:id===0?this.out:this.spring,duration:id===0?125:id===10?740:570,delay:delay+rank*total},'letters')
  })
  // Restore normal shaping and selection as soon as the last glyph settles.
  Promise.all(jobs.map(q=>q?.finished.catch(()=>{}))).then(()=>{
   if(node.contains(list[0])&&node.textContent===text)node.textContent=text
   if(previousLabel===null&&node.getAttribute('aria-label')===text)node.removeAttribute('aria-label')
  })
 }
 digits(node,value,delay=0){
  if(!node||node.textContent===value)return
  const old=node.textContent
  if(this.off){node.textContent=value;node.setAttribute('aria-label',value);return}
  if(!node.classList.contains('motion-numeral')||node.children.length!==value.length){
    node.replaceChildren(...Array.from(value,()=>{let s=document.createElement('span');s.setAttribute('aria-hidden','true');return s}))
    node.classList.add('motion-numeral')
  }
  node.setAttribute('aria-label',value)
  Array.from(value).forEach((ch,j)=>{
    const q=node.children[j]
    if(q.textContent===ch)return
    q.textContent=ch
    if(ch===old[j]||ch===':')return
    const down=(value<old?-1:1)
    this.play(q,[{opacity:.42,transform:'perspective(310px) translateY('+down*24+'%) rotateX('+down*50+'deg) scale(.9,1.15)'},{opacity:1,transform:'translateY(-3%) scale(1.035,.96)',offset:.7},{opacity:1,transform:'none'}],{easing:this.spring,duration:594,delay:delay+j*9},'roll')
  })
 }
 bind(){
  this.segmenter=typeof Intl.Segmenter==='function'?new Intl.Segmenter('ru',{granularity:'grapheme'}):null
  const active=new Map()
  document.addEventListener('pointerdown',e=>{
   const b=e.target.closest('button:not(.tile),label[for],.iconActions label')
   if(!b||b.disabled||this.off)return
   active.set(e.pointerId,b)
   this.press(b,true)
   const icon=b.querySelector('svg:not(.mark)')
   if(icon)this.play(icon,[{rotate:'0deg'},{rotate:'-10deg',offset:.37},{rotate:'0deg'}],{duration:620},'response')
  },{capture:true,passive:true})
  const release=e=>{
   let b=active.get(e.pointerId)
   if(!b)return
   active.delete(e.pointerId)
   this.press(b,false)
  }
  for(const type of ['pointerup','pointercancel'])document.addEventListener(type,release,true)
  window.addEventListener('blur',()=>{for(const pointerId of active.keys())release({pointerId})})
  document.addEventListener('focusin',e=>{
    if(e.target.matches('input:not([type=file]),textarea,select'))this.play(e.target,[{translate:'0 2px'},{translate:'0 -1px'},{translate:'0 0'}],{duration:510},'field')
  })
 }
}
const motionFX=new MotionEngine()
motionFX.bind()

// The SVG is generated for each instance. Paint servers are local to that instance.
let emblemSerial=0
function emblem(id){
 const key='em'+(++emblemSerial)
 const url=n=>'url(#'+key+n+')'
 const face=url('face'),edge=url('edge'),sky=url('sky'),dark='#181724'
 const rect=(x,y,w,h,r,fill)=>`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}"/>`
 const path=(d,fill=face)=>`<path d="${d}" fill="${fill}"/>`
 const stroke=(d,color,width=4)=>`<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`
 const disc=(x,y,r,f)=>`<circle cx="${x}" cy="${y}" r="${r}" fill="${f}"/>`
 const group=(cls,v)=>`<g class="${cls}">${v}</g>`
 const row=(n,fn)=>Array.from({length:n},(_,i)=>fn(i)).join('')
 const pages=rect(15,26,70,59,13,face)+row(6,i=>rect(25+i%3*19,46+14*Math.floor(i/3),12,8,2,i===4?edge:dark))
 const shapes=[
 ()=>stroke('M24 89L32 79 M76 89L68 79',face,7)+
   group('chimes',path('M10 31C2 15 24 2 36 13L10 34ZM90 31C98 15 76 2 64 13L90 34Z',edge)+stroke('M12 25Q15 12 28 13M73 13Q86 13 88 25','#fff',2))+
   disc(50,53,36,edge)+disc(50,51,33,face)+disc(50,51,28,sky)+
   row(12,i=>`<path d="M50 27v${i%3?2:4}" stroke="white" opacity=".8" stroke-width="2" transform="rotate(${30*i} 50 51)"/>`)+
   stroke('M50 51L39 43M50 51L62 38','#fff',5)+group('hand',stroke('M50 56V31','#ffdbc1',2))+disc(50,51,3,face),
 ()=>rect(12,21,76,69,14,edge)+pages+group('turnPage',pages)+rect(13,20,74,19,9,edge)+stroke('M30 14V27 M70 14V27',dark,10)+stroke('M30 12V24 M70 12V24',face,7),
 ()=>rect(21,15,62,76,12,edge)+rect(17,11,62,76,12,face)+rect(34,8,28,11,5,edge)+
   row(3,i=>group('tick'+i,stroke('M26 '+(32+i*18)+'l4 4 7-9',edge,4)+rect(43,29+i*18,25-i*4,5,2.5,dark))),
 ()=>rect(10,33,80,54,13,edge)+group('peek',rect(21,11,58,61,9,face)+rect(31,23,37,5,2,dark)+rect(31,34,26,5,2,dark))+
   path('M10 40L44 62Q50 66 56 62L90 40V75Q90 87 78 87H22Q10 87 10 75Z',sky)+stroke('M13 44L45 64Q50 67 55 64L87 44','#fff7',2)+
   stroke('M16 82L37 63M84 82L63 63','#fff4',2)+disc(50,65,7,edge)+disc(50,64,5,face),
 ()=>group('cog',row(8,i=>`<rect x="43" y="7" width="14" height="22" rx="4" fill="${face}" transform="rotate(${45*i} 50 50)"/>`)+disc(50,50,35,face)+disc(50,50,24,edge)+disc(50,50,17,sky)+disc(50,49,10,dark)),
 ()=>group('playSpin',path('M23 20Q23 6 36 13L86 44Q98 52 85 61L36 91Q23 97 23 84Z',edge)+path('M19 18Q19 5 32 12L82 42Q95 50 82 57L32 86Q19 93 19 80Z',face)+path('M31 30Q31 24 37 28L68 47Q73 50 68 53L37 71Q31 75 31 68Z',sky)+stroke('M24 43V19Q25 12 32 16L57 31','#fff',2.2))
 ]
 return `<svg aria-hidden="true" class="emblem e${id}" viewBox="0 0 100 100" fill="none" stroke="none"><defs>
 <linearGradient id="${key}face" x1=".2" y1="0" x2=".8" y2="1"><stop stop-color="#fff"/><stop offset=".33" stop-color="#f8f6f7"/><stop offset=".54" stop-color="#bbbcca"/><stop offset=".64" stop-color="white"/><stop offset="1" stop-color="#ccc6d4"/></linearGradient>
 <linearGradient id="${key}edge" x1="0" y1="0" x2=".3" y2="1"><stop stop-color="var(--shine)"/><stop offset=".3" stop-color="var(--jewel)"/><stop offset=".77" stop-color="var(--deep)"/><stop offset="1" stop-color="var(--jewel)"/></linearGradient>
 <radialGradient id="${key}sky" cx=".28" cy=".2" r=".89"><stop stop-color="var(--jewel)"/><stop offset=".73" stop-color="var(--deep)"/><stop offset="1" stop-color="#201a2a"/></radialGradient>
 </defs>${shapes[id]()}</svg>`
}


;
const media=["data:image/webp;base64,", "data:image/webp;base64,", "data:image/webp;base64,", "data:image/webp;base64,", "data:image/webp;base64,", "data:image/webp;base64,"];
const icons={
mark:'M1 22L10 8M7 22L16 2M13 22L22 2M19 16L28 2',
search:'M20 20L15 15M17 10a7 7 0 1 1-14 0a7 7 0 1 1 14 0',
sun:'M17 12a5 5 0 1 1-10 0a5 5 0 1 1 10 0 M12 1v2m0 18v2M1 12h2m18 0h2M4 4l1.5 1.5M18.5 18.5L20 20M4 20l1.5-1.5M18.5 5.5L20 4',
tasks:'M3 5l2 2 3-4m3 2h10M3 12l2 2 3-4m3 2h10M4 19h2m5 0h10',
calendar:'M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2M3 10h18M8 3v4m8-4v4M8 14h1m3 0h1m3 0h.1M8 17h1m3 0h1',
settings:'M3 6h8m4 0h6M3 12h3m4 0h11M3 18h11m4 0h3M15 6a2 2 0 1 1-4 0a2 2 0 1 1 4 0M10 12a2 2 0 1 1-4 0a2 2 0 1 1 4 0M18 18a2 2 0 1 1-4 0a2 2 0 1 1 4 0',
tray:'M2 14l4-9h12l4 9v5H2zM2 14h6l2 3h4l2-3h6',
play:'M6 4l13 8L6 20z',plus:'M4 12h16M12 4v16',back:'M19 12H5m7-7-7 7 7 7',arrow:'M6 18L18 6M6 6h12v12',left:'M15 5l-7 7 7 7',right:'M9 5l7 7-7 7',
clock:'M21 12a9 9 0 1 1-18 0a9 9 0 1 1 18 0M12 7v5l4 2',
pause:'M8 4v16M16 4v16',check:'M4 12l6 6 10-12',close:'M5 5l14 14m0-14L5 19',book:'M12 6Q8 3 2 5v14q6-2 10 1 4-3 10-1V5q-6-2-10 1v14'}
function icon(k){return '<svg aria-hidden="true" viewBox="0 0 '+(k=='mark'?'29':'24')+' 24" class="'+k+'"><path d="'+icons[k]+'"/></svg>'}
const $=q=>document.querySelector(q),esc=x=>String(x).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
$('.bar').insertAdjacentHTML('afterbegin',icon('mark'))
let tabs=['Сегодня','Задания','Входящие','Профиль','Уроки'],glyph=['sun','tasks','tray','settings','calendar']
let lessons=[['08:00','08:45','История','202','Н. А. Котова'],['08:55','09:40','Русский язык','207','И. С. Волкова'],['09:55','10:40','Геометрия','312','А. В. Орлова'],['10:55','11:40','Физика','206','С. И. Левин'],['11:50','12:35','Литература','214','И. С. Волкова'],['12:45','13:30','Биология','108','Д. А. Миронов']]
let tasks=[['Алгебра','Решить квадратные уравнения, № 304–307',25,0],['Химия','Записать ионные уравнения для двух реакций',20,1],['История','Выписать даты из § 22',15,1],['Русский язык','Упражнение 108, выделить основы предложений',20,3]]
let materials=[['Геометрия','Фото · 10:10','Параллельные прямые. Найдите величину угла A, если угол B равен 55°.'],['Химия','Заметка · 09:00','При обмене ионами может выпадать осадок. Проверьте таблицу растворимости.']]
const start=Date.now(), theme=$('select'), devices=[0].map((tab,i)=>({i,tab,view:'',filter:0,range:2,day:0,index:0,query:''}))
let focus=null
function tabBtn(action,label,g,cls=''){return '<button class="'+cls+'" data-do="'+action+'">'+esc(label)+(g?icon(g):'')+'</button>'}
function fmt(n){return [Math.floor(n/60),n%60].map(x=>('0'+x).slice(-2)).join(':')}
const bell=()=>Math.max(0,1122-Math.floor((Date.now()-start)/1000))
let kinetic=true;let skin='Полярис'
function notify(){
 const open=tasks.filter(t=>!t.done)
 const info=focus&&(focus.end||focus.left!==300)?{title:'Фокус',end:focus.end,detail:fmt(left()),show:'focus'}:{title:open.length?'Задания':'Всё сделано',detail:open.length?open.reduce((n,t)=>n+t[2],0)+' мин':'',show:'tab1'}
 parent.postMessage({app:'scene',info},'*')
}
function left(){return focus?focus.end?Math.max(0,Math.ceil((focus.end-Date.now())/1000)):focus.left:300}
const lanes=[
  ['Сегодня',0,'#ffb850','#ff6939',113,5],
  ['Задания',2,'#bba0ff','#8446ff',7,1],
  ['Входящие',3,'#67f6ca','#11b4bd',-93,6],
  ['Профиль',4,'#a2dcff','#518bfd',-35,3],
  ['Уроки',1,'#73deff','#3874ff',-48,4],
  ['Фокус',5,'#ff97b4','#fb4160',70,2],
  ['Задание',2,'#ecadff','#9644cc',21,10],
  ['Новое задание',2,'#c8dc82','#4acb7e',-146,0],
  ['Поиск',4,'#a6cdff','#6275f6',-31,11],
  ['План дня',1,'#ffbe80','#ec6068',86,8]
]
const screen=d=>({focus:5,detail:6,new:7,search:8,plan:9}[d.view]??d.tab)
const big=(a,t,g)=>tabBtn(a,t,g,'primary')
const small=(a,t,g)=>tabBtn(a,t,g,'second')
const round=(a,t,g)=>`<button class="round" data-do="${a}" aria-label="${t}">${icon(g)}</button>`
const dayName=day=>['Сегодня','Завтра',null,'Через три дня'][day]
const remain=(d)=>tasks.filter(t=>!t.done&&t[3]<=(screen(d)===1?[0,1,6][d.range]:6))
const mins=d=>remain(d).reduce((a,t)=>a+t[2],0)
function itemButton(a,g,title,line,end=''){
 return `<button data-do="${a}" class="line"><i class="box">${icon(g)}</i><span><b>${esc(title)}</b>${line?'<small>'+esc(line)+'</small>':''}</span>${end||icon('right')}</button>`
}
function segments(names,v,key){
 return `<div class="seg" style="--num:${names.length};--sel:${v}" data-seg="${key}"><i></i>${names.map((l,i)=>`<button aria-pressed="${i===v}" data-do="${key+i}">${l}</button>`).join('')}</div>`
}
const meter=n=>'<div class="ticks" aria-hidden="true">'+Array.from({length:49},(_,i)=>'<i class="'+(i<=n*48?'past':'')+'"></i>').join('')+'</div>'
const head=(s,m='')=>`<div class="kicker"><h2>${s}</h2>${m}</div>`
function home(d){
 const item=remain(d)[0]
 return `<div class="nowBlock">${head('Геометрия','<em>3 из 6</em>')}<p>Каб. 312　·　А. В. Орлова</p>
 <div class="count"><strong data-clock>${fmt(bell())}</strong><small>до звонка</small></div>${meter(1-bell()/2700)}
 <aside><time>09:55</time><time>10:40</time></aside></div>
 ${head('Дальше',small('tab4','Все уроки','arrow'))}
 ${lessons.slice(3,5).map(l=>`<button class="line" data-do="tab4"><time>${l[0]}</time><b>${l[2]}</b><small>Каб. ${l[3]}</small></button>`).join('')}
 ${head('Задания',small('tab1',item?mins(d)+' мин':'Готово','arrow'))}
 ${item?itemButton('task'+tasks.indexOf(item),'book',item[0],item[1]):'<p>Все задания выполнены.</p>'}
 ${big('focus',focus?'К таймеру':'Начать с пяти минут','play')}
 <div class="duo">${small('plan','План дня','clock')}${small('tab2','Материалы','tray')}</div>`
}
function school(d){
 const date=new Date(2026,11,16+d.day)
 return `<nav>${round('prev','Предыдущий день','left')}${tabBtn('today',date.toLocaleDateString('ru',{day:'numeric',month:'long'}))}${round('next','Следующий день','right')}</nav>
 <div class="timeline">${d.day?'<p class="empty">Уроков нет</p>'+small('today','К расписанию','back'):lessons.map((l,i)=>`<div class="period ${i===2?'current':i<2?'was':''}"><time>${l[0]}<small>${l[1]}</small></time><i></i><div><b>${l[2]}</b><small>Каб. ${l[3]} · ${l[4]}</small>${i===2?'<em>До звонка　<span data-clock>'+fmt(bell())+'</span></em>':''}</div></div>`).join('')}</div>
 ${d.day?'':'<p class="source">СГО 73</p>'}${big('tab1','Открыть задания','arrow')}`
}
function taskRows(d){
 let s='',prev=-1
 tasks.forEach((t,i)=>{
  if(t[3]>[0,1,6][d.range]||!!t.done!==!!d.filter||!(t[0]+' '+t[1]).toLowerCase().includes(d.query.toLowerCase()))return
  if(prev!==t[3])s+=head(dayName(prev=t[3]))
  s+=`<button class="line issue" data-do="task${i}"><i class="tick">${t.done?icon('check'):''}</i><span><b>${esc(t[0])}</b><small>${esc(t[1])}</small></span><time>${t[2]} мин<small>18:00</small></time></button>`
 })
 return s||'<p class="empty">Ничего не найдено</p>'
}
function homework(d){
 return `<div class="kicker"><h2><strong data-total>${mins(d)}</strong> мин</h2>${small('new','Добавить','plus')}</div>
 ${segments(['Сегодня','До завтра','7 дней'],d.range,'range')}
 <label class="find">${icon('search')}<input type="search" aria-label="Поиск по заданиям" placeholder="Найти задание" value="${esc(d.query)}" data-q></label>
 ${segments(['В работе','Сделано'],d.filter,'filter')}<div class="results">${taskRows(d)}</div>${big('plan','План дня','clock')}`
}
function inbox(d){
 return segments(['Входящие','Архив'],d.filter,'filter')+(materials.map((m,i)=>!!m.done!==!!d.filter?'':`<section class="letter"><aside><em>${esc(m[1])}</em>${small('archive'+i,m.done?'Вернуть':'В архив','tray')}</aside><h2>${esc(m[0])}</h2><p>${esc(m[2])}</p></section>`).join('')||'<p class="empty">Здесь пока пусто</p>')+big('new','Создать задание','plus')
}
function settings(d){
 const muted=document.body.classList.contains('quiet')
 return head('Оформление')+
 itemButton('skin','settings','Тема и фон',skin)+
 itemButton('quiet','sun','Уменьшить движение','',`<i role="switch" aria-label="Уменьшить движение" aria-checked="${muted}" class="switch"></i>`)+
 head('Быстрый доступ')+itemButton('plan','calendar','План дня','')+itemButton('focus','play','Фокус',focus?fmt(left()):'5 минут')+
 '<p class="source">В демоверсии после перезагрузки вернутся примеры.</p>'
}
function detail(d){
 const t=tasks[d.index]
 return `<aside><em>${dayName(t[3])} · 18:00</em><small>≈ ${t[2]} мин</small></aside>
 <h2 class="subject">${esc(t[0])}</h2><p class="bodyText">${esc(t[1])}</p>
 ${big('focus',focus?'К таймеру':'Начать с пяти минут','play')}${small('finish',t.done?'Вернуть в работу':'Выполнено','check')}`
}
function session(d){
 return `<div class="timer"><div class="digits" data-focus>${fmt(left())}</div>${meter(1-left()/300)}</div>
 ${focus?.task?'<h2>'+esc(focus.task[0])+'</h2><p>'+esc(focus.task[1])+'</p>':''}
 ${big('pause',focus.end?'Пауза':!left()?'Повторить':focus.left===300?'Начать':'Продолжить',focus.end?'pause':'play')}${small('stop','Сбросить','close')}`
}
const createTask=()=>`<form>
 <label>Предмет<input name="subject" required maxlength="60" placeholder="Например, физика"></label>
 <label>Что сделать<textarea name="what" maxlength="250" rows="4" placeholder="Условие задания" required></textarea></label>
 <label>Сколько минут понадобится<input type="number" inputmode="numeric" name="minutes" value="20" min="5" max="240" required></label>
 <button class="primary">Сохранить на завтра ${icon('check')}</button></form>`
const find=()=>`<label class="find">${icon('search')}<input type="search" aria-label="Поиск" placeholder="Предмет или действие" data-find></label>
 ${[...tabs,'Фокус · 5 минут','Добавить задание','План дня',...tasks.map(t=>t[0]+' · '+t[1])].map((t,i)=>tabBtn(i<5?'tab'+i:i<=7?['focus','new','plan'][i-5]:'task'+(i-8),t,'arrow','line entry')).join('')}`
function plan(d){
 let m=960
 return head('Перерывы по 5 минут')+(tasks.map((t,i)=>{
  if(t.done)return ''
  let s=fmt(m);m+=t[2]+5
  return `<button class="line" data-do="task${i}"><time>${s}</time><span><b>${esc(t[0])}</b><small>${t[2]} минут</small></span>${icon('right')}</button>`
 }).join('')||'<p>Все задания выполнены.</p>')+big('focus','Начать с пяти минут','play')
}
function mode(d){
 const id=screen(d),[title,image,tint,flare,hue]=lanes[id]
 const caption=['Среда, 16 декабря','Домашняя работа','Материалы','Настройки',new Date(2026,11,16+d.day).toLocaleDateString('ru',{weekday:'long'}),'Таймер · 5 минут',tasks[d.index]?.done?'Сделано':'В работе','На завтра','Разделы и задания','С 16:00'][id]
 const content=[home,homework,inbox,settings,school,session,detail,createTask,find,plan][id]
 return `<div class="page" data-scene="${id}" style="--c:${tint};--f:${flare};--rot:${hue}deg"><div class="layout">
 <header><div class="halo"><div class="scope"><i></i><i></i></div><div class="prop">${kinetic?emblem(image):'<img draggable="false" alt="" src="'+media[image]+'">'}</div></div>
 <div class="eyebrow">${d.view?round('back','Назад','back'):''}<span>${caption}</span></div><h1>${title}</h1></header>
 <section class="paperBody"><div class="content">${content(d)}</div></section></div></div>`
}
function paint(d,motion=true){
 let e=d.el,y=e.querySelector('.page')?.scrollTop||0
 const on=e.querySelector(':focus')?.dataset.do
 d.seg=Object.fromEntries(Array.from(e.querySelectorAll('[data-seg]'),s=>[s.dataset.seg,+s.style.getPropertyValue('--sel')]))
 d.total=e.querySelector('[data-total]')?.textContent
 motionFX.settle(e);e.innerHTML=mode(d);notify()
 if(!motion){
  e.querySelector('.page').scrollTop=y
  if(on)e.querySelector('button[data-do="'+on+'"]')?.focus({preventScroll:true})
 }
 if(d.view==='search'&&motion)e.querySelector('input').focus({preventScroll:true})
}
function redraw(d){devices.forEach(x=>paint(x,x===d))}
function rows(parent,dx,dy,delay=0){
 if(motionFX.off)return
 Array.from(parent.querySelectorAll('.period,.line,.letter,.kicker,nav,.primary,form label,.seg,.timer,.nowBlock,.find,.bodyText,.duo')).slice(0,16).forEach((q,i)=>{
   motionFX.fly(q,dx*(1-.18*(i%3)),dy,delay+i*33,700,{min:.51,strength:.054})
 })
}
function stageMotion(d,a,delay=0){
 parent.postMessage({app:"scene",cue:"cancelText"},"*")
 if(motionFX.off)return
 const e=d.el,id=screen(d),get=s=>e.querySelector(s)
 const [x,y]=[[0,38],[42,8],[-44,16],[0,-30],[15,26],[0,45],[55,0],[0,32],[-28,-5],[22,22]][id]
 const filter=/^(range|filter|archive|next|prev|today|pause)/.test(a)
 if(!filter){
  const dir=a==='back'?-1:1
  parent.postMessage({app:'scene',cue:'text',delay:delay+33},'*')
  motionFX.text(get('h1'),lanes[id][5],delay+33)
  motionFX.fly(get('.eyebrow'),x*dir*.6,y*.43,delay,650)
  motionFX.fly(get('.prop'),dir*(x||21)*2.1,y*2.35-32,delay+20,1130,{strength:.181})
  motionFX.fly(get('.paperBody'),x*.68*dir,y*.75,delay,782,{strength:.024,min:.76})
  motionFX.play(get('.scope'),[{rotate:'-64deg',scale:'.56',opacity:0},{rotate:'0deg',scale:'1',opacity:1}],{duration:1200,easing:motionFX.spring,delay},'halo')
  rows(e,x*dir,y,delay+50)
 }else if(a==='pause'){
   motionFX.rebound(get('.timer'),0,1,.14)
   motionFX.fly(get('.primary'),0,9,0,490)
 }else if(id===4){
   motionFX.fly(get('.timeline'),a==='prev'?-45:45,0)
   motionFX.text(get('.eyebrow span'),4)
   motionFX.fly(get('nav button:nth-child(2)'),a==='prev'?-24:24,0)
 }else{
   for(let s of e.querySelectorAll('[data-seg]')){
    const delta=(d.seg[s.dataset.seg]??0)-Number(s.style.getPropertyValue('--sel'))
    if(delta)motionFX.fly(s.firstChild,delta*s.firstChild.offsetWidth,0,0,556,{min:1,strength:.122})
   }
   if(get('[data-total]')&&d.total!==undefined){
    const t=get('[data-total]'),v=t.textContent;t.textContent=d.total;motionFX.digits(t,v)
   }
   if(id===2)for(const [i,row] of e.querySelectorAll('.letter').entries())motionFX.fly(row,0,25,i*49)
   else rows(get('.results')||e,15,12,0)
 }
}
document.addEventListener('pointermove',ev=>{
 const art=document.querySelector('.halo')
 if(!art||motionFX.off||ev.pointerType!=='mouse')return
 art.style.setProperty('--tilt',((ev.clientX/innerWidth-.5)*17)+'deg')
 art.style.setProperty('--lift',((.5-ev.clientY/innerHeight)*15)+'deg')
},{passive:true})


// Native scrolling retains control of touch input. Bound the depth cue to six pixels.
let scrollFrame=0,scrollEnergy=0,scrollSpeed=0,lastScroll=0,scrollTime=0
function onScroll(event){
 const view=event.target
 if(!view.classList?.contains('page')||motionFX.off)return
 const now=performance.now(),dt=Math.max(9,now-scrollTime)
 const dy=view.scrollTop-lastScroll
 scrollTime=now;lastScroll=view.scrollTop
 if(dt>170||Math.abs(dy)>130)return
 if(Math.abs(dy)>35&&Math.abs(scrollSpeed)<70)parent.postMessage({app:'scene',cue:'scroll'},'*');scrollSpeed=Math.max(-172,Math.min(172,scrollSpeed*.57+dy/dt*42))
 if(scrollFrame)return
 const header=view.querySelector('.prop'),sub=view.querySelector('.eyebrow')
 let last=now
 function cycle(t){
  scrollFrame=0
  if(!view.isConnected||motionFX.off){
   scrollSpeed=scrollEnergy=0
   header.style.translate=header.style.scale=sub.style.translate=''
   return
  }
  const elapsed=Math.max(1,Math.min(t-last,45)),n=Math.ceil(elapsed/7),step=elapsed*.001/n
  last=t
  for(let i=0;i<n;i++){
   scrollSpeed-=step*(271*scrollEnergy+23*scrollSpeed)
   scrollEnergy+=step*scrollSpeed
  }
  const v=6*Math.tanh(scrollEnergy/6)
  header.style.translate='0 '+v+'px'
  header.style.scale=(1-v*.005)+' '+(1+v*.006)
  sub.style.translate='0 '+v*.42+'px'
  if(Math.abs(scrollSpeed)+Math.abs(scrollEnergy)>.07)scrollFrame=requestAnimationFrame(cycle)
  else {header.style.translate=header.style.scale=sub.style.translate='';scrollSpeed=scrollEnergy=0}
 }
 scrollFrame=requestAnimationFrame(cycle)
}
document.addEventListener('scroll',onScroll,{passive:true,capture:true})


function handle(d,a,delay=0,fromHub=false){
 if(!fromHub&&a!=='home'&&a!=='skin'){
  const cue=a==='pause'&&!focus?.end?'start':a==='finish'&&tasks[d.index]?.done?'undo':a==='quiet'?document.body.classList.contains('quiet')?'quietOff':'quietOn':a
  parent.postMessage({app:'scene',cue},'*')
 }
let n=parseInt(a.replace(/\D/g,'')),prev=d.view
if(a==='home'){parent.postMessage({app:'scene',close:true},'*');return}
if(a.startsWith('tab')){d.tab=n;if(n===1)d.range=2;d.view='';d.query='';d.filter=0;d.day=0}
else if(a.startsWith('theme')){theme.selectedIndex=n;theme.onchange();return}
else if(a.startsWith('range'))d.range=n
else if(a.startsWith('filter'))d.filter=n
else if(a.startsWith('archive'))materials[n].done=!materials[n].done
else if(a.startsWith('task')){d.index=n;d.view='detail'}
else if(a=='focus'){focus??={task:prev=='detail'?tasks[d.index]:tasks.find(t=>!t.done),left:300,end:null};d.view=a}
else if(a=='finish'){tasks[d.index].done=!tasks[d.index].done;d.view=''}
else if(a=='stop'){focus=null;devices.forEach(x=>{if(x.view=='focus')x.view=''})}
else if(a=='pause'){if(!left()){focus.left=300;focus.end=null}focus.left=left();focus.end=focus.end?null:Date.now()+focus.left*1000}
else if(a=='next')d.day++
else if(a=='prev')d.day--
else if(a=='today')d.day=0
else if(a=='skin'){parent.postMessage({app:'scene',choose:true},'*');return}
else if(a=='quiet'){const quiet=document.body.classList.toggle('quiet');parent.postMessage({app:'scene',quiet},'*')}
else d.view=a=='back'?'':a
parent.postMessage({app:'scene',moved:true},'*')
redraw(prev!==d.view||a.startsWith('tab')?d:null)
if(a!=='quiet')stageMotion(d,a,delay)
else motionFX.rebound(d.el.querySelector('.switch'),1,0,.2)}
theme.onchange=()=>{document.body.dataset.theme=theme.value;if(parent!==window)parent.postMessage({app:'prism',tone:theme.value},'*');redraw()}
devices.forEach(d=>{
let el=d.el=document.createElement('article');el.className='device';$('main').append(el)
let drag=null,suppress=0
el.addEventListener('pointerdown', e=>{
 if(e.clientX>26||e.button!==0||e.target.closest('button,input,textarea,select,a'))return
 drag={x:e.clientX,y:e.clientY,id:e.pointerId,page:el.querySelector('.page')}
},{passive:true})
el.addEventListener('pointermove', e=>{
 if(!drag||drag.id!==e.pointerId||motionFX.off)return
 const dx=e.clientX-drag.x,dy=e.clientY-drag.y
 if(Math.abs(dy)>Math.max(14,dx)&&!drag.horizontal){drag=null;return}
 if(dx>9)drag.horizontal=true
 if(!drag.horizontal)return
 drag.page.style.translate=Math.max(0,dx*.66)+'px 0'
 drag.page.style.scale=(1+Math.min(.025,dx*.0001))+' '+(1-Math.min(.062,dx*.00025));drag.page.style.opacity=String(Math.max(.45,1-dx/innerWidth*.7))
},{passive:true})
const finishDrag=e=>{
 if(!drag||drag.id!==e.pointerId)return
 const {x,y,page}=drag;drag=null
 const dx=e.clientX-x
 const back=e.type==='pointerup'&&dx>Math.min(innerWidth*.25,104)&&Math.abs(e.clientY-y)<dx
 let start={scale:page.style.scale||'1',translate:page.style.translate||'0 0',opacity:page.style.opacity||1}
 page.style.translate=page.style.opacity=page.style.scale=''
 if(back){suppress=Date.now()+240;handle(d,d.view?'back':'home')}
 else if(dx>5)motionFX.play(page,[start,{translate:'0 0',opacity:1,scale:'1'}],{duration:610,easing:motionFX.spring},'edge')
}
for(let event of ['pointerup','pointercancel'])el.addEventListener(event,finishDrag)
el.onclick=e=>{let b=e.target.closest('button[data-do]');if(b&&Date.now()>suppress)handle(d,b.dataset.do)}
el.oninput=e=>{parent.postMessage({app:'scene',cue:'key'},'*');if(e.target.hasAttribute('data-q')){d.query=e.target.value;el.querySelector('.results').innerHTML=taskRows(d);rows(el.querySelector('.results'),9,9)}
if(e.target.hasAttribute('data-find')){el.querySelectorAll('.entry').forEach(x=>x.style.display=x.textContent.toLowerCase().includes(e.target.value.toLowerCase())?'':'none')}}
el.onsubmit=e=>{e.preventDefault();let data=new FormData(e.target);if(!data.get('subject').trim()||!data.get('what').trim())return
parent.postMessage({app:'scene',cue:'save'},'*');tasks.splice(tasks.findIndex(t=>t[3]>1)<0?tasks.length:tasks.findIndex(t=>t[3]>1),0,[data.get('subject'),data.get('what'),Number(data.get('minutes')),1]);d.view='';d.tab=1;d.range=Math.max(1,d.range);d.filter=0;d.query='';redraw(d);stageMotion(d,'finishNew',0)}
paint(d)})
setInterval(()=>{if(document.hidden)return;document.querySelectorAll('[data-clock]').forEach(x=>{motionFX.digits(x,fmt(bell()));x.closest('.nowBlock')?.querySelectorAll('.ticks i').forEach((q,j)=>q.classList.toggle('past',j<=48*(1-bell()/2700)))});if(focus?.end&&!left()){parent.postMessage({app:'scene',cue:'alarm'},'*');focus.left=0;focus.end=null;redraw()}document.querySelectorAll('[data-focus]').forEach(x=>{motionFX.digits(x,fmt(left()));x.nextElementSibling.querySelectorAll('i').forEach((el,j)=>el.classList.toggle('past',j<=48*(1-left()/300)))})},1000)
addEventListener('message',e=>{
 if(e.source!==parent||e.data?.app!=='scene')return
 if(e.data.settle){motionFX.settle();document.querySelector('.page')?.classList.remove('enter')}
 if(typeof e.data.type==='number')motionFX.heading=e.data.type
 const {mode,a,b,hue,name,quiet,show}=e.data
 if(typeof mode==='number'){kinetic=e.data.kinetic!==false;document.body.classList.toggle('noir',mode===20)
  const st=document.body.style;skin=name
  st.setProperty('--tone',a);st.setProperty('--accent','color-mix(in srgb,'+b+' 50%,white)');st.setProperty('--hue',hue+'deg')
  document.body.classList.toggle('quiet',!!quiet);redraw()
 }
 if(['tab0','tab1','tab2','tab3','tab4','focus','search'].includes(show)){
  let d=devices[0];if(show==='focus'){d.tab=0;d.view=''}handle(d,show,Math.max(0,Math.min(800,Number(e.data.delay)||0)),true)
 }
})
addEventListener('keydown',e=>{if(e.key==='Escape')parent.postMessage({app:'scene',close:true},'*')})
