// The radio's 26 LEDs, driven by the widget's own lights.lua (run in the page by Fengari), so the site shows
// exactly what the radio shows. QDLeds(radioEl) -> { state(s), cfg(text), act(what, arg) }; .ready resolves once loaded.
(() => {
  const NS = 'http://www.w3.org/2000/svg';
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  // TX15 (EdgeTX hw_defs tx15.json, as lights.lua): ids 0-9 right ring from 190°, 10-19 left ring from 10°, clockwise; 20-25 SW1-SW6
  const RINGS = [{ cx: 830, cy: 578, first: 0, at: 190 }, { cx: 270, cy: 578, first: 10, at: 10 }];
  const R = 134, N = 10;
  const arc = (cx, cy, a) => {
    const p = (d) => { const r = (a + d) * Math.PI / 180; return `${(cx + R * Math.cos(r)).toFixed(1)} ${(cy - R * Math.sin(r)).toFixed(1)}`; };
    return `M${p(18)} A${R} ${R} 0 0 1 ${p(-18)}`;
  };
  const radios = [];
  let lua = null;

  const GLUE = `
local js = require "js"
local W = js.global
local make = load(W.qdSrc, "=lights.lua")()
local L = {}
W.qdNew = function(_, id, cfg)
  local Lt = make({ set = function(i, r, g, b) W:qdLed(id, i, r or -1, g or 0, b or 0) end, apply = function() end })
  Lt.config(Lt.parse(cfg) or { on = true })
  L[id] = Lt
end
W.qdCfg = function(_, id, cfg) L[id].config(L[id].parse(cfg) or { on = true }) end
W.qdStep = function(_, id, now, o)
  L[id].step(now, { armed = o.armed, prearm = o.prearm, failsafe = o.failsafe, link = o.link, sim = o.sim,
    thr = o.thr, ail = o.ail, ele = o.ele, rud = o.rud, pack = o.pack, lq = o.lq, sats = o.sats, switches = {}, inUse = {} })
end
W.qdDo = function(_, id, what, a)
  local Lt = L[id]
  if what == "theme" then
    local look
    for _, t in ipairs(Lt.themes) do if t.name == a then look = t.disarmed end end
    if a == "police" then look = { effect = "police", color = { 255, 0, 0 }, bright = 0.4 } end
    Lt.preview(look)
  elseif what == "find" then Lt.find(a)
  elseif what == "loading" then Lt.loading(a)
  elseif what == "flash" then Lt.flash(a)
  elseif what == "hello" then Lt.hello(255, 200, 0)
  elseif what == "nav" then Lt.nav(true, a) end
end`;

  // LED value 0..255 a channel -> the colour at full and how bright it reads; a button handed back to the radio is off
  const paint = (el, r, g, b) => {
    const m = r < 0 ? 0 : Math.max(r, g, b);
    if (m < 1) { el.style.opacity = 0; return; }
    const k = 255 / m;
    el.style.setProperty('--c', `rgb(${Math.round(r * k)} ${Math.round(g * k)} ${Math.round(b * k)})`);
    el.style.opacity = Math.min(1, 1.6 * Math.pow(m / 255, 0.6));   // keeps the engine's fades visible, low levels still read
  };
  window.qdLed = (id, i, r, g, b) => { const L = radios[id]; if (!L) return; (L.leds[i] || []).forEach((el) => paint(el, r, g, b)); if (L.hook) L.hook(i, r, g, b); };

  const build = (radio) => {
    const svg = radio.querySelector('svg'), host = svg && svg.querySelector('.leds');
    if (!host) return [];   // a radio drawn another way (3D) takes the colours through onLed
    const glow = document.createElementNS(NS, 'g'), lit = document.createElementNS(NS, 'g');
    glow.setAttribute('class', 'glow'); glow.setAttribute('filter', host.dataset.filter);
    lit.setAttribute('class', 'lit');
    host.replaceChildren(glow, lit);
    const leds = [];
    RINGS.forEach((g) => {
      for (let k = 0; k < N; k++) {
        const d = arc(g.cx, g.cy, g.at - k * 36);
        leds[g.first + k] = [glow, lit].map((p) => { const e = document.createElementNS(NS, 'path'); e.setAttribute('d', d); p.append(e); return e; });
      }
    });
    const kg = svg.querySelectorAll('.keys .glow circle'), kl = svg.querySelectorAll('.keys > circle');
    for (let j = 0; j < 6; j++) leds[20 + j] = [kg[j], kl[j]];
    return leds;
  };

  const load = (src) => new Promise((ok, no) => { const s = document.createElement('script'); s.src = src; s.onload = ok; s.onerror = no; document.head.append(s); });
  const ready = Promise.all([load('vendor/fengari-web.js'), fetch('media/lights.lua?v=68d38b6e').then((r) => r.text())]).then(([, src]) => {
    window.qdSrc = src;
    fengari.load(GLUE)();
    lua = true;
  });
  const when = (f) => ready.then(f, () => {});   // no engine (offline, file://): the rings stay dim

  // reduced motion: one still frame per change, at a moment where every pattern is lit (2 s apart passes the 15 Hz gate)
  let frozen = 1000;
  const stillNow = () => (frozen += 2000);
  let ticking = false, manual = false;
  const loop = () => {
    const now = Math.floor(performance.now());
    if (manual) { ticking = false; return; }
    radios.forEach((L, id) => { if (L.on) window.qdStep(id, still ? stillNow() : now, L.s); });
    ticking = !still && radios.some((L) => L.on);
    if (ticking) requestAnimationFrame(loop);
  };
  const kick = () => { if (!ticking) { ticking = !still; requestAnimationFrame(loop); } };

  window.QDLeds = (radio, cfg = 'v=1\non=1\n') => {
    const id = radios.length, L = { leds: build(radio), s: {}, on: false };
    radios.push(L);
    ready.then(() => { window.qdNew(id, cfg); kick(); }, () => radio.classList.add('no-leds'));
    // only while on screen
    new IntersectionObserver(([e]) => { L.on = e.isIntersecting; if (L.on && lua) kick(); }).observe(radio);
    return {
      state(s) { L.s = s; if (lua) { if (still) window.qdStep(id, stillNow(), s); kick(); } },
      cfg(text) { when(() => { window.qdCfg(id, text); kick(); }); },
      act(what, arg) { when(() => { window.qdDo(id, what, arg); kick(); }); },
      // for recordings: draw the frame at a set time (ms), with the page clock stopped
      frame(now) { manual = true; window.qdStep(id, now, L.s); },
      // every LED as the engine sets it: (index 0-25, r, g, b 0-255; r < 0 = handed back to the radio)
      onLed(f) { L.hook = f; },
      ready,
    };
  };
})();
