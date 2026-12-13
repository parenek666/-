const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../Synapse/Resources/SGOBridge.js'), 'utf8');
function fixture(host = 'sgo.cit73.ru', status = 200, target = '') {
  const messages = [];
  class XHR {
    open(_,url) { this.responseURL = new URL(url,'https://sgo.cit73.ru').href }
    setRequestHeader() {}
    addEventListener(_,fn) { this.callback=fn }
    finish(status) { this.status=status; this.callback?.() }
  }
  const window = { webkit: { messageHandlers: { synapseToken: { postMessage: m => messages.push(m) } } }, fetch: async url => ({status, url: target || new URL(url,'https://sgo.cit73.ru').href}) };
  const context = { window, location: { origin: 'https://'+host, protocol: 'https:', hostname: host, href: `https://${host}/` }, XMLHttpRequest: XHR, URL, Headers };
  vm.createContext(context); vm.runInContext(source, context);
  return { messages, context, window, XHR };
}
test('captures only an at header on school requests', async () => {
  const f = fixture(); await f.window.fetch('/webapi/student/diary', { headers: { at: 'test-school-token' } });
  assert.equal(f.messages.length, 1); assert.equal(f.messages[0].at, 'test-school-token');
});
test('does not capture ESIA credentials or tokens', async () => {
  const f = fixture(); await f.window.fetch('https://esia.gosuslugi.ru/login', { headers: { at: 'secret-esia', Authorization: 'Bearer not-school' }, body: 'password=secret' });
  assert.equal(f.messages.length, 0);
});
test('is inactive on a foreign origin', async () => {
  const f = fixture('esia.gosuslugi.ru'); await f.window.fetch('https://sgo.cit73.ru/webapi/student/diary', { headers: { at: 'not-captured' } });
  assert.equal(f.messages.length, 0);
});
test('XHR preserves methods and detects school session', () => {
  const f = fixture(); const x = new f.XHR(); x.open('GET', '/webapi/student/diary/init'); x.setRequestHeader('AT', 'school-at-token');
  assert.equal(f.messages.length, 0); x.finish(200);
  assert.equal(f.messages[0].at, 'school-at-token');
});
test('XHR foreign requests do not leak headers', () => {
  const f = fixture(); const x = new f.XHR(); x.open('POST', 'https://other.invalid'); x.setRequestHeader('at', 'foreign-token'); assert.equal(f.messages.length, 0);
});
test('rejects empty or oversized token values', async () => {
  const f = fixture(); await f.window.fetch('/webapi/student/diary', { headers: { at: '' } }); await f.window.fetch('/webapi/student/diary', { headers: { at: 'x'.repeat(5000) } }); assert.equal(f.messages.length, 0);
});
test('installs hooks only once', async () => {
  const f = fixture(); vm.runInContext(source, f.context); await f.window.fetch('/webapi/student/diary', { headers: { at: 'school-token' } }); assert.equal(f.messages.length, 1);
});

test('ignore login, pre-auth, error and redirected responses', async () => {
  for (const [status,path,target] of [[200,'login'],[200,'years/current'],[401,'student/diary/init'],
      [403,'student/diary'],[200,'student/diary','https://esia.gosuslugi.ru/login']]) {
    const f=fixture(undefined,status,target)
    await f.window.fetch('/webapi/'+path,{headers:{at:'example'}})
    assert.equal(f.messages.length,0)
  }
})
test('XHR failure leaves the same browser available for another attempt',()=>{
  const f=fixture(), x=new f.XHR()
  for (const status of [0,401,403,200]){
    x.open('GET','/webapi/student/diary/init'); x.setRequestHeader('at','example'); x.finish(status)
    assert.equal(f.messages.length,status===200?1:0)
  }
})
