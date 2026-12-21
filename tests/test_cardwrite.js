// Card writes of the setup, settings and installer pages (tools/installer/qd-settings.js): node tests/test_cardwrite.js
const S = require("../tools/installer/qd-settings.js"), fs = require("fs");
let fails = 0;
const ok = (c, m) => { if (!c) { fails++; console.log("FAIL " + m); } };
// a pretend card: File System Access handles over { "path/file": text, "path/dir/": null }
const card = (files) => {
  const dirH = (path) => ({
    getDirectoryHandle: async (n, o) => {
      const p = path + n + "/";
      if (typeof files[path + n] === "string") throw new Error("TypeMismatch " + p);
      if (!(p in files) && !Object.keys(files).some((k) => k.startsWith(p))) { if (!(o && o.create)) throw new Error("NotFound " + p); files[p] = null; }
      return dirH(p);
    },
    getFileHandle: async (n, o) => {
      const p = path + n;
      if (typeof files[p] !== "string" && !(o && o.create)) throw new Error("NotFound " + p);
      return { getFile: async () => ({ text: async () => files[p], size: files[p].length }),
        createWritable: async () => { let b = ""; return { write: async (d) => { b += d; }, close: async () => { files[p] = b; } }; } };
    },
  });
  return dirH("");
};
const src = (f) => fs.readFileSync("tools/installer/" + f, "utf8");

(async () => {
  // 1. backup folders: to the second, and never one that is there already
  ok(/^\d{4}-\d\d-\d\d-\d{6}$/.test(S.stamp(new Date(2026, 11, 21, 9, 5, 7))) && S.stamp(new Date(2026, 11, 21, 9, 5, 7)) === "2026-12-21-090507", "stamp has seconds");
  const b = { "QuadDeck-backup-sd-x/RADIO/radio.yml": "good" }, br = card(b);
  const n1 = await S.freshDir(br, "QuadDeck-backup-sd-x"), n2 = await S.freshDir(br, "QuadDeck-backup-sd-x");
  ok(n1.name === "QuadDeck-backup-sd-x-2" && n2.name === "QuadDeck-backup-sd-x-3" && b["QuadDeck-backup-sd-x/RADIO/radio.yml"] === "good", "a second backup in the same second gets its own folder: " + n1.name + " " + n2.name);
  ok((await S.freshDir(br, "new")).name === "new", "a free name is used as it is");
  const setup = src("setup.js"), index = src("index.src.html");
  ok(!/function stamp\(/.test(setup) && !/function stamp\(/.test(index), "setup and installer pages use the stamp with seconds");
  ok(/QDS\.freshDir\(bakRoot/.test(setup) && /QDS\.freshDir\(bakRoot/.test(index) && /QDS\.freshDir\(bak, "before-restore-/.test(setup), "backup and before-restore folders are always new ones");
  ok(/\/\*QDSETTINGS\*\//.test(index) && /index\.src\.html[\s\S]*?QDSETTINGS/.test(src("build.py")), "the installer page carries the card helpers");

  // 2-4. a file the page read earlier: re-read, stop if changed, keep the old one, write, read back
  const c = { "RADIO/radio.yml": "old", "WIDGETS/QuadDeck/backup/": null }, cr = card(c);
  const rd = await cr.getDirectoryHandle("RADIO"), bd = await (await cr.getDirectoryHandle("WIDGETS")).getDirectoryHandle("QuadDeck").then((q) => q.getDirectoryHandle("backup"));
  await S.replaceFile(rd, "radio.yml", "old", "new", { dir: bd, name: "radio.yml.1" });
  ok(c["RADIO/radio.yml"] === "new" && c["WIDGETS/QuadDeck/backup/radio.yml.1"] === "old", "written, the file from before kept beside it");
  let err = null;
  try { await S.replaceFile(rd, "radio.yml", "old", "newer", { dir: bd, name: "radio.yml.2" }); } catch (e) { err = e; }
  ok(err && err.stale && err.now === "new" && c["RADIO/radio.yml"] === "new" && !("WIDGETS/QuadDeck/backup/radio.yml.2" in c) && /open the card again/.test(err.message), "changed on the card since read: nothing written");
  const m = { "MODELS/model1.yml": "a" }, md = await card(m).getDirectoryHandle("MODELS");
  err = null; try { await S.replaceFile(md, "model2.yml", undefined, "qd"); } catch (e) { err = e; }
  ok(!err && m["MODELS/model2.yml"] === "qd", "a new model file, not there when read: written");
  m["MODELS/model3.yml"] = "made on the radio";
  err = null; try { await S.replaceFile(md, "model3.yml", undefined, "qd"); } catch (e) { err = e; }
  ok(err && err.stale && m["MODELS/model3.yml"] === "made on the radio", "a model file that appeared since: not written over");
  // a card that doesn't keep what is written
  const bad = card({ "f.txt": "x" }), bf = await bad.getFileHandle("f.txt");
  const lossy = { getFileHandle: async (n, o) => n === "f.txt" ? { getFile: bf.getFile, createWritable: async () => ({ write: async () => {}, close: async () => {} }) } : bad.getFileHandle(n, o) };
  err = null; try { await S.replaceFile(lossy, "f.txt", "x", "y"); } catch (e) { err = e; }
  ok(err && /read back/.test(err.message), "a write that doesn't read back is an error");
  ok(await S.unchanged(md, "model1.yml", "a") && !(await S.unchanged(md, "model1.yml", "b")) && await S.unchanged(md, "model9.yml", null), "unchanged()");
  ok(/QDS\.replaceFile\(/.test(setup) && /writeRadioYml\(ty\)/.test(setup) && /QDS\.replaceFile\(md, S\.target/.test(setup), "setup: radio.yml (theme, put back, settings) and the model go through replaceFile");
  ok(/async function writeRadioYml\(t\) \{[^}]*replaceFile/.test(setup), "writeRadioYml re-reads, keeps a copy and reads back");
  const settings = src("settings.js");
  ok(/\bS\.unchanged\(/.test(settings) && /\.replaceFile\(/.test(settings), "settings page: each file re-read before it is written");

  // 5. a restore that stops: the message says what is true; sizes compared after the put-back
  const r = { "MODELS/a.yml": "1234", "MODELS/b.yml": "12" }, rr = card(r);
  const list = [{ path: "MODELS/a.yml", h: { getFile: async () => ({ size: 4 }) } }, { path: "MODELS/b.yml", h: { getFile: async () => ({ size: 3 }) } }, { path: "MODELS/c.yml", h: { getFile: async () => ({ size: 1 }) } }];
  ok((await S.differ(rr, list)).join() === "MODELS/b.yml,MODELS/c.yml", "differ: a short copy and a missing one");
  ok(!/backup folder is untouched/.test(setup) && /QDS\.differ\(S\.sd, files\)/.test(setup), "restore: no 'untouched' claim, sizes checked after");

  console.log(fails ? fails + " failed" : "all card-write tests passed");
  process.exit(fails ? 1 : 0);
})();
