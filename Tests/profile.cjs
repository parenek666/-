// Local CPU renderer benchmark. Does not measure display rate, Metal or DOM compositing.
const fs=require('node:fs'),path=require('node:path')
const script=fs.readFileSync(path.resolve(__dirname,'../Synapse/Resources/Hub.html'),'utf8').split('<script>')[1].split('</script>')[0]
const slice=(a,b)=>script.slice(script.indexOf(a),script.indexOf(b,script.indexOf(a)+1))
const Sculpture=new Function('devicePixelRatio',slice('class Sculpture',"'use strict'")+';return Sculpture')(1)
const coast=new Function('const tau=Math.PI*2;'+slice('const clamp=','const post=')+slice('const wrap=','function stepOrbit(')+';return coast')()
const sculpture=new Sculpture({clientWidth:190,getContext:()=>({createImageData:n=>({data:new Uint8ClampedArray(n*n*4)}),putImageData(){}})})
const models=[]
function time(count,job,loops=1){
 const points=[]
 for(let i=-12;i<count;i++){
  const start=performance.now()
  for(let n=0;n<loops;n++)job(i)
  if(i>=0)points.push((performance.now()-start)/loops)
 }
 points.sort((a,b)=>a-b)
 const pct=q=>Number(points[Math.floor((count-1)*q)].toFixed(5))
 return {samples:count,p50_ms:pct(.50),p95_ms:pct(.95)}
}
for(const [id,title] of [[0,'Трилистник'],[20,'Сатурн'],[23,'Клубок'],[26,'Ирис'],[28,'Ртуть'],[30,'Яблоко']]){
 sculpture.set(id,'#648bff','#fe80c6')
 models.push({id,title,triangles:sculpture.model.f.length/3,...time(46,j=>sculpture.draw(.12+j*.027,-.09+j*.043,-1.57))})
}
const actors=Array.from({length:6},(_,i)=>({a:i*Math.PI/3,v:i===0?8:0,hit:0}))
const collisionStep=time(100,j=>coast(actors,1/120,0,Math.sin(j*.1),.52,.17),100)
console.log(JSON.stringify({os:process.platform,arch:process.arch,engine:process.version,kind:'CPU in-memory raster only, no display, WebGL or iOS',size:sculpture.size,models,collisionStep},null,2))
