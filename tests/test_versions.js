// Versions and updates (tools/installer/qd-versions.js): node tests/test_versions.js
// EDGETX_ZIP=<path to edgetx-firmware-vX.zip> also checks a real release zip.
const V = require("../tools/installer/qd-versions.js"), zlib = require("zlib"), fs = require("fs");
let fails = 0;
const ok = (c, m) => { if (!c) { fails++; console.log("FAIL " + m); } };

// tags: numbered only, pre-releases below their release
ok(V.ver("nightly") === null && V.ver("v2.12.6").text === "2.12.6" && V.ver("4.2.0-RC1").pre === "RC1", "ver");
ok(V.cmp(V.ver("v2.12.0-rc4"), V.ver("v2.12.0")) < 0 && V.cmp(V.ver("2.12.6"), V.ver("2.11.9")) > 0, "cmp");
const R = (tag, pre, asset) => ({ tag_name: tag, prerelease: pre, draft: false, html_url: "u/" + tag, published_at: "2026-11-29T00:00:00Z",
  assets: asset ? [{ name: "edgetx-cpn-win64-" + tag + ".zip" }, { name: "edgetx-firmware-" + tag + ".zip", browser_download_url: "dl/" + tag, size: 9 }] : [] });
const etx = V.releases([R("nightly", true), R("v2.12.6", false, 1), R("v2.11.9", false, 1), R("v3.0.0-rc1", true, 1), R("v2.12.5", false, 1)]);
ok(etx.map(r => r.tag).join() === "v3.0.0-rc1,v2.12.6,v2.12.5,v2.11.9", "releases sorted, nightly gone: " + etx.map(r => r.tag));
ok(etx[1].asset.name === "edgetx-firmware-v2.12.6.zip" && etx[1].asset.url === "dl/v2.12.6", "firmware asset");
const T = V.parseTested("# comment\nedgetx 2.12\nelrs 4.1\nbetaflight 2026.12\n");
ok(T.edgetx === "2.12" && T.elrs === "4.1" && T.betaflight === "2026.12", "parseTested");
let a = V.advise(etx, T.edgetx, V.ver("2.12.2"));
ok(a.stable.tag === "v2.12.6" && a.rec.tag === "v2.12.6" && a.pre.tag === "v3.0.0-rc1" && !a.newer && a.state === "update", "EdgeTX 2.12.2: update to 2.12.6");
ok(V.advise(etx, T.edgetx, "2.12.6").state === "current", "2.12.6: current");
ok(V.advise(etx, T.edgetx, "3.0.0-rc1").state === "ahead", "3.0 rc: newer than tested");
ok(V.advise(etx, T.edgetx, null).state === "unknown", "no version: unknown");
// a stable 3.0 out, untested: still recommend 2.12, and say 3.0 exists
a = V.advise(V.releases([R("v3.0.0", false, 1), R("v2.12.6", false, 1)]), "2.12", "2.12.6");
ok(a.rec.tag === "v2.12.6" && a.newer.tag === "v3.0.0" && a.stable.tag === "v3.0.0" && a.state === "current", "untested 3.0: " + JSON.stringify(a.newer));
const elrs = V.releases([R("4.2.0-RC1", true), R("4.1.0", false), R("4.0.1", false), R("3.6.4", false)]);
a = V.advise(elrs, T.elrs, null);
ok(a.rec.tag === "4.1.0" && a.pre.tag === "4.2.0-RC1", "ELRS: 4.1.0 recommended, 4.2 RC is a pre-release");
ok(V.mark(V.ver("2.12.6"), "2.12") === "tested" && V.mark(V.ver("3.0.0"), "2.12") === "newer than tested" && V.mark(V.ver("2.11.9"), "2.12") === "older", "mark");
// QuadDeck's own update line: a newer release first, then the card against this page
ok(V.qdUpdate("0.14.2", "0.14.1", "v0.14.2").kind === "card" && /0\.14\.1.*0\.14\.2/.test(V.qdUpdate("0.14.2", "0.14.1", null).text), "card older: setup updates it");
ok(V.qdUpdate("0.14.1", "0.14.1", "v0.14.2").kind === "new", "saved installer older than the release");
ok(V.qdUpdate("0.14.2", "0.14.2", "v0.14.2") === null && V.qdUpdate("0.14.2", null, null) === null && V.qdUpdate("0.14.2", "?", "nightly") === null, "all agree / unknown: nothing");
ok(V.qdUpdate("0.14.1", "0.14.2", null).kind === "ahead", "card newer than the installer");
// the update route: H7 radios via the UF2 drive, never the SD card
ok(V.route("tx15") === "uf2" && V.route("tx16smk3") === "uf2" && V.route("tx16s") === "sd" && V.route("x", "tx16s-abc.bin") === "sd" && V.route("x", "tx15-abc.uf2") === "uf2", "route");

