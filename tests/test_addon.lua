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
        if key == "SetPoint" then return function(self, ...) self.point = { ... } end end
        if key == "GetCenter" then return function() return 100, 100 end end
        if key == "GetEffectiveScale" then return function() return 1 end end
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
Minimap = newWidget()
local cursorX, cursorY = 100, 200
function GetCursorPosition() return cursorX, cursorY end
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
-- A small item database: id -> { name, minLevel, equipLoc, itemClass, subclass, value }
local ITEMS = {
    [3850] = { "Jade Serpentblade", 30, "INVTYPE_WEAPON", 2, 7, 40 },
    [16886] = { "Outlaw Sabre", 28, "INVTYPE_WEAPON", 2, 7, 30 },
    [7915] = { "Barbaric Iron Helm", 30, "INVTYPE_HEAD", 4, 3, 20 },
    [6414] = { "Seal of Sylvanas", 20, "INVTYPE_FINGER", 4, 0, 10 },
    [17694] = { "Band of the Fist", 25, "INVTYPE_FINGER", 4, 0, 6 },
    -- on the auction house
    [100] = { "Better Sword", 31, "INVTYPE_WEAPON", 2, 7, 45 },
    [101] = { "Huge Two-Hander", 30, "INVTYPE_2HWEAPON", 2, 1, 90 },
    [102] = { "Weak Two-Hander", 30, "INVTYPE_2HWEAPON", 2, 1, 60 },
    [103] = { "Plate Helm", 40, "INVTYPE_HEAD", 4, 4, 50 },
    [104] = { "Mail Helm", 33, "INVTYPE_HEAD", 4, 3, 26 },
    [105] = { "Wand", 20, "INVTYPE_RANGEDRIGHT", 2, 19, 99 },
    [106] = { "Fine Ring", 30, "INVTYPE_FINGER", 4, 0, 9 },
    [107] = { "Chest", 30, "INVTYPE_CHEST", 4, 3, 30 },
    [108] = { "Old Price Legs", 30, "INVTYPE_LEGS", 4, 3, 30 },
    [109] = { "Level 60 Legs", 60, "INVTYPE_LEGS", 4, 3, 300 },
    [110] = { "Uncached Cloak", 20, "INVTYPE_CLOAK", 4, 1, 12 },
    [111] = { "Linen Cloth", 0, "", 7, 5, 0 },
}
local uncached = { [110] = 2 }   -- answers nil this many times first
local function itemId(link) return tonumber(tostring(link):match("item:(%d+)")) or tonumber(link) end
local function bonusOf(link) return tonumber(tostring(link):match("item:%d+::::::::::::1:(%d+)")) end

C_Item = {
    GetItemInfo = function(link)
        local id = itemId(link)
        local it = ITEMS[id]
        if not it then return "Item " .. tostring(link), link, 2, 1, 0 end
        if (uncached[id] or 0) > 0 then
            uncached[id] = uncached[id] - 1
            return nil
        end
        local name = it[1] .. (bonusOf(link) == 12722 and " of the Bear" or "")
        return name, "|Hitem:" .. id .. "|h[" .. name .. "]|h", 2, 30, it[2], "t", "st", 1, it[3], 1, 1, it[4], it[5], 2
    end,
    GetItemInfoInstant = function(id)
        local it = ITEMS[itemId(id)]
        if not it then return id end
        return id, "t", "st", it[3], 1, it[4], it[5]
    end,
    GetItemQualityColor = function() return 0.1, 1, 0 end,
    RequestLoadItemDataByID = function() end,
}
function debugprofilestop() return 0 end

-- Pawn: two warrior starter scales and one custom scale.
PawnCommon = { Scales = {
    ['"Classic":WARRIOR1'] = { ClassID = 1 }, ['"Classic":WARRIOR2'] = { ClassID = 1 },
    ['"Classic":MAGE1'] = { ClassID = 8 }, ["My tank"] = {},
} }
local pawnCalls = 0
function PawnIsReady() return true end
function PawnGetAllScalesEx()
    return {
        { Name = "My tank", LocalizedName = "My tank", IsProvider = false },
        { Name = '"Classic":MAGE1', LocalizedName = "Mage: Arcane", IsProvider = true },
        { Name = '"Classic":WARRIOR1', LocalizedName = "Warrior: Arms", IsProvider = true },
        { Name = '"Classic":WARRIOR2', LocalizedName = "Warrior: Fury", IsProvider = true },
    }
