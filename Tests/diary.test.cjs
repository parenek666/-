// Use the bundled diary script without the inline image bytes.
const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs'),path=require('node:path')
const source=fs.readFileSync(path.join(__dirname,'diary.fixture.js'),'utf8')
const between=(a,b)=>{const i=source.indexOf(a);return source.slice(i,source.indexOf(b,i+1))}
function load(){
 const el={insertAdjacentHTML(){},classList:{contains:()=>false,toggle:()=>false}}
 const document={querySelector(){return el},body:el}
 const fn=between('let emblemSerial=','const media=')+between('const media=','function paint(')+between('function handle(','theme.onchange=')+
 'function redraw(){} function stageMotion(){} return {devices,mode,handle,tasks,materials,left,mins}'
 return new Function('document','parent',fn)(document,{postMessage(){}})
}
test('ten routes render, including back from focus and a day without lessons',()=>{
 const {devices:[d],handle,mode}=load()
 const routes=['tab0','tab1','tab2','tab3','tab4','focus','task0','new','search','plan']
 for(const [i,route] of routes.entries()){
   handle(d,route);const text=mode(d)
   assert.ok(text.includes('data-scene="'+i+'"'))
   assert.match(text,/<h1>.+<\/h1>/)
   assert.ok(text.includes('class="emblem '))
   assert.doesNotMatch(text,/undefined|NaN|Infinity/)
   if(i===4){handle(d,'next');assert.ok(mode(d).includes('Уроков нет'));handle(d,'today')}
   if(i>=5){handle(d,'back');assert.equal(d.view,'')}
 }
})
test('filter state, estimates, completion, undo and archive are retained within a session',()=>{
 const {devices:[d],handle,mode,mins,tasks,materials}=load()
 handle(d,'tab1');assert.equal(mins(d),80)
 handle(d,'range0');assert.equal(mins(d),25)
 handle(d,'range1');assert.equal(mins(d),60)
 handle(d,'task0');handle(d,'finish');assert.ok(tasks[0].done);assert.equal(mins(d),35)
 handle(d,'filter1');assert.ok(mode(d).includes('Алгебра'))
 handle(d,'task0');handle(d,'finish');assert.equal(mins(d),60)
 handle(d,'tab2');handle(d,'archive0');assert.ok(materials[0].done);handle(d,'filter1')
 assert.ok(mode(d).includes('Геометрия'));handle(d,'archive0');assert.ok(!materials[0].done)
})
test('timer remains pausable and returns to five minutes after reset',()=>{
 const {devices:[d],handle,mode,left}=load()
 handle(d,'task2');handle(d,'focus');assert.ok(mode(d).includes('История'))
 handle(d,'pause');assert.ok(mode(d).includes('Пауза'))
 handle(d,'pause');assert.ok(left()>=299);handle(d,'stop');assert.equal(left(),300)
})
test('task text is escaped on list, detail, search, plan and focus screens',()=>{
 const {devices:[d],handle,mode,tasks}=load()
 tasks[0][0]='<img onerror=alert(1)>'
 for(const route of ['tab1','task0','search','plan','focus']){
  handle(d,route)
  assert.ok(mode(d).includes('&lt;img onerror'))
  assert.ok(!mode(d).includes('<img onerror'))
 }
})

