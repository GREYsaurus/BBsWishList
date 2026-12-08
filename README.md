# BB's Wish List

A gear upgrade finder for **WoW Forever** (interface 16001), part of Grey's Addons. Type a character's name, yours or someone else's, and see which upgrades you can buy for them on the auction house.

> **Status: in development.** The pieces below are being built in stages; this file is updated as each one lands.

- **Shop for anyone.** Pick a saved character (or type a name) and every result is scored for *their* class, spec, level and current gear.
- **Cheap Upgrades.** Best upgrade per slot and best value (gold per 1% gain), with budget and price filters, priced from your most recent Auctionator scan. It only tells you what to look for: it doesn't scan, bid or buy.
- **One window.** Everything is in the `/bbwl` window. The addon adds nothing to item tooltips and no tab to the auction house.
- **Pawn first.** Uses your Pawn scales (built-in and custom) to value items, with built-in stat weights as a fallback.
- **Four ways to get someone's gear:** an import code from the companion website, inspecting them in game, addon sync (if they also run BB's Wish List), or a pasted `/simc` string.

## Installation

1. Copy the `BBsWishList` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
   The result should be `...\AddOns\BBsWishList\BBsWishList.toc`.
2. Restart the game, or `/reload`. Enable **BB's Wish List** in the AddOns list.

[Pawn](https://www.curseforge.com/wow/addons/pawn) is optional but recommended (it values the items). [Auctionator](https://www.curseforge.com/wow/addons/auctionator) is needed for Cheap Upgrades: prices come from its scans, so run an Auctionator scan at the auction house first.

## Usage

- `/bbwl` or the minimap button opens the window. Type a character's name, or pick a saved one.
- Right-click the minimap button for the paste box, drag it to move it, `/bbwl minimap` hides or shows it.
- `/bbwl <name>` opens it on that character.
- `/bbwl import` opens the paste box. It takes an import code or `/simc` text.
- `/bbwl inspect` (or **Inspect target** in the window) saves the gear of the player you are targeting. They have to be close enough to inspect, and you can't be in combat.
- `/bbwl export` makes an import code from your own character, to send to someone else.
- For Cheap Upgrades, scan the auction house with Auctionator, then open `/bbwl`, pick a character and press **Find upgrades**.
  - **Scale** chooses the Pawn scale for that character (their class's starter scales and your own custom scales). It is remembered per character.
  - The button next to the scale switches the list: **Best per slot** (the biggest upgrade for each slot), **Best value per slot** (one item per slot, the cheapest per 1% gain) and **Best value** (every upgrade, cheapest per 1% gain first).
  - **Max price**, **Budget**, **Min gain** and **Levels ahead** filter the list. Max price and Budget take gold, silver and copper: `5g 20s`, `50s`, `75c`; a bare number is gold. With a budget, the list is the set that fits it, and the total is shown at the bottom.
  - Only items from your most recent Auctionator scan are listed, so the list is what was for sale then. Auctionator records the day an item was seen and not the scan itself, so with several scans on one day, an item that sold between them can still show. The status line says how old the scan is.
  - "VS. WORN" is the gain over the item it replaces; "CHARACTER" is the gain to all their gear together.
  - Shift-click a row to put the item's link in the chat box or the auction house search box.

## Website and import codes

Addons can't make web requests, so the game can't look up another player's gear by itself. The companion website does it instead:

1. Open **https://greysaurus.github.io/BBsWishList/**.
2. Enter the character's first name, surname and region (US / EU).
3. Press **Copy import code**.
4. In game, type `/bbwl`, press **Import**, paste the code and confirm.

The armory only shows characters from level 10, and only updates when they log out. If the gear looks old, ask them to log out and try again.

An import code is a short text starting with `BBWL1:`. It holds the character's class, level, spec and equipped items, nothing else. The format is documented in [FORMAT.md](FORMAT.md).

## Repository layout

| Path | What |
|------|------|
| `BBsWishList/` | The addon (this is the folder that goes into `Interface\AddOns`) |
| `docs/` | The companion website (GitHub Pages, plain HTML/JS) |
| `worker/` | The Cloudflare Worker that talks to the Blizzard API for the website |
| `tests/` | Offline tests for the addon |
| `FORMAT.md` | Import code format |

## Development

- `python tests/run.py` runs the addon's offline tests (needs `pip install lupa`).
- `npm test` in `worker/` runs the website and Worker tests.
- `tools/install.ps1` links the addon folder into the game's AddOns folder.

## License

[MIT](LICENSE)
