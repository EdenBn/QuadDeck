// QuadDeck · © 2026 Eden Banim · MIT
// A bind phrase turned into the 6-byte ELRS UID, in the browser: the first 6 bytes of
// MD5('-DMY_BINDING_PHRASE="' + phrase + '"') (ExpressLRS 4.1 lib/CONFIG/config.cpp, SetBindPhrase).
// The radio sends the UID to the module (MSP_ELRS_RXTX_CONFIG 0x2D, subcommand UID 0x00). The phrase
// itself is never kept: only the UID goes to the card.
(function (root) {
  "use strict";

  // MD5 (RFC 1321) of a byte array; 16 bytes out
  var K = [], R = [7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21];
  for (var i = 0; i < 64; i++) K[i] = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) | 0;
  function md5(bytes) {
    var n = bytes.length, len = ((n + 8) >> 6) + 1 << 4, w = new Int32Array(len);
    for (var j = 0; j < n; j++) w[j >> 2] |= bytes[j] << (j % 4 * 8);
    w[n >> 2] |= 0x80 << (n % 4 * 8);
    w[len - 2] = n * 8; w[len - 1] = Math.floor(n / 536870912);
    var h = [0x67452301, 0xefcdab89 | 0, 0x98badcfe | 0, 0x10325476];
    for (var b = 0; b < len; b += 16) {
      var a = h[0], bb = h[1], c = h[2], d = h[3];
      for (var k = 0; k < 64; k++) {
        var f, g, q = k >> 4;
        if (q === 0) { f = (bb & c) | (~bb & d); g = k; }
        else if (q === 1) { f = (d & bb) | (~d & c); g = (5 * k + 1) % 16; }
        else if (q === 2) { f = bb ^ c ^ d; g = (3 * k + 5) % 16; }
        else { f = c ^ (bb | ~d); g = 7 * k % 16; }
        var s = R[q * 4 + k % 4], x = (a + f + K[k] + w[b + g]) | 0;
        a = d; d = c; c = bb; bb = (bb + ((x << s) | (x >>> (32 - s)))) | 0;
      }
      h[0] = (h[0] + a) | 0; h[1] = (h[1] + bb) | 0; h[2] = (h[2] + c) | 0; h[3] = (h[3] + d) | 0;
    }
    var out = new Uint8Array(16);
    for (var m = 0; m < 16; m++) out[m] = h[m >> 2] >>> (m % 4 * 8) & 255;
    return out;
  }
  function hex(b) { return Array.prototype.map.call(b, function (x) { return (x < 16 ? "0" : "") + x.toString(16); }).join(""); }

  // the UID for a phrase, as 12 hex digits; null for an empty phrase (ELRS reads that as "unbound")
  function uidOf(phrase) {
    if (!phrase) return null;
    return hex(md5(new TextEncoder().encode('-DMY_BINDING_PHRASE="' + phrase + '"')).subarray(0, 6));
  }

  // /WIDGETS/QuadDeck/bind.txt: the UID only, never the phrase
  function bindFile(uid) {
    if (!/^[0-9a-f]{12}$/.test(uid || "")) return null;
    return "v=1\nuid=" + uid + "\n";
  }

  var api = { md5: md5, hex: hex, uidOf: uidOf, bindFile: bindFile };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QDB = api;
})(this);
