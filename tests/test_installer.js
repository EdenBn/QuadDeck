// Web installer logic (tools/installer/qd-model.js): node tests/test_installer.js
const Q = require("../tools/installer/qd-model.js"), fs = require("fs");
let fails = 0;
const ok = (c, m) => { if (!c) { fails++; console.log("FAIL " + m); } };
const Y = (board, ver) => "semver: " + ver + "\nboard: " + board + '\ncurrModelFilename: "model1.yml"\n';
ok(Q.radioInfo(Y("tx15", "2.12.2"), []).supported, "TX15 on 2.12: supported");
ok(!Q.radioInfo(Y("tx15", "2.10.5"), []).supported, "EdgeTX 2.10: not supported");
ok(!Q.radioInfo(Y("tx12", "2.12.0"), []).supported, "black-and-white radio: not supported");
ok(!Q.radioInfo(Y("x10", "2.12.0"), ["WIDGETS"]).supported, "no touch screen: not supported");
ok(Q.radioInfo(Y("tx16s", "2.11.0"), ["WIDGETS"]).supported, "TX16S: supported");
// the six buttons: type, and where the model uses them
const m = ["semver: 2.12.2", "mixData: ", "   0:", "      swtch: \"!SW2\"", "customSwitches: ", "   SW1:", '      name: ""',
  "      type: 2POS", "   SW2:", '      name: "Beep"', "      type: TOGGLE", "   SW3:", "      type: NONE", "customFn: ", "   0:",
  '      swtch: "ON"', "      func: RGB_LED", '      def: "gblyel,1,On"'].join("\n");
const six = Q.sixPos(m);
ok(six.length === 3 && six[1].name === "Beep" && six[1].uses.join() === "mixData" && !six[0].uses.length && six[2].free, "sixPos: " + JSON.stringify(six));
const f = Q.sixPos(Q.freeSixPos(m, ["SW1"]));
ok(f[0].type === "NONE" && f[1].type === "TOGGLE", "freeSixPos frees only SW1");
ok(Q.ledFunctions(m)[0].active && !Q.ledFunctions(Q.ledFunctionsOff(m))[0].active, "LED script turned off");
ok(Q.mergeSettings("v=1\nrings=1\n", { rings: 0 }) === "v=1\nrings=0\n", "settings merged");
// the same model as the PowerShell installer makes (real card files, when present)
const dir = "backup/sd-2026-12-12-2312/MODELS/";
if (fs.existsSync(dir + "model5.yml")) {
  const a = Q.freeSixPos(Q.makeModel(fs.readFileSync(dir + "model1.yml", "utf8"), true), ["SW1", "SW2", "SW3", "SW4", "SW5", "SW6"]);
  ok(a === fs.readFileSync(dir + "model5.yml", "utf8"), "makeModel = txmodel.ps1 (model5)");
}
// what the card says about the radio itself
const rf = Q.radioFacts("semver: 2.12.2\r\nboard: tx15\r\nstickMode: 1\r\nglobalTimer: 162052\r\ninternalModule: TYPE_CROSSFIRE\r\nswitchConfig: \r\n   SA:\r\n      name: \"\"\r\n      type: 3POS\r\n   SF:\r\n      name: \"Arm\"\r\n      type: TOGGLE\r\n   SW1:\r\n      type: 2POS\r\ncurrModelFilename: \"model5.yml\"\r\n");
ok(rf.mode === 2 && rf.hours === 45 && rf.link === "ELRS" && rf.switches.SA.type === "3POS" && rf.switches.SF.name === "Arm" && rf.switches.SF.type === "TOGGLE" && rf.switches.SW1.type === "2POS", "radioFacts: " + JSON.stringify(rf));
ok(Q.radioFacts("").mode === null && Q.radioFacts("").link === null, "radioFacts on an empty file");
console.log(fails ? fails + " failed" : "all installer tests passed");
process.exit(fails ? 1 : 0);
