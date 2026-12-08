// BB's Wish List worker: looks up a WoW Forever character on the Blizzard API and
// returns only what an import code needs (class, level, spec, equipped items).
//
// Secrets (set with `wrangler secret put`, never in the repo):
//   BLIZZARD_CLIENT_ID, BLIZZARD_CLIENT_SECRET
// Vars (wrangler.toml):
//   ALLOWED_ORIGINS  comma-separated list of origins allowed by CORS
//
// GET /character?name=First%20Surname&region=us

const REGIONS = { us: "https://us.api.blizzard.com", eu: "https://eu.api.blizzard.com" };
const LOOKUP_TTL = 600; // seconds a character lookup is cached
const RATE_LIMIT = 20; // lookups per IP per minute (fallback limiter; the binding has its own setting)
const CACHE_ORIGIN = "https://bbwl-cache.invalid";

// Talent trees in the game's tab order, by class ID.
export const SPECS = {
  1: ["Arms", "Fury", "Protection"],
  2: ["Holy", "Protection", "Retribution"],
  3: ["Beast Mastery", "Marksmanship", "Survival"],
  4: ["Assassination", "Combat", "Subtlety"],
  5: ["Discipline", "Holy", "Shadow"],
  7: ["Elemental", "Enhancement", "Restoration"],
  8: ["Arcane", "Fire", "Frost"],
  9: ["Affliction", "Demonology", "Destruction"],
  11: ["Balance", "Feral Combat", "Restoration"],
};

const SLOTS = {
  HEAD: 1, NECK: 2, SHOULDER: 3, CHEST: 5, WAIST: 6, LEGS: 7, FEET: 8, WRIST: 9, HANDS: 10,
  FINGER_1: 11, FINGER_2: 12, TRINKET_1: 13, TRINKET_2: 14, BACK: 15, MAIN_HAND: 16, OFF_HAND: 17, RANGED: 18,
};

const MESSAGES = {
  bad_request: "Enter the character's first name and surname.",
  bad_region: "Region must be US or EU.",
  forbidden_origin: "This service only answers the BB's Wish List website.",
  not_found:
    "Character not found. Check the spelling of both names and the region. The armory only lists characters from level 10, and only after they have logged out once.",
  under_level: "This character is under level 10. The armory only lists characters from level 10.",
  armory_stale: "The armory has no gear for this character yet. Ask them to log out to refresh the armory, then try again.",
  rate_limited: "Too many lookups. Wait a minute and try again.",
  not_configured: "The lookup service isn't set up yet.",
  upstream: "The Blizzard armory didn't answer. Try again in a moment.",
};

class LookupError extends Error {
  constructor(code, status) {
    super(MESSAGES[code] || code);
    this.code = code;
    this.status = status;
  }
}

// --- Input -------------------------------------------------------------------

