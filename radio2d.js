// A radio drawn from a spec in one illustration style: matte grey lit from the upper left (lit edges, deep pockets,
// steel levers), the top edge as a strip so the shoulders show, a slight tilt for depth. The specs are in radios.js.
// radio2d(host, spec) -> { el, state(s), led(i, r, g, b), screen(img) }
const NS = 'http://www.w3.org/2000/svg';
const LEVER = [1, -0.5];
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
let uid = 0;                           // lever length: pointing away, tipped toward the pilot

const outline = (b, dy = 0, grow = 0) => {
  const x0 = b.x0 - grow, x1 = b.x1 + grow, t = b.top + dy - grow, bt = b.bottom + dy + grow, rt = b.rTop + grow, ry = (b.ryTop ?? b.rTop) + grow, rb = b.rBottom + grow;   // top corners may be oval
  return `M${x0 + rt} ${t}H${x1 - rt}A${rt} ${ry} 0 0 1 ${x1} ${t + ry}V${bt - rb}A${rb} ${rb} 0 0 1 ${x1 - rb} ${bt}H${x0 + rb}A${rb} ${rb} 0 0 1 ${x0} ${bt - rb}V${t + ry}A${rt} ${ry} 0 0 1 ${x0 + rt} ${t}Z`;
};

export function radio2d(host, spec, opts = {}) {
  const b = spec.body, top = spec.antenna ? spec.antenna.bar[2] - 10 : b.top - 60;
  const vx = Math.min(0, b.x0 - 30), vw = Math.max(1100, b.x1 + 30) - vx, vh = b.bottom + 40 - top;
  const parts = [];
  const P = (s) => parts.push(s);
  const lbl = (t, x, y, cls = '') => P(`<text class="lb ${cls}" data-t="${t}" x="${x}" y="${y}">${t}</text>`);

  const id = 'r2m' + uid++;
  const hex = (r) => [0, 1, 2, 3, 4, 5].map((k) => `${(r * Math.cos(k * Math.PI / 3 + Math.PI / 6)).toFixed(1)},${(r * Math.sin(k * Math.PI / 3 + Math.PI / 6)).toFixed(1)}`).join(' ');
  const stop = (o, c, a = 1) => `<stop offset="${o}" style="stop-color:var(--r2-${c});stop-opacity:${a}"/>`;
  // light comes from the upper left: raised parts get a lit edge and cast a shadow down-right, recesses fill with shade from the top
  P(`<defs>
    <linearGradient id="r2face" x1="0" y1="0" x2="0" y2="1">${stop(0, 'face-hi')}${stop(0.55, 'face')}${stop(1, 'face-lo')}</linearGradient>
    <radialGradient id="r2sheen" cx=".26" cy=".06" r=".95">${stop(0, 'light', 0.16)}${stop(0.6, 'light', 0)}</radialGradient>
    <linearGradient id="r2top" x1="0" y1="0" x2="0" y2="1">${stop(0, 'top-hi')}${stop(1, 'top')}</linearGradient>
    <linearGradient id="r2chrome" x1="0" y1="0" x2="1" y2="0">${stop(0, 'metal-lo')}${stop(0.28, 'metal-hi')}${stop(0.5, 'metal')}${stop(0.74, 'metal-lo')}${stop(0.9, 'metal-hi')}${stop(1, 'metal')}</linearGradient>
    <radialGradient id="r2ball" cx=".36" cy=".3" r=".75">${stop(0, 'metal-hi')}${stop(0.55, 'metal')}${stop(1, 'metal-lo')}</radialGradient>
    <radialGradient id="r2cap" cx=".4" cy=".3" r=".8">${stop(0, 'cap-hi')}${stop(1, 'cap')}</radialGradient>
    <linearGradient id="r2btn" x1="0" y1="0" x2="0" y2="1">${stop(0, 'cap-hi')}${stop(0.5, 'cap')}${stop(1, 'cap-lo')}</linearGradient>
    <linearGradient id="r2plate" x1="0" y1="0" x2=".35" y2="1">${stop(0, 'plate-hi')}${stop(0.6, 'plate')}${stop(1, 'plate-lo')}</linearGradient>
    <linearGradient id="r2part" x1="0" y1="0" x2="0" y2="1">${stop(0, 'part-hi')}${stop(0.5, 'part')}${stop(1, 'part-lo')}</linearGradient>
    <radialGradient id="r2partr" cx=".4" cy=".3" r=".8">${stop(0, 'part-hi')}${stop(1, 'part-lo')}</radialGradient>
    <linearGradient id="r2drum" x1="0" y1="0" x2="1" y2="0">${stop(0, 'part-lo')}${stop(0.32, 'part')}${stop(0.48, 'part-hi')}${stop(0.66, 'part')}${stop(1, 'part-lo')}</linearGradient>
    <linearGradient id="r2ends" x1="0" y1="0" x2="0" y2="1">${stop(0, 'edge', 0.9)}${stop(0.2, 'edge', 0)}${stop(0.8, 'edge', 0)}${stop(1, 'edge', 0.9)}</linearGradient>
    <linearGradient id="r2glass" x1="0" y1="0" x2="1" y2="1">${stop(0, 'light', 0.11)}${stop(0.45, 'light', 0.03)}${stop(0.46, 'light', 0)}</linearGradient>
    <radialGradient id="r2dome" cx=".35" cy=".28" r=".7">${stop(0, 'light', 0.4)}${stop(0.7, 'light', 0)}</radialGradient>
    <pattern id="r2mesh" width="9" height="9" patternUnits="userSpaceOnUse"><circle cx="4.5" cy="4.5" r="2.1" style="fill:var(--r2-edge)"/></pattern>
    <filter id="r2bevel" x="-5%" y="-5%" width="110%" height="110%"><feGaussianBlur in="SourceAlpha" stdDeviation="16" result="b"/>
      <feSpecularLighting in="b" surfaceScale="6" specularConstant=".6" specularExponent="22" result="s" style="lighting-color:var(--r2-light)"><feDistantLight azimuth="235" elevation="46"/></feSpecularLighting>
      <feComposite in="s" in2="SourceAlpha" operator="in" result="s2"/><feComposite in="SourceGraphic" in2="s2" operator="arithmetic" k2="1" k3=".45"/></filter>
    <filter id="r2bev" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur in="SourceAlpha" stdDeviation="3.5" result="b"/>
      <feSpecularLighting in="b" surfaceScale="3" specularConstant=".7" specularExponent="18" result="s" style="lighting-color:var(--r2-light)"><feDistantLight azimuth="235" elevation="44"/></feSpecularLighting>
      <feComposite in="s" in2="SourceAlpha" operator="in" result="s2"/><feComposite in="SourceGraphic" in2="s2" operator="arithmetic" k2="1" k3=".32"/>
      <feDropShadow dx="2" dy="5" stdDeviation="4" style="flood-color:var(--r2-shade)" flood-opacity=".5"/></filter>
    <filter id="r2in" x="-10%" y="-10%" width="120%" height="120%"><feComponentTransfer in="SourceAlpha" result="inv"><feFuncA type="table" tableValues="1 0"/></feComponentTransfer>
      <feGaussianBlur in="inv" stdDeviation="6"/><feOffset dx="2" dy="7" result="o"/><feFlood style="flood-color:var(--r2-shade)" flood-opacity=".75"/>
      <feComposite in2="o" operator="in"/><feComposite in2="SourceAlpha" operator="in" result="sh"/><feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="sh"/></feMerge></filter>
    <filter id="r2sh" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="2" dy="5" stdDeviation="4" style="flood-color:var(--r2-shade)" flood-opacity=".5"/></filter>
    <filter id="r2glow" x="-150%" y="-150%" width="400%" height="400%"><feGaussianBlur stdDeviation="7"/></filter>
    <filter id="r2floor"><feGaussianBlur stdDeviation="16"/></filter>
  </defs>`);
  // floor shadow, antenna, the top strip (the shoulders' surface), then the face with its rounded, lit edge
  P(`<ellipse cx="${(b.x0 + b.x1) / 2 + 12}" cy="${b.bottom + 16}" rx="${(b.x1 - b.x0) * 0.47}" ry="18" style="fill:var(--r2-shade)" opacity=".6" filter="url(#r2floor)"/>`);
  if (spec.antenna) {
    const [p0, p1, pt, pb] = spec.antenna.post, [a0, a1, at, ab] = spec.antenna.bar;
    // a post that flares into the body, under a bar whose ends slope in underneath
    P(`<path d="M${p0 + 22} ${pt}H${p1 - 22}C${p1 - 22} ${pb - 44} ${p1 + 8} ${pb - 12} ${p1 + 34} ${pb}H${p0 - 34}C${p0 - 8} ${pb - 12} ${p0 + 22} ${pb - 44} ${p0 + 22} ${pt}Z" fill="var(--r2-ant)"/><path d="M${p0 + 30} ${pt}H${p0 + 44}V${pb - 50}H${p0 + 30}Z" fill="var(--r2-ant-hi)" opacity=".25"/>`);
    P(`<path d="M${a0 + 6} ${at + 14}Q${a0} ${at} ${a0 + 18} ${at}H${a1 - 18}Q${a1} ${at} ${a1 - 6} ${at + 14}L${a1 - 16} ${ab}H${a0 + 16}Z" fill="var(--r2-ant)" stroke="var(--r2-ant)" stroke-width="12" stroke-linejoin="round" filter="url(#r2bev)"/>`);
  }
  P(`<path d="${outline(b, -34)}" fill="url(#r2top)" stroke="var(--r2-edge)" stroke-width="3"/><path d="M${b.x0 + b.rTop} ${b.top - 31}H${b.x1 - b.rTop}" stroke="var(--r2-light)" stroke-opacity=".25" stroke-width="3"/>`);
  Object.entries(spec.shoulders || {}).forEach(([n, x]) => {
    P(`<g class="sh" data-n="${n}"><rect class="cap" x="${x - 36}" y="${b.top - 42}" width="72" height="28" rx="10" fill="url(#r2part)" filter="url(#r2bev)"/></g>`);
    lbl(n, x, b.top - 52, 'up');
  });
  P(`<path d="${outline(b)}" fill="url(#r2face)" filter="url(#r2bevel)"/><path d="${outline(b)}" fill="url(#r2sheen)"/>`);
  P(`<path d="${outline(b)}" fill="none" stroke="var(--r2-edge)" stroke-width="4"/><path d="${outline(b, 0, -16)}" fill="none" stroke="var(--r2-edge)" stroke-opacity=".5" stroke-width="2"/><path d="${outline(b, 1.5, -17.5)}" fill="none" stroke="var(--r2-light)" stroke-opacity=".08" stroke-width="2"/>`);

  // grip seams: where the raised middle of the face meets the grips
  (spec.seams || []).forEach((d) => P(`<path d="${d}" fill="none" stroke="var(--r2-edge)" stroke-width="4" stroke-linecap="round"/><path d="${d}" transform="translate(3 2)" fill="none" stroke="var(--r2-light)" stroke-opacity=".1" stroke-width="2"/>`));
  // the top band: S1 and S2 sit in a recess
  if (spec.dialBar) { const [x0, y0, x1, y1] = spec.dialBar; P(`<rect x="${x0}" y="${y0}" width="${x1 - x0}" height="${y1 - y0}" rx="${(y1 - y0) / 2}" fill="var(--r2-well)" filter="url(#r2in)"/>`); }
  Object.values(spec.dials || {}).forEach(([x, y]) => P(`<g transform="translate(${x} ${y})" filter="url(#r2sh)"><circle r="27" fill="var(--r2-edge)"/><circle r="25" fill="url(#r2partr)" stroke="var(--r2-part-hi)" stroke-width="5" stroke-dasharray="2.4 2.4"/><circle r="15" fill="url(#r2part)"/><circle r="15" fill="url(#r2dome)"/><rect x="-2" y="-14" width="4" height="9" rx="2" fill="var(--r2-metal-hi)" opacity=".75"/></g>`));
  if (spec.speaker) {
    const [x, y, rx, ry] = spec.speaker;
    P(`<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="url(#r2btn)" filter="url(#r2bev)"/><ellipse cx="${x}" cy="${y}" rx="${rx - 12}" ry="${ry - 10}" fill="var(--r2-well)" filter="url(#r2in)"/><ellipse cx="${x}" cy="${y}" rx="${rx - 14}" ry="${ry - 12}" fill="url(#r2mesh)" opacity=".8"/>`);
  }

  // toggles: a hex nut in a well, a tapered steel lever pointing up (away); armed tips it toward you
  Object.entries(spec.toggles || {}).forEach(([n, [x, y, rot]]) => {
    const o = x < (b.x0 + b.x1) / 2 ? -13 : 13;   // the lever bends outward near its tip
    P(`<g transform="translate(${x} ${y}) rotate(${rot})"><circle r="30" fill="url(#r2partr)" filter="url(#r2sh)"/><circle r="23" fill="var(--r2-well)" filter="url(#r2in)"/><polygon points="${hex(17)}" fill="url(#r2chrome)" stroke="var(--r2-edge)" stroke-width="1.5"/><circle r="12" fill="url(#r2ball)" stroke="var(--r2-metal-lo)"/>
      <g class="lever" data-n="${n}" filter="url(#r2sh)"><path d="M-7.5 0L-5.5 -30L${o - 5} -52H${o + 5}L5.5 -30L7.5 0Z" fill="url(#r2chrome)" stroke-linejoin="round"/><circle cx="${o}" cy="-55" r="10" fill="url(#r2ball)"/></g></g>`);
  });

  // gimbals: a deep round pocket, its LED ring at the rim, the square gimbal plate with four screws, the stick
  const sticks = [], leds = [];
  const gm = { pocket: 143, plate: [220, 188], slot: [140, 92], ...spec.gimbal }, [pw, ph] = gm.plate, [slw, slh] = gm.slot;
  (spec.gimbals || []).forEach(([x, y], k) => {
    const screws = [[-pw / 2 + 24, -ph / 2 + 24], [pw / 2 - 24, -ph / 2 + 24], [-pw / 2 + 24, ph / 2 - 24], [pw / 2 - 24, ph / 2 - 24]].map(([a, c]) => `<circle cx="${a}" cy="${c}" r="8" fill="var(--r2-well)"/><circle cx="${a}" cy="${c}" r="5.5" fill="url(#r2ball)"/>`).join('');
    P(`<g transform="translate(${x} ${y})"><circle r="${gm.pocket + 5}" fill="var(--r2-light)" opacity=".06"/><circle r="${gm.pocket}" fill="var(--r2-well)" filter="url(#r2in)"/>
      <clipPath id="${id}g${k}"><circle r="${gm.pocket - 16}"/></clipPath>
      <g clip-path="url(#${id}g${k})"><rect x="${-pw / 2}" y="${-ph / 2}" width="${pw}" height="${ph}" rx="20" fill="url(#r2plate)" filter="url(#r2bev)"/><path d="M0 ${-ph / 2}V${ph / 2}M${-pw / 2} 0H${pw / 2}" stroke="var(--r2-edge)" stroke-opacity=".35" stroke-width="3"/>${screws}</g>
      <rect x="${-slw / 2}" y="${-slh / 2}" width="${slw}" height="${slh}" rx="12" fill="var(--r2-well)" filter="url(#r2in)"/><rect x="${-slw / 2 + 10}" y="-6" width="${slw - 20}" height="12" rx="6" fill="url(#r2chrome)" opacity=".45"/><circle r="21" fill="var(--r2-edge)"/>
      <g class="stick"><rect class="stem" x="-6" y="0" width="12" height="1" rx="5" fill="url(#r2chrome)"/><g class="knob" filter="url(#r2sh)"><circle r="25" fill="var(--r2-metal-lo)"/><circle r="23" fill="url(#r2ball)" stroke="var(--r2-metal-lo)" stroke-width="5" stroke-dasharray="2 2.2"/><circle r="11" fill="url(#r2ball)" stroke="var(--r2-metal-lo)"/></g></g></g>`);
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
  if (spec.keys6) spec.keys6.xs.forEach((x, j) => P(`<circle cx="${x}" cy="${spec.keys6.y}" r="17" fill="var(--r2-well)" filter="url(#r2in)"/><g class="led key" data-i="${spec.keys6.first + j}"><circle class="glow" cx="${x}" cy="${spec.keys6.y}" r="14" filter="url(#r2glow)"/><circle class="lit" cx="${x}" cy="${spec.keys6.y}" r="13"/></g><circle cx="${x}" cy="${spec.keys6.y}" r="13" fill="url(#r2dome)"/>`));
  (spec.keys6 ? spec.keys6.xs : []).forEach((x, j) => lbl(j + 1, x, spec.keys6.y - 26));

  if (spec.power) {
    const [x, y] = spec.power;
    P(`<g transform="translate(${x} ${y})"><circle r="38" fill="var(--r2-well)" filter="url(#r2in)"/><circle r="29" fill="url(#r2btn)" filter="url(#r2bev)"/><circle r="29" fill="url(#r2dome)"/><circle r="25" fill="none" stroke="var(--led-power)" stroke-width="3"/>
      <path d="M-8 -7A11 11 0 1 0 8 -7M0 -13V-1" fill="none" stroke="var(--led-power)" stroke-width="3.5" stroke-linecap="round"/></g>`);
  }
  (spec.trims || []).forEach(([x, y, o]) => {
    const v = o === 'v', [w, h] = v ? [28, 64] : [64, 28];
    P(`<rect x="${x - w / 2}" y="${y - h / 2}" width="${w}" height="${h}" rx="12" fill="var(--r2-well)" filter="url(#r2in)"/><rect x="${x - (v ? 9 : 13)}" y="${y - (v ? 13 : 9)}" width="${v ? 18 : 26}" height="${v ? 26 : 18}" rx="5" fill="url(#r2btn)" filter="url(#r2bev)"/>`);
  });
  if (spec.loop) P(`<ellipse cx="${spec.loop[0]}" cy="${spec.loop[1]}" rx="20" ry="15" fill="var(--r2-well)" filter="url(#r2in)"/><ellipse cx="${spec.loop[0]}" cy="${spec.loop[1]}" rx="18" ry="13" fill="none" stroke="url(#r2chrome)" stroke-width="6" filter="url(#r2sh)"/>`);
  Object.entries(spec.round || {}).forEach(([t, [x, y]]) => { P(`<circle cx="${x}" cy="${y}" r="31" fill="url(#r2part)" filter="url(#r2bev)"/><circle cx="${x}" cy="${y}" r="31" fill="url(#r2dome)" opacity=".6"/>`); lbl(t, x, y + 5, 'on'); });
  Object.entries(spec.pills || {}).forEach(([t, [x, y]]) => { P(`<rect x="${x - 44}" y="${y - 20}" width="88" height="40" rx="20" fill="url(#r2part)" filter="url(#r2bev)"/>`); lbl(t, x, y + 5, 'on'); });
  if (spec.wheel) {
    const [x, y, l] = spec.wheel;
    P(`<rect x="${x - 34}" y="${y - l / 2}" width="68" height="${l}" rx="34" fill="var(--r2-well)" filter="url(#r2in)"/><rect x="${x - 24}" y="${y - l / 2 + 24}" width="48" height="${l - 48}" rx="10" fill="url(#r2drum)"/>`);
    for (let k = -l / 2 + 30; k < l / 2 - 26; k += 9) P(`<rect x="${x - 24}" y="${y + k}" width="48" height="3.5" fill="var(--r2-edge)" opacity=".55"/>`);
    P(`<rect x="${x - 24}" y="${y - l / 2 + 24}" width="48" height="${l - 48}" rx="10" fill="url(#r2ends)"/>`);
  }
  (spec.labels || []).forEach(([t, x, y]) => { if (!(spec.shoulders && t in spec.shoulders)) lbl(t, x, y); });

  // the screen: bezel, then the picture under glass
  const q = spec.screen;
  P(`<rect x="${q.x - q.w / 2}" y="${q.y - q.h / 2}" width="${q.w}" height="${q.h}" rx="16" fill="var(--r2-bezel)" stroke="var(--r2-edge)" stroke-width="3" filter="url(#r2sh)"/>`);
  P(`<rect class="scr" x="${q.x - q.lcd[0] / 2}" y="${q.y - q.lcd[1] / 2}" width="${q.lcd[0]}" height="${q.lcd[1]}" rx="4" fill="${q.mono || 'var(--r2-lcd)'}"/>`);
  if (q.mono) {
    const x = q.x - q.lcd[0] / 2 + 14, y = q.y - q.lcd[1] / 2;
    P(`<g class="mono"><text x="${x}" y="${y + 30}">My quad</text><text x="${x + q.lcd[0] - 90}" y="${y + 30}">00:00</text><rect x="${x}" y="${y + 40}" width="${q.lcd[0] - 28}" height="3"/><text x="${x}" y="${y + 74}">TX 7.9V</text><text x="${x}" y="${y + 104}">ELRS 250Hz</text></g>`);
  }
  P(`<image class="pic" x="${q.x - q.lcd[0] / 2}" y="${q.y - q.lcd[1] / 2}" width="${q.lcd[0]}" height="${q.lcd[1]}" preserveAspectRatio="xMidYMid slice"/>`);
  P(`<rect x="${q.x - q.w / 2 + 3}" y="${q.y - q.h / 2 + 3}" width="${q.w - 6}" height="${q.h - 6}" rx="14" fill="url(#r2glass)" pointer-events="none"/>`);

  P(`<mask id="${id}"><rect x="${vx - 400}" y="${top - 400}" width="${vw + 800}" height="${vh + 800}" fill="#fff"/><g class="holes" fill="#000" filter="url(#r2glow)"></g></mask>`);
  P(`<path class="dim" d="${outline(b, -17, 17)}" mask="url(#${id})"/>`);   // the radio's own shape, top strip included
  const svg = document.createElementNS(NS, 'svg');
  const box0 = opts.view || [vx, top, vw, vh];
  svg.setAttribute('viewBox', box0.join(' '));
  svg.setAttribute('class', 'r2'); svg.setAttribute('role', 'img'); svg.setAttribute('aria-label', 'A drawing of a radio');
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
    if (n === 'screen') return [q.x, q.y, Math.max(q.w, q.h) / 2 + 16, q.w + 50, q.h + 50];   // lit as a rounded box
    if (n === 'keys' && spec.keys6) { const xs = spec.keys6.xs; return [(xs[0] + xs[xs.length - 1]) / 2, spec.keys6.y, (xs[xs.length - 1] - xs[0]) / 2 + 30]; }
    return null;
  };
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
      svg.querySelector('.holes').innerHTML = ps.map(([x, y, r, w, h]) => w ? `<rect x="${x - w / 2}" y="${y - h / 2}" width="${w}" height="${h}" rx="36"/>` : `<circle cx="${x}" cy="${y}" r="${r}"/>`).join('');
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
