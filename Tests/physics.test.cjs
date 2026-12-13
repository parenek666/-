const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs'),path=require('node:path')
const hub=fs.readFileSync(path.join(__dirname,'../Synapse/Resources/Hub.html'),'utf8').split('<script>')[1].split('</script>')[0]
function piece(a,b){ const i=hub.indexOf(a), j=hub.indexOf(b,i+1); assert.ok(i!==-1&&j>i,a);return hub.slice(i,j)}
const engine=new Function('const tau=Math.PI*2;'+piece('const clamp=','const post=')+piece('class MotionEngine','const motionFX=')+
 'const motionFX=Object.create(MotionEngine.prototype);'+piece('function sandProgress(','let endWind=')+piece('function trailPoint(','function gate(')+
 piece('const papers=','const paperTextures=')+piece('const flights=','const bagFlight=')+piece('const readLook=','let look=')+
 ';return {motionFX,trailPoint,grains,sandFront,sandProgress,papers,paperInk,flights,readLook}')()
const {motionFX,trailPoint,grains,sandFront,sandProgress,papers,paperInk,flights,readLook}=engine
test('sand has a monotonic, continuous leading edge at every height and frame rate',()=>{
 for(const fps of [30,60,90,120,144])for(const y of [0,.16,.38,.5,.75,1])for(const from of [0,.45,1])for(const aspect of [.44,1,1.45]){
  let last=-1
  for(let i=0;i<=fps;i++){
   const k=sandProgress(i/fps),x=sandFront(y,k,from,aspect)
   assert.ok(x>=last && (i===0||x-last<2.8/fps))
   if(i===0)assert.ok(x<0)
   if(i===fps)assert.ok(x>1)
   last=x
  }
 }
})
test('speed has one continuous plateau, fine grains are seeded and subpixel',()=>{
 const steps=Array.from({length:61},(_,i)=>sandProgress(.2+i*.01))
 const dv=steps.slice(1).map((q,i)=>q-steps[i])
 assert.ok(Math.max(...dv)-Math.min(...dv)<1e-10)
 assert.deepEqual(grains(123),grains(123))
 assert.ok(grains(1850).every(p=>p.y>=0&&p.y<1&&p.r<.88))
})
test('spring and directional deformation recover exactly and never invert a shape',()=>{
 assert.equal(motionFX.springAt(0),0);assert.equal(motionFX.springAt(1),1)
 for(let step=0;step<=120;step++){
  const t=step/120
  for(const [x,y] of [[1,0],[0,1],[.3,-1],[0,0]]){
   const str=motionFX.strain(x,y,.23*motionFX.impulse(t))
   const [a,b,c,d]=str.slice(7,-1).split(',').map(Number)
   assert.ok(Math.abs((a*d-b*c)-1)<.06)
   if(step===0||step===120)assert.deepEqual([a,b,c,d],[1,0,0,1])
  }
 }
})
test('ten independent flights start and settle on the destination at 30 to 120 Hz',()=>{
 assert.equal(flights.length,11)
 for(const [w,h] of [[320,568],[393,852],[1024,768],[1600,900]])for(const back of [false,true])for(const hz of [30,60,120]){
   const a={x:18,y:130},b={x:w*.65,y:h*.59},paths=new Set()
   for(let id=0;id<11;id++){
     const seq=Array.from({length:hz+1},(_,i)=>trailPoint(id,2,i/hz,a,b,w,h,back))
     assert.ok(seq.every(q=>Number.isFinite(q.x+q.y+q.r)))
     assert.equal(seq[0].x,a.x)
     assert.equal(seq[0].y,a.y)
     assert.ok(Math.hypot(seq.at(-1).x-b.x,seq.at(-1).y-b.y)<.00001)
     paths.add(seq.map(q=>Math.round(q.x)+','+Math.round(q.y)).join('/'))
   }
   assert.equal(paths.size,11)
 }
})
test('new backgrounds have ten distinct local motifs and four colours each',()=>{
 assert.equal(papers.length,10)
 assert.equal(new Set(papers.map((p,i)=>paperInk(i))).size,10)
 for(const p of papers)assert.ok(new Set(p.slice(1,5)).size===4&&p.slice(1,5).every(c=>/^[0-9a-f]{6}$/.test(c)))
})
test('legacy choices still work and invalid theme transitions revert to shuffle',()=>{
 assert.equal(readLook('{}').flight,-1)
 assert.equal(readLook('{"flight":11}').flight,-1)
 assert.equal(readLook('{"flight":9}').flight,9)
 assert.equal(readLook('{"flight":4.5,"form":29}').form,29)
})

