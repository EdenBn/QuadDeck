"use strict";
var FILES = /*FILES*/{};
var $ = function (id) { return document.getElementById(id); };
var S = { sd: null, radio: null, models: [], text: {}, src: null, update: null, rings: null, free: [], ledOff: true, six: null };

function step(n) {
  for (var i = 0; i <= 5; i++) $("s" + i).hidden = i !== n;
  [].forEach.call($("steps").children, function (li, i) { li.className = i === n ? "on" : i < n ? "done" : ""; });
  $("steps").setAttribute("aria-label", "Step " + (n + 1) + " of 6");
  if (window.scrollY > 200) window.scrollTo({ top: 0, behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  RIG.n = n; if (RIG.r && RIG.awake) RIG.r.focus(LIT[n]);
  var h = $("s" + n).querySelector("h1, h2"); if (h && n) { h.tabIndex = -1; h.focus({ preventScroll: true }); }
}

// what each step is about stays lit: the switches it read, the screen for the model, the rings for the lights
var LIT = [[], ["SA", "SB", "SC", "SD", "SE", "SF"], ["screen"], ["L", "R", "keys"], [], ["screen"]];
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
  if (!RIG.leds) { RIG.leds = window.QDLeds(rig, "v=1\non=1\nov.arm=1\n"); RIG.leds.onLed(function (i, r, g, b) { if (RIG.awake && !(RIG.noRings && i < 20)) RIG.r.led(i, r, g, b); }); }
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
    S.sd = sd; S.radio = QD.radioInfo(radioYml, top);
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
  var r = S.radio, f = S.facts, opts = Object.keys(QD.SPECS).map(function (k) { return [k, QD.SPECS[k].name]; });
  opts.sort(function (a, b) { return a[1] < b[1] ? -1 : 1; });
  $("board").innerHTML = opts.map(function (o) { return '<option value="' + o[0] + '">' + esc(o[1]) + "</option>"; }).join("") +
    '<option value="">Another radio</option>';
  $("board").value = QD.SPECS[r.board] ? r.board : "";
  $("pickBoard").hidden = !!r.spec;
  $("other1").hidden = !r.spec;
  var name = r.spec ? r.spec.name : "board \"" + (r.board || "?") + "\"";
  $("hello").textContent = r.spec ? "Hello, " + r.spec.name.replace(/^\S+ /, "").split(" /")[0] + "." : "Hello.";
  $("helloSub").textContent = r.spec ? "This is a " + name + "." : "We couldn't tell which radio this is (" + name + "). Pick it below.";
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
}
function checkRadio() {
  var r = S.radio, sp = boardSpec(), msg = "", ok = true;
  $("touchQ").hidden = !(sp ? sp.touch === null : true);
  var tq = document.querySelector('input[name="touch"]:checked');
  var touch = sp && sp.touch !== null ? sp.touch : tq ? tq.value === "yes" : null;
  if (!r.versionOk) { ok = false; msg = "QuadDeck needs EdgeTX 2.11 or newer (this card: " + (r.version ? r.version.text : "unknown") + "). Update EdgeTX first."; }
  else if (!r.colour) { ok = false; msg = "This is a black-and-white radio. QuadDeck runs on colour touch-screen radios only, for now."; }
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
  showLights(); step(3);
};

// 4. lights: rings, the six buttons, the model's own LED script
function showLights() {
  var sp = boardSpec() || {}, t = S.text[S.src], h = "";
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
$("back3").onclick = function () { if (RIG.leds) RIG.leds.act("theme", ""); step(2); };
$("next3").onclick = function () {
  var r = document.querySelector('input[name="rings"]:checked'), hs = document.querySelector('input[name="hasSix"]:checked');
  var lo = document.querySelector('input[name="ledOff"]:checked');
  S.rings = r ? +r.value : null;
  S.free = hs && hs.value === "0" ? [] : [].map.call(document.querySelectorAll('input[name="free"]:checked'), function (i) { return i.value; });
  S.ledOff = lo ? lo.value === "1" : false;
  if (RIG.leds) RIG.leds.act("theme", "");
  showPlan(); step(4);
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
function modelName(f) { var m = S.models.filter(function (x) { return x.file === f; })[0]; return m ? m.name : f; }
function showPlan() {
  var p = [], target = S.update || QD.nextModelFile(S.models.map(function (m) { return m.file; }));
  S.target = target;
  p.push('<span id="bakLine"></span>');
  p.push("Install the QuadDeck widget in <code>WIDGETS/QuadDeck</code>. Your crafts, packs and settings there are kept.");
  p.push("Add <b>Find my quad</b> to the Tools menu (<code>SCRIPTS/TOOLS/QD_Find.lua</code>) and the model picture <code>IMAGES/quaddeck.png</code>.");
  if (S.update) p.push("Update your QuadDeck model <code>" + target + "</code>: picture, " + (S.radio.appMode ? "App mode, " : "") + "widget name.");
  else p.push("Make a <b>new</b> model \"QuadDeck\" (<code>MODELS/" + target + "</code>) from <b>" + esc(modelName(S.src)) + "</b>, with QuadDeck as its first screen" + (S.radio.appMode ? " (App mode: it opens full screen)" : "") + ".");
  if (S.free.length) p.push("In the QuadDeck model only: free " + S.free.join(", ") + " for QuadDeck's lights.");
  if (S.ledOff && !S.update) p.push("In the QuadDeck model only: turn off the model's own LED script.");
  if (S.rings !== null) p.push("Tell QuadDeck the gimbal rings are " + (S.rings ? "fitted" : "not fitted") + ".");
  p.push("Nothing else on the card changes. Your other models are only read.");
  $("plan").innerHTML = p.map(function (x) { return "<li>" + x + "</li>"; }).join("");
  bakLine();
  $("agree").checked = false; $("go").disabled = true;
}
$("agree").onchange = function () { $("go").disabled = !this.checked; };
$("back4").onclick = function () { step(3); };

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
function stamp() { var d = new Date(), z = function (n) { return (n < 10 ? "0" : "") + n; };
  return d.getFullYear() + "-" + z(d.getMonth() + 1) + "-" + z(d.getDate()) + "-" + z(d.getHours()) + z(d.getMinutes()); }
// the radio's own write lights: SW1-SW6 fill with the bar, green flash per stage, red if it stops
var lastSix = -1;
function bar(v) {
  $("bar").value = v;
  var n = Math.round(v * 6);
  if (RIG.leds && n !== lastSix) { lastSix = n; RIG.leds.act("loading", v); }
}
function stage(ok) { if (RIG.leds) RIG.leds.act("flash", ok); }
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
    var name = "QuadDeck-backup-sd-" + stamp(), bak = await dirOf(bakRoot, name, true);
    log("Backup: " + all.length + " files to " + name);
    for (var i = 0; i < all.length; i++) {
      var f = await all[i].h.getFile(), parts = all[i].path.split("/"), fn = parts.pop();
      await writeFile(await ensureDir(bak, parts.join("/")), fn, f);
      bar((i + 1) / all.length * 0.8); stat("Backing up " + (i + 1) + " / " + all.length);
    }
    var got = await listAll(bak, "", []);
    if (got.length < all.length) throw new Error("The backup has " + got.length + " of " + all.length + " files. Install stopped; the card is untouched.");
    log("Backup checked: " + got.length + " files."); stage(true);

    // widget files (the card's own crafts/ data is kept)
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
    if (S.rings !== null) {
      var cd = await dirOf(qd, "crafts", true), cur = (await exists(cd, "settings.txt")) ? await readText(cd, "settings.txt") : "";
      await writeFile(cd, "settings.txt", QD.mergeSettings(cur, { rings: S.rings }));
      log("Gimbal rings: " + (S.rings ? "fitted" : "not fitted") + ".");
    }

    // the model
    stat("Making the model...");
    var md = await dirOf(S.sd, "MODELS"), t;
    if (S.update) t = QD.updateModel(S.text[S.update], S.radio.appMode) || S.text[S.update];
    else t = QD.makeModel(S.text[S.src], S.radio.appMode);
    if (S.free.length) t = QD.freeSixPos(t, S.free);
    if (S.ledOff && !S.update) t = QD.ledFunctionsOff(t);
    if (S.update && t === S.text[S.update]) log("Your QuadDeck model was up to date.");
    else { await writeFile(md, S.target, t); log((S.update ? "Updated " : "Made ") + "MODELS/" + S.target + "."); }
    bar(1); stat("");
    $("doneWhat").textContent = "Backup in \"" + name + "\". QuadDeck is installed" + (S.update ? " and your model updated." : " and the model \"QuadDeck\" is ready.");
    $("done").hidden = false; $("s5h").textContent = "Done.";
    if (RIG.leds) RIG.leds.act("loading", false);
    stage(true);
  } catch (err) {
    if (RIG.leds) RIG.leds.act("loading", false);
    stage(false); stat(""); log("Stopped: " + err.message);
    $("log").insertAdjacentHTML("afterend", '<div class="note err">' + esc(err.message) + " Your backup folder has everything that was on the card.</div>");
  }
};
step(0);
