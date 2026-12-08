-- BB's Wish List: who can use what, and how a candidate item compares with a character's
-- saved gear. Pure Lua, no game API: tested offline in tests/.
--
-- Values come from elsewhere (Pawn, or built-in weights). Like Pawn, both sides of a
-- comparison use the unenchanted value, rings / trinkets / one-hand weapons compare with the
-- weaker of the two slots, and the gain is (new - old) / old. Unlike Pawn, a two-hander is
-- also compared with a main hand + off hand pair (against the pair's sum).
local _, ns = ...

local Sc = {}
ns.Scoring = Sc

Sc.UPGRADE_MARGIN = 1.005   -- same threshold as Pawn: at least 0.5% better
Sc.BIG = 2                  -- above +200% the old item is near useless: say "big upgrade"

-- Item class and subclass IDs.
local ARMOR, WEAPON = 4, 2
local CLOTH, LEATHER, MAIL, PLATE, SHIELD, LIBRAM, IDOL, TOTEM = 1, 2, 3, 4, 6, 7, 8, 9
local AXE, AXE2, BOW, GUN, MACE, MACE2, POLEARM, SWORD, SWORD2 = 0, 1, 2, 3, 4, 5, 6, 7, 8
local STAFF, FIST, DAGGER, THROWN, CROSSBOW, WAND = 10, 13, 15, 16, 18, 19

local function set(...)
    local t = {}
    for i = 1, select("#", ...) do t[select(i, ...)] = true end
    return t
end

-- Armor: subclass -> level from which the class can wear it.
local ARMOR_LEVEL = {
    [1] = { [CLOTH] = 1, [LEATHER] = 1, [MAIL] = 1, [PLATE] = 40, [SHIELD] = 1 },
    [2] = { [CLOTH] = 1, [LEATHER] = 1, [MAIL] = 1, [PLATE] = 40, [SHIELD] = 1, [LIBRAM] = 1 },
    [3] = { [CLOTH] = 1, [LEATHER] = 1, [MAIL] = 40 },
    [4] = { [CLOTH] = 1, [LEATHER] = 1 },
    [5] = { [CLOTH] = 1 },
    [7] = { [CLOTH] = 1, [LEATHER] = 1, [MAIL] = 40, [SHIELD] = 1, [TOTEM] = 1 },
    [8] = { [CLOTH] = 1 },
    [9] = { [CLOTH] = 1 },
    [11] = { [CLOTH] = 1, [LEATHER] = 1, [IDOL] = 1 },
}

local WEAPONS = {
    [1] = set(AXE, AXE2, BOW, GUN, MACE, MACE2, POLEARM, SWORD, SWORD2, STAFF, FIST, DAGGER, THROWN, CROSSBOW),
    [2] = set(AXE, AXE2, MACE, MACE2, POLEARM, SWORD, SWORD2),
    [3] = set(AXE, AXE2, BOW, GUN, POLEARM, SWORD, SWORD2, STAFF, FIST, DAGGER, THROWN, CROSSBOW),
    [4] = set(AXE, BOW, GUN, MACE, SWORD, FIST, DAGGER, THROWN, CROSSBOW),   -- rogues use axes on Forever
    [5] = set(MACE, STAFF, DAGGER, WAND),
    [7] = set(AXE, AXE2, MACE, MACE2, STAFF, FIST, DAGGER),
    [8] = set(SWORD, STAFF, DAGGER, WAND),
    [9] = set(SWORD, STAFF, DAGGER, WAND),
    [11] = set(MACE, MACE2, STAFF, FIST, DAGGER),
}

-- Level from which the class can dual wield (shamans can't on Forever).
local DUAL_WIELD = { [1] = 20, [3] = 20, [4] = 10 }

-- Equip location -> the slots it can go in.
Sc.SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

function Sc.CanDualWield(class, level)
    local from = DUAL_WIELD[class]
    return from ~= nil and level >= from
end

-- Can this class, at this level, ever equip an item of this type? (Item level requirement
-- is checked separately.)
function Sc.Usable(class, level, itemClass, subclass, equipLoc)
    if not Sc.SLOTS[equipLoc] then return false end
    if itemClass == WEAPON then
        local ok = WEAPONS[class]
        if not (ok and ok[subclass]) then return false end
        if equipLoc == "INVTYPE_WEAPONOFFHAND" and not Sc.CanDualWield(class, level) then return false end
        return true
    elseif itemClass == ARMOR then
        if subclass == 0 or equipLoc == "INVTYPE_CLOAK" then return true end   -- rings, necks, trinkets, held items, cloaks
        local from = ARMOR_LEVEL[class] and ARMOR_LEVEL[class][subclass]
        return from ~= nil and level >= from
    end
    return false
end

-- ctx: { class, level,
--        items = { [slot] = { id, suffix, value, equipLoc } },   -- the saved gear, valued
--        total = sum of the values }
function Sc.Context(class, level, items)
    local total = 0
    for _, it in pairs(items) do total = total + (it.value or 0) end
    local main = items[16]
    return {
        class = class, level = level, items = items, total = total,
        twoHand = main ~= nil and main.equipLoc == "INVTYPE_2HWEAPON",
        dual = Sc.CanDualWield(class, level),
    }
end

local function value(ctx, slot)
    local it = ctx.items[slot]
    return it and it.value or 0
end

local function outcome(ctx, cand, slot, old, empty)
    local new = cand.value
    if new <= old * Sc.UPGRADE_MARGIN then return nil end
    local r = { slot = slot, delta = new - old }
    if ctx.total > 0 then r.char = (new - old) / ctx.total end
    if empty or old <= 0 then
        r.kind = "empty"
    else
        r.gain = (new - old) / old
        r.kind = r.gain > Sc.BIG and "big" or "upgrade"
    end
    return r
end

-- cand: { id, suffix, equipLoc, value }
-- Returns nil when it isn't an upgrade, or:
--   { slot, kind = "upgrade" | "big" | "empty", gain = fraction vs. the replaced item (nil for
--     "empty"), char = fraction of the whole character's gear value, delta, pair = true when a
--     two-hander replaces a main hand + off hand pair }
function Sc.Compare(ctx, cand)
    local slots = Sc.SLOTS[cand.equipLoc]
    if not slots or not cand.value or cand.value <= 0 then return nil end

    -- Already wearing this exact item: a second one is not an upgrade (and may be unique).
    for _, it in pairs(ctx.items) do
        if it.id == cand.id and (it.suffix or 0) == (cand.suffix or 0) then return nil end
    end

    local loc = cand.equipLoc
    if loc == "INVTYPE_2HWEAPON" then
        if ctx.twoHand then
            return outcome(ctx, cand, 16, value(ctx, 16), not ctx.items[16])
        end
        local r = outcome(ctx, cand, 16, value(ctx, 16) + value(ctx, 17), not ctx.items[16] and not ctx.items[17])
        if r and ctx.items[17] then r.pair = true end
        return r
    end

    local hand = slots[1] == 16 or slots[1] == 17
    if hand and ctx.twoHand then return nil end   -- a one-hander alone can't replace a two-hander

    if #slots == 2 then
        local a, b = slots[1], slots[2]
        if loc == "INVTYPE_WEAPON" and not ctx.dual then
            return outcome(ctx, cand, a, value(ctx, a), not ctx.items[a])
        end
        -- An empty slot first, otherwise the weaker of the two.
        if not ctx.items[a] then return outcome(ctx, cand, a, 0, true) end
        if not ctx.items[b] then return outcome(ctx, cand, b, 0, true) end
        local slot = value(ctx, b) < value(ctx, a) and b or a
        return outcome(ctx, cand, slot, value(ctx, slot), false)
    end

    local slot = slots[1]
    return outcome(ctx, cand, slot, value(ctx, slot), not ctx.items[slot])
end

-- "+12%", "big upgrade", "empty slot"
function Sc.GainText(r)
    if r.kind == "empty" then return "empty slot" end
    if r.kind == "big" then return "big upgrade" end
    return string.format("+%.0f%%", r.gain * 100)
end

function Sc.CharText(r)
    if not r.char then return "" end
    if r.char >= 0.0995 then return string.format("+%.0f%%", r.char * 100) end
    return string.format("+%.1f%%", r.char * 100)
end

-- Views ----------------------------------------------------------------------------------

-- filters: { maxPrice, minGain (fraction vs. replaced item), slot, minLevel, maxLevel, level (the
--            character's), levelsAhead }
function Sc.Passes(row, f)
    if f.maxPrice and row.price > f.maxPrice then return false end
    if f.slot and row.slot ~= f.slot then return false end
    if f.minGain and row.kind == "upgrade" and row.gain < f.minGain then return false end
    local req = row.minLevel or 0
    if f.level and req > f.level + (f.levelsAhead or 0) then return false end
    if f.minLevel and req < f.minLevel then return false end
    if f.maxLevel and req > f.maxLevel then return false end
    return true
end

-- Copper per 1% of whole-character gain (lower is better value).
function Sc.CostPerPercent(row)
    if not row.char or row.char <= 0 then return math.huge end
    return row.price / (row.char * 100)
end

local function byGain(a, b)
    if a.delta ~= b.delta then return a.delta > b.delta end
    return a.price < b.price
end

local function byValue(a, b)
    local ca, cb = Sc.CostPerPercent(a), Sc.CostPerPercent(b)
    if ca ~= cb then return ca < cb end
    return a.delta > b.delta
end

-- mode "slot": the best upgrade for each slot, biggest first.
-- mode "slotvalue": the cheapest upgrade per 1% for each slot, best value first.
-- mode "value": every upgrade, cheapest per 1% first.
-- With f.budget, rows are then picked in best-value order until the budget is spent
-- (one per slot); the rest are dropped. Returns rows, totalCost.
function Sc.View(rows, mode, f)
    local list = {}
    for i = 1, #rows do
        if Sc.Passes(rows[i], f) then list[#list + 1] = rows[i] end
    end
    local perSlot = mode == "slot" or mode == "slotvalue"
    if perSlot then
        local better = mode == "slot" and byGain or byValue
        local best = {}
        for i = 1, #list do
            local row = list[i]
            local cur = best[row.slot]
            if not cur or better(row, cur) then best[row.slot] = row end
        end
        list = {}
        for _, row in pairs(best) do list[#list + 1] = row end
        table.sort(list, better)
    else
        table.sort(list, byValue)
    end
    if f.budget then
        local order = {}
        for i = 1, #list do order[i] = list[i] end
        table.sort(order, byValue)
        local keep, spent, taken = {}, 0, {}
        for i = 1, #order do
            local row = order[i]
            if not taken[row.slot] and spent + row.price <= f.budget then
                keep[row] = true
                taken[row.slot] = true
                spent = spent + row.price
            end
        end
        local out = {}
        for i = 1, #list do
            if keep[list[i]] then out[#out + 1] = list[i] end
        end
        list = out
    end
    local total = 0
    if perSlot or f.budget then
        for i = 1, #list do total = total + list[i].price end
    end
    return list, total
end
