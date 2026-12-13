// Runtime integration with a deterministic clock and a minimal render target.
// Does not attempt to validate CSS layout, raster quality, WebKit or display FPS.
const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs'),path=require('node:path')
const source=fs.readFileSync(path.join(__dirname,'../Synapse/Resources/Hub.html'),'utf8').split('<script>')[1].split('</script>')[0]
function mount(w=393,h=852,quiet=false,hash='',native=false){
 const lookup=new Map(),storage=new Map(),events=[],frames=new Map(),pictures=[],alarms=new Map()
 let i=0,now=0
 const noop=()=>{}
 const ctx=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createRadialGradient:()=>({addColorStop:noop})},{get:(obj,p)=>obj[p]??noop})
 class Element {
  constructor(name='div'){
    this.tagName=name;this.style={setProperty(k,v){this[k]=v}}
    this.keys=new Set();this.clientWidth=name==='#space'?w:164;this.clientHeight=name==='#space'?h:80
    this.offsetWidth=165;this.offsetHeight=90;this.dataset={};this.textContent='';this.children=[];this.attrs={}
    this.classList={toggle:(k,on)=>on?this.keys.add(k):this.keys.delete(k),contains:k=>this.keys.has(k),add:(...args)=>args.forEach(k=>this.keys.add(k)),remove:(...args)=>args.forEach(k=>this.keys.delete(k))}
    this.contentWindow={postMessage:o=>events.push(o)}
  }
  get childElementCount(){return this.children.length}
  getContext(t){return t==='2d'?ctx:null}
  remove(){if(this.parent)this.parent.children=this.parent.children.filter(x=>x!==this)}
  append(...args){for(const x of args){this.children.push(x);x.parent=this}}
  replaceChildren(...args){this.children=[];this.append(...args)}
  prepend(x){this.children.unshift(x)}
  replaceWith(x){if(this.parent){this.parent.children[this.parent.children.indexOf(this)]=x;x.parent=this.parent}}
  matches(){return false}
  querySelector(q){return /img|span|^i$/.test(q)?new Element(q):null}
  querySelectorAll(){return []}
  setAttribute(k,v){this.attrs[k]=v}
  getAttribute(k){return this.attrs[k]??null}
  removeAttribute(k){delete this.attrs[k]}
  addEventListener(){}
  focus(){}
  showModal(){this.open=true}
  close(){this.open=false}
  contains(){return true}
  getBoundingClientRect(){return {x:12,y:366,width:80,height:80}}
  getAnimations(){return []}
  toDataURL(){return 'data:image/png;base64,AAAA'}
  animate(frames,options){
    assert.ok(Array.isArray(frames));const text=JSON.stringify(frames)
    if(/NaN|Infinity|undefined/.test(text))throw new Error('Invalid frames '+text.slice(0,170))
    pictures.push(frames.length)
    return {effect:{target:this},finished:Promise.resolve(),cancel:noop,finish:noop}
  }
 }
 const query=n=>{if(!lookup.has(n))lookup.set(n,new Element(n));return lookup.get(n)}
 const document={body:query('body'),documentElement:query('html'),hidden:false,querySelector:query,
 querySelectorAll:()=>[],addEventListener:noop,createElement:n=>new Element(n),createElementNS:(ns,n)=>new Element(n),
 createDocumentFragment:()=>new Element('fragment'),createTextNode:()=>new Element('text')}
 const env={document,window:{webkit:native?{messageHandlers:{synapse:{postMessage:v=>events.push(v)}}}:null,location:{hash},addEventListener:noop},performance:{now:()=>now},getComputedStyle:()=>({top:'34px',bottom:'38px',transform:'none',scale:'none'}),
 addEventListener:noop,setInterval:noop,devicePixelRatio:1,matchMedia:()=>({addEventListener:noop,matches:quiet}),
 localStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,String(v))},setTimeout:f=>{alarms.set(++i,f);return i},clearTimeout:id=>alarms.delete(id),
 requestAnimationFrame:f=>{frames.set(++i,f);return i},cancelAnimationFrame:id=>frames.delete(id)}
 const module=new Function(...Object.keys(env),source+'\n;return {rack,AudioManager,diarySound,advanceApple,get angle(){return appleTime},scene,cover,formId,emblem,mixCue,soundScore,welcome,showPage,choose,shut,groupFlight,newWall,openItem,closeScreen,skipOpening,look,drawTiles,tiles,updateSurface,stirPaper,get mode(){return mode},get opened(){return opened},get changing(){return changing},get sky(){return selectedSky}}')(...Object.values(env))
 const step=ms=>{now+=ms;let cbs=Array.from(frames.values());frames.clear();for(const f of cbs)f(now)}
 const turn=()=>new Promise(resolve=>setImmediate(resolve))
 return {module,env,alarms,storage,step,events,pictures,lookup,turn}
}
test('scene initializes at phone and desktop sizes and builds all new theme previews',()=>{
 for(const size of [[320,568],[393,852],[844,390],[1440,900]]){
  const {module:m,step,lookup}=mount(...size)
  m.welcome(false,false);step(17)
  assert.equal(lookup.get('#flightStyle').children.length,12)
  assert.equal(lookup.get('#wallList').children.filter(e=>e.tagName==='button').length,37)
  assert.ok(m.tiles.every(el=>!(/NaN|undefined/.test(el.style.transform))))
 }
})
test('new walls are selectable and each flight can finish without stranding the drawer',async()=>{
 const {module:m,storage,step,turn}=mount()
 m.welcome(false,false)
 for(let i=0;i<11;i++){
   m.look.flight=0;m.newWall(20+i);m.stirPaper(2);step(40)
   assert.equal(storage.get('syn.wall'),String(i+20))
   if(i<10)assert.ok(m.sky.fluid);else assert.equal(m.cover(),30)
   m.choose();m.showPage(4)
   m.look.flight=i
   await m.shut(()=>m.groupFlight(i+1))
   await turn();step(17)
   assert.equal(m.changing,false);assert.equal(m.mode,i+1)
 }
})
test('all 14 transitions complete and sand can be interrupted before its first draw',async()=>{
 const {module:m,step,turn,lookup}=mount()
 m.welcome(false,false)
 for(let i=0;i<14;i++){
   m.look.opening=i
   const done=m.openItem(i%6)
   if(i===1){for(let j=0;j<20;j++)step(78)}
   await done;assert.ok(m.opened)
   await m.closeScreen();assert.ok(!m.opened)
 }
 m.look.opening=1
 const job=m.openItem(1);m.skipOpening();await job;await turn()
 assert.ok(lookup.get('#dust').hidden);assert.equal(lookup.get('#panel').style.clipPath,'')
})
test('reduced motion commits state immediately with no flight jobs',async()=>{
 const {module:m,pictures}=mount(390,812,true)
 m.welcome(false,false);m.newWall(29);m.groupFlight(18)
 assert.equal(m.mode,18);assert.ok(!m.changing)
 assert.equal(pictures.length,0)
})

