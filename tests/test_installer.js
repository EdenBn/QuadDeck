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
// the theme: radio.yml's checksum written new (CRC-16/CCITT-FALSE: "123456789" = 0x29B1), the rest unchanged
ok(Q.crc16(new TextEncoder().encode("123456789")) === 0x29B1, "crc16 check value");
const ry = "checksum: 1\r\nmanuallyEdited: 0\r\nselectedTheme: \"EdgeTX Default\"\r\nboard: tx15\r\n";
const ny = Q.setTheme(ry, "QuadDeck"), nb = ny.slice(ny.indexOf("\n") + 1);
ok(Q.themeOf(ry) === "EdgeTX Default" && Q.themeOf(ny) === "QuadDeck", "theme read and set");
ok(ny.startsWith("checksum: " + Q.crc16(new TextEncoder().encode(nb)) + "\r\n") && nb === ry.slice(ry.indexOf("\n") + 1).replace("EdgeTX Default", "QuadDeck"), "only the theme and the checksum change");
ok(Q.setTheme("board: tx15\n", "QuadDeck") === null && Q.setTheme(ry, 'a"b') === null, "unknown file or a bad name: left alone");
for (const f of ["backup/sd-2026-12-20-1807/RADIO/radio.yml", "sim/sd/RADIO/radio.yml"]) if (fs.existsSync(f)) {
  const t = fs.readFileSync(f, "utf8"), back = Q.setTheme(Q.setTheme(t, "QuadDeck"), Q.themeOf(t));
  ok(back === t, "real radio.yml: set and put back = the same file, checksum too (" + f + ")");
}
ok(Q.radioFacts("").mode === null && Q.radioFacts("").link === null, "radioFacts on an empty file");

