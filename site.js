import { radio2d } from './radio2d.js?v=c086acf3';
import { TX15, BOXER } from './radios.js?v=c9acf992';

(() => {
  document.documentElement.classList.add('js');   // the back-to-top button waits for the scroll only with scripts on
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const wide = matchMedia('(min-width: 60rem)');
  const $ = (q) => document.querySelector(q), $$ = (q) => [...document.querySelectorAll(q)];
  const clamp = (x) => Math.min(1, Math.max(0, x));

  // ---- the story: one radio, its chapters. Video chapters play the simulator recording; still chapters show a
  // screenshot while the LEDs run a short scene. Desktop: the scroll drives the camera. Phone: swipe or let it play.
  const vid = $('#fly'), pic = $('#still'), radio = $('.radio'), cam = $('.cam'), story = $('.story');
  const lede = $('.lede'), chs = $$('.ch'), pp = $('.pp'), strip = $('.chapters');
  const segs = chs.map((c, k) => { const b = document.createElement('button'); b.setAttribute('aria-label', c.querySelector('h2').textContent); b.append(document.createElement('i')); b.onclick = () => go(chs[k]); return b; });
  $('.segs').replaceChildren(...segs);
  const anchors = [lede, ...chs];
  // desktop: a timeline down the left edge, a tick a chapter; the name shows on hover, a tap goes there
  const rail = document.createElement('nav'); rail.className = 'rail'; rail.setAttribute('aria-label', 'Chapters');
  const ticks = chs.map((c) => { const b = document.createElement('button'), n = document.createElement('span');
    n.textContent = c.querySelector('h2').textContent; b.append(n); b.onclick = () => go(c); return b; });
  rail.append(...ticks); document.body.append(rail);
  new IntersectionObserver(([e]) => rail.classList.toggle('in', e.isIntersecting), { rootMargin: '-40% 0px -40% 0px' }).observe($('.chapters'));
  // the widget's lights, TXled on, from its own light engine (arm state is always on)
  // [chip, TXled setting, state over time (s) or a holiday show]
  const BASE = 'v=1\non=1\nground=look\nair=look\n';
  const circle = (t) => ({ link: true, rud: 900 * Math.sin(t * 1.3), thr: 900 * Math.cos(t * 1.3), ail: 900 * Math.sin(t * 0.9 + 1), ele: 900 * Math.cos(t * 0.9 + 1) });
  const LOOKS = [
    ['Follow the sticks', BASE + 'd.effect=stick\nd.color=0,220,60\nd.bright=0.5\n', circle],
    ['F1 RPM', BASE + 'air=rpm\n', (t) => ({ link: true, armed: true, thr: -1024 + 2048 * (0.5 - 0.5 * Math.cos(t * 1.3)) })],
    ['Throttle heat', BASE + 'air=heat\n', (t) => ({ link: true, armed: true, thr: -100 + 900 * Math.sin(t * 0.8) })],
    ['Flight status', BASE + 'ground=status\n', (t) => ({ link: true, pack: 0.95 - 0.85 * ((t / 12) % 1), lq: 95 - 40 * ((t / 9) % 1) })],
    ['Breathe', BASE + 'd.effect=breathe\nd.color=0,80,255\nd.bright=0.5\n'],
    ['Gradient', BASE + 'd.effect=gradient\nd.color=255,0,160\nd.color2=0,80,255\nd.bright=0.5\n'],
    ['Police', BASE, null, 'police'], ['Christmas', BASE, null, 'xmas'], ['Hanukkah', BASE, null, 'hanukkah'], ['Birthday', BASE, null, 'birthday'], ['Halloween', BASE, null, 'halloween'],
  ];
  // the drawn radio, in the frame the screen and the camera are laid out on
  const r2 = radio2d(radio, TX15, { view: [0, 0, 1100, 1180] });
  r2.el.classList.add('flat');
  r2.screen({ src: 'media/s/switches.png' });
  const leds = radio.leds = window.QDLeds(radio, BASE);
  leds.onLed((i, r, g, b) => r2.led(i, r, g, b));
  // the hand on the radio, from the same state the lights get: sticks (mode 2), SA arms, SF (momentary) held for PREARM
  const SPOTS = { screen: ['screen'], leds: ['L', 'R', 'keys'], save: ['screen', 'keys'], arm: ['SA', 'SF', 'L', 'R'] };
  const label = (t) => r2.el.querySelector(`.lb[data-t="${t}"]`);
  let was = { a: false, f: false };
  const lit = new Map();
  const hot = (el) => { el.classList.add('hot'); clearTimeout(lit.get(el)); lit.set(el, setTimeout(() => el.classList.remove('hot'), 1600)); };
  const hand = (s) => {
    r2.state(s);
    const a = !!s.armed, f = !!(s.sf ?? s.prearm);
    if (a !== was.a) hot(label('SA'));
    if (f !== was.f) hot(label('SF'));
    was = { a, f };
  };
  const ledState = leds.state;
  leds.state = (s) => { ledState(s); hand(s); };
  const look = (t) => t < 6 ? 'idle' : t < 12.15 ? 'prearm' : t < 24.05 ? 'armed' : t < 29.85 ? 'lost' : 'idle';
  const scene = (t) => {
    const k = look(t), armed = k === 'armed' || k === 'lost';
    // a hover throttle in flight: the left ring's heat overlay fills with it
    return { link: k !== 'lost', armed, prearm: k === 'prearm', sf: t >= 6 && t < 12.6, failsafe: k === 'lost', thr: armed ? -420 + 160 * Math.sin(t * 1.7) : -1024 };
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
      const k = Math.floor(e / 3) % 4, o = LOOKS[[1, 0, 6, 2][k]];
      if (k !== lookK) { lookK = k; if (cur) mark(cur, o[0]); leds.act('theme'); leds.cfg(o[1]); leds.state({ link: true }); if (o[3]) leds.act('theme', o[3]); }
      if (o[2]) leds.state(o[2](e % 3));
    } },
  };
  let lookK = -1;
  // chapters with their own buttons: a look on the rings, or another screen; the story waits while you play
  const TRY = {
    tune: [{ n: 'Rates', shot: 'rates' }, { n: 'PIDs', shot: 'pids' }, { n: 'Try first', shot: 'tune-trying' }, { n: 'Rates type', shot: 'tune-convert' }],
  };
  let held = false, tryT = 0, pend = null, swapT = 0;
  // the screen picture changes like the LCD redrawing: a short dip, then the new screen fades in
  const screen = (src, alt) => {
    pic.alt = alt;
    if (pic.getAttribute('src') === src) return;
    clearTimeout(swapT);
    if (still || pic.hidden) { pic.src = src; return; }
    pic.parentElement.classList.add('swap');
    swapT = setTimeout(() => { pic.src = src; pic.decode().catch(() => {}).then(() => pic.parentElement.classList.remove('swap')); }, 90);
  };
  // the screen a chapter opens on is its first button's, so that one starts pressed; the looks chapter marks the look playing
  const mark = (c, name) => c.querySelectorAll('.tries button').forEach((b, j) => b.setAttribute('aria-pressed', name === undefined ? j === 0 : b.textContent === name));
  const tryOff = () => { clearInterval(tryT); held = false; leds.act('theme'); leds.cfg(BASE); $$('.tries button').forEach((b) => b.setAttribute('aria-pressed', 'false')); };
  chs.forEach((c) => {
    const k = c.dataset.try;
    if (!k) return;
    const row = document.createElement('div');
    row.className = 'views tries'; row.setAttribute('role', 'group'); row.setAttribute('aria-label', 'Try it on the radio');
    const lbl = document.createElement('span'); lbl.className = 'lbl'; lbl.textContent = 'Tap to see it on the radio';
    row.replaceChildren(lbl, ...TRY[k].map((o) => {
      const b = document.createElement('button'); b.className = 'chip'; b.textContent = o.n; b.setAttribute('aria-pressed', 'false');
      b.onclick = () => {
        if (cur !== c) { pend = b; go(c); return; }   // played once the story gets there
        tryOff(); held = true; clearInterval(timer); reset(); bar(1);
        row.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', x === b));
        if (o.shot) screen('media/s/' + o.shot + '.png', o.n);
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
    r2.focus(SPOTS[el.dataset.focus]);
    ticks.forEach((b, k) => { b.classList.toggle('on', k === i); b.classList.toggle('done', k < i); b.setAttribute('aria-current', k === i); });
    if (wide.matches) frame(zoomOf(el));                // a step to the chapter's framing, never half way
    segs.forEach((b, k) => { b.classList.toggle('on', k === i); b.classList.toggle('done', k < i); b.setAttribute('aria-current', k === i); b.style.removeProperty('--p'); });
    if (!wide.matches && !intro) frame(zoomOf(el));
    tryOff(); reset(); el0 = 0;
    if (el.dataset.try) mark(el);
    const src = el.dataset.shot;
    pic.hidden = !src;
    if (src) {
      screen(src, el.querySelector('h2').textContent);
      story.dataset.look = el.dataset.leds === 'lost' ? 'lost' : 'idle';
      leds.state(STILLS[el.dataset.leds].s || { link: true });
    } else {
      seg = { t: +el.dataset.t, e: +el.dataset.e };
      if (still) vid.currentTime = (seg.t + seg.e) / 2;
      else if (vid.currentTime < seg.t || vid.currentTime >= seg.e) vid.currentTime = seg.t;
    }
    bwShot();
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

  // desktop: the chapter nearest the middle leads; it hands over only well past half way (no flicker at the line)
  let ticking = false;
  const onScroll = () => {
    ticking = false;
    if (!wide.matches) return;
    const mid = innerHeight / 2;
    const c = anchors.map((a) => { const r = a.getBoundingClientRect(); return r.top + r.height / 2; });
    let i = 0;
    while (i < c.length - 2 && c[i + 1] <= mid) i++;
    const f = clamp((mid - c[i]) / (c[i + 1] - c[i]));
    anchors.forEach((a, k) => { a.style.opacity = 0.18 + 0.82 * (1 - clamp((Math.abs(c[k] - mid) - innerHeight * 0.08) / (innerHeight * 0.36))); });
    let pick = anchors[f < 0.5 ? i : i + 1];
    if ((cur === anchors[i] && f < 0.62) || (cur === anchors[i + 1] && f > 0.38)) pick = cur;
    show(pick);
  };
  // semi-locked: when the scrolling stops inside the story, the page glides to the nearest chapter (a new scroll wins)
  let idle = 0;
  const settle = () => {
    if (!wide.matches || !rail.classList.contains('in')) return;
    const mid = innerHeight / 2;
    let d = Infinity;
    chs.forEach((c) => { const r = c.getBoundingClientRect(), x = r.top + r.height / 2 - mid; if (Math.abs(x) < Math.abs(d)) d = x; });
    if (Math.abs(d) > 4 && Math.abs(d) < innerHeight * 0.45) scrollTo({ top: scrollY + d, behavior: still ? 'auto' : 'smooth' });
  };
  addEventListener('scroll', () => {
    if (!ticking) { ticking = true; requestAnimationFrame(onScroll); }
    clearTimeout(idle); idle = setTimeout(settle, 220);
  }, { passive: true });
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

  // colour or black-and-white: the same story on a 128x64 radio (drawn once asked for), the choice kept for the visit
  const pin = $('.pin'), bwr = $('.bwr'), bwnote = $('.bwnote'), kinds = $$('.kind button');
  let r2b = null;
  function bwShot() {
    if (!r2b || !pin.classList.contains('bw')) return;
    const k = cur && cur.dataset.bw;
    if (k) r2b.screen({ src: 'media/mono/' + k + '.png' });
    bwr.classList.toggle('near', !!k);              // in on the screen; the whole radio for the lights
    bwnote.textContent = cur && cur.dataset.leds === 'looks' ? 'The LED rings are on colour radios only.' : 'Untested on a real radio. Screens from its tests.';
  }
  const kind = (bw) => {
    if (bw && !r2b) { r2b = radio2d(bwr, BOXER); r2b.el.classList.add('flat'); }
    pin.classList.toggle('bw', bw); bwr.hidden = bwnote.hidden = !bw;
    kinds.forEach((b) => b.setAttribute('aria-pressed', (b.dataset.k === 'bw') === bw));
    try { sessionStorage.setItem('qd-kind', bw ? 'bw' : 'col'); } catch (e) {}
    bwShot();
  };
  kinds.forEach((b) => { b.onclick = () => kind(b.dataset.k === 'bw'); });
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
  try { if (sessionStorage.getItem('qd-kind') === 'bw') kind(true); } catch (e) {}
  // back to the top, once the story is behind you
  const top = $('.totop');
  addEventListener('scroll', () => top.classList.toggle('on', scrollY > innerHeight * 1.5), { passive: true });

  // ---- how it talks: a request goes up the link and the reply comes home, while the diagram is on screen
  const wire = $('#wire'), pkt = $('.pkt'), sts = $$('.st');
  const centre = (el) => { const a = el.querySelector('svg').getBoundingClientRect(), w = wire.getBoundingClientRect(); return [a.left - w.left + a.width / 2, a.top - w.top + a.height / 2]; };
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  let looping = false;
  const trip = async () => {
    while (looping) {
      for (const back of [false, true]) {
        const order = back ? [3, 2, 1, 0] : [0, 1, 2, 3], pts = order.map((k) => centre(sts[k]));
        const dur = [420, 760, 420], total = 1600;   // the air hop is the long one
        let at = 0;
        const kf = pts.map((p, k) => { const o = at / total; at += dur[k] || 0; return { transform: `translate(${p[0]}px, ${p[1]}px)`, offset: o, easing: 'cubic-bezier(.45,0,.25,1)' }; });
        pkt.classList.toggle('back', back); pkt.style.opacity = 1;
        await pkt.animate(kf, { duration: total, fill: 'forwards' }).finished.catch(() => {});
        sts[order[3]].classList.add('hit'); await wait(380); sts[order[3]].classList.remove('hit');
      }
      await wait(900);
    }
    pkt.style.opacity = 0;
  };
  if (!still) new IntersectionObserver(([e]) => { if (e.isIntersecting && !looping) { looping = true; trip(); } else if (!e.isIntersecting) looping = false; }, { threshold: 0.5 }).observe(wire);
})();