test('Eclipse keeps its own layout, model and wallpaper when switching themes',()=>{
 const {module:m,step}=mount()
 m.welcome(false,false);m.look.flight=0;m.newWall(22);m.look.form=17;m.scene(20,true)
 assert.equal(m.formId(),30);assert.equal(m.cover(),30)
 for(let i=30;i<36;i++){m.newWall(i);step(56);assert.equal(m.cover(),i)}
 m.scene(2,true);assert.equal(m.cover(),22);assert.equal(m.formId(),17)
 m.scene(20,true);assert.equal(m.cover(),35)
})
test('apple coasts at the same rate at 60 and 120Hz, with hold and reduced motion pauses',()=>{
 function run(hz){
   const {module:m}=mount()
   for(let i=0;i<5*hz;i++)m.advanceApple(1000/hz,false,false)
   const a=m.angle;assert.ok(a>2)
   m.advanceApple(40,true,false);m.advanceApple(40,false,true);assert.equal(m.angle,a)
   m.advanceApple(16,false,false);assert.ok(m.angle>a&&m.angle-a<.0005)
   return a
 }
 assert.ok(Math.abs(run(60)-run(120))<1e-8)
})
test('43 cues are audible, finite and limited, six animated emblems have unique paint ids',()=>{
 const {module:m}=mount()
 assert.equal(Object.keys(m.soundScore).length,43)
 for(const score of Object.values(m.soundScore)){
   const a=m.mixCue(score,44100)
   assert.ok(a.every(x=>Number.isFinite(x)&&Math.abs(x)<.75));assert.ok(a.some(x=>Math.abs(x)>.01))
 }
 const marks=new Set()
 for(let j=0;j<6;j++){
   const html=m.emblem(j)
   assert.doesNotMatch(html,/undefined|NaN/)
   marks.add(html.match(/id="(em\d+)face"/)[1])
 }
 assert.equal(marks.size,6)
})

