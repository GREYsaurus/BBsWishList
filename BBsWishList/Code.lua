-- BB's Wish List: import codes (format BBWL1, see FORMAT.md) and /simc text.
-- Pure Lua 5.1, no game API: tested offline in tests/.
local _, ns = ...

local Code = {}
ns.Code = Code

Code.PREFIX = "BBWL1:"
Code.SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local VALID_SLOT = {}
for _, s in ipairs(Code.SLOTS) do VALID_SLOT[s] = true end

-- Class IDs and their talent trees in the game's tab order.
Code.CLASSES = {
    [1] = { file = "WARRIOR", name = "Warrior", specs = { "Arms", "Fury", "Protection" } },
    [2] = { file = "PALADIN", name = "Paladin", specs = { "Holy", "Protection", "Retribution" } },
    [3] = { file = "HUNTER", name = "Hunter", specs = { "Beast Mastery", "Marksmanship", "Survival" } },
    [4] = { file = "ROGUE", name = "Rogue", specs = { "Assassination", "Combat", "Subtlety" } },
    [5] = { file = "PRIEST", name = "Priest", specs = { "Discipline", "Holy", "Shadow" } },
    [7] = { file = "SHAMAN", name = "Shaman", specs = { "Elemental", "Enhancement", "Restoration" } },
    [8] = { file = "MAGE", name = "Mage", specs = { "Arcane", "Fire", "Frost" } },
    [9] = { file = "WARLOCK", name = "Warlock", specs = { "Affliction", "Demonology", "Destruction" } },
    [11] = { file = "DRUID", name = "Druid", specs = { "Balance", "Feral Combat", "Restoration" } },
}

Code.ERRORS = {
    ["bad-prefix"] = "That isn't a BB's Wish List code. Codes start with BBWL1:",
    ["bad-base64"] = "The code is damaged. Copy it again from the website.",
    ["bad-fields"] = "The code is incomplete. Copy the whole code again.",
    ["bad-checksum"] = "The code was cut off or changed. Copy the whole code again.",
    ["bad-class"] = "The code names a class this game doesn't have.",
    ["bad-level"] = "The code has a level outside 1 to 60.",
    ["bad-simc"] = "Couldn't read that as /simc text: no class line or no items found.",
    ["empty"] = "Paste an import code or /simc text first.",
}

-- Base64 ---------------------------------------------------------------------

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local B64_VALUE = {}
for i = 1, #B64 do B64_VALUE[B64:sub(i, i)] = i - 1 end
B64_VALUE["+"] = 62
B64_VALUE["/"] = 63

local floor = math.floor

local function b64encode(data)
    local out, n = {}, 0
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local v = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1, c2, c3, c4 = floor(v / 262144) % 64, floor(v / 4096) % 64, floor(v / 64) % 64, v % 64
        n = n + 1
        out[n] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1)
            .. (b and B64:sub(c3 + 1, c3 + 1) or "") .. (c and B64:sub(c4 + 1, c4 + 1) or "")
    end
    return table.concat(out)
end

local function b64decode(text)
    text = text:gsub("=+$", "")
    if text:find("[^%w%-_%+/]") or #text % 4 == 1 then return nil end
    local out, n = {}, 0
    for i = 1, #text, 4 do
        local c1, c2 = B64_VALUE[text:sub(i, i)], B64_VALUE[text:sub(i + 1, i + 1)]
        local c3, c4 = B64_VALUE[text:sub(i + 2, i + 2)], B64_VALUE[text:sub(i + 3, i + 3)]
        if not c1 or not c2 then return nil end
        local v = c1 * 262144 + c2 * 4096 + (c3 or 0) * 64 + (c4 or 0)
        n = n + 1
        out[n] = string.char(floor(v / 65536) % 256)
            .. (c3 and string.char(floor(v / 256) % 256) or "") .. (c4 and string.char(v % 256) or "")
    end
    return table.concat(out)
end

local function checksum(text)
    local sum = 0
    for i = 1, #text do sum = (sum + text:byte(i)) % 65536 end
    return string.format("%04x", sum)
end

local function int(v)
    local n = tonumber(v)
    if not n or n ~= n then return 0 end
    return n < 0 and math.ceil(n) or floor(n)
end

local function split(text, sep)
    local parts, n = {}, 0
    local start = 1
    while true do
        local at = text:find(sep, start, true)
        n = n + 1
        if not at then
            parts[n] = text:sub(start)
            return parts
        end
        parts[n] = text:sub(start, at - 1)
        start = at + 1
    end
end

-- Encode / decode ----------------------------------------------------------------

