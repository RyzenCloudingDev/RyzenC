// RyzenGx / Ryzen — recursos do stream para o WebView do Android.
// Injetado no início de cada página (só roda em *.xbox.com). Portado do app de PC (preload.js):
//   • FSR 1.0 (EASU + RCAS) e nitidez em WebGL2 por cima do vídeo
//   • HUD de estatísticas do stream
//   • Esticar tela
//   • Esconde o botão de menu do RyzenGx (canto superior esquerdo) e os cards de aviso (parte de baixo)
//   • Botão Home do controle não abre o menu do RyzenGx; Home ou Select+Start abrem o menu do RyzenGx
// FSR 1.0: Copyright (c) 2021 Advanced Micro Devices, Inc. (MIT).
(function () {
  'use strict';
  if (!/(^|\.)xbox\.com$/.test(location.hostname)) return;
  if (window.__ryzenLoaded) return;
  window.__ryzenLoaded = true;

  var cfg = { fsr: true, sharp: 2, sharpOnly: true, dither: true, stretch: false, hide: true, touch: false, mouse: true, sens: 1, kbpad: false };
  try { var c0 = window.__RYZEN_CFG; if (c0) for (var k0 in c0) cfg[k0] = c0[k0]; } catch (e) {}

  function isGame() { return /\/(launch|stream)\//.test(location.pathname); }
  function native(name, arg) { try { window.flutter_inappwebview.callHandler(name, arg); } catch (e) {} }

  // ---- 1) O site também olha navigator.userAgentData: apresentamos a marca do Edge ----
  try {
    var nav = navigator, d0 = nav.userAgentData;
    if (d0) {
      var m0 = /Chrome\/(\d+)/.exec(nav.userAgent), v0 = m0 ? m0[1] : '138';
      var brands = [{ brand: 'Chromium', version: v0 }, { brand: 'Microsoft Edge', version: v0 }, { brand: 'Not_A Brand', version: '24' }];
      var full = brands.map(function (b) { return { brand: b.brand, version: b.version + '.0.0.0' }; });
      var proto = Object.getPrototypeOf(d0);
      Object.defineProperty(proto, 'brands', { get: function () { return brands; }, configurable: true });
      var pcMode = !cfg.touch;   // site em modo PC: apresentar-se como Windows, não como Android
      if (pcMode) {
        Object.defineProperty(proto, 'mobile', { get: function () { return false; }, configurable: true });
        Object.defineProperty(proto, 'platform', { get: function () { return 'Windows'; }, configurable: true });
      }
      var gh = proto.getHighEntropyValues;
      if (gh) proto.getHighEntropyValues = function (h) {
        return gh.call(this, h).then(function (r) {
          r.brands = brands; r.fullVersionList = full;
          if (pcMode) { r.mobile = false; r.platform = 'Windows'; r.platformVersion = '15.0.0'; r.architecture = 'x86'; r.bitness = '64'; r.model = ''; r.wow64 = false; }
          return r;
        });
      };
    }
  } catch (e) {}

  try {
    if (!cfg.touch) Object.defineProperty(Navigator.prototype, 'platform', { get: function () { return 'Win32'; }, configurable: true });
  } catch (e) {}

  // ---- 1b) Modo PC com mouse: o diagnóstico mostrou que o site NUNCA pede para travar o mouse
  //          (lockCalls=0) — ele se achou num aparelho de toque e entrega o mouse à camada de toque
  //          (MultiTouchSurface). O site decide isso por maxTouchPoints, TouchEvent e (pointer: coarse).
  //          No modo PC com "Mouse" ligado, apresentamos um PC comum, sem tela de toque. ----
  // Modo Controle (cfg.pad): o mesmo PC sem tela de toque, mas SEM ligar mouse e teclado — o site fica
  // como no Edge do Windows com um controle (suporte oficial do xCloud) e o jogo usa a Gamepad API.
  if (!cfg.touch && (cfg.mouse || cfg.pad)) {
    try { Object.defineProperty(Navigator.prototype, 'maxTouchPoints', { get: function () { return 0; }, configurable: true }); } catch (e) {}
    try { delete window.TouchEvent; } catch (e) {}
    try { delete window.orientation; } catch (e) {}
    if (cfg.mouse) {
    // O app de PC libera 'pointerLock' e 'keyboardLock' porque o site do RyzenGx CONSULTA essas permissões
    // (navigator.permissions.query) e, se a consulta falha, acha que mouse/teclado não é suportado.
    // No WebView do Android essa consulta dá erro (nome não suportado): respondemos "concedido".
    try {
      if (navigator.permissions && navigator.permissions.query) {
        var pq0 = navigator.permissions.query.bind(navigator.permissions);
        navigator.permissions.query = function (d) {
          var n = d && d.name;
          try { var DD = window.__ryzenDbg; if (DD) { DD.permQ = DD.permQ || {}; DD.permQ[n] = (DD.permQ[n] || 0) + 1; } } catch (e) {}
          if (n === 'pointer-lock' || n === 'keyboard-lock' || n === 'pointerLock' || n === 'keyboardLock') {
            var st = new EventTarget(); st.name = n; st.state = 'granted'; st.onchange = null;
            return Promise.resolve(st);
          }
          return pq0(d);
        };
      }
    } catch (e) {}
    // Teclado/Chrome: o WebView do Android não tem navigator.keyboard (Keyboard Lock) nem window.chrome;
    // o site pode exigir os dois para ligar "mouse e teclado".
    try {
      if (!navigator.keyboard) {
        var lm = new Map(), li;
        for (li = 0; li < 26; li++) lm.set('Key' + String.fromCharCode(65 + li), String.fromCharCode(97 + li));
        for (li = 0; li < 10; li++) lm.set('Digit' + li, '' + li);
        [['Minus', '-'], ['Equal', '='], ['BracketLeft', '['], ['BracketRight', ']'], ['Backslash', '\\'], ['Semicolon', ';'],
         ['Quote', "'"], ['Backquote', '`'], ['Comma', ','], ['Period', '.'], ['Slash', '/'], ['IntlBackslash', '\\']
        ].forEach(function (q) { lm.set(q[0], q[1]); });
        var kbShim = { lock: function () { return Promise.resolve(); }, unlock: function () {}, getLayoutMap: function () { return Promise.resolve(lm); } };
        Object.defineProperty(Navigator.prototype, 'keyboard', { get: function () { return kbShim; }, configurable: true });
      }
    } catch (e) {}
    } // fim: só com mouse
    try { if (!window.chrome) window.chrome = { app: { isInstalled: false }, csi: function () { return {}; }, loadTimes: function () { return {}; } }; } catch (e) {}
    try { delete window.ontouchstart; delete window.ontouchend; delete window.ontouchmove; delete window.ontouchcancel; } catch (e) {}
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
  }

  // ---- 1c) Espião de diagnóstico: quais eventos o site escuta e o que ele envia pelos canais de dados ----
  var spy = window.__ryzenSpy = { ouvintes: {}, canais: [], envios: {} };
  if (!cfg.touch) try {
    var REL = /^(pointerlock|mouse|pointer|wheel|keydown|keyup|gamepad|contextmenu|touch|fullscreen)/;
    var oAdd = EventTarget.prototype.addEventListener;
    EventTarget.prototype.addEventListener = function (t) {
      try {
        if (typeof t === 'string' && REL.test(t)) {
          var who = this === window ? 'window' : (this === document ? 'document' : (this.tagName || 'obj'));
          var k = t + '@' + who; spy.ouvintes[k] = (spy.ouvintes[k] || 0) + 1;
        }
      } catch (e) {}
      return oAdd.apply(this, arguments);
    };
    // eventos internos do gerenciador de mouse/teclado do site: mostram se ele se considera "ligado"
    var WSITE = /^(mouseAndKeyboard|mouseConnected|mouseActive|pointerLockChanged|gamepadInUse|gamepadConnectedStatus|keyboard)/;
    var oDisp = EventTarget.prototype.dispatchEvent;
    EventTarget.prototype.dispatchEvent = function (ev) {
      try {
        var t = ev && ev.type;
        if (typeof t === 'string' && WSITE.test(t)) {
          var rec = {};
          Object.keys(ev).forEach(function (kk) {
            if (kk === 'isTrusted') return;
            var v = ev[kk];
            if (v === null || /^(string|number|boolean)$/.test(typeof v)) rec[kk] = v;
            else if (typeof v === 'object') { try { rec[kk] = JSON.stringify(v).slice(0, 60); } catch (x) { rec[kk] = '[obj]'; } }
          });
          if (ev.detail !== undefined && ev.detail !== null) { try { rec.detail = typeof ev.detail === 'object' ? JSON.stringify(ev.detail).slice(0, 80) : ev.detail; } catch (x) {} }
          var arr = spy.sitio = spy.sitio || [];
          if (arr.length < 30) arr.push(Math.round(performance.now() / 100) / 10 + 's ' + t + ' ' + JSON.stringify(rec).slice(0, 110));
        }
      } catch (e) {}
      return oDisp.apply(this, arguments);
    };
  } catch (e) {}
  if (!cfg.touch) try {
    var PC0 = window.RTCPeerConnection;
    if (PC0 && PC0.prototype.createDataChannel) {
      var oCh = PC0.prototype.createDataChannel;
      PC0.prototype.createDataChannel = function (label) { try { spy.canais.push(String(label)); } catch (e) {} return oCh.apply(this, arguments); };
    }
    var DC0 = window.RTCDataChannel;
    if (DC0 && DC0.prototype.send) {
      var oSend = DC0.prototype.send;
      DC0.prototype.send = function (d) {
        try {
          var n = (d && (d.byteLength || d.length)) || 0, L = this.label || '?', m = spy.envios[L] || (spy.envios[L] = {}); m[n] = (m[n] || 0) + 1;
          if (/input/.test(L) && typeof d !== 'string') {
            var lk = spy.lk, dt = lk ? performance.now() - lk.t : 99999, kind = null;
            var lc = lk ? lk.c.charAt(0) : '';
            if (dt < 40 && lc === 'M' && (spy.amostrasMouse = spy.amostrasMouse || []).length < 8) kind = 'amostrasMouse';
            else if (dt < 40 && lc === 'B' && (spy.amostrasBotao = spy.amostrasBotao || []).length < 8) kind = 'amostrasBotao';
            else if (dt < 40 && (lc === 'D' || lc === 'U') && (spy.amostras = spy.amostras || []).length < 14) kind = 'amostras';
            else if (dt > 600 && (spy.basal = spy.basal || []).length < 3) kind = 'basal';
            if (kind) {
              var u = new Uint8Array(d.buffer || d, d.byteOffset || 0, Math.min(n, 60)), h = '';
              for (var i = 0; i < u.length; i++) h += (u[i] < 16 ? '0' : '') + u[i].toString(16);
              spy[kind].push((kind !== 'basal' ? lk.c + '@' + Math.round(dt) + 'ms/' : '') + L + '/' + n + 'B: ' + h);
            }
          }
        } catch (e) {}
        return oSend.apply(this, arguments);
      };
    }
  } catch (e) {}

  // ---- 1d) Mouse e teclado no SERVIDOR: liga enableMouseInput/enableKeyboardInput na configuração da sessão ----
  // O app Ryzen (XStreaming) que funciona faz exatamente isto: o endpoint de configuração do xCloud costuma desligar
  // mouse e teclado para clientes que não são PC ("clientStreamingConfigOverrides.inputConfiguration"). Com isso desligado o
  // servidor ignora o teclado e o site nem chega a enviá-lo (o diagnóstico mostrou: nenhum pacote de teclado sai).
  // Aqui a resposta GET .../sessions/cloud/<id>/configuration é corrigida antes de o site lê-la. Só no modo PC.
  if (!cfg.touch) try {
    var CFG_RE = /\/sessions\/cloud\/[^\/?#]+\/configuration(?:[?#]|$)/;
    var cfgLog = spy.cfg = [];
    var shortUrl = function (u) { return String(u).replace(/^https?:\/\/[^\/]+/, '').replace(/[0-9a-f]{8}-[0-9a-f-]{27}/gi, '<id>').slice(0, 80); };
    var logRede = function (m, u) { try { if (/\/sessions\/cloud\//.test(u)) { var r = spy.rede = spy.rede || []; if (r.length < 14) r.push(String(m || 'GET').toUpperCase() + ' ' + shortUrl(u)); } } catch (e) {} };
    var patchObj = function (o, found) {
      if (!o || typeof o !== 'object') return;
      Object.keys(o).forEach(function (k) {
        var v = o[k];
        if (k === 'clientStreamingConfigOverrides' && typeof v === 'string') {
          try {
            var ov = JSON.parse(v || '{}');
            ov.inputConfiguration = ov.inputConfiguration || {};
            found.push('ov:' + ov.inputConfiguration.enableMouseInput + '/' + ov.inputConfiguration.enableKeyboardInput);
            ov.inputConfiguration.enableMouseInput = true; ov.inputConfiguration.enableKeyboardInput = true;
            o[k] = JSON.stringify(ov);
          } catch (e) {}
        } else if (k === 'inputConfiguration' && v && typeof v === 'object' && !Array.isArray(v)) {
          found.push('in:' + v.enableMouseInput + '/' + v.enableKeyboardInput);
          v.enableMouseInput = true; v.enableKeyboardInput = true;
        } else if ((k === 'enableMouseInput' || k === 'enableKeyboardInput') && v !== true) {
          found.push(k + ':' + v); o[k] = true;
        } else if (v && typeof v === 'object') patchObj(v, found);
      });
    };
    var patchText = function (txt, url) {
      try {
        var j = JSON.parse(txt), found = [];
        patchObj(j, found);
        cfgLog.push(shortUrl(url) + ' ' + (found.join(',') || 'sem-campos'));
        return found.length ? JSON.stringify(j) : txt;
      } catch (e) { cfgLog.push(shortUrl(url) + ' erro-json'); return txt; }
    };
    var oFetch = window.fetch;
    if (oFetch) window.fetch = function (input, init) {
      var url = '', meth = 'GET';
      try { url = typeof input === 'string' ? input : ((input && input.url) || String(input)); meth = String((init && init.method) || (input && input.method) || 'GET').toUpperCase(); } catch (e) {}
      logRede(meth, url);
      var p = oFetch.apply(this, arguments);
      if (meth !== 'GET' || !CFG_RE.test(url)) return p;
      return p.then(function (res) {
        try {
          return res.clone().text().then(function (txt) {
            var out = patchText(txt, url);
            if (out === txt) return res;
            var h = new Headers(res.headers); h.delete('content-length'); h.delete('content-encoding');
            return new Response(out, { status: res.status, statusText: res.statusText, headers: h });
          }).catch(function () { return res; });
        } catch (e) { return res; }
      });
    };
    var XO = window.XMLHttpRequest && window.XMLHttpRequest.prototype.open;
    if (XO) window.XMLHttpRequest.prototype.open = function (m, u) {
      var self = this, url = ''; try { url = String(u); } catch (e) {}
      try {
        logRede(m, url);
        if (CFG_RE.test(url) && String(m).toUpperCase() === 'GET') {
          self.addEventListener('readystatechange', function () {
            if (self.readyState !== 4 || self.__ryzenP) return;
            self.__ryzenP = 1;
            try {
              var rt = self.responseType;
              var txt = (rt === '' || rt === 'text') ? self.responseText : (rt === 'json' ? JSON.stringify(self.response) : null);
              if (txt == null) return;
              var out = patchText(txt, url);
              if (out === txt) return;
              Object.defineProperty(self, 'responseText', { configurable: true, get: function () { return out; } });
              Object.defineProperty(self, 'response', { configurable: true, get: function () { return rt === 'json' ? JSON.parse(out) : out; } });
            } catch (e) {}
          });
        }
      } catch (e) {}
      return XO.apply(this, arguments);
    };
  } catch (e) {}

  // ---- 2) Controle: o botão Home (16) nunca chega ao site (é ele que abre o menu do RyzenGx);
  //         com o menu do RyzenGx aberto, o jogo não recebe nenhum comando ----
  var rawPads = null;
  try {
    var o = navigator.getGamepads.bind(navigator);
    rawPads = o;
    var wrap = function (g) {
      if (!g) return g;
      return new Proxy(g, { get: function (t, p) {
        var de = document.documentElement, b = de && de.getAttribute('data-ryzen-menu') === '1';
        if (p === 'buttons') return Array.prototype.map.call(t.buttons, function (x, i) { return (b || i === 16) ? { pressed: false, touched: false, value: 0 } : x; });
        if (p === 'axes' && b) return Array.prototype.map.call(t.axes, function () { return 0; });
        var v = Reflect.get(t, p, t); return typeof v === 'function' ? v.bind(t) : v;
      } });
    };
    navigator.getGamepads = function () {
      var arr = Array.prototype.map.call(o(), wrap);
      try {   // controle virtual do teclado (modo PC, opcional): ocupa o primeiro espaço livre
        var vp = window.__ryzenVPad && window.__ryzenVPad();
        if (vp) { var vi = 0; while (vi < arr.length && arr[vi]) vi++; vp.index = vi; arr[vi] = vp; }
      } catch (e) {}
      return arr;
    };
  } catch (e) {}

  // ---- 3) Esticar tela ----
  function addStyle() {
    if (document.getElementById('ryzen-css')) return;
    var st = document.createElement('style'); st.id = 'ryzen-css';
    st.textContent = 'html.ryzen-lock,html.ryzen-lock *{cursor:none!important;outline:none!important}html.ryzen-stretch video{object-fit:fill!important;position:fixed!important;left:0!important;top:0!important;width:100vw!important;height:100vh!important}';
    (document.head || document.documentElement).appendChild(st);
  }
  function applyStretch() { if (document.documentElement) { addStyle(); document.documentElement.classList.toggle('ryzen-stretch', !!cfg.stretch); } }
  applyStretch();
  document.addEventListener('readystatechange', applyStretch);
  setInterval(applyStretch, 1500);

  // ---- 4) Esconde o botão de menu do RyzenGx (canto superior esquerdo) e os cards de aviso (parte de baixo) ----
  //         Elementos do SITE ali ficam invisíveis e sem clique (o toque atravessa). O vídeo/jogo nunca é tocado.
  var CORNER = 170;
  function txt(el) { try { return String(el.innerText || el.textContent || '').trim(); } catch (e) { return ''; } }
  // controles de toque do jogo nunca são escondidos
  function isTouchCtl(el) {
    try { return !!(el.closest && el.closest('[class*="ouch"],[id*="ouch"],[data-testid*="ouch"],[class*="irtual"],[class*="amepad"]')); } catch (e) { return false; }
  }
  // rótulos de botões virtuais do controle (LB, RT, A, B...): nunca são escondidos
  function isPadLabel(el) { return /^(LB|RB|LT|RT|LS|RS|L|R|A|B|X|Y)$/.test(txt(el)); }
  function ghost(el) {
    el.style.setProperty('opacity', '0', 'important');
    el.style.setProperty('pointer-events', 'none', 'important');
    el.setAttribute('tabindex', '-1'); el.setAttribute('aria-hidden', 'true'); el.setAttribute('data-ryzen-ghost', '1');
  }
  function unghostAll() {
    try {
      var l = document.querySelectorAll('[data-ryzen-ghost]');
      for (var i = 0; i < l.length; i++) {
        var el = l[i];
        el.style.removeProperty('opacity'); el.style.removeProperty('pointer-events');
        el.removeAttribute('data-ryzen-ghost'); el.removeAttribute('aria-hidden');
        if (el.getAttribute('tabindex') === '-1') el.removeAttribute('tabindex');
      }
    } catch (_) {}
  }
  function sweepCorner() {
    try {
      if (!cfg.hide || !isGame()) return;
      var seen = [];
      for (var y = 3; y <= 150; y += 21) {
        for (var x = 3; x <= 150; x += 21) {
          var st = document.elementsFromPoint(x, y);
          for (var i = 0; i < st.length; i++) {
            var el = st[i];
            if (seen.indexOf(el) >= 0) continue;
            seen.push(el);
            var t = el.tagName;
            if (t === 'HTML' || t === 'BODY' || t === 'VIDEO' || t === 'CANVAS' || t === 'AUDIO') continue;
            var r = el.getBoundingClientRect();
            if (r.width < 12 || r.height < 12 || r.left < -160 || r.top < -160 || r.right > CORNER + 60 || r.bottom > CORNER + 60) continue;
            if (cfg.touch && isPadLabel(el)) continue;
            ghost(el);
          }
        }
      }
    } catch (_) {}
  }
  // A aba do menu do RyzenGx (retângulo cinza com os pontinhos) fica colada na borda ESQUERDA,
  // mais abaixo do canto. Varre a faixa esquerda da tela até ~65% da altura.
  function sweepLeft() {
    try {
      if (!cfg.hide || !isGame()) return;
      var H = window.innerHeight, seen = [], xs = [3, 16, 32, 52, 80, 120, 170];
      for (var y = 4; y <= H * 0.65; y += 14) {
        for (var xi = 0; xi < xs.length; xi++) {
          var st = document.elementsFromPoint(xs[xi], y);
          for (var i = 0; i < st.length; i++) {
            var el = st[i];
            if (seen.indexOf(el) >= 0) continue;
            seen.push(el);
            var t = el.tagName;
            if (t === 'HTML' || t === 'BODY' || t === 'VIDEO' || t === 'CANVAS' || t === 'AUDIO') continue;
            var r = el.getBoundingClientRect();
            if (r.width < 8 || r.height < 8 || r.left < -160 || r.right > 260 || r.width > 260 || r.height > 260 || r.top > H * 0.7) continue;
            if (isPadLabel(el)) continue;
            ghost(el);
          }
        }
      }
    } catch (_) {}
  }
  function sweepBottom() {
    try {
      if (!cfg.hide || !isGame()) return;
      var W = window.innerWidth, H = window.innerHeight, seen = [];
      for (var y = H - 8; y >= H - 150; y -= 22) {
        for (var x = Math.round(W * 0.04); x < W; x += 70) {
          var st = document.elementsFromPoint(x, y);
          for (var i = 0; i < st.length; i++) {
            var el = st[i];
            if (seen.indexOf(el) >= 0) continue;
            seen.push(el);
            var t = el.tagName;
            if (t === 'HTML' || t === 'BODY' || t === 'VIDEO' || t === 'CANVAS' || t === 'AUDIO') continue;
            var r = el.getBoundingClientRect();
            if (r.height < 24 || r.height > 130 || r.width < 60 || r.width > 900) continue;
            if (r.bottom < H - 200 || r.top < H - 220) continue;
            if (isTouchCtl(el)) continue;
            if (cfg.touch) {   // controles virtuais ficam nas laterais; os cards de aviso ficam no centro
              var cx = (r.left + r.right) / 2;
              if (cx < W * 0.25 || cx > W * 0.75 || isPadLabel(el)) continue;
            }
            ghost(el);
          }
        }
      }
    } catch (_) {}
  }
  setInterval(sweepCorner, 250);
  setInterval(sweepLeft, 250);
  setInterval(sweepBottom, 400);
  var mqT = 0;
  function schedSweeps() {
    if (mqT) return;
    mqT = setTimeout(function () { mqT = 0; sweepCorner(); sweepLeft(); sweepBottom(); }, 50);
  }
  try { new MutationObserver(schedSweeps).observe(document.documentElement, { childList: true, subtree: true }); } catch (e) {}
  ['keydown', 'touchstart', 'pointerdown'].forEach(function (ev) {
    window.addEventListener(ev, function () {
      [0, 40, 120, 300].forEach(function (d) { setTimeout(sweepCorner, d); setTimeout(sweepLeft, d); });
      [60, 250, 700].forEach(function (d) { setTimeout(sweepBottom, d); });
    }, { capture: true, passive: true });
  });
  window.addEventListener('resize', function () { setTimeout(sweepBottom, 100); setTimeout(sweepCorner, 100); setTimeout(sweepLeft, 100); });

  // ---- 5) FSR 1.0 + nitidez ----
  // nitidez do RCAS em "stops" (0 = mais nítido). Índice 0 = RCAS desligado.
  var SHARP_STOPS = [null, 1.0, 0.4, 0.0];
  var VS = '#version 300 es\n' +
    'void main(){vec2 p=vec2(float((gl_VertexID<<1)&2),float(gl_VertexID&2));gl_Position=vec4(p*2.0-1.0,0.0,1.0);}';

  // ---- EASU: reconstrução edge-adaptive de 12 taps (ffx_fsr1.h, FsrEasuF) ----
  var EASU = '#version 300 es\nprecision highp float;precision highp int;\n' +
    'uniform sampler2D uTex;uniform vec2 uIn;uniform vec2 uOut;uniform float uFlip;uniform float uDith;uniform float uSeed;out vec4 oc;\n' +
    'float DN(){vec2 p=gl_FragCoord.xy+uSeed*vec2(5.588238,3.31);return fract(52.9829189*fract(dot(p,vec2(0.06711056,0.00583715))))-0.5;}\n' +
    'ivec2 MX;ivec2 FP;\n' +
    'vec3 F(int x,int y){return texelFetch(uTex,clamp(FP+ivec2(x,y),ivec2(0),MX),0).rgb;}\n' +
    'float LU(vec3 c){return c.b*0.5+(c.r*0.5+c.g);}\n' +
    'void tap(inout vec3 aC,inout float aW,vec2 off,vec2 dir,vec2 len,float lob,float clp,vec3 c){\n' +
    '  vec2 v=vec2(off.x*dir.x+off.y*dir.y,off.x*(-dir.y)+off.y*dir.x);v*=len;\n' +
    '  float d2=min(v.x*v.x+v.y*v.y,clp);\n' +
    '  float wB=0.4*d2-1.0;float wA=lob*d2-1.0;wB*=wB;wA*=wA;\n' +
    '  wB=1.5625*wB-0.5625;float w=wB*wA;aC+=c*w;aW+=w;}\n' +
    'void setd(inout vec2 dir,inout float len,float w,float lA,float lB,float lC,float lD,float lE){\n' +
    '  float lenX=max(abs(lD-lC),abs(lC-lB));float dirX=lD-lB;dir.x+=dirX*w;\n' +
    '  lenX=clamp(abs(dirX)/max(lenX,1e-6),0.0,1.0);lenX*=lenX;len+=lenX*w;\n' +
    '  float lenY=max(abs(lE-lC),abs(lC-lA));float dirY=lE-lA;dir.y+=dirY*w;\n' +
    '  lenY=clamp(abs(dirY)/max(lenY,1e-6),0.0,1.0);lenY*=lenY;len+=lenY*w;}\n' +
    'void main(){\n' +
    '  MX=ivec2(uIn)-1;\n' +
    '  vec2 ip=vec2(floor(gl_FragCoord.x),uFlip>0.5?uOut.y-1.0-floor(gl_FragCoord.y):floor(gl_FragCoord.y));\n' +
    '  vec2 sc=uIn/uOut;vec2 pp=ip*sc+(0.5*sc-0.5);vec2 fp=floor(pp);pp-=fp;FP=ivec2(fp);\n' +
    '  vec3 cb=F(0,-1),cc=F(1,-1),ce=F(-1,0),cf=F(0,0),cg=F(1,0),ch=F(2,0);\n' +
    '  vec3 ci=F(-1,1),cj=F(0,1),ck=F(1,1),cl=F(2,1),cn=F(0,2),co=F(1,2);\n' +
    '  float bL=LU(cb),cL=LU(cc),eL=LU(ce),fL=LU(cf),gL=LU(cg),hL=LU(ch);\n' +
    '  float iL=LU(ci),jL=LU(cj),kL=LU(ck),lL=LU(cl),nL=LU(cn),oL=LU(co);\n' +
    '  vec2 dir=vec2(0.0);float len=0.0;\n' +
    '  setd(dir,len,(1.0-pp.x)*(1.0-pp.y),bL,eL,fL,gL,jL);\n' +
    '  setd(dir,len,pp.x*(1.0-pp.y),cL,fL,gL,hL,kL);\n' +
    '  setd(dir,len,(1.0-pp.x)*pp.y,fL,iL,jL,kL,nL);\n' +
    '  setd(dir,len,pp.x*pp.y,gL,jL,kL,lL,oL);\n' +
    '  vec2 dir2=dir*dir;float dirR=dir2.x+dir2.y;bool zro=dirR<(1.0/32768.0);\n' +
    '  dirR=inversesqrt(max(dirR,1e-12));dirR=zro?1.0:dirR;dir.x=zro?1.0:dir.x;dir*=dirR;\n' +
    '  len=len*0.5;len*=len;\n' +
    '  float stretch=(dir.x*dir.x+dir.y*dir.y)/max(abs(dir.x),abs(dir.y));\n' +
    '  vec2 len2=vec2(1.0+(stretch-1.0)*len,1.0-0.5*len);\n' +
    '  float lob=0.5+((0.25-0.04)-0.5)*len;float clp=1.0/lob;\n' +
    '  vec3 min4=min(min(cf,cg),min(cj,ck));vec3 max4=max(max(cf,cg),max(cj,ck));\n' +
    '  vec3 aC=vec3(0.0);float aW=0.0;\n' +
    '  tap(aC,aW,vec2(0.0,-1.0)-pp,dir,len2,lob,clp,cb);\n' +
    '  tap(aC,aW,vec2(1.0,-1.0)-pp,dir,len2,lob,clp,cc);\n' +
    '  tap(aC,aW,vec2(-1.0,1.0)-pp,dir,len2,lob,clp,ci);\n' +
    '  tap(aC,aW,vec2(0.0,1.0)-pp,dir,len2,lob,clp,cj);\n' +
    '  tap(aC,aW,vec2(0.0,0.0)-pp,dir,len2,lob,clp,cf);\n' +
    '  tap(aC,aW,vec2(-1.0,0.0)-pp,dir,len2,lob,clp,ce);\n' +
    '  tap(aC,aW,vec2(1.0,1.0)-pp,dir,len2,lob,clp,ck);\n' +
    '  tap(aC,aW,vec2(2.0,1.0)-pp,dir,len2,lob,clp,cl);\n' +
    '  tap(aC,aW,vec2(2.0,0.0)-pp,dir,len2,lob,clp,ch);\n' +
    '  tap(aC,aW,vec2(1.0,0.0)-pp,dir,len2,lob,clp,cg);\n' +
    '  tap(aC,aW,vec2(1.0,2.0)-pp,dir,len2,lob,clp,co);\n' +
    '  tap(aC,aW,vec2(0.0,2.0)-pp,dir,len2,lob,clp,cn);\n' +
    '  oc=vec4(min(max4,max(min4,aC/aW))+DN()*uDith/255.0,1.0);}';

  // ---- RCAS: nitidez adaptativa em cruz 3x3 (ffx_fsr1.h, FsrRcasF) ----
  var RCAS = '#version 300 es\nprecision highp float;precision highp int;\n' +
    'uniform sampler2D uTex;uniform vec2 uOut;uniform float uSharp;uniform float uDith;uniform float uSeed;out vec4 oc;\n' +
    'float DN(){vec2 p=gl_FragCoord.xy+uSeed*vec2(5.588238,3.31);return fract(52.9829189*fract(dot(p,vec2(0.06711056,0.00583715))))-0.5;}\n' +
    'void main(){\n' +
    '  ivec2 ip=ivec2(int(gl_FragCoord.x),int(uOut.y)-1-int(gl_FragCoord.y));ivec2 mx=ivec2(uOut)-1;\n' +
    '  vec3 b=texelFetch(uTex,clamp(ip+ivec2(0,-1),ivec2(0),mx),0).rgb;\n' +
    '  vec3 d=texelFetch(uTex,clamp(ip+ivec2(-1,0),ivec2(0),mx),0).rgb;\n' +
    '  vec3 e=texelFetch(uTex,clamp(ip,ivec2(0),mx),0).rgb;\n' +
    '  vec3 f=texelFetch(uTex,clamp(ip+ivec2(1,0),ivec2(0),mx),0).rgb;\n' +
    '  vec3 h=texelFetch(uTex,clamp(ip+ivec2(0,1),ivec2(0),mx),0).rgb;\n' +
    '  vec3 mn4=min(min(b,d),min(f,h));vec3 mx4=max(max(b,d),max(f,h));\n' +
    '  vec3 hitMin=min(mn4,e)/(4.0*mx4+1e-5);\n' +
    '  vec3 hitMax=(1.0-max(mx4,e))/(4.0*mn4-4.0-1e-5);\n' +
    '  vec3 lv=max(-hitMin,hitMax);\n' +
    '  float lobe=max(-0.1875,min(max(max(lv.r,lv.g),lv.b),0.0))*uSharp;\n' +
    '  oc=vec4((lobe*b+lobe*d+lobe*h+lobe*f+e)/(4.0*lobe+1.0)+DN()*uDith/255.0,1.0);}';

  var eng = null, failed = false, badgeEl = null, badgeT = 0;

  function sh(gl, type, src) {
    var s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  }
  function prog(gl, fs) {
    var p = gl.createProgram();
    gl.attachShader(p, sh(gl, gl.VERTEX_SHADER, VS));
    gl.attachShader(p, sh(gl, gl.FRAGMENT_SHADER, fs));
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    return { p: p, u: function (n) { return gl.getUniformLocation(p, n); } };
  }
  function tex(gl, nearest) {
    var t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return t;
  }

  function badge(txt) {
    if (!eng && !txt) return;
    var host = (eng && eng.video.parentNode) || document.documentElement;
    if (!badgeEl || badgeEl.parentNode !== host) {
      if (badgeEl && badgeEl.parentNode) badgeEl.parentNode.removeChild(badgeEl);
      badgeEl = document.createElement('div');
      badgeEl.style.cssText = 'position:fixed;left:16px;top:16px;z-index:2147483646;padding:8px 14px;border-radius:10px;' +
        'background:rgba(10,8,16,.82);color:#fff;font:600 13px Roboto,"Segoe UI",system-ui,sans-serif;pointer-events:none;' +
        'border:1px solid rgba(157,91,255,.6);transition:opacity .4s;opacity:0';
      host.appendChild(badgeEl);
    }
    badgeEl.textContent = txt; badgeEl.style.opacity = '1';
    clearTimeout(badgeT); badgeT = setTimeout(function () { if (badgeEl) badgeEl.style.opacity = '0'; }, 3000);
  }

  function attach(v) {
    var cv = document.createElement('canvas');
    cv.setAttribute('data-ryzen-fsr', '1');
    cv.style.cssText = 'position:fixed;pointer-events:none;display:none;margin:0;padding:0;border:0;background:#000';
    var gl = cv.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false,
      desynchronized: true, powerPreference: 'high-performance', preserveDrawingBuffer: false });
    if (!gl) throw new Error('WebGL2 indisponível');
    var e = { video: v, canvas: cv, gl: gl, easu: prog(gl, EASU), rcas: prog(gl, RCAS),
      vtex: tex(gl), mid: tex(gl), fbo: gl.createFramebuffer(), vw: 0, vh: 0, ow: 0, oh: 0,
      n: 0, fit: 'contain', shown: false, hooked: 0, dead: false };
    e.hp = !!gl.getExtension('EXT_color_buffer_float');   // textura intermediária de 16 bits (menos banding entre EASU e RCAS)
    e.ue = { tex: e.easu.u('uTex'), in: e.easu.u('uIn'), out: e.easu.u('uOut'), flip: e.easu.u('uFlip'), dith: e.easu.u('uDith'), seed: e.easu.u('uSeed') };
    e.ur = { tex: e.rcas.u('uTex'), out: e.rcas.u('uOut'), sharp: e.rcas.u('uSharp'), dith: e.rcas.u('uDith'), seed: e.rcas.u('uSeed') };
    v.parentNode.insertBefore(cv, v.nextSibling);
    eng = e;
    schedule(e);
  }

  function detach() {
    if (!eng) return;
    var e = eng; eng = null; e.dead = true;
    try { if (e.canvas.parentNode) e.canvas.parentNode.removeChild(e.canvas); } catch (_) {}
    try { var x = e.gl.getExtension('WEBGL_lose_context'); if (x) x.loseContext(); } catch (_) {}
  }

  // textura intermediária (EASU -> RCAS): RGBA16F quando a placa permite, senão RGBA8
  function allocMid(e, w, h) {
    var gl = e.gl;
    gl.bindTexture(gl.TEXTURE_2D, e.mid);
    gl.bindFramebuffer(gl.FRAMEBUFFER, e.fbo);
    if (e.hp) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, null);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, e.mid, 0);
      if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) e.hp = false;
    }
    if (!e.hp) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, e.mid, 0);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  function schedule(e) {
    if (e.dead) return;
    var cb = function () { frame(e); };
    if (e.video.requestVideoFrameCallback) e.video.requestVideoFrameCallback(cb);
    else requestAnimationFrame(cb);
  }

  // retângulo (em px CSS) que a imagem do vídeo realmente ocupa dentro do elemento
  function shown(e) {
    var v = e.video, r = v.getBoundingClientRect();
    if ((e.n++ % 30) === 0) { try { e.fit = getComputedStyle(v).objectFit || 'contain'; } catch (_) {} }
    var bw = r.width, bh = r.height, ar = e.vw / e.vh, x = r.left, y = r.top, w = bw, h = bh;
    if (e.fit === 'fill') { /* ocupa tudo */ }
    else if (e.fit === 'cover') { if (bw / bh > ar) { h = bw / ar; y -= (h - bh) / 2; } else { w = bh * ar; x -= (w - bw) / 2; } }
    else { if (bw / bh > ar) { w = bh * ar; x += (bw - w) / 2; } else { h = bw / ar; y += (bh - h) / 2; } }
    return { x: x, y: y, w: w, h: h };
  }

  function frame(e) {
    if (e.dead) return;
    try { draw(e); } catch (err) {
      failed = true; detach(); badge('FSR indisponível (' + (err && err.message ? String(err.message).slice(0, 60) : 'erro') + ')');
      return;
    }
    schedule(e);
  }

  function draw(e) {
    var v = e.video, gl = e.gl, cv = e.canvas;
    var vw = v.videoWidth, vh = v.videoHeight;
    if (!vw || !vh || v.readyState < 2) return;
    e.vw = vw; e.vh = vh;
    var r = shown(e), dpr = window.devicePixelRatio || 1;
    var ow = Math.max(1, Math.round(r.w * dpr)), oh = Math.max(1, Math.round(r.h * dpr));
    var MAXPX = 3686400;   // ~2560x1440: teto para GPU de celular
    if (ow * oh > MAXPX) { var kk = Math.sqrt(MAXPX / (ow * oh)); ow = Math.max(1, Math.round(ow * kk)); oh = Math.max(1, Math.round(oh * kk)); }
    // EASU só serve para ampliar. Se a tela não é maior que o vídeo, o modo "só nitidez" (RCAS, sem ampliar) ainda realça a imagem;
    // com esse modo desligado (ou se a tela for menor que o vídeo) mostra o vídeo normal.
    var stops = SHARP_STOPS[cfg.sharp | 0];
    var useRcas = stops !== null && stops !== undefined;
    var scl = Math.min(ow / vw, oh / vh), up = scl >= 1.05;
    if (r.w < 2 || scl < 0.97 || (!up && !(cfg.sharpOnly !== false && useRcas))) { cv.style.display = 'none'; e.shown = false; return; }
    if (!e.shown) { cv.style.display = 'block'; e.shown = true; badge(up ? 'FSR 1.0 · ' + vw + '×' + vh + ' → ' + ow + '×' + oh : 'Nitidez (RCAS) · ' + vw + '×' + vh); }
    var st = cv.style;
    st.left = r.x + 'px'; st.top = r.y + 'px'; st.width = r.w + 'px'; st.height = r.h + 'px';
    if (cv.width !== ow || cv.height !== oh) {
      cv.width = ow; cv.height = oh;
      allocMid(e, ow, oh);
    }
    // envia o quadro de vídeo
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, e.vtex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, v);

    var dith = cfg.dither !== false ? 1.0 : 0.0, seed = e.n & 255;
    gl.viewport(0, 0, ow, oh);
    // passo 1: EASU (vídeo -> textura intermediária, ou direto na tela se RCAS estiver desligado)
    gl.bindFramebuffer(gl.FRAMEBUFFER, useRcas ? e.fbo : null);
    gl.useProgram(e.easu.p);
    gl.uniform1i(e.ue.tex, 0);
    gl.uniform2f(e.ue.in, vw, vh);
    gl.uniform2f(e.ue.out, ow, oh);
    gl.uniform1f(e.ue.flip, useRcas ? 0.0 : 1.0);
    gl.uniform1f(e.ue.dith, useRcas ? 0.0 : dith);   // o dither só entra no último passo
    gl.uniform1f(e.ue.seed, seed);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    // passo 2: RCAS (textura intermediária -> tela)
    if (useRcas) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.bindTexture(gl.TEXTURE_2D, e.mid);
      gl.useProgram(e.rcas.p);
      gl.uniform1i(e.ur.tex, 0);
      gl.uniform2f(e.ur.out, ow, oh);
      gl.uniform1f(e.ur.sharp, Math.pow(2, -stops));
      gl.uniform1f(e.ur.dith, dith);
      gl.uniform1f(e.ur.seed, seed);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    }
  }

  // procura o <video> do stream e liga/desliga conforme a configuração
  function pickVideo() {
    var vs = document.querySelectorAll('video'), best = null;
    for (var i = 0; i < vs.length; i++) {
      var v = vs[i];
      if (v.videoWidth >= 320 && !v.paused && v.parentNode && (!best || v.videoWidth * v.videoHeight > best.videoWidth * best.videoHeight)) best = v;
    }
    return best;
  }
  setInterval(function () {
    if (!cfg.fsr || failed) { if (eng) detach(); return; }
    if (eng && !document.contains(eng.video)) detach();
    if (!eng) { var v = pickVideo(); if (v) { try { attach(v); } catch (err) { failed = true; badge('FSR indisponível (' + String(err.message || err).slice(0, 60) + ')'); } } }
  }, 500);


  // ---- 6) HUD de estatísticas do stream ----
  function hudMain() {
    var Native = window.RTCPeerConnection;
    if (!Native || window.__ryzenHud) return;
    window.__ryzenHud = true;
    var pcs = [];
    var Hooked = class extends Native { constructor() { super(...arguments); pcs.push(this); } };
    window.RTCPeerConnection = Hooked;
    if (window.webkitRTCPeerConnection) window.webkitRTCPeerConnection = Hooked;

    var el = null, timer = 0, prev = null, busy = false;
    function box() {
      el = document.createElement('div');
      el.style.cssText = 'position:fixed;right:14px;top:14px;z-index:2147483647;padding:8px 12px;border-radius:10px;' +
        'background:rgba(10,8,16,.78);color:#e9e4ff;font:600 12px/1.55 Consolas,"Cascadia Mono",monospace;white-space:pre;' +
        'pointer-events:none;border:1px solid rgba(157,91,255,.55)';
      document.documentElement.appendChild(el);
    }
    function tick() {
      if (busy || !el) return; busy = true;
      var live = pcs.filter(function (pc) { return pc.connectionState !== 'closed'; });
      pcs.length = 0; Array.prototype.push.apply(pcs, live);
      var i = 0;
      (function next() {
        if (i >= pcs.length) { busy = false; if (el) el.textContent = 'Ryzen HUD · aguardando o stream…'; return; }
        var pc = pcs[i++];
        pc.getStats().then(function (rep) {
          var v = null, pair = null, codecs = {};
          rep.forEach(function (s) {
            if (s.type === 'inbound-rtp' && (s.kind === 'video' || s.mediaType === 'video')) v = s;
            else if (s.type === 'codec') codecs[s.id] = s;
            else if (s.type === 'candidate-pair' && (s.selected || (s.nominated && s.state === 'succeeded'))) pair = s;
          });
          if (!v) { next(); return; }
          var c = codecs[v.codecId], cur = { pc: pc, t: v.timestamp, b: v.bytesReceived, lost: v.packetsLost, rcv: v.packetsReceived,
            fd: v.framesDecoded || 0, dec: v.totalDecodeTime || 0, jbd: v.jitterBufferDelay || 0, jbe: v.jitterBufferEmittedCount || 0 };
          var p = prev && prev.pc === pc ? prev : null, dt = p ? (cur.t - p.t) / 1000 : 0;
          var mbps = p && dt > 0 ? (cur.b - p.b) * 8 / dt / 1e6 : 0;
          var dl = p ? cur.lost - p.lost : 0, dr = p ? cur.rcv - p.rcv : 0;
          var loss = dl + dr > 0 ? Math.max(0, dl) / (dl + dr) * 100 : 0;
          var dms = p && cur.fd > p.fd ? (cur.dec - p.dec) / (cur.fd - p.fd) * 1000 : 0;
          var jms = p && cur.jbe > p.jbe ? (cur.jbd - p.jbd) / (cur.jbe - p.jbe) * 1000 : 0;
          prev = cur;
          var codec = c && c.mimeType ? c.mimeType.replace('video/', '') : '?';
          var rtt = pair && pair.currentRoundTripTime != null ? Math.round(pair.currentRoundTripTime * 1000) + ' ms' : '—';
          if (el) el.textContent =
            (v.frameWidth || '?') + '×' + (v.frameHeight || '?') + ' · ' + Math.round(v.framesPerSecond || 0) + ' fps · ' + codec +
            (v.powerEfficientDecoder ? ' · HW' : '') + (v.decoderImplementation ? ' (' + v.decoderImplementation + ')' : '') + '\n' +
            mbps.toFixed(1) + ' Mbps · perda ' + loss.toFixed(1) + '% · jitter ' + Math.round((v.jitter || 0) * 1000) + ' ms · RTT ' + rtt + '\n' +
            'decodif. ' + dms.toFixed(1) + ' ms · buffer ' + Math.round(jms) + ' ms · descartados ' + (v.framesDropped || 0) + ' · travadas ' + (v.freezeCount || 0);
          busy = false;
        }).catch(function () { next(); });
      })();
    }
    document.addEventListener('ryzen-hud', function () {
      if (el) { clearInterval(timer); el.remove(); el = null; prev = null; busy = false; return; }
      box(); el.textContent = 'Ryzen HUD · aguardando o stream…'; tick(); timer = setInterval(tick, 1000);
    });
  }
  hudMain();

  // ---- 7) Controle -> menu do RyzenGx: Home ou Select+Start abrem/fecham; direcional + A/B navegam ----
  var prevPad = {};
  setInterval(function () {
    if (!rawPads || !isGame()) return;
    var pads = rawPads() || [];
    var menuOpen = document.documentElement.getAttribute('data-ryzen-menu') === '1';
    for (var i = 0; i < pads.length; i++) {
      var g = pads[i]; if (!g) continue;
      var b = function (n) { return !!(g.buttons[n] && g.buttons[n].pressed); };
      var p = prevPad[i] || (prevPad[i] = {});
      var cur = { combo: b(8) && b(9), home: b(16), up: b(12) || g.axes[1] < -0.6, down: b(13) || g.axes[1] > 0.6, a: b(0), bb: b(1) };
      var edge = function (n) { return cur[n] && !p[n]; };
      if (edge('combo') || edge('home')) native('ryzenPad', 'toggle');
      else if (menuOpen) {
        if (edge('down')) native('ryzenPad', 'down');
        else if (edge('up')) native('ryzenPad', 'up');
        else if (edge('a')) native('ryzenPad', 'a');
        else if (edge('bb')) native('ryzenPad', 'b');
      }
      prevPad[i] = cur;
    }
  }, 40);

  // ---- 9) Mouse no modo PC: o WebView do Android não tem Pointer Lock (é ele que faz o jogo usar o
  //         mouse "dele" em vez do ponteiro do sistema). Simulamos o travamento:
  //         • o site acha que o ponteiro foi travado e o ponteiro do sistema some;
  //         • o movimento relativo (movementX/Y) do mouse real vai para o jogo;
  //         • como no Pointer Lock de verdade, os eventos do mouse são entregues ao elemento travado. ----
  // Controle virtual (teclado + mouse), ligado pelo menu do jogo no modo PC
  var KP = { keys: {}, bt: [0, 0, 0], wheel: { up: 0, down: 0 }, mx: 0, my: 0, ax2: 0, ay2: 0 };
  var relockEl = null, lockEl = null, lastSX = null, lastSY = null, lastReq = null, vx = 0, vy = 0, bmask = 0;
  var dbg = window.__ryzenDbg = { lockCalls: 0, exitCalls: 0, moves: 0, movesComMov: 0, downs: 0, redirecionados: 0, autoLock: 0, capMov: 0, capBtn: 0, ultimo: '', alvo: '' };
  function desc(el) { return el ? (el.tagName + (el.id ? '#' + el.id : '')) : 'nenhum'; }
  // Só no modo PC com mouse. No modo Celular o site precisa continuar achando que o travamento do mouse
  // não existe (como no WebView de verdade), senão ele troca para mouse/teclado e ignora o toque.
  if (!cfg.touch && cfg.mouse) try {
    var syncLock = function () {
      var de = document.documentElement; if (de) de.classList.toggle('ryzen-lock', !!lockEl);
      lastSX = lastSY = null;
    };
    var fireLock = function (type) { setTimeout(function () { try { document.dispatchEvent(new Event(type)); } catch (e) {} }, 0); };
    Object.defineProperty(document, 'pointerLockElement', { get: function () { return lockEl; }, configurable: true });
    Element.prototype.requestPointerLock = function () {
      dbg.lockCalls++;
      lastReq = this;
      var changed = lockEl !== this;
      lockEl = this; syncLock();
      // Teclado real: com o foco no elemento travado as teclas caem nele (como num PC com o mouse preso),
      // e não só no body — sites que escutam o teclado nesse elemento passam a receber.
      var fel = this;
      try { if (!fel.hasAttribute('tabindex')) fel.setAttribute('tabindex', '-1'); fel.focus({ preventScroll: true }); } catch (e) {}
      // a ação padrão do clique tira o foco logo depois: refoca em seguida
      [30, 120, 400].forEach(function (ms) { setTimeout(function () { try { if (lockEl === fel && document.activeElement !== fel) fel.focus({ preventScroll: true }); } catch (e) {} }, ms); });
      native('ryzenLock', true);
      if (changed) fireLock('pointerlockchange');
      return Promise.resolve();
    };
    document.exitPointerLock = function () {
      dbg.exitCalls++;
      if (!lockEl) return;
      // se foi o menu do app que soltou, guardamos o elemento para travar de novo quando o menu fechar
      if (document.documentElement.getAttribute('data-ryzen-menu') === '1') relockEl = lockEl;
      lockEl = null; bmask = 0; syncLock(); native('ryzenLock', false); fireLock('pointerlockchange');
      try { window.__ryzenKeysRelease && window.__ryzenKeysRelease(); } catch (e) {}
    };

    var dpr0 = function () { return window.devicePixelRatio || 1; };
    var isMouse = function (e) { return !e.pointerType || e.pointerType === 'mouse'; };
    // Se o WebView não preencher movementX/Y, calculamos pela posição na tela
    var fixMove = function (e) {
      if (e.isTrusted === false || !isMouse(e)) return;
      dbg.moves++; dbg.ultimo = e.type + '/' + (e.pointerType || 'mouse'); dbg.alvo = desc(e.target);
      vx = e.clientX; vy = e.clientY;
      if (e.movementX || e.movementY) dbg.movesComMov++;
      if (!lockEl) return;
      var sx = e.screenX, sy = e.screenY, k = cfg.sens || 1;
      var bx = e.movementX, by = e.movementY;
      if (lastSX !== null && !bx && !by && (sx !== lastSX || sy !== lastSY)) { bx = sx - lastSX; by = sy - lastSY; }
      lastSX = sx; lastSY = sy;
      if (bx !== e.movementX || by !== e.movementY || k !== 1) {
        try {
          Object.defineProperty(e, 'movementX', { value: (bx || 0) * k * dpr0(), configurable: true });
          Object.defineProperty(e, 'movementY', { value: (by || 0) * k * dpr0(), configurable: true });
        } catch (er) {}
      }
    };
    window.addEventListener('mousemove', fixMove, true);
    window.addEventListener('pointermove', fixMove, true);

    // Entrega os eventos do mouse ao elemento "travado" (só quando ele ainda não os receberia)
    var RE = ['mousemove', 'mousedown', 'mouseup', 'click', 'dblclick', 'wheel', 'pointermove', 'pointerdown', 'pointerup'];
    var redirect = function (e) {
      if (e.type === 'mousedown' || e.type === 'pointerdown') dbg.downs++;
      var lt = lockTarget();
      if (!lt || e.isTrusted === false || !isMouse(e)) return;
      var tg = e.target;
      if (!tg || tg === lt || (lt.contains && lt.contains(tg))) return;
      var init = {
        bubbles: true, cancelable: true, composed: true, view: window,
        clientX: e.clientX, clientY: e.clientY, screenX: e.screenX, screenY: e.screenY,
        movementX: e.movementX || 0, movementY: e.movementY || 0,
        button: e.button, buttons: e.buttons,
        ctrlKey: e.ctrlKey, shiftKey: e.shiftKey, altKey: e.altKey, metaKey: e.metaKey
      };
      var c;
      try {
        if (e.type === 'wheel') { init.deltaX = e.deltaX; init.deltaY = e.deltaY; init.deltaZ = e.deltaZ; init.deltaMode = e.deltaMode; c = new WheelEvent('wheel', init); }
        else if (e.type.indexOf('pointer') === 0) { init.pointerId = e.pointerId; init.pointerType = 'mouse'; init.isPrimary = true; c = new PointerEvent(e.type, init); }
        else c = new MouseEvent(e.type, init);
      } catch (er) { return; }
      e.stopImmediatePropagation();
      dbg.redirecionados++;
      lt.dispatchEvent(c);
    };
    RE.forEach(function (t) { window.addEventListener(t, redirect, { capture: true, passive: false }); });

    // Captura por clique (igual ao app de PC, 2c): nos jogos de mouse/teclado o Edge prende o mouse no clique
    // no vídeo; o site do RyzenGx "nem sempre pede". Um clique na área do jogo prende o mouse (o do site, se
    // ele já pediu antes; senão o próprio vídeo) — o que liga o envio de mouse para o jogo.
    // Captura nativa do mouse (Android): com ela o ponteiro não bate mais na borda da tela. O código nativo manda
    // o movimento relativo e os botões para estas funções, que viram eventos de mouse no elemento travado.
    var mkInit = function (extra) {
      var init = { bubbles: true, cancelable: true, composed: true, view: window, clientX: vx, clientY: vy, screenX: vx, screenY: vy, buttons: bmask };
      for (var k in extra) init[k] = extra[k];
      return init;
    };
    var asPtr = function (init) { init.pointerId = 1; init.pointerType = 'mouse'; init.isPrimary = true; return init; };
    // lockEl pode ter saído do DOM (jogo re-renderizou a página): sem isso os eventos caem num nó morto e o
    // mouse/teclado "param do nada". lockTarget() devolve null quando o elemento travado não existe mais.
    var lockTarget = function () { return (lockEl && document.contains(lockEl)) ? lockEl : null; };
    var fireOn = function (el, Cls, type, init) { try { el.dispatchEvent(new Cls(type, init)); } catch (e) {} };
    window.__ryzenRel = function (dx, dy) {
      var lt = lockTarget(); if (!lt) return;
      dbg.capMov++;
      try { spy.lk = { t: performance.now(), c: 'M' }; } catch (x) {}
      if (cfg.kbpad) { KP.mx += dx; KP.my += dy; return; }   // controle virtual: o mouse vira o analógico direito
      var kk = cfg.sens || 1, mx = dx * kk, my = dy * kk;   // dx/dy já vêm em pixels reais do mouse
      vx = Math.max(0, Math.min(window.innerWidth - 1, vx + mx));
      vy = Math.max(0, Math.min(window.innerHeight - 1, vy + my));
      fireOn(lt, PointerEvent, 'pointermove', asPtr(mkInit({ movementX: mx, movementY: my })));
      fireOn(lt, MouseEvent, 'mousemove', mkInit({ movementX: mx, movementY: my }));
    };
    window.__ryzenBtn = function (b, down) {
      var lt = lockTarget(); if (!lt) return;
      dbg.capBtn++;
      try { spy.lk = { t: performance.now(), c: 'B' + b + (down ? 'd' : 'u') }; } catch (x) {}
      try { if (document.activeElement !== lt) lt.focus({ preventScroll: true }); } catch (e) {}
      if (cfg.kbpad) { KP.bt[b] = down ? 1 : 0; return; }   // controle virtual: esquerdo = RT, direito = LT, meio = R3
      var bit = [1, 4, 2][b] || 1;
      if (down) bmask |= bit; else bmask &= ~bit;
      var ex = { button: b, detail: 1 };
      fireOn(lt, PointerEvent, down ? 'pointerdown' : 'pointerup', asPtr(mkInit(ex)));
      fireOn(lt, MouseEvent, down ? 'mousedown' : 'mouseup', mkInit(ex));
      if (!down && b === 0) fireOn(lt, MouseEvent, 'click', mkInit(ex));
    };
    window.__ryzenWheel = function (dy) {
      var lt = lockTarget(); if (!lt) return;
      if (cfg.kbpad) { var tp = performance.now() + 70; if (dy > 0) KP.wheel.down = tp; else if (dy < 0) KP.wheel.up = tp; return; }   // rolagem = LB/RB
      fireOn(lt, WheelEvent, 'wheel', mkInit({ deltaY: dy, deltaMode: 0 }));
    };

    // ---- Teclado (captura nativa): com o mouse capturado o app Android manda as teclas para cá
    // (MainActivity.dispatchKeyEvent -> __ryzenKey) e elas viram eventos de teclado no elemento do jogo.
    // [code, key, keyCode do DOM] para cada keyCode do Android.
    var KM = {};
    (function () {
      var i;
      for (i = 0; i < 26; i++) KM[29 + i] = ['Key' + String.fromCharCode(65 + i), String.fromCharCode(97 + i), 65 + i];
      for (i = 0; i < 10; i++) KM[7 + i] = ['Digit' + i, '' + i, 48 + i];
      for (i = 0; i < 10; i++) KM[144 + i] = ['Numpad' + i, '' + i, 96 + i];
      for (i = 0; i < 12; i++) KM[131 + i] = ['F' + (i + 1), 'F' + (i + 1), 112 + i];
      var o = {
        19: ['ArrowUp', 'ArrowUp', 38], 20: ['ArrowDown', 'ArrowDown', 40], 21: ['ArrowLeft', 'ArrowLeft', 37], 22: ['ArrowRight', 'ArrowRight', 39],
        62: ['Space', ' ', 32], 66: ['Enter', 'Enter', 13], 160: ['NumpadEnter', 'Enter', 13], 61: ['Tab', 'Tab', 9],
        67: ['Backspace', 'Backspace', 8], 111: ['Escape', 'Escape', 27], 112: ['Delete', 'Delete', 46],
        59: ['ShiftLeft', 'Shift', 16], 60: ['ShiftRight', 'Shift', 16], 113: ['ControlLeft', 'Control', 17], 114: ['ControlRight', 'Control', 17],
        57: ['AltLeft', 'Alt', 18], 58: ['AltRight', 'Alt', 18], 115: ['CapsLock', 'CapsLock', 20], 117: ['MetaLeft', 'Meta', 91], 118: ['MetaRight', 'Meta', 92],
        55: ['Comma', ',', 188], 56: ['Period', '.', 190], 76: ['Slash', '/', 191], 74: ['Semicolon', ';', 186], 75: ['Quote', "'", 222],
        69: ['Minus', '-', 189], 70: ['Equal', '=', 187], 71: ['BracketLeft', '[', 219], 72: ['BracketRight', ']', 221], 73: ['Backslash', '\\', 220],
        68: ['Backquote', '`', 192], 92: ['PageUp', 'PageUp', 33], 93: ['PageDown', 'PageDown', 34], 122: ['Home', 'Home', 36], 123: ['End', 'End', 35],
        124: ['Insert', 'Insert', 45], 143: ['NumLock', 'NumLock', 144], 154: ['NumpadDivide', '/', 111], 155: ['NumpadMultiply', '*', 106],
        156: ['NumpadSubtract', '-', 109], 157: ['NumpadAdd', '+', 107], 158: ['NumpadDecimal', '.', 110]
      };
      for (var k in o) KM[k] = o[k];
    })();
    // Teclas simuladas presas: se um keyup se perde (navegação, WebView ocupado, menu), o jogo acha que a
    // tecla continua segurada. Guardamos o init de cada keydown e __ryzenKeysRelease dispara o keyup de todas.
    var PRESSED = {};
    window.__ryzenKeysRelease = function () {
      var ks = PRESSED; PRESSED = {};
      for (var pk in ks) {
        try { (lockEl && document.contains(lockEl) ? lockEl : document.body).dispatchEvent(new KeyboardEvent('keyup', ks[pk])); } catch (e) {}
      }
    };
    window.addEventListener('pagehide', window.__ryzenKeysRelease);
    document.addEventListener('visibilitychange', function () { if (document.hidden) window.__ryzenKeysRelease(); });
    window.__ryzenKey = function (down, ac, meta, rep) {
      var m = KM[ac];
      dbg.keys = (dbg.keys || 0) + 1;
      if (!m) { dbg.keySem = ac; return; }
      if (document.documentElement.getAttribute('data-ryzen-menu') === '1') return;  // menu do app aberto
      var shift = (meta & 1) !== 0, k = m[1];
      if (shift && k.length === 1 && k >= 'a' && k <= 'z') k = k.toUpperCase();
      // lockEl pode ter saído do DOM (jogo re-renderizou): cai para o elemento ativo/body em vez de tecla morta
      var tg = (lockEl && document.contains(lockEl)) ? lockEl
        : ((document.activeElement && document.documentElement.contains(document.activeElement)) ? document.activeElement : document.body);
      if (!tg) return;
      var init = {
        bubbles: true, cancelable: true, composed: true, view: window, key: k, code: m[0], keyCode: m[2], which: m[2],
        repeat: !!rep, location: /Left$/.test(m[0]) ? 1 : (/Right$/.test(m[0]) ? 2 : (/^Numpad/.test(m[0]) ? 3 : 0)),
        shiftKey: shift, ctrlKey: (meta & 0x1000) !== 0, altKey: (meta & 2) !== 0, metaKey: (meta & 0x10000) !== 0
      };
      var pkey = m[0] + '|' + init.location;
      if (down) { if (!rep) PRESSED[pkey] = init; } else { delete PRESSED[pkey]; }
      try {
        var ev = new KeyboardEvent(down ? 'keydown' : 'keyup', init);
        if (ev.keyCode !== m[2]) {
          Object.defineProperty(ev, 'keyCode', { value: m[2] });
          Object.defineProperty(ev, 'which', { value: m[2] });
        }
        tg.dispatchEvent(ev);
      } catch (e) {}
    };
    window.addEventListener('keydown', function (e) {
      if (e.isTrusted) dbg.kdReal = (dbg.kdReal || 0) + 1;
      dbg.tecla = [e.key, e.code || 'SEM-CODE', e.keyCode, e.isTrusted ? 'real' : 'sim', desc(e.target)].join('/');
      dbg.foco = desc(document.activeElement);
      try { spy.lk = { t: performance.now(), c: 'D' + e.code }; } catch (x) {}
      setTimeout(function () { dbg.teclaConsumida = e.defaultPrevented; }, 0);
    }, true);
    window.addEventListener('keyup', function (e) { try { spy.lk = { t: performance.now(), c: 'U' + e.code }; } catch (x) {} }, true);
    // Menu do app aberto: nenhuma tecla (real ou simulada) chega ao jogo — cobre o caso do site
    // re-chamar requestPointerLock enquanto o menu está na frente.
    ['keydown', 'keyup'].forEach(function (t) {
      window.addEventListener(t, function (e) {
        if (e.isTrusted && document.documentElement.getAttribute('data-ryzen-menu') === '1') e.stopImmediatePropagation();
      }, true);
    });

    var streamVideo = function () {
      var vs = document.querySelectorAll('video'), best = null;
      for (var i = 0; i < vs.length; i++) {
        var v = vs[i];
        if (v.videoWidth >= 320 && (!best || v.videoWidth * v.videoHeight > best.videoWidth * best.videoHeight)) best = v;
      }
      return best;
    };
    // Ao fechar o menu do app: se o jogo estava com o mouse/teclado travado antes, trava de novo na hora
    // (sem isso o teclado ficava morto até você clicar no vídeo).
    window.__ryzenRelock = function () {
      try {
        var el = relockEl; relockEl = null;
        if (!el || lockTarget() || !document.contains(el)) return;
        el.requestPointerLock();
      } catch (e) {}
    };
    // ---- 9c) Teclado e mouse como CONTROLE virtual (opcional: menu do jogo → "Teclado como controle") ----
    // O diagnóstico mostrou que o site recebe as teclas (no elemento certo, com o code certo) mas NÃO as envia ao
    // servidor: nenhum pacote de teclado sai pelo canal de entrada. Controle o site sempre envia, então o teclado
    // vira um Xbox virtual em navigator.getGamepads(). Com isso ligado o mouse também vira controle (analógico
    // direito + gatilhos), para o jogo não misturar mouse nativo com controle.
    //   WASD analógico esq. | setas direcional | Espaço A | Ctrl/C B | E/R X | Q/F Y | Z LB | X RB
    //   Shift L3 | V R3 | Tab View | Esc Start | Enter A | mouse → analógico dir. | clique esq. RT | clique dir. LT
    //   | clique do meio R3 | rolagem LB/RB
    var KP_BTN = { Space: 0, Enter: 0, ControlLeft: 1, KeyC: 1, KeyE: 2, KeyR: 2, KeyQ: 3, KeyF: 3, KeyZ: 4, KeyX: 5,
      Tab: 8, Escape: 9, ShiftLeft: 10, KeyV: 11, ArrowUp: 12, ArrowDown: 13, ArrowLeft: 14, ArrowRight: 15 };
    var KP_STICK = { KeyW: [1, -1], KeyS: [1, 1], KeyA: [0, -1], KeyD: [0, 1] };
    var KP_VIB = { type: 'dual-rumble', playEffect: function () { return Promise.resolve('complete'); }, reset: function () { return Promise.resolve('complete'); } };
    var kpMenu = function () { return document.documentElement.getAttribute('data-ryzen-menu') === '1'; };
    var kpReset = function () { KP.keys = {}; KP.bt = [0, 0, 0]; KP.mx = KP.my = 0; KP.wheel.up = KP.wheel.down = 0; };
    var kpKey = function (e) {
      if (!cfg.kbpad || !isGame() || kpMenu()) return;
      var c = e.code;
      if (!Object.prototype.hasOwnProperty.call(KP_BTN, c) && !Object.prototype.hasOwnProperty.call(KP_STICK, c)) return;
      KP.keys[c] = e.type === 'keydown' ? 1 : 0;
      e.preventDefault(); e.stopImmediatePropagation();
    };
    window.addEventListener('keydown', kpKey, true);
    window.addEventListener('keyup', kpKey, true);
    window.addEventListener('blur', kpReset);
    var oRelease = window.__ryzenKeysRelease;
    window.__ryzenKeysRelease = function () { try { kpReset(); } catch (e) {} try { if (oRelease) oRelease(); } catch (e) {} };

    window.__ryzenVPad = function () {
      if (!cfg.kbpad) return null;
      dbg.vpadPolls = (dbg.vpadPolls || 0) + 1;
      var b = [], ax = [0, 0, 0, 0], i, c;
      for (i = 0; i < 17; i++) b.push(0);
      if (!kpMenu()) {
        for (c in KP_BTN) if (KP.keys[c]) b[KP_BTN[c]] = 1;
        for (c in KP_STICK) if (KP.keys[c]) ax[KP_STICK[c][0]] += KP_STICK[c][1];
        if (KP.bt[0]) b[7] = 1;
        if (KP.bt[2]) b[6] = 1;
        if (KP.bt[1]) b[11] = 1;
        var now = performance.now();
        if (now < KP.wheel.down) b[5] = 1;
        if (now < KP.wheel.up) b[4] = 1;
        ax[2] = KP.ax2; ax[3] = KP.ay2;
      }
      var m = Math.sqrt(ax[0] * ax[0] + ax[1] * ax[1]);
      if (m > 1) { ax[0] /= m; ax[1] /= m; }
      return { id: 'Xbox 360 Controller (XInput STANDARD GAMEPAD)', index: 0, connected: true, mapping: 'standard',
        axes: ax, timestamp: performance.now(), vibrationActuator: KP_VIB, hapticActuators: [],
        buttons: b.map(function (v) { return { pressed: v > 0.5, touched: v > 0.5, value: v }; }) };
    };

    // movimento do mouse (acumulado) -> analógico direito, a cada ~16 ms
    setInterval(function () {
      if (!cfg.kbpad) { KP.ax2 = KP.ay2 = 0; KP.mx = KP.my = 0; return; }
      var k = (cfg.sens || 6) / 60;
      var f = function (d) { var v = Math.max(-1, Math.min(1, d * k)); return v === 0 ? 0 : (v > 0 ? 1 : -1) * (0.12 + 0.88 * Math.abs(v)); };
      if (KP.mx || KP.my) { KP.ax2 = f(KP.mx); KP.ay2 = f(KP.my); }
      else {   // parou: o valor cai rápido em vez de zerar de uma vez (o site lê a ~60 Hz e não perde movimentos curtos)
        KP.ax2 *= 0.35; KP.ay2 *= 0.35;
        if (Math.abs(KP.ax2) < 0.1) KP.ax2 = 0;
        if (Math.abs(KP.ay2) < 0.1) KP.ay2 = 0;
      }
      KP.mx = KP.my = 0;
    }, 16);

    // anuncia o controle ao site (ele só começa a ler controles depois do evento "gamepadconnected")
    var kpAnn = false, kpPath = '', kpPad = null;
    var kpEvt = function (type, pad) { try { var ev = new Event(type); ev.gamepad = pad; window.dispatchEvent(ev); } catch (e) {} };
    var kpConnect = function () {
      kpAnn = true;
      var go = function () {
        if (!cfg.kbpad) return;
        var p = window.__ryzenVPad(); if (!p) return;
        var a = rawPads ? (rawPads() || []) : [], vi = 0; while (vi < a.length && a[vi]) vi++;
        p.index = vi; kpPad = p; dbg.vpadAnn = (dbg.vpadAnn || 0) + 1;
        kpEvt('gamepadconnected', p);
      };
      go(); setTimeout(go, 1500); setTimeout(go, 5000);
    };
    window.__ryzenKbpadSync = function () {
      if (cfg.kbpad && !kpAnn) { kpConnect(); badge('Teclado como controle: ligado'); }
      else if (!cfg.kbpad && kpAnn) {
        kpAnn = false; kpReset();
        if (kpPad) { kpPad.connected = false; kpEvt('gamepaddisconnected', kpPad); }
        badge('Teclado como controle: desligado');
      }
    };
    setInterval(function () {
      if (cfg.kbpad && isGame()) { if (kpPath !== location.pathname) { kpPath = location.pathname; kpConnect(); } }
      else if (!isGame()) kpPath = '';
    }, 1000);

    document.addEventListener('mousedown', function (e) {
      try {
        if (!cfg.mouse || cfg.touch) return;                       // só no modo PC com mouse ligado
        if (e.button !== 0 || lockTarget() || e.isTrusted === false || !isMouse(e)) return;
        if (document.documentElement.getAttribute('data-ryzen-menu') === '1') return;   // menu do RyzenGx aberto
        if (!isGame()) return;
        var v = streamVideo(); if (!v) return;
        var vr = v.getBoundingClientRect();
        if (e.clientX < vr.left || e.clientX > vr.right || e.clientY < vr.top || e.clientY > vr.bottom) return;
        var t = e.target;
        if (t && t.closest) {
          var b = t.closest('button,a,input,select,textarea,[role="button"],[role="menuitem"],[role="dialog"]');
          if (b) { var br = b.getBoundingClientRect(); if (br.width * br.height < vr.width * vr.height * 0.4) return; }   // não rouba cliques de botões
        }
        var alvo = (lastReq && document.contains(lastReq)) ? lastReq : v;
        dbg.autoLock++;
        alvo.requestPointerLock();
      } catch (x) {}
    }, true);
  } catch (e) {}

  // ---- 9b) Modo Celular = só toque. Se houver um mouse/touchpad ligado ao aparelho, o site marca "mouse ativo" e
  //          passa para mouse e teclado (dicas Q/F no jogo) e deixa de reconhecer o toque. Eventos de MOUSE
  //          de verdade são barrados aqui; toque (e o clique que o toque gera) passa normal. ----
  if (cfg.touch) try {
    var BLK = ['mousemove', 'mousedown', 'mouseup', 'click', 'dblclick', 'contextmenu', 'wheel',
               'pointermove', 'pointerdown', 'pointerup', 'pointerover', 'pointerout', 'pointerenter', 'pointerleave', 'pointerrawupdate'];
    var blockMouse = function (e) {
      if (e.isTrusted === false) return;
      var m;
      if (e.type === 'wheel') m = true;
      else if (e.type.indexOf('pointer') === 0) m = e.pointerType === 'mouse';
      else m = !!(e.sourceCapabilities && e.sourceCapabilities.firesTouchEvents === false);
      if (m) { dbgBloq++; e.stopImmediatePropagation(); }
    };
    var dbgBloq = 0;
    window.__ryzenBloq = function () { return dbgBloq; };
    BLK.forEach(function (t) { window.addEventListener(t, blockMouse, { capture: true, passive: false }); });
  } catch (e) {}

  // ---- 8) Chamados pelo app (Flutter) ----
  window.__ryzenApply = function (c) {
    var was = cfg.fsr; failed = false;
    if (c) for (var k in c) cfg[k] = c[k];
    applyStretch();
    try { if (window.__ryzenKbpadSync) window.__ryzenKbpadSync(); } catch (e) {}
    if (!cfg.fsr && eng) detach();
    if (!cfg.fsr) badge('FSR desligado');
    else if (!was) badge('FSR ligado');
    else if (eng) badge('FSR: nitidez ' + ['desligada', 'leve', 'média', 'forte'][cfg.sharp | 0]);
    if (cfg.hide) { sweepCorner(); sweepLeft(); sweepBottom(); } else unghostAll();
  };
  window.__ryzenReport = function () {
    var W = window.innerWidth, H = window.innerHeight, pts = [], seen = [], out = [];
    for (var y = 6; y <= 110; y += 26) for (var x = 6; x <= 110; x += 26) pts.push([x, y]);
    for (var y2 = H - 8; y2 >= H - 150; y2 -= 22) for (var x2 = Math.round(W * 0.04); x2 < W; x2 += 70) pts.push([x2, y2]);
    for (var y3 = 4; y3 <= H * 0.65; y3 += 14) [3, 16, 32, 52, 80, 120, 170].forEach(function (xx) { pts.push([xx, y3]); });
    var list = [];
    pts.forEach(function (p) { try { list = list.concat([].slice.call(document.elementsFromPoint(p[0], p[1]))); } catch (e) {} });
    list = list.concat([].slice.call(document.querySelectorAll('[data-ryzen-ghost]')));
    out.push('RyzenGx diag | ' + location.href + ' | ' + W + 'x' + H + ' dpr' + window.devicePixelRatio +
      ' | touch=' + !!cfg.touch + ' hide=' + !!cfg.hide + ' maxTouchPoints=' + navigator.maxTouchPoints + ' | ' + navigator.userAgent);
    try {
      var ud = navigator.userAgentData;
      out.push('modo=' + (cfg.touch ? 'CELULAR (so toque)' : cfg.pad ? 'CONTROLE (gamepad)' : 'PC (mouse)') + ' | mouseBarrados=' + (window.__ryzenBloq ? window.__ryzenBloq() : 'n/a'));
      try { if (window.__ryzenDbg) window.__ryzenDbg.kbpad = !!cfg.kbpad; } catch (e) {}
      out.push('mouse | ' + JSON.stringify(window.__ryzenDbg || {}) + ' | travado=' + desc(lockEl) +
        ' | maxTouch=' + navigator.maxTouchPoints + ' TouchEvent=' + (typeof window.TouchEvent) + ' pointerFine=' + (window.matchMedia && window.matchMedia('(pointer: fine)').matches) + ' | platform=' + navigator.platform + ' uaData.mobile=' + (ud ? ud.mobile : '?') + ' uaData.platform=' + (ud ? ud.platform : '?'));
    } catch (e) {}
    try {
      var sp = window.__ryzenSpy || {};
      var env = {}; for (var L in (sp.envios || {})) if (/input|control/.test(L)) env[L] = sp.envios[L];
      out.push('canais | ' + JSON.stringify({ canais: sp.canais, envios: env }).slice(0, 1200));
      out.push('amostras | ' + JSON.stringify({ aposTecla: sp.amostras || [], aposMouse: sp.amostrasMouse || [], aposBotao: sp.amostrasBotao || [], basal: sp.basal || [] }));
      out.push('sitio | ' + JSON.stringify(sp.sitio || []));
      out.push('config | ' + JSON.stringify({ rede: sp.rede || [], campos: sp.cfg || [] }));
      out.push('espiao | ' + JSON.stringify(sp.ouvintes || {}).slice(0, 500));
    } catch (e) {}
    list.forEach(function (el) {
      if (seen.indexOf(el) >= 0 || out.length > 90) return;
      seen.push(el);
      var t = el.tagName; if (t === 'HTML' || t === 'BODY' || t === 'VIDEO' || t === 'CANVAS' || t === 'AUDIO') return;
      var r = el.getBoundingClientRect();
      out.push([t, 'id=' + (el.id || ''), 'class=' + String(el.getAttribute('class') || '').slice(0, 70),
        'aria=' + (el.getAttribute('aria-label') || ''), 'role=' + (el.getAttribute('role') || ''),
        'txt=' + txt(el).replace(/\s+/g, ' ').slice(0, 30),
        'rect=' + [r.left, r.top, r.width, r.height].map(Math.round).join(','),
        el.getAttribute('data-ryzen-ghost') ? 'ESCONDIDO' : ''].join(' | '));
    });
    return out.join('\n');
  };
  window.__ryzenHudToggle = function () { document.dispatchEvent(new Event('ryzen-hud')); };
})();
