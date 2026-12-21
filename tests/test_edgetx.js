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
ok(r.bright === 13 && r.lightOff === 60 && r.haptic === 3 && r.volume === 20 && r.idle === 0 && r.imperial === 0, "others read: " + JSON.stringify(r));
ok(E.readRadio("not a radio file") === null, "unknown file: null");

const t = E.setRadio(file, { batWarn: 6.6, bright: 60, idle: 15 }, Q.crc16);
const tb = t.slice(t.indexOf("\r\n") + 2);
ok(/^vBatWarn: 66\r$/m.test(t) && /^backlightBright: 40\r$/m.test(t), "values written as EdgeTX stores them");
ok(/^board: tx15\r\ninactivityTimer: 15\r$/m.test(t), "a missing field goes after board:");
ok(+/^checksum: (\d+)/.exec(t)[1] === Q.crc16(new TextEncoder().encode(tb)), "checksum made new");
const same = (a, b) => a.split("\r\n").filter((l) => !/^(checksum|vBatWarn|backlightBright|inactivityTimer):/.test(l)).join("\n") ===
  b.split("\r\n").filter((l) => !/^(checksum|vBatWarn|backlightBright|inactivityTimer):/.test(l)).join("\n");
ok(same(file, t), "every other line kept byte for byte");
ok(!/[^\r]\n/.test(t), "Windows line ends kept");
ok(E.setRadio(file, { batMin: 8, batMax: 7 }, Q.crc16) === null, "full below empty refused");
ok(E.setRadio(file, { batWarn: 20 }, Q.crc16) === null, "out of range refused");
ok(E.setRadio(file, { bright: NaN }, Q.crc16) === null, "not a number refused");
ok(E.setRadio("hello", { idle: 5 }, Q.crc16) === null, "unknown file refused");
const lf = E.setRadio("semver: 2.12.2\nboard: tx15\nimperial: 0\n", { imperial: 1 }, Q.crc16);
ok(lf === "semver: 2.12.2\nboard: tx15\nimperial: 1\n", "no checksum line: none added: " + JSON.stringify(lf));
ok(E.check(E.PACKS["2S Li-ion (18650 / 21700)"]).length === 0, "packs are valid");

console.log(fails ? fails + " failed" : "edgetx: all passed");
process.exit(fails ? 1 : 0);
