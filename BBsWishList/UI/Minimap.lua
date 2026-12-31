-- BB's Wish List: minimap button. Left click: the window; right click: the import box; drag: move it
-- around the minimap. "/bbwl minimap" hides or shows it.
local _, ns = ...
local UI = ns.UI

local ICON = "Interface\\Icons\\INV_Misc_Note_01"
local DEFAULT_ANGLE = 215
local button

-- Offset from the minimap's centre for a button at `angle` degrees. Square minimaps (set by minimap
-- addons through GetMinimapShape) push the button out to the edges instead of round a circle.
function UI.MinimapOffset(angle, radius, square)
    local r = math.rad(angle or DEFAULT_ANGLE)
    local x, y = math.cos(r), math.sin(r)
    if square then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
    end
    return x * radius, y * radius
end

local function config()
    local s = ns.db.settings
    if type(s.minimap) ~= "table" then s.minimap = { angle = DEFAULT_ANGLE, hide = false } end
    return s.minimap
end

local function place()
    if not button then return end
    local w = Minimap.GetWidth and Minimap:GetWidth()
    local radius = (type(w) == "number" and w > 0 and w or 140) / 2 + 10
    local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
    local x, y = UI.MinimapOffset(config().angle, radius, square)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function showTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("BB's Wish List  |cff999999" .. tostring(ns.VERSION) .. "|r")
    GameTooltip:AddLine("Left click: open or close the window", 1, 1, 1)
    GameTooltip:AddLine("Right click: import a character", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
    GameTooltip:AddLine("/bbwl minimap hides this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function create()
    if button or not Minimap then return button end
    local b = CreateFrame("Button", "BBsWishListMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trims the icon's square frame so it sits inside the round border
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    button = b
    place()

    b:SetScript("OnClick", function(_, which)
        if which == "RightButton" then
            UI.ShowImport()
        else
            UI.Toggle()
        end
    end)
    b:SetScript("OnEnter", showTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not (mx and my and cx and cy and scale and scale > 0) then return end
            config().angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        local cfg = config()
        cfg.angle = math.floor((cfg.angle or DEFAULT_ANGLE) % 360 * 10 + 0.5) / 10
        place()
    end)
    return b
end

-- Shows or hides the button and remembers the choice.
function UI.SetMinimapButton(show)
    config().hide = not show
    if show then create() end
    if button then button:SetShown(show and true or false) end
end

function UI.ToggleMinimapButton()
    local show = config().hide and true or false
    UI.SetMinimapButton(show)
    return show
end

ns.On("PLAYER_LOGIN", function()
    if not config().hide then create() end
end)