// a release zip, made here: deflate and stored entries
function zip(files) {
  const loc = [], cen = []; let off = 0;
  for (const [name, data, store] of files) {
    const nm = Buffer.from(name), comp = store ? data : zlib.deflateRawSync(data), crc = V.crc32(data);
    const h = Buffer.alloc(30); h.writeUInt32LE(0x04034b50, 0); h.writeUInt16LE(store ? 0 : 8, 8); h.writeUInt32LE(crc, 14);
    h.writeUInt32LE(comp.length, 18); h.writeUInt32LE(data.length, 22); h.writeUInt16LE(nm.length, 26);
    const c = Buffer.alloc(46); c.writeUInt32LE(0x02014b50, 0); c.writeUInt16LE(store ? 0 : 8, 10); c.writeUInt32LE(crc, 16);
    c.writeUInt32LE(comp.length, 20); c.writeUInt32LE(data.length, 24); c.writeUInt16LE(nm.length, 28); c.writeUInt32LE(off, 42);
    loc.push(h, nm, comp); cen.push(c, nm); off += 30 + nm.length + comp.length;
  }
  const cd = Buffer.concat(cen), e = Buffer.alloc(22);
  e.writeUInt32LE(0x06054b50, 0); e.writeUInt16LE(files.length, 8); e.writeUInt16LE(files.length, 10); e.writeUInt32LE(cd.length, 12); e.writeUInt32LE(off, 16);
  return new Uint8Array(Buffer.concat([...loc, cd, e]));
}
function uf2(image) {   // 256 bytes per 512-byte block, like EdgeTX's
  const out = [];
  for (let i = 0; i < image.length; i += 256) {
    const b = Buffer.alloc(512); b.writeUInt32LE(0x0A324655, 0); b.writeUInt32LE(0x9E5D5157, 4); b.writeUInt32LE(0x8000, 8);
    b.writeUInt32LE(0x08000000 + i, 12); b.writeUInt32LE(256, 16); image.copy(b, 32, i, i + 256); b.writeUInt32LE(0x0AB16F30, 508); out.push(b);
  }
  return Buffer.concat(out);
}
const img = (s) => Buffer.concat([Buffer.alloc(700, 7), Buffer.from(s), Buffer.alloc(3000, 1)]);
(async () => {
  const z = zip([["fw.json", Buffer.from("{}"), true], ["tx16s-d218bfe.bin", img("BOOT10edgetx-tx16s-v2.12.6 (d218bfef)")],
    ["x9e-hall-d218bfe.bin", img("edgetx-x9e-2.12.6 (d218bfef)")], ["x9e-d218bfe.bin", img("edgetx-x9e-2.12.6 (d218bfef)")],
    ["tx15-d218bfe.uf2", uf2(img("BOOT10edgetx-tx15-v2.12.6 (d218bfef)"))]]);
  const en = V.zipEntries(z);
  ok(en.length === 5 && en[0].method === 0 && en[1].method === 8, "zipEntries");
  ok(V.pickFirmware(en, "x9e").name === "x9e-d218bfe.bin" && V.pickFirmware(en, "tx15").name === "tx15-d218bfe.uf2" && !V.pickFirmware(en, "tx12"), "pickFirmware");
  const bin = await V.unzip(z, V.pickFirmware(en, "tx16s")), id = V.fwIdentity(bin);
  ok(id && id.board === "tx16s" && id.version === "2.12.6" && id.kind === "bin", "bin identity: " + JSON.stringify(id));
  const u = V.fwIdentity(await V.unzip(z, V.pickFirmware(en, "tx15")));
  ok(u && u.board === "tx15" && u.kind === "uf2", "uf2 identity across blocks: " + JSON.stringify(u));
  ok((await V.unzip(z, en[0])).length === 2, "stored entry");
  const bad = z.slice(); bad[en[1].local + 30 + 17 + 5] ^= 0xFF;
  let threw = false; try { await V.unzip(bad, en[1]); } catch (e) { threw = true; }
  ok(threw, "a damaged entry is refused");
  threw = false; try { V.zipEntries(new Uint8Array(100)); } catch (e) { threw = true; }
  ok(threw, "not a zip");
  // the widget's files on the card
  const cv = V.cardVersions({ "module.txt": "tlm=1:4\nver=4\nv=1\n", "1A2B3C4D5E6F.txt": "name=Air75\nfA=1.46\nlastSeen=900\n",
    "AABBCCDD0011.txt": "name=Five\nfA=1.47\nlastSeen=100\n", "settings.txt": "fA=9\n", "last.txt": "fA=1.46\n" });
  ok(cv.elrsMajor === 4 && cv.crafts.length === 2 && cv.crafts[0].name === "Air75" && cv.crafts[0].api === 1.46, "cardVersions: " + JSON.stringify(cv));
  ok(V.cardVersions({}).elrsMajor === null, "nothing saved yet");
  // a real release zip, when given
  if (process.env.EDGETX_ZIP && fs.existsSync(process.env.EDGETX_ZIP)) {
    const r = new Uint8Array(fs.readFileSync(process.env.EDGETX_ZIP)), re = V.zipEntries(r);
    for (const b of ["tx15", "tx16smk3", "gx15", "tx16s", "t15", "pl18"]) {
      const e = V.pickFirmware(re, b), i = e && V.fwIdentity(await V.unzip(r, e));
      ok(i && i.board === b && V.route(b) === i.kind.replace("bin", "sd"), "real zip " + b + ": " + JSON.stringify(i));
    }
    console.log("real zip checked");
  }
  console.log(fails ? fails + " failed" : "all passed");
  process.exit(fails ? 1 : 0);
})();
