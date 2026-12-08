# BB's Wish List worker

One Cloudflare Worker that looks up a WoW Forever character on the Blizzard API for the companion website and returns only the fields an import code needs. Built in the next stage.

The Blizzard client ID and secret are Worker secrets (`npx wrangler secret put ...`); they are never stored in this repository. For local testing, copy `.dev.vars.example` to `.dev.vars` (gitignored).
