(() => {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const wide = matchMedia('(min-width: 60rem)');
  const $ = (q) => document.querySelector(q), $$ = (q) => [...document.querySelectorAll(q)];
  const clamp = (x) => Math.min(1, Math.max(0, x));
  const smooth = (x) => x * x * (3 - 2 * x);

  // ---- the story: one radio, five chapters. Desktop: the scroll drives the camera. Phone: swipe or let it play.
  const vid = $('#fly'), radio = $('.radio'), cam = $('.cam'), story = $('.story');
  const lede = $('.lede'), chs = $$('.ch'), segs = $$('.segs button'), pp = $('.pp'), strip = $('.chapters');
  const anchors = [lede, ...chs];
  // the rings follow the screen: the widget's default lights in each scene
  const look = (t) => t < 6 ? 'idle' : t < 12.15 ? 'prearm' : t < 24.05 ? 'armed' : t < 29.85 ? 'lost' : 'idle';
  let seg = null, cur = null, playing = !still, inView = false, intro = !still;
  const zoomOf = (el) => el.dataset.zoom === 'screen' ? 1 : 0;
  const frame = (z) => { cam.style.transform = z ? `translateY(${-31.5 * z}%) scale(${1 + 1.1 * z})` : ''; };

  const show = (el) => {
    if (el === cur) return;
    cur = el;
    const i = chs.indexOf(el);
    chs.forEach((c) => c.classList.toggle('on', c === el));
    segs.forEach((b, k) => { b.classList.toggle('on', k === i); b.classList.toggle('done', k < i); b.setAttribute('aria-current', k === i); });
    seg = { t: +el.dataset.t, e: +el.dataset.e };
    if (!wide.matches && !intro) frame(zoomOf(el));
    if (still) { vid.currentTime = (seg.t + seg.e) / 2; return; }
    if (vid.currentTime < seg.t || vid.currentTime >= seg.e) vid.currentTime = seg.t;
    if (playing && inView) vid.play().catch(() => {});
  };
  const next = () => { const i = chs.indexOf(cur); go(chs[(i + 1) % chs.length]); };
  const go = (el) => {
    if (wide.matches) scrollTo({ top: scrollY + el.getBoundingClientRect().top - (innerHeight - el.offsetHeight) / 2, behavior: still ? 'auto' : 'smooth' });
    else strip.scrollTo({ left: el.offsetLeft - strip.offsetLeft, behavior: still ? 'auto' : 'smooth' });
  };

  vid.addEventListener('timeupdate', () => {
    if (seg) {
      const t = vid.currentTime;
      if (t >= seg.e - 0.05) { if (!wide.matches && playing && cur !== lede) return next(); vid.currentTime = seg.t; }
      else if (t < seg.t - 0.3) vid.currentTime = seg.t;
      const b = segs[chs.indexOf(cur)];
      if (b) b.style.setProperty('--p', clamp((t - seg.t) / (seg.e - seg.t)));
    }
    radio.dataset.look = story.dataset.look = look(vid.currentTime);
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

  segs.forEach((b, k) => { b.onclick = () => go(chs[k]); });
  const setPlay = (on) => {
    playing = on;
    pp.setAttribute('aria-label', on ? 'Pause' : 'Play'); pp.classList.toggle('paused', !on);
    if (on && inView) vid.play().catch(() => {}); else vid.pause();
  };
  pp.onclick = () => setPlay(!playing);
  // play only while the radio is on screen
  new IntersectionObserver(([e]) => {
    inView = e.isIntersecting;
    if (inView && playing) vid.play().catch(() => {}); else vid.pause();
    // phone: the whole radio first, then the camera moves in
    if (inView && intro) setTimeout(() => { intro = false; if (!wide.matches && cur) frame(zoomOf(cur)); }, 1100);
  }, { threshold: 0.6 }).observe(cam.parentElement);
  setPlay(playing);
  setup();

  // ---- the page explorer: the tab bar on the screen is live
  const V = {
    FLY: [['Pre-flight', 'prearm', 'A pre-flight check, and the next step to arm.'], ['Won’t arm', 'throttle', 'The arming flag in plain words, with the fix.'],
      ['Armed', 'armed', 'Sticks, link, battery and time left.'], ['Link lost', 'lost', 'The last values and the last GPS fix stay.'], ['Summary', 'summary', 'What the pack did, and what to change.']],
    TUNE: [['Tiles', 'tune', 'Rates, PIDs, filters, profiles, and a history to undo any change.'], ['Rates', 'rates', 'Betaflight’s rates, with the curve. Save asks first, then checks.'],
      ['PIDs', 'pids', 'The PID sliders from Betaflight; 1.00 is the default.']],
    LINK: [['Link', 'link', 'Link margin: how much further before the link fails. ELRS settings and VTX.'], ['Find my quad', 'find', 'Path loss as you walk: lower is closer, with a beep.']],
    SWITCH: [['Modes', 'switches', 'Each Betaflight mode, its switch, and whether it is on now.'], ['Simulator', 'sim', 'Fly a sim wirelessly, with your quads’ rates.']],
    CRAFT: [['Tiles', 'craft', 'This quad, its packs, logs, lights and settings.'], ['This quad', 'quad', 'Recognised by its flight controller, with what changed since last time.'],
      ['Logs', 'logs', 'Every pack: time, lowest volts and link.'], ['TXled', 'lights', 'The gimbal rings and buttons, by state.'], ['PIT mode', 'pit', 'Digital VTX PIT mode on a switch, tested before use.']],
  };
  const shot = $('#xshot'), xcap = $('#xcap'), views = $('#views');
  const tabs = $$('.tabs [role=tab]');
  const view = (v, btn) => {
    shot.src = 'media/s/' + v[1] + '.png'; shot.alt = v[2]; xcap.textContent = v[2];
    views.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', b === btn));
  };
  const tab = (name) => {
    tabs.forEach((b) => b.setAttribute('aria-selected', b.dataset.tab === name));
    views.replaceChildren(...V[name].map((v) => { const b = document.createElement('button'); b.className = 'chip'; b.textContent = v[0]; b.onclick = () => view(v, b); return b; }));
    view(V[name][0], views.firstChild);
  };
  tabs.forEach((b, i) => {
    b.onclick = () => tab(b.dataset.tab);
    b.onkeydown = (e) => { const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { const n = tabs[(i + d + tabs.length) % tabs.length]; n.focus(); tab(n.dataset.tab); } };
  });
  Object.values(V).flat().forEach((v) => { new Image().src = 'media/s/' + v[1] + '.png'; });
  tab('TUNE');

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
