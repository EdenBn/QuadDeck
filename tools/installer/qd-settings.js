// QuadDeck · © 2026 Eden Banim · MIT
// Pure logic for the settings page: read and edit the widget's own files as the widget writes them.
//   /WIDGETS/QuadDeck/crafts/settings.txt  "key=value" lines (main.lua store.save; v=1, a newer v is never written)
//   /WIDGETS/QuadDeck/crafts/<uid>.txt       one quad, same format (nav=1: Nav on for that quad)
//   /WIDGETS/QuadDeck/lights.txt             TXled (lights.lua Lt.serialize; first line v=1)
// Every edit changes only the lines it names and keeps the rest byte for byte, in their order.
(function (root) {
  "use strict";

  // store.lua's parseKV: "key=value", a number only when it reads back the same
  function parseKV(text) {
    var t = {}, n = 0, re = /([A-Za-z0-9_]+)=([^\n]*)/g, m;
    while ((m = re.exec(text || ""))) {
      var v = m[2].replace(/\r$/, ""), num = Number(v);
      t[m[1]] = v !== "" && String(num) === v ? num : v; n++;
    }
    return n ? t : null;
  }
  // set (or with null remove) keys in a key=value file; lines kept, new keys added at the end
  function editKV(text, changes) {
    var lines = (text || "").split("\n"), seen = {}, out = [];
    if (lines[lines.length - 1] === "") lines.pop();
    lines.forEach(function (l) {
      var m = /^([A-Za-z0-9_.]+)=/.exec(l), k = m && m[1];
      if (k && Object.prototype.hasOwnProperty.call(changes, k)) {
        seen[k] = true;
        if (changes[k] !== null) out.push(k + "=" + changes[k] + (/\r$/.test(l) ? "\r" : ""));
      } else out.push(l);
    });
    Object.keys(changes).forEach(function (k) { if (!seen[k] && changes[k] !== null) out.push(k + "=" + changes[k]); });
    return out.join("\n") + "\n";
  }
  // store.save refuses a file a newer QuadDeck wrote; so do we
  function writable(text) { var t = parseKV(text); return !t || (Number(t.v) || 0) <= 1; }

  // settings.txt: what the radio shows when a key is missing (main.lua options / setOn)
  var SET_DEFAULT = { TabName: 1, SagComp: 1, ArmedPic: 0, TabLock: 1, Summary: 1, TimerTip: 0, HeatChip: 1, Accent: 0 };
  function settingsOf(text) {
    var t = parseKV(text) || {}, out = {};
    Object.keys(SET_DEFAULT).forEach(function (k) {
      var v = t[k];
      out[k] = v === undefined || v === "" ? SET_DEFAULT[k] : k === "Accent" ? (ACCENTS[Number(v)] ? Number(v) : 0) : Number(v) === 1 ? 1 : 0;
    });
    return out;
  }
  function editSettings(text, changes) {
    var c = { v: 1 };
    Object.keys(changes).forEach(function (k) { c[k] = k === "Accent" ? changes[k] : changes[k] ? 1 : 0; });
    var body = text && /(^|\n)v=/.test(text) ? text : "v=1\n" + (text || "");
    return editKV(body, c);
  }

  // lights.txt: the values lights.lua clean() keeps (anything else falls back to its default)
  var LT = {
    maxBright: { def: 0.5, ok: function (v) { var n = Number(v); return n >= 0.05 && n <= 1 ? Math.round(n * 100) / 100 : null; } },
    buttons: { def: "auto", list: ["auto", "radio", "all"], old: { look: "auto", ind: "auto", pos: "all" } },
    fb: { def: true, bool: true, onIs: function (v) { return v !== "0"; } },
    six: { def: "follow", list: ["follow", "pack", "radio"] },
    idle: { def: true, bool: true, onIs: function (v) { return v !== "0"; } },
    seasons: { def: "off", list: ["off", "all", "hanukkah", "xmas", "halloween"] },
  };
  function lightsOf(text) {
    var lines = (text || "").split(/\r?\n/), raw = {}, okv = lines[0] === "v=1", out = {};
    if (okv) lines.slice(1).forEach(function (l) { var m = /^\s*([\w.]+)\s*=\s*(.*?)\s*$/.exec(l); if (m) raw[m[1]] = m[2]; });
    Object.keys(LT).forEach(function (k) {
      var d = LT[k], v = raw[k];
      if (v === undefined) out[k] = d.def;
      else if (d.bool) out[k] = d.onIs(v);
      else if (d.ok) { var n = d.ok(v); out[k] = n === null ? d.def : n; }
      else out[k] = d.list.indexOf(v) >= 0 ? v : (d.old && d.old[v]) || d.def;
    });
    var col = /^(\d+),(\d+),(\d+)$/.exec(raw["d.color"] || "");
    out.look = col ? [+col[1], +col[2], +col[3]] : [200, 200, 200];   // the ground look's colour (DEF.disarmed)
    out.on = raw.on === "1";
    out.known = okv || !text;            // an unknown format version: the widget uses defaults; we only read
    return out;
  }
  function editLights(text, changes) {
    var c = {};
    Object.keys(changes).forEach(function (k) {
      var v = changes[k], d = LT[k];
      if (!d) return;
      c[k] = d.bool ? (v ? 1 : 0) : v;
    });
    return editKV(text && /^v=1\r?\n/.test(text) ? text : "v=1\n", c);
  }

  // a quad file: crafts/<12+ hex>.txt (store.save keys a craft by its FC uid)
  function isCraftFile(name) { return /^[0-9a-fA-F]{12,}\.txt$/.test(name); }
  function craftOf(text) {
    var t = parseKV(text) || {};
    return { name: t.name ? String(t.name) : "", nav: t.nav === 1 || t.nav === "1", ltOwn: t.ltOwn === 1 || t.ltOwn === "1" };
  }
  function editCraft(text, nav) { return editKV(text, { nav: nav ? 1 : null }); }

  // the accent (settings Accent 0-4, main.lua): none is a status colour. THEMES/QuadDeck/theme.yml takes it in FOCUS
  // and a deep shade of it in ACTIVE (EdgeTX puts light text on ACTIVE: tools/theme_check.py); only those two lines change
  var ACCENTS = [["Yellow", "F3BF2D", "705815"], ["Ice", "5EC8E5", "2E6270"], ["Pink", "FF6EAA", "913F61"], ["Violet", "AA91FA", "61538E"], ["Silver", "EBEBEB", "5C5C5C"]];
  function themeAccent(themeYml, i) {
    var a = ACCENTS[i], n = 0;
    if (!a || !themeYml) return null;
    var t = themeYml.replace(/^(\s*)(FOCUS|ACTIVE):\s*0x[0-9A-Fa-f]{6}(\r?)$/mg, function (_, sp, k, cr) { n++; return sp + k + ": 0x" + a[k === "FOCUS" ? 1 : 2] + cr; });
    return n === 2 ? t : null;                       // not the theme we know: leave it
  }
  function accentOfTheme(themeYml) {
    var m = /^\s*FOCUS:\s*0x([0-9A-Fa-f]{6})\r?$/m.exec(themeYml || "");
    if (!m) return -1;
    for (var i = 0; i < ACCENTS.length; i++) if (ACCENTS[i][1] === m[1].toUpperCase()) return i;
    return -1;
  }

  // setup's "Looks and lights" on a card (File System Access handles): settings.txt takes Accent (and rings), the QuadDeck
  // theme just copied takes the same colour. Each file is read back; a settings file from a newer QuadDeck is left alone,
  // and so is a theme that is not QuadDeck's own. Returns what it did, one line each.
  async function writeLooks(sd, accent, rings) {
    var dir = function (d, n, c) { return d.getDirectoryHandle(n, { create: !!c }); };
    var read = async function (d, n) { try { return await (await (await d.getFileHandle(n)).getFile()).text(); } catch (e) { return null; } };
    var put = async function (d, n, t) {
      var w = await (await d.getFileHandle(n, { create: true })).createWritable(); await w.write(t); await w.close();
      if ((await read(d, n)) !== t) throw new Error(n + " did not read back the same");
    };
    var out = [], a = ACCENTS[accent] ? accent : 0;
    var cd = await dir(await dir(await dir(sd, "WIDGETS", true), "QuadDeck", true), "crafts", true), cur = await read(cd, "settings.txt");
    if (!writable(cur)) out.push("Settings: written by a newer QuadDeck, left as they are.");
    else {
      var kv = { Accent: a }; if (rings === 0 || rings === 1) kv.rings = rings;
      await put(cd, "settings.txt", editKV(cur && /(^|\n)v=/.test(cur) ? cur : "v=1\n" + (cur || ""), kv));
    }
    var th = null; try { th = await dir(await dir(sd, "THEMES"), "QuadDeck"); } catch (e) { }
    var yml = th && await read(th, "theme.yml"), t = themeAccent(yml, a);
    if (t && t !== yml) await put(th, "theme.yml", t);
    out.push("Accent: " + ACCENTS[a][0] + (t ? ", the QuadDeck theme too." : yml ? " (THEMES/QuadDeck/theme.yml is not QuadDeck's own: left as it is)." : "."));
    return out;
  }

  // Card writes shared by the setup, settings and installer pages (File System Access handles).
  // A time to the second, for folder and file names: 2026-12-21-153045
  function stamp(d) {
    d = d || new Date();
    var z = function (n) { return (n < 10 ? "0" : "") + n; };
    return d.getFullYear() + "-" + z(d.getMonth() + 1) + "-" + z(d.getDate()) + "-" + z(d.getHours()) + z(d.getMinutes()) + z(d.getSeconds());
  }
  async function has(d, n) {
    try { await d.getDirectoryHandle(n); return true; } catch (e) { }
    try { await d.getFileHandle(n); return true; } catch (e) { return false; }
  }
  // a name in d that nothing has yet: base, else base-2, base-3... (an earlier backup is never written over)
  async function freshName(d, base) {
    for (var i = 1; i < 100; i++) { var n = i > 1 ? base + "-" + i : base; if (!(await has(d, n))) return n; }
    throw new Error(base + " is taken. Nothing changed.");
  }
  async function freshDir(d, base) { var n = await freshName(d, base); return { name: n, dir: await d.getDirectoryHandle(n, { create: true }) }; }
  async function readOr(d, n) { try { return await (await (await d.getFileHandle(n)).getFile()).text(); } catch (e) { return null; } }
  async function put(d, n, t) { var w = await (await d.getFileHandle(n, { create: true })).createWritable(); await w.write(t); await w.close(); }
  // is the file on the card still what the page read (was: the text, null = not there)?
  async function unchanged(d, n, was) { var now = await readOr(d, n); return now === (was === undefined ? null : was); }
  // a file the page read earlier, rewritten: stop if it changed on the card since (e.stale), keep what was there in
  // bak {dir, name} (read back), write, read back. Throws, saying what is where, if anything doesn't match.
  async function replaceFile(d, n, was, now, bak) {
    var cur = await readOr(d, n);
    if (cur !== (was === undefined ? null : was)) {
      var e = new Error(n + " changed on the card since this page read it. Nothing written to it: open the card again.");
      e.stale = true; e.now = cur; throw e;
    }
    if (bak && cur !== null) {
      await put(bak.dir, bak.name, cur);
      if ((await readOr(bak.dir, bak.name)) !== cur) throw new Error("The copy of " + n + " didn't read back the same. Nothing written to it.");
    }
    await put(d, n, now);
    if ((await readOr(d, n)) !== now) throw new Error(n + " doesn't read back as written." + (bak && cur !== null ? " The file from before is " + bak.name + "." : ""));
  }
  // each file copied from list [{path, h}] is in root, the same size; returns the paths that aren't
  async function differ(root, list) {
    var bad = [];
    for (var i = 0; i < list.length; i++) {
      var ps = list[i].path.split("/"), fn = ps.pop(), d = root, size = -1;
      try { for (var j = 0; j < ps.length; j++) d = await d.getDirectoryHandle(ps[j]); size = (await (await d.getFileHandle(fn)).getFile()).size; } catch (e) { }
      if (size !== (await list[i].h.getFile()).size) bad.push(list[i].path);
    }
    return bad;
  }

  var api = { stamp: stamp, freshName: freshName, freshDir: freshDir, unchanged: unchanged, replaceFile: replaceFile, differ: differ, writeLooks: writeLooks,ACCENTS: ACCENTS, themeAccent: themeAccent, accentOfTheme: accentOfTheme, parseKV: parseKV, editKV: editKV, writable: writable, settingsOf: settingsOf, editSettings: editSettings,
    lightsOf: lightsOf, editLights: editLights, isCraftFile: isCraftFile, craftOf: craftOf, editCraft: editCraft,
    SET_DEFAULT: SET_DEFAULT, LT: LT };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QDS = api;
})(this);
