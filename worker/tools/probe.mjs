// Probe the Blizzard API for a WoW Forever character and print the response shapes.
// Reads BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET from worker/.dev.vars (gitignored)
// or from the environment. Never prints the credentials or the token.
//
//   node worker/tools/probe.mjs "Tessa Holt" us
//   node worker/tools/probe.mjs "Tessa Holt" us --full     (dump full JSON to worker/.wrangler/probe/)

import { readFileSync, mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const workerDir = join(here, "..");

function loadVars() {
  const vars = { ...process.env };
  try {
    for (const line of readFileSync(join(workerDir, ".dev.vars"), "utf8").split(/\r?\n/)) {
      const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*"?([^"]*)"?\s*$/);
      if (m) vars[m[1]] = m[2];
    }
  } catch {
    // no .dev.vars: fall back to the environment
  }
  return vars;
}

const [nameArg = "Tessa Holt", region = "us", ...flags] = process.argv.slice(2);
const full = flags.includes("--full");
const vars = loadVars();
const id = vars.BLIZZARD_CLIENT_ID;
const secret = vars.BLIZZARD_CLIENT_SECRET;
if (!id || !secret) {
  console.error("Missing BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET. Copy worker/.dev.vars.example to worker/.dev.vars and fill it in.");
  process.exit(1);
}

const slug = nameArg.trim().toLowerCase().split(/\s+/).join("-");
const host = `https://${region}.api.blizzard.com`;
const ns = `profile-forever-${region}`;

const tokenRes = await fetch("https://oauth.battle.net/token", {
  method: "POST",
  headers: {
    Authorization: "Basic " + Buffer.from(`${id}:${secret}`).toString("base64"),
    "Content-Type": "application/x-www-form-urlencoded",
  },
  body: "grant_type=client_credentials",
});
if (!tokenRes.ok) {
  console.error(`Token request failed: HTTP ${tokenRes.status}`);
  process.exit(1);
}
const { access_token: token, expires_in } = await tokenRes.json();
console.log(`token ok (expires in ${expires_in}s)`);

// Print the shape of a JSON value: keys and types, arrays shown by their first element.
function shape(v, depth = 0, maxDepth = 5) {
  if (v === null) return "null";
  if (Array.isArray(v)) return v.length ? [`${v.length}x`, shape(v[0], depth + 1, maxDepth)] : [];
  if (typeof v === "object") {
    if (depth >= maxDepth) return "{…}";
    const out = {};
    for (const [k, val] of Object.entries(v)) {
      if (k === "_links" || k === "key") continue;
      out[k] = shape(val, depth + 1, maxDepth);
    }
    return out;
  }
  return typeof v === "string" ? `"${v.length > 40 ? v.slice(0, 40) + "…" : v}"` : v;
}

const paths = ["", "/equipment", "/specializations", "/status"];
for (const p of paths) {
  const url = `${host}/profile/wow/character/${slug}${p}?namespace=${ns}&locale=en_US`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  console.log(`\n=== ${res.status} /profile/wow/character/${slug}${p}  (namespace ${ns})`);
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    console.log(text.slice(0, 300));
    continue;
  }
  if (full) {
    const outDir = join(workerDir, ".wrangler", "probe");
    mkdirSync(outDir, { recursive: true });
    writeFileSync(join(outDir, `${slug}${p.replace(/\//g, "_") || "_profile"}.json`), JSON.stringify(json, null, 2));
  }
  console.log(JSON.stringify(shape(json), null, 1));
}
