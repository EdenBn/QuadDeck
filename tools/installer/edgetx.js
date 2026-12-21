// QuadDeck · © 2026 Eden Banim · MIT
// The radio's own settings (RADIO/radio.yml) that are slow to set on a small screen: battery range, brightness,
// timeouts, volume, units. Read and changed line by line; every other line stays byte for byte.
// Field names, offsets and limits are EdgeTX 2.12's (storage/yaml/yaml_datastructs_*.cpp, radio_setup.cpp,
// radio_hardware.cpp). A field the file leaves out is not shown and never written; only 2.12 files are changed.
(function (root) {
  "use strict";

  // key in radio.yml, label, unit, file value -> shown value, shown -> file, shown limits, step
  var F = [
    { id: "batWarn", key: "vBatWarn", label: "Battery warning", unit: "V", get: d10, set: x10, min: 3, max: 12, step: 0.1 },
    { id: "batMin", key: "vBatMin", label: "Battery empty", unit: "V", get: d10, set: x10, min: 3, max: 15.9, step: 0.1 },
    { id: "batMax", key: "vBatMax", label: "Battery full", unit: "V", get: d10, set: x10, min: 3.1, max: 16, step: 0.1 },
    { id: "bright", key: "backlightBright", label: "Screen brightness", unit: "%", get: inv, set: inv, min: 1, max: 100, step: 1, color: true },
    { id: "lightOff", key: "lightAutoOff", label: "Screen dims after", unit: "s", get: function (v) { return v * 5; },
      set: function (s) { return Math.round(s / 5); }, min: 5, max: 600, step: 5 },
    { id: "idle", key: "inactivityTimer", label: "Untouched-radio alarm", unit: "min", get: id, set: id, min: 0, max: 250, step: 1 },
    { id: "volume", key: "speakerVolume", label: "Volume", unit: "", get: id, set: id, min: 0, max: 23, step: 1 },
    { id: "haptic", key: "hapticStrength", label: "Vibration strength", unit: "", get: function (v) { return v + 1; },
      set: function (s) { return s - 1; }, min: 1, max: 5, step: 1 },
    { id: "imperial", key: "imperial", label: "Units", unit: "", get: id, set: id, min: 0, max: 1, step: 1, names: ["Metric", "Imperial"] }
  ];
  function id(v) { return v; }
  function d10(v) { return v / 10; }
  function x10(s) { return Math.round(s * 10); }
  function inv(v) { return 100 - v; }

  function line(t, key) { var m = new RegExp("^" + key + ": *(-?\\d+)\\r?$", "m").exec(t); return m ? +m[1] : null; }

  // shown values of the fields the file has (one it leaves out stays undefined: not shown, not written);
  // dimTo = the dimmed screen's brightness, which the bright one may not go under
  function readRadio(t) {
    var out = {};
    if (!/^board: /m.test(t || "")) return null;
    F.forEach(function (f) { var v = line(t, f.key); if (v !== null) out[f.id] = f.get(v); });
    var dim = line(t, "blOffBright"); if (dim !== null) out.dimTo = dim;
    return out;
  }

  // only EdgeTX 2.12's radio.yml is changed; any other version is shown, read-only
  function writable(t) { return /^semver: 2\.12\.\d+/m.test(t || ""); }

  // a value in words, as the radio shows it
  function show(f, v) {
    if (v === undefined) return "not set";
    if (f.names) return f.names[v] || String(v);
    return (f.step < 1 ? v.toFixed(1) : String(v)) + (f.unit ? (f.unit === "%" ? "%" : " " + f.unit) : "");
  }

  // what changes, in words: [{ id, label, from, to }] for each field whose value differs
  function diff(cur, want) {
    return F.filter(function (f) { return want[f.id] !== undefined && cur[f.id] !== undefined && want[f.id] !== cur[f.id]; })
      .map(function (f) { return { id: f.id, label: f.label, from: show(f, cur[f.id]), to: show(f, want[f.id]) }; });
  }

  // problems with a set of shown values, in words; [] = fine. cur = the file's values: one left as the file has it
  // is not checked (an out-of-range value there, like lightAutoOff 0, is the radio's own and blocks nothing)
  function check(v, cur) {
    var bad = [], ch = function () { return !cur || [].some.call(arguments, function (k) { return v[k] !== cur[k]; }); };
    F.forEach(function (f) {
      var x = v[f.id];
      if (x === undefined || !ch(f.id)) return;
      if (typeof x !== "number" || !isFinite(x) || x < f.min || x > f.max) bad.push(f.label + " must be " + f.min + " to " + f.max + (f.unit ? " " + f.unit : ""));
    });
    if (v.batMin !== undefined && v.batMax !== undefined && v.batMax <= v.batMin && ch("batMin", "batMax")) bad.push("Battery full must be above battery empty");
    if (v.batWarn !== undefined && v.batMin !== undefined && v.batWarn < v.batMin && ch("batWarn", "batMin")) bad.push("Battery warning must not be below battery empty");
    if (v.bright !== undefined && v.dimTo !== undefined && v.bright < v.dimTo && ch("bright")) bad.push("Screen brightness must not be below the dimmed screen's (" + v.dimTo + "%)");
    return bad;
  }

  // the file with only the changed fields rewritten and the checksum line made new; null = refused (not a 2.12
  // radio.yml, a field the file doesn't have, or values that don't fit together with the rest)
  function setRadio(t, changes, crc16) {
    var cur = writable(t) && readRadio(t);
    if (!cur || F.some(function (f) { return changes[f.id] !== undefined && cur[f.id] === undefined; })) return null;
    var all = {}; Object.keys(cur).forEach(function (k) { all[k] = cur[k]; });
    F.forEach(function (f) { if (changes[f.id] !== undefined) all[f.id] = changes[f.id]; });
    if (check(all, cur).length) return null;
    F.forEach(function (f) {
      if (changes[f.id] === undefined) return;
      var val = f.set(changes[f.id]);
      t = t.replace(new RegExp("^" + f.key + ": *-?\\d+(\\r?)$", "m"), function (_, cr) { return f.key + ": " + val + cr; });
    });
    var m = /^checksum: \d+(\r?\n)+/.exec(t);
    if (!m) return t;                                                // no checksum line: EdgeTX doesn't check one
    var body = t.slice(m[0].length);
    return "checksum: " + crc16(new TextEncoder().encode(body)) + m[0].slice(m[0].search(/\r?\n/)) + body;
  }

  // common batteries for a 2-cell radio; the user can still type any value
  var PACKS = {
    "2S Li-ion (18650 / 21700)": { batMin: 6.0, batMax: 8.4, batWarn: 6.6 },
    "2S LiPo": { batMin: 6.6, batMax: 8.4, batWarn: 7.0 },
    "1S Li-ion / LiPo": { batMin: 3.3, batMax: 4.2, batWarn: 3.5 }
  };

  var api = { FIELDS: F, PACKS: PACKS, readRadio: readRadio, writable: writable, show: show, diff: diff, check: check, setRadio: setRadio };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QDE = api;
})(this);
