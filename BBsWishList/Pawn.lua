-- BB's Wish List: Pawn as the scoring source. Pawn normally compares against the gear of
-- the character you are playing; here it is only asked for one item's value on one named
-- scale, and the comparison with someone else's saved gear is done in Scoring.lua.
--
-- Pawn functions used (Pawn 2.14.12, Pawn.lua):
--   PawnIsReady, PawnGetAllScalesEx, PawnDoesScaleExist, PawnGetScaleLocalizedName,
--   PawnGetProviderScaleName, PawnGetItemData, PawnGetSingleValueFromItem
local _, ns = ...
local Code = ns.Code

local P = {}
ns.Pawn = P

function P.Ready()
    if not (PawnIsReady and PawnGetItemData and PawnGetSingleValueFromItem and PawnGetAllScalesEx) then return false end
    local ok, ready = pcall(PawnIsReady)
    return ok and ready == true
end

local function classOf(scaleName)
    local scales = type(PawnCommon) == "table" and PawnCommon.Scales
    local scale = type(scales) == "table" and scales[scaleName]
    return type(scale) == "table" and scale.ClassID or nil
end

-- All Pawn scales: { { name = internal name, label = display name, provider = bool, class = ID or nil } }
-- Custom scales first (Pawn's own order).
function P.Scales()
    local out = {}
    if not P.Ready() then return out end
    local ok, list = pcall(PawnGetAllScalesEx)
    if not ok or type(list) ~= "table" then return out end
    for i = 1, #list do
        local s = list[i]
        if type(s) == "table" and s.Name then
            out[#out + 1] = { name = s.Name, label = s.LocalizedName or s.Name, provider = s.IsProvider and true or false, class = classOf(s.Name) }
        end
    end
    return out
end

function P.Exists(scaleName)
    if not scaleName or not P.Ready() then return false end
    local ok, exists = pcall(PawnDoesScaleExist, scaleName)
    return ok and exists == true
end

function P.Label(scaleName)
    if not P.Exists(scaleName) then return scaleName end
    local ok, label = pcall(PawnGetScaleLocalizedName, scaleName)
    return ok and label or scaleName
end

-- Pawn's starter scale for a class and talent tree, e.g. "\"Classic\":WARRIOR2" for Fury.
-- Pawn numbers druid scales 1 Balance, 2 Feral (damage), 3 Feral (tank), 4 Restoration.
function P.Suggest(class, spec)
    local info = Code.CLASSES[class]
    if not info or not P.Ready() or not PawnGetProviderScaleName then return nil end
    local n = spec or 0
    if class == 11 and n == 3 then n = 4 end
    if n >= 1 then
        local name = PawnGetProviderScaleName("Classic", info.file .. n)
        if P.Exists(name) then return name end
    end
    -- No spec known (or no such scale): the first scale made for this class.
    for _, s in ipairs(P.Scales()) do
        if s.class == class then return s.name end
    end
    return nil
end

-- The scale to use for a saved character: their remembered choice if it still exists,
-- otherwise the suggestion for their class and spec.
function P.ScaleFor(entry)
    if not entry or not entry.snapshot then return nil end
    if entry.scale and P.Exists(entry.scale) then return entry.scale end
    return P.Suggest(entry.snapshot.class, entry.snapshot.spec)
end

-- The item's unenchanted value on a scale. Returns nil when Pawn can't read the item yet
-- (its data isn't loaded): ask again later.
function P.Value(link, scaleName)
    local ok, item = pcall(PawnGetItemData, link)
    if not ok or type(item) ~= "table" then return nil end
    local ok2, value, unenchanted = pcall(PawnGetSingleValueFromItem, item, scaleName)
    if not ok2 then return nil end
    return unenchanted or value or 0
end
