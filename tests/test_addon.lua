-- Offline tests: loads the addon's files in TOC order against a small mock of the game API.
-- Run with: python tests/run.py
local ADDON_DIR = ...

local failures, checks = 0, 0
local function check(cond, what)
    checks = checks + 1
    if not cond then
        failures = failures + 1
        print("FAIL: " .. tostring(what))
    end
end
local function eq(a, b, what)
    check(a == b, (what or "") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")")
end

-- Mock game API -----------------------------------------------------------------------

local now = 1796740000
local printed = {}

local function newWidget()
    local w = { shown = true, text = "", scripts = {}, points = {} }
    local mt = {}
    mt.__index = function(_, key)
        if key == "SetText" then return function(self, t) self.text = tostring(t or "") end end
        if key == "GetText" then return function(self) return self.text end end
        if key == "Show" then return function(self) self.shown = true end end
        if key == "Hide" then return function(self) self.shown = false end end
        if key == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if key == "IsShown" then return function(self) return self.shown end end
        if key == "SetScript" or key == "HookScript" then return function(self, name, fn) self.scripts[name] = fn end end
        if key == "GetScript" then return function(self, name) return self.scripts[name] end end
        if key == "CreateTexture" or key == "CreateFontString" then return function() return newWidget() end end
        if key == "GetFrameLevel" or key == "GetHeight" or key == "GetWidth" or key == "GetVerticalScroll" then return function() return 10 end end
        if key == "HasFocus" then return function() return false end end
        if key == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
        if key == "RegisterEvent" then return function(self, event) self.events = self.events or {}; self.events[event] = true end end
        -- Methods are PascalCase; lower-case keys are plain fields the addon sets itself.
        if type(key) == "string" and key:match("^%u") then return function() end end
        return nil
    end
    return setmetatable(w, mt)
end

local frames = {}
function CreateFrame(_, name)
    local f = newWidget()
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end