// "Tessa Holt" -> { first: "Tessa", last: "Holt", slug: "tessa-holt" }
export function parseName(input) {
  const parts = String(input || "").trim().split(/\s+/);
  if (parts.length !== 2) return null;
  if (!parts.every((p) => /^[\p{L}']{2,24}$/u.test(p))) return null;
  return { first: parts[0], last: parts[1], slug: parts.map((p) => encodeURIComponent(p.toLowerCase())).join("-") };
}

// --- Blizzard responses -> compact result --------------------------------------

function num(v) {
  const n = Number(v);
  return Number.isFinite(n) ? Math.trunc(n) : 0;
}

function text(v) {
  if (typeof v === "string") return v;
  if (v && typeof v === "object") return v.en_US || v.name || "";
  return "";
}

// Points per tree, in tab order. The response shape isn't documented for Forever, so this
// accepts the Classic shape (specialization_groups[].specializations[] with spent_points)
// and a flat specializations[] list.
export function talentPoints(classId, specs) {
  const names = SPECS[classId];
  const points = [0, 0, 0];
  if (!names || !specs) return points;
  const groups = Array.isArray(specs.specialization_groups) ? specs.specialization_groups : [];
  const active = groups.find((g) => g && g.is_active) || groups[0];
  const trees = (active && active.specializations) || specs.specializations || [];
  for (const tree of trees) {
    if (!tree) continue;
    const name = text(tree.specialization_name || (tree.specialization && tree.specialization.name) || tree.name).toLowerCase();
    let spent = num(tree.spent_points);
    if (!spent && Array.isArray(tree.talents)) {
      spent = tree.talents.reduce((sum, t) => sum + num(t && (t.talent_rank || t.rank)), 0);
    }
    const idx = names.findIndex((n) => n.toLowerCase() === name || n.toLowerCase().split(" ")[0] === name.split(" ")[0]);
    if (idx >= 0) points[idx] = Math.max(points[idx], spent);
  }
  return points;
}

function enchantId(item) {
  const list = Array.isArray(item.enchantments) ? item.enchantments : [];
  const perm = list.find((e) => e && e.enchantment_slot && (e.enchantment_slot.type === "PERMANENT" || e.enchantment_slot.id === 0));
  return perm ? num(perm.enchantment_id) : 0;
}

function suffixId(item) {
  const s = item.suffix || item.random_suffix || item.random_property || item.random_properties;
  if (s && typeof s === "object") return num(s.id);
  return num(s || item.suffix_id || item.random_suffix_id || item.random_properties_id);
}

export function normalize(region, profile, equipment, specs, now) {
  const classId = num(profile.character_class && profile.character_class.id);
  const level = num(profile.level);
  if (level > 0 && level < 10) throw new LookupError("under_level", 404);
  if (!SPECS[classId] || !level) throw new LookupError("upstream", 502);

  const items = [];
  for (const it of (equipment && equipment.equipped_items) || []) {
    const slot = SLOTS[it && it.slot && it.slot.type];
    const id = num(it && it.item && it.item.id);
    if (!slot || !id) continue;
    items.push({
      slot,
      id,
      suffix: suffixId(it),
      enchant: enchantId(it),
      name: text(it.name),
      quality: text(it.quality && it.quality.type).toLowerCase(),
    });
  }
  if (!items.length) throw new LookupError("armory_stale", 404);
  items.sort((a, b) => a.slot - b.slot);

  const points = talentPoints(classId, specs);
  const most = Math.max(...points);
  const spec = most > 0 ? points.indexOf(most) + 1 : 0;
  const surname = text(profile.surname);
  const lastLogin = num(profile.last_login_timestamp);

  return {
    name: surname ? `${text(profile.name)} ${surname}` : text(profile.name),
    region,
    class: classId,
    className: text(profile.character_class.name),
    race: text(profile.race && profile.race.name),
    faction: text(profile.faction && profile.faction.name),
    level,
    spec,
    specName: spec ? SPECS[classId][spec - 1] : "",
    talents: points,
    time: lastLogin ? Math.floor(lastLogin / 1000) : Math.floor(now / 1000),
    armoryTime: lastLogin ? Math.floor(lastLogin / 1000) : 0,
    items,
  };
}

// --- Blizzard API ----------------------------------------------------------------

let memoryToken = null; // { token, expires } (ms)

async function getToken(env, ctx) {
  const now = Date.now();
  if (memoryToken && memoryToken.expires > now) return memoryToken.token;

  const cacheKey = new Request(`${CACHE_ORIGIN}/token`);
  const cached = await caches.default.match(cacheKey);
  if (cached) {
    const saved = await cached.json();
    if (saved.expires > now) {
      memoryToken = saved;
      return saved.token;
    }
  }

  const res = await fetch("https://oauth.battle.net/token", {
    method: "POST",
    headers: {
      Authorization: "Basic " + btoa(`${env.BLIZZARD_CLIENT_ID}:${env.BLIZZARD_CLIENT_SECRET}`),
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "grant_type=client_credentials",
  });
  if (!res.ok) throw new LookupError(res.status === 401 ? "not_configured" : "upstream", 502);
  const data = await res.json();
  const ttl = Math.max(60, num(data.expires_in) - 300);
  memoryToken = { token: data.access_token, expires: now + ttl * 1000 };
  ctx.waitUntil(
    caches.default.put(
      cacheKey,
      new Response(JSON.stringify(memoryToken), { headers: { "Cache-Control": `max-age=${ttl}`, "Content-Type": "application/json" } }),
    ),
  );
  return memoryToken.token;
}

async function blizzard(region, path, token) {
  const url = `${REGIONS[region]}${path}?namespace=profile-forever-${region}&locale=en_US`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  if (res.status === 404) return null;
  if (res.status === 401) {
    memoryToken = null;
    throw new LookupError("upstream", 502);
  }
  if (!res.ok) throw new LookupError("upstream", 502);
  return res.json();
}

async function lookup(region, who, env, ctx) {
  const token = await getToken(env, ctx);
  const base = `/profile/wow/character/${who.slug}`;
  const [profile, equipment, specs] = await Promise.all([
    blizzard(region, base, token),
    blizzard(region, `${base}/equipment`, token),
    blizzard(region, `${base}/specializations`, token).catch(() => null),
  ]);
  if (!profile) throw new LookupError("not_found", 404);
  return normalize(region, profile, equipment, specs, Date.now());
}

// --- Rate limiting -----------------------------------------------------------------

const hits = new Map(); // ip -> { count, reset }

async function allowed(request, env) {
  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  if (env.LOOKUP_LIMITER && env.LOOKUP_LIMITER.limit) {
    const { success } = await env.LOOKUP_LIMITER.limit({ key: ip });
    return success;
  }
  const now = Date.now();
  if (hits.size > 5000) hits.clear();
  const entry = hits.get(ip);
  if (!entry || entry.reset < now) {
    hits.set(ip, { count: 1, reset: now + 60000 });
    return true;
  }
  entry.count += 1;
  return entry.count <= RATE_LIMIT;
}

// --- HTTP ----------------------------------------------------------------------------

function corsHeaders(request, env) {
  const origin = request.headers.get("Origin");
  const list = String(env.ALLOWED_ORIGINS || "").split(",").map((s) => s.trim()).filter(Boolean);
  const headers = { Vary: "Origin" };
  if (origin && list.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
    headers["Access-Control-Allow-Methods"] = "GET, OPTIONS";
    headers["Access-Control-Max-Age"] = "86400";
  }
  return { headers, foreign: Boolean(origin) && !list.includes(origin) };
}

function json(body, status, headers, maxAge) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": maxAge ? `public, max-age=${maxAge}` : "no-store",
      "X-Content-Type-Options": "nosniff",
      ...headers,
    },
  });
}

