// Ryzen — navegador de PC para sites comuns (fora do xbox.com), como o FivePlay.
// Injetado no início da página. O User-Agent já é o Edge do Windows (config.dart); aqui o WebView também
// deixa de parecer um celular nas APIs que os sites consultam (userAgentData, platform, toque, ponteiro).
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
  def(Navigator.prototype, 'maxTouchPoints', 0);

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

  // ---- 2) Sem tela de toque: o site entrega mouse e teclado, não a interface de celular ----
  try { delete window.TouchEvent; } catch (e) {}
  try { delete window.Touch; } catch (e) {}
  try { delete window.orientation; } catch (e) {}
  try { delete window.ontouchstart; delete window.ontouchend; delete window.ontouchmove; delete window.ontouchcancel; } catch (e) {}
  try { if (!window.chrome) window.chrome = { app: { isInstalled: false }, csi: function () { return {}; }, loadTimes: function () { return {}; } }; } catch (e) {}

  // ---- 3) Mídia: ponteiro preciso e hover, como um PC com mouse ----
  try {
    var mm0 = window.matchMedia.bind(window);
    window.matchMedia = function (q) {
      var m = mm0(q), t = String(q), f = null;
      if (/\(\s*(any-)?pointer\s*:\s*coarse\s*\)/.test(t)) f = false;
      else if (/\(\s*(any-)?pointer\s*:\s*fine\s*\)/.test(t)) f = true;
      else if (/\(\s*(any-)?hover\s*:\s*hover\s*\)/.test(t)) f = true;
      else if (/\(\s*(any-)?hover\s*:\s*none\s*\)/.test(t)) f = false;
      if (f === null) return m;
      return new Proxy(m, { get: function (tg, pr) {
        if (pr === 'matches') return f;
        var v = tg[pr]; return typeof v === 'function' ? v.bind(tg) : v;
      } });
    };
  } catch (e) {}

  // ---- 4) Teclado: o WebView não tem Keyboard Lock; alguns sites consultam ----
  try {
    if (!navigator.keyboard) {
      var lm = new Map(), li;
      for (li = 0; li < 26; li++) lm.set('Key' + String.fromCharCode(65 + li), String.fromCharCode(97 + li));
      for (li = 0; li < 10; li++) lm.set('Digit' + li, '' + li);
      var kb = { lock: function () { return Promise.resolve(); }, unlock: function () {}, getLayoutMap: function () { return Promise.resolve(lm); } };
      def(Navigator.prototype, 'keyboard', kb);
    }
  } catch (e) {}
})();
