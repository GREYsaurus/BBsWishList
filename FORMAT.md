# BB's Wish List import code: format `BBWL1`

One shared format for the companion website, the addon's paste box and `/bbwl export`.
Any change that an old reader can't parse gets a new prefix (`BBWL2:` …).

```
BBWL1:<payload>
```

`<payload>` is **base64url** (RFC 4648 §5: `A–Z a–z 0–9 - _`, no `=` padding) of a UTF-8 text record.
Readers must also accept standard base64 (`+ /`, optional `=`) and ignore whitespace and line breaks inside the code.

## Record

Fields are separated by `;`. Unknown trailing fields are ignored (room for additions without a version bump).

```
name;region;class;level;spec;talents;time;source;slots;check
```

| # | Field | Type | Meaning |
|---|-------|------|---------|
| 1 | `name` | text | `First Surname`, as shown in game (one space). `;` never occurs in names. |
| 2 | `region` | `us` `eu` `kr` `tw` | |
| 3 | `class` | int | Class ID: 1 Warrior, 2 Paladin, 3 Hunter, 4 Rogue, 5 Priest, 7 Shaman, 8 Mage, 9 Warlock, 11 Druid |
| 4 | `level` | int | 1–60 |
| 5 | `spec` | int | Talent tree with the most points, 1–3 in the game's tab order (Warrior: 1 Arms, 2 Fury, 3 Protection). `0` = unknown / no points. |
| 6 | `talents` | `a/b/c` | Points per tree, e.g. `31/5/15`. Empty if unknown. |
| 7 | `time` | int | Unix seconds (UTC) when the gear was read. For website codes: the armory's last-login time when given, otherwise the lookup time. |
| 8 | `source` | char | `w` website (armory), `a` addon export / sync, `i` inspect, `s` /simc paste |
| 9 | `slots` | list | Equipped items, see below |
| 10 | `check` | hex | Checksum, see below |

### Slots

Comma-separated entries, one per **non-empty** slot, in ascending slot order:

```
slot:item[:suffix[:enchant]]
```

- `slot`: inventory slot ID: 1 Head, 2 Neck, 3 Shoulder, 5 Chest, 6 Waist, 7 Legs, 8 Feet, 9 Wrist, 10 Hands, 11 Finger 1, 12 Finger 2, 13 Trinket 1, 14 Trinket 2, 15 Back, 16 Main Hand, 17 Off Hand, 18 Ranged. Shirt (4) and tabard (19) are not included.
- `item`: item ID.
- `suffix`: random suffix ("of the Eagle" …). `0` or omitted = none. A value of 10000 or more is the suffix's bonus ID, which is how the Forever client carries suffixes on an item link; a smaller or negative value is a classic random suffix ID.
- `enchant`: permanent enchant ID. `0` or omitted = none.

Trailing zero fields are dropped: `16:12345`, `16:12345:0:1900`, `8:9999:845`.

### Checksum

`check` = sum of the bytes of everything before the last `;` (fields 1–9 and their separators, UTF-8), modulo 65536, as 4 lowercase hex digits. Readers reject a code whose checksum doesn't match (a truncated paste).

## Example

Record:

```
Tessa Holt;us;1;42;2;5/31/5;1765200000;w;1:7719,8:9999:845,16:12345:0:1900;11b2
```

Code:

```
BBWL1:VGVzc2EgSG9sdDt1czsxOzQyOzI7NS8zMS81OzE3NjUyMDAwMDA7dzsxOjc3MTksODo5OTk5Ojg0NSwxNjoxMjM0NTowOjE5MDA7MTFiMg
```

The reference encoder and decoder are in [docs/bbwl.js](docs/bbwl.js); this example is checked by `npm test` in `worker/`.

## Reader rules

- Reject: wrong prefix, bad base64, fewer than 10 fields, bad checksum, class not in the list, level outside 1–60.
- A slot entry that can't be parsed is skipped, not fatal.
- The addon stores the result as that character's latest snapshot only if `time` is newer than the snapshot it already has (or the user confirms).
