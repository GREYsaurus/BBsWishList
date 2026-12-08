// BB's Wish List import code (format BBWL1, see FORMAT.md).
// Plain script: sets window.BBWL in a browser, module.exports in Node.
(function (root) {
  "use strict";

  var PREFIX = "BBWL1:";
  var CLASS_IDS = [1, 2, 3, 4, 5, 7, 8, 9, 11];
  var SLOT_IDS = [1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18];

  function utf8Bytes(text) {
    return new TextEncoder().encode(text);
  }

  function checksum(text) {
    var bytes = utf8Bytes(text);
    var sum = 0;
    for (var i = 0; i < bytes.length; i++) sum = (sum + bytes[i]) % 65536;
    return ("000" + sum.toString(16)).slice(-4);
  }

  function toBase64Url(bytes) {
    var bin = "";
    for (var i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function fromBase64(text) {
    var b64 = text.replace(/-/g, "+").replace(/_/g, "/").replace(/=+$/, "");
    if (!/^[A-Za-z0-9+/]*$/.test(b64) || b64.length % 4 === 1) throw new Error("bad-base64");
    while (b64.length % 4) b64 += "=";
    var bin = atob(b64);
    var bytes = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  }

  function int(v) {
    var n = Number(v);
    return Number.isFinite(n) ? Math.trunc(n) : 0;
  }

  // snapshot: { name, region, class, level, spec, talents: [a,b,c] | "a/b/c" | "", time, source,
  //             slots: { [slotId]: { id, suffix, enchant } } }
  function encode(snapshot) {
    var name = String(snapshot.name || "").replace(/;/g, "").replace(/\s+/g, " ").trim();
    var talents = Array.isArray(snapshot.talents) ? snapshot.talents.map(int).join("/") : String(snapshot.talents || "");
    var slots = [];
    SLOT_IDS.forEach(function (slot) {
      var it = snapshot.slots && snapshot.slots[slot];
      if (!it || !int(it.id)) return;
      var parts = [slot, int(it.id), int(it.suffix), int(it.enchant)];
      while (parts.length > 2 && parts[parts.length - 1] === 0) parts.pop();
      slots.push(parts.join(":"));
    });
    var body = [
      name,
      String(snapshot.region || "").toLowerCase(),
      int(snapshot.class),
      int(snapshot.level),
      int(snapshot.spec),
      talents,
      int(snapshot.time),
      String(snapshot.source || "w").charAt(0),
      slots.join(","),
    ].join(";");
    return PREFIX + toBase64Url(utf8Bytes(body + ";" + checksum(body)));
  }

  // Returns the snapshot, or throws Error with one of:
  // bad-prefix, bad-base64, bad-fields, bad-checksum, bad-class, bad-level
  function decode(code) {
    var text = String(code || "").replace(/\s+/g, "");
    if (text.slice(0, PREFIX.length).toUpperCase() !== PREFIX) throw new Error("bad-prefix");
    var record;
    try {
      record = fromBase64(text.slice(PREFIX.length));
    } catch (e) {
      throw new Error("bad-base64");
    }
    var f = record.split(";");
    if (f.length < 10) throw new Error("bad-fields");
    var body = f.slice(0, 9).join(";");
    if (checksum(body) !== f[9].toLowerCase()) throw new Error("bad-checksum");
    var cls = int(f[2]);
    var level = int(f[3]);
    if (CLASS_IDS.indexOf(cls) < 0) throw new Error("bad-class");
    if (level < 1 || level > 60) throw new Error("bad-level");
    var slots = {};
    f[8].split(",").forEach(function (entry) {
      var p = entry.split(":");
      var slot = int(p[0]);
      var id = int(p[1]);
      if (SLOT_IDS.indexOf(slot) < 0 || id <= 0) return;
      slots[slot] = { id: id, suffix: int(p[2]), enchant: int(p[3]) };
    });
    var spec = int(f[4]);
    return {
      name: f[0],
      region: f[1],
      class: cls,
      level: level,
      spec: spec >= 1 && spec <= 3 ? spec : 0,
      talents: f[5],
      time: int(f[6]),
      source: f[7],
      slots: slots,
    };
  }

  var api = { PREFIX: PREFIX, CLASS_IDS: CLASS_IDS, SLOT_IDS: SLOT_IDS, encode: encode, decode: decode, checksum: checksum };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.BBWL = api;
})(typeof self !== "undefined" ? self : this);
