// Runs only at sgo.cit73.ru in the user's authenticated WKWebView.
// It observes the portal's own requests. No credentials or page contents leave this script.
(function () {
  'use strict';
  if (location.protocol !== 'https:' || location.hostname !== 'sgo.cit73.ru' || window.__synapseBridge) return;
  window.__synapseBridge = true;
  const notify = value => {
    if (typeof value === 'string' && value.length > 3 && value.length < 4096) {
      window.webkit?.messageHandlers?.synapseToken?.postMessage({ at: value });
    }
  };
  const isSchool = url => {
    try { return new URL(url, location.href).origin === 'https://sgo.cit73.ru'; } catch (_) { return false; }
  };
  const originalFetch = window.fetch;
  window.fetch = function (input, init) {
    const url = typeof input === 'string' ? input : input?.url;
    if (isSchool(url)) {
      try {
        const headers = new Headers(init?.headers || input?.headers || {});
        notify(headers.get('at'));
      } catch (_) {}
    }
    return originalFetch.apply(this, arguments).then(response => {
      if (isSchool(response.url) && /\/webapi\/(login|auth\/)/.test(response.url)) {
        response.clone().json().then(data => notify(data?.at)).catch(() => {});
      }
      return response;
    });
  };
  const originalOpen = XMLHttpRequest.prototype.open;
  const originalHeader = XMLHttpRequest.prototype.setRequestHeader;
  XMLHttpRequest.prototype.open = function (method, url) {
    this.__synapseSchool = isSchool(url);
    return originalOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.setRequestHeader = function (name, value) {
    if (this.__synapseSchool && String(name).toLowerCase() === 'at') notify(value);
    return originalHeader.apply(this, arguments);
  };
})();
