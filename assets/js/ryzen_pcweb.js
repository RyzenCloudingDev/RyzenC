// Ryzen — navegador de PC para sites comuns (fora do xbox.com), como o FivePlay.
// O User-Agent já é o Edge do Windows (config.dart); aqui o WebView também se apresenta como PC nas
// APIs que os sites consultam (userAgentData, platform). O toque NÃO é escondido: o FivePlay tem controles
// de toque próprios e o celular continua usando a tela.
// Também guarda um diagnóstico (erros, requisições que falharam, recursos do WebView) para copiar pelo menu.
(function () {
  'use strict';
  if (window.__ryzenPcWeb) return;
  window.__ryzenPcWeb = true;

  function def(obj, name, val) {
    try { Object.defineProperty(obj, name, { get: function () { return val; }, configurable: true }); } catch (e) {}
  }

  // ---- 1) Identidade: Edge no Windows ----
  def(Navigator.prototype, 'platform', 'Win32');
  def(Navigator.prototype, 'vendor', 'Google Inc.');
  try {
    var d0 = navigator.userAgentData;
    if (d0) {
      var m0 = /Chrome\/(\d+)/.exec(navigator.userAgent), v0 = m0 ? m0[1] : '138';
      var brands = [{ brand: 'Chromium', version: v0 }, { brand: 'Microsoft Edge', version: v0 }, { brand: 'Not_A Brand', version: '24' }];
      var full = brands.map(function (b) { return { brand: b.brand, version: b.version + '.0.0.0' }; });
      var proto = Object.getPrototypeOf(d0);
      def(proto, 'brands', brands);
      def(proto, 'mobile', false);
      def(proto, 'platform', 'Windows');
      var gh = proto.getHighEntropyValues;
      if (gh) proto.getHighEntropyValues = function (h) {
        return gh.call(this, h).then(function (r) {
          r.brands = brands; r.fullVersionList = full; r.mobile = false;
          r.platform = 'Windows'; r.platformVersion = '15.0.0'; r.architecture = 'x86'; r.bitness = '64'; r.model = ''; r.wow64 = false;
          return r;
        });
      };
    }
  } catch (e) {}
  try { if (!window.chrome) window.chrome = { app: { isInstalled: false }, csi: function () { return {}; }, loadTimes: function () { return {}; } }; } catch (e) {}

  // ---- 2) Teclado: o WebView não tem Keyboard Lock; alguns sites consultam ----
  try {
    if (!navigator.keyboard) {
      var lm = new Map(), li;
      for (li = 0; li < 26; li++) lm.set('Key' + String.fromCharCode(65 + li), String.fromCharCode(97 + li));
      for (li = 0; li < 10; li++) lm.set('Digit' + li, '' + li);
      var kb = { lock: function () { return Promise.resolve(); }, unlock: function () {}, getLayoutMap: function () { return Promise.resolve(lm); } };
      def(Navigator.prototype, 'keyboard', kb);
    }
  } catch (e) {}

  // ---- 3) Diagnóstico (copiado pelo menu do app) ----
  var log = [], t0 = Date.now(), reqs = 0, bad = 0;
  function add(k, v) {
    if (log.length > 150) return;
    var s;
    try { s = typeof v === 'string' ? v : JSON.stringify(v); } catch (e) { s = String(v); }
    log.push(((Date.now() - t0) / 1000).toFixed(1) + 's ' + k + ': ' + String(s).slice(0, 300));
  }
  try {
    var ce = console.error.bind(console), cw = console.warn.bind(console);
    console.error = function () { try { add('console.error', Array.prototype.slice.call(arguments).map(String).join(' ')); } catch (e) {} ce.apply(null, arguments); };
    console.warn = function () { try { add('console.warn', Array.prototype.slice.call(arguments).map(String).join(' ')); } catch (e) {} cw.apply(null, arguments); };
  } catch (e) {}
  window.addEventListener('error', function (e) { add('erro', (e.message || '') + ' @' + (e.filename || '') + ':' + (e.lineno || '')); }, true);
  window.addEventListener('unhandledrejection', function (e) {
    var r = e.reason; add('promessa rejeitada', (r && (r.stack || r.message)) || String(r));
  });
  try {
    var f0 = window.fetch;
    if (f0) window.fetch = function (inp) {
      var u = ''; try { u = typeof inp === 'string' ? inp : (inp && inp.url) || String(inp); } catch (e) {}
      reqs++;
      return f0.apply(this, arguments).then(function (r) {
        if (!r.ok) { bad++; add('fetch ' + r.status, u); }
        return r;
      }, function (err) { bad++; add('fetch falhou', u + ' — ' + err); throw err; });
    };
  } catch (e) {}
  try {
    var xo = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (m, u) {
      var self = this; reqs++;
      try {
        this.addEventListener('error', function () { bad++; add('xhr falhou', u); });
        this.addEventListener('loadend', function () { if (self.status >= 400) { bad++; add('xhr ' + self.status, u); } });
      } catch (e) {}
      return xo.apply(this, arguments);
    };
  } catch (e) {}
  try {
    if (navigator.serviceWorker) navigator.serviceWorker.getRegistrations().then(function (r) { add('service workers', r.length); });
  } catch (e) {}

  window.__ryzenDiag = function () {
    var o = {
      url: location.href,
      ua: navigator.userAgent,
      platform: navigator.platform,
      uaDataMobile: navigator.userAgentData ? navigator.userAgentData.mobile : null,
      crossOriginIsolated: window.crossOriginIsolated,
      sharedArrayBuffer: typeof SharedArrayBuffer !== 'undefined',
      webAssembly: typeof WebAssembly !== 'undefined',
      webgpu: !!navigator.gpu,
      webgl2: (function () { try { return !!document.createElement('canvas').getContext('webgl2'); } catch (e) { return false; } })(),
      serviceWorker: !!navigator.serviceWorker,
      opfs: !!(navigator.storage && navigator.storage.getDirectory),
      indexedDB: !!window.indexedDB,
      cacheStorage: !!window.caches,
      deviceMemoryGB: navigator.deviceMemory || null,
      cores: navigator.hardwareConcurrency,
      touchPoints: navigator.maxTouchPoints,
      screen: screen.width + 'x' + screen.height + ' @' + window.devicePixelRatio + ' janela ' + innerWidth + 'x' + innerHeight,
      requisicoes: reqs, falhas: bad,
      segundos: Math.round((Date.now() - t0) / 1000)
    };
    var txt = JSON.stringify(o, null, 1) + '\n--- eventos ---\n' + log.join('\n');
    return txt;
  };
})();