function fail(code, status, headers) {
  return json({ error: code, message: MESSAGES[code] || code }, status, headers);
}

export default {
  async fetch(request, env, ctx) {
    const cors = corsHeaders(request, env);
    const url = new URL(request.url);

    if (request.method === "OPTIONS") return new Response(null, { status: cors.foreign ? 403 : 204, headers: cors.headers });
    if (request.method !== "GET") return fail("bad_request", 405, cors.headers);
    if (cors.foreign) return fail("forbidden_origin", 403, cors.headers);
    if (url.pathname === "/") return json({ service: "BB's Wish List lookup", usage: "/character?name=First%20Surname&region=us" }, 200, cors.headers);
    if (url.pathname !== "/character") return fail("bad_request", 404, cors.headers);

    const region = String(url.searchParams.get("region") || "").toLowerCase();
    if (!REGIONS[region]) return fail("bad_region", 400, cors.headers);
    const who = parseName(url.searchParams.get("name"));
    if (!who) return fail("bad_request", 400, cors.headers);
    if (!env.BLIZZARD_CLIENT_ID || !env.BLIZZARD_CLIENT_SECRET) return fail("not_configured", 500, cors.headers);

    // 10-minute cache per character (hits don't count against the rate limit).
    const cacheKey = new Request(`${CACHE_ORIGIN}/character/${region}/${who.slug}`);
    const cached = await caches.default.match(cacheKey);
    if (cached) return json(await cached.json(), 200, { ...cors.headers, "X-Cache": "hit" }, 60);

    if (!(await allowed(request, env))) return fail("rate_limited", 429, { ...cors.headers, "Retry-After": "60" });

    try {
      const result = await lookup(region, who, env, ctx);
      ctx.waitUntil(
        caches.default.put(
          cacheKey,
          new Response(JSON.stringify(result), { headers: { "Cache-Control": `max-age=${LOOKUP_TTL}`, "Content-Type": "application/json" } }),
        ),
      );
      return json(result, 200, { ...cors.headers, "X-Cache": "miss" }, 60);
    } catch (err) {
      if (err instanceof LookupError) return fail(err.code, err.status, cors.headers);
      return fail("upstream", 502, cors.headers);
    }
  },
};
