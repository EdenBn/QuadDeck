"use strict";
var FILES = /*FILES*/{};
var MONO = /*MONO*/{};       // QuadDeck mono, for black-and-white radios: untested on a real radio
var $ = function (id) { return document.getElementById(id); };
var S = { sd: null, radio: null, models: [], text: {}, src: null, update: null, rings: null, free: [], ledOff: true, six: null, accent: 0 };

function step(n) {
  for (var i = 0; i <= 8; i++) $("s" + i).hidden = i !== n;
  if (n < 6) {                                   // 6-8: versions, radio settings, bind phrase: side pages off the radio's step
    [].forEach.call($("steps").children, function (li, i) { li.className = i === n ? "on" : i < n ? "done" : ""; });
    $("steps").setAttribute("aria-label", "Step " + (n + 1) + " of 6");
  }
  if (window.scrollY > 200) window.scrollTo({ top: 0, behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  RIG.n = n; if (RIG.r && RIG.awake) RIG.r.focus(LIT[n]);
  var h = $("s" + n).querySelector("h1, h2"); if (h && n) { h.tabIndex = -1; h.focus({ preventScroll: true }); }
}

// what each step is about stays lit: the switches it read, the screen for the model, the rings for the lights
var LIT = [[], ["SA", "SB", "SC", "SD", "SE", "SF"], ["screen"], ["L", "R", "keys"], [], ["screen"], [], ["screen"], []];
// the radio, drawn: a TX15 asleep until the card is read, then the detected radio wakes with the lights' hello
var RIG = { r: null, leds: null, mk: null, specs: null };
Promise.all([import("./radio2d.js"), import("./radios.js")]).then(function (m) {
  RIG.mk = m[0].radio2d; RIG.specs = m[1];
  draw(m[1].TX15);
}).catch(function () { $("rest").textContent = ""; });
function draw(spec) {
  var rig = $("rig"), old = rig.querySelector("svg"); if (old) old.remove();
  RIG.r = RIG.mk(rig, spec, spec.board === "tx15" ? { view: [0, 0, 1100, 1180] } : {}); RIG.spec = spec;
  RIG.r.el.classList.add("flat"); RIG.r.focus(LIT[RIG.n || 0]);
  if (!RIG.leds) { RIG.leds = window.QDLeds(rig, "v=1\non=1\nground=look\nair=look\n"); RIG.leds.onLed(function (i, r, g, b) { if (RIG.awake && !(RIG.noRings && i < 20)) RIG.r.led(i, r, g, b); }); }
  RIG.r.state({ link: false });
}
function wake(board) {
  if (!RIG.r) return;
  var spec = Object.values(RIG.specs).filter(function (x) { return x.board === board; })[0];
  if (spec && spec !== RIG.spec) draw(spec);
  RIG.awake = true; $("rest").hidden = true;
  RIG.r.el.classList.toggle("other", !spec);       // a radio we can't draw yet: the TX15 stands in, quietly
  if (!(spec || RIG.spec).screen.mono) RIG.r.screen($("screenPic"));
  RIG.leds.state({ link: false }); RIG.leds.act("hello");
}
function esc(t) { return String(t).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
async function dirOf(d, name, create) { return d.getDirectoryHandle(name, { create: !!create }); }
async function readText(d, name) { var f = await (await d.getFileHandle(name)).getFile(); return f.text(); }
async function writeFile(d, name, data) {
  var w = await (await d.getFileHandle(name, { create: true })).createWritable();
  await w.write(data); await w.close();
}
async function exists(d, name, kind) {
  try { await (kind === "dir" ? d.getDirectoryHandle(name) : d.getFileHandle(name)); return true; } catch (e) { return false; }
}

// 1. connect
if (!window.showDirectoryPicker) { $("noapi").hidden = false; $("pickSd").disabled = true; }
$("pickSd").onclick = async function () {
  $("e0").hidden = true;
  try {
    var sd = await showDirectoryPicker({ id: "quaddeck-sd", mode: "readwrite" });
    var top = [];
    for await (var [n, h] of sd.entries()) if (h.kind === "directory") top.push(n);
    if (top.indexOf("RADIO") < 0 || top.indexOf("MODELS") < 0) throw new Error("That folder has no RADIO and MODELS folders. Choose the radio's SD card itself.");
    var radioYml = await readText(await dirOf(sd, "RADIO"), "radio.yml");
    S.sd = sd; S.radio = QD.radioInfo(radioYml, top); S.radioYml = radioYml; S.theme = QD.themeOf(radioYml);
    S.themeWas = null; try { S.themeWas = (await readText(await dirOf(await dirOf(sd, "THEMES"), "QuadDeck"), "was.txt")).trim() || null; } catch (e) { }
    var md = await dirOf(sd, "MODELS"); S.models = []; S.text = {};
    for await (var [mn, mh] of md.entries()) {
      if (mh.kind !== "file" || !/^model\d+\.yml$/.test(mn)) continue;
      var t = await (await mh.getFile()).text();
      S.text[mn] = t; S.models.push(QD.modelInfo(mn, t));
    }
    S.models.sort(function (a, b) { return parseInt(a.file.slice(5)) - parseInt(b.file.slice(5)); });
    S.facts = QD.radioFacts(radioYml); S.qd = null;
    try {
      var qdir = await dirOf(await dirOf(sd, "WIDGETS"), "QuadDeck"), v = /VERSION = "([^"]+)"/.exec(await readText(qdir, "main.lua"));
      var crafts = 0; try { for await (var [cn] of (await dirOf(qdir, "crafts")).entries()) if (/^[0-9A-F]{8,}\.txt$/.test(cn)) crafts++; } catch (e) { }
      S.qd = { version: v ? v[1] : "?", crafts: crafts };
      try { S.accent = QDS.settingsOf(await readText(await dirOf(qdir, "crafts"), "settings.txt")).Accent; } catch (e) { }   // keep the one in use
    } catch (e) { }
    showRadio(); step(1);
  } catch (e) {
    if (e.name === "AbortError") return;
    $("e0").textContent = e.message; $("e0").hidden = false;
  }
};

// 2. radio
function boardSpec() { return QD.SPECS[$("board").value] || null; }
function showRadio() {
  S.monoOk = false;
  var r = S.radio, f = S.facts, opts = Object.keys(QD.SPECS).map(function (k) { return [k, QD.SPECS[k].name]; });
  opts.sort(function (a, b) { return a[1] < b[1] ? -1 : 1; });
  $("board").innerHTML = opts.map(function (o) { return '<option value="' + o[0] + '">' + esc(o[1]) + "</option>"; }).join("") +
    '<option value="">Another radio</option>';
  $("board").value = QD.SPECS[r.board] ? r.board : "";
  $("pickBoard").hidden = !!r.spec || r.mono;
  $("other1").hidden = !r.spec && !r.mono;
  var name = r.spec ? r.spec.name : "board \"" + (r.board || "?") + "\"";
  $("hello").textContent = r.spec ? "Hello, " + r.spec.name.replace(/^\S+ /, "").split(" /")[0] + "." : "Hello.";
  $("helloSub").textContent = r.spec ? "This is a " + name + "." : r.mono ? "This is a black-and-white radio (" + name + ")." : "We couldn't tell which radio this is (" + name + "). Pick it below.";
  var cur = S.models.filter(function (m) { return m.file === r.current; })[0];
  var F = [[r.version ? r.version.text : "?", "EdgeTX"], [f.link || "?", f.link === "none" ? "no radio link inside" : "inside, the radio link"],
    [f.mode ? "Mode " + f.mode : "?", "sticks"], [f.hours !== null ? f.hours + " h" : "?", "switched on, in all"],
    [String(S.models.length), S.models.length === 1 ? "model" : "models" + (cur ? ", " + cur.name + " in use" : "")],
    [S.qd ? S.qd.version : "Not yet", S.qd ? "QuadDeck" + (S.qd.crafts ? ", " + S.qd.crafts + " craft" + (S.qd.crafts > 1 ? "s" : "") + " known" : "") : "QuadDeck"]];
  $("facts").classList.add("pre");
  $("facts").innerHTML = F.map(function (x, i) { return '<div style="transition-delay:' + i * 70 + 'ms"><b>' + esc(x[0]) + "</b><span>" + esc(x[1]) + "</span></div>"; }).join("");
  requestAnimationFrame(function () { requestAnimationFrame(function () { $("facts").classList.remove("pre"); }); });
  var KIND = { "3POS": "3-position", "2POS": "2-position", TOGGLE: "button, held", NONE: "off" };
  var sw = Object.keys(f.switches).filter(function (k) { return f.switches[k].type !== "NONE"; });
  // the six buttons read as one line when they're all alike
  var six = sw.filter(function (k) { return /^SW\d$/.test(k); }), same = six.length > 1 && six.every(function (k) { return f.switches[k].type === f.switches[six[0]].type && !f.switches[k].name; });
  var rows = (same ? sw.filter(function (k) { return six.indexOf(k) < 0; }) : sw).map(function (k) { var s = f.switches[k]; return "<li><b>" + esc(k) + "</b>" + esc(s.name ? s.name + ", " : "") + esc(KIND[s.type] || s.type) + "</li>"; });
  if (same) rows.push("<li><b>" + six[0] + " to " + six[six.length - 1] + "</b>" + esc(KIND[f.switches[six[0]].type] || f.switches[six[0]].type) + "</li>");
  $("sws").innerHTML = rows.join("");
  $("swLead").hidden = !sw.length;
  wake(r.board);
  checkRadio();
  showUndo();
  qdNews();
}
// one line when QuadDeck itself has news: a newer release than this page, or the card's version against it.
// GitHub unreachable = the card line only.
async function qdNews() {
  var latest = null;
  try { var r = await fetch("https://api.github.com/repos/EdenBn/QuadDeck/releases/latest"); if (r.ok) latest = (await r.json()).tag_name; } catch (e) { }
  var u = QDV.qdUpdate(pageVersion(), S.qd && S.qd.version, latest), el = $("qdNew");
  el.hidden = !u;
  if (u) { el.className = "note" + (u.kind === "card" ? "" : " err"); el.innerHTML = esc(u.text).replace("the QuadDeck page", ext("https://edenbn.github.io/QuadDeck/setup.html", "the QuadDeck page")); }
}

// back to how it was: the theme you had, or a whole backup this page made put back on the card
function showUndo() {
  var mine = S.theme === "QuadDeck";
  $("undo").hidden = !(S.qd || mine); $("undoMsg").innerHTML = "";
  $("undoTheme").hidden = !mine;
  $("undoTheme").textContent = "Put back " + (S.themeWas || "EdgeTX Default");
  $("undoSub").textContent = (mine ? "The radio uses the QuadDeck theme. " : "") + "A backup this page made can go back on the card: everything in it as it was, and what QuadDeck added removed.";
}
// RADIO/radio.yml rewritten: stopped if it changed on the card since it was read (e.stale), the file from before
// copied to WIDGETS/QuadDeck/backup first, then written and read back. Returns the copy's name.
async function writeRadioYml(t) {
  var bd = await ensureDir(S.sd, "WIDGETS/QuadDeck/backup"), bn = await QDS.freshName(bd, "radio.yml." + QDS.stamp());
  await QDS.replaceFile(await dirOf(S.sd, "RADIO"), "radio.yml", S.radioYml, t, { dir: bd, name: bn });
  S.radioYml = t; S.theme = QD.themeOf(t); return bn;
}
$("undoTheme").onclick = async function () {
  var t = QD.setTheme(S.radioYml, S.themeWas || "EdgeTX Default");
  if (!t) { $("undoMsg").innerHTML = '<div class="note err">This radio.yml is not one this page can change. Pick a theme on the radio: SYS, Themes.</div>'; return; }
  try { var bn = await writeRadioYml(t); stage(true); $("undoMsg").innerHTML = '<div class="note ok">The radio uses <b>' + esc(S.theme) + "</b> again. QuadDeck's theme stays in THEMES, to pick on the radio any time. The file from before is <code>WIDGETS/QuadDeck/backup/" + esc(bn) + "</code>.</div>"; $("undoTheme").hidden = true; }
  catch (e) { stage(false); $("undoMsg").innerHTML = '<div class="note err">' + esc(e.message) + "</div>"; }
};
// a backup made here holds MODELS, RADIO, WIDGETS, SCRIPTS, IMAGES (or the whole card). Put back: the card's
// files it would replace or remove are copied first into "before-restore-<time>" in that backup folder.
var ADDED = ["WIDGETS/QuadDeck", "THEMES/QuadDeck", "SCRIPTS/TOOLS/QD_Find.lua", "IMAGES/quaddeck.png", "SCRIPTS/QuadDeck", "SCRIPTS/TELEMETRY/qd.lua"];
$("undoAll").onclick = async function () {
  var bak;
  try { bak = await showDirectoryPicker({ id: "quaddeck-backup", mode: "readwrite" }); } catch (e) { return; }
  var top = []; for await (var [n, h] of bak.entries()) if (h.kind === "directory") top.push(n);
  if (top.indexOf("RADIO") < 0 || top.indexOf("MODELS") < 0) { $("undoMsg").innerHTML = '<div class="note err">That folder is not a backup of the card: pick the "QuadDeck-backup-sd-..." folder itself.</div>'; return; }
  var files = (await listAll(bak, "", [])).filter(function (f) { return !/^before-restore-/.test(f.path); });
  var gone = [];                                       // what QuadDeck added that the backup doesn't have
  for (var a of ADDED) {
    var inBak = files.some(function (f) { return f.path === a || f.path.indexOf(a + "/") === 0; });
    var parts = a.split("/"), last = parts.pop(), d = S.sd, here = true;
    try { for (var p of parts) d = await dirOf(d, p); here = await exists(d, last, a.indexOf(".") > 0 ? "file" : "dir"); } catch (e) { here = false; }
    if (here && !inBak) gone.push(a);
  }
  var md = await dirOf(S.sd, "MODELS");
  for (var m of S.models) if (m.quaddeck && !files.some(function (f) { return f.path === "MODELS/" + m.file; })) gone.push("MODELS/" + m.file);
  $("undoMsg").innerHTML = '<div class="note"><b>Put this backup back?</b><br>' + files.length + " files go back on the card as they were" +
    (gone.length ? ", and " + gone.map(function (g) { return "<code>" + esc(g) + "</code>"; }).join(", ") + " " + (gone.length > 1 ? "are" : "is") + " removed" : "") +
    ". Changes made on the radio since then (models, settings) are lost; the card's current files are copied into the backup folder first.</div>" +
    '<div class="row"><button class="btn primary" id="undoGo">Put back ' + files.length + ' files</button><button class="btn" id="undoNo">Cancel</button></div>';
  $("undoNo").onclick = function () { $("undoMsg").innerHTML = ""; };
  $("undoGo").onclick = async function () {
    $("undoGo").disabled = true; lastSix = -1;
    var say = function (t) { $("undoMsg").innerHTML = '<div class="note">' + esc(t) + "</div>"; };
    var keep = null;
    try {
      var n = 0; keep = (await QDS.freshDir(bak, "before-restore-" + QDS.stamp())).dir;
      var save = async function (path) {
        var ps = path.split("/"), fn = ps.pop(), d = S.sd;
        try { for (var q of ps) d = await dirOf(d, q); var fh = await d.getFileHandle(fn); }
        catch (e) { return; }                            // not on the card: nothing to keep
        await writeFile(await ensureDir(keep, ps.join("/")), fn, await fh.getFile());
      };
      for (var f of files) { await save(f.path); bar(++n / files.length * 0.3); }
      for (var g of gone) {
        if (/\.\w+$/.test(g)) await save(g);
        else { var gd = S.sd; for (var q2 of g.split("/")) gd = await dirOf(gd, q2); for (var e2 of await listAll(gd, g + "/", [])) await save(e2.path); }
      }
      stage(true); say("Putting back " + files.length + " files...");
      n = 0;
      for (var f2 of files) {
        var ps2 = f2.path.split("/"), fn2 = ps2.pop();
        await writeFile(await ensureDir(S.sd, ps2.join("/")), fn2, await f2.h.getFile());
        bar(0.3 + ++n / files.length * 0.65);
      }
      var short = await QDS.differ(S.sd, files);
      if (short.length) throw new Error(short.length + " file" + (short.length > 1 ? "s don't" : " doesn't") + " match the backup's size on the card (" + short.slice(0, 3).join(", ") + (short.length > 3 ? "..." : "") + ").");
      for (var g2 of gone) { var gp = g2.split("/"), gl = gp.pop(); await (await ensureDir(S.sd, gp.join("/"))).removeEntry(gl, { recursive: true }); }
      bar(1); stage(true); if (RIG.leds) RIG.leds.act("loading", false);
      $("undoMsg").innerHTML = '<div class="note ok"><b>Done.</b> The card is as it was in that backup. What it had before this is in <code>' + esc(keep.name) + "</code> inside the backup folder. Eject the drive, then unplug the radio.</div>";
    } catch (err) {
      stage(false); if (RIG.leds) RIG.leds.act("loading", false);
      $("undoMsg").innerHTML = '<div class="note err">Stopped: ' + esc(err.message) + " The backup's own files are as they were" +
        (keep ? "; the card's files from before this are in <code>" + esc(keep.name) + "</code> inside the backup folder. The card may be part way back: restore again, or copy those files back." : ". Nothing on the card changed.") + "</div>";
    }
  };
};
function checkRadio() {
  var r = S.radio, sp = boardSpec(), msg = "", ok = true;
  $("touchQ").hidden = sp ? sp.touch !== null : r.mono; $("touchMono").hidden = !!sp;
  var tq = document.querySelector('input[name="touch"]:checked');
  var touch = sp && sp.touch !== null ? sp.touch : tq ? tq.value === "yes" : null;
  // black-and-white: known from the board, or picked when it isn't; the untested version only once the user goes on
  S.mono = !sp && (r.mono || !!tq && tq.value === "mono");
  if (!r.versionOk) { ok = false; msg = "QuadDeck needs EdgeTX 2.11 or newer (this card: " + (r.version ? r.version.text : "unknown") + "). Update EdgeTX first."; }
  else if (S.mono) {
    $("radioMsg").innerHTML = '<div class="note"><b>' + esc(QD.MONO_NOTE) + '</b></div><label class="pick"><input type="checkbox" id="monoOk"' + (S.monoOk ? " checked" : "") +
      "><span><b>Go on</b> with the untested version for black-and-white radios.</span></label>";
    $("monoOk").onchange = function () { S.monoOk = this.checked; $("next1").disabled = !this.checked; };
    $("next1").disabled = !S.monoOk; return;
  }
  else if (!r.colour) { ok = false; msg = sp ? "This is a black-and-white radio. QuadDeck runs on colour touch-screen radios only, for now." : "This looks like a black-and-white radio. If it is, choose \"No, a black-and-white screen\" above."; }
  else if (touch === false) { ok = false; msg = "QuadDeck needs a touch screen, for now. This radio has none."; }
  else if (touch === null) { ok = false; msg = ""; }
  else if (sp && sp.size !== "480x320" && sp.size !== "480x272") { ok = false; msg = "This screen (" + sp.size + ") is too small for QuadDeck's pages, for now."; }
  else if (sp && !sp.checked) msg = "QuadDeck is tested on the TX15. This radio should work; tell us if something looks wrong.";
  $("radioMsg").innerHTML = msg ? '<div class="note' + (ok ? "" : " err") + '">' + esc(msg) + "</div>" : "";
  $("next1").disabled = !ok;
}
$("board").onchange = checkRadio;
document.querySelectorAll('input[name="touch"]').forEach(function (i) { i.onchange = checkRadio; });
$("back1").onclick = function () { step(0); };
$("other1").onclick = function () { $("pickBoard").hidden = false; $("other1").hidden = true; $("board").focus(); };
$("next1").onclick = function () { showModels(); step(2); };

// 3. model
function showModels() {
  var sug = QD.suggestSource(S.models, S.radio.current), qd = S.models.filter(function (m) { return m.quaddeck; })[0];
  var KIND = { elrs: "ELRS", sim: "no radio module", other: "other radio link" };
  var h = "";
  if (qd) h += '<p class="muted">You already have a QuadDeck model. Update it, or make another one.</p>' +
    pick("src", "update:" + qd.file, "<b>Update my QuadDeck model</b> <small>" + esc(qd.name) + " · " + qd.file + '</small><span class="tag acc">suggested</span>', true);
  S.models.forEach(function (m) {
    if (m.quaddeck || !m.valid) return;
    h += pick("src", m.file, "<b>" + esc(m.name) + "</b> <small>" + m.file + "</small>" +
      '<span class="tag">' + KIND[m.kind] + "</span>" + (m.file === S.radio.current ? '<span class="tag">in use</span>' : "") +
      (!qd && m.file === sug ? '<span class="tag acc">suggested</span>' : "") +
      (m.kind === "sim" ? "<br><small>No radio link: fine for sims; for real quads pick your ELRS model.</small>" : ""), !qd && m.file === sug);
  });
  $("models").innerHTML = h || '<div class="note err">No EdgeTX models found on this card.</div>';
  $("next2").disabled = !document.querySelector('input[name="src"]:checked');
  document.querySelectorAll('input[name="src"]').forEach(function (i) { i.onchange = function () { $("next2").disabled = false; }; });
}
function pick(name, value, html, on, type) {
  return '<label class="pick"><input type="' + (type || "radio") + '" name="' + name + '" value="' + esc(value) + '"' + (on ? " checked" : "") + "><span>" + html + "</span></label>";
}
$("back2").onclick = function () { step(1); };
$("next2").onclick = function () {
  var v = document.querySelector('input[name="src"]:checked').value;
  S.update = v.indexOf("update:") === 0 ? v.slice(7) : null;
  S.src = S.update || v;
  if (S.mono) { S.rings = null; S.free = []; S.ledOff = false; showPlan(); step(4); return; }   // no lights, looks or theme
  showLights(); step(3);
};

// 4. lights: rings, the six buttons, the model's own LED script
// the accent (settings Accent; THEMES/QuadDeck takes the same colour): the drawn screen shows it while it is picked
function accentScreen(i) {
  var c = "#" + QDS.ACCENTS[i][1], t = function (x, y, s, f, w) { return '<text x="' + x + '" y="' + y + '" fill="' + f + '" font-size="15" font-family="Roboto,sans-serif"' + (w ? ' font-weight="700"' : "") + ">" + s + "</text>"; };
  var g = '<rect width="480" height="320" fill="#1c1c1c"/><rect x="4" y="4" width="84" height="36" rx="6" fill="#2e2e2e"/>' + t(18, 27, "&lt; Back", "#ebebeb") + t(100, 28, "Settings", "#ebebeb", 1);
  ["Screen", "Alerts", "About"].forEach(function (n, k) {
    g += '<rect x="' + (4 + k * 159) + '" y="50" width="154" height="96" rx="8" fill="#2e2e2e"' + (k ? "" : ' stroke="' + c + '" stroke-width="3"') + "/>" + t(16 + k * 159, 76, n, "#ebebeb", 1);
  });
  g += '<rect x="20" y="170" width="440" height="6" rx="3" fill="#424242"/><rect x="20" y="170" width="290" height="6" rx="3" fill="' + c + '"/><circle cx="310" cy="173" r="11" fill="#ebebeb"/>';
  ["AIR75", "TUNE", "LINK", "SWITCH", "CRAFT"].forEach(function (n, k) {
    g += '<rect x="' + (4 + k * 82) + '" y="278" width="78" height="38" rx="6" fill="' + (k === 4 ? c : "#2e2e2e") + '"/><text x="' + (43 + k * 82) + '" y="302" text-anchor="middle" font-size="14" font-family="Roboto,sans-serif" fill="' + (k === 4 ? "#1c1c1c" : "#ebebeb") + '">' + n + "</text>";
  });
  return { src: "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 480 320">' + g + "</svg>") };
}
function showAccent() { if (RIG.r && RIG.awake && !(RIG.spec || {}).screen.mono) RIG.r.screen(accentScreen(S.accent)); }
function screenBack() { if (RIG.r && RIG.awake && !(RIG.spec || {}).screen.mono) RIG.r.screen($("screenPic")); }
function showLights() {
  var sp = boardSpec() || {}, t = S.text[S.src], h = "";
  $("looks").innerHTML = QDS.ACCENTS.map(function (a, i) {
    return '<label class="swatch" title="' + a[0] + '"><input type="radio" name="accent" value="' + i + '"' + (i === S.accent ? " checked" : "") + ' aria-label="' + a[0] + '"><i style="background:#' + a[1] + '"></i><span>' + a[0] + "</span></label>";
  }).join("");
  $("looks").onchange = function (e) { S.accent = +e.target.value; showAccent(); };
  showAccent();
  if (sp.rings === "ask") {
    h += "<p><b>Are LED rings fitted on your gimbals?</b><br><small>The TX15 Max has them; some radios don't.</small></p>" +
      pick("rings", "1", "Yes, rings are fitted", false) + pick("rings", "0", "No rings", false);
  }
  var six = sp.six === true ? QD.sixPos(t) : [];
  if (sp.six === "ask") {
    h += "<p><b>Does your radio have six lit buttons (SW1 to SW6)?</b></p>" + pick("hasSix", "1", "Yes", false) + pick("hasSix", "0", "No", false);
    six = QD.sixPos(t);
  }
  S.six = six;
  var set = six.filter(function (s) { return !s.free; });
  if (six.length) {
    h += '<div id="sixBox"' + (sp.six === "ask" ? " hidden" : "") + "><p><b>The six buttons SW1 to SW6</b><br><small>QuadDeck can light the free ones (arm state, link, pack). A button set as a switch keeps its own colours.</small></p>";
    if (!set.length) h += '<div class="note ok">All six are free in this model: QuadDeck can use them.</div>';
    else {
      h += "<p>In <b>" + esc(S.models.filter(function (m) { return m.file === S.src; })[0].name) + "</b> these are set as switches. Tick the ones you don't use, to free them in the QuadDeck model (the model you picked is not changed):</p>";
      set.forEach(function (s) {
        var used = s.uses.length ? "used in: " + s.uses.join(", ") + ". Keep it unless you know you don't need it." : "not used anywhere in the model";
        h += pick("free", s.id, "<b>" + s.id + "</b>" + (s.name ? " " + esc(s.name) : "") + ' <span class="tag">' + esc(s.type) + "</span><br><small>" + used + "</small>", !s.uses.length, "checkbox");
      });
    }
    h += "</div>";
  }
  var leds = QD.ledFunctions(t).filter(function (f) { return f.active; });
  if (leds.length) {
    h += "<p><b>Your model's own LED script</b> (" + esc(leds.map(function (f) { return f.script; }).join(", ")) + ")<br><small>QuadDeck pauses it while TXled is on and puts it back when you turn TXled off. Turn it off in the QuadDeck model, and TXled off means dark.</small></p>" +
      pick("ledOff", "1", "Turn it off in the QuadDeck model", true) + pick("ledOff", "0", "Keep it", false);
  }
  if (!h) h = '<p class="muted">This radio has no LEDs QuadDeck drives. Nothing to set here.</p>';
  $("lights").innerHTML = h;
  function chk() {
    var hs = document.querySelector('input[name="hasSix"]:checked');
    if ($("sixBox") && hs) $("sixBox").hidden = hs.value !== "1";
    $("next3").disabled = (sp.rings === "ask" && !document.querySelector('input[name="rings"]:checked')) ||
      (sp.six === "ask" && !hs);
  }
  $("lights").onchange = function (e) {
    if (e.target.name === "rings") ringShow(e.target.value === "1");
    chk();
  };
  chk();
}
// Yes: the rings show off the rainbow; No: they go dark (LEDs 0-19 are the two rings)
function ringShow(on) {
  if (!RIG.leds) return;
  RIG.noRings = !on;
  if (!on) for (var i = 0; i < 20; i++) RIG.r.led(i, 0, 0, 0);
  RIG.leds.act("theme", on ? "birthday" : "");
}
$("back3").onclick = function () { if (RIG.leds) RIG.leds.act("theme", ""); screenBack(); step(2); };
$("next3").onclick = function () {
  var r = document.querySelector('input[name="rings"]:checked'), hs = document.querySelector('input[name="hasSix"]:checked');
  var lo = document.querySelector('input[name="ledOff"]:checked');
  S.rings = r ? +r.value : null;
  S.free = hs && hs.value === "0" ? [] : [].map.call(document.querySelectorAll('input[name="free"]:checked'), function (i) { return i.value; });
  S.ledOff = lo ? lo.value === "1" : false;
  if (RIG.leds) RIG.leds.act("theme", "");
  screenBack(); showPlan(); step(4);
};

// what the install reads or writes: backing up these covers every change, in seconds rather than minutes
var BAK_DIRS = ["MODELS", "RADIO", "WIDGETS", "SCRIPTS", "IMAGES"];
function bakWhole() { var b = document.querySelector('input[name="bak"]:checked'); return b && b.value === "all"; }
function bakLine() {
  $("bakLine").innerHTML = bakWhole() ? "Back up the whole card, every file, to a folder you choose, and check it. This takes minutes."
    : "Back up " + BAK_DIRS.map(function (d) { return "<code>" + d + "</code>"; }).join(", ") + " to a folder you choose, and check it: every file the install changes, and your models and radio settings.";
}
document.querySelectorAll('input[name="bak"]').forEach(function (i) { i.onchange = bakLine; });

// 5. the plan
function showPlanLines() {
  var li = $("themeLine");
  if (li) li.innerHTML = S.theme === "QuadDeck" ? "Update the QuadDeck theme (in use already)."
    : S.useTheme ? "Use the <b>QuadDeck theme</b>, so EdgeTX's menus and the wheel's frame match QuadDeck: one line in <code>RADIO/radio.yml</code> (was " + esc(S.theme || "?") + "). The first page here puts yours back any time."
    : "Add the QuadDeck theme to <code>THEMES</code> (this radio's settings file has no theme line: pick it in SYS, Themes).";
}
function modelName(f) { var m = S.models.filter(function (x) { return x.file === f; })[0]; return m ? m.name : f; }
function showPlan() {
  var p = [], target = S.update || QD.nextModelFile(S.models.map(function (m) { return m.file; }));
  S.target = target;
  p = QD.planLines({ mono: S.mono, update: S.update, target: target, appMode: S.radio.appMode, srcName: esc(modelName(S.src)),
    free: S.free, ledOff: S.ledOff, accent: QDS.ACCENTS[S.accent][0], rings: S.rings });
  $("plan").innerHTML = p.map(function (x) { return "<li>" + x + "</li>"; }).join("");
  // the radio's own look is part of QuadDeck: without the theme every control gets EdgeTX's blue outline (a theme, set once;
  // the first page puts the old one back)
  S.useTheme = !S.mono && QD.setTheme(S.radioYml, "QuadDeck") !== null;
  showPlanLines();
  bakLine();
  $("agree").checked = false; $("go").disabled = true;
}
$("agree").onchange = function () { $("go").disabled = !this.checked; };
$("back4").onclick = function () { step(S.mono ? 2 : 3); };

// 6. install
function log(t) { $("log").textContent += t + "\n"; $("log").scrollTop = 1e9; }
function stat(t) { $("status").textContent = t; }
async function listAll(d, base, out) {
  for await (var [n, h] of d.entries()) {
    if (h.kind === "directory") await listAll(h, base + n + "/", out);
    else out.push({ path: base + n, h: h });
  }
  return out;
}
async function ensureDir(root, path) {
  var d = root, parts = path.split("/");
  for (var i = 0; i < parts.length; i++) if (parts[i]) d = await dirOf(d, parts[i], true);
  return d;
}
// the radio's own write lights: SW1-SW6 fill with the bar, green flash per stage, red if it stops
var lastSix = -1;
function bar(v) {
  $("bar").value = v;
  var n = Math.round(v * 6);
  if (RIG.leds && n !== lastSix) { lastSix = n; RIG.leds.act("loading", v); }
}
function stage(ok) { if (RIG.leds) RIG.leds.act("flash", ok); }
// the card's files copied to a new dated folder in bakRoot (never one already there), then checked by count and size;
// throws before anything on the card changes
async function backupTo(bakRoot, all, prog) {
  var nb = await QDS.freshDir(bakRoot, "QuadDeck-backup-sd-" + QDS.stamp()), name = nb.name, bak = nb.dir;
  for (var i = 0; i < all.length; i++) {
    var f = await all[i].h.getFile(), parts = all[i].path.split("/"), fn = parts.pop();
    await writeFile(await ensureDir(bak, parts.join("/")), fn, f);
    prog(i + 1, all.length);
  }
  var got = await listAll(bak, "", []);
  if (got.length < all.length) throw new Error("The backup has " + got.length + " of " + all.length + " files. Stopped; the card is untouched.");
  var short = await QDS.differ(bak, all);
  if (short.length) throw new Error(short.length + " file" + (short.length > 1 ? "s" : "") + " in the backup differ in size (" + short.slice(0, 3).join(", ") + "). Stopped; the card is untouched.");
  return name;
}
function bytes(b64) { var s = atob(b64), a = new Uint8Array(s.length); for (var i = 0; i < s.length; i++) a[i] = s.charCodeAt(i); return a; }

$("go").onclick = async function () {
  var bakRoot;
  try { bakRoot = await showDirectoryPicker({ id: "quaddeck-backup", mode: "readwrite" }); }
  catch (e) { return; }
  step(5); $("go").disabled = true; lastSix = -1; bar(0);
  try {
    // backup, checked by count and size
    stat("Reading the card...");
    var all = [];
    if (bakWhole()) await listAll(S.sd, "", all);
    else for (var bd of BAK_DIRS) if (await exists(S.sd, bd, "dir")) await listAll(await dirOf(S.sd, bd), bd + "/", all);
    var name = await backupTo(bakRoot, all, function (i, n) { bar(i / n * 0.8); stat("Backing up " + i + " / " + n); });
    log("Backup checked: " + all.length + " files in " + name + "."); stage(true);

    if (S.mono) await installMono(); else await installColour();

    // the model
    stat("Making the model...");
    var md = await dirOf(S.sd, "MODELS"), t;
    if (S.mono) {                                // the script qd as the model's only telemetry screen
      t = S.update ? QD.onlyTelemetryScript(S.text[S.update], "qd") : QD.makeMonoModel(S.text[S.src]);
      if (!t) throw new Error("MODELS/" + S.target + " is not a model file this page can change. QuadDeck's files are installed; set its telemetry screen to the script qd on the radio.");
    }
    else if (S.update) t = QD.updateModel(S.text[S.update], S.radio.appMode) || S.text[S.update];
    else t = QD.makeModel(S.text[S.src], S.radio.appMode);
    if (S.free.length) t = QD.freeSixPos(t, S.free);
    if (S.ledOff && !S.update) t = QD.ledFunctionsOff(t);
    if (S.update && t === S.text[S.update]) log("Your QuadDeck model was up to date.");
    else {                                       // the file as read when the card was opened (a new one: not there), read back after
      await QDS.replaceFile(md, S.target, S.text[S.target], t); S.text[S.target] = t;
      log((S.update ? "Updated " : "Made ") + "MODELS/" + S.target + ", read back.");
    }
    bar(1); stat("");
    $("doneWhat").textContent = "Backup in \"" + name + "\". QuadDeck is installed" + (S.update ? " and your model updated." : " and the model \"QuadDeck\" is ready.");
    if (S.mono) $("doneSteps").innerHTML = "<li>Eject the drive on this computer, then unplug the radio.</li><li>Select the model <b>QuadDeck</b>.</li>" +
      "<li>Open its telemetry screen: the TELE key, or on a radio without one the key its manual names (often PAGE, or a long press of it).</li>" +
      "<li>PAGE goes to the next group, the wheel to the next screen in it, ENT into it, RTN back out.</li>" +
      '<li><b>Untested</b> on a real radio yet: please <a href="https://github.com/EdenBn/QuadDeck/issues">tell us how it runs</a>.</li>';
    $("done").hidden = false; $("s5h").textContent = "Done.";
    if (RIG.leds) RIG.leds.act("loading", false);
    stage(true);
  } catch (err) {
    if (RIG.leds) RIG.leds.act("loading", false);
    stage(false); stat(""); log("Stopped: " + err.message);
    $("log").insertAdjacentHTML("afterend", '<div class="note err">' + esc(err.message) + (name ? " The backup \"" + esc(name) + "\" has the card as it was before." : "") + "</div>");
  }
};
// the colour widget's files, its looks and the theme (the card's own crafts/ data is kept)
async function installColour() {
  stat("Installing QuadDeck...");
  var widgets = await dirOf(S.sd, "WIDGETS", true);
  if (await exists(widgets, "TXLauncher", "dir") && !(await exists(widgets, "QuadDeck", "dir"))) {
    var old = await listAll(await dirOf(widgets, "TXLauncher"), "", []);
    var nd = await dirOf(widgets, "QuadDeck", true);
    for (var o of old) { var ps = o.path.split("/"), on = ps.pop(); await writeFile(await ensureDir(nd, ps.join("/")), on, await o.h.getFile()); }
    await widgets.removeEntry("TXLauncher", { recursive: true });
    try { await (await ensureDir(S.sd, "SCRIPTS/TOOLS")).removeEntry("TXL_Find.lua"); } catch (e) { }
    log("Moved your data from WIDGETS/TXLauncher (the old folder is in the backup).");
  }
  var qd = await dirOf(widgets, "QuadDeck", true);
  for (var e of await listAll(qd, "", [])) {                    // old compiled files: the radio rebuilds them
    if (/\.luac$/.test(e.path)) { var pp = e.path.split("/"), pn = pp.pop(); await (await ensureDir(qd, pp.join("/"))).removeEntry(pn); }
  }
  if (await exists(qd, "sounds", "dir")) await qd.removeEntry("sounds", { recursive: true });
  var paths = Object.keys(FILES);
  for (var k = 0; k < paths.length; k++) {
    var p = paths[k].split("/"), file = p.pop();
    await writeFile(await ensureDir(S.sd, p.join("/")), file, bytes(FILES[paths[k]]));
    bar(0.8 + (k + 1) / paths.length * 0.15);
  }
  log("Installed " + paths.length + " files."); stage(true);
  // the accent in settings.txt, and in the theme just copied (FOCUS and ACTIVE only); each read back
  (await QDS.writeLooks(S.sd, S.accent, S.rings)).forEach(log);
  if (S.rings !== null) {
    log("Gimbal rings: " + (S.rings ? "fitted" : "not fitted") + ".");
  }

  // the theme: remember the one in use, then choose QuadDeck's (radio.yml: that line and its checksum only)
  if (S.useTheme && S.theme !== "QuadDeck") {
    var ty = QD.setTheme(S.radioYml, "QuadDeck");
    if (ty) {
      await writeFile(await ensureDir(S.sd, "THEMES/QuadDeck"), "was.txt", (S.theme || "EdgeTX Default") + "\n");
      var was = S.theme; await writeRadioYml(ty); S.themeWas = was; log("Theme: QuadDeck (was " + was + "), read back.");
    }
  }
}
// QuadDeck mono, for black-and-white radios (untested on a real radio): its files only under SCRIPTS/TELEMETRY/qd.lua,
// SCRIPTS/QuadDeck/ and SCRIPTS/TOOLS/QD_Find.lua, each read back by size; crafts/ on the card is kept
async function installMono() {
  stat("Installing QuadDeck...");
  var files = QD.monoFiles(MONO), paths = Object.keys(files);
  if (!files["SCRIPTS/TELEMETRY/qd.lua"]) throw new Error("This page has no QuadDeck files for black-and-white radios. Nothing installed.");
  var sq = await ensureDir(S.sd, "SCRIPTS/QuadDeck");
  for (var e of await listAll(sq, "", [])) if (/^[^/]+\.luac$/.test(e.path)) await sq.removeEntry(e.path);   // old compiled files: the radio rebuilds them
  for (var k = 0; k < paths.length; k++) {
    var p = paths[k].split("/"), file = p.pop();
    await writeFile(await ensureDir(S.sd, p.join("/")), file, bytes(files[paths[k]]));
    bar(0.8 + (k + 1) / paths.length * 0.15);
  }
  var short = await QDS.differ(S.sd, paths.map(function (n) { return { path: n, h: { getFile: async function () { return { size: bytes(files[n]).length }; } } }; }));
  if (short.length) throw new Error(short.length + " file" + (short.length > 1 ? "s don't" : " doesn't") + " read back the same size (" + short.slice(0, 3).join(", ") + ").");
  log("Installed " + paths.length + " files for black-and-white radios, read back."); stage(true);
}
// 7. versions and updates: a side page off the radio's step. Only reads, until "Back up and copy" is pressed;
// it never flashes. Tested versions come from tools/tested.txt when the page is built.
var TESTED = /*TESTED*/{};
var VT = QDV.parseTested(TESTED.text), VS = { rel: null, fw: null };
var DOCS = {
  h7: "https://manual.edgetx.org/installing-and-updating-edgetx/updating-your-stm32h7-radio",
  sd: "https://manual.edgetx.org/installing-and-updating-edgetx/update-from-an-earlier-version-of-edgetx-using-the-bootloader",
  boot: "https://manual.edgetx.org/edgetx-how-to/access-dfu-and-bootloader-mode",
  flasher: "https://expresslrs.github.io/web-flasher/",
  elrsTx: "https://www.expresslrs.org/quick-start/transmitters/updating/",
  elrsRx: "https://www.expresslrs.org/quick-start/receivers/updating/"
};
function ext(href, text) { return '<a href="' + esc(href) + '" target="_blank" rel="noopener">' + esc(text) + "</a>"; }
function note(html, kind) { return '<div class="note' + (kind ? " " + kind : "") + '">' + html + "</div>"; }
function pageVersion() { try { return /VERSION = "([^"]+)"/.exec(atob(FILES["WIDGETS/QuadDeck/main.lua"]))[1]; } catch (e) { return null; } }
async function widgetFiles() {                     // module.txt and the craft files only; nothing else on the card is read
  var out = {};
  try {
    var d = await dirOf(await dirOf(await dirOf(S.sd, "WIDGETS"), "QuadDeck"), "crafts");
    for await (var [n, h] of d.entries()) if (h.kind === "file" && (n === "module.txt" || /^[0-9A-F]{8,}\.txt$/.test(n))) out[n] = await (await h.getFile()).text();
  } catch (e) { }
  return out;
}
async function ghReleases(repo) {
  var r = await fetch("https://api.github.com/repos/" + repo + "/releases?per_page=30");
  if (!r.ok) throw new Error("GitHub answered " + r.status);
  return QDV.releases(await r.json());
}
$("vers").onclick = function () { step(6); showVersions(); };
$("back6").onclick = function () { step(1); };

async function showVersions() {
  var cv = QDV.cardVersions(await widgetFiles()), rv = S.radio.version;
  var mine = rv ? QDV.ver(rv.text.split(".").length < 3 ? rv.text + ".0" : rv.text) : null;
  if (!VS.rel) {
    $("verTab").innerHTML = '<p class="muted">Asking GitHub for the newest releases...</p>';
    try { VS.rel = { etx: await ghReleases("EdgeTX/edgetx"), elrs: await ghReleases("ExpressLRS/ExpressLRS") }; }
    catch (e) { VS.rel = null; }
  }
  var R = VS.rel, E = R && QDV.advise(R.etx, VT.edgetx, mine), L = R && QDV.advise(R.elrs, VT.elrs, null);
  var tag = function (t) { return t ? ' <span class="tag">' + esc(t) + "</span>" : ""; };
  var rows = [
    ["EdgeTX", mine ? mine.text + tag(QDV.mark(mine, VT.edgetx)) : "?", E && E.stable ? E.stable.v.text : "?", VT.edgetx || "?"],
    ["ExpressLRS, radio module", cv.elrsMajor ? cv.elrsMajor + ".x" + tag(cv.elrsMajor > +String(VT.elrs).split(".")[0] ? "newer than tested" : "") : '<span class="muted">not saved yet</span>',
      L && L.stable ? L.stable.v.text : "?", VT.elrs || "?"]
  ];
  cv.crafts.forEach(function (c) {
    rows.push(["Betaflight on " + esc(c.name), "MSP API " + c.api.toFixed(2) + tag(c.api <= TESTED.api ? "tested" : "newer than tested"), "", "Betaflight " + (VT.betaflight || "?")]);
  });
  var pv = pageVersion();
  rows.push(["QuadDeck", S.qd ? esc(S.qd.version) : '<span class="muted">not installed</span>', pv ? esc(pv) + (!S.qd || pv !== S.qd.version ? '<br><small class="muted">setup installs it</small>' : "") : "", ""]);
  $("verTab").innerHTML = '<table class="vtab"><thead><tr><th>Software</th><th>Yours</th><th>Newest</th><th>Tested with QuadDeck</th></tr></thead><tbody>' +
    rows.map(function (r) { return "<tr><th>" + r[0] + "</th><td>" + r[1] + "</td><td>" + r[2] + "</td><td>" + r[3] + "</td></tr>"; }).join("") + "</tbody></table>" +
    (R ? "" : note("GitHub couldn't be reached, so the newest versions are unknown. " + ext("https://github.com/EdgeTX/edgetx/releases", "EdgeTX releases") + ", " + ext("https://github.com/ExpressLRS/ExpressLRS/releases", "ExpressLRS releases") + ".", "err")) +
    (cv.elrsMajor ? "" : '<p class="muted">QuadDeck saves the radio module\'s ELRS version, and each quad\'s Betaflight, when it sees them: open LINK, and connect each quad once.</p>');

  // EdgeTX: the advice, then the firmware file for this radio
  var say = [];
  if (E) {
    if (E.state === "update") say.push("<b>EdgeTX " + esc(E.rec.v.text) + "</b> is the newest version QuadDeck is tested with. Your radio has " + esc(mine.text) + ". Update when it suits you.");
    if (E.state === "current") say.push("Your EdgeTX is up to date for QuadDeck.");
    if (E.state === "ahead") say.push("Your EdgeTX (" + esc(mine.text) + ") is newer than QuadDeck is tested with (" + esc(VT.edgetx) + "). It should work; tell us if something looks wrong.");
    if (E.newer) say.push("EdgeTX " + esc(E.newer.v.text) + " is out, and QuadDeck isn't tested with it yet. " + (E.rec ? esc(E.rec.v.text) + " is the safe pick for now." : ""));
    if (E.pre) say.push(esc(E.pre.v.text) + " is a pre-release, a test version: not for everyday flying.");
  }
  $("etxSay").innerHTML = say.map(function (x) { return "<p>" + x + "</p>"; }).join("");
  showFirmware(E && E.rec);

  // ExpressLRS: no flashing here; the official tools, the version to pick, and the major rule
  var h = "";
  if (L && L.rec) h += "<p>Pick <b>" + esc(L.rec.v.text) + "</b>, the newest version QuadDeck is tested with" + (L.newer ? " (" + esc(L.newer.v.text) + " is out, not tested yet)" : "") + "." +
    (L.pre ? " " + esc(L.pre.v.text) + " is a pre-release." : "") + "</p>";
  h += note("<b>Radio and receivers on the same major version.</b> ExpressLRS 4.x doesn't link with 3.x: update the radio module and every receiver you fly with together." +
    (cv.elrsMajor && L && L.rec && cv.elrsMajor !== L.rec.v.major ? " Your module is on " + cv.elrsMajor + ".x." : ""));
  h += "<p>Update with the official " + ext(DOCS.flasher, "ExpressLRS Web Flasher") + " (or the ExpressLRS Configurator), from Official Releases. " +
    "For a radio's built-in module, ExpressLRS's docs describe EdgeTX Passthrough (over USB) and WiFi: " + ext(DOCS.elrsTx, "updating radio modules") + ". " +
    "Receivers: " + ext(DOCS.elrsRx, "updating receivers") + ".</p>";
  $("elrsSay").innerHTML = h;
}

// the official release zip, dropped here, opened in the browser; this radio's file found and checked
function showFirmware(rec) {
  var board = S.radio.board, uf2 = QDV.route(board) === "uf2";
  if (!rec || !rec.asset) { $("etxFw").innerHTML = '<p class="muted">Firmware: see ' + ext("https://github.com/EdgeTX/edgetx/releases", "EdgeTX's releases") + ".</p>"; return; }
  $("etxFw").innerHTML = "<p><b>Get EdgeTX " + esc(rec.v.text) + " for this radio</b></p><ol>" +
    "<li>Download the official " + ext(rec.asset.url, rec.asset.name) + " (" + Math.round(rec.asset.size / 1048576) + " MB, from EdgeTX's GitHub).</li>" +
    '<li>Drop it here. This page opens it and finds your radio\'s file.<label class="drop" id="drop"><input type="file" id="fwZip" accept=".zip"><span>Drop the zip here, or <u>choose it</u></span></label></li></ol>' +
    '<div id="fwMsg" aria-live="polite"></div>';
  var drop = $("drop");
  drop.ondragover = function (e) { e.preventDefault(); drop.classList.add("over"); };
  drop.ondragleave = function () { drop.classList.remove("over"); };
  drop.ondrop = function (e) { e.preventDefault(); drop.classList.remove("over"); if (e.dataTransfer.files[0]) readZip(e.dataTransfer.files[0], uf2); };
  $("fwZip").onchange = function () { if (this.files[0]) readZip(this.files[0], uf2); };
}
async function readZip(file, uf2) {
  var board = S.radio.board, name = S.radio.spec ? S.radio.spec.name : board, say = function (h) { $("fwMsg").innerHTML = h; };
  VS.fw = null; say('<p class="muted">Opening ' + esc(file.name) + "...</p>");
  try {
    var z = new Uint8Array(await file.arrayBuffer()), en = QDV.zipEntries(z), e = QDV.pickFirmware(en, board);
    if (!en.some(function (x) { return x.name === "fw.json"; })) throw new Error("This is not an EdgeTX firmware zip (no fw.json inside).");
    if (!e) throw new Error("This zip has no firmware for your radio (" + board + ").");
    var fw = await QDV.unzip(z, e), id = QDV.fwIdentity(fw), zv = /v(\d+\.\d+\.\d+)/.exec(file.name);
    if (!id || id.board !== board) throw new Error(e.name + " is built for " + (id ? id.board : "an unknown radio") + ", not your radio (" + board + "). Nothing copied.");
    if (zv && id.version !== zv[1]) throw new Error(e.name + " says EdgeTX " + id.version + ", the zip's name " + zv[1] + ". Download it again.");
    VS.fw = { name: e.name, bytes: fw, version: id.version };
  } catch (err) { say(note(esc(err.message), "err")); return; }
  var ok = note("<b>" + esc(VS.fw.name) + "</b>: EdgeTX " + esc(VS.fw.version) + " for " + esc(name) + ", unpacked and checked.", "ok");
  var keys = QDV.BOOT[board] ? "Radio off: " + esc(QDV.BOOT[board]) + "." : "Start it in its bootloader: " + ext(DOCS.boot, "how, for your radio") + ".";
  if (uf2) {
    say(ok + "<p>This radio has an STM32H7 chip. EdgeTX's manual updates it from the bootloader's own USB drive, not from the SD card, so this page copies nothing to the card.</p>" +
      '<div class="row"><a class="btn primary" id="fwSave" download="' + esc(VS.fw.name) + '" href="' + URL.createObjectURL(new Blob([VS.fw.bytes])) + '">Save ' + esc(VS.fw.name) + "</a></div>" +
      "<p><b>Then, as EdgeTX's manual describes</b> (" + ext(DOCS.h7, "Updating your STM32H7 radio") + "):</p><ol>" +
      "<li>Back up the SD card first: copy it to this computer.</li>" +
      "<li>Eject the drive here and unplug the radio.</li><li>" + keys + " That's bootloader mode.</li>" +
      "<li>Connect it with a USB-A to USB-C cable (not USB-C to USB-C).</li>" +
      "<li>A drive called <code>EDGETX_UF2</code> appears: copy <code>" + esc(VS.fw.name) + "</code> onto it.</li>" +
      "<li>The radio shows the progress. When it's done, eject the drive: the radio restarts with the new firmware and bootloader.</li></ol>" +
      '<p class="muted">Or use EdgeTX Companion 2.12 or newer: Radio, Write Firmware to Radio.</p>');
    return;
  }
  say(ok + "<p>This page can copy it into the card's <code>FIRMWARE</code> folder, after a checked backup of <code>FIRMWARE</code>, <code>MODELS</code> and <code>RADIO</code>. It doesn't flash: you do that on the radio.</p>" +
    '<div class="row"><button class="btn primary" id="fwCopy">Back up and copy to FIRMWARE</button></div><div id="fwDone" aria-live="polite"></div>' +
    "<p><b>Then, on the radio, as EdgeTX's guide describes</b> (" + ext(DOCS.sd, "update using the bootloader") + "):</p><ol>" +
    "<li>Eject the drive here and unplug the radio.</li>" +
    "<li>SD card browser, <code>FIRMWARE</code>, <code>" + esc(VS.fw.name) + "</code>: <b>Flash bootloader</b>. Then back to the main screen and power off.</li>" +
    "<li>" + keys + "</li>" +
    "<li><b>Write Firmware</b>, pick <code>" + esc(VS.fw.name) + "</code>, long press to flash.</li>" +
    "<li>When it's done, <b>Exit</b>: the radio restarts.</li></ol>" +
    '<p class="muted">EdgeTX\'s guide also updates the SD card\'s contents for the new version: read it before you start.</p>');
  $("fwCopy").onclick = copyFirmware;
}
async function copyFirmware() {
  var bakRoot, done = function (h) { $("fwDone").innerHTML = h; };
  try { bakRoot = await showDirectoryPicker({ id: "quaddeck-backup", mode: "readwrite" }); } catch (e) { return; }
  $("fwCopy").disabled = true;
  try {
    var all = [];
    for (var d of ["FIRMWARE", "MODELS", "RADIO"]) if (await exists(S.sd, d, "dir")) await listAll(await dirOf(S.sd, d), d + "/", all);
    var name = await backupTo(bakRoot, all, function (i, n) { done('<p class="muted">Backing up ' + i + " / " + n + "</p>"); });
    var fd = await dirOf(S.sd, "FIRMWARE", true);
    await writeFile(fd, VS.fw.name, VS.fw.bytes);
    var back = new Uint8Array(await (await (await fd.getFileHandle(VS.fw.name)).getFile()).arrayBuffer());
    if (back.length !== VS.fw.bytes.length || QDV.crc32(back) !== QDV.crc32(VS.fw.bytes)) throw new Error("The copy on the card doesn't match. Delete FIRMWARE/" + VS.fw.name + " and try again.");
    stage(true);
    done(note("<b>Copied.</b> <code>FIRMWARE/" + esc(VS.fw.name) + "</code> is on the card and reads back the same. Backup in \"" + esc(name) + "\".", "ok"));
  } catch (err) {
    stage(false); $("fwCopy").disabled = false;
    done(note("Stopped: " + esc(err.message), "err"));
  }
}
// 8. the radio's own settings (RADIO/radio.yml): shown in words, written only after the list of changes is
// confirmed. The file is copied to WIDGETS/QuadDeck/backup on the card first, and read back after.
var HELP = {
  batWarn: "The radio warns when its own battery gets this low.", batMin: "Its battery bar shows empty here.",
  batMax: "Its battery bar shows full here.", bright: "The screen when on, 1 to 100%.",
  lightOff: "With no touch or key, the screen dims after this.", idle: "The radio beeps when it's on and untouched this long. 0 = never.",
  volume: "0 is silent, 23 the loudest.", haptic: "1 is soft, 5 strong.", imperial: "Metric: m, km/h. Imperial: ft, mph."
};
var RS = { cur: null };
$("radioSet").onclick = function () { step(7); showRadioSet(); };
$("back7").onclick = function () { step(1); };
function showRadioSet() {
  var t = S.radioYml, cur = QDE.readRadio(t), v = S.radio.version, ro = !cur || !QDE.writable(t), dis = ro ? " disabled" : "";
  RS.cur = cur; $("rsMsg").innerHTML = ""; $("rsReview").hidden = ro;
  $("rsRead").innerHTML = !cur ? note("This radio.yml isn't one this page can read. Set these on the radio: SYS, Radio setup.", "err")
    : ro ? note("This radio runs EdgeTX " + esc(v ? v.text : "?") + ". This page knows the settings file of EdgeTX 2.12 only, so it shows the values and changes nothing. Set them on the radio: SYS, Radio setup.") : "";
  if (!cur) { $("rsForm").innerHTML = ""; return; }
  var h = "";
  if (cur.batMin !== undefined && cur.batMax !== undefined && cur.batWarn !== undefined)
    h += '<div class="set"><label for="rs_pack"><b>Radio battery</b><small>Fills in the three battery values below. Fine-tune them after.</small></label><div class="val"><select id="rs_pack"' + dis + '><option value="">As set now</option>' +
      Object.keys(QDE.PACKS).map(function (p) { return "<option>" + esc(p) + "</option>"; }).join("") + "</select></div></div>";
  QDE.FIELDS.forEach(function (f) {
    var x = cur[f.id], id = "rs_" + f.id, ctl;
    if (x === undefined) ctl = '<small class="muted">Not in this file: left as it is.</small>';
    else if (f.names) ctl = '<select id="' + id + '"' + dis + ">" + f.names.map(function (n, i) { return '<option value="' + i + '"' + (i === x ? " selected" : "") + ">" + n + "</option>"; }).join("") + "</select>";
    else ctl = '<input type="number" id="' + id + '" inputmode="decimal" min="' + f.min + '" max="' + f.max + '" step="' + f.step + '" value="' + (f.step < 1 ? x.toFixed(1) : x) + '"' + dis + ">" + (f.unit ? "<span>" + f.unit + "</span>" : "");
    h += '<div class="set"><label for="' + id + '"><b>' + f.label + "</b><small>" + HELP[f.id] + "</small></label><div class=\"val\">" + ctl + "</div></div>";
  });
  $("rsForm").innerHTML = h;
  if ($("rs_pack")) $("rs_pack").onchange = function () {
    var p = QDE.PACKS[this.value]; if (!p) return;
    Object.keys(p).forEach(function (k) { $("rs_" + k).value = p[k].toFixed(1); });
  };
  $("rsForm").oninput = function () { $("rsMsg").innerHTML = ""; };
}
// the values in the form, rounded to what EdgeTX stores; a field the file doesn't have is left out
function rsWanted() {
  var w = {};
  QDE.FIELDS.forEach(function (f) {
    var el = $("rs_" + f.id); if (!el) return;
    var x = el.value === "" ? NaN : Number(el.value);
    w[f.id] = isFinite(x) ? +(Math.round(x / f.step) * f.step).toFixed(f.step < 1 ? 1 : 0) : NaN;
    el.setAttribute("aria-invalid", QDE.check(Object.fromEntries([[f.id, w[f.id]]]), RS.cur).length ? "true" : "false");
  });
  return w;
}
$("rsReview").onclick = function () {
  var cur = RS.cur, want = rsWanted(), all = Object.assign({}, cur, want), bad = QDE.check(all, cur), d = QDE.diff(cur, want);
  if (bad.length) { $("rsMsg").innerHTML = note("<b>Not yet:</b><br>" + bad.map(esc).join("<br>"), "err"); return; }
  if (!d.length) { $("rsMsg").innerHTML = note("Nothing changed."); return; }
  var ch = {}; d.forEach(function (x) { ch[x.id] = want[x.id]; });
  $("rsMsg").innerHTML = note("<b>Write " + (d.length > 1 ? "these " + d.length + " changes" : "this change") + " to the radio?</b>" +
    '<ul class="plan">' + d.map(function (x) { return "<li>" + esc(x.label) + ": " + esc(x.from) + " → <b>" + esc(x.to) + "</b></li>"; }).join("") + "</ul>" +
    "<small>Only these lines of <code>RADIO/radio.yml</code> change. The file is copied to <code>WIDGETS/QuadDeck/backup</code> first.</small>" +
    '<div class="row"><button class="btn primary" id="rsGo">Back up and write</button><button class="btn" id="rsNo">Not now</button></div>');
  $("rsNo").onclick = function () { $("rsMsg").innerHTML = ""; };
  $("rsGo").onclick = function () { this.disabled = true; rsWrite(ch); };
};
async function rsWrite(ch) {
  var say = function (h, k) { $("rsMsg").innerHTML = note(h, k); };
  try {
    var t = QDE.setRadio(S.radioYml, ch, QD.crc16);
    if (!t) throw new Error("These values can't go into this radio.yml. Nothing changed.");
    var bn = await writeRadioYml(t);
    var back = await readText(await dirOf(S.sd, "RADIO"), "radio.yml"), got = QDE.readRadio(back);
    if (back !== t || !got || Object.keys(ch).some(function (k) { return got[k] !== ch[k]; }))
      throw new Error("RADIO/radio.yml doesn't read back as written. The file from before is WIDGETS/QuadDeck/backup/" + bn + ": copy it back to RADIO/radio.yml.");
    S.facts = QD.radioFacts(back); stage(true); showRadioSet();
    say("<b>Written and checked.</b> The file from before is <code>WIDGETS/QuadDeck/backup/" + esc(bn) + "</code>. " +
      "Eject the drive, unplug the radio, and turn it off and on: it reads its settings when it starts.", "ok");
  } catch (e) {
    if (e.stale && e.now !== null) {
      S.radioYml = e.now; S.theme = QD.themeOf(e.now); showRadioSet();
      e.message = "RADIO/radio.yml changed on the card since this page read it. It's read again: check the values, then try once more.";
    }
    stage(false); say(esc(e.message), "err");
  }
}

// 9. bind phrase: the phrase becomes the ELRS UID here, and only the UID goes to WIDGETS/QuadDeck/bind.txt.
// The phrase is never stored or logged; it lives in the input box until the page leaves this step.
var BD = { major: null };
$("bindOpen").onclick = async function () {
  step(8); $("bindMsg").innerHTML = ""; bindClear();
  BD.major = QDV.cardVersions(await widgetFiles()).elrsMajor;
  var old = BD.major !== null && BD.major < 4;
  $("phrase").disabled = old;
  $("bindVer").innerHTML = old ? note("Your radio module runs ExpressLRS " + BD.major + ".x. QuadDeck sets bind phrases on ExpressLRS 4.x only. On 3.x, set it with the ExpressLRS Lua script on the radio (SYS, Tools, ExpressLRS), or when you flash the module.", "err")
    : BD.major ? "" : note("This needs ExpressLRS 4.x on the radio module. QuadDeck hasn't seen your module's version yet (open LINK once); the radio checks it before it uses the code.");
};
function bindClear() { $("phrase").value = ""; $("uidLine").textContent = ""; $("bindGo").disabled = true; }
$("back8").onclick = function () { bindClear(); step(1); };
$("phrase").oninput = function () {
  var u = QDB.uidOf(this.value);
  $("bindMsg").innerHTML = "";
  $("uidLine").textContent = u ? "Its code: " + u.match(/../g).join(" ").toUpperCase() : "";
  $("bindGo").disabled = !u;
};
$("bindGo").onclick = async function () {
  var u = QDB.uidOf($("phrase").value), f = QDB.bindFile(u), say = function (h, k) { $("bindMsg").innerHTML = note(h, k); };
  if (!f) return;
  try {
    var d = await ensureDir(S.sd, "WIDGETS/QuadDeck");
    await writeFile(d, "bind.txt", f);
    if (await readText(d, "bind.txt") !== f) throw new Error("bind.txt didn't read back the same. Try again.");
    bindClear(); stage(true);
    say("<b>On the card.</b> <code>WIDGETS/QuadDeck/bind.txt</code> holds the code " + esc(u.match(/../g).join(" ").toUpperCase()) + ", not the phrase. " +
      "On the radio, QuadDeck's LINK screen sends it to the radio module, which restarts with it. Receivers bound with the same phrase then link to it.", "ok");
  } catch (e) { stage(false); say(esc(e.message), "err"); }
};
step(0);
