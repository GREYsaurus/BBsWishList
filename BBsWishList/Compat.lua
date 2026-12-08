-- BB's Wish List: API compatibility for the WoW Forever client (modern engine, classic rules).
--   * Item functions live under C_Item; the old globals (GetItemInfo, GetItemCount) are gone.
--   * Characters have a first name and a surname and no realm: "Tessa Holt".
--   * "Secret values": some returns are opaque in combat or instances. Check with
--     issecretvalue() before comparing or doing maths on anything from a restricted API.
local _, ns = ...

local C = {}
ns.C = C

local issecret = issecretvalue

function C.IsSecret(v)
    if issecret then return issecret(v) == true end
    return false
end

-- Returns v, or nil when it is a secret value.
function C.Safe(v)
    if C.IsSecret(v) then return nil end
    return v
end

function C.Interface()
    return (select(4, GetBuildInfo()))
end

function C.IsForever()
    if WOW_PROJECT_CAMELOT and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT then return true end
    local toc = C.Interface()
    return type(toc) == "number" and toc >= 16000 and toc < 20000
end

C.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
C.GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
C.RequestItem = C_Item and C_Item.RequestLoadItemDataByID

-- "First Surname" for a unit. On Forever the second return of UnitName is the surname;
-- on other clients it is a realm, which is left out.
function C.UnitKey(unit)
    local name, second = UnitName(unit)
    name, second = C.Safe(name), C.Safe(second)
    if type(name) ~= "string" or name == "" then return nil end
    if C.IsForever() and type(second) == "string" and second ~= "" then
        return name .. " " .. second
    end
    return name
end

function C.PlayerKey()
    return C.UnitKey("player")
end

-- "us", "eu", "kr", "tw"
function C.Region()
    local id = GetCurrentRegion and GetCurrentRegion()
    local names = { "us", "kr", "eu", "tw", "cn" }
    return names[id] or "us"
end

function C.After(seconds, fn)
    if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end
end
