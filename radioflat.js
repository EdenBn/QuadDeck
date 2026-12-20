// A generic radio, drawn as a symbol rather than a model: 'touch' (big screen low in the middle) or 'mono' (a small
// screen on top). The look is CSS (.rf.line or .rf.solid). radioFlat(host, kind) -> { el, box, state(s), led(i, r, g, b), screen(img) }
const NS = 'http://www.w3.org/2000/svg';
const KINDS = {
  touch: { w: 1000, h: 900, r: 190, sticks: [[250, 360], [750, 360]], screen: [290, 590, 420, 250], keys: [395, 445, 495, 555, 605, 655].map((x) => [x < 500 ? x - 20 : x + 20, 520]),
    toggles: [[110, 120, -20], [215, 95, 0], [785, 95, 0], [890, 120, 20]], btns: [[150, 640], [150, 720], [850, 640], [850, 720]] },
  mono: { w: 1200, h: 780, r: 260, sticks: [[260, 440], [940, 440]], screen: [445, 150, 310, 180], keys: [],
    toggles: [[150, 150, -20], [265, 115, 0], [935, 115, 0], [1050, 150, 20]], btns: [[520, 420], [600, 420], [680, 420]] },
};
const R = 150;                                     // stick well radius; the LED ring sits on its rim

export function radioFlat(host, kind = 'touch') {
  const k = KINDS[kind], P = [];
  const arc = (cx, cy, a) => { const p = (d) => { const t = (a + d) * Math.PI / 180; return `${(cx + R * Math.cos(t)).toFixed(1)} ${(cy - R * Math.sin(t)).toFixed(1)}`; }; return `M${p(14)} A${R} ${R} 0 0 1 ${p(-14)}`; };
  // shoulders, then the body
  [[k.w * 0.2, 'SE'], [k.w * 0.8, 'SF']].forEach(([x, n]) => P.push(`<g class="sh" data-n="${n}"><rect class="cap" x="${x - 50}" y="-26" width="100" height="40" rx="14"/></g>`));
  P.push(`<rect class="body" x="0" y="0" width="${k.w}" height="${k.h}" rx="${k.r}"/>`);
  k.toggles.forEach(([x, y, rot], j) => P.push(`<g transform="translate(${x} ${y}) rotate(${rot})"><circle class="well" r="24"/><g class="lever"${j ? '' : ' data-n="SA"'}><line y2="-56"/><circle class="tip" cy="-56" r="11"/></g></g>`));
  k.sticks.forEach(([x, y]) => P.push(`<g transform="translate(${x} ${y})"><circle class="well" r="${R}"/><g class="stick"><line class="stem" x2="0" y2="0"/><circle class="knob" r="30"/></g></g>`));
  // LED rings as lights.lua: 0-9 right ring from 190°, 10-19 left ring from 10°, clockwise; 20-25 the six keys
  [[1, 0, 190], [0, 10, 10]].forEach(([g, first, at]) => { for (let j = 0; j < 10; j++) P.push(`<path class="led" data-i="${first + j}" d="${arc(...k.sticks[g], at - j * 36)}"/>`); });
  k.keys.forEach(([x, y], j) => P.push(`<circle class="led key" data-i="${20 + j}" cx="${x}" cy="${y}" r="15"/>`));
  k.btns.forEach(([x, y]) => P.push(`<rect class="btn" x="${x - 34}" y="${y - 17}" width="68" height="34" rx="17"/>`));
  const [sx, sy, sw, sh] = k.screen;
  P.push(`<rect class="scr${kind === 'mono' ? ' mono' : ''}" x="${sx}" y="${sy}" width="${sw}" height="${sh}" rx="${kind === 'mono' ? 10 : 22}"/>`);
  P.push(kind === 'mono'
    ? `<g class="ink"><rect x="${sx + 24}" y="${sy + 30}" width="120" height="16" rx="3"/><rect x="${sx + sw - 84}" y="${sy + 30}" width="60" height="16" rx="3"/><rect x="${sx + 24}" y="${sy + 62}" width="${sw - 48}" height="4"/><rect x="${sx + 24}" y="${sy + 90}" width="90" height="16" rx="3"/><rect x="${sx + 24}" y="${sy + 122}" width="150" height="16" rx="3"/></g>`
    : `<image class="pic" x="${sx + 12}" y="${sy + 12}" width="${sw - 24}" height="${sh - 24}" preserveAspectRatio="xMidYMid slice"/>`);

  const box = [-40, -60, k.w + 80, k.h + 110];
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('viewBox', box.join(' '));
  svg.setAttribute('class', 'rf'); svg.setAttribute('role', 'img'); svg.setAttribute('aria-label', kind === 'mono' ? 'A radio with a small screen' : 'A radio with a touch screen');
  svg.innerHTML = P.join('');
  host.append(svg);

  const $$ = (q) => [...svg.querySelectorAll(q)];
  const st = $$('.stick'), leds = [], sa = svg.querySelector('[data-n="SA"]'), sf = svg.querySelector('.sh[data-n="SF"]');
  $$('.led').forEach((e) => { leds[+e.dataset.i] = e; });
  const T = 70;                                    // stick travel
  const put = (g, x, y) => {
    g.querySelector('.knob').style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px)`;
    g.querySelector('.stem').setAttribute('x2', x.toFixed(1)); g.querySelector('.stem').setAttribute('y2', y.toFixed(1));
  };
  return {
    el: svg, box,
    state(s) {
      const n = (v, d) => Math.max(-1, Math.min(1, (v ?? d) / 1024));
      put(st[0], n(s.rud, 0) * T, -n(s.thr, -1024) * T);
      put(st[1], n(s.ail, 0) * T, -n(s.ele, 0) * T);
      sa.style.transform = s.armed ? 'scaleY(-0.55)' : '';
      sf.classList.toggle('down', !!(s.sf ?? s.prearm));
    },
    led(i, r, g, b) {
      const e = leds[i]; if (!e) return;
      const m = r < 0 ? 0 : Math.max(r, g, b);
      if (m < 1) { e.style.removeProperty('--c'); e.classList.remove('on'); return; }
      const f = 255 / m;
      e.style.setProperty('--c', `rgb(${Math.round(r * f)} ${Math.round(g * f)} ${Math.round(b * f)})`);
      e.style.setProperty('--o', Math.min(1, 1.6 * Math.pow(m / 255, 0.6)).toFixed(2));
      e.classList.add('on');
    },
    screen(el) { const p = svg.querySelector('.pic'); if (p) p.setAttribute('href', el.currentSrc || el.src); },
  };
}
