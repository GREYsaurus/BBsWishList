# BB's Wish List worker

One Cloudflare Worker (free tier) that looks up a WoW Forever character on the Blizzard API for the companion website and returns only the fields an import code needs.

- `GET /character?name=First%20Surname&region=us` (regions: `us`, `eu`)
- Blizzard namespace `profile-forever-{region}`, character path `/profile/wow/character/{first}-{surname}` (lowercase, no realm), plus `/equipment` and `/specializations`
- OAuth client-credentials token, cached until shortly before it expires
- Each character lookup is cached for 10 minutes
- CORS only for the origins in `ALLOWED_ORIGINS` (`wrangler.toml`)
- 20 lookups per IP per minute

## Deploy

```
cd worker
npm install
npx wrangler login
npx wrangler secret put BLIZZARD_CLIENT_ID
npx wrangler secret put BLIZZARD_CLIENT_SECRET
npx wrangler deploy
```

`wrangler deploy` prints the Worker URL. Put it in `docs/config.js` (`workerUrl`).

The Blizzard client ID and secret are Worker secrets. They are never stored in this repository or in the website.

## Local

- `npm test`: unit tests for the response handling and the import code.
- `node tools/mock.mjs`: the website with a fake lookup, no credentials needed (http://localhost:8787).
- `node tools/probe.mjs "First Surname" us`: prints the shape of the real Blizzard responses. Needs `worker/.dev.vars` (copy `.dev.vars.example`; the file is gitignored).