end
function PawnDoesScaleExist(name) return PawnCommon.Scales[name] ~= nil end
function PawnGetScaleLocalizedName(name) return name == '"Classic":WARRIOR2' and "Warrior: Fury" or name end
function PawnGetProviderScaleName(provider, scale) return '"' .. provider .. '":' .. scale end
function PawnGetItemData(link)
    local it = ITEMS[itemId(link)]
    if not it then return nil end
    return { Link = link, base = it[6], bear = bonusOf(link) == 12722 }
end
function PawnGetSingleValueFromItem(item, scale)
    pawnCalls = pawnCalls + 1
    local v = item.base + (item.bear and 15 or 0)
    if scale == "My tank" then v = v / 2 end
    return v + 5, v   -- enchanted, unenchanted
end

-- Auctionator: prices in copper; day numbers count from SCAN_DAY_0.
local DAY0 = 1577836800
local TODAY = tostring(math.floor((now - DAY0) / 86400))
local OLD = tostring(math.floor((now - DAY0) / 86400) - 9)
Auctionator = {
    Constants = { SCAN_DAY_0 = DAY0 },
    Utilities = { SuffixBonusIDs = { [12722] = 7, [12718] = 5 } },
    Database = { db = {
        ["100"] = { m = 50000, h = { [TODAY] = 50000 } },
        ["101"] = { m = 200000, h = { [TODAY] = 200000 } },
        ["102"] = { m = 1000, h = { [TODAY] = 1000 } },
        ["103"] = { m = 30000, h = { [TODAY] = 30000 } },
        ["104"] = { m = 8000, h = { [TODAY] = 8000 } },
        ["105"] = { m = 100, h = { [TODAY] = 100 } },
        ["106"] = { m = 4000, h = { [TODAY] = 4000 } },
        ["gr:107:7"] = { m = 12000, h = { [TODAY] = 12000 } },
        ["gr:107:99"] = { m = 1, h = { [TODAY] = 1 } },
        ["108"] = { m = 500, h = { [OLD] = 500 } },
        ["109"] = { m = 500, h = { [TODAY] = 500 } },
        ["110"] = { m = 700, h = { [TODAY] = 700 } },
        ["111"] = { m = 20, h = { [TODAY] = 20 } },
        ["p:55"] = { m = 5, h = {} },
        version = 2,
    } },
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

-- A code as the live website produces it (level 31 warrior).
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
other.name = "sabrine vale"
eq(S.Save(other), "saved", "saves another character")
local names = S.List()
eq(names[1], "Tessa Holt", "own character listed first")
eq(names[2], "Sabrine Vale", "then others")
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
slash("sabrine vale")
check(BBsWishListFrame:IsShown(), "/bbwl <name> opens the window")
eq(BBsWishListDB.settings.shoppingFor, "Sabrine Vale", "selected character remembered")
slash("export")
slash("import")
slash("help")
slash("version")
check(#printed > 0, "slash commands print")
S.Delete("Sabrine Vale")
eq(S.Get("Sabrine Vale"), nil, "delete removes the snapshot")
eq(BBsWishListDB.settings.shoppingFor, nil, "delete clears the selection")
fire("GET_ITEM_INFO_RECEIVED", 1, true)

-- Minimap button ------------------------------------------------------------------------

local function near(a, b) return math.abs(a - b) < 0.001 end
local ox, oy = UI.MinimapOffset(0, 80, false)
check(near(ox, 80) and near(oy, 0), "minimap offset at 0 degrees")
ox, oy = UI.MinimapOffset(45, 80, false)
check(near(ox, 56.5685) and near(oy, 56.5685), "minimap offset on a round minimap")
ox, oy = UI.MinimapOffset(45, 80, true)
check(near(ox, 80) and near(oy, 80), "minimap offset on a square minimap goes to the corner")

eq(BBsWishListMinimapButton, nil, "no minimap button before login")
fire("PLAYER_LOGIN")
local mini = BBsWishListMinimapButton
check(mini ~= nil and mini:IsShown(), "minimap button created at login")
eq(mini.point[2], Minimap, "button is anchored to the minimap")
BBsWishListFrame:Hide()
mini.scripts.OnClick(mini, "LeftButton")
check(BBsWishListFrame:IsShown(), "left click opens the window")
mini.scripts.OnClick(mini, "LeftButton")
check(not BBsWishListFrame:IsShown(), "left click again closes it")
mini.scripts.OnClick(mini, "RightButton")
check(BBsWishListFrame:IsShown(), "right click opens the import box")
mini.scripts.OnEnter(mini)
mini.scripts.OnLeave(mini)
-- Drag to straight above the minimap's centre (100, 100): 90 degrees.
mini.scripts.OnDragStart(mini)
mini.scripts.OnUpdate(mini)
mini.scripts.OnDragStop(mini)
eq(BBsWishListDB.settings.minimap.angle, 90, "dragging stores the angle")
eq(mini.scripts.OnUpdate, nil, "dragging stops following the cursor")
check(near(mini.point[4], 0) and mini.point[5] > 0, "button moved to the top of the minimap")
cursorX, cursorY = 0, 100
mini.scripts.OnDragStart(mini)
mini.scripts.OnUpdate(mini)
mini.scripts.OnDragStop(mini)
eq(BBsWishListDB.settings.minimap.angle, 180, "angle is kept within 0 to 360")
slash("minimap")
check(not mini:IsShown() and BBsWishListDB.settings.minimap.hide == true, "/bbwl minimap hides the button")
slash("minimap")
check(mini:IsShown() and BBsWishListDB.settings.minimap.hide == false, "/bbwl minimap shows it again")

-- Scoring rules ------------------------------------------------------------------------

local Sc, P, Pr, F = ns.Scoring, ns.Pawn, ns.Prices, ns.Finder

check(Sc.Usable(1, 31, 4, 3, "INVTYPE_HEAD"), "warrior wears mail")
check(not Sc.Usable(1, 31, 4, 4, "INVTYPE_HEAD"), "no plate before 40")
check(Sc.Usable(1, 40, 4, 4, "INVTYPE_HEAD"), "plate at 40")
check(not Sc.Usable(1, 31, 2, 19, "INVTYPE_RANGEDRIGHT"), "warriors can't use wands")
check(Sc.Usable(8, 31, 4, 1, "INVTYPE_CLOAK") and Sc.Usable(1, 31, 4, 1, "INVTYPE_CLOAK"), "cloaks for everyone")
check(not Sc.Usable(8, 31, 4, 2, "INVTYPE_CHEST"), "mages can't wear leather")
check(Sc.Usable(3, 39, 4, 2, "INVTYPE_CHEST") and not Sc.Usable(3, 39, 4, 3, "INVTYPE_CHEST") and Sc.Usable(3, 40, 4, 3, "INVTYPE_CHEST"), "hunter mail at 40")
check(Sc.Usable(1, 31, 4, 6, "INVTYPE_SHIELD") and not Sc.Usable(4, 31, 4, 6, "INVTYPE_SHIELD"), "shields")
check(not Sc.Usable(1, 19, 2, 7, "INVTYPE_WEAPONOFFHAND") and Sc.Usable(1, 20, 2, 7, "INVTYPE_WEAPONOFFHAND"), "off-hand weapons need dual wield")
check(not Sc.Usable(7, 60, 2, 0, "INVTYPE_WEAPONOFFHAND"), "shamans can't dual wield on Forever")
check(not Sc.Usable(1, 31, 7, 5, ""), "trade goods aren't gear")

local function near(a, b, what) check(math.abs(a - b) < 1e-9, (what or "") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")") end

-- Dual-wielding warrior: main hand 40, off hand 30, helm 20, rings 10 and 6. Total 106.
local dw = Sc.Context(1, 31, {
    [16] = { id = 1, value = 40, equipLoc = "INVTYPE_WEAPON" },
    [17] = { id = 2, value = 30, equipLoc = "INVTYPE_WEAPON" },
    [1] = { id = 3, value = 20, equipLoc = "INVTYPE_HEAD" },
    [11] = { id = 4, value = 10, equipLoc = "INVTYPE_FINGER" },
    [12] = { id = 5, value = 6, equipLoc = "INVTYPE_FINGER" },
})
eq(dw.total, 106, "context total")
local r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_WEAPON", value = 45 })
eq(r.slot, 17, "one-hander replaces the weaker hand"); near(r.gain, 0.5, "gain vs off hand"); near(r.char, 15 / 106, "whole-character gain")
eq(Sc.GainText(r), "+50%", "gain text"); eq(Sc.CharText(r), "+14%", "character text")
eq(Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_WEAPON", value = 30 }), nil, "equal value is not an upgrade")
eq(Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_WEAPON", value = 30.1 }), nil, "under 0.5% is not an upgrade")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_WEAPONMAINHAND", value = 45 })
eq(r.slot, 16, "main-hand-only weapon goes in the main hand"); near(r.gain, 0.125, "gain vs main hand")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_2HWEAPON", value = 90 })
eq(r.slot, 16, "two-hander slot"); check(r.pair, "two-hander replaces the pair"); near(r.gain, 20 / 70, "two-hander vs main hand + off hand")
eq(Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_2HWEAPON", value = 60 }), nil, "two-hander weaker than the pair")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_FINGER", value = 9 })
eq(r.slot, 12, "ring replaces the weaker ring"); near(r.gain, 0.5, "ring gain")
eq(Sc.Compare(dw, { id = 4, equipLoc = "INVTYPE_FINGER", value = 10 }), nil, "an item already worn is skipped")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_CHEST", value = 30 })
eq(r.kind, "empty", "empty slot"); eq(r.gain, nil, "no percentage for an empty slot"); eq(Sc.GainText(r), "empty slot", "empty slot text")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_HEAD", value = 70 })
eq(r.kind, "big", "near-useless item"); eq(Sc.GainText(r), "big upgrade", "big upgrade text")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_TRINKET", value = 4 })
eq(r.slot, 13, "first empty trinket slot"); eq(r.kind, "empty", "empty trinket")
eq(Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_TRINKET", value = 0 }), nil, "worthless item")
r = Sc.Compare(dw, { id = 9, equipLoc = "INVTYPE_SHIELD", value = 33 })
eq(r.slot, 17, "shield goes in the off hand"); near(r.gain, 0.1, "shield vs off-hand weapon")

-- Two-hand warrior.
local th = Sc.Context(1, 31, { [16] = { id = 1, value = 80, equipLoc = "INVTYPE_2HWEAPON" } })
eq(Sc.Compare(th, { id = 9, equipLoc = "INVTYPE_WEAPON", value = 79 }), nil, "one-hander alone can't replace a two-hander")
eq(Sc.Compare(th, { id = 9, equipLoc = "INVTYPE_SHIELD", value = 500 }), nil, "shield with a two-hander")
r = Sc.Compare(th, { id = 9, equipLoc = "INVTYPE_2HWEAPON", value = 100 })
near(r.gain, 0.25, "two-hander vs two-hander"); check(not r.pair, "no pair")

-- One-hand + shield, class that can't dual wield (paladin).
local sh = Sc.Context(2, 31, {
    [16] = { id = 1, value = 40, equipLoc = "INVTYPE_WEAPON" },
    [17] = { id = 2, value = 10, equipLoc = "INVTYPE_SHIELD" },
})
r = Sc.Compare(sh, { id = 9, equipLoc = "INVTYPE_WEAPON", value = 44 })
eq(r.slot, 16, "no dual wield: one-hander only in the main hand"); near(r.gain, 0.1, "vs main hand")
r = Sc.Compare(sh, { id = 9, equipLoc = "INVTYPE_2HWEAPON", value = 60 })
near(r.gain, 0.2, "two-hander vs one-hand + shield")

-- Views and filters.
local rows = {
    { slot = 1, kind = "upgrade", gain = 0.30, char = 0.06, delta = 6, price = 8000, minLevel = 33 },
    { slot = 1, kind = "upgrade", gain = 1.50, char = 0.28, delta = 30, price = 30000, minLevel = 31 },
    { slot = 16, kind = "upgrade", gain = 0.05, char = 0.02, delta = 2, price = 100, minLevel = 30 },
    { slot = 5, kind = "empty", char = 0.10, delta = 10, price = 900000, minLevel = 30 },
}
local v, total = Sc.View(rows, "slot", { level = 31, levelsAhead = 0 })
eq(#v, 3, "best per slot: one row per slot, items above the level left out")
eq(v[1].price, 30000, "biggest gain first"); eq(total, 30000 + 100 + 900000, "total cost")
v = Sc.View(rows, "slot", { level = 31, levelsAhead = 5 })
eq(#v, 3, "levels ahead keeps one row per slot")
v = Sc.View(rows, "value", { level = 31, levelsAhead = 5 })
eq(#v, 4, "best value lists everything"); eq(v[1].price, 100, "cheapest per 1% first")
v = Sc.View(rows, "value", { level = 31, levelsAhead = 5, maxPrice = 10000 })
eq(#v, 2, "max price filter")
v = Sc.View(rows, "value", { level = 31, levelsAhead = 5, minGain = 0.2 })
eq(#v, 3, "min gain filter keeps empty slots")
-- Best value per slot: one row per slot, the cheapest per 1% rather than the biggest.
local vrows = {
    { slot = 1, kind = "upgrade", gain = 0.30, char = 0.06, delta = 6, price = 600, minLevel = 30 },      -- 100c per 1%
    { slot = 1, kind = "upgrade", gain = 1.50, char = 0.28, delta = 30, price = 30000, minLevel = 30 },   -- 1071c per 1%
    { slot = 16, kind = "upgrade", gain = 0.05, char = 0.02, delta = 2, price = 100, minLevel = 30 },     -- 50c per 1%
    { slot = 16, kind = "upgrade", gain = 0.10, char = 0.04, delta = 4, price = 4000, minLevel = 30 },    -- 1000c per 1%
    { slot = 5, kind = "empty", char = 0.10, delta = 10, price = 900000, minLevel = 30 },
}
v, total = Sc.View(vrows, "slotvalue", { level = 31 })
eq(#v, 3, "best value per slot: one row per slot")
eq(v[1].price, 100, "best value per slot: cheapest per 1% first"); eq(v[2].price, 600, "best value per slot: value beats size")
eq(v[3].price, 900000, "best value per slot: only choice for a slot is kept"); eq(total, 900700, "best value per slot: total cost")
v = Sc.View(vrows, "slot", { level = 31 })
eq(v[1].price, 30000, "best per slot still picks the biggest")
v, total = Sc.View(vrows, "slotvalue", { level = 31, budget = 1000 })
eq(#v, 2, "best value per slot with a budget"); eq(total, 700, "best value per slot budget total")
v = Sc.View(vrows, "slotvalue", { level = 31, maxPrice = 500 })
eq(#v, 1, "best value per slot with a max price")
v, total = Sc.View(rows, "slot", { level = 31, levelsAhead = 5, budget = 31000 })
eq(#v, 2, "budget picks what fits"); eq(total, 30100, "budget total")

-- Pawn adapter ---------------------------------------------------------------------------

check(P.Ready(), "Pawn ready")
eq(P.Suggest(1, 2), '"Classic":WARRIOR2', "Fury warrior scale suggested")
eq(P.Suggest(1, 0), '"Classic":WARRIOR1', "no spec: first scale of the class")
eq(P.Suggest(5, 1), nil, "no scale for the class")
eq(#P.Scales(), 4, "all scales listed")
eq(P.Value("item:100", '"Classic":WARRIOR2'), 45, "unenchanted value is used")
eq(P.Value("item:424242", '"Classic":WARRIOR2'), nil, "unreadable item gives nil")

-- Prices -----------------------------------------------------------------------------------

check(Pr.Available(), "Auctionator data available")
local seenItems, bear = 0, nil
Pr.Each(function(id, suffix, price, age)
    seenItems = seenItems + 1
    if id == 107 then bear = { suffix = suffix, price = price, age = age } end
end)
eq(seenItems, 12, "every priced item visited; unknown suffix and pets skipped")
eq(bear.suffix, 12722, "suffix index mapped to its bonus ID"); eq(bear.age, 0, "seen today")
eq(Pr.ParseMoney("5g 20s 10c"), 52010, "money: gold silver copper")
eq(Pr.ParseMoney("50s"), 5000, "money: silver only"); eq(Pr.ParseMoney("75c"), 75, "money: copper only")
eq(Pr.ParseMoney("1G50S"), 15000, "money: no spaces, capitals"); eq(Pr.ParseMoney(" 2 "), 20000, "money: bare number is gold")
eq(Pr.ParseMoney("1.5"), 15000, "money: decimal gold"); eq(Pr.ParseMoney("1.5g"), 15000, "money: decimal with unit")
eq(Pr.ParseMoney("120s"), 12000, "money: more than 99 silver"); eq(Pr.ParseMoney(""), 0, "money: empty is no limit")
eq(Pr.ParseMoney("abc"), nil, "money: words rejected"); eq(Pr.ParseMoney("5g x"), nil, "money: leftovers rejected")
eq(Pr.ParseMoney("5 20"), nil, "money: two bare numbers rejected"); eq(Pr.ParseMoney("-3"), nil, "money: negative rejected")
eq(Pr.MoneyExact(52010), "5g 20s 10c", "exact money"); eq(Pr.MoneyExact(5000), "50s", "exact silver")
eq(Pr.MoneyExact(75), "75c", "exact copper"); eq(Pr.MoneyExact(0), "", "exact zero is blank")
for _, copper in ipairs({ 1, 99, 100, 12345, 990000, 10001 }) do
    eq(Pr.ParseMoney(Pr.MoneyExact(copper)), copper, "money round trip " .. copper)
end
eq(Pr.Money(123456), "12g 34s", "money"); eq(Pr.Money(50000), "5g", "gold only"); eq(Pr.Money(85), "85c", "copper")
eq(S.Link({ id = 107, suffix = 12722 }), "item:107::::::::::::1:12722", "bonus-ID suffix link")
eq(S.Link({ id = 107, suffix = 845 }), "item:107:0:0:0:0:0:845", "classic suffix link")
eq(select(2, S.ParseItemLink("|Hitem:107::::::::31:::1:1:12722|h[x]|h")), 12722, "suffix read from a bonus-ID link")

-- Finder: Tessa Holt, dual-wield Fury warrior -------------------------------------------------

S.Save(live, true)
local events = 0
ns.Listen("FINDER_CHANGED", function() events = events + 1 end)
F.Start("tessa holt")
local st = F.Status()
eq(st.state, "done", "search finished: " .. st.text)
eq(F.Scale(), '"Classic":WARRIOR2', "Fury scale used")
check(events > 0, "progress events fired")
local found = {}
for _, row in ipairs(F.Rows()) do found[row.id] = row end
check(found[100] and found[100].slot == 17, "better sword replaces the off hand")
near(found[100].gain, 0.5, "sword gain")
check(found[101] and found[101].pair, "big two-hander beats the pair")
eq(found[102], nil, "weak two-hander is not an upgrade")
eq(found[103], nil, "plate helm not usable at 31")
check(found[104] and found[104].later and found[104].minLevel == 33, "mail helm is 'for later'")
eq(found[105], nil, "wand not usable by a warrior")
check(found[106] and found[106].slot == 12, "ring vs the weaker ring")
check(found[107] and found[107].name == "Chest of the Bear" and found[107].kind == "empty", "suffix item scored with its suffix")
eq(found[108], nil, "price older than the limit is ignored")
eq(found[109], nil, "items far above the level are skipped")
check(found[110] ~= nil, "item that loads late is retried")
eq(found[111], nil, "non-gear ignored")

local callsBefore = pawnCalls
F.Start("Tessa Holt")
eq(pawnCalls, callsBefore, "values are cached: a second search asks Pawn nothing")

-- Items that load slowly are retried past the usual passes for as long as more keep arriving.
uncached[106], uncached[104], uncached[110] = 3, 5, 7
F.Start("Tessa Holt")
found = {}
for _, row in ipairs(F.Rows()) do found[row.id] = row end
check(found[106] and found[104] and found[110], "slow items are scored while more keep loading")
check(F.Status().text:find("hadn't loaded", 1, true) == nil, "nothing left unloaded")
-- An item that never loads ends the search instead of holding it open.
uncached[110] = 100000
F.Start("Tessa Holt")
eq(F.Status().state, "done", "a search with an item that never loads still finishes")
check(F.Status().text:find("in the scan today", 1, true) ~= nil, "status names the scan: " .. F.Status().text)
check(F.Status().text:find("1 items hadn't loaded", 1, true) ~= nil, "the unloaded item is reported")
check(uncached[110] > 100000 - 10, "and it is not retried forever")
uncached[110] = 0

-- Only the latest scan counts. Auctionator stamps items with the day they were seen.
local scanDay, scanAge = Pr.ScanDay()
eq(scanDay, tonumber(TODAY), "latest scan day"); eq(scanAge, 0, "latest scan is today")
eq(Pr.AgeText(0), "today", "age today"); eq(Pr.AgeText(1), "yesterday", "age yesterday"); eq(Pr.AgeText(4), "4 days ago", "age in days")
-- The last full scan was 9 days ago; today only one item was looked up. The scan is still the old one,
-- and both it and the item seen since are listed.
local realDb = Auctionator.Database.db
local oldScan = {}
for key, data in pairs(realDb) do
    oldScan[key] = type(data) == "table" and { m = data.m, h = data.h and next(data.h) and { [OLD] = data.m } or data.h } or data
end
oldScan["100"].h = { [OLD] = 60000, [TODAY] = 50000 }
Auctionator.Database.db = oldScan
scanDay, scanAge = Pr.ScanDay()
eq(scanDay, tonumber(OLD), "a single lookup today is not taken for a scan"); eq(scanAge, 9, "scan age in days")
F.Start("Tessa Holt")
found = {}
for _, row in ipairs(F.Rows()) do found[row.id] = row end
check(found[100] ~= nil and found[106] ~= nil, "items from the old scan and the item seen since are listed")
check(F.Status().text:find("in the scan 9 days ago", 1, true) ~= nil, "status gives the scan's age: " .. F.Status().text)
-- A new full scan today that no longer has the ring: it sold, so it is gone from the list.
local newScan = {}
for key, data in pairs(oldScan) do
    newScan[key] = type(data) == "table" and { m = data.m, h = data.h and next(data.h) and { [OLD] = data.m, [TODAY] = data.m } or data.h } or data
end
newScan["106"].h = { [OLD] = 4000 }
Auctionator.Database.db = newScan
eq(Pr.ScanDay(), tonumber(TODAY), "a new scan becomes the latest")
F.Start("Tessa Holt")
found = {}
for _, row in ipairs(F.Rows()) do found[row.id] = row end
eq(found[106], nil, "an item missing from the latest scan is not listed")
check(found[100] ~= nil and found[104] ~= nil, "items in the latest scan are listed")
-- No day information at all: nothing can be filtered, so everything priced is used.
local undated = {}
for key, data in pairs(realDb) do undated[key] = type(data) == "table" and { m = data.m } or data end
Auctionator.Database.db = undated
eq(Pr.ScanDay(), nil, "no scan day without history")
F.Start("Tessa Holt")
check(#F.Rows() > 0, "prices without a day are still used")
Auctionator.Database.db = realDb

-- Another scale gives other numbers, remembered per character.
S.Entry("Tessa Holt").scale = "My tank"
F.Start("Tessa Holt")
eq(F.Scale(), "My tank", "the character's chosen scale is used")
check(pawnCalls > callsBefore, "a new scale is valued separately")

F.Start("Nobody Saved")
eq(F.Status().text, "No gear saved for this character yet.", "unknown character")

local savedDb = Auctionator.Database
Auctionator.Database = nil
F.Start("Tessa Holt")
check(F.Status().text:find("can't be read", 1, true) ~= nil, "unreadable Auctionator data is reported")
Auctionator.Database = savedDb

-- The window with results.
S.Entry("Tessa Holt").scale = nil
slash("tessa holt")
F.Start("Tessa Holt")
BBsWishListDB.settings.sort = "value"
ns.Fire("FINDER_CHANGED")
BBsWishListDB.settings.sort = "slotvalue"
ns.Fire("FINDER_CHANGED")
BBsWishListDB.settings.sort = "slot"
ns.Fire("SNAPSHOT_CHANGED")

-- Inspect ----------------------------------------------------------------------------------

local I = ns.Inspect
local target            -- the mock target: { name, surname, guid, class, level, links, ids, canInspect }
local notified, cleared, inCombat = 0, 0, false
local ownName, ownClass, ownLevel, ownLink = UnitName, UnitClass, UnitLevel, GetInventoryItemLink
function UnitExists(unit) return unit == "player" or (unit == "target" and target ~= nil) end
function UnitIsPlayer(unit) return unit == "player" or (target ~= nil and not target.npc) end
function UnitIsUnit(a, b) return a == b or (target ~= nil and target.isMe == true) end
function UnitGUID(unit) if unit == "target" then return target and target.guid end return "Player-me" end
function UnitName(unit) if unit == "target" then return target.name, target.surname end return ownName(unit) end
function UnitClass(unit) if unit == "target" then return "x", "X", target.class end return ownClass(unit) end
function UnitLevel(unit) if unit == "target" then return target.level end return ownLevel(unit) end
function GetInventoryItemLink(unit, slot) if unit == "target" then return target.links[slot] end return ownLink(unit, slot) end
function GetInventoryItemID(unit, slot) if unit == "target" then return target.ids[slot] end end
function CanInspect() return target.canInspect ~= false end
function NotifyInspect() notified = notified + 1 end
function ClearInspectPlayer() cleared = cleared + 1 end
function InCombatLockdown() return inCombat end
Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
local realTraits = C_Traits.GetGroupCurrencyInfo
C_Traits.GetGroupCurrencyInfo = function(config, groups)
    if config ~= -1 then return realTraits(config, groups) end
    return target.talents
end

local ok, msg = I.Start("target")
check(not ok and msg == "Target a player first.", "inspect needs a target: " .. tostring(msg))
target = { npc = true, guid = "Creature-1", name = "Boar" }
ok, msg = I.Start("target")
check(not ok and msg == "Target a player first.", "inspect refuses creatures")

target = {
    name = "Dorna", surname = "Kell", guid = "Player-2", class = 3, level = 24, canInspect = false,
    links = { [1] = "|Hitem:104::::::::24|h[Mail Helm]|h", [16] = "|Hitem:100:1900:::::::24|h[Better Sword]|h" },
    ids = { [1] = 104, [16] = 100 },
    talents = { { traitNodeGroupID = 11371, currencyInfos = { { spent = 15 } } } },
}
ok, msg = I.Start("target")
check(not ok and msg:find("too far away", 1, true), "inspect out of range: " .. tostring(msg))
target.canInspect = true
inCombat = true
ok, msg = I.Start("target")
check(not ok and msg:find("combat", 1, true), "no inspect in combat")
inCombat = false

-- The timeout timer fires at once in the mock: hold timers back to control the order.
local timers = {}
C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
local function runTimers()
    local list = timers
    timers = {}
    for _, fn in ipairs(list) do fn() end
end

local cbOk, cbKey
ok, msg = I.Start("target", function(a, b) cbOk, cbKey = a, b end)
check(ok and msg == "Inspecting Dorna Kell…", "inspect request sent: " .. tostring(msg))
eq(notified, 1, "NotifyInspect called once"); check(I.Busy(), "inspect is busy")
ok, msg = I.Start("target")
check(not ok and msg:find("Still inspecting", 1, true), "a second inspect waits for the first")
fire("INSPECT_READY", "Player-999")
check(I.Busy(), "an answer for someone else is ignored")
fire("INSPECT_READY", "Player-2")
check(not I.Busy() and cbOk == true and cbKey == "Dorna Kell", "inspect finished")
local dorna = S.Get("dorna kell")
check(dorna ~= nil, "inspected character saved")
eq(dorna.source, "i", "source is inspect"); eq(dorna.class, 3, "inspected class"); eq(dorna.level, 24, "inspected level")
eq(dorna.spec, 2, "inspected spec from talents"); eq(dorna.talents, "0/15/0", "inspected talent points")
eq(dorna.slots[16].id, 100, "inspected main hand"); eq(dorna.slots[16].enchant, 1900, "inspected enchant")
eq(dorna.slots[1].id, 104, "inspected head")
check(cleared >= 1, "inspect data released")
runTimers()
check(S.Get("Dorna Kell") == dorna, "the timeout does nothing after a finished inspect")
check(Code.Decode(Code.Encode(dorna)) ~= nil, "an inspected snapshot makes a valid import code")

-- Links that arrive late are waited for; talents the game doesn't give keep the saved spec.
target.talents = nil
target.links = { [1] = target.links[1] }
target.ids[17] = 106
I.Start("target")
fire("INSPECT_READY", "Player-2")
check(I.Busy(), "inspect waits for a missing item link")
target.links[17] = "|Hitem:106::::::::24|h[Fine Ring]|h"
target.links[16] = "|Hitem:100::::::::24|h[Better Sword]|h"
runTimers()
dorna = S.Get("Dorna Kell")
check(not I.Busy() and dorna.slots[17] and dorna.slots[17].id == 106, "late item link picked up")
eq(dorna.spec, 2, "spec kept when inspect gives no talents")

-- Target changes before the answer; and no answer at all.
I.Start("target")
target.guid = "Player-3"
fire("INSPECT_READY", "Player-2")
check(not I.Busy(), "inspect stops when the target changes")
target.guid = "Player-2"
ok = I.Start("target")
runTimers()
check(ok and not I.Busy(), "inspect gives up when the game doesn't answer")

-- Inspecting yourself just reads your own gear.
target = { isMe = true, guid = "Player-me", name = "Tessa", surname = "Holt" }
local before = notified
ok, msg = I.Start("target")
check(ok and msg == "Your gear was read again." and notified == before, "inspecting yourself reads your own gear")

-- The window button and the slash command.
target = {
    name = "Dorna", surname = "Kell", guid = "Player-2", class = 3, level = 25,
    links = { [1] = "|Hitem:104::::::::24|h[Mail Helm]|h" }, ids = { [1] = 104 },
}
slash("inspect")
fire("INSPECT_READY", "Player-2")
eq(S.Get("Dorna Kell").level, 25, "/bbwl inspect saves the target")
eq(BBsWishListDB.settings.shoppingFor, "Dorna Kell", "and opens the window on them")
C_Timer.After = function(_, fn) fn() end

print(string.format("%d checks, %d failed", checks, failures))
return failures
