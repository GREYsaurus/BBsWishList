-- BB's Wish List: namespace, events, saved variables and the slash command.
local ADDON, ns = ...

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"
if ns.VERSION:find("@", 1, true) then ns.VERSION = "dev" end

ns.ACCENT_HEX = "c79bf2"
ns.SITE = "greysaurus.github.io/BBsWishList"
local PREFIX = "|cff" .. ns.ACCENT_HEX .. "BB's Wish List|r: "

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end

-- Events ---------------------------------------------------------------------

local frame = CreateFrame("Frame")
ns.eventFrame = frame
local handlers = {}

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        -- pcall: registering an event this client doesn't have must not break loading
        if not pcall(frame.RegisterEvent, frame, event) then return end
    end
    table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

-- Internal callbacks: ns.Listen("SNAPSHOT_CHANGED", fn) / ns.Fire("SNAPSHOT_CHANGED", key)
local listeners = {}

function ns.Listen(what, fn)
    listeners[what] = listeners[what] or {}
    table.insert(listeners[what], fn)
end

function ns.Fire(what, ...)
    local list = listeners[what]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then geterrorhandler()(err) end
    end
end

-- Saved variables ------------------------------------------------------------

ns.SCHEMA = 1

local DEFAULTS = {
    schema = 1,
    characters = {},   -- ["First Surname"] = { snapshot = {...}, scale = "..." }
    settings = {
        shoppingFor = nil,          -- character the window opens on
        levelsAhead = 0,            -- include items up to N levels above the character
        sort = "slot",              -- "slot" (biggest per slot), "slotvalue" (best value per slot), "value" (all, cheapest per 1%)
        maxPrice = 0,               -- copper per item, 0 = no limit
        budget = 0,                 -- copper for the whole set, 0 = no limit
        minGain = 0,                -- percent vs. the replaced item, 0 = any
        sync = "friends",           -- "friends" (friends and guild), "all", "none"
        minimap = { angle = 215, hide = false },
    },
    window = {},
}

local function fill(t, defaults)
    for k, v in pairs(defaults) do
        if t[k] == nil then
            t[k] = type(v) == "table" and fill({}, v) or v
        elseif type(v) == "table" and type(t[k]) == "table" and next(v) ~= nil then
            fill(t[k], v)
        end
    end
    return t
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    if type(BBsWishListDB) ~= "table" then BBsWishListDB = {} end
    if type(BBsWishListCharDB) ~= "table" then BBsWishListCharDB = {} end
    ns.db = fill(BBsWishListDB, DEFAULTS)
    ns.cdb = BBsWishListCharDB
    ns.db.schema = ns.SCHEMA
end)

-- Slash command --------------------------------------------------------------

SLASH_BBSWISHLIST1 = "/bbwl"
SLASH_BBSWISHLIST2 = "/wishlist"
local HELP = {
    "/bbwl: open or close the window",
    "/bbwl <name>: open the window on a saved character",
    "/bbwl import: paste an import code or /simc text",
    "/bbwl export: an import code for the character you are playing",
    "/bbwl inspect: save the gear of the player you are targeting",
    "/bbwl minimap: show or hide the minimap button",
    "/bbwl version",
}

SlashCmdList.BBSWISHLIST = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    local lower = cmd:lower()
    if lower == "" then
        ns.UI.Toggle()
    elseif lower == "help" or lower == "?" then
        for i = 1, #HELP do ns.Print(HELP[i]) end
    elseif lower == "version" then
        ns.Print("version " .. ns.VERSION)
    elseif lower == "import" then
        ns.UI.ShowImport()
    elseif lower == "export" then
        ns.UI.ShowExport()
    elseif lower == "inspect" then
        ns.UI.InspectTarget()
    elseif lower == "minimap" then
        local shown = ns.UI.ToggleMinimapButton()
        ns.Print(shown and "minimap button shown." or "minimap button hidden. /bbwl minimap brings it back.")
    else
        ns.UI.Open(cmd .. (rest ~= "" and (" " .. rest) or ""))
    end
end
