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

  // the accent (settings Accent 0-4, main.lua): none is a status colour. THEMES/QuadDeck/theme.yml takes the same
  // colour in FOCUS and ACTIVE, so the EdgeTX menus match; only those two lines change
  var ACCENTS = [["Yellow", "F3BF2D"], ["Ice", "5EC8E5"], ["Pink", "FF6EAA"], ["Violet", "AA91FA"], ["Silver", "EBEBEB"]];
  function themeAccent(themeYml, i) {
    var hex = ACCENTS[i] && ACCENTS[i][1], n = 0;
    if (!hex || !themeYml) return null;
    var t = themeYml.replace(/^(\s*)(FOCUS|ACTIVE):\s*0x[0-9A-Fa-f]{6}(\r?)$/mg, function (_, sp, k, cr) { n++; return sp + k + ": 0x" + hex + cr; });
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

  var api = { writeLooks: writeLooks, ACCENTS: ACCENTS, themeAccent: themeAccent, accentOfTheme: accentOfTheme, parseKV: parseKV, editKV: editKV, writable: writable, settingsOf: settingsOf, editSettings: editSettings,
    lightsOf: lightsOf, editLights: editLights, isCraftFile: isCraftFile, craftOf: craftOf, editCraft: editCraft,
    SET_DEFAULT: SET_DEFAULT, LT: LT };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QDS = api;
})(this);
