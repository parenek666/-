const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const root = path.join(__dirname,'..','Synapse','Resources')
const page = fs.readFileSync(path.join(root,'Hub.html'),'utf8')
const script = page.split('<script>')[1].split('</script>')[0]
const getSection = (from,to)=>script.slice(script.indexOf(from),script.indexOf(to,script.indexOf(from)+1))
const {defs,wallNames,autoWall}=new Function(getSection('const defs=','const media=')+getSection('const papers=','const inkPaths=')+getSection('const wallNames=','const cover=')+';return {defs,wallNames,autoWall}')()
test('offline scene and native resources match',()=>{
  new Function(script)
  assert.equal(defs.length,21)
  assert.equal(wallNames.length,36)
  assert.equal(autoWall.length,defs.length)
  assert.ok(autoWall.every(i=>wallNames[i]))
  assert.ok(!/<script src=|<iframe|<link rel="stylesheet"/.test(page))
  const swift=fs.readFileSync(path.join(root,'..','Views','HubSurface.swift'),'utf8')
  for(const [index,[name]] of defs.entries()){
    assert.ok(swift.includes('"'+name+'"'))
    if(index===20){assert.equal(autoWall[index],30);assert.ok(page.includes(".sky.s30"));continue}
    assert.ok(fs.existsSync(path.join(root,'Assets.xcassets','Wave'+index+'.imageset','wave.jpg')))
    assert.ok(page.includes('.s'+index+'{background-image:url(data:image/webp;base64,'))
  }
})
test('all sculptures render from three viewpoints',()=>{
  const Sculpture=new Function('devicePixelRatio',getSection('class Sculpture',"'use strict'")+';return Sculpture')(1)
  const model=new Sculpture({clientWidth:190,getContext:()=>({createImageData:n=>({data:new Uint8ClampedArray(n*n*4)}),putImageData(){}})})
  for(const [i,[name,a,b]] of defs.concat(Array(10).fill(['new','#6185ff','#b374ff'])).entries()){
    model.set(i,a,b)
    const {p,f}=model.model
    assert.ok(p.every(Number.isFinite),name)
    assert.ok(f.every(v=>v<p.length/6),name)
    for(const angle of [0,.9,2.1]){
      model.draw(.12+angle,-.09-angle/2,-1.57)
      assert.ok(model.buf.reduce((sum,c)=>sum+Number(c!==0),0)>400,name)
    }
  }
})
test('all six destinations remain reachable',()=>{
  const arrange=new Function('tiles','tau',getSection('function arrange(','const layoutNames=')+';return arrange')(Array(6).fill(null),2*Math.PI)
  for(const [w,h] of [[320,568],[393,760],[430,882],[768,1024],[1440,900],[852,360]]){
    for(let i=0;i<defs.length;i++)for(let j=0;j<20;j++){
      const p=arrange(i,j*Math.PI/10,w,h,w<=670&&w<h,h<550)
      assert.ok(p.size>0&&p.tile>0)
      assert.equal(p.pts.length,6)
      for(const q of p.pts){
        const description=defs[i][0]+' '+w+'x'+h+' '+JSON.stringify(q)
        assert.ok(Object.values(q).every(Number.isFinite),description)
        assert.ok(q.x+p.tile*q.s*.4>0&&q.x-p.tile*q.s*.4<w&&q.y>0&&q.y<h,description)
      }
    }
  }
})
const math='const tau=Math.PI*2;'+getSection('const clamp=','const post=')
const {compose,coast,wrap,readLook,drawFrom,aperture}=new Function(math+getSection('const readLook=','let look=')+getSection('function drawFrom(','const actors=')+getSection('const wrap=','function stepOrbit(')+getSection('function compose(','function stage(')+'const W=390,H=852;'+getSection('function aperture(','async function unfold(')+';return {compose,coast,wrap,readLook,drawFrom,aperture}')()
test('10 arrangements and free layout at 6 screen sizes',()=>{
 for(let i=1;i<=11;i++)for(const [w,h] of [[320,568],[393,760],[430,882],[768,1024],[1440,900],[852,360]])for(let q=0;q<28;q++){
  const plan=compose(i,w,h,w<h&&w<671,h<550,q*.22)
  assert.ok(plan.size>0&&plan.rx>=0&&plan.tile>0)
  assert.equal(plan.pts.length,6)
  for(const [j,p] of plan.pts.entries()){
   assert.ok(p.x>0&&p.x<w&&p.y>0&&p.y<h,'offscreen '+[w,h,i,j])
   assert.ok(Object.values(p).every(Number.isFinite))
   for(let b of plan.pts.slice(j+1)){
    const gap=Math.hypot(b.x-p.x,b.y-p.y)/(plan.tile*(b.s+p.s)/2)
    assert.ok(gap>.76,'overlap '+[w,h,i,j,gap])
   }
  }
 }
})
test('orbit transfers momentum, resists crossing and settles across frame rates',()=>{
 for(let hz of [30,60,90,120]){
   let list=Array.from({length:6},(_,i)=>({a:i*Math.PI/3,v:i===0?8:0,hit:0}))
   for(let t=0;t<hz;t++)coast(list,1/hz,-1,0,.52,.17)
   assert.ok(list[1].a>1.56)
   for(let t=0;t<hz*9;t++)coast(list,1/hz,-1,0,.52,.17)
   for(let j=0;j<6;j++){
    assert.ok(Math.abs(list[j].v-.17)<.005)
    assert.ok(wrap(list[(j+1)%6].a-list[j].a)>.49)
   }
 }
})
test('touch and opening sequences never repeat between cycles',()=>{
 for(let count of [7,14]){
  const bag=[];let last=-1
  for(let turn=0;turn<40;turn++){
   const group=new Set()
   for(let j=0;j<count;j++){
    let id=drawFrom(bag,count,last)
    assert.notEqual(id,last);group.add(id);last=id
   }
   assert.equal(group.size,count)
  }
 }
})
test('masks keep a constant topology and no broken coordinates',()=>{
 for(const id of [4,5,6,10,12,13]){
  const n=aperture(id,0,50,45).split(',').length
  for(let j=0;j<36;j++){
   const poly=aperture(id,j/35,0,852)
   assert.equal(poly.split(',').length,n)
   assert.ok(!/NaN|Infinity/.test(poly))
  }
 }
})
test('preferences accept only known modes, positions and local images',()=>{
 assert.equal(readLook('{').layout,0)
 const r=readLook(JSON.stringify({touch:6,layout:11,opening:13,form:29,coords:Array(8).fill([.56,.36]),pictures:['http://test','data:image/png;base64,ABCD']}))
 assert.equal(r.form,29);assert.equal(r.opening,13);assert.equal(r.layout,11);assert.equal(r.touch,6);assert.equal(r.coords[4][1],.36);assert.equal(r.pictures[0],null);assert.ok(r.pictures[1])
})
test('12 distinct text effects, no per-character delay on long notes',()=>{
 const FX=new Function(getSection('class MotionEngine','const motionFX=')+';return MotionEngine')()
 const fx=Object.create(FX.prototype)
 const styles=Array.from({length:12},(_,i)=>JSON.stringify(fx.textFrames(i,1,7)))
 assert.equal(new Set(styles).size,12)
 assert.ok(styles.every(rule=>!/(NaN|undefined|Infinity)/.test(rule)))
 Object.defineProperty(fx,'off',{value:false})
 const long='Прочитать параграф и ответить письменно на вопросы в конце главы.'
 const item={textContent:long,querySelector:()=>null,replaceChildren:()=>assert.fail('Long text should stay intact')}
 fx.text(item,0)
 assert.equal(item.textContent,long)
 assert.equal(readLook('{}').type,-1)
 assert.equal(readLook('{"type":10}').type,10)
 assert.equal(readLook('{"type":12}').type,-1)
})
test('continuous morph survives a direction change without rewriting cached meshes',()=>{
 const Sculpture=new Function('devicePixelRatio',getSection('class Sculpture',"'use strict'")+';return Sculpture')(1)
 const model=new Sculpture({clientWidth:180,getContext:()=>({createImageData:n=>({data:new Uint8ClampedArray(n*n*4)}),putImageData(){}})})
 const change=id=>model.set(id,'#648bff','#fe80c6',true)
 change(26)
 const initial=model.model.p.slice()
 change(27);model.interpolate(model.morph.start+635)
 const mid=model.model.p.slice()
 assert.ok(mid.some((v,i)=>Math.abs(v-initial[i])>.1))
 assert.ok(mid.every(Number.isFinite))
 change(28)
 assert.deepEqual(model.model.p,mid)
 model.interpolate(model.morph.start+1400)
 assert.equal(model.morph,null)
 assert.deepEqual(model.model.p,model.mesh(28).p)
 assert.deepEqual(model.mesh(26).p,initial)
 change(20);assert.equal(model.morph,null)
})
test('rapid press and release cancels only the replaced animation',async()=>{
 const FX=new Function(getSection('class MotionEngine','const motionFX=')+';return MotionEngine')()
 const fx=Object.create(FX.prototype)
 Object.defineProperty(fx,'off',{value:false})
 fx.byElement=new WeakMap();fx.live=new Set()
 const el={animate(){let cancel;const finished=new Promise((_,cut)=>{cancel=()=>cut(Error('replaced'))});return {effect:{target:el},finished,cancel}}}
 const first=fx.play(el,[],{},'press'),second=fx.play(el,[],{},'pull'),last=fx.play(el,[],{},'press')
 await Promise.resolve()
 assert.equal(fx.live.has(first),false)
 assert.ok(fx.live.has(second)&&fx.live.has(last))
 fx.settle()
 await Promise.resolve()
 assert.equal(fx.live.size,0)
})

