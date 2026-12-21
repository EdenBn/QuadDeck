// Bind phrase to ELRS UID (tools/installer/elrs-bind.js): node tests/test_bind.js
const B = require("../tools/installer/elrs-bind.js"), crypto = require("crypto");
let fails = 0;
const ok = (c, m) => { if (!c) { fails++; console.log("FAIL " + m); } };
const md5 = (s) => B.hex(B.md5(new TextEncoder().encode(s)));

// RFC 1321 test suite
const rfc = [["", "d41d8cd98f00b204e9800998ecf8427e"], ["a", "0cc175b9c0f1b6a831c399e269772661"], ["abc", "900150983cd24fb0d6963f7d28e17f72"],
  ["message digest", "f96b697d7cb7938d525a2f31aaf161d0"], ["abcdefghijklmnopqrstuvwxyz", "c3fcd3d76192e4007dfb496cca67e13b"],
  ["ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", "d174ab98d277d9f5a5611c2c9f419d9f"],
  ["12345678901234567890123456789012345678901234567890123456789012345678901234567890", "57edf4a22be3c955ac49da2e2107b67a"]];
rfc.forEach(([s, h]) => ok(md5(s) === h, "md5(" + JSON.stringify(s) + ") = " + md5(s)));
// every length around the 64-byte block edges, and non-ASCII, against node's own MD5
for (let n = 0; n < 200; n++) {
  const s = "x".repeat(n) + (n % 3 ? "é漢" : "");
  ok(md5(s) === crypto.createHash("md5").update(s, "utf8").digest("hex"), "md5 length " + n);
}

// the UID: first 6 bytes of MD5('-DMY_BINDING_PHRASE="phrase"')
const want = crypto.createHash("md5").update('-DMY_BINDING_PHRASE="my quad"').digest("hex").slice(0, 12);
ok(B.uidOf("my quad") === want, "uid: " + B.uidOf("my quad") + " vs " + want);
ok(B.uidOf("") === null && B.uidOf(undefined) === null, "empty phrase: no UID");
ok(B.uidOf("a") !== B.uidOf("a "), "spaces count");

// the card file: the UID only
const f = B.bindFile(want);
ok(f === "v=1\nuid=" + want + "\n", "bind.txt: " + JSON.stringify(f));
ok(!/my quad/.test(f), "the phrase is not in the file");
ok(B.bindFile("my quad") === null && B.bindFile("ABCDEF012345") === null && B.bindFile("0011") === null, "only a 12-digit lower-case UID");

console.log(fails ? fails + " failed" : "bind: all passed");
process.exit(fails ? 1 : 0);