UIParent = newWidget()
GameTooltip = newWidget()
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) printed[#printed + 1] = msg end }
UISpecialFrames = {}
tinsert = table.insert
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
SlashCmdList = {}
WOW_PROJECT_CAMELOT, WOW_PROJECT_ID = 18, 18
function GetBuildInfo() return "1.60.1", "71309", "Dec 1 2026", 16001 end
function geterrorhandler() return function(err) error(err, 0) end end
function time() return now end
function issecretvalue() return false end
function UnitName() return "Tessa", "Holt" end
function UnitClass() return "Warrior", "WARRIOR", 1 end
function UnitLevel() return 31 end
function GetCurrentRegion() return 1 end
function InCombatLockdown() return false end

local equipped = {
    [1] = "|cff1eff00|Hitem:7915:0:0:0:0:0:0:0:31|h[Barbaric Iron Helm]|h|r",
    [8] = "|cff1eff00|Hitem:9999:0:0:0:0:0:845:12345:31|h[Boots of the Bear]|h|r",
    [16] = "|cff1eff00|Hitem:3850:1900:0:0:0:0:0:0:31|h[Jade Serpentblade]|h|r",
    [17] = "|cff0070dd|Hitem:16886::::::::31|h[Outlaw Sabre]|h|r",
    [4] = "|cffffffff|Hitem:2575::::::::31|h[Red Linen Shirt]|h|r",
}
function GetInventoryItemLink(_, slot) return equipped[slot] end

C_AddOns = { GetAddOnMetadata = function() return "0.1.0" end }
C_Item = {
    GetItemInfo = function(link) return "Item " .. tostring(link), link, 2 end,
    GetItemQualityColor = function() return 0.1, 1, 0 end,
    RequestLoadItemDataByID = function() end,
}
C_Timer = { After = function(_, fn) fn() end }
C_ClassTalents = { GetActiveConfigID = function() return 77 end }
C_Traits = {
    GetGroupCurrencyInfo = function(config, groups)
        assert(config == 77 and groups[2] == 11657)
        return {
            { traitNodeGroupID = 11650, currencyInfos = { { spent = 0 } } },
            { traitNodeGroupID = 11657, currencyInfos = { { spent = 22 } } },
            { traitNodeGroupID = 11670, currencyInfos = { { spent = 0 } } },
        }
    end,
}

-- Load the addon in TOC order ---------------------------------------------------------

local ns = {}
local toc = assert(io.open(ADDON_DIR .. "/BBsWishList.toc"))
local files = {}
for line in toc:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and line:sub(1, 1) ~= "#" then files[#files + 1] = line:gsub("\\", "/") end
end
toc:close()
check(#files >= 6, "toc lists the addon files")
for _, file in ipairs(files) do
    local chunk, err = loadfile(ADDON_DIR .. "/" .. file)
    check(chunk ~= nil, "compiles: " .. file .. " " .. tostring(err))
    if chunk then chunk("BBsWishList", ns) end
end

local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

fire("ADDON_LOADED", "BBsWishList")
check(type(BBsWishListDB) == "table" and type(BBsWishListDB.characters) == "table", "saved variables created")
eq(BBsWishListDB.settings.sync, "friends", "default sync setting")

local Code, S, UI = ns.Code, ns.Snapshots, ns.UI

-- Import codes ------------------------------------------------------------------------

-- The example in FORMAT.md, produced by the website's encoder (docs/bbwl.js).
local EXAMPLE = "BBWL1:VGVzc2EgSG9sdDt1czsxOzQyOzI7NS8zMS81OzE3NjUyMDAwMDA7dzsxOjc3MTksODo5OTk5Ojg0NSwxNjoxMjM0NTowOjE5MDA7MTFiMg"
local s, err = Code.Decode(EXAMPLE)
check(s ~= nil, "decodes the FORMAT.md example: " .. tostring(err))
eq(s.name, "Tessa Holt", "name")
eq(s.region, "us", "region")
eq(s.class, 1, "class")
eq(s.level, 42, "level")
eq(s.spec, 2, "spec")
eq(s.talents, "5/31/5", "talents")
eq(s.time, 1765200000, "time")
eq(s.source, "w", "source")
eq(s.slots[16].id, 12345, "main hand id")
eq(s.slots[16].enchant, 1900, "main hand enchant")
eq(s.slots[8].suffix, 845, "feet suffix")
eq(s.slots[1].id, 7719, "head id")
eq(Code.Encode(s), EXAMPLE, "encoder matches the website byte for byte")

-- A real code from the live website (Tessa Holt, level 31).
local LIVE = "BBWL1:VGVzc2EgSG9sdDt1czsxOzMxOzI7MC8yMi8wOzE3OTY3MDY3NzE7dzsxOjc5MTUsMjoyODEyNjUsMzo3OTEzLDU6Mjg3MCw2OjI3MzAyMyw3OjI3MzY0Nyw4OjI3MzAyNSw5OjI3MDAzMiwxMDo0MjUzLDExOjY0MTQsMTI6MTc2OTQsMTU6NjM0MCwxNjozODUwLDE3OjE2ODg2LDE4OjI4NzA2NDsyNDM0"
local live = Code.Decode(LIVE)
check(live ~= nil, "decodes a live website code")
eq(live.level, 31, "live level")
eq(live.slots[17].id, 16886, "live off hand")
eq(live.slots[2].id, 281265, "live neck (large id)")
eq(Code.Encode(live), LIVE, "live code round trip")

eq(select(2, Code.Decode("HELLO")), "bad-prefix", "bad prefix")
eq(select(2, Code.Decode(EXAMPLE:sub(1, -3))), "bad-checksum", "code cut off inside the checksum")
eq(select(2, Code.Decode(EXAMPLE:sub(1, -8))), "bad-fields", "code cut off before the checksum")
for at = 7, #EXAMPLE do
    local swap = EXAMPLE:sub(at, at) == "A" and "B" or "A"
    check(Code.Decode(EXAMPLE:sub(1, at - 1) .. swap .. EXAMPLE:sub(at + 1)) == nil, "one character changed at " .. at)
end
eq(select(2, Code.Decode("BBWL1:@@@@")), "bad-base64", "bad base64")
eq(select(2, Code.Decode("BBWL1:QUJD")), "bad-fields", "too few fields")
check(Code.Decode("  bbwl1:" .. EXAMPLE:sub(7, 40) .. "\n " .. EXAMPLE:sub(41) .. "== ") ~= nil, "whitespace, lower-case prefix and padding accepted")
eq(select(2, Code.Read("   ")), "empty", "empty paste")

local neg = Code.Decode(Code.Encode({ name = "A B", region = "EU", class = 3, level = 20, spec = 0, talents = "", time = 5, source = "a", slots = { [8] = { id = 10, suffix = -12 } } }))
eq(neg.slots[8].suffix, -12, "negative suffix")
eq(neg.region, "eu", "region lower-cased")

for len = 0, 40 do
    local raw = string.rep("\200x;", len):sub(1, len)
    eq(Code._b64decode(Code._b64encode(raw)), raw, "base64 round trip, length " .. len)
end

-- /simc text --------------------------------------------------------------------------

local simc = [[
# Tessa - Fury - 2026-12-08
warrior="Tessa Holt"
level=31
race=undead
region=us
spec=fury

head=,id=7915
main_hand=,id=3850,enchant_id=1900
off_hand=,id=16886
feet=,id=9999,suffix=845
# shoulder=,id=1
]]
local sc, scErr = Code.Read(simc, now)
check(sc ~= nil, "reads /simc text: " .. tostring(scErr))
eq(sc.name, "Tessa Holt", "simc name")
eq(sc.class, 1, "simc class")
eq(sc.spec, 2, "simc spec")
eq(sc.source, "s", "simc source")
eq(sc.slots[16].enchant, 1900, "simc enchant")
eq(sc.slots[8].suffix, 845, "simc suffix")
eq(sc.slots[3], nil, "simc commented line skipped")
eq(select(2, Code.Read("just some text", now)), "bad-simc", "not simc")

-- Snapshots ---------------------------------------------------------------------------

eq(S.CleanName("  tessa   HOLT "), "Tessa Holt", "CleanName")
local id, suffix, enchant = S.ParseItemLink(equipped[8])
eq(id, 9999, "link id"); eq(suffix, 845, "link suffix"); eq(enchant, 0, "link enchant")
id, suffix, enchant = S.ParseItemLink(equipped[17])
eq(id, 16886, "link with empty fields"); eq(suffix, 0, "empty suffix"); eq(enchant, 0, "empty enchant")

local me = S.CaptureSelf()
check(me ~= nil, "captures own character")
eq(me.name, "Tessa Holt", "own name is First Surname")
eq(me.spec, 2, "own spec from trait groups")
eq(me.talents, "0/22/0", "own talents")
eq(me.slots[16].enchant, 1900, "own main hand enchant")
eq(me.slots[4], nil, "shirt not included")

fire("PLAYER_ENTERING_WORLD")
check(S.Get("tessa holt") ~= nil, "own snapshot saved at login, found without regard to case")

eq(S.Save(live), "older", "older import does not replace a newer snapshot")
eq(S.Save(live, true), "saved", "forced import replaces it")
eq(S.Get("Tessa Holt").source, "w", "replaced by the website snapshot")

local other = Code.Decode(EXAMPLE)
other.name = "sabrine grey"
eq(S.Save(other), "saved", "saves another character")
local names = S.List()
eq(names[1], "Tessa Holt", "own character listed first")
eq(names[2], "Sabrine Grey", "then others")
eq(S.AgeText({ time = now - 2 * 86400 }, now), "gear from 2 days ago", "age in days")
eq(S.AgeText({ time = now - 3600 }, now), "gear from 1 hour ago", "age in hours")
eq(S.AgeText({ time = now - 10 }, now), "gear from just now", "age just now")
eq(S.SpecText(live), "Fury (0/22/0)", "spec text")

-- Window and slash commands -----------------------------------------------------------------

local slash = SlashCmdList.BBSWISHLIST
slash("")
check(BBsWishListFrame and BBsWishListFrame:IsShown(), "/bbwl opens the window")
slash("")
check(not BBsWishListFrame:IsShown(), "/bbwl again closes it")
slash("sabrine grey")
check(BBsWishListFrame:IsShown(), "/bbwl <name> opens the window")
eq(BBsWishListDB.settings.shoppingFor, "Sabrine Grey", "selected character remembered")
slash("export")
slash("import")
slash("help")
slash("version")
check(#printed > 0, "slash commands print")
S.Delete("Sabrine Grey")
eq(S.Get("Sabrine Grey"), nil, "delete removes the snapshot")
eq(BBsWishListDB.settings.shoppingFor, nil, "delete clears the selection")
fire("GET_ITEM_INFO_RECEIVED", 1, true)

print(string.format("%d checks, %d failed", checks, failures))
return failures
