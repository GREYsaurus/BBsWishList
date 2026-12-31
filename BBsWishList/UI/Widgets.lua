-- BB's Wish List: theme and small frame helpers shared by the windows.
local _, ns = ...

local W = {}
ns.UI = ns.UI or {}
ns.UI.W = W

W.FLAT = "Interface\\Buttons\\WHITE8x8"
W.FONT = "Fonts\\ARIALN.TTF"
W.FONT_HEAD = "Fonts\\FRIZQT__.TTF"

W.C = {
    bg     = { 0.040, 0.035, 0.050, 1 },
    border = { 1, 1, 1, 0.09 },
    bar    = { 1, 1, 1, 0.03 },
    field  = { 1, 1, 1, 0.05 },
    hover  = { 1, 1, 1, 0.08 },
    text   = { 0.86, 0.85, 0.88 },
    muted  = { 0.56, 0.55, 0.60 },
    dim    = { 0.42, 0.42, 0.46 },
    accent = { 0.78, 0.61, 0.95 },   -- #c79bf2
    good   = { 0.45, 0.85, 0.50 },
    bad    = { 0.95, 0.45, 0.40 },
}

local C = W.C

function W.Fill(frame, color, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints(frame)
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return t
end

-- A 1 px border just inside the frame's edge.
function W.Border(frame, color)
    color = color or C.border
    local edges = {}
    for i = 1, 4 do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
        edges[i] = t
    end
    edges[1]:SetPoint("TOPLEFT")
    edges[1]:SetPoint("TOPRIGHT")
    edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT")
    edges[2]:SetPoint("BOTTOMRIGHT")
    edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT")
    edges[3]:SetPoint("BOTTOMLEFT")
    edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT")
    edges[4]:SetPoint("BOTTOMRIGHT")
    edges[4]:SetWidth(1)
    frame.edges = edges
    return edges
end

function W.SetBorderColor(frame, color)
    if not frame.edges then return end
    for i = 1, 4 do frame.edges[i]:SetColorTexture(color[1], color[2], color[3], color[4] or 1) end
end

function W.FS(parent, size, color, font)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(font or W.FONT, size or 12, "")
    color = color or C.text
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- A flat text button.
function W.Button(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 80, height or 22)
    b.bg = W.Fill(b, C.field)
    W.Border(b)
    b.label = W.FS(b, 12, C.accent)
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    b:SetScript("OnEnter", function(self)
        if not self.disabled then
            self.bg:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], C.hover[4])
            W.SetBorderColor(self, { C.accent[1], C.accent[2], C.accent[3], 0.6 })
        end
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(C.field[1], C.field[2], C.field[3], C.field[4])
        W.SetBorderColor(self, C.border)
        GameTooltip:Hide()
    end)
    function b:SetDisabled(off)
        self.disabled = off and true or false
        local c = off and C.dim or C.accent
        self.label:SetTextColor(c[1], c[2], c[3])
        self:EnableMouse(not off)
    end
    return b
end

-- A single-line input with placeholder text.
function W.Input(parent, width, height, placeholder)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width or 140, height or 22)
    box:SetAutoFocus(false)
    box:SetFont(W.FONT, 12, "")
    box:SetTextColor(C.text[1], C.text[2], C.text[3])
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(60)
    W.Fill(box, C.field)
    W.Border(box)
    box.hint = W.FS(box, 12, C.dim)
    box.hint:SetPoint("LEFT", 6, 0)
    box.hint:SetText(placeholder or "")
    local function update(self) self.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end
    box:SetScript("OnEditFocusGained", update)
    box:SetScript("OnEditFocusLost", update)
    box:HookScript("OnTextChanged", update)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

function W.Hex(color)
    return string.format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end