test('wave can be interrupted at the crest and commits each destination once',async()=>{
 const {module:m,turn}=mount()
 m.welcome(false,false);m.look.flight=10;m.groupFlight(20)
 assert.equal(m.changing,true)
 m.choose();await turn();assert.equal(m.changing,false);assert.equal(m.mode,20)
 await m.shut();m.newWall(35);m.newWall(34);await turn()
 assert.equal(m.cover(),34)
 m.groupFlight(3);await turn();assert.equal(m.mode,3);assert.equal(m.changing,false)
})

test('audio is gesture unlocked, reuses buffers and caps voices, mute cancels scheduled cues',()=>{
 const {module:m,env,lookup,storage,alarms,step}=mount()
 let buffers=0,stops=0,starts=0
 const connect=dest=>dest,disconnect=()=>{}
 env.window.AudioContext=class{
   state='running';currentTime=1
   createGain(){return {connect,disconnect,gain:{setTargetAtTime(){}}}}
   createBuffer(n,len){buffers++;return {duration:len/24000,getChannelData:()=>new Float32Array(len)}}
   createBufferSource(){return {connect,disconnect,playbackRate:{},start(){starts++},stop(){stops++}}}
 }
 const a=m.rack
 assert.equal(a.ac,null);a.arm();a.fire('tap');a.fire('tap')
 assert.equal(starts,1);step(108);a.fire('tap');assert.equal(buffers,1);assert.equal(starts,2)
 for(let k of ['reveal','tab','notice','aiSend','aiReply'])a.fire(k)
 assert.equal(a.voices.size,4)
 m.diarySound('text',245);assert.ok(a.jobs.has('title'))
 const id=a.jobs.get('title')
 lookup.get('#sound').onclick()
 assert.equal(storage.get('syn.sound'),'0');assert.equal(a.voices.size,0)
 assert.ok(!alarms.has(id));assert.equal(stops,starts)
 a.fire('launch');assert.equal(starts,stops)
 lookup.get('#volume').oninput({currentTarget:{value:22}})
 assert.equal(a.volume,.22);assert.equal(storage.get('syn.volume'),'0.22')
})
test('wheel follows angle and the title, toggle and completion sounds are distinct',()=>{
 const {module:m}=mount(),events=[]
 m.rack.fire=(k)=>events.push(k)
 let p={x:22,speed:2}
 for(let i=0;i<60;i++)m.rack.tickWheel(p,Math.PI/60)
 assert.equal(events.length,6)
 for(let a of ['quietOn','quietOff','finish','undo','tab3','task1'])m.diarySound(a)
 assert.deepEqual(events.slice(6),['switchOn','switchOff','check','archive','tab','reveal'])
})
test('sound preview opens the effects page without creating an audio context or marking onboarding complete',()=>{
 const {module:m,storage,lookup}=mount(393,852,false,'#sound')
 assert.equal(lookup.get('#chooser').open,true)
 assert.equal(lookup.get('#effects').hidden,false)
 assert.equal(m.rack.ac,null)
 assert.equal(storage.has('syn.opened'),false)
})


test('iOS dispatches each page in the tap turn, without waiting for a splash',async()=>{
 const {module:m,events,env,lookup}=mount(393,852,false,'',true)
 const show=()=>env.window.configureScene({showHub:true,welcome:false,mode:0,quiet:false})
 show()
 for(let style=0;style<14;style++){
   m.look.opening=style
   const i=style%6
   const start=events.length
   m.openItem(i);m.openItem(i)
   const commands=events.slice(start).filter(e=>e.action==='open')
   assert.equal(commands.length,1)
   assert.equal(commands[0].id,[0,1,2,4,5,3][i])
   assert.equal(commands[0].style,style)
   assert.equal(m.opened,false)
   env.window.configureScene({showHub:false,mode:0})
   show()
 }
 m.choose()
 lookup.get('#themeList').children.find(e=>e.className==='schoolMode').onclick()
 assert.equal(events.at(-1).action,'diary')
 assert.equal(lookup.get('#chooser').open,false)
})