// settings page (tools/installer/qd-settings.js): the widget's own files, edited line by line
{
  const S = require("../tools/installer/qd-settings.js");
  // lights.txt as lights.lua writes it (Lt.serialize of the defaults, then of the changed config)
  const A = "v=1\non=0\nsim=0\nmaxBright=0.5\nbuttons=auto\nfb=1\nground=look\nair=heat\nstLeft=pack\nsag=pack\nsix=follow\nidle=1\nseasons=off\n" +
    "d.effect=solid\nd.color=200,200,200\nd.color2=0,0,0\nd.bright=0.15\na.effect=solid\na.color=0,220,60\na.color2=0,0,0\na.bright=0.3\n";
  const B = A.replace("maxBright=0.5", "maxBright=0.75").replace("buttons=auto", "buttons=all").replace("fb=1", "fb=0")
    .replace("six=follow", "six=pack").replace("idle=1", "idle=0").replace("seasons=off", "seasons=xmas");
  ok(S.editLights(A, { maxBright: 0.75, buttons: "all", fb: false, six: "pack", idle: false, seasons: "xmas" }) === B, "lights: edit = Lua serialize");
  const l = S.lightsOf(B);
  ok(l.maxBright === 0.75 && l.buttons === "all" && l.fb === false && l.six === "pack" && l.idle === false && l.seasons === "xmas" && l.known, "lights read back");
  const d = S.lightsOf("");
  ok(d.maxBright === 0.5 && d.six === "follow" && d.idle === true && d.seasons === "off" && d.fb === true, "lights: no file = the widget's defaults");
  ok(!S.lightsOf("v=2\nmaxBright=1\n").known, "lights: unknown version is read only");
  ok(S.lightsOf("v=1\nbuttons=pos\nmaxBright=9\nsix=x\n").buttons === "all" && S.lightsOf("v=1\nmaxBright=9\n").maxBright === 0.5, "lights: old names and bad values as clean()");
  ok(S.editLights(null, { six: "radio" }) === "v=1\nsix=radio\n", "lights: a new file starts with v=1");
  // settings.txt as store.save writes it (any key order); unknown keys kept
  const T = "v=1\nsimArm=-\nSummary=0\nssnOff=hanukkah2026\n";
  const st = S.settingsOf(T);
  ok(st.Summary === 0 && st.TabName === 1 && st.HeatChip === 1 && st.TimerTip === 0, "settings read with defaults");
  ok(S.editSettings(T, { Summary: 1, TabLock: 1 }) === "v=1\nsimArm=-\nSummary=1\nssnOff=hanukkah2026\nTabLock=1\n", "settings: one line changed, one added");
  ok(S.editSettings(null, { TimerTip: 1 }) === "v=1\nTimerTip=1\n", "settings: a new file");
  ok(S.writable(T) && !S.writable("v=2\nSummary=1\n"), "settings: a newer format is never written");
  const back = S.parseKV(S.editSettings(T, { Summary: 1 }));
  ok(back.Summary === 1 && back.simArm === "-" && back.v === 1 && back.ssnOff === "hanukkah2026", "settings: store.lua parse of the result");
  // a quad's file: nav on / off, the rest kept; CRLF lines keep their CR
  const q = "v=1\r\nname=AIR75\r\nltOwn=1\r\n";
  ok(S.editCraft(q, true) === "v=1\r\nname=AIR75\r\nltOwn=1\r\nnav=1\n" && S.craftOf(S.editCraft(q, true)).nav, "craft: Nav on");
  ok(S.editCraft("v=1\nnav=1\nname=A\n", false) === "v=1\nname=A\n", "craft: Nav off removes the line");
  ok(S.isCraftFile("0264646464ab.txt") && !S.isCraftFile("settings.txt") && !S.isCraftFile("0264646464ab-lt.txt"), "craft file names");
  ok(S.parseKV("fp=0264646464\n").fp === "0264646464", "parseKV keeps a fingerprint as text");
  ok(S.settingsOf("v=1\nAccent=3\n").Accent === 3 && S.settingsOf("").Accent === 0 && S.settingsOf("v=1\nAccent=9\n").Accent === 0, "accent 0-4, yellow by default");
  ok(S.editSettings("v=1\nAccent=1\n", { Accent: 4 }) === "v=1\nAccent=4\n", "accent written as its number");
  const th = fs.readFileSync("src/THEMES/QuadDeck/theme.yml", "utf8"), thP = S.themeAccent(th, 2);
  ok(thP && thP.split("\n").filter((l, i) => l !== th.split("\n")[i]).join("|") === "  FOCUS: 0xFF6EAA|  ACTIVE: 0x913F61", "theme.yml: only FOCUS and ACTIVE change (ACTIVE a deep shade)");
  ok(S.themeAccent(thP, 0) === th && S.accentOfTheme(thP) === 2 && S.accentOfTheme(th) === 0, "theme.yml: back to yellow = the shipped file");
  ok(S.themeAccent(th.replace(/\n/g, "\r\n"), 1).indexOf("  FOCUS: 0x5EC8E5\r\n") > 0, "theme.yml: CRLF kept");
  ok(S.themeAccent("colors:\n  FOCUS: 0x112233\n", 1) === null && S.themeAccent(th, 7) === null, "theme.yml: an unknown file or accent is left alone");
  ok(S.lightsOf(A).look.join() === "200,200,200" && S.lightsOf("").look.join() === "200,200,200", "lights: the ground look's colour");

  // setup's accent block, dry run on a pretend card (File System Access handles in memory)
  const card = (files) => {
    const dirH = (path) => ({
      getDirectoryHandle: async (n, o) => { const p = path + n + "/"; if (!Object.keys(files).some((k) => k.startsWith(p)) && !(o && o.create)) throw new Error("NotFound " + p); if (o && o.create) files[p] = files[p] || null; return dirH(p); },
      getFileHandle: async (n, o) => {
        const p = path + n;
        if (typeof files[p] !== "string" && !(o && o.create)) throw new Error("NotFound " + p);
        return { getFile: async () => ({ text: async () => files[p] }), createWritable: async () => { let b = ""; return { write: async (d) => { b += d; }, close: async () => { files[p] = b; } }; } };
      },
    });
    return dirH("");
  };
  (async () => {
    const f1 = { "THEMES/QuadDeck/theme.yml": th, "WIDGETS/QuadDeck/main.lua": "" };
    const l1 = await S.writeLooks(card(f1), 3, 1);
    ok(f1["WIDGETS/QuadDeck/crafts/settings.txt"] === "v=1\nAccent=3\nrings=1\n" && S.accentOfTheme(f1["THEMES/QuadDeck/theme.yml"]) === 3 && /Violet, the QuadDeck theme too/.test(l1.join()), "setup looks: a new card " + JSON.stringify(l1));
    const f2 = { "THEMES/QuadDeck/theme.yml": th, "WIDGETS/QuadDeck/crafts/settings.txt": "v=1\r\nSummary=0\r\nAccent=2\r\n" };
    await S.writeLooks(card(f2), 0, null);
    ok(f2["WIDGETS/QuadDeck/crafts/settings.txt"] === "v=1\r\nSummary=0\r\nAccent=0\r\n" && f2["THEMES/QuadDeck/theme.yml"] === th, "setup looks: an update keeps the other settings; yellow = the shipped theme");
    const f3 = { "WIDGETS/QuadDeck/crafts/settings.txt": "v=2\nAccent=1\n", "THEMES/QuadDeck/theme.yml": "colors:\n  FOCUS: 0x112233\n" };
    const l3 = await S.writeLooks(card(f3), 4, null);
    ok(f3["WIDGETS/QuadDeck/crafts/settings.txt"] === "v=2\nAccent=1\n" && f3["THEMES/QuadDeck/theme.yml"] === "colors:\n  FOCUS: 0x112233\n" && /newer QuadDeck/.test(l3[0]) && /not QuadDeck's own/.test(l3[1]), "setup looks: a newer settings file and a foreign theme are left alone");
    const f4 = { "WIDGETS/QuadDeck/main.lua": "" };
    const l4 = await S.writeLooks(card(f4), 9, 0);
    ok(f4["WIDGETS/QuadDeck/crafts/settings.txt"] === "v=1\nAccent=0\nrings=0\n" && l4.join() === "Accent: Yellow.", "setup looks: no theme on the card, an unknown accent = yellow");
    // mono: QuadDeck as the only telemetry screen; the rest of the model kept
{
  const mono = ["semver: 2.12.2", "header: ", '   name: "Boxer"', "screens: ", "   0:", "      type: VALUES", "      u:", "         lines: ",
    "            0:", "               sources: ", "   1:", "      type: SCRIPT", "      u:", "         script:", '            file: "other"', "view: 0", ""].join("\n");
  const t = Q.onlyTelemetryScript(mono, "qd");
  ok(t === ["semver: 2.12.2", "header: ", '   name: "Boxer"', "screens: ", "   0:", "      type: SCRIPT", "      u:", "         script:",
    '            file: "qd"', "view: 0", ""].join("\n"), "mono: screens replaced, rest kept: " + JSON.stringify(t));
  ok(Q.onlyTelemetryScript("semver: 2.12.2\r\nview: 0\r\n", "qd") === 'semver: 2.12.2\r\nview: 0\r\nscreens: \r\n   0:\r\n      type: SCRIPT\r\n      u:\r\n         script:\r\n            file: "qd"\r\n', "mono: block added, CRLF kept");
  ok(Q.onlyTelemetryScript("semver: 2.12.2\n", "toolongname") === null && Q.onlyTelemetryScript("hello", "qd") === null, "mono: bad input refused");
}
// mono in the installer (untested): found from the board, its own files only under SCRIPTS, no widget, theme or lights
{
  ok(Q.radioInfo(Y("boxer", "2.12.2"), []).mono && !Q.radioInfo(Y("tx15", "2.12.2"), []).mono && !Q.radioInfo(Y("nope", "2.12.2"), []).mono, "mono: known black-and-white boards only");
  ok(/^Untested: QuadDeck for black-and-white radios runs in the EdgeTX simulator but has not been tried on a real radio yet\. Please tell us how it runs\.$/.test(Q.MONO_NOTE || ""), "mono: the untested note");
  const mf = Q.monoFiles ? Q.monoFiles({ "SCRIPTS/TELEMETRY/qd.lua": "a", "SCRIPTS/QuadDeck/msp.lua": "b", "SCRIPTS/TOOLS/QD_Find.lua": "c",
    "SCRIPTS/TELEMETRY/other.lua": "x", "WIDGETS/QuadDeck/main.lua": "x", "THEMES/QuadDeck/theme.yml": "x", "SCRIPTS/QuadDeck/crafts/a.txt": "x", "SCRIPTS/QuadDeck/../RADIO/radio.yml": "x" }) : {};
  ok(Object.keys(mf).join() === "SCRIPTS/TELEMETRY/qd.lua,SCRIPTS/QuadDeck/msp.lua,SCRIPTS/TOOLS/QD_Find.lua", "mono: files only under SCRIPTS paths: " + Object.keys(mf));
  const colour = { update: null, target: "model7.yml", appMode: true, srcName: "Air75", free: ["SW1"], ledOff: true, accent: "Yellow", rings: 1 };
  const cl = Q.planLines ? Q.planLines(colour) : [];
  ok(cl.join("|") === ['<span id="bakLine"></span>', "Install the QuadDeck widget in <code>WIDGETS/QuadDeck</code>. Your crafts, packs and settings there are kept.",
    "Add <b>Find my quad</b> to the Tools menu (<code>SCRIPTS/TOOLS/QD_Find.lua</code>) and the model picture <code>IMAGES/quaddeck.png</code>.",
    'Make a <b>new</b> model "QuadDeck" (<code>MODELS/model7.yml</code>) from <b>Air75</b>, with QuadDeck as its first screen (App mode: it opens full screen).',
    "In the QuadDeck model only: free SW1 for QuadDeck's lights.", "In the QuadDeck model only: turn off the model's own LED script.",
    "Accent: yellow, in QuadDeck and its theme.", "Tell QuadDeck the gimbal rings are fitted.", '<span id="themeLine"></span>',
    "Nothing else on the card changes. Your other models are only read."].join("|"), "colour plan unchanged: " + cl.join("|"));
  const ml = Q.planLines ? Q.planLines(Object.assign({}, colour, { mono: true })).join("|") : "";
  ok(/SCRIPTS\/TELEMETRY\/qd\.lua/.test(ml) && /SCRIPTS\/QuadDeck/.test(ml) && /QD_Find/.test(ml) && /Untested/.test(ml) && !/WIDGETS|THEMES|IMAGES|theme|Accent|rings|LED|bakLine.*themeLine/.test(ml.replace('<span id="bakLine"></span>', "")), "mono plan: SCRIPTS only, no widget, theme or lights: " + ml);
  const src = ["semver: 2.12.2", "header: ", '   name: "Boxer quad"', '   bitmap: ""', "screens: ", "   0:", "      type: VALUES", "view: 0", ""].join("\n");
  const mm = Q.makeMonoModel ? Q.makeMonoModel(src) : "";
  ok(mm === ["semver: 2.12.2", "header: ", '   name: "QuadDeck"', '   bitmap: ""', "screens: ", "   0:", "      type: SCRIPT", "      u:", "         script:", '            file: "qd"', "view: 0", ""].join("\n"), "mono model: named QuadDeck, qd its only telemetry screen, no widget: " + JSON.stringify(mm));
  // the built setup page carries the mono files, and only under SCRIPTS
  if (fs.existsSync("dist/setup.html")) {
    const page = fs.readFileSync("dist/setup.html", "utf8"), mono = /var MONO = (\{[\s\S]*?\});/.exec(page), files = /var FILES = (\{[\s\S]*?\});/.exec(page);
    const mk = mono ? Object.keys(JSON.parse(mono[1])) : [];
    ok(mk.indexOf("SCRIPTS/TELEMETRY/qd.lua") >= 0 && mk.length > 5 && mk.every((k) => k === "SCRIPTS/TELEMETRY/qd.lua" || k === "SCRIPTS/TOOLS/QD_Find.lua" || /^SCRIPTS\/QuadDeck\/[^/]+$/.test(k)), "setup page: mono files under SCRIPTS only: " + mk.slice(0, 4));
    ok(files && !Object.keys(JSON.parse(files[1])).some((k) => /^SCRIPTS\/(TELEMETRY|QuadDeck)\//.test(k)), "setup page: the colour files have no mono ones");
  }
}
console.log(fails ? fails + " failed" : "all installer tests passed");
    process.exit(fails ? 1 : 0);
  })();
}
