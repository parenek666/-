const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../Synapse/Resources/SGOBridge.js'), 'utf8');
function fixture(host = 'sgo.cit73.ru') {
  const messages = [];
  class XHR { open() {} setRequestHeader() {} }
  const window = { webkit: { messageHandlers: { synapseToken: { postMessage: m => messages.push(m) } } }, fetch: async () => ({ url: 'https://sgo.cit73.ru/other', clone: () => ({ json: async () => ({}) }) }) };
  const context = { window, location: { protocol: 'https:', hostname: host, href: `https://${host}/` }, XMLHttpRequest: XHR, URL, Headers };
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
  const f = fixture('esia.gosuslugi.ru'); await f.window.fetch('https://sgo.cit73.ru/webapi', { headers: { at: 'not-captured' } });
  assert.equal(f.messages.length, 0);
});
test('XHR preserves methods and detects school session', () => {
  const f = fixture(); const x = new f.XHR(); x.open('GET', '/webapi/years/current'); x.setRequestHeader('AT', 'school-at-token');
  assert.equal(f.messages[0].at, 'school-at-token');
});
test('XHR foreign requests do not leak headers', () => {
  const f = fixture(); const x = new f.XHR(); x.open('POST', 'https://other.invalid'); x.setRequestHeader('at', 'foreign-token'); assert.equal(f.messages.length, 0);
});
test('rejects empty or oversized token values', async () => {
  const f = fixture(); await f.window.fetch('/webapi', { headers: { at: '' } }); await f.window.fetch('/webapi', { headers: { at: 'x'.repeat(5000) } }); assert.equal(f.messages.length, 0);
});
test('installs hooks only once', async () => {
  const f = fixture(); vm.runInContext(source, f.context); await f.window.fetch('/webapi', { headers: { at: 'school-token' } }); assert.equal(f.messages.length, 1);
});
