// Run with: npm test   (from worker/)
import test from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { normalize, parseName, talentPoints } from "../src/index.js";

const BBWL = createRequire(import.meta.url)("../../docs/bbwl.js");

const profile = {
  name: "Tessa",
  surname: "Holt",
  level: 42,
  character_class: { id: 1, name: "Warrior" },
  race: { name: "Undead" },
  faction: { name: "Horde" },
  last_login_timestamp: 1765200000000,
};
const equipment = {
  equipped_items: [
    { item: { id: 12345 }, slot: { type: "MAIN_HAND" }, name: "Big Axe", quality: { type: "RARE" },
      enchantments: [{ enchantment_id: 1900, enchantment_slot: { id: 0, type: "PERMANENT" } }] },
    { item: { id: 7719 }, slot: { type: "HEAD" }, name: "Raging Berserker's Helm", quality: { type: "RARE" } },
    { item: { id: 9999 }, slot: { type: "FEET" }, name: "Boots of the Bear", suffix: { id: 845 } },
    { item: { id: 5555 }, slot: { type: "TABARD" }, name: "Tabard" },
  ],
};
const specs = {
  specialization_groups: [
    { is_active: true, specializations: [
      { specialization_name: "Arms", spent_points: 5 },
      { specialization_name: "Fury", spent_points: 31 },
      { specialization_name: "Protection", spent_points: 5 },
    ] },
  ],
};

test("parseName", () => {
  assert.deepEqual(parseName("  Tessa   Holt "), { first: "Tessa", last: "Holt", slug: "tessa-holt" });
  assert.equal(parseName("Tessa"), null);
  assert.equal(parseName("Tessa Holt Third"), null);
  assert.equal(parseName("Tessa H0lt"), null);
  assert.equal(parseName("a/b ../x"), null);
});

test("talentPoints picks the active group in tab order", () => {
  assert.deepEqual(talentPoints(1, specs), [5, 31, 5]);
  assert.deepEqual(talentPoints(1, null), [0, 0, 0]);
  assert.deepEqual(talentPoints(11, { specializations: [{ name: "Feral", talents: [{ talent_rank: 5 }, { talent_rank: 3 }] }] }), [0, 8, 0]);
});

test("normalize builds the compact result", () => {
  const r = normalize("us", profile, equipment, specs, 0);
  assert.equal(r.name, "Tessa Holt");
  assert.equal(r.class, 1);
  assert.equal(r.spec, 2);
  assert.equal(r.specName, "Fury");
  assert.equal(r.time, 1765200000);
  assert.deepEqual(r.items.map((i) => i.slot), [1, 8, 16]);
  assert.equal(r.items[2].enchant, 1900);
  assert.equal(r.items[1].suffix, 845);
});

test("normalize errors", () => {
  assert.throws(() => normalize("us", { ...profile, level: 7 }, equipment, specs, 0), (e) => e.code === "under_level");
  assert.throws(() => normalize("us", profile, { equipped_items: [] }, specs, 0), (e) => e.code === "armory_stale");
  assert.throws(() => normalize("us", profile, null, specs, 0), (e) => e.code === "armory_stale");
});

test("import code round trip", () => {
  const r = normalize("us", profile, equipment, specs, 0);
  const slots = {};
  for (const it of r.items) slots[it.slot] = it;
  const code = BBWL.encode({ ...r, source: "w", slots });
  assert.match(code, /^BBWL1:[A-Za-z0-9_-]+$/);
  const back = BBWL.decode(code);
  assert.equal(back.name, "Tessa Holt");
  assert.equal(back.talents, "5/31/5");
  assert.deepEqual(back.slots[16], { id: 12345, suffix: 0, enchant: 1900 });
  assert.deepEqual(back.slots[8], { id: 9999, suffix: 845, enchant: 0 });
  assert.equal(back.slots[19], undefined);
  // The example in FORMAT.md
  assert.equal(code, "BBWL1:VGVzc2EgSG9sdDt1czsxOzQyOzI7NS8zMS81OzE3NjUyMDAwMDA7dzsxOjc3MTksODo5OTk5Ojg0NSwxNjoxMjM0NTowOjE5MDA7MTFiMg");
});

test("import code rejects damage", () => {
  const code = BBWL.encode({ name: "Tessa Holt", region: "us", class: 1, level: 42, spec: 2, talents: [5, 31, 5], time: 1, source: "w", slots: { 1: { id: 7719 } } });
  assert.throws(() => BBWL.decode(code.slice(0, -6)), /bad-(checksum|fields|base64)/);
  assert.throws(() => BBWL.decode("XXXX:" + code.slice(6)), /bad-prefix/);
  // standard base64 with padding and line breaks is accepted
  const std = code.slice(6).replace(/-/g, "+").replace(/_/g, "/");
  assert.equal(BBWL.decode("BBWL1:" + std.slice(0, 10) + "\n" + std.slice(10) + "==".slice(0, (4 - (std.length % 4)) % 4)).level, 42);
  // negative suffix survives
  const neg = BBWL.decode(BBWL.encode({ name: "A B", region: "eu", class: 3, level: 20, spec: 0, talents: "", time: 5, source: "a", slots: { 8: { id: 10, suffix: -12 } } }));
  assert.equal(neg.slots[8].suffix, -12);
});
