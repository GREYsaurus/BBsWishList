-- BB's Wish List: saved gear snapshots, one per character name (account-wide), and
-- reading your own character's gear and talents.
local _, ns = ...
local C, Code = ns.C, ns.Code

local S = {}
ns.Snapshots = S

S.SOURCE_NAMES = { w = "website", a = "addon", i = "inspect", s = "/simc" }

-- Talent tree group IDs on Forever, in tab order (the three trees are groups of one trait tree).
local TREE_GROUPS = {
    [1] = { 11650, 11657, 11670 },
    [2] = { 11486, 11541, 11559 },
    [3] = { 11372, 11371, 11370 },
    [4] = { 11580, 11573, 11572 },
    [5] = { 11608, 11615, 11622 },
    [7] = { 11326, 11363, 11362 },
    [8] = { 11582, 11594, 11601 },
    [9] = { 11629, 11636, 11637 },
    [11] = { 11328, 11347, 11340 },
}

-- Names --------------------------------------------------------------------------

-- "tessa   holt" -> "Tessa Holt" (only ASCII letters are re-cased; others are kept as typed).
function S.CleanName(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    text = text:gsub("(%a)([%a']*)", function(a, rest) return a:upper() .. rest:lower() end)
    return text
end

-- The saved key for a typed name, matching without regard to case. Nil if not saved.
function S.Find(name)
    local chars = ns.db.characters
    if chars[name] then return name end
    local want = tostring(name or ""):lower():gsub("%s+", " ")
    for key in pairs(chars) do
        if key:lower() == want then return key end
    end
    return nil
end

function S.Entry(name)
    local key = S.Find(name)
    return key and ns.db.characters[key], key
end

function S.Get(name)
    local entry = S.Entry(name)
    return entry and entry.snapshot
end

-- Saved names, yours first, then by name.
function S.List()
    local me = C.PlayerKey()
    local names = {}
    for key, entry in pairs(ns.db.characters) do
        if entry.snapshot then names[#names + 1] = key end
    end
    table.sort(names, function(a, b)
        if (a == me) ~= (b == me) then return a == me end
        return a < b
    end)
    return names
end

-- Saving -------------------------------------------------------------------------

-- Stores a snapshot as that character's latest. Returns "saved", or "older" when the one
-- already saved is newer (pass force to replace it anyway).
function S.Save(snapshot, force)
    local name = S.CleanName(snapshot.name)
    if name == "" then return "noname" end
    snapshot.name = name
    local key = S.Find(name) or name
    local entry = ns.db.characters[key]
    if not entry then
        entry = {}
        ns.db.characters[key] = entry
    end
    local old = entry.snapshot
    if old and not force and (old.time or 0) > (snapshot.time or 0) then return "older", key end
    entry.snapshot = snapshot
    ns.Fire("SNAPSHOT_CHANGED", key)
    return "saved", key
end

function S.Delete(name)
    local key = S.Find(name)
    if not key then return end
    ns.db.characters[key] = nil
    if ns.db.settings.shoppingFor == key then ns.db.settings.shoppingFor = nil end
    ns.Fire("SNAPSHOT_CHANGED", key)
end

-- "gear from 2 days ago"
function S.AgeText(snapshot, now)
    local t = snapshot and snapshot.time or 0
    if t <= 0 then return "gear of unknown age" end
    local d = math.max(0, (now or time()) - t)
    local text
    if d < 90 then text = "just now"
    elseif d < 3600 then text = math.floor(d / 60 + 0.5) .. " min ago"
    elseif d < 86400 then
        local h = math.floor(d / 3600 + 0.5)
        text = h .. (h == 1 and " hour ago" or " hours ago")
    else
        local days = math.floor(d / 86400 + 0.5)
        text = days .. (days == 1 and " day ago" or " days ago")
    end
    return "gear from " .. text
end

function S.SpecText(snapshot)
    local class = Code.CLASSES[snapshot.class]
    if not class then return "" end
    local spec = class.specs[snapshot.spec or 0]
    if spec and snapshot.talents and snapshot.talents ~= "" then return spec .. " (" .. snapshot.talents .. ")" end
    return spec or "no spec detected"
end

-- Your own character -------------------------------------------------------------

-- "item:7915:1900:0:0:0:0:845:..." -> id, suffix, enchant
function S.ParseItemLink(link)
    if type(link) ~= "string" then return nil end
    local body = link:match("item:([%-%d:]+)")
    if not body then return nil end
    local f, n = {}, 0
    for part in (body .. ":"):gmatch("([^:]*):") do
        n = n + 1
        f[n] = tonumber(part) or 0
    end
    if not f[1] or f[1] <= 0 then return nil end
    local suffix = f[7] or 0
    -- Forever carries random suffixes ("of the Eagle") as a bonus ID at the end of the link.
    if suffix == 0 and (f[13] or 0) >= 1 and (f[14] or 0) >= 10000 then suffix = f[14] end
    return f[1], suffix, f[2] or 0
end

-- An unenchanted item string for a saved item. A suffix of 10000 or more is a bonus ID
-- (Forever); a smaller or negative one is a classic random suffix ID.
function S.Link(it)
    local suffix = it.suffix or 0
    if suffix >= 10000 then return "item:" .. it.id .. string.rep(":", 12) .. "1:" .. suffix end
    return "item:" .. it.id .. ":0:0:0:0:0:" .. suffix
end

function S.ReadSlots(unit)
    local slots = {}
    for _, slot in ipairs(Code.SLOTS) do
        local link = C.Safe(GetInventoryItemLink(unit, slot))
        local id, suffix, enchant = S.ParseItemLink(link)
        if id then slots[slot] = { id = id, suffix = suffix, enchant = enchant } end
    end
    return slots
end

-- Points per talent tree for a trait config, or nil when the game gives nothing.
function S.TalentPoints(classId, configID)
    local groups = TREE_GROUPS[classId]
    if not (groups and configID and C_Traits and C_Traits.GetGroupCurrencyInfo) then return nil end
    local ok, list = pcall(C_Traits.GetGroupCurrencyInfo, configID, groups)
    if not ok or type(list) ~= "table" then return nil end
    local points, found = { 0, 0, 0 }, false
    for i = 1, #list do
        local info = list[i]
        local currency = type(info) == "table" and type(info.currencyInfos) == "table" and info.currencyInfos[1]
        local spent = type(currency) == "table" and C.Safe(currency.spent)
        for tab = 1, 3 do
            if groups[tab] == info.traitNodeGroupID and type(spent) == "number" then
                points[tab] = spent
                found = true
            end
        end
    end
    return found and points or nil
end

function S.SpecFromPoints(points)
    if not points then return 0, "" end
    local best, most = 0, 0
    for tab = 1, 3 do
        if points[tab] > most then best, most = tab, points[tab] end
    end
    return best, table.concat(points, "/")
end

-- Builds a snapshot of the character you are playing. Returns nil if the game isn't ready.
function S.CaptureSelf()
    local name = C.PlayerKey()
    local _, _, classId = UnitClass("player")
    local level = UnitLevel("player")
    if not name or not Code.CLASSES[classId] or type(level) ~= "number" or level < 1 then return nil end
    local config = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    local spec, talents = S.SpecFromPoints(S.TalentPoints(classId, config))
    return {
        name = name,
        region = C.Region(),
        class = classId,
        level = math.min(level, 60),
        spec = spec,
        talents = talents,
        time = time(),
        source = "a",
        slots = S.ReadSlots("player"),
    }
end

-- Captures and saves your own gear. Returns the saved key, or nil.
function S.RefreshSelf()
    local snapshot = S.CaptureSelf()
    if not snapshot or not next(snapshot.slots) then return nil end
    local _, key = S.Save(snapshot, true)
    return key
end

-- An import code for your own character, or nil.
function S.ExportSelf()
    local snapshot = S.CaptureSelf()
    if not snapshot then return nil end
    return Code.Encode(snapshot), snapshot
end

-- Keep your own snapshot current: at login and (debounced) when your gear changes.
local pending = false
local function refreshSoon()
    if pending then return end
    pending = true
    C.After(2, function()
        pending = false
        S.RefreshSelf()
    end)
end

ns.On("PLAYER_ENTERING_WORLD", refreshSoon)
ns.On("PLAYER_EQUIPMENT_CHANGED", refreshSoon)
