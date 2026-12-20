// A radio drawn from a spec in one illustration style: light matte greys, the top edge as a strip so the shoulders show,
// a slight tilt for depth. The specs are in radios.js.
// radio2d(host, spec) -> { el, state(s), led(i, r, g, b), screen(img) }
const NS = 'http://www.w3.org/2000/svg';
const LEVER = [1, -0.5];
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
let uid = 0;                           // lever length: pointing away, tipped toward the pilot

const outline = (b, dy = 0, grow = 0) => {
  const x0 = b.x0 - grow, x1 = b.x1 + grow, t = b.top + dy - grow, bt = b.bottom + dy + grow, rt = b.rTop + grow, rb = b.rBottom + grow;
  return `M${x0 + rt} ${t}H${x1 - rt}A${rt} ${rt} 0 0 1 ${x1} ${t + rt}V${bt - rb}A${rb} ${rb} 0 0 1 ${x1 - rb} ${bt}H${x0 + rb}A${rb} ${rb} 0 0 1 ${x0} ${bt - rb}V${t + rt}A${rt} ${rt} 0 0 1 ${x0 + rt} ${t}Z`;
};

export function radio2d(host, spec) {
  const b = spec.body, top = spec.antenna ? spec.antenna.bar[2] - 10 : b.top - 60;
  const vx = Math.min(0, b.x0 - 30), vw = Math.max(1100, b.x1 + 30) - vx, vh = b.bottom + 40 - top;
  const parts = [];
  const P = (s) => parts.push(s);
  const lbl = (t, x, y, cls = '') => P(`<text class="lb ${cls}" x="${x}" y="${y}">${t}</text>`);

  P(`<defs>
    <linearGradient id="r2face" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="var(--r2-face-hi)"/><stop offset="1" stop-color="var(--r2-face)"/></linearGradient>
    <linearGradient id="r2top" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="var(--r2-top-hi)"/><stop offset="1" stop-color="var(--r2-top)"/></linearGradient>
    <linearGradient id="r2metal" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="var(--r2-metal-lo)"/><stop offset=".45" stop-color="var(--r2-metal-hi)"/><stop offset="1" stop-color="var(--r2-metal)"/></linearGradient>
    <radialGradient id="r2cap" cx=".4" cy=".35" r=".7"><stop offset="0" stop-color="var(--r2-cap-hi)"/><stop offset="1" stop-color="var(--r2-cap)"/></radialGradient>
    <filter id="r2sh" x="-20%" y="-20%" width="140%" height="160%"><feDropShadow dx="0" dy="3" stdDeviation="3" flood-color="#000" flood-opacity=".35"/></filter>
    <filter id="r2glow" x="-150%" y="-150%" width="400%" height="400%"><feGaussianBlur stdDeviation="7"/></filter>
    <filter id="r2floor"><feGaussianBlur stdDeviation="14"/></filter>
  </defs>`);
  // floor shadow, antenna, the top strip (the shoulders' surface), then the face
  P(`<ellipse cx="${(b.x0 + b.x1) / 2}" cy="${b.bottom + 14}" rx="${(b.x1 - b.x0) * 0.46}" ry="16" fill="#000" opacity=".55" filter="url(#r2floor)"/>`);
  if (spec.antenna) {
    const [p0, p1, pt, pb] = spec.antenna.post, [a0, a1, at, ab] = spec.antenna.bar;
    P(`<path d="M${p0 + 8} ${pt}H${p1 - 8}L${p1} ${pb}H${p0}Z" fill="var(--r2-ant)"/>`);
    P(`<rect x="${a0}" y="${at}" width="${a1 - a0}" height="${ab - at}" rx="${(ab - at) / 2}" fill="var(--r2-ant)"/><rect x="${a0 + 20}" y="${at + 6}" width="${a1 - a0 - 40}" height="6" rx="3" fill="var(--r2-ant-hi)" opacity=".5"/>`);
  }
  const shoulders = {};
  P(`<path d="${outline(b, -34)}" fill="url(#r2top)"/>`);
  Object.entries(spec.shoulders || {}).forEach(([n, x]) => {
    P(`<g class="sh" data-n="${n}"><rect class="cap" x="${x - 34}" y="${b.top - 40}" width="68" height="26" rx="9" fill="var(--r2-cap)" stroke="var(--r2-edge)" stroke-width="2"/></g>`);
    lbl(n, x, b.top - 50, 'up');
  });
  P(`<path d="${outline(b)}" fill="url(#r2face)" stroke="var(--r2-edge)" stroke-width="5"/>`);
  P(`<path d="${outline(b, 0, -10)}" fill="none" stroke="var(--r2-rim)" stroke-width="2" opacity=".5"/>`);

  // toggles: a nut, a steel lever pointing up (away); armed tips it toward you
  Object.entries(spec.toggles || {}).forEach(([n, [x, y, rot]]) => {
    P(`<g transform="translate(${x} ${y}) rotate(${rot})"><circle r="25" fill="var(--r2-well)"/><circle r="17" fill="url(#r2cap)"/><circle r="8" fill="url(#r2metal)"/>
      <g class="lever" data-n="${n}" filter="url(#r2sh)"><rect x="-6" y="-52" width="12" height="52" rx="6" fill="url(#r2metal)"/><circle cy="-52" r="9" fill="url(#r2metal)"/></g></g>`);
  });
  if (spec.dialBar) { const [x0, y0, x1, y1] = spec.dialBar; P(`<rect x="${x0}" y="${y0}" width="${x1 - x0}" height="${y1 - y0}" rx="${(y1 - y0) / 2}" fill="var(--r2-well)"/>`); }
  Object.values(spec.dials || {}).forEach(([x, y]) => P(`<circle cx="${x}" cy="${y}" r="25" fill="url(#r2cap)" stroke="var(--r2-edge)" stroke-width="2" stroke-dasharray="2 3" filter="url(#r2sh)"/>`));
  if (spec.speaker) { const [x, y, rx, ry] = spec.speaker; P(`<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="var(--r2-cap)"/><ellipse cx="${x}" cy="${y}" rx="${rx - 14}" ry="${ry - 11}" fill="var(--r2-well)"/>`); }

  // gimbals: the opening, its LED ring (milky until lit), the frame and the stick
  const sticks = [], leds = [];
  (spec.gimbals || []).forEach(([x, y]) => {
    P(`<g transform="translate(${x} ${y})"><circle r="128" fill="var(--r2-well)"/><circle r="116" fill="var(--r2-cap)"/>
      <rect x="-84" y="-62" width="168" height="124" rx="14" fill="var(--r2-frame)" filter="url(#r2sh)"/><rect x="-62" y="-40" width="124" height="80" rx="9" fill="var(--r2-well)"/>
      <g class="stick"><rect class="stem" x="-6" y="0" width="12" height="1" rx="5" fill="url(#r2metal)"/><g class="knob" filter="url(#r2sh)"><circle r="22" fill="url(#r2cap)"/><circle r="15" fill="none" stroke="var(--r2-edge)" stroke-width="3" stroke-dasharray="2 2"/></g></g></g>`);
    sticks.push(null);
  });
  if (spec.rings) spec.rings.list.forEach(({ g, first, at }) => {
    const [cx, cy] = spec.gimbals[g], R = spec.rings.r;
    for (let k = 0; k < 10; k++) {
      const a = at - k * 36, p = (d) => { const r = (a + d) * Math.PI / 180; return `${(cx + R * Math.cos(r)).toFixed(1)} ${(cy - R * Math.sin(r)).toFixed(1)}`; };
      const d = `M${p(16)} A${R} ${R} 0 0 1 ${p(-16)}`;
      P(`<g class="led" data-i="${first + k}"><path class="glow" d="${d}" filter="url(#r2glow)"/><path class="lit" d="${d}"/></g>`);
    }
  });
  if (spec.keys6) spec.keys6.xs.forEach((x, j) => P(`<g class="led key" data-i="${spec.keys6.first + j}"><circle class="glow" cx="${x}" cy="${spec.keys6.y}" r="14" filter="url(#r2glow)"/><circle class="lit" cx="${x}" cy="${spec.keys6.y}" r="13"/></g>`));
  (spec.keys6 ? spec.keys6.xs : []).forEach((x, j) => lbl(j + 1, x, spec.keys6.y - 24));

  if (spec.power) P(`<circle cx="${spec.power[0]}" cy="${spec.power[1]}" r="32" fill="url(#r2cap)" filter="url(#r2sh)"/><circle cx="${spec.power[0]}" cy="${spec.power[1]}" r="26" fill="none" stroke="var(--led-power)" stroke-width="3"/>`);
  (spec.trims || []).forEach(([x, y, o]) => {
    const [w, h] = o === 'v' ? [26, 60] : [60, 26];
    P(`<rect x="${x - w / 2}" y="${y - h / 2}" width="${w}" height="${h}" rx="9" fill="var(--r2-well)"/><rect x="${x - (o === 'v' ? 8 : 12)}" y="${y - (o === 'v' ? 12 : 8)}" width="${o === 'v' ? 16 : 24}" height="${o === 'v' ? 24 : 16}" rx="4" fill="url(#r2cap)"/>`);
  });
  if (spec.loop) P(`<ellipse cx="${spec.loop[0]}" cy="${spec.loop[1]}" rx="18" ry="13" fill="none" stroke="url(#r2metal)" stroke-width="6"/>`);
  Object.entries(spec.round || {}).forEach(([t, [x, y]]) => { P(`<circle cx="${x}" cy="${y}" r="30" fill="url(#r2cap)" filter="url(#r2sh)"/>`); lbl(t, x, y + 5, 'on'); });
  Object.entries(spec.pills || {}).forEach(([t, [x, y]]) => { P(`<rect x="${x - 43}" y="${y - 19}" width="86" height="38" rx="19" fill="url(#r2cap)" filter="url(#r2sh)"/>`); lbl(t, x, y + 5, 'on'); });
  if (spec.wheel) {
    const [x, y, l] = spec.wheel;
    P(`<rect x="${x - 30}" y="${y - l / 2}" width="60" height="${l}" rx="30" fill="var(--r2-well)"/>`);
    for (let k = -l / 2 + 40; k < l / 2 - 30; k += 12) P(`<rect x="${x - 20}" y="${y + k}" width="40" height="6" rx="2" fill="var(--r2-cap-hi)" opacity=".55"/>`);
  }
  (spec.labels || []).forEach(([t, x, y]) => { if (!(spec.shoulders && t in spec.shoulders)) lbl(t, x, y); });

  // the screen: bezel, then the picture (a live HTML layer for video sits on top when given one)
  const q = spec.screen;
  P(`<rect x="${q.x - q.w / 2}" y="${q.y - q.h / 2}" width="${q.w}" height="${q.h}" rx="14" fill="var(--r2-bezel)"/>`);
  P(`<rect class="scr" x="${q.x - q.lcd[0] / 2}" y="${q.y - q.lcd[1] / 2}" width="${q.lcd[0]}" height="${q.lcd[1]}" rx="4" fill="${q.mono || 'var(--r2-lcd)'}"/>`);
  if (q.mono) {
    const x = q.x - q.lcd[0] / 2 + 14, y = q.y - q.lcd[1] / 2;
    P(`<g class="mono"><text x="${x}" y="${y + 30}">My quad</text><text x="${x + q.lcd[0] - 90}" y="${y + 30}">00:00</text><rect x="${x}" y="${y + 40}" width="${q.lcd[0] - 28}" height="3"/><text x="${x}" y="${y + 74}">TX 7.9V</text><text x="${x}" y="${y + 104}">ELRS 250Hz</text></g>`);
  }
  P(`<image class="pic" x="${q.x - q.lcd[0] / 2}" y="${q.y - q.lcd[1] / 2}" width="${q.lcd[0]}" height="${q.lcd[1]}" preserveAspectRatio="xMidYMid slice"/>`);
  P(`<rect x="${q.x - q.w / 2 + 4}" y="${q.y - q.h / 2 + 4}" width="${q.w - 8}" height="${q.h * 0.42}" rx="12" fill="#fff" opacity=".04"/>`);

  const id = 'r2m' + uid++;
  P(`<mask id="${id}"><rect x="${vx - 400}" y="${top - 400}" width="${vw + 800}" height="${vh + 800}" fill="#fff"/><g class="holes" fill="#000" filter="url(#r2glow)"></g></mask>`);
  P(`<path class="dim" d="${outline(b, -17, 17)}" mask="url(#${id})"/>`);   // the radio's own shape, top strip included
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('viewBox', `${vx} ${top} ${vw} ${vh}`);
  svg.setAttribute('class', 'r2'); svg.setAttribute('role', 'img'); svg.setAttribute('aria-label', 'A drawing of a ' + spec.name);
  svg.innerHTML = parts.join('');
  host.append(svg);

  const $$ = (q) => [...svg.querySelectorAll(q)];
  const st = $$('.stick'), levers = Object.fromEntries($$('.lever').map((e) => [e.dataset.n, e])), sh = Object.fromEntries($$('.sh').map((e) => [e.dataset.n, e]));
  $$('.led').forEach((e) => { leds[+e.dataset.i] = e; });
  const T = 40;                                     // stick travel in drawing units
  const put = (g, x, y) => {
    g.querySelector('.knob').style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px)`;
    g.querySelector('.stem').style.transform = `rotate(${(Math.atan2(-x, y) * 180 / Math.PI).toFixed(1)}deg) scaleY(${Math.hypot(x, y).toFixed(1)})`;
  };
  const where = (n) => {
    const q = spec.screen, t = (spec.toggles || {})[n], d = (spec.dials || {})[n], k = { ...spec.round, ...spec.pills }[n];
    if (t) return [t[0], t[1] - 20, 62];
    if (spec.shoulders && n in spec.shoulders) return [spec.shoulders[n], b.top - 30, 58];
    if (d) return [d[0], d[1], 44];
    if (k) return [k[0], k[1], 50];
    if (n === 'L' || n === 'R') { const g = spec.gimbals[n === 'L' ? 0 : 1]; return [g[0], g[1], 158]; }
    if (n === 'screen') return [q.x, q.y, Math.max(q.w, q.h) / 2 + 16];
    return null;
  };
  const box0 = [vx, top, vw, vh];
  let box = box0.slice(), anim = 0;
  const setBox = () => svg.setAttribute('viewBox', box.map((v) => v.toFixed(1)).join(' '));
  return {
    el: svg, box: box0, where,
    // the window onto the drawing: a box around these parts at this aspect (w / h), or the whole radio; glides there
    frame(names, aspect, ms = 700) {
      let to = box0;
      if (names && names.length) {
        const ps = names.map(where).filter(Boolean);
        let x0 = Math.min(...ps.map((p) => p[0] - p[2])), x1 = Math.max(...ps.map((p) => p[0] + p[2]));
        let y0 = Math.min(...ps.map((p) => p[1] - p[2])), y1 = Math.max(...ps.map((p) => p[1] + p[2]));
        let w = x1 - x0, h = y1 - y0;
        if (aspect) { if (w / h < aspect) { const nw = h * aspect; x0 -= (nw - w) / 2; w = nw; } else { const nh = w / aspect; y0 -= (nh - h) / 2; h = nh; } }
        to = [x0, y0, w, h];
      }
      cancelAnimationFrame(anim);
      if (still || !ms) { box = to.slice(); setBox(); return; }
      const from = box.slice(), t0 = performance.now();
      const step = (now) => {
        const k = Math.min(1, (now - t0) / ms), e = 1 - Math.pow(1 - k, 3);
        box = from.map((v, i) => v + (to[i] - v) * e); setBox();
        if (k < 1) anim = requestAnimationFrame(step);
      };
      anim = requestAnimationFrame(step);
    },
    // light these parts, dim the rest (none: all lit)
    focus(names) {
      const ps = (names || []).map(where).filter(Boolean);
      svg.querySelector('.holes').innerHTML = ps.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}"/>`).join('');
      svg.classList.toggle('focusing', ps.length > 0);
    },
    // a part's position on the page, for labels drawn in HTML beside it
    point(n) {
      const p = where(n), m = svg.getScreenCTM(); if (!p || !m) return null;
      const pt = svg.createSVGPoint(); pt.x = p[0]; pt.y = p[1]; const o = pt.matrixTransform(m);
      return [o.x, o.y];
    },
    state(s) {
      const n = (v, d) => Math.max(-1, Math.min(1, (v ?? d) / 1024));
      if (st[0]) put(st[0], n(s.rud, 0) * T, -n(s.thr, -1024) * T);
      if (st[1]) put(st[1], n(s.ail, 0) * T, -n(s.ele, 0) * T);
      if (levers.SA) levers.SA.style.transform = `scaleY(${LEVER[s.armed ? 1 : 0]})`;
      if (sh.SF) sh.SF.classList.toggle('down', !!(s.sf ?? s.prearm));
    },
    led(i, r, g, bl) {
      const e = leds[i]; if (!e) return;
      const m = r < 0 ? 0 : Math.max(r, g, bl);
      if (m < 1) { e.style.removeProperty('--c'); e.classList.remove('on'); return; }
      const k = 255 / m;
      e.style.setProperty('--c', `rgb(${Math.round(r * k)} ${Math.round(g * k)} ${Math.round(bl * k)})`);
      e.style.setProperty('--o', Math.min(1, 1.6 * Math.pow(m / 255, 0.6)).toFixed(2));
      e.classList.add('on');
    },
    // an <img> (its src) becomes the screen
    screen(el) { svg.querySelector('.pic').setAttribute('href', el.currentSrc || el.src); },
    render() {},
  };
}
