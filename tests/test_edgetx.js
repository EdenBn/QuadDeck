// The radio's own settings (tools/installer/edgetx.js): node tests/test_edgetx.js
const E = require("../tools/installer/edgetx.js"), Q = require("../tools/installer/qd-model.js");
let fails = 0;
const ok = (c, m) => { if (!c) { fails++; console.log("FAIL " + m); } };
const body = ["manuallyEdited: 0", "semver: 2.12.2", "board: tx15", "vBatWarn: 70", "beepMode: mode_nokeys", "lightAutoOff: 12",
  "hapticStrength: 2", "speakerVolume: 20", "vBatMin: 64", "vBatMax: 84", "backlightBright: 87", 'selectedTheme: "EdgeTX Default"',
  "customFn: ", "   0:", '      swtch: "ON"', ""].join("\r\n");
const file = "checksum: " + Q.crc16(new TextEncoder().encode(body)) + "\r\n" + body;

const r = E.readRadio(file);
ok(r.batWarn === 7 && r.batMin === 6.4 && r.batMax === 8.4, "battery read: " + JSON.stringify(r));
ok(r.bright === 13 && r.lightOff === 60 && r.haptic === 3 && r.volume === 20, "others read: " + JSON.stringify(r));
ok(r.idle === undefined && r.imperial === undefined && !("dimTo" in r), "fields the file leaves out stay unset");
ok(E.writable(file) && !E.writable(file.replace("semver: 2.12.2", "semver: 3.0.0")) && !E.writable(file.replace("semver: 2.12.2", "semver: 2.11.9")), "only 2.12 is writable");
ok(E.setRadio(file.replace("semver: 2.12.2", "semver: 3.0.0"), { batWarn: 6.6 }, Q.crc16) === null, "another EdgeTX version: refused");
const d = E.diff(r, { batWarn: 6.6, bright: 13, imperial: 1, volume: 10 });
ok(d.length === 2 && d[0].label === "Battery warning" && d[0].from === "7.0 V" && d[0].to === "6.6 V" && d[1].to === "10", "diff in words: " + JSON.stringify(d));
ok(E.show(E.FIELDS[8], 1) === "Imperial" && E.show(E.FIELDS[3], 40) === "40%" && E.show(E.FIELDS[0], undefined) === "not set", "show in words");
ok(E.readRadio("not a radio file") === null, "unknown file: null");

const t = E.setRadio(file, { batWarn: 6.6, bright: 60 }, Q.crc16);
const tb = t.slice(t.indexOf("\r\n") + 2);
ok(/^vBatWarn: 66\r$/m.test(t) && /^backlightBright: 40\r$/m.test(t), "values written as EdgeTX stores them");
ok(E.setRadio(file, { idle: 15 }, Q.crc16) === null, "a field the file doesn't have: refused, never added");
ok(E.readRadio(E.setRadio(file, { lightOff: 600, haptic: 5 }, Q.crc16)).lightOff === 600, "written values read back");
ok(E.setRadio(file, { lightOff: 0 }, Q.crc16) === null, "screen never on for good from here (5 s minimum, as EdgeTX)");
ok(E.setRadio(file, { batMax: 6.4 }, Q.crc16) === null, "full checked against the file's empty");
const dim = file.replace("board: tx15", "board: tx15\r\nblOffBright: 20").replace(/^checksum: \d+/, "checksum: " + Q.crc16(new TextEncoder().encode(body.replace("board: tx15", "board: tx15\r\nblOffBright: 20"))));
ok(E.readRadio(dim).dimTo === 20 && E.setRadio(dim, { bright: 10 }, Q.crc16) === null && E.setRadio(dim, { bright: 20 }, Q.crc16), "brightness not below the dimmed screen");
ok(+/^checksum: (\d+)/.exec(t)[1] === Q.crc16(new TextEncoder().encode(tb)), "checksum made new");
const same = (a, b) => a.split("\r\n").filter((l) => !/^(checksum|vBatWarn|backlightBright):/.test(l)).join("\n") ===
  b.split("\r\n").filter((l) => !/^(checksum|vBatWarn|backlightBright):/.test(l)).join("\n");
ok(same(file, t), "every other line kept byte for byte");
ok(!/[^\r]\n/.test(t), "Windows line ends kept");
ok(E.setRadio(file, { batMin: 8, batMax: 7 }, Q.crc16) === null, "full below empty refused");
ok(E.setRadio(file, { batWarn: 20 }, Q.crc16) === null, "out of range refused");
ok(E.setRadio(file, { bright: NaN }, Q.crc16) === null, "not a number refused");
ok(E.setRadio("hello", { idle: 5 }, Q.crc16) === null, "unknown file refused");
const lf = E.setRadio("semver: 2.12.2\nboard: tx15\nimperial: 0\n", { imperial: 1 }, Q.crc16);
ok(lf === "semver: 2.12.2\nboard: tx15\nimperial: 1\n", "no checksum line: none added: " + JSON.stringify(lf));
ok(E.check(E.PACKS["2S Li-ion (18650 / 21700)"]).length === 0, "packs are valid");

// an out-of-range value already in the file (lightAutoOff: 0 = never dims) is kept and blocks nothing else
const off = body.replace("lightAutoOff: 12", "lightAutoOff: 0"), offF = "checksum: " + Q.crc16(new TextEncoder().encode(off)) + "\r\n" + off;
const offT = E.setRadio(offF, { volume: 10 }, Q.crc16);
ok(offT && /^speakerVolume: 10\r$/m.test(offT) && /^lightAutoOff: 0\r$/m.test(offT), "lightAutoOff 0 in the file: other writes go, it stays 0");
const ro = E.readRadio(offF);
ok(E.check(Object.assign({}, ro, { volume: 10 }), ro).length === 0 && E.check(Object.assign({}, ro, { lightOff: 0 }), ro).length === 0, "untouched value from the file: not range-checked");
ok(E.check(Object.assign({}, ro, { lightOff: 2 }), ro).length === 1, "changed to 2 s: refused");

console.log(fails ? fails + " failed" : "edgetx: all passed");
process.exit(fails ? 1 : 0);
