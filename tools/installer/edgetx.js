// QuadDeck · © 2026 Eden Banim · MIT
// The radio's own settings (RADIO/radio.yml) that are slow to set on a small screen: battery range, brightness,
// timeouts, volume, units. Read and changed line by line; every other line stays byte for byte.
// Field names, offsets and limits are EdgeTX 2.12's (storage/yaml/yaml_datastructs_*.cpp, radio_setup.cpp,
// radio_hardware.cpp). EdgeTX finds each field by name, so a missing one is added after "board:".
(function (root) {
  "use strict";

  // key in radio.yml, label, unit, file value -> shown value, shown -> file, shown limits, step
  var F = [
    { id: "batWarn", key: "vBatWarn", label: "Battery warning", unit: "V", get: d10, set: x10, min: 3, max: 12, step: 0.1 },
    { id: "batMin", key: "vBatMin", label: "Battery empty", unit: "V", get: d10, set: x10, min: 3, max: 11.9, step: 0.1 },
    { id: "batMax", key: "vBatMax", label: "Battery full", unit: "V", get: d10, set: x10, min: 3.1, max: 16, step: 0.1 },
    { id: "bright", key: "backlightBright", label: "Screen brightness", unit: "%", get: inv, set: inv, min: 1, max: 100, step: 1, color: true },
    { id: "lightOff", key: "lightAutoOff", label: "Screen dims after", unit: "s", get: function (v) { return v * 5; },
      set: function (s) { return Math.round(s / 5); }, min: 0, max: 600, step: 5 },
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

  // shown values of every field the file has (a field the file leaves out is EdgeTX's 0)
  function readRadio(t) {
    var out = {};
    if (!/^board: /m.test(t || "")) return null;
    F.forEach(function (f) { var v = line(t, f.key); out[f.id] = f.get(v === null ? 0 : v); });
    return out;
  }

  // problems with a set of shown values, in words; [] = fine
  function check(v) {
    var bad = [];
    F.forEach(function (f) {
      var x = v[f.id];
      if (x === undefined) return;
      if (typeof x !== "number" || !isFinite(x) || x < f.min || x > f.max) bad.push(f.label + " must be " + f.min + " to " + f.max + (f.unit ? " " + f.unit : ""));
    });
    if (v.batMin !== undefined && v.batMax !== undefined && v.batMax <= v.batMin) bad.push("Battery full must be above battery empty");
    if (v.batWarn !== undefined && v.batMin !== undefined && v.batWarn < v.batMin) bad.push("Battery warning must not be below battery empty");
    return bad;
  }

  // the file with only the changed fields rewritten and the checksum line made new; null = not a radio.yml we know
  function setRadio(t, changes, crc16) {
    if (!/^board: .*$/m.test(t || "") || check(changes).length) return null;
    var eol = /\r\n/.test(t) ? "\r\n" : "\n";
    F.forEach(function (f) {
      if (changes[f.id] === undefined) return;
      var val = f.set(changes[f.id]);
      if (line(t, f.key) !== null) t = t.replace(new RegExp("^" + f.key + ": *-?\\d+(\\r?)$", "m"), function (_, cr) { return f.key + ": " + val + cr; });
      else t = t.replace(/^(board: .*?)(\r?\n)/m, function (_, b, nl) { return b + nl + f.key + ": " + val + nl; });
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

  var api = { FIELDS: F, PACKS: PACKS, readRadio: readRadio, check: check, setRadio: setRadio };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QDE = api;
})(this);
