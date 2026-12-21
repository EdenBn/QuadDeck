// QuadDeck · © 2026 Eden Banim · MIT
// Pure logic for the web installer: read a card's radio and model files, make the QuadDeck model.
// No browser or file calls here, so the same code runs in the page and in the Node tests.
// Lines are kept byte for byte (EdgeTX mixes CRLF and LF); the output is joined with "\n" like the PowerShell installer.
(function (root) {
  "use strict";

  // radios by board id (radio.yml "board:"): name, screen, touch (true / false / null = ask), LEDs QuadDeck drives.
  // rings / six: true = built in, "ask" = some radios have them, false = none. checked = read from EdgeTX's source
  // (targets/tx15/hal.h: 26 LEDs = SW1-SW6 + 2 rings of 10); the rest from the makers' specs, untested here.
  var SPECS = {
    tx15: { name: "RadioMaster TX15 / TX15 Max", size: "480x320", touch: true, rings: "ask", six: true, checked: true },
    tx16smk3: { name: "RadioMaster TX16S MK3", size: "480x320", touch: true, rings: "ask", six: "ask" },
    tx16s: { name: "RadioMaster TX16S", size: "480x272", touch: true, rings: false, six: false },
    t15: { name: "Jumper T15", size: "480x320", touch: true, rings: false, six: false },
    t15pro: { name: "Jumper T15 Pro", size: "480x320", touch: true, rings: "ask", six: "ask" },
    pl18: { name: "Flysky PL18", size: "480x320", touch: true, rings: false, six: false },
    pl18ev: { name: "Flysky PL18EV", size: "480x320", touch: true, rings: false, six: false },
    pl18u: { name: "Flysky PL18U", size: "480x320", touch: true, rings: false, six: false },
    st16: { name: "Flysky ST16", size: "480x320", touch: true, rings: false, six: false },
    el18: { name: "Flysky EL18", size: "480x272", touch: true, rings: false, six: false },
    nv14: { name: "Flysky NV14", size: "320x480", touch: true, rings: false, six: false },
    x10: { name: "FrSky X10", size: "480x272", touch: false }, x10express: { name: "FrSky X10 Express", size: "480x272", touch: false },
    x12s: { name: "FrSky X12S", size: "480x272", touch: false }, t16: { name: "Jumper T16", size: "480x272", touch: false },
    t18: { name: "Jumper T18", size: "480x272", touch: false }, f16: { name: "Fatfish F16", size: "480x272", touch: null },
    v16: { name: "HelloRadio V16", size: "480x272", touch: null }, nb4p: { name: "Flysky NB4+", size: "320x240", touch: true },
    pa01: { name: "PA01", size: "320x240", touch: null }, t12max: { name: "Jumper T12 Max", size: "320x240", touch: false },
    tpros: { name: "Jumper T-Pro S", size: "320x240", touch: false }, tprov2: { name: "Jumper T-Pro V2", size: "320x240", touch: false }
  };
  var BOARDS = {};
  Object.keys(SPECS).forEach(function (k) { BOARDS[k] = SPECS[k].size; });
  var MONO = ["x7", "x7access", "x9lite", "x9lites", "x9d", "x9dp", "x9dp2019", "x9e", "xlite", "xlites", "t8", "t12",
    "tlite", "tlitef4", "tpro", "tprov2mono", "tx12", "tx12mk2", "zorro", "boxer", "pocket", "mt12", "commando8", "lr3pro",
    "t14", "t20", "t20v2", "gx12", "bumblebee"];

  function semver(text) {
    var m = /^semver: (\d+)\.(\d+)\.?(\d*)/m.exec(text || "");
    return m ? { major: +m[1], minor: +m[2], patch: +(m[3] || 0), n: +m[1] * 100 + +m[2], text: m[1] + "." + m[2] + (m[3] ? "." + m[3] : "") } : null;
  }

  // what the card says about the radio. dirs = names of the card's top folders
  function radioInfo(radioYml, dirs) {
    var b = /^board: (\S+)/m.exec(radioYml || "");
    var board = b ? b[1] : null;
    var cur = /^currModelFilename: "(.+)"/m.exec(radioYml || "");
    var v = semver(radioYml);
    var colour = BOARDS[board] ? true : MONO.indexOf(board) >= 0 ? false : (dirs.indexOf("WIDGETS") >= 0 || dirs.indexOf("THEMES") >= 0);
    var size = BOARDS[board] || null;
    var fit = !colour ? "mono" : size === "480x320" || size === "480x272" ? "full" : size ? "small" : "unknown";
    var spec = SPECS[board] || null;
    return { board: board, version: v, current: cur ? cur[1] : null, colour: colour, mono: MONO.indexOf(board) >= 0, size: size, fit: fit, spec: spec,
      touch: spec ? spec.touch : null, appMode: !!v && v.n >= 212,
      versionOk: !!v && v.n >= 211,
      // QuadDeck runs on colour touch radios only (for now)
      supported: !!v && v.n >= 211 && colour && fit === "full" && (spec ? spec.touch !== false : true) };
  }

  function lines(text) { return text.split("\n"); }
  function eolOf(l) { return l.charAt(l.length - 1) === "\r" ? "\r" : ""; }
  function bare(l) { return l.replace(/\r$/, ""); }

  // a short read of one model file for the list
  function modelInfo(file, text) {
    var L = lines(text), name = null, bitmap = "", types = [], sensors = 0, arm = null, widget = null, inSensors = false;
    for (var i = 0; i < L.length; i++) {
      var l = bare(L[i]), m;
      if (name === null && (m = /^   name: "(.*)"$/.exec(l))) name = m[1];
      if (i < 8 && (m = /^   bitmap: "(.*)"$/.exec(l))) bitmap = m[1];
      if ((m = /^      type: (TYPE_\w+)$/.exec(l))) types.push(m[1]);
      if (/^\S/.test(l)) inSensors = /^telemetrySensors:/.test(l);
      if (inSensors && /^   \d+:$/.test(l)) sensors++;
      if ((m = /^\s+widgetName: (\S+)$/.exec(l)) && (m[1] === "QuadDeck" || m[1] === "TXLauncher")) widget = m[1];
      if (/^   destCh: 4$/.test(l) && arm === null) {           // CH5: the usual arm channel
        for (var j = i + 1; j < Math.min(i + 4, L.length); j++) {
          var s = /^   srcRaw: "?([^"]+)"?$/.exec(bare(L[j])); if (s) { arm = s[1]; break; }
        }
      }
    }
    var rf = types.filter(function (t) { return t !== "TYPE_NONE"; });
    var kind = rf.indexOf("TYPE_CROSSFIRE") >= 0 ? "elrs" : rf.length === 0 ? "sim" : "other";
    return { file: file, name: name === null ? file : name, bitmap: bitmap, kind: kind, sensors: sensors, arm: arm,
      widget: widget, quaddeck: name === "QuadDeck" || name === "TXLauncher" || !!widget, valid: /^semver:/.test(text) };
  }

  function screenBlock(appMode) {
    var s = ["   0:", "      LayoutId: " + (appMode ? "Layout1x1AM" : "Layout1x1"), "      layoutData: ", "         zones: ",
      "            0:", "               widgetName: QuadDeck", "               widgetData: ", "                  options: "];
    for (var k = 0; k <= 4; k++) {                 // Demo off, Summary on, TimerTip off, SagComp on, ArmedPic off
      s.push("                     " + k + ":", "                        type: Bool", "                        value: ",
        "                           boolValue: " + (k === 1 || k === 3 ? 1 : 0));
    }
    s.push("                     5:", "                        type: Signed", "                        value: ",   // DemoCraft 1 (a VALUE option)
      "                           signedValue: 1");
    s.push("         options: ");
    for (k = 0; k <= 4; k++) {                     // layout: no top bar, flight mode, sliders, trims, mirror
      s.push("            " + k + ":", "               type: Bool", "               value: ", "                  boolValue: 0");
    }
    return s;
  }

  // a source model's lines with the name "QuadDeck" (and QuadDeck's picture when picture is set)
  function named(text, picture) {
    var L = lines(text);
    if (!/^semver:/.test(L[0])) throw new Error("not an EdgeTX model file");
    var h = L.findIndex(function (l) { return /^header:/.test(l); });
    var n = -1, b = -1;
    for (var i = Math.max(h, 0); i < L.length && i <= h + 4; i++) {
      if (n < 0 && /^\s+name: /.test(L[i])) n = i;
      if (b < 0 && /^\s+bitmap: /.test(L[i])) b = i;
    }
    if (h < 0 || n < 0) throw new Error("no model name in this file");
    L[n] = '   name: "QuadDeck"' + eolOf(L[n]);
    if (picture && b > h) L[b] = '   bitmap: "quaddeck.png"' + eolOf(L[b]);
    return L;
  }

  // a NEW model "QuadDeck" from a source model: QuadDeck as screen 0, the others one place along (EdgeTX keeps 10)
  function makeModel(text, appMode) {
    var L = named(text, true), i;
    var screen = screenBlock(appMode);
    var s = L.findIndex(function (l) { return /^screenData:/.test(l); });
    if (s < 0) {
      var t = L.findIndex(function (l) { return /^topbarData:/.test(l); });
      if (t < 0) t = L.length - 1;
      L.splice.apply(L, [t, 0, "screenData: "].concat(screen));
    } else {
      var e = s + 1;
      while (e < L.length && /^\s/.test(L[e])) e++;
      var keep = [], drop = false;
      for (i = s + 1; i < e; i++) {
        var l = L[i], m = /^   (\d+):(\r?)$/.exec(l);
        if (m) { var idx = +m[1] + 1; drop = idx >= 10; l = "   " + idx + ":" + m[2]; }
        if (!drop) keep.push(l);
      }
      L.splice.apply(L, [s + 1, e - s - 1].concat(screen, keep));
    }
    return L.join("\n");
  }

  // an existing QuadDeck model (or one from before the rename): image, App mode on 2.12+, the widget's new name.
  // Returns the new text, or null when nothing changes.
  function updateModel(text, appMode) {
    var t = text.replace(/^(\s+widgetName: )TXLauncher(\r?)$/mg, "$1QuadDeck$2")
      .replace(/^(   name: )"TXLauncher"(\r?)$/m, '$1"QuadDeck"$2');
    t = t.replace(/^(\s+bitmap: )".*?"/m, '$1"quaddeck.png"');
    if (appMode) {
      t = t.replace(/LayoutId: Layout1x1(\r?\n\s+layoutData: \r?\n\s+zones: \r?\n\s+0:\r?\n\s+widgetName: QuadDeck)/, "LayoutId: Layout1x1AM$1");
    }
    return t === text ? null : t;
  }

  // the six SW1-SW6 buttons of a model: their type, and where the model uses them as switches
  function sixPos(text) {
    var L = lines(text), out = [], cs = L.findIndex(function (l) { return /^customSwitches:/.test(l); });
    if (cs < 0) return out;
    for (var i = cs + 1; i < L.length && /^\s/.test(L[i]); i++) {
      var m = /^   (SW[1-6]):\s*$/.exec(bare(L[i]));
      if (!m) continue;
      var sw = { id: m[1], type: null, name: "", uses: [] };
      for (var j = i + 1; j < L.length && /^      /.test(L[j]); j++) {
        var t = /^      type: (\S+)$/.exec(bare(L[j])), n = /^      name: "(.*)"$/.exec(bare(L[j]));
        if (t) sw.type = t[1]; if (n) sw.name = n[1];
      }
      out.push(sw);
    }
    // used anywhere else: mixes, logical switches, special functions, flight modes, timers...
    var section = "";
    for (i = 0; i < L.length; i++) {
      var l = bare(L[i]), top = /^(\w+):/.exec(l);
      if (top) { section = top[1]; continue; }
      if (section === "customSwitches") continue;
      out.forEach(function (sw) {
        if (new RegExp("\\b!?" + sw.id + "(?:\\b|_)").test(l) && sw.uses.indexOf(section) < 0) sw.uses.push(section);
      });
    }
    out.forEach(function (sw) { sw.free = sw.type === "NONE"; });
    return out;
  }
  // set the listed buttons (["SW1", ...]) to NONE: QuadDeck may light them
  function freeSixPos(text, ids) {
    var L = lines(text), cur = null, cs = L.findIndex(function (l) { return /^customSwitches:/.test(l); });
    if (cs < 0) return text;
    for (var i = cs + 1; i < L.length && /^\s/.test(L[i]); i++) {
      var m = /^   (SW[1-6]):\s*$/.exec(bare(L[i]));
      if (m) { cur = m[1]; continue; }
      if (cur && ids.indexOf(cur) >= 0 && /^      type: \S+$/.test(bare(L[i]))) L[i] = "      type: NONE" + eolOf(L[i]);
    }
    return L.join("\n");
  }
  // the model's own RGB LED special functions ("def: name,active,repeat")
  function ledFunctions(text) {
    var L = lines(text), out = [];
    for (var i = 0; i < L.length; i++) {
      if (!/^      func: RGB_LED$/.test(bare(L[i]))) continue;
      var d = /^      def: "([^,"]*),(\d)(,[^"]*)?"$/.exec(bare(L[i + 1] || ""));
      if (d) out.push({ line: i + 1, script: d[1], active: d[2] === "1" });
    }
    return out;
  }
  function ledFunctionsOff(text) {
    var L = lines(text);
    ledFunctions(text).forEach(function (f) {
      L[f.line] = L[f.line].replace(/^(      def: "[^,"]*,)1/, "$10");
    });
    return L.join("\n");
  }
  // QuadDeck's settings file (crafts/settings.txt, "key=value" lines): set keys, keep the rest
  function mergeSettings(text, kv) {
    var out = [], seen = {};
    (text || "").split("\n").forEach(function (l) {
      var m = /^([\w]+)=/.exec(l);
      if (m && kv.hasOwnProperty(m[1])) { out.push(m[1] + "=" + kv[m[1]]); seen[m[1]] = true; }
      else if (l.trim()) out.push(l.replace(/\r$/, ""));
    });
    Object.keys(kv).forEach(function (k) { if (!seen[k]) out.push(k + "=" + kv[k]); });
    return out.join("\n") + "\n";
  }

  function nextModelFile(names) {
    var k = 1; while (names.indexOf("model" + k + ".yml") >= 0) k++;
    return "model" + k + ".yml";
  }

  // which model to start from: the one in use when it flies ELRS, else the first ELRS model, else the one in use
  function suggestSource(models, current) {
    var ok = models.filter(function (m) { return m.valid && !m.quaddeck; });
    var cur = ok.filter(function (m) { return m.file === current; })[0];
    if (cur && cur.kind === "elrs") return cur.file;
    var elrs = ok.filter(function (m) { return m.kind === "elrs"; })[0];
    return elrs ? elrs.file : cur ? cur.file : ok[0] ? ok[0].file : null;
  }

  // the details that make the radio recognisable at a glance: stick mode, hours on it, its internal radio link,
  // and each switch as set up in EdgeTX (SE/SF read "TOGGLE" = a momentary button, "2POS" = latching, "3POS" = the switch kit)
  function radioFacts(radioYml) {
    var t = (radioYml || "").replace(/\r/g, ""), m;
    var mode = (m = /^stickMode: (\d)$/m.exec(t)) ? +m[1] + 1 : null;
    var secs = (m = /^globalTimer: (\d+)$/m.exec(t)) ? +m[1] : null;
    var mod = (m = /^internalModule: (\w+)$/m.exec(t)) ? m[1] : null;
    var link = { TYPE_CROSSFIRE: "ELRS", TYPE_MULTIMODULE: "Multi-protocol", TYPE_NONE: "none", TYPE_PXX2: "FrSky ACCESS", TYPE_PXX1: "FrSky", TYPE_AFHDS3: "FlySky AFHDS3", TYPE_AFHDS2A: "FlySky AFHDS2A" }[mod] || (mod ? mod.replace(/^TYPE_/, "") : null);
    var sw = {}, blk = /^switchConfig: *\n((?:   .*\n?)*)/m.exec(t);
    if (blk) blk[1].replace(/^   (\w+):\n(?:      name: "(.*)"\n)?      type: (\w+)/gm, function (_, id, name, type) { sw[id] = { name: name || "", type: type }; });
    return { mode: mode, hours: secs === null ? null : Math.round(secs / 360) / 10, link: link, switches: sw };
  }

  // the radio's theme (SYS > Themes), and setting it: EdgeTX checks radio.yml with a CRC-16 (CCITT, from 0xFFFF)
  // of everything after the "checksum: N" line, so that line is written new; nothing else in the file changes
  function crc16(bytes) {
    var c = 0xFFFF;
    for (var i = 0; i < bytes.length; i++) {
      c ^= bytes[i] << 8;
      for (var k = 0; k < 8; k++) c = c & 0x8000 ? ((c << 1) ^ 0x1021) & 0xFFFF : (c << 1) & 0xFFFF;
    }
    return c;
  }
  function themeOf(radioYml) { var m = /^selectedTheme: *"?([^"\r\n]*)"?\r?$/m.exec(radioYml || ""); return m ? m[1] : null; }
  function setTheme(radioYml, name) {
    if (!/^selectedTheme: /m.test(radioYml) || /["\r\n]/.test(name)) return null;     // not a file we know: leave it
    var t = radioYml.replace(/^selectedTheme: .*?(\r?)$/m, function (_, cr) { return 'selectedTheme: "' + name + '"' + cr; });
    var m = /^checksum: \d+(\r?\n)+/.exec(t);
    if (!m) return t;                                    // no checksum line: EdgeTX doesn't check one
    var body = t.slice(m[0].length);
    return "checksum: " + crc16(new TextEncoder().encode(body)) + m[0].slice(m[0].search(/\r?\n/)) + body;
  }

  // mono radios: QuadDeck as the model's only telemetry screen, so PAGE moves only QuadDeck (EdgeTX also uses PAGE to
  // step through telemetry screens). The whole top-level "screens:" block becomes screen 0 = SCRIPT <file>
  // (storage/yaml/yaml_datastructs_128x64.cpp: screens / type / u.script.file, file at most 6 characters)
  function onlyTelemetryScript(text, file) {
    if (!/^[A-Za-z0-9_]{1,6}$/.test(file) || !/^semver: /m.test(text || "")) return null;
    var eol = /\r\n/.test(text) ? "\r\n" : "\n";
    var block = ["screens: ", "   0:", "      type: SCRIPT", "      u:", "         script:", '            file: "' + file + '"'].join(eol) + eol;
    var re = /^screens: *\r?\n(?:[ \t]+.*\r?\n?)*/m;
    if (re.test(text)) return text.replace(re, block);
    return text + (/\n$/.test(text) ? "" : eol) + block;
  }

  // mono (untested on a real radio): a NEW model "QuadDeck" from a source model, the script qd its only telemetry screen
  function makeMonoModel(text) { return onlyTelemetryScript(named(text, false).join("\n"), "qd"); }
  var MONO_NOTE = "Untested: QuadDeck for black-and-white radios runs in the EdgeTX simulator but has not been tried on a real radio yet. Please tell us how it runs.";
  // the mono files QuadDeck may write: SCRIPTS/TELEMETRY/qd.lua, SCRIPTS/QuadDeck/<file>, SCRIPTS/TOOLS/QD_Find.lua
  function monoFiles(files) {
    var out = {};
    Object.keys(files).forEach(function (k) {
      if (k === "SCRIPTS/TELEMETRY/qd.lua" || k === "SCRIPTS/TOOLS/QD_Find.lua" || /^SCRIPTS\/QuadDeck\/[\w.-]+$/.test(k) && !/\.\./.test(k)) out[k] = files[k];
    });
    return out;
  }

  // the plan's lines (HTML; srcName already escaped). o: mono, update, target, appMode, srcName, free, ledOff, accent, rings
  function planLines(o) {
    var p = ['<span id="bakLine"></span>'];
    if (o.mono) {
      p.push("<b>Untested</b> on a real black-and-white radio yet: please tell us how it runs.");
      p.push("Install QuadDeck for black-and-white radios: the telemetry script <code>SCRIPTS/TELEMETRY/qd.lua</code> and its files in <code>SCRIPTS/QuadDeck</code>. Your crafts and settings there are kept.");
      p.push("Add <b>Find my quad</b> to the Tools menu (<code>SCRIPTS/TOOLS/QD_Find.lua</code>).");
      if (o.update) p.push("Update your QuadDeck model <code>" + o.target + "</code>: QuadDeck (script qd) as its only telemetry screen.");
      else p.push("Make a <b>new</b> model \"QuadDeck\" (<code>MODELS/" + o.target + "</code>) from <b>" + o.srcName + "</b>, with QuadDeck (script qd) as its only telemetry screen, so PAGE moves only QuadDeck. " + o.srcName + " keeps its own screens.");
      p.push("Nothing else on the card changes. Your other models are only read.");
      return p;
    }
    p.push("Install the QuadDeck widget in <code>WIDGETS/QuadDeck</code>. Your crafts, packs and settings there are kept.");
    p.push("Add <b>Find my quad</b> to the Tools menu (<code>SCRIPTS/TOOLS/QD_Find.lua</code>) and the model picture <code>IMAGES/quaddeck.png</code>.");
    if (o.update) p.push("Update your QuadDeck model <code>" + o.target + "</code>: picture, " + (o.appMode ? "App mode, " : "") + "widget name.");
    else p.push("Make a <b>new</b> model \"QuadDeck\" (<code>MODELS/" + o.target + "</code>) from <b>" + o.srcName + "</b>, with QuadDeck as its first screen" + (o.appMode ? " (App mode: it opens full screen)" : "") + ".");
    if (o.free.length) p.push("In the QuadDeck model only: free " + o.free.join(", ") + " for QuadDeck's lights.");
    if (o.ledOff && !o.update) p.push("In the QuadDeck model only: turn off the model's own LED script.");
    p.push("Accent: " + o.accent.toLowerCase() + ", in QuadDeck and its theme.");
    if (o.rings !== null) p.push("Tell QuadDeck the gimbal rings are " + (o.rings ? "fitted" : "not fitted") + ".");
    p.push('<span id="themeLine"></span>');
    p.push("Nothing else on the card changes. Your other models are only read.");
    return p;
  }

  var api = { makeMonoModel: makeMonoModel, MONO_NOTE: MONO_NOTE, monoFiles: monoFiles, planLines: planLines, onlyTelemetryScript: onlyTelemetryScript, radioInfo: radioInfo, crc16: crc16, themeOf: themeOf, setTheme: setTheme, modelInfo: modelInfo, makeModel: makeModel, updateModel: updateModel,
    nextModelFile: nextModelFile, suggestSource: suggestSource, semver: semver, SPECS: SPECS, sixPos: sixPos,
    freeSixPos: freeSixPos, ledFunctions: ledFunctions, ledFunctionsOff: ledFunctionsOff, mergeSettings: mergeSettings, radioFacts: radioFacts };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QD = api;
})(this);
