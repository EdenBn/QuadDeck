// QuadDeck · © 2026 Eden Banim · MIT
// Pure logic for the setup page's "Versions and updates": release lists, what QuadDeck is tested with,
// and the EdgeTX firmware zip read in the browser (no library). Runs in the page and in the Node tests.
(function (root) {
  "use strict";

  // "v2.12.6", "4.2.0-RC1", "3.0.0-rc1" -> version; "nightly" and other names -> null
  function ver(tag) {
    var m = /^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.]+))?$/.exec(String(tag || "").trim());
    if (!m) return null;
    return { major: +m[1], minor: +m[2], patch: +m[3], pre: m[4] || "", mm: m[1] + "." + m[2],
      text: m[1] + "." + m[2] + "." + m[3] + (m[4] ? "-" + m[4] : "") };
  }
  // a pre-release sorts below its release (2.12.0-rc4 < 2.12.0)
  function cmp(a, b) {
    return a.major - b.major || a.minor - b.minor || a.patch - b.patch ||
      (a.pre === b.pre ? 0 : !a.pre ? 1 : !b.pre ? -1 : a.pre < b.pre ? -1 : 1);
  }
  function mmCmp(a, mm) { var p = String(mm).split("."); return a.major - +p[0] || a.minor - +(p[1] || 0); }

  // GitHub's release list -> numbered releases, newest first. asset = the EdgeTX firmware zip, when there is one
  function releases(list) {
    return (list || []).map(function (r) {
      var v = !r.draft && ver(r.tag_name);
      if (!v) return null;
      var a = (r.assets || []).filter(function (x) { return /^edgetx-firmware-.*\.zip$/.test(x.name); })[0];
      return { v: v, tag: r.tag_name, pre: !!r.prerelease || !!v.pre, url: r.html_url, date: (r.published_at || "").slice(0, 10),
        asset: a ? { name: a.name, url: a.browser_download_url, size: a.size } : null };
    }).filter(Boolean).sort(function (a, b) { return cmp(b.v, a.v); });
  }

  // tools/tested.txt ("edgetx 2.12" per line) -> { edgetx: "2.12", ... }
  function parseTested(text) {
    var t = {};
    String(text || "").split("\n").forEach(function (l) { var m = /^(\w+)\s+([\d.]+)\s*$/.exec(l.trim()); if (m) t[m[1]] = m[2]; });
    return t;
  }

  // yours, against the releases and the tested major.minor:
  // stable = newest stable; pre = a newer pre-release; rec = newest stable that is tested (or older);
  // newer = newest stable past what is tested; state of yours: current / update / ahead (newer than tested) / unknown
  function advise(rels, tested, yours) {
    var stable = rels.filter(function (r) { return !r.pre; });
    var pre = rels.filter(function (r) { return r.pre && (!stable[0] || cmp(r.v, stable[0].v) > 0); })[0] || null;
    var rec = tested ? stable.filter(function (r) { return mmCmp(r.v, tested) <= 0; })[0] || null : stable[0] || null;
    var newer = tested ? stable.filter(function (r) { return mmCmp(r.v, tested) > 0; })[0] || null : null;
    var y = yours && (yours.major !== undefined ? yours : ver(yours));
    var state = !y ? "unknown" : tested && mmCmp(y, tested) > 0 ? "ahead" : rec && cmp(y, rec.v) < 0 ? "update" : "current";
    return { stable: stable[0] || null, pre: pre, rec: rec, newer: newer, state: state };
  }
  // the mark next to a version: tested (same major.minor), newer than tested, or older (works, not the newest tested)
  function mark(v, tested) {
    if (!v || !tested) return "";
    var c = mmCmp(v, tested);
    return c === 0 ? "tested" : c > 0 ? "newer than tested" : "older";
  }

  // STM32H7 radios: their builds in the EdgeTX release zip are .uf2 (edgetx-firmware-v2.12.6.zip). EdgeTX's manual
  // ("Updating your STM32H7 radio"): copied to the radio's EDGETX_UF2 drive in bootloader mode, or written by Companion;
  // not from the SD card's FIRMWARE folder. Every other colour radio: .bin, from FIRMWARE with the bootloader.
  var H7 = ["tx15", "tx16smk3", "gx10", "gx15", "pa01", "st16", "t15pro", "t15h7", "t18h7", "t22", "c14", "v12", "v15", "h17"];
  function route(board, fileName) {
    if (fileName) return /\.uf2$/i.test(fileName) ? "uf2" : "sd";
    return H7.indexOf(board) >= 0 ? "uf2" : "sd";
  }
  // how to enter the bootloader, from EdgeTX's "Access DFU and bootloader mode" page (radio off first)
  var TRIMS = "pull both horizontal trims together, then press power";
  var BOOT = { tx15: TRIMS, tx16smk3: TRIMS, gx10: TRIMS, gx15: TRIMS, tx16s: TRIMS, t15: TRIMS, t15pro: TRIMS, t15h7: TRIMS,
    t16: TRIMS, t18: TRIMS, t18h7: TRIMS, f16: TRIMS, v12: TRIMS, v14: TRIMS, v15: TRIMS, v16: TRIMS,
    pl18: "pull trims TR7 and TR8 together, then press both power buttons", pl18ev: "pull trims TR7 and TR8 together, then press both power buttons",
    pl18u: "pull trims TR7 and TR8 together, then press both power buttons", pa01: "pull trims T1 and T4 inward, then press power",
    st16: "pull trims TR3 and TR4 together, then press power", nv14: "pull both trims inward, then press both power buttons",
    el18: "pull both trims inward, then press both power buttons", nb4p: "hold both SW1 switches while you power it on",
    h17: "hold T1 right and T4 left, then press power", c14: "pull both horizontal trims together, then a short press and a long press of power" };

  // the zip's central directory: name, method (0 stored, 8 deflate), sizes, CRC, where the local header is
  function zipEntries(u8) {
    var dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength), e = -1;
    for (var i = u8.length - 22; i >= Math.max(0, u8.length - 65557); i--) if (dv.getUint32(i, true) === 0x06054b50) { e = i; break; }
    if (e < 0) throw new Error("This is not a zip file.");
    var n = dv.getUint16(e + 10, true), p = dv.getUint32(e + 16, true), out = [];
    for (var k = 0; k < n; k++) {
      if (dv.getUint32(p, true) !== 0x02014b50) throw new Error("The zip is damaged.");
      var nl = dv.getUint16(p + 28, true), xl = dv.getUint16(p + 30, true), cl = dv.getUint16(p + 32, true);
      out.push({ name: new TextDecoder().decode(u8.subarray(p + 46, p + 46 + nl)), method: dv.getUint16(p + 10, true),
        crc: dv.getUint32(p + 16, true), csize: dv.getUint32(p + 20, true), size: dv.getUint32(p + 24, true), local: dv.getUint32(p + 42, true) });
      p += 46 + nl + xl + cl;
    }
    return out;
  }
  var CRC = [];
  for (var c, n0 = 0; n0 < 256; n0++) { c = n0; for (var j = 0; j < 8; j++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; CRC[n0] = c >>> 0; }
  function crc32(u8) { var c = 0xFFFFFFFF; for (var i = 0; i < u8.length; i++) c = CRC[(c ^ u8[i]) & 255] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; }
  // one entry's bytes, inflated with the browser's own DecompressionStream, checked against the zip's CRC
  async function unzip(u8, en) {
    var dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength), p = en.local;
    if (dv.getUint32(p, true) !== 0x04034b50) throw new Error("The zip is damaged.");
    var data = u8.subarray(p + 30 + dv.getUint16(p + 26, true) + dv.getUint16(p + 28, true)).subarray(0, en.csize), out;
    if (en.method === 0) out = data.slice();
    else if (en.method === 8) out = new Uint8Array(await new Response(new Blob([data]).stream().pipeThrough(new DecompressionStream("deflate-raw"))).arrayBuffer());
    else throw new Error("This zip uses a packing this page can't open.");
    if (out.length !== en.size || crc32(out) !== en.crc) throw new Error(en.name + " did not unpack cleanly. Download the zip again.");
    return out;
  }
  // the radio's file in the release zip: "<board>-<commit>.bin" or ".uf2" (x9e and x9e-hall are different files)
  function pickFirmware(entries, board) {
    var re = new RegExp("^" + String(board).replace(/[^a-z0-9]/g, "") + "-[0-9a-f]{6,}\\.(bin|uf2)$");
    return entries.filter(function (e) { return re.test(e.name); })[0] || null;
  }
  // which radio and version a firmware file is built for: EdgeTX writes "edgetx-<board>-v<version>" near its start.
  // A .uf2 carries the image in 256-byte pieces of 512-byte blocks: put them back together first.
  function fwIdentity(u8) {
    var img = u8, uf2 = u8.length >= 512 && u8[0] === 0x55 && u8[1] === 0x46 && u8[2] === 0x32 && u8[3] === 0x0A;
    if (uf2) {
      var dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength), parts = [];
      for (var i = 0; i + 512 <= u8.length && i < 1024 * 1024; i += 512) {
        if (dv.getUint32(i, true) !== 0x0A324655 || dv.getUint32(i + 4, true) !== 0x9E5D5157) return null;
        parts.push(u8.subarray(i + 32, i + 32 + Math.min(476, dv.getUint32(i + 16, true))));
      }
      img = new Uint8Array(parts.reduce(function (s, x) { return s + x.length; }, 0));
      parts.reduce(function (o, x) { img.set(x, o); return o + x.length; }, 0);
    }
    var s = new TextDecoder("latin1").decode(img.subarray(0, 512 * 1024));
    var m = /edgetx-([a-z0-9]+)-v?(\d+\.\d+\.\d+)/.exec(s);
    return m ? { board: m[1], version: m[2], kind: uf2 ? "uf2" : "bin" } : null;
  }

  // what the widget keeps on the card (WIDGETS/QuadDeck/crafts, key=value lines): module.txt has the ELRS module's
  // major version (ver=4), each craft file its name and Betaflight's MSP API version (fA=1.46)
  function kv(text) {
    var t = {};
    String(text || "").replace(/\r/g, "").split("\n").forEach(function (l) { var m = /^([\w]+)=(.*)$/.exec(l); if (m) t[m[1]] = m[2]; });
    return t;
  }
  function cardVersions(files) {
    var mod = kv(files["module.txt"]), crafts = [];
    Object.keys(files).forEach(function (n) {
      if (!/^[0-9A-F]{8,}\.txt$/.test(n)) return;
      var c = kv(files[n]), api = parseFloat(c.fA);
      if (api) crafts.push({ name: c.name || "CRAFT", api: api, seen: +c.lastSeen || 0 });
    });
    crafts.sort(function (a, b) { return b.seen - a.seen; });
    return { elrsMajor: /^\d+$/.test(mod.ver || "") ? +mod.ver : null, crafts: crafts };
  }

  // QuadDeck itself: this page's version, the card's and the newest release -> one line, or null when all agree.
  // A saved copy of this page goes stale, so a newer release comes first.
  function qdUpdate(page, card, latest) {
    var p = ver(page), c = ver(card), l = ver(latest);
    if (p && l && cmp(l, p) > 0) return { kind: "new", text: "QuadDeck " + l.text + " is out. This installer has " + p.text + ": open the installer on the QuadDeck page for the newest." };
    if (p && c && cmp(c, p) < 0) return { kind: "card", text: "Your radio has QuadDeck " + c.text + ". Setup updates it to " + p.text + "." };
    if (p && c && cmp(c, p) > 0) return { kind: "ahead", text: "Your radio has QuadDeck " + c.text + ", newer than this installer's " + p.text + ". Setup would put the older one back." };
    return null;
  }

  var api = { ver: ver, cmp: cmp, releases: releases, parseTested: parseTested, advise: advise, mark: mark, H7: H7, route: route,
    BOOT: BOOT, zipEntries: zipEntries, crc32: crc32, unzip: unzip, pickFirmware: pickFirmware, fwIdentity: fwIdentity, cardVersions: cardVersions, qdUpdate: qdUpdate };
  if (typeof module === "object" && module.exports) module.exports = api; else root.QDV = api;
})(this);
