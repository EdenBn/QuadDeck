(() => {
  document.documentElement.classList.add('js');   // the back-to-top button waits for the scroll only with scripts on
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const wide = matchMedia('(min-width: 60rem)');
  const $ = (q) => document.querySelector(q), $$ = (q) => [...document.querySelectorAll(q)];
  const clamp = (x) => Math.min(1, Math.max(0, x));
  const smooth = (x) => x * x * (3 - 2 * x);

  // ---- the story: one radio, its chapters. Video chapters play the simulator recording; still chapters show a
  // screenshot while the LEDs run a short scene. Desktop: the scroll drives the camera. Phone: swipe or let it play.
  const vid = $('#fly'), pic = $('#still'), radio = $('.radio'), cam = $('.cam'), story = $('.story');
  const lede = $('.lede'), chs = $$('.ch'), pp = $('.pp'), strip = $('.chapters');
  const segs = chs.map((c, k) => { const b = document.createElement('button'); b.setAttribute('aria-label', c.querySelector('h2').textContent); b.append(document.createElement('i')); b.onclick = () => go(chs[k]); return b; });
  $('.segs').replaceChildren(...segs);
  const anchors = [lede, ...chs];
  // the widget's lights, TXled on with the arm-state overlay, from its own light engine
  // [chip, TXled setting, state over time (s) or a holiday show]
  const BASE = 'v=1\non=1\nov.arm=1\n';
  const circle = (t) => ({ link: true, rud: 900 * Math.sin(t * 1.3), thr: 900 * Math.cos(t * 1.3), ail: 900 * Math.sin(t * 0.9 + 1), ele: 900 * Math.cos(t * 0.9 + 1) });
  const LOOKS = [
    ['Follow the sticks', BASE + 'd.effect=stick\nd.color=0,220,60\nd.bright=0.5\n', circle],
    ['Throttle heat', BASE, (t) => ({ link: true, armed: true, thr: -100 + 900 * Math.sin(t * 0.8) })],
    ['Pack and link', BASE + 'ov.gauge=1\n', (t) => ({ link: true, pack: 0.6 - 0.45 * ((t / 12) % 1), lq: 95 - 40 * ((t / 9) % 1) })],
    ['Breathe', BASE + 'd.effect=breathe\nd.color=0,80,255\nd.bright=0.5\n'],
    ['Gradient', BASE + 'd.effect=gradient\nd.color=255,0,160\nd.color2=0,80,255\nd.bright=0.5\n'],
    ['Police', BASE, null, 'police'], ['Christmas', BASE, null, 'xmas'], ['Hanukkah', BASE, null, 'hanukkah'], ['Birthday', BASE, null, 'birthday'], ['Halloween', BASE, null, 'halloween'],
  ];
  const SHOWS = LOOKS;
  const leds = radio.leds = window.QDLeds(radio, BASE);
  const look = (t) => t < 6 ? 'idle' : t < 12.15 ? 'prearm' : t < 24.05 ? 'armed' : t < 29.85 ? 'lost' : 'idle';
  const scene = (t) => {
    const k = look(t), armed = k === 'armed' || k === 'lost';
    // a hover throttle in flight: the left ring's heat overlay fills with it
    return { link: k !== 'lost', armed, prearm: k === 'prearm', failsafe: k === 'lost', thr: armed ? -420 + 160 * Math.sin(t * 1.7) : -1024 };
  };
  // still chapters: length in s, and what the lights do at e s in (`at` fires once as e passes it)
  const at = (e0, e, x) => e0 < x && e >= x;
  const STILLS = {
    hello: { d: 6, run: (e0, e) => { if (at(e0, e, 0.4) || at(e0, e, 3.4)) leds.act('hello'); } },
    save: { d: 7, run: (e0, e) => { if (e >= 1 && e < 4) leds.act('loading', (e - 1) / 3); if (at(e0, e, 4)) { leds.act('loading', false); leds.act('flash', true); } } },
    find: { d: 9, run: (e0, e) => leds.act('find', Math.min(1, e / 8)) },
    idle: { d: 6, run: () => {} },
    lost: { d: 6, run: () => {}, s: { armed: true, failsafe: true } },
    looks: { d: 12, run: (e0, e) => {
      const k = Math.floor(e / 3) % 4, o = LOOKS[[0, 1, 5, 6][k]];
      if (k !== lookK) { lookK = k; leds.act('theme'); leds.cfg(o[1]); leds.state({ link: true }); if (o[3]) leds.act('theme', o[3]); }
      if (o[2]) leds.state(o[2](e % 3));
    } },
  };
  let lookK = -1;
  // chapters with their own buttons: a look on the rings, or another screen; the story waits while you play
  const TRY = {
    looks: LOOKS.filter((o) => !['Breathe', 'Gradient', 'Birthday', 'Halloween'].includes(o[0])).map(([n, cfg, run, show]) => ({ n, cfg, run, show })),
    lihv: [{ n: 'The tip', shot: 'air75-lihv' }, { n: 'Change it', shot: 'air75-lihv-confirm' }],
    tune: [{ n: 'Rates', shot: 'rates' }, { n: 'PIDs', shot: 'pids' }, { n: 'Try first', shot: 'tune-trying' }, { n: 'Rates type', shot: 'tune-convert' }],
  };
  let held = false, tryT = 0, pend = null;
  const tryOff = () => { clearInterval(tryT); held = false; leds.act('theme'); leds.cfg(BASE); $$('.tries button').forEach((b) => b.setAttribute('aria-pressed', 'false')); };
  chs.forEach((c) => {
    const k = c.dataset.try;
    if (!k) return;
    const row = document.createElement('div');
    row.className = 'views tries'; row.setAttribute('role', 'group'); row.setAttribute('aria-label', 'Try it on the radio');
    row.replaceChildren(...TRY[k].map((o) => {
      const b = document.createElement('button'); b.className = 'chip'; b.textContent = o.n; b.setAttribute('aria-pressed', 'false');
      b.onclick = () => {
        if (cur !== c) { pend = b; go(c); return; }   // played once the story gets there
        tryOff(); held = true; clearInterval(timer); reset(); bar(1);
        row.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', x === b));
        if (o.shot) { pic.src = 'media/s/' + o.shot + '.png'; pic.alt = o.n; }
        if (o.cfg) { leds.cfg(o.cfg); leds.state({ link: true }); }
        if (o.show) leds.act('theme', o.show);
        if (o.run) { const t0 = performance.now(); const f = () => leds.state(o.run((performance.now() - t0) / 1000)); f(); if (!still) tryT = setInterval(f, 66); }
      };
      return b;
    }));
    c.append(row);
  });
  const reset = () => { leds.act('find'); leds.act('loading', false); lookK = -1; };
  let seg = null, cur = null, playing = !still, inView = false, intro = !still, el0 = 0, timer = 0;
  const zoomOf = (el) => el.dataset.zoom === 'screen' ? 1 : 0;
  const frame = (z) => { cam.style.transform = z ? `translateY(${-31.5 * z}%) scale(${1 + 1.1 * z})` : ''; };
  const bar = (f) => { const b = segs[chs.indexOf(cur)]; if (b) b.style.setProperty('--p', clamp(f)); };
  const media = () => {
    const S = cur && cur.dataset.leds;
    clearInterval(timer);
    if (held) return;
    if (S) {
      vid.pause();
      if (playing && inView && !still) {
        let t0 = performance.now() - el0 * 1000;
        timer = setInterval(() => {
          const e = (performance.now() - t0) / 1000, X = STILLS[S];
          X.run(el0, e); el0 = e; bar(e / X.d);
          if (e >= X.d) { if (!wide.matches && cur !== lede) return next(); reset(); el0 = 0; t0 = performance.now(); }
        }, 100);
      } else STILLS[S].run(0, still ? STILLS[S].d * 0.5 : el0);
    } else if (playing && inView && !still) vid.play().catch(() => {}); else vid.pause();
  };

  const show = (el) => {
    if (el === cur) return;
    cur = el;
    const i = chs.indexOf(el);
    chs.forEach((c) => c.classList.toggle('on', c === el));
    radio.dataset.focus = el.dataset.focus || '';
    segs.forEach((b, k) => { b.classList.toggle('on', k === i); b.classList.toggle('done', k < i); b.setAttribute('aria-current', k === i); b.style.removeProperty('--p'); });
    if (!wide.matches && !intro) frame(zoomOf(el));
    tryOff(); reset(); el0 = 0;
    const src = el.dataset.shot;
    pic.hidden = !src;
    if (src) {
      pic.src = src; pic.alt = el.querySelector('h2').textContent;
      story.dataset.look = el.dataset.leds === 'lost' ? 'lost' : 'idle';
      leds.state(STILLS[el.dataset.leds].s || { link: true });
    } else {
      seg = { t: +el.dataset.t, e: +el.dataset.e };
      if (still) vid.currentTime = (seg.t + seg.e) / 2;
      else if (vid.currentTime < seg.t || vid.currentTime >= seg.e) vid.currentTime = seg.t;
    }
    media();
    if (pend && el.contains(pend)) { const b = pend; pend = null; b.click(); }
  };
  const next = () => { const i = chs.indexOf(cur); go(chs[(i + 1) % chs.length]); };
  const go = (el) => {
    if (wide.matches) scrollTo({ top: scrollY + el.getBoundingClientRect().top - (innerHeight - el.offsetHeight) / 2, behavior: still ? 'auto' : 'smooth' });
    else strip.scrollTo({ left: el.offsetLeft - strip.offsetLeft, behavior: still ? 'auto' : 'smooth' });
  };

  vid.addEventListener('timeupdate', () => {
    if (!cur || cur.dataset.shot) return;
    const t = vid.currentTime;
    if (seg && cur !== lede) {
      if (t >= seg.e - 0.05) { if (!wide.matches && playing) return next(); vid.currentTime = seg.t; }
      else if (t < seg.t - 0.3) vid.currentTime = seg.t;
      bar((t - seg.t) / (seg.e - seg.t));
    }
    story.dataset.look = look(t);
    leds.state(scene(t));
  });

  // desktop: between chapters the camera eases from one framing to the next, held still near each chapter
  let ticking = false;
  const onScroll = () => {
    ticking = false;
    if (!wide.matches) return;
    const mid = innerHeight / 2;
    const c = anchors.map((a) => { const r = a.getBoundingClientRect(); return r.top + r.height / 2; });
    let i = 0;
    while (i < c.length - 2 && c[i + 1] <= mid) i++;
    const f = clamp((mid - c[i]) / (c[i + 1] - c[i]));
    const g = smooth(clamp((f - 0.3) / 0.4));
    const z0 = zoomOf(anchors[i]), z1 = zoomOf(anchors[i + 1]);
    frame(still ? (f < 0.5 ? z0 : z1) : z0 + (z1 - z0) * g);
    anchors.forEach((a, k) => { a.style.opacity = 0.18 + 0.82 * (1 - clamp((Math.abs(c[k] - mid) - innerHeight * 0.08) / (innerHeight * 0.36))); });
    show(anchors[f < 0.5 ? i : i + 1]);
  };
  addEventListener('scroll', () => { if (!ticking) { ticking = true; requestAnimationFrame(onScroll); } }, { passive: true });
  addEventListener('resize', onScroll);

  // phone: the chapter strip is a swipeable row
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (!wide.matches && e.isIntersecting) show(e.target); }), { root: strip, threshold: 0.6 });
  chs.forEach((c) => io.observe(c));
  const setup = () => {
    anchors.forEach((a) => { a.style.opacity = ''; });
    cur = null;
    if (wide.matches) onScroll(); else { frame(0); show(chs[Math.round(strip.scrollLeft / strip.clientWidth)] || chs[0]); }
  };
  wide.addEventListener('change', setup);

  const setPlay = (on) => {
    playing = on;
    pp.setAttribute('aria-label', on ? 'Pause' : 'Play'); pp.classList.toggle('paused', !on);
    media();
  };
  pp.onclick = () => setPlay(!playing);
  // play only while the radio is on screen
  new IntersectionObserver(([e]) => {
    inView = e.isIntersecting;
    media();
    // phone: the whole radio first, then the camera moves in
    if (inView && intro) setTimeout(() => { intro = false; if (!wide.matches && cur) frame(zoomOf(cur)); }, 1100);
  }, { threshold: 0.6 }).observe(cam.parentElement);
  setPlay(playing);
  setup();
  // back to the top, once the story is behind you
  const top = $('.totop');
  addEventListener('scroll', () => top.classList.toggle('on', scrollY > innerHeight * 1.5), { passive: true });

  // ---- try it: a second radio; the tab bar on its screen is live, and each view sets its lights as the radio would
  // [chip, screenshot, caption, lights]: lights is a state, or find / lights (the TXled shows) / save.
  // Each view on the quad it suits: GPS and long range on the 7", amps and 6S on the 5", the rest on the whoop.
  const V = {
    FLY: [['Pre-flight', 'lr7-preflight', 'A check before the first arm: pack, GPS and link. The rings breathe amber.', 'prearm'], ['Won’t arm', 'throttle', 'The arming flag in plain words, with the fix.', 'idle'],
      ['Armed', 'apex5-armed', 'Link, battery, amps and time left. The left ring fills with throttle.', 'armed'], ['Link lost', 'lr7-lost', 'The last values and where it was. The rings blink red.', 'lost'], ['Summary', 'apex5-summary', 'What the pack did, and what to change.', 'idle']],
    TUNE: [['Tiles', 'tune', 'Rates, PIDs, filters, profiles, and a history to undo any change.', 'idle'], ['Rates', 'rates', 'Betaflight’s rates, with the curve. Save asks first; the buttons show it saving.', 'save'],
      ['PIDs', 'pids', 'The PID sliders from Betaflight; 1.00 is the default.', 'idle'], ['Try first', 'tune-trying', 'Fly new values for a pack before saving them, then keep them or go back.', 'idle'],
      ['Rates type', 'tune-convert', 'Change the rates type and keep the same feel.', 'idle']],
    LINK: [['Link', 'lr7-link', 'How much further before the link fails.', 'idle'], ['Presets', 'link-presets', 'ELRS settings for racing, freestyle or long range, or your own for each quad.', 'idle'], ['VTX', 'link-vtx', 'Band, channel and power of an analog VTX, from the radio.', 'idle'], ['Find my quad', 'find', 'Walk, and the rings tick faster as you get closer.', 'find']],
    SWITCH: [['Modes', 'switches', 'Each Betaflight mode, its switch, and whether it is on now.', 'idle'], ['Simulator', 'sim', 'Fly a sim wirelessly, with your quads’ rates.', 'idle']],
    CRAFT: [['Tiles', 'craft', 'This quad, its packs, logs, lights and settings.', 'idle'], ['This quad', 'lr7-quad', 'Recognised by its flight controller, with what changed since last time.', 'idle'],
      ['Logs', 'logs', 'Every pack: time, lowest volts and link.', 'idle'], ['LiHV', 'air75-lihv', 'A full 1S LiHV counts as 2S in Betaflight and warns at once. One tap sets it right.', 'idle'], ['Change it', 'air75-lihv-confirm', 'What changes, before anything is written.', 'idle'], ['Trends', 'craft-trends', 'Hover and pack capacity over weeks: worn props, ageing packs.', 'idle'], ['TXled', 'lights', 'The rings and the six buttons, your way. Tap a look below.', 'lights'], ['PIT mode', 'pit', 'Video PIT mode on a switch, tested before use.', 'idle']],
  };
  let lt = 0;
  const STATES = { idle: { link: true }, prearm: { link: true, prearm: true }, armed: { link: true, armed: true, thr: -300 }, lost: { armed: true, failsafe: true } };
  const xr = $('.xcam .radio'), xcam = $('.xcam .cam'), shot = $('#xshot'), xcap = $('#xcap'), views = $('#views'), shows = $('#shows');
  const xl = window.QDLeds(xr, 'v=1\non=1\nov.arm=1\n');
  const tabs = $$('.tabs [role=tab]');
  let xt = 0, tabNow = 'TUNE';
  const lights = (k) => {
    clearInterval(xt); clearInterval(lt); xl.act('find'); xl.act('loading', false); xl.act('theme'); xl.cfg(BASE);
    shows.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', 'false'));
    shows.hidden = k !== 'lights';
    xl.state(STATES[k] || STATES.idle);
    xcam.classList.toggle('near', !['prearm', 'armed', 'lost', 'find', 'lights'].includes(k));
    if (still) return;
    let e = 0;
    if (k === 'find') xt = setInterval(() => { e = (e + 0.1) % 9; xl.act('find', Math.min(1, e / 8)); }, 100);
    if (k === 'save') xt = setInterval(() => { e = (e + 0.1) % 7; if (e >= 1 && e < 4) xl.act('loading', (e - 1) / 3); if (e >= 4 && e < 4.1) { xl.act('loading', false); xl.act('flash', true); } }, 100);
  };
  const view = (v, btn) => {
    shot.src = 'media/s/' + v[1] + '.png'; shot.alt = v[2]; xcap.textContent = v[2];
    views.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', b === btn));
    lights(v[3]);
  };
  const tab = (name) => {
    const d = Object.keys(V).indexOf(name) - Object.keys(V).indexOf(tabNow);
    tabNow = name;
    tabs.forEach((b) => b.setAttribute('aria-selected', b.dataset.tab === name));
    const list = V[name];
    views.replaceChildren(...list.map((v) => { const b = document.createElement('button'); b.className = 'chip'; b.textContent = v[0]; b.onclick = () => view(v, b); return b; }));
    view(list[0], views.firstChild);
    if (d) xl.act('nav', d < 0 ? -1 : 1);   // the radio's page sweep, left to right
  };
  shows.replaceChildren(...SHOWS.map(([n, cfg, run, show]) => { const b = document.createElement('button'); b.className = 'chip'; b.textContent = n; b.setAttribute('aria-pressed', 'false');
    b.onclick = () => {
      const on = b.getAttribute('aria-pressed') !== 'true';
      shows.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', x === b && on));
      clearInterval(lt); xl.act('theme'); xl.cfg(on ? cfg : BASE); xl.state(STATES.idle);
      if (!on) return;
      if (show) xl.act('theme', show);
      if (run) { const t0 = performance.now(); const f = () => xl.state(run((performance.now() - t0) / 1000)); f(); if (!still) lt = setInterval(f, 66); }
    }; return b; }));
  tabs.forEach((b, i) => {
    b.onclick = () => tab(b.dataset.tab);
    b.onkeydown = (e) => { const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { const n = tabs[(i + d + tabs.length) % tabs.length]; n.focus(); tab(n.dataset.tab); } };
  });
  tab('TUNE');
  Object.values(V).flat().forEach((v) => { new Image().src = 'media/s/' + v[1] + '.png'; });

  // ---- how it talks: each step is a round trip; the packet walks the four stations, the frame shows what it carries
  // (MSP numbers and frame types as in the widget's msp.lua and tune.lua)
  const RUNS = {
    read: [
      { h: 'Ask', p: 'MSP 111, the rates, inside a CRSF frame, up the link.',
        legs: [['0x7A', 'request', '111', 'read the rates'], ['0x7B', 'reply, in chunks', '111', 'the rates']] },
      { h: 'Show', p: 'The reply rides home on ELRS telemetry. Nothing on the quad changed.', legs: [] },
    ],
    save: [
      { h: 'Confirm', p: 'You check the change on the radio. The old values go to a backup on the SD card.', legs: [] },
      { h: 'Disarmed?', p: 'Asked right before writing. Armed means nothing is sent.',
        legs: [['0x7A', 'request', '150', 'armed?'], ['0x7B', 'reply', '150', 'disarmed']] },
      { h: 'Write', p: 'In small frames, each sent only while the quad is still disarmed.',
        legs: [['0x7C', 'write, in small frames', '204', 'the new rates'], ['0x7B', 'reply', '204', 'done']] },
      { h: 'Save', p: 'Betaflight stores it, so it stays after a power cycle.',
        legs: [['0x7C', 'write', '250', 'save to memory'], ['0x7B', 'reply', '250', 'saved']] },
      { h: 'Check', p: 'The rates are read back and compared byte by byte.',
        legs: [['0x7A', 'request', '111', 'read back'], ['0x7B', 'reply', '111', 'same bytes: saved and checked']] },
    ],
  };
  const wire = $('#wire'), pkt = $('.pkt'), sts = $$('.st'), seq = $('#seq');
  const F = { type: $('#ftype'), dir: $('#fdir'), cmd: $('#fcmd'), what: $('#fwhat') };
  const runTabs = $$('.seg [role=tab]');
  let run = 'read', token = 0, started = false;
  const centre = (el) => { const a = el.querySelector('svg').getBoundingClientRect(), w = wire.getBoundingClientRect(); return [a.left - w.left + a.width / 2, a.top - w.top + a.height / 2]; };
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const setFrame = (l) => { F.type.textContent = l[0]; F.dir.textContent = l[1]; F.cmd.textContent = l[2]; F.what.textContent = l[3]; const bk = l[0] === '0x7B'; pkt.classList.toggle('back', bk); $('#frame').classList.toggle('back', bk); };
  const leg = async (l, my) => {
    setFrame(l);
    const back = l[0] === '0x7B', order = back ? [3, 2, 1, 0] : [0, 1, 2, 3];
    const pts = order.map((k) => centre(sts[k]));
    if (still) { sts[order[3]].classList.add('hit'); await wait(900); sts[order[3]].classList.remove('hit'); return; }
    pkt.style.opacity = 1;
    // the air hop is the long one
    const dur = [420, 760, 420], total = dur.reduce((a, b) => a + b);
    let at = 0;
    const kf = pts.map((p, k) => { const o = at / total; at += dur[k] || 0; return { transform: `translate(${p[0]}px, ${p[1]}px)`, offset: o, easing: 'cubic-bezier(.45,0,.25,1)' }; });
    await pkt.animate(kf, { duration: total, fill: 'forwards' }).finished.catch(() => {});
    if (my !== token) return;
    sts[order[3]].classList.add('hit'); await wait(380); sts[order[3]].classList.remove('hit');
  };
  const play = async (from = 0) => {
    const my = ++token, steps = RUNS[run];
    for (let k = from; k < steps.length; k++) {
      if (my !== token) return;
      seq.querySelectorAll('li').forEach((li, j) => { li.classList.toggle('on', j === k); li.classList.toggle('done', j < k); });
      const s = steps[k];
      if (!s.legs.length) { pkt.style.opacity = 0; sts[0].classList.add('hit'); await wait(1600); sts[0].classList.remove('hit'); continue; }
      for (const l of s.legs) { if (my !== token) return; await leg(l, my); }
      await wait(500);
    }
    if (my === token) { pkt.style.opacity = 0; seq.querySelectorAll('li').forEach((li) => li.classList.remove('on')); }
  };
  const load = (name, go = true) => {
    run = name;
    runTabs.forEach((b) => b.setAttribute('aria-selected', b.dataset.run === name));
    seq.replaceChildren(...RUNS[name].map((s, k) => {
      const li = document.createElement('li'), b = document.createElement('button');
      b.innerHTML = `<b>${s.h}</b><span>${s.p}</span>`; b.onclick = () => play(k);
      li.append(b); return li;
    }));
    const first = RUNS[name].find((s) => s.legs.length); setFrame(first.legs[0]);
    if (go) play();
  };
  runTabs.forEach((b) => { b.onclick = () => load(b.dataset.run); });
  new IntersectionObserver(([e]) => { if (e.isIntersecting && !started) { started = true; play(); } }, { threshold: 0.5 }).observe(wire);
  load('read', false);
})();