-- snapshot: { name, region, class, level, spec, talents = "a/b/c", time, source,
--             slots = { [slotId] = { id, suffix, enchant } } }
function Code.Encode(s)
    local slots = {}
    for _, slot in ipairs(Code.SLOTS) do
        local it = s.slots and s.slots[slot]
        if it and int(it.id) > 0 then
            local parts = { slot, int(it.id), int(it.suffix), int(it.enchant) }
            while #parts > 2 and parts[#parts] == 0 do parts[#parts] = nil end
            slots[#slots + 1] = table.concat(parts, ":")
        end
    end
    local name = tostring(s.name or ""):gsub(";", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local body = table.concat({
        name,
        tostring(s.region or ""):lower(),
        int(s.class),
        int(s.level),
        int(s.spec),
        tostring(s.talents or ""),
        int(s.time),
        tostring(s.source or "a"):sub(1, 1),
        table.concat(slots, ","),
    }, ";")
    return Code.PREFIX .. b64encode(body .. ";" .. checksum(body))
end

-- Returns snapshot, or nil and an error key (see Code.ERRORS).
function Code.Decode(code)
    local text = tostring(code or ""):gsub("%s+", "")
    if text:sub(1, #Code.PREFIX):upper() ~= Code.PREFIX then return nil, "bad-prefix" end
    local record = b64decode(text:sub(#Code.PREFIX + 1))
    if not record then return nil, "bad-base64" end
    local f = split(record, ";")
    if #f < 10 then return nil, "bad-fields" end
    local body = table.concat(f, ";", 1, 9)
    if checksum(body) ~= f[10]:lower() then return nil, "bad-checksum" end
    local class, level = int(f[3]), int(f[4])
    if not Code.CLASSES[class] then return nil, "bad-class" end
    if level < 1 or level > 60 then return nil, "bad-level" end
    local slots = {}
    if f[9] ~= "" then
        for _, entry in ipairs(split(f[9], ",")) do
            local p = split(entry, ":")
            local slot, id = int(p[1]), int(p[2])
            if VALID_SLOT[slot] and id > 0 then
                slots[slot] = { id = id, suffix = int(p[3]), enchant = int(p[4]) }
            end
        end
    end
    local spec = int(f[5])
    return {
        name = f[1],
        region = f[2],
        class = class,
        level = level,
        spec = (spec >= 1 and spec <= 3) and spec or 0,
        talents = f[6],
        time = int(f[7]),
        source = f[8],
        slots = slots,
    }
end

-- /simc text -----------------------------------------------------------------------

local SIMC_SLOTS = {
    head = 1, neck = 2, shoulder = 3, shoulders = 3, chest = 5, waist = 6, legs = 7, feet = 8,
    wrist = 9, wrists = 9, hands = 10, finger1 = 11, finger2 = 12, trinket1 = 13, trinket2 = 14,
    back = 15, main_hand = 16, off_hand = 17, ranged = 18,
}

local SIMC_CLASS = {}
for id, c in pairs(Code.CLASSES) do SIMC_CLASS[c.file:lower()] = id end

local function specIndex(class, name)
    name = tostring(name or ""):lower():gsub("[_%s]+", "")
    for i, spec in ipairs(Code.CLASSES[class].specs) do
        local s = spec:lower():gsub("%s+", "")
        if s == name or s:sub(1, #name) == name and #name >= 4 then return i end
    end
    return 0
end

-- Reads the text the SimulationCraft addon prints with /simc.
-- `now` is the time to stamp the snapshot with. Returns snapshot, or nil and an error key.
function Code.ParseSimc(text, now)
    local s = { region = "", level = 0, spec = 0, talents = "", time = now or 0, source = "s", slots = {} }
    local specName, count = nil, 0
    for line in tostring(text or ""):gmatch("[^\r\n]+") do
        line = line:gsub("^%s+", "")
        if line:sub(1, 1) ~= "#" then
            local key, value = line:match("^([%a_%d]+)%s*=%s*(.*)$")
            if key then
                key = key:lower()
                if SIMC_CLASS[key] and not s.class then
                    s.class = SIMC_CLASS[key]
                    s.name = value:gsub('"', ""):gsub("%s+$", "")
                elseif key == "level" then
                    s.level = int(value)
                elseif key == "region" then
                    s.region = value:lower():gsub("%s+", "")
                elseif key == "spec" then
                    specName = value
                elseif SIMC_SLOTS[key] then
                    local id = int(value:match(",id=(%-?%d+)") or value:match("^id=(%-?%d+)"))
                    if id > 0 then
                        s.slots[SIMC_SLOTS[key]] = {
                            id = id,
                            suffix = int(value:match("suffix=(%-?%d+)")),
                            enchant = int(value:match("enchant_id=(%-?%d+)")),
                        }
                        count = count + 1
                    end
                end
            end
        end
    end
    if not s.class or count == 0 or s.level < 1 or s.level > 60 then return nil, "bad-simc" end
    s.spec = specIndex(s.class, specName)
    return s
end

-- Reads either kind of pasted text.
function Code.Read(text, now)
    text = tostring(text or "")
    if not text:find("%S") then return nil, "empty" end
    if text:gsub("%s+", ""):sub(1, 4):upper() == "BBWL" then return Code.Decode(text) end
    return Code.ParseSimc(text, now)
end

Code._b64encode, Code._b64decode, Code._checksum = b64encode, b64decode, checksum
