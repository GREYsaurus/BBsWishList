# BB's Wish List

A gear upgrade finder for **WoW Forever** (interface 16001), part of Grey's Addons. Type a character's name, yours or someone else's, and see which upgrades you can buy for them on the auction house.

> **Status: in development.** The pieces below are being built in stages; this file is updated as each one lands.

- **Shop for anyone.** Pick a saved character (or type a name) and every result is scored for *their* class, spec, level and current gear.
- **Cheap Upgrades.** A "Wish List" tab on the auction house: best upgrade per slot, best value (gold per 1% gain), budget and price filters. You buy with your own click; nothing is bought automatically.
- **Pawn first.** Uses your Pawn scales (built-in and custom) to value items, with built-in stat weights as a fallback.
- **Four ways to get someone's gear:** an import code from the companion website, inspecting them in game, addon sync (if they also run BB's Wish List), or a pasted `/simc` string.
- **Tooltips.** One short line with the % gain for the character you're shopping for.

## Installation

1. Copy the `BBsWishList` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
   The result should be `...\AddOns\BBsWishList\BBsWishList.toc`.
2. Restart the game, or `/reload`. Enable **BB's Wish List** in the AddOns list.

[Pawn](https://www.curseforge.com/wow/addons/pawn) is optional but recommended. Auctionator is optional (used as a price fallback).

## Usage

- `/bbwl` opens the window. Type a character's name, or pick a saved one.
- `/bbwl <name>` opens it on that character.
- `/bbwl import` opens the paste box. It takes an import code or `/simc` text.
- `/bbwl export` makes an import code from your own character, to send to someone else.
- At the auction house, open the **Wish List** tab, choose a character, and press **Scan**.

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
