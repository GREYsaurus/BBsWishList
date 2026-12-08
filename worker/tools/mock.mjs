// Local preview without Blizzard credentials: serves ../docs and a fake /character endpoint
// built from fixture data through the Worker's real normalize().
//
//   node worker/tools/mock.mjs [port]
//
// Names: anything -> a level 42 Fury warrior; first name "Nobody" -> not found;
// "Tiny" -> under level 10; "Stale" -> no gear yet.

import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { dirname, extname, join, normalize as normPath } from "node:path";
import { fileURLToPath } from "node:url";
import { normalize, parseName } from "../src/index.js";

const docs = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "docs");
const port = Number(process.argv[2]) || 8787;
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css" };

const gear = [
  ["HEAD", 7719, "Raging Berserker's Helm", "RARE"], ["NECK", 12047, "Spectral Necklace", "UNCOMMON"],
  ["SHOULDER", 7718, "Herod's Shoulder", "RARE"], ["CHEST", 10775, "Carapace of Tuten'kash", "RARE"],
  ["WAIST", 13145, "Enormous Ogre Belt", "RARE"], ["LEGS", 9624, "Deepdive Legguards", "UNCOMMON"],
  ["FEET", 4087, "Trueshot Boots", "UNCOMMON"], ["WRIST", 6742, "Stonefist Girdle", "UNCOMMON"],
  ["HANDS", 7724, "Gauntlets of Divinity", "UNCOMMON"], ["FINGER_1", 6321, "Silverlaine's Family Seal", "UNCOMMON"],
  ["BACK", 9626, "Dwarven Charge Cape", "UNCOMMON"], ["MAIN_HAND", 7717, "Ravager", "RARE"], ["RANGED", 3021, "Ranger Bow", "UNCOMMON"],
].map(([slot, id, name, quality]) => ({ slot: { type: slot }, item: { id }, name, quality: { type: quality } }));
gear[11].enchantments = [{ enchantment_id: 1900, enchantment_slot: { id: 0, type: "PERMANENT" } }];

function fake(who) {
  const profile = {
    name: who.first, surname: who.last, level: who.first === "Tiny" ? 7 : 42,
    character_class: { id: 1, name: "Warrior" }, race: { name: "Undead" }, faction: { name: "Horde" },
    last_login_timestamp: Date.now() - 2 * 86400000,
  };
  const specs = { specialization_groups: [{ is_active: true, specializations: [
    { specialization_name: "Arms", spent_points: 5 }, { specialization_name: "Fury", spent_points: 28 }, { specialization_name: "Protection", spent_points: 0 },
  ] }] };
  return normalize("us", profile, { equipped_items: who.first === "Stale" ? [] : gear }, specs, Date.now());
}

createServer(async (req, res) => {
  const url = new URL(req.url, `http://localhost:${port}`);
  const send = (status, type, body) => { res.writeHead(status, { "Content-Type": type, "Cache-Control": "no-store" }); res.end(body); };
  if (url.pathname === "/character") {
    const who = parseName(url.searchParams.get("name"));
    if (!who) return send(400, "application/json", JSON.stringify({ error: "bad_request", message: "Enter the character's first name and surname." }));
    if (who.first === "Nobody") return send(404, "application/json", JSON.stringify({ error: "not_found", message: "Character not found. Check the spelling of both names and the region. The armory only lists characters from level 10, and only after they have logged out once." }));
    try {
      return send(200, "application/json", JSON.stringify(fake(who)));
    } catch (err) {
      return send(err.status || 500, "application/json", JSON.stringify({ error: err.code, message: err.message }));
    }
  }
  if (url.pathname === "/config.js") return send(200, "text/javascript", "window.BBWL_CONFIG = { workerUrl: location.origin };");
  const rel = normPath(url.pathname === "/" ? "/index.html" : url.pathname).replace(/^([/\\])+/, "");
  if (rel.includes("..")) return send(403, "text/plain", "no");
  try {
    send(200, TYPES[extname(rel)] || "application/octet-stream", await readFile(join(docs, rel)));
  } catch {
    send(404, "text/plain", "not found");
  }
}).listen(port, "127.0.0.1", () => console.log(`BB's Wish List preview: http://localhost:${port}`));
