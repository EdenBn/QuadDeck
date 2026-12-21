// QuadDeck · © 2026 Eden Banim · MIT
// Settings page: reads the widget's files from the card, edits them in memory, shows each value on a drawn radio,
// and writes only the files that changed (the old one kept as .bak, then read back). Logic of the files: qd-settings.js.
(function () {
  "use strict";
  var S = window.QDS, $ = function (id) { return document.getElementById(id); };
  var NS = "http://www.w3.org/2000/svg";
  var ON_OFF = [[true, "On"], [false, "Off"]];
  // the page's sections, each reachable from the side list (a section adds its own entry here)
  var SECTIONS = [
    { id: "qd", t: "QuadDeck", s: "The accent; the radio's own switches under Advanced" },
    { id: "nav", t: "Nav per quad", s: "Flight instruments for a quad: tap its tab again on the radio" },
    { id: "txled", t: "TXled", s: "The gimbal rings and the six buttons" },
  ];
  // as on the radio: CRAFT › TXled › Settings, CRAFT › Settings › Screen / Alerts (sec: the page section)
  var ITEMS = [
    { g: "TXled", f: "lights", k: "maxBright", l: "Brightness", s: "Rings and the six buttons", o: [[0.25, "25%"], [0.5, "50%"], [0.75, "75%"], [1, "100%"]] },
    { g: "TXled", f: "lights", k: "buttons", l: "6POS buttons", s: "Buttons set as switches keep their colours", o: [["auto", "Automatic"], ["radio", "Radio's own"], ["all", "All six"]] },
    { g: "TXled", f: "lights", k: "fb", l: "Feedback", s: "Flashes at start, connect, pages, writes", o: ON_OFF },
    { g: "TXled", f: "lights", k: "six", l: "Six show", s: "Over any look", o: [["follow", "Rings"], ["pack", "Battery"], ["radio", "Radio"]] },
    { g: "TXled", f: "lights", k: "idle", l: "On the ground, idle", s: "After a minute untouched", o: [[true, "Breathe"], [false, "Stay"]] },
    { g: "TXled", f: "lights", k: "seasons", l: "Seasons", s: "A show on its dates, on the ground", sel: true,
      o: [["off", "Off"], ["all", "All three"], ["hanukkah", "Hanukkah"], ["xmas", "Christmas"], ["halloween", "Halloween"]] },
    { g: "Accent", f: "settings", k: "Accent", l: "Accent", s: "Focus and what is active; the radio's menus too", acc: true, o: S.ACCENTS.map(function (a, i) { return [i, a[0]]; }) },
    { g: "Screen", f: "settings", k: "TabName", l: "Craft name as 1st tab", s: "Else the tab says FLY", sw: true },
    { g: "Screen", f: "settings", k: "SagComp", l: "Rest voltage on FLY", s: "Estimated, while armed", sw: true },
    { g: "Screen", f: "settings", k: "ArmedPic", l: "Armed picture", s: "Your own picture", sw: true },
    { g: "Screen", f: "settings", k: "TabLock", l: "Lock tabs while armed", s: "PAGE still changes pages", sw: true },
    { g: "Alerts", f: "settings", k: "Summary", l: "Pack summary", s: "Opens after landing", sw: true },
    { g: "Alerts", f: "settings", k: "TimerTip", l: "Timer suggestion", s: "From your flight times", sw: true },
    { g: "Alerts", f: "settings", k: "HeatChip", l: "Heat warning", s: "FC or VTX running hot", sw: true },
  ];
  // example values until a card is open: the widget's own defaults, one quad
  var st = {
    sd: null, qd: null, crafts: [], text: { lights: null, settings: null }, ctext: {},
    orig: { lights: S.lightsOf(""), settings: S.settingsOf("") }, cur: null, hist: [], focus: null, keys: false, ro: {}, adv: false, sec: "qd",
  };
  st.crafts = [{ uid: "example", name: "AIR75", nav: false, origNav: false, ltOwn: false }];
  st.focus = ITEMS.filter(function (it) { return it.acc; })[0];
  st.cur = { lights: Object.assign({}, st.orig.lights), settings: Object.assign({}, st.orig.settings) };

  function esc(t) { return String(t).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
  function label(it, v) { var o = it.o || ON_OFF; for (var i = 0; i < o.length; i++) if (o[i][0] === v) return o[i][1]; return it.k === "maxBright" ? Math.round(v * 100) + "%" : String(v); }
  function val(it) { return it.acc ? st.cur.settings[it.k] : it.f === "settings" ? st.cur.settings[it.k] === 1 : st.cur[it.f][it.k]; }
  function origVal(it) { return it.acc ? st.orig.settings[it.k] : it.f === "settings" ? st.orig.settings[it.k] === 1 : st.orig[it.f][it.k]; }
  function setVal(it, v, noHist) {
    var old = val(it);
    if (old === v) return;
    if (!noHist) st.hist.push({ it: it, v: old });
    if (it.acc) st.cur.settings[it.k] = v; else if (it.f === "settings") st.cur.settings[it.k] = v ? 1 : 0; else st.cur[it.f][it.k] = v;
    st.focus = it; render();
  }
  function setNav(c, v, noHist) {
    if (c.nav === v) return;
    if (!noHist) st.hist.push({ craft: c, v: c.nav });
    c.nav = v; st.focus = { g: "Quads", craft: c }; render();
  }
  function accent() { return "#" + (S.ACCENTS[st.cur.settings.Accent] || S.ACCENTS[0])[1]; }
  function changes() {
    var out = [];
    ITEMS.forEach(function (it) { if (val(it) !== origVal(it)) out.push({ it: it, from: label(it, origVal(it)), to: label(it, val(it)) }); });
    st.crafts.forEach(function (c) { if (c.nav !== c.origNav) out.push({ craft: c, from: c.origNav ? "On" : "Off", to: c.nav ? "On" : "Off" }); });
    return out;
  }

  // ---- the list
  function control(it) {
    var v = val(it), dis = st.ro[it.f] ? " disabled" : "";
    if (it.sw) return '<button class="sw" type="button" role="switch" aria-checked="' + v + '" aria-label="' + esc(it.l) + '" data-k="' + it.k + '"' + dis + "></button>";
    if (it.acc) return '<div class="swatch" role="group" aria-label="' + esc(it.l) + '">' + it.o.map(function (x, i) {
      return '<button type="button" data-k="' + it.k + '" data-i="' + i + '" aria-pressed="' + (x[0] === v) + '" aria-label="' + esc(x[1]) + '" title="' + esc(x[1]) +
        '" style="--c:#' + S.ACCENTS[i][1] + '"' + dis + "></button>"; }).join("") + "</div>";
    if (it.sel) return '<select aria-label="' + esc(it.l) + '" data-k="' + it.k + '"' + dis + ">" + it.o.map(function (o) {
      return '<option value="' + esc(o[0]) + '"' + (o[0] === v ? " selected" : "") + ">" + esc(o[1]) + "</option>"; }).join("") + "</select>";
    var o = it.o || ON_OFF;
    return '<div class="seg" role="group" aria-label="' + esc(it.l) + '">' + o.map(function (x, i) {
      return '<button type="button" data-k="' + it.k + '" data-i="' + i + '" aria-pressed="' + (x[0] === v) + '"' + dis + ">" + esc(x[1]) + "</button>"; }).join("") + "</div>";
  }
  function row(it) {
    var chg = val(it) !== origVal(it);
    return '<div class="it' + (chg ? " chg" : "") + '"><div><div class="l">' + esc(it.l) + '</div><div class="s">' + esc(it.s) +
      (chg ? ' <span class="was">was ' + esc(label(it, origVal(it))) + "</span>" : "") + "</div></div>" + control(it) + "</div>";
  }
  function group(g, title) {
    var ro = g === "TXled" ? st.ro.lights : st.ro.settings;
    return (title ? '<h3 class="grp-t">' + esc(title) + "</h3>" : "") + (ro ? '<p class="sub">Read only: ' + esc(ro) + "</p>" : "") +
      '<div class="grp">' + ITEMS.filter(function (it) { return it.g === g; }).map(row).join("") + "</div>";
  }
  function head(sec) { return '<section class="sec" id="s-' + sec.id + '" aria-labelledby="h-' + sec.id + '"><h2 id="h-' + sec.id + '" tabindex="-1">' + esc(sec.t) + '</h2><p class="sub">' + esc(sec.s) + "</p>"; }
  function secOf(f) { return !f || f.g === "Accent" || f.g === "Screen" || f.g === "Alerts" ? "qd" : f.g === "Quads" ? "nav" : "txled"; }
  function nChanged(sec) {
    return changes().filter(function (c) { return sec === "adv" ? c.it && (c.it.g === "Screen" || c.it.g === "Alerts") : secOf(c.it || { g: "Quads" }) === sec; }).length;
  }
  // the side list: built once (keyboard focus stays on it), its counts and current section updated
  function renderToc() {
    var toc = $("toc");
    if (!toc.firstChild) {
      toc.innerHTML = SECTIONS.map(function (x) { return '<a href="#s-' + x.id + '" data-s="' + x.id + '">' + esc(x.t) + ' <span class="n"></span></a>'; }).join("");
      toc.querySelectorAll("a").forEach(function (a) {
        a.onclick = function (e) {
          e.preventDefault();
          var id = a.dataset.s;
          st.focus = id === "nav" ? { g: "Quads", craft: st.crafts[0] } : ITEMS.filter(function (it) { return secOf(it) === id; })[0];
          draw(); renderToc();
          var sec = $("s-" + id), still = matchMedia("(prefers-reduced-motion: reduce)").matches;
          sec.scrollIntoView({ behavior: still ? "auto" : "smooth", block: "start" });
          $("h-" + id).focus({ preventScroll: true });
          history.replaceState(null, "", "#s-" + id);
        };
      });
    }
    var cur = secOf(st.focus);
    toc.querySelectorAll("a").forEach(function (a) {
      var n = nChanged(a.dataset.s);
      a.setAttribute("aria-current", a.dataset.s === cur ? "true" : "false");
      a.querySelector(".n").innerHTML = n ? n + '<span class="w"> changed</span>' : "";
    });
  }
  function renderList() {
    var h = "", nAdv = nChanged("adv");
    // QuadDeck: the accent up front; the switches the radio has too (CRAFT › Settings) folded under Advanced
    h += head(SECTIONS[0]) + group("Accent") +
      '<details class="adv" id="adv"' + (st.adv || nAdv ? " open" : "") + "><summary>Advanced: Screen and Alerts switches" +
      (nAdv ? ' <span class="n">' + nAdv + " changed</span>" : "") + "</summary>" + group("Screen", "Screen") + group("Alerts", "Alerts") + "</details></section>";
    h += head(SECTIONS[1]) + '<div class="grp">';
    if (!st.crafts.length) h += '<p class="empty">No quads on this card yet: a quad appears here once it has connected to the radio.</p>';
    st.crafts.forEach(function (c, i) {
      var chg = c.nav !== c.origNav;
      h += '<div class="it' + (chg ? " chg" : "") + '"><div><div class="l">' + esc(c.name || "Quad " + (i + 1)) + '</div><div class="s">' + (c.nav ? "Its tab again: Nav" : "Its tab opens FLY only") +
        (chg ? ' <span class="was">was ' + (c.origNav ? "on" : "off") + "</span>" : "") + '</div></div><button class="sw" type="button" role="switch" aria-checked="' + c.nav +
        '" aria-label="Nav screen for ' + esc(c.name || "this quad") + '" data-c="' + i + '"' + (c.ro ? " disabled" : "") + "></button></div>";
    });
    h += "</div></section>" + head(SECTIONS[2]) + group("TXled") + "</section>";
    $("list").innerHTML = h;
    $("adv").addEventListener("toggle", function () { st.adv = this.open; });
    $("list").querySelectorAll("[data-k]").forEach(function (e) {
      var it = ITEMS.filter(function (x) { return x.k === e.dataset.k; })[0];
      e.addEventListener("focus", function () { st.focus = it; draw(); renderToc(); });
      if (e.tagName === "SELECT") e.onchange = function () { setVal(it, e.value); };
      else if (e.classList.contains("sw")) e.onclick = function () { setVal(it, !val(it)); };
      else e.onclick = function () { setVal(it, (it.o || ON_OFF)[+e.dataset.i][0]); };
    });
    $("list").querySelectorAll("[data-c]").forEach(function (e) {
      var c = st.crafts[+e.dataset.c];
      e.onclick = function () { setNav(c, !c.nav); };
      e.addEventListener("focus", function () { st.focus = { g: "Quads", craft: c }; draw(); renderToc(); });
    });
  }
  function renderSave() {
    var ch = changes(), why = !st.sd ? (window.showDirectoryPicker ? "Open the radio's card first" : "Saving needs Chrome or Edge on a computer") : !ch.length ? "No changes yet" : "";
    $("diff").innerHTML = ch.map(function (c) {
      return "<li><b>" + esc(c.it ? c.it.l : "Nav, " + (c.craft.name || "quad")) + "</b><span>" + esc(c.from) + " → <em>" + esc(c.to) + "</em></span></li>"; }).join("");
    $("save").disabled = !!why;
    $("save").textContent = ch.length ? "Save " + ch.length + " change" + (ch.length > 1 ? "s" : "") + " to the card" : "Save to the card";
    $("why").textContent = why;
    $("undo").disabled = !st.hist.length;
    $("where2").textContent = "Writes only files in /WIDGETS/QuadDeck/ and keeps the old one beside it (.bak)" +
      (st.cur.settings.Accent !== st.orig.settings.Accent && st.themeYml ? ", and the accent in THEMES/QuadDeck/theme.yml (its .bak beside it)" : "") +
      ". The radio reads them the next time the widget starts.";
  }
  function render() {
    var a = document.activeElement, key = a && (a.dataset.k || a.dataset.c), idx = a && a.dataset.i;
    renderList(); renderSave(); renderToc(); draw();
    if (key !== undefined && key !== null) {                // keep the keyboard on the control it was on
      var sel = '[data-' + (a.dataset.k ? "k" : "c") + '="' + key + '"]' + (idx !== undefined ? '[data-i="' + idx + '"]' : "");
      var e = $("list").querySelector(sel); if (e) e.focus({ preventScroll: true });
    }
  }

  // ---- the drawn radio: flat, generic, the screen as the radio draws it
  function el(t, a, p, txt) { var e = document.createElementNS(NS, t); for (var k in a) e.setAttribute(k, a[k]); if (txt !== undefined) e.textContent = txt; p.appendChild(e); return e; }
  var Y = "#f3bf2d", SURF = "#2e2e2e", INK = "#ebebeb", MUT = "#a8a8a8", BG = "#1c1c1c", OK = "#2eb45a";
  function tabsBar(g, sel) {
    var Y = accent();
    var c = st.crafts[0], name = st.cur.settings.TabName === 1 && c && c.name ? c.name.toUpperCase() : "FLY";
    ["", "TUNE", "LINK", "SWITCH", "CRAFT"].forEach(function (n, i) {
      var on = (sel || "CRAFT") === (i ? n : "FIRST");
      el("rect", { x: 4 + i * 82, y: 280, width: 78, height: 38, rx: 6, fill: on ? Y : SURF }, g);
      el("text", { x: 43 + i * 82, y: 304, fill: on ? BG : INK, "font-size": 14, "text-anchor": "middle" }, g, i ? n : name);
    });
    el("rect", { x: 418, y: 288, width: 52, height: 22, rx: 4, fill: "none", stroke: MUT }, g);
    el("text", { x: 444, y: 304, fill: INK, "font-size": 13, "text-anchor": "middle" }, g, "7.4V");
  }
  function screenTouch(g) {
    var Y = accent();
    var f = st.focus || ITEMS[0], grp = f.g;
    el("rect", { width: 480, height: 320, fill: BG }, g);
    var back = grp === "TXled" ? "< TXled" : "< Settings", title = grp === "TXled" ? "Settings" : grp === "Quads" || grp === "Accent" ? "Screen" : grp;
    el("rect", { x: 4, y: 4, width: 84, height: 36, rx: 6, fill: SURF }, g);
    el("text", { x: 46, y: 27, fill: INK, "font-size": 14, "text-anchor": "middle" }, g, back);
    el("text", { x: 100, y: 28, fill: INK, "font-size": 18, "font-weight": 700 }, g, title);
    if (grp === "TXled") {
      ITEMS.filter(function (it) { return it.g === "TXled"; }).forEach(function (it, i) {
        var x = 4 + (i % 3) * 159, y = 46 + Math.floor(i / 3) * 64, foc = it === f;
        el("rect", { x: x, y: y, width: 154, height: 58, rx: 8, fill: SURF, stroke: foc ? Y : "none", "stroke-width": 2 }, g);
        el("text", { x: x + 10, y: y + 20, fill: MUT, "font-size": 13 }, g, it.l === "On the ground, idle" ? "When idle" : it.l);
        el("text", { x: x + 10, y: y + 45, fill: INK, "font-size": 18, "font-weight": 700 }, g, label(it, val(it)));
      });
      el("text", { x: 8, y: 196, fill: MUT, "font-size": 13 }, g, ({ follow: "The six follow the rings.", pack: "The six show the quad's battery over any look.", radio: "The six show the radio's battery." })[st.cur.lights.six]);
    } else {
      var rows = ITEMS.filter(function (it) { return it.g === (grp === "Quads" || grp === "Accent" ? "Screen" : grp); });
      var list = rows.map(function (it) { return { l: it.l, s: it.s, on: val(it), foc: it === f }; });
      if (grp !== "Alerts") list.push({ l: "Nav screen for this quad", s: "Open: first tab again", on: f.craft ? f.craft.nav : st.crafts[0] && st.crafts[0].nav, foc: grp === "Quads" });
      var fi = list.findIndex(function (r) { return r.foc; }), from = Math.max(0, Math.min(fi - 2, list.length - 4)), rh = 56;
      list.slice(from, from + 4).forEach(function (r, i) {
        var y = 46 + i * rh;
        el("rect", { x: 4, y: y, width: 472, height: rh - 6, rx: 8, fill: SURF, stroke: r.foc ? Y : "none", "stroke-width": 2 }, g);
        el("text", { x: 14, y: y + 18, fill: INK, "font-size": 16 }, g, r.l);
        el("text", { x: 14, y: y + 35, fill: MUT, "font-size": 12 }, g, r.s);
        el("text", { x: 376, y: y + 26, fill: r.on ? INK : MUT, "font-size": 13 }, g, r.on ? "On" : "Off");
        el("rect", { x: 418, y: y + 12, width: 42, height: 18, rx: 9, fill: r.on ? Y : "#424242" }, g);
        el("rect", { x: r.on ? 444 : 420, y: y + 14, width: 14, height: 14, rx: 7, fill: r.on ? BG : INK }, g);
      });
    }
    tabsBar(g);
  }
  function drawTouch(svg) {
    svg.setAttribute("viewBox", "0 0 640 520");
    el("rect", { x: 10, y: 10, width: 620, height: 500, rx: 70, fill: "#232323", stroke: "#3a3a3a", "stroke-width": 2 }, svg);
    el("rect", { x: 152, y: 34, width: 336, height: 236, rx: 10, fill: "#0f0f0f" }, svg);
    var g = el("g", { transform: "translate(160 42) scale(0.6667)", "font-family": "Roboto,sans-serif" }, svg);
    screenTouch(g);
    var L = st.cur.lights, b = L.maxBright, ringOn = L.on || !st.sd, look = "rgb(" + L.look.join(",") + ")";
    [[132, 404], [508, 404]].forEach(function (p) {
      el("circle", { cx: p[0], cy: p[1], r: 92, fill: "#1a1a1a", stroke: "#3a3a3a", "stroke-width": 2 }, svg);
      for (var i = 0; i < 10; i++) {
        var a = i / 10 * Math.PI * 2 - Math.PI / 2;
        el("circle", { cx: p[0] + 80 * Math.cos(a), cy: p[1] + 80 * Math.sin(a), r: 6.5, fill: ringOn ? look : "#3a3a3a", "fill-opacity": ringOn ? 0.25 + 0.75 * b : 1 }, svg);
      }
      el("circle", { cx: p[0], cy: p[1], r: 52, fill: "#202020", stroke: "#333", "stroke-width": 2 }, svg);
      el("circle", { cx: p[0], cy: p[1], r: 14, fill: "#2f2f2f" }, svg);
    });
    var lit = L.six === "pack" ? 4 : L.six === "radio" ? 5 : 6;
    for (var i = 0; i < 6; i++) {
      var col = !ringOn || L.buttons === "radio" ? "#3a3a3a" : L.six === "follow" ? look : i < lit ? OK : "#3a3a3a";
      el("rect", { x: 203 + i * 40, y: 288, width: 30, height: 18, rx: 5, fill: col, "fill-opacity": col === "#3a3a3a" ? 1 : 0.25 + 0.75 * b }, svg);
    }
    $("legend").textContent = (ringOn ? "Rings at " + Math.round(b * 100) + "%" : "TXled is off on this radio") + ". Six: " +
      (L.buttons === "radio" ? "the radio's own colours" : { follow: "as the rings", pack: "the quad's battery, 4 of 6", radio: "the radio's battery, 5 of 6" }[L.six]) + ".";
  }
  function drawKeys(svg) {
    svg.setAttribute("viewBox", "0 0 640 400");
    el("rect", { x: 10, y: 10, width: 620, height: 380, rx: 60, fill: "#232323", stroke: "#3a3a3a", "stroke-width": 2 }, svg);
    el("rect", { x: 208, y: 34, width: 224, height: 124, rx: 8, fill: "#0f0f0f" }, svg);
    var P = 1.5, m = el("g", { transform: "translate(224 46)" }, svg), lcd = "#c9d1c0", ink = "#1a1f16";
    el("rect", { width: 128 * P, height: 64 * P, fill: lcd }, m);
    el("rect", { width: 128 * P, height: 10 * P, fill: ink }, m);
    var f = st.focus || ITEMS[0], grp = f.g === "Quads" ? "Screen" : f.g;
    var t = function (x, y, s, c, end, mid) { el("text", { x: x * P, y: y * P, fill: c, "font-size": 10, "font-family": "Consolas,monospace", "font-weight": 700, "text-anchor": mid ? "middle" : end ? "end" : "start" }, m, s); };
    var none = grp === "TXled" ? "No LED rings here" : grp === "Accent" ? "One colour: no accent" : "";   // nothing of it on a mono radio
    var rows = none ? [] : ITEMS.filter(function (it) { return it.g === grp; }).map(function (it) { return [it.l.replace("On the ground, idle", "Idle").replace("Craft name as 1st tab", "Craft name tab").replace("Lock tabs while armed", "Lock tabs"), label(it, val(it)).replace("Automatic", "Auto"), it === f]; });
    if (grp === "Screen") rows.push(["Nav", f.craft ? (f.craft.nav ? "On" : "Off") : "-", f.g === "Quads"]);
    var start = Math.max(0, rows.findIndex(function (r) { return r[2]; }) - 3);
    t(2, 8, grp === "Accent" ? "SCREEN" : grp.toUpperCase(), lcd);
    if (none) t(64, 36, none, ink, false, true);
    rows.slice(start, start + 4).forEach(function (r, i) {
      var y = 12 + i * 13;
      if (r[2]) el("rect", { y: y * P, width: 128 * P, height: 12 * P, fill: ink }, m);
      var c = r[2] ? lcd : ink; t(3, y + 9, r[0], c); t(125, y + 9, r[1], c, true);
    });
    el("circle", { cx: 320, cy: 186, r: 16, fill: "#2b2b2b", stroke: "#3d3d3d", "stroke-width": 2 }, svg);
    [140, 500].forEach(function (x) { el("circle", { cx: x, cy: 270, r: 74, fill: "#1a1a1a", stroke: "#3a3a3a", "stroke-width": 2 }, svg); el("circle", { cx: x, cy: 270, r: 14, fill: "#2f2f2f" }, svg); });
    $("legend").textContent = grp === "TXled" ? "Mono radios have no TXled: these change nothing on them." : grp === "Accent" ? "Mono radios draw in one colour: the accent is for colour screens."
      : "Mono radios: the same settings as a list; the wheel moves, ENT changes.";
  }
  function draw() {
    var svg = $("radio"); while (svg.firstChild) svg.removeChild(svg.firstChild);
    var f = st.focus || ITEMS[0];
    $("where").innerHTML = f.g === "Accent" ? "The accent, on <b>CRAFT › Settings › Screen</b>" :
      "Showing <b>" + esc(f.g === "TXled" ? "CRAFT › TXled › Settings" : "CRAFT › Settings › " + (f.g === "Quads" ? "Screen" : f.g)) + "</b>";
    if (st.keys) drawKeys(svg); else drawTouch(svg);
  }
  $("rTouch").onclick = function () { st.keys = false; this.setAttribute("aria-pressed", "true"); $("rKeys").setAttribute("aria-pressed", "false"); draw(); };
  $("rKeys").onclick = function () { st.keys = true; this.setAttribute("aria-pressed", "true"); $("rTouch").setAttribute("aria-pressed", "false"); draw(); };

  // ---- the card
  async function readOpt(d, name) { try { return await (await (await d.getFileHandle(name)).getFile()).text(); } catch (e) { return null; } }
  function msg(t, cls) { $("msg").textContent = t; $("msg").className = "msg" + (cls ? " " + cls : ""); }
  async function openCard() {
    var sd;
    try { sd = await showDirectoryPicker({ id: "quaddeck-sd", mode: "readwrite" }); } catch (e) { return; }
    var qd;
    try { qd = await (await sd.getDirectoryHandle("WIDGETS")).getDirectoryHandle("QuadDeck"); }
    catch (e) { msg("QuadDeck is not on this card (no /WIDGETS/QuadDeck). Set it up first on the setup page.", "err"); return; }
    var crafts = null;
    try { crafts = await qd.getDirectoryHandle("crafts"); } catch (e) { crafts = null; }
    var lt = await readOpt(qd, "lights.txt"), se = crafts && await readOpt(crafts, "settings.txt");
    var main = await readOpt(qd, "main.lua"), ver = main && (/VERSION = "([^"]+)"/.exec(main) || [])[1];
    var thDir = null, thYml = null;
    try { thDir = await (await sd.getDirectoryHandle("THEMES")).getDirectoryHandle("QuadDeck"); thYml = await readOpt(thDir, "theme.yml"); } catch (e) { thDir = null; }
    st.thDir = thDir; st.themeYml = thYml && S.themeAccent(thYml, 0) ? thYml : null;   // only the theme we know
    st.sd = sd; st.qd = qd; st.cdir = crafts; st.text = { lights: lt, settings: se }; st.ro = {}; st.hist = [];
    var L = S.lightsOf(lt);
    if (!L.known) st.ro.lights = "a newer format";
    if (!S.writable(se)) st.ro.settings = "a newer QuadDeck wrote it";
    st.orig = { lights: L, settings: S.settingsOf(se) };
    st.cur = { lights: Object.assign({}, L), settings: Object.assign({}, st.orig.settings) };
    st.crafts = [];
    if (crafts) for await (var e of crafts.values()) {
      if (e.kind !== "file" || !S.isCraftFile(e.name)) continue;
      var tx = await (await e.getFile()).text(), c = S.craftOf(tx);
      st.crafts.push({ uid: e.name.slice(0, -4), file: e.name, name: c.name, nav: c.nav, origNav: c.nav, ltOwn: c.ltOwn, ro: !S.writable(tx) });
      st.ctext[e.name] = tx;
    }
    st.crafts.sort(function (a, b) { return (a.name || "").localeCompare(b.name || ""); });
    var now = new Date();
    $("cardState").textContent = "Card open: QuadDeck " + (ver || "?") + ", " + st.crafts.length + " quad" + (st.crafts.length === 1 ? "" : "s") + ", read at " +
      String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0");
    var own = st.crafts.filter(function (c) { return c.ltOwn; }).map(function (c) { return c.name; });
    msg(own.length ? "TXled here is the radio's; " + own.join(", ") + " keep their own looks (set on the radio)." : "");
    render();
  }
  async function save() {
    if (!st.sd) return;
    var ch = changes(); if (!ch.length) return;
    $("save").disabled = true; msg("Saving...");
    var jobs = [], d = st.cdir;
    try {
      if (!d) d = st.cdir = await st.qd.getDirectoryHandle("crafts", { create: true });
      var lch = {}, sch = {};
      ch.forEach(function (c) { if (c.it && c.it.f === "lights") lch[c.it.k] = val(c.it); else if (c.it) sch[c.it.k] = val(c.it); });
      if (Object.keys(lch).length) jobs.push({ dir: st.qd, name: "lights.txt", bak: "lights.txt.bak", old: st.text.lights, now: S.editLights(st.text.lights, lch) });
      if (Object.keys(sch).length) jobs.push({ dir: d, name: "settings.txt", bak: "settings.bak", old: st.text.settings, now: S.editSettings(st.text.settings, sch) });
      ch.forEach(function (c) { if (c.craft) jobs.push({ dir: d, name: c.craft.file, bak: c.craft.uid + ".bak", old: st.ctext[c.craft.file], now: S.editCraft(st.ctext[c.craft.file], c.craft.nav) }); });
      if (st.cur.settings.Accent !== st.orig.settings.Accent && st.themeYml)
        jobs.push({ dir: st.thDir, name: "theme.yml", bak: "theme.yml.bak", old: st.themeYml, now: S.themeAccent(st.themeYml, st.cur.settings.Accent), theme: true });
      // each file as read when the card was opened, or none is written (the radio may have saved it since)
      for (var j of jobs) if (!(await S.unchanged(j.dir, j.name, j.old))) throw Object.assign(new Error(j.name + " changed on the card since it was opened. Nothing saved: open the card again."), { stale: true });
      for (var k of jobs) await S.replaceFile(k.dir, k.name, k.old, k.now, { dir: k.dir, name: k.bak });   // what was there kept as .bak, read back
    } catch (e) { msg("Not saved: " + e.message + (e.stale ? "" : " The files from before are kept beside them as .bak."), "err"); renderSave(); return; }
    jobs.forEach(function (j) {
      if (j.theme) st.themeYml = j.now;
      else if (j.name === "lights.txt") st.text.lights = j.now; else if (j.name === "settings.txt") st.text.settings = j.now; else st.ctext[j.name] = j.now;
    });
    st.last = jobs;
    st.orig = { lights: Object.assign({}, st.cur.lights), settings: Object.assign({}, st.cur.settings) };
    st.crafts.forEach(function (c) { c.origNav = c.nav; });
    st.hist = [];
    msg("Saved " + ch.length + " change" + (ch.length > 1 ? "s" : "") + " and read back. The radio uses them the next time the widget starts.", "ok");
    render();
  }
  function undo() {
    var h = st.hist.pop(); if (!h) return;
    if (h.craft) setNav(h.craft, h.v, true); else setVal(h.it, h.v, true);
  }
  $("pick").onclick = openCard;
  $("save").onclick = save;
  $("undo").onclick = undo;
  document.addEventListener("keydown", function (e) {
    if ((e.ctrlKey || e.metaKey) && !e.shiftKey && e.key.toLowerCase() === "z" && !/INPUT|SELECT|TEXTAREA/.test(document.activeElement.tagName)) { e.preventDefault(); undo(); }
  });
  if (!window.showDirectoryPicker) { $("noapi").hidden = false; $("pick").disabled = true; }
  window.addEventListener("beforeunload", function (e) { if (st.sd && changes().length) { e.preventDefault(); e.returnValue = ""; } });
  render();
})();
