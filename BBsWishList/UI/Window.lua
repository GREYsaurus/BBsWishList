-- BB's Wish List: the main window. Type a name or pick a saved character on the left.
-- The right side shows their cheap upgrades (from Auctionator's scans) or their saved gear,
-- with Import / Export / Refresh.
local _, ns = ...
local C, Code, S = ns.C, ns.Code, ns.Snapshots
local Sc, P, Pr, F = ns.Scoring, ns.Pawn, ns.Prices, ns.Finder
local UI = ns.UI
local W = UI.W
local T = W.C

local WIDTH, HEIGHT, SIDE = 860, 540, 180
local MAX_NAMES = 20
local UP_ROWS = 14
local SLOT_NAMES = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
    [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket",
    [15] = "Back", [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged",
}

local frame, selected
local view = "upgrades"   -- or "gear"
local shown = {}          -- the upgrade rows currently listed
local offset = 0

local function classColor(classId)
    local class = Code.CLASSES[classId]
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class.file]
    if c then return { c.r, c.g, c.b } end
    return T.text
end

local function qualityColor(quality)
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(quality or 1)
        if r then return r, g, b end
    end
    return 1, 1, 1
end

local function showItemTooltip(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(self.link)
    GameTooltip:Show()
end

local function hideTooltip()
    GameTooltip:Hide()
end

-- Paste / copy panel ---------------------------------------------------------------

local function buildPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", SIDE + 1, -29)
    p:SetPoint("BOTTOMRIGHT", -1, 1)
    p:SetFrameLevel(parent:GetFrameLevel() + 20)
    p:EnableMouse(true)
    W.Fill(p, { T.bg[1], T.bg[2], T.bg[3], 1 })
    p:Hide()

    p.title = W.FS(p, 15, T.accent, W.FONT_HEAD)
    p.title:SetPoint("TOPLEFT", 14, -12)
    p.help = W.FS(p, 12, T.muted)
    p.help:SetPoint("TOPLEFT", 14, -34)
    p.help:SetPoint("RIGHT", -14, 0)
    p.help:SetWordWrap(true)
    p.help:SetJustifyV("TOP")

    local holder = CreateFrame("Frame", nil, p)
    holder:SetPoint("TOPLEFT", 14, -76)
    holder:SetPoint("BOTTOMRIGHT", -14, 70)
    W.Fill(holder, T.field)
    W.Border(holder)

    local scroll = CreateFrame("ScrollFrame", nil, holder)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -6, 6)
    scroll:EnableMouseWheel(true)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(W.FONT, 12, "")
    box:SetTextColor(T.text[1], T.text[2], T.text[3])
    box:SetMaxLetters(20000)
    box:SetWidth(WIDTH - SIDE - 46)
    scroll:SetScrollChild(box)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, box:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 30)))
    end)
    scroll:SetScript("OnMouseDown", function() box:SetFocus() end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() box:SetFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    p.box = box

    p.status = W.FS(p, 12, T.muted)
    p.status:SetPoint("BOTTOMLEFT", 14, 42)
    p.status:SetPoint("RIGHT", -14, 0)
    p.status:SetWordWrap(true)

    p.ok = W.Button(p, "Import", 90, 24)
    p.ok:SetPoint("BOTTOMLEFT", 14, 12)
    p.cancel = W.Button(p, "Close", 70, 24)
    p.cancel:SetPoint("LEFT", p.ok, "RIGHT", 8, 0)
    p.cancel:SetScript("OnClick", function() p:Hide() end)
    return p
end

local function setStatus(panel, text, color)
    color = color or T.muted
    panel.status:SetText(text or "")
    panel.status:SetTextColor(color[1], color[2], color[3])
end

local function doImport(panel, force)
    local snapshot, err = Code.Read(panel.box:GetText(), time())
    if not snapshot then
        setStatus(panel, Code.ERRORS[err] or "Couldn't read that.", T.bad)
        return
    end
    if not snapshot.name or snapshot.name == "" then
        setStatus(panel, "That text has no character name.", T.bad)
        return
    end
    local result, key = S.Save(snapshot, force)
    if result == "older" then
        setStatus(panel, "The gear already saved for " .. key .. " is newer than this code. Press Import again to replace it anyway.", T.bad)
        panel.forceNext = true
        return
    end
    panel.forceNext = nil
    panel:Hide()
    UI.Select(key)
    ns.Print("Saved " .. key .. " (" .. S.AgeText(snapshot) .. ").")
end

function UI.ShowImport()
    UI.Show()
    local p = frame.panel
    p.title:SetText("Import a character")
    p.help:SetText("Get a code at " .. W.Hex(T.accent) .. ns.SITE .. "|r, or from someone's /bbwl export, and paste it here with Ctrl+V. /simc text works too.")
    p.box:SetText("")
    p.ok:Show()
    p.ok:SetScript("OnClick", function() doImport(p, p.forceNext) end)
    p.box:SetScript("OnTextChanged", function() p.forceNext = nil end)
    setStatus(p, "")
    p.forceNext = nil
    p:Show()
    p.box:SetFocus()
end

function UI.ShowExport()
    local code, snapshot = S.ExportSelf()
    if not code then
        ns.Print("Your character isn't ready yet. Try again in a moment.")
        return
    end
    UI.Show()
    local p = frame.panel
    p.title:SetText("Export " .. snapshot.name)
    p.help:SetText("Press Ctrl+C to copy this code, then send it to whoever is shopping for you. They paste it with /bbwl import.")
    p.ok:Hide()
    p.box:SetScript("OnTextChanged", function(self, user)
        if user then
            self:SetText(code)
            self:HighlightText()
        end
    end)
    p.box:SetText(code)
    setStatus(p, "Level " .. snapshot.level .. " " .. Code.CLASSES[snapshot.class].name .. ", " .. S.SpecText(snapshot) .. ".")
    p:Show()
    p.box:SetFocus()
    p.box:HighlightText()
end

-- Scale menu -------------------------------------------------------------------------

local menu

local function showScaleMenu(anchor)
    local entry, key = S.Entry(selected)
    if not entry or not entry.snapshot then return end
    if not menu then
        menu = CreateFrame("Frame", nil, frame)
        menu:SetFrameStrata("DIALOG")
        menu:EnableMouse(true)
        W.Fill(menu, { 0.07, 0.065, 0.085, 0.98 })
        W.Border(menu, { T.accent[1], T.accent[2], T.accent[3], 0.5 })
        menu.items = {}
    end
    if menu:IsShown() and menu.owner == key then
        menu:Hide()
        return
    end
    -- Scales made for this class, then your own custom scales.
    local list, current = {}, P.ScaleFor(entry)
    for _, s in ipairs(P.Scales()) do
        if s.class == entry.snapshot.class and s.provider then list[#list + 1] = s end
    end
    for _, s in ipairs(P.Scales()) do
        if not s.provider then list[#list + 1] = s end
    end
    for i = 1, math.max(#list, #menu.items) do
        local b = menu.items[i]
        if not b and list[i] then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(20)
            b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
            b:SetPoint("RIGHT", -1, 0)
            W.Fill(b, T.hover, "HIGHLIGHT")
            b.label = W.FS(b, 12, T.text)
            b.label:SetPoint("LEFT", 8, 0)
            b.label:SetPoint("RIGHT", -8, 0)
            b:SetScript("OnClick", function(self)
                menu:Hide()
                local e = S.Entry(menu.owner)
                if e then
                    e.scale = self.scale
                    F.Start(menu.owner)
                end
            end)
            menu.items[i] = b
        end
        if b then
            local s = list[i]
            b:SetShown(s ~= nil)
            if s then
                b.scale = s.name
                b.label:SetText((s.provider and "" or "Custom: ") .. s.label)
                local c = s.name == current and T.accent or T.text
                b.label:SetTextColor(c[1], c[2], c[3])
            end
        end
    end
    if #list == 0 then return end
    menu.owner = key
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:SetSize(anchor:GetWidth(), #list * 20 + 2)
    menu:Show()
end

-- Upgrades view ----------------------------------------------------------------------

local function filters(snapshot)
    local st = ns.db.settings
    return {
        maxPrice = st.maxPrice > 0 and st.maxPrice or nil,
        budget = st.budget > 0 and st.budget or nil,
        minGain = st.minGain > 0 and st.minGain / 100 or nil,
        level = snapshot.level,
        levelsAhead = st.levelsAhead,
    }
end

local SORT_LABEL = { slot = "Best per slot", slotvalue = "Best value per slot", value = "Best value" }
local SORT_NEXT = { slot = "slotvalue", slotvalue = "value", value = "slot" }

local function refreshUpgrades()
    local u = frame.detail.up
    local entry, key = S.Entry(selected)
    local snapshot = entry and entry.snapshot
    for i = 1, UP_ROWS do u.rows[i]:Hide() end
    u.total:SetText("")
    if not snapshot then
        u.scale.label:SetText("No scale")
        u.status:SetText("")
        return
    end

    local scale = P.ScaleFor(entry)
    u.scale.label:SetText(scale and ("Pawn: " .. P.Label(scale)) or (P.Ready() and "Pick a scale" or "Pawn isn't loaded"))
    u.sort.label:SetText(SORT_LABEL[ns.db.settings.sort] or SORT_LABEL.slot)

    local status = F.Status()
    if F.Key() ~= key then
        shown = {}
        u.status:SetText("Press Find upgrades to search Auctionator's prices for " .. key .. ".")
        return
    end

    local total
    shown, total = Sc.View(F.Rows(), ns.db.settings.sort, filters(snapshot))
    offset = math.max(0, math.min(offset, #shown - UP_ROWS))
    for i = 1, UP_ROWS do
        local r = shown[i + offset]
        local row = u.rows[i]
        if r then
            row.link = r.link
            row.slot:SetText(SLOT_NAMES[r.slot] .. (r.pair and " (2H)" or ""))
            row.item:SetText(r.name .. (r.later and (W.Hex(T.muted) .. "  for later, level " .. r.minLevel .. "|r") or ""))
            row.item:SetTextColor(qualityColor(r.quality))
            row.gain:SetText(Sc.GainText(r))
            row.char:SetText(Sc.CharText(r))
            row.price:SetText(Pr.Money(r.price))
            row.source:SetText(r.source == "ah" and "AH" or (r.sourceLabel or ""))
            row:Show()
        end
    end

    local text = status.text
    if status.state == "done" and #F.Rows() > 0 then
        text = #shown .. " shown  ·  " .. text
    end
    u.status:SetText(text)
    if total > 0 then
        u.total:SetText("Total " .. W.Hex(T.text) .. Pr.Money(total) .. "|r")
    end
end

-- parse (optional) turns the typed text into a number; nil from it keeps the old value.
local function numberBox(parent, label, x, y, width, get, apply, parse)
    local text = W.FS(parent, 11, T.muted)
    text:SetPoint("TOPLEFT", x, y - 5)
    text:SetText(label)
    local box = W.Input(parent, width, 20, "")
    box:SetPoint("LEFT", text, "RIGHT", 6, 0)
    box:SetMaxLetters(parse and 16 or 7)
    local function commit(self)
        local n
        if parse then n = parse(self:GetText()) else n = tonumber(self:GetText()) or 0 end
        if n then apply(n > 0 and n or 0) end
        self:SetText(get())
        offset = 0
        refreshUpgrades()
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:HookScript("OnEditFocusLost", commit)
    box.Reload = function(self) self:SetText(get()) end
    box:Reload()
    return box, text
end

local function buildUpgrades(d)
    local u = CreateFrame("Frame", nil, d)
    u:SetPoint("TOPLEFT", 0, -134)
    u:SetPoint("BOTTOMRIGHT")
    local st = ns.db.settings

    local scaleText = W.FS(u, 11, T.muted)
    scaleText:SetPoint("TOPLEFT", 14, -5)
    scaleText:SetText("Scale")
    u.scale = W.Button(u, "", 250, 20)
    u.scale:SetPoint("LEFT", scaleText, "RIGHT", 6, 0)
    u.scale.tip = "The Pawn scale used to value items for this character. Remembered per character."
    u.scale:SetScript("OnClick", function(self) showScaleMenu(self) end)

    u.sort = W.Button(u, "", 130, 20)
    u.sort:SetPoint("LEFT", u.scale, "RIGHT", 10, 0)
    u.sort.tip = "Click to switch. Best per slot: the biggest upgrade for each slot. Best value per slot: the cheapest upgrade per 1% gain for each slot. Best value: every upgrade, cheapest per 1% gain first."
    u.sort:SetScript("OnClick", function()
        st.sort = SORT_NEXT[st.sort] or "slot"
        offset = 0
        refreshUpgrades()
    end)

    u.find = W.Button(u, "Find upgrades", 110, 20)
    u.find:SetPoint("TOPRIGHT", -14, 0)
    u.find.tip = "Search what was for sale in your latest Auctionator scan. Nothing is scanned or bought."
    u.find:SetScript("OnClick", function()
        if selected then
            offset = 0
            F.Start(selected)
        end
    end)

    local function blank(v) return v > 0 and tostring(v) or "" end
    local y = -30
    -- Money boxes take gold, silver and copper ("5g 20s", "50s", "75c"); a bare number is gold.
    local a, la = numberBox(u, "Max price", 14, y, 74,
        function() return Pr.MoneyExact(st.maxPrice) end, function(n) st.maxPrice = n end, Pr.ParseMoney)
    local b, lb = numberBox(u, "Budget", 0, 0, 74,
        function() return Pr.MoneyExact(st.budget) end, function(n) st.budget = n end, Pr.ParseMoney)
    lb:ClearAllPoints(); lb:SetPoint("LEFT", a, "RIGHT", 10, 0)
    a.hint:SetText("no limit"); b.hint:SetText("no limit")
    local c, lc = numberBox(u, "Min gain %", 0, 0, 40,
        function() return blank(st.minGain) end, function(n) st.minGain = n end)
    lc:ClearAllPoints(); lc:SetPoint("LEFT", b, "RIGHT", 10, 0)
    local e, le = numberBox(u, "Levels ahead", 0, 0, 34,
        function() return blank(st.levelsAhead) end, function(n) st.levelsAhead = math.min(F.MAX_AHEAD, math.floor(n)) end)
    le:ClearAllPoints(); le:SetPoint("LEFT", c, "RIGHT", 10, 0)

    -- Columns: slot | item | vs. worn | character | price | source
    local cols = { slot = 14, item = 96, gain = -216, char = -144, price = -62, source = -22 }
    local function header(text, key, right)
        local h = W.FS(u, 10, T.dim)
        if right then
            h:SetPoint("TOPRIGHT", cols[key], -60)
            h:SetJustifyH("RIGHT")
        else
            h:SetPoint("TOPLEFT", cols[key], -60)
        end
        h:SetText(text)
    end
    header("SLOT", "slot"); header("ITEM", "item")
    header("VS. WORN", "gain", true); header("CHARACTER", "char", true)
    header("PRICE", "price", true); header("FROM", "source", true)

    u.rows = {}
    for i = 1, UP_ROWS do
        local row = CreateFrame("Button", nil, u)
        row:SetHeight(20)
        row:SetPoint("TOPLEFT", 10, -74 - (i - 1) * 21)
        row:SetPoint("RIGHT", -10, 0)
        W.Fill(row, T.hover, "HIGHLIGHT")
        row.slot = W.FS(row, 12, T.muted)
        row.slot:SetPoint("LEFT", 4, 0)
        row.item = W.FS(row, 12, T.text)
        row.item:SetPoint("LEFT", 86, 0)
        row.item:SetPoint("RIGHT", -286, 0)
        local function right(key, color)
            local fs = W.FS(row, 12, color)
            fs:SetPoint("RIGHT", cols[key] + 10, 0)
            fs:SetJustifyH("RIGHT")
            return fs
        end
        row.gain = right("gain", T.good)
        row.char = right("char", T.good)
        row.price = right("price", T.text)
        row.source = right("source", T.muted)
        row:SetScript("OnEnter", showItemTooltip)
        row:SetScript("OnLeave", hideTooltip)
        row:SetScript("OnClick", function(self)
            -- Shift-click puts the item's link in the chat box (or the auction house search box).
            if self.link and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                local _, link = C.GetItemInfo(self.link)
                if link then ChatEdit_InsertLink(link) end
            end
        end)
        row:Hide()
        u.rows[i] = row
    end
    u:EnableMouseWheel(true)
    u:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, math.min(offset - delta * 3, #shown - UP_ROWS))
        refreshUpgrades()
    end)

    u.status = W.FS(u, 11, T.muted)
    u.status:SetPoint("BOTTOMLEFT", 14, 10)
    u.status:SetPoint("RIGHT", -140, 0)
    u.total = W.FS(u, 12, T.muted)
    u.total:SetPoint("BOTTOMRIGHT", -14, 10)
    u.total:SetJustifyH("RIGHT")
    return u
end

-- Gear view ----------------------------------------------------------------------------

local function refreshGear(snapshot)
    local g = frame.detail.gear
    for i = 1, #g.rows do g.rows[i]:Hide() end
    if not snapshot then return end
    local n = 0
    for _, slot in ipairs(Code.SLOTS) do
        local it = snapshot.slots[slot]
        if it then
            n = n + 1
            local row = g.rows[n]
            row.slot:SetText(SLOT_NAMES[slot])
            local link = S.Link(it)
            local name, _, quality = C.GetItemInfo(link)
            if name then
                row.item:SetText(name .. ((it.enchant or 0) > 0 and (W.Hex(T.muted) .. "  enchanted|r") or ""))
                row.item:SetTextColor(qualityColor(quality))
            else
                row.item:SetText("Item " .. it.id .. " (loading)")
                row.item:SetTextColor(T.muted[1], T.muted[2], T.muted[3])
                if C.RequestItem then C.RequestItem(it.id) end
            end
            row.link = link
            row:Show()
        end
    end
end

local function buildGear(d)
    local g = CreateFrame("Frame", nil, d)
    g:SetPoint("TOPLEFT", 0, -134)
    g:SetPoint("BOTTOMRIGHT")
    g.rows = {}
    for i = 1, #Code.SLOTS do
        local row = CreateFrame("Button", nil, g)
        row:SetHeight(20)
        row:SetPoint("TOPLEFT", 10, -4 - (i - 1) * 21)
        row:SetPoint("RIGHT", -10, 0)
        W.Fill(row, T.hover, "HIGHLIGHT")
        row.slot = W.FS(row, 12, T.muted)
        row.slot:SetPoint("LEFT", 4, 0)
        row.item = W.FS(row, 12, T.text)
        row.item:SetPoint("LEFT", 86, 0)
        row.item:SetPoint("RIGHT", -4, 0)
        row:SetScript("OnEnter", showItemTooltip)
        row:SetScript("OnLeave", hideTooltip)
        row:Hide()
        g.rows[i] = row
    end
    return g
end

-- Detail (right side) --------------------------------------------------------------

local function refreshDetail()
    local d = frame.detail
    local snapshot = selected and S.Get(selected)
    local me = C.PlayerKey()
    local isMe = selected ~= nil and S.Find(selected) == me

    d.export:SetShown(isMe or selected == nil)
    d.forget:SetShown(snapshot ~= nil and not isMe)
    d.refresh:SetShown(selected ~= nil)
    d.tabUp:SetShown(snapshot ~= nil)
    d.tabGear:SetShown(snapshot ~= nil)
    d.up:SetShown(snapshot ~= nil and view == "upgrades")
    d.gear:SetShown(snapshot ~= nil and view == "gear")
    if menu and (not snapshot or view ~= "upgrades") then menu:Hide() end

    if not selected then
        d.name:SetText("BB's Wish List")
        d.name:SetTextColor(T.text[1], T.text[2], T.text[3])
        d.line:SetText("Type a character's name on the left, or pick a saved one.")
        d.age:SetText("")
        return
    end
    if not snapshot then
        d.name:SetText(selected)
        d.name:SetTextColor(T.text[1], T.text[2], T.text[3])
        d.line:SetText("No gear saved for this character yet.")
        d.age:SetText("Target them and press Inspect target, or press Import and paste a code from " .. ns.SITE)
        return
    end

    local class = Code.CLASSES[snapshot.class]
    local color = classColor(snapshot.class)
    d.name:SetText(snapshot.name)
    d.name:SetTextColor(color[1], color[2], color[3])
    d.line:SetText("Level " .. snapshot.level .. " " .. class.name .. "  ·  " .. S.SpecText(snapshot))
    d.age:SetText(S.AgeText(snapshot) .. "  ·  from " .. (S.SOURCE_NAMES[snapshot.source] or "import"))

    local on, off = T.accent, T.muted
    local a, b = view == "upgrades" and on or off, view == "gear" and on or off
    d.tabUp.label:SetTextColor(a[1], a[2], a[3])
    d.tabGear.label:SetTextColor(b[1], b[2], b[3])

    if view == "gear" then refreshGear(snapshot) else refreshUpgrades() end
end

local function buildDetail(parent)
    local d = CreateFrame("Frame", nil, parent)
    d:SetPoint("TOPLEFT", SIDE + 1, -29)
    d:SetPoint("BOTTOMRIGHT", -1, 1)

    d.name = W.FS(d, 17, T.text, W.FONT_HEAD)
    d.name:SetPoint("TOPLEFT", 14, -12)
    d.line = W.FS(d, 12, T.text)
    d.line:SetPoint("TOPLEFT", 14, -36)
    d.line:SetPoint("RIGHT", -14, 0)
    d.age = W.FS(d, 12, T.muted)
    d.age:SetPoint("TOPLEFT", 14, -52)
    d.age:SetPoint("RIGHT", -14, 0)

    d.import = W.Button(d, "Import", 70, 22)
    d.import:SetPoint("TOPLEFT", 14, -76)
    d.import.tip = "Paste an import code from the website, or /simc text."
    d.import:SetScript("OnClick", UI.ShowImport)

    d.inspect = W.Button(d, "Inspect target", 100, 22)
    d.inspect:SetPoint("LEFT", d.import, "RIGHT", 6, 0)
    d.inspect.tip = "Save the gear of the player you are targeting. They have to be close by."
    d.inspect:SetScript("OnClick", UI.InspectTarget)

    d.refresh = W.Button(d, "Refresh", 70, 22)
    d.refresh:SetPoint("LEFT", d.inspect, "RIGHT", 6, 0)
    d.refresh.tip = "Your own character: read your gear again. Someone else: inspect them if they are your target, otherwise paste a new code."
    d.refresh:SetScript("OnClick", function()
        local key = selected and S.Find(selected)
        if key and key == C.PlayerKey() then
            S.RefreshSelf()
            ns.Print("Your gear was read again.")
        elseif key and UnitExists and UnitExists("target") and C.UnitKey("target") == key then
            UI.InspectTarget()
        else
            UI.ShowImport()
        end
    end)

    d.export = W.Button(d, "Export", 70, 22)
    d.export:SetPoint("LEFT", d.refresh, "RIGHT", 6, 0)
    d.export.tip = "Make an import code from the character you are playing."
    d.export:SetScript("OnClick", UI.ShowExport)

    d.forget = W.Button(d, "Forget", 70, 22)
    d.forget:SetPoint("TOPRIGHT", -14, -76)
    d.forget.tip = "Remove this character's saved gear. Click twice."
    d.forget:SetScript("OnClick", function(self)
        if self.armed == selected then
            self.armed = nil
            self.label:SetText("Forget")
            local name = selected
            selected = nil
            S.Delete(name)
            UI.Refresh()
        else
            self.armed = selected
            self.label:SetText("Sure?")
        end
    end)

    d.tabUp = W.Button(d, "Upgrades", 80, 20)
    d.tabUp:SetPoint("TOPLEFT", 14, -106)
    d.tabUp:SetScript("OnClick", function() view = "upgrades"; UI.Refresh() end)
    d.tabGear = W.Button(d, "Gear", 60, 20)
    d.tabGear:SetPoint("LEFT", d.tabUp, "RIGHT", 6, 0)
    d.tabGear:SetScript("OnClick", function() view = "gear"; UI.Refresh() end)

    d.up = buildUpgrades(d)
    d.gear = buildGear(d)
    return d
end

-- Sidebar (left side) ------------------------------------------------------------------

local function refreshSidebar()
    local side = frame.side
    local names = S.List()
    local me = C.PlayerKey()
    local current = selected and S.Find(selected)
    for i = 1, MAX_NAMES do
        local b = side.names[i]
        local name = names[i]
        if name then
            local snapshot = S.Get(name)
            local color = classColor(snapshot.class)
            b.name = name
            b.label:SetText(name .. (name == me and "  (you)" or ""))
            b.label:SetTextColor(color[1], color[2], color[3])
            b.mark:SetShown(name == current)
            b:Show()
        else
            b:Hide()
        end
    end
    side.empty:SetShown(#names == 0)
    side.more:SetShown(#names > MAX_NAMES)
end

local function buildSidebar(parent)
    local side = CreateFrame("Frame", nil, parent)
    side:SetPoint("TOPLEFT", 1, -29)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDE)
    W.Fill(side, T.bar)
    local rule = side:CreateTexture(nil, "BORDER")
    rule:SetColorTexture(T.border[1], T.border[2], T.border[3], T.border[4])
    rule:SetPoint("TOPRIGHT"); rule:SetPoint("BOTTOMRIGHT"); rule:SetWidth(1)

    side.input = W.Input(side, SIDE - 20, 24, "Type a name")
    side.input:SetPoint("TOPLEFT", 10, -12)
    side.input:SetScript("OnEnterPressed", function(self)
        local name = S.CleanName(self:GetText())
        self:ClearFocus()
        if name ~= "" then
            self:SetText("")
            UI.Select(name)
        end
    end)

    local head = W.FS(side, 10, T.dim)
    head:SetPoint("TOPLEFT", 12, -46)
    head:SetText("SAVED CHARACTERS")

    side.names = {}
    for i = 1, MAX_NAMES do
        local b = CreateFrame("Button", nil, side)
        b:SetHeight(20)
        b:SetPoint("TOPLEFT", 4, -60 - (i - 1) * 21)
        b:SetPoint("RIGHT", -5, 0)
        W.Fill(b, T.hover, "HIGHLIGHT")
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 1)
        b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:SetWidth(3)
        b.label = W.FS(b, 12, T.text)
        b.label:SetPoint("LEFT", 9, 0)
        b.label:SetPoint("RIGHT", -4, 0)
        b:SetScript("OnClick", function(self) UI.Select(self.name) end)
        b:Hide()
        side.names[i] = b
    end

    side.empty = W.FS(side, 12, T.muted)
    side.empty:SetPoint("TOPLEFT", 12, -64)
    side.empty:SetPoint("RIGHT", -10, 0)
    side.empty:SetWordWrap(true)
    side.empty:SetText("None yet. Press Import to add one.")

    side.more = W.FS(side, 11, T.dim)
    side.more:SetPoint("BOTTOMLEFT", 12, 8)
    side.more:SetText("More are saved: type the name.")
    return side
end

-- Window ---------------------------------------------------------------------------------

local function build()
    local f = CreateFrame("Frame", "BBsWishListFrame", UIParent)
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    W.Fill(f, T.bg)
    W.Border(f)
    f:Hide()
    tinsert(UISpecialFrames, "BBsWishListFrame")

    local pos = ns.db.window
    if pos.point then
        f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else
        f:SetPoint("CENTER")
    end

    local title = CreateFrame("Frame", nil, f)
    title:SetPoint("TOPLEFT", 1, -1)
    title:SetPoint("TOPRIGHT", -1, -1)
    title:SetHeight(28)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function() f:StartMoving() end)
    title:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint(1)
        pos.point, pos.relPoint, pos.x, pos.y = point, relPoint, x, y
    end)
    W.Fill(title, T.bar)
    local text = W.FS(title, 14, T.accent)
    text:SetPoint("LEFT", 10, 0)
    text:SetText("BB's Wish List")
    local version = W.FS(title, 11, T.dim)
    version:SetPoint("LEFT", text, "RIGHT", 8, 0)
    version:SetText(ns.VERSION)

    local close = CreateFrame("Button", nil, title)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT")
    local x = W.FS(close, 16, T.muted)
    x:SetPoint("CENTER")
    x:SetText("×")
    close:SetScript("OnEnter", function() x:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function() x:SetTextColor(T.muted[1], T.muted[2], T.muted[3]) end)
    close:SetScript("OnClick", function() f:Hide() end)

    f:SetScript("OnHide", function() if menu then menu:Hide() end end)

    frame = f
    f.side = buildSidebar(f)
    f.detail = buildDetail(f)
    f.panel = buildPanel(f)
    return f
end

function UI.Refresh()
    if not frame or not frame:IsShown() then return end
    local forget = frame.detail.forget
    if forget.armed ~= selected then
        forget.armed = nil
        forget.label:SetText("Forget")
    end
    refreshSidebar()
    refreshDetail()
end

function UI.Show()
    if not frame then build() end
    if not selected then
        local me = C.PlayerKey()
        selected = ns.db.settings.shoppingFor or (me and S.Find(me))
    end
    frame:Show()
    UI.Refresh()
end

function UI.Toggle()
    if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end

-- Inspects your target, then shows the window on them.
function UI.InspectTarget()
    local ok, message = ns.Inspect.Start("target", function(saved, key)
        if saved and key then UI.Select(key) end
    end)
    if message then ns.Print(message) end
    return ok
end

-- Shows the window on a character (saved or not).
function UI.Select(name)
    name = S.CleanName(name)
    if name == "" then return end
    selected = S.Find(name) or name
    if S.Get(selected) then ns.db.settings.shoppingFor = selected end
    offset = 0
    if frame then frame.panel:Hide() end
    if menu then menu:Hide() end
    UI.Show()
end

UI.Open = UI.Select

ns.Listen("SNAPSHOT_CHANGED", function() UI.Refresh() end)
ns.Listen("FINDER_CHANGED", function()
    if frame and frame:IsShown() and view == "upgrades" then refreshDetail() end
end)

-- Item names arrive late for items the client hasn't seen: redraw the gear list once they do.
local queued = false
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if queued or not frame or not frame:IsShown() or view ~= "gear" then return end
    queued = true
    C.After(0.3, function()
        queued = false
        UI.Refresh()
    end)
end)
