// Confirm a diary request only after the school portal has accepted it.
// No forms, login responses, request bodies or identity-provider pages are read.
(function () {
  'use strict';
  const origin = 'https://sgo.cit73.ru';
  if (location.origin !== origin || window.__synapseBridge) return;
  window.__synapseBridge = true;
  function diary(url) {
    if (!url) return false;
    try {
      const u = new URL(url, location.href);
      return u.origin === origin && /^\/webapi\/student\/diary(?:\/init)?\/?$/i.test(u.pathname);
    } catch { return false; }
  }
  function accepted(url, status, value) {
    if (!diary(url) || !(status >= 200 && status < 300)) return;
    if (typeof value !== 'string' || value.length < 4 || value.length >= 4096 ||
        /[\s\x00-\x1f\x7f]|^(?:null|undefined|false)$/i.test(value)) return;
    window.webkit?.messageHandlers?.synapseToken?.postMessage({ at: value });
  }
  const fetch = window.fetch;
  window.fetch = function (input, init) {
    const response = fetch.apply(this, arguments);
    if (!diary(input?.url ?? input)) return response;
    try {
      const at = new Headers(init?.headers ?? input?.headers).get('at');
      response.then(r => accepted(r.url, r.status, at)).catch(() => {});
    } catch {}
    return response;
  };
  const open = XMLHttpRequest.prototype.open;
  const header = XMLHttpRequest.prototype.setRequestHeader;
  const contexts = new WeakMap();
  XMLHttpRequest.prototype.open = function (method, url) {
    contexts.delete(this);
    const result = open.apply(this, arguments);
    if (diary(url)) {
      const ctx = {};
      contexts.set(this, ctx);
      this.addEventListener('loadend', () => {
        if (ctx !== contexts.get(this)) return;
        contexts.delete(this);
        accepted(this.responseURL, this.status, ctx.at);
      }, { once: true });
    }
    return result;
  };
  XMLHttpRequest.prototype.setRequestHeader = function (name, value) {
    const result = header.apply(this, arguments);
    const ctx = contexts.get(this);
    if (ctx && String(name).toLowerCase() === 'at') ctx.at = value;
    return result;
  };
})();
