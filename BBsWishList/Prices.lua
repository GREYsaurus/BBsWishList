-- BB's Wish List: auction prices from Auctionator's scans. This addon never touches the
-- auction house itself; it reads what Auctionator last saw.
--
-- Auctionator's public API answers "what does item X cost" but can't list the items it has
-- seen, so the list is read from its in-memory price table (Auctionator.Database.db):
--   db[key] = { m = last lowest buyout (copper), h = { [day] = price }, ... }
--   key = "<itemID>", or "gr:<itemID>:<suffix index>" for random-suffix gear on Forever
-- This is not an official interface. If it changes, Available() turns false and the window
-- says so.
local _, ns = ...

local Pr = {}
ns.Prices = Pr

local function database()
    local db = type(Auctionator) == "table" and type(Auctionator.Database) == "table" and Auctionator.Database.db
    return type(db) == "table" and db or nil
end

function Pr.Installed()
    return type(Auctionator) == "table"
end

function Pr.Available()
    return database() ~= nil
end

local function today()
    local zero = Auctionator.Constants and Auctionator.Constants.SCAN_DAY_0
    if type(zero) ~= "number" then return nil end
    return math.floor((time() - zero) / 86400)
end

-- Suffix index (Auctionator's own numbering) -> the bonus ID that makes the item link.
local bonusByIndex
local function suffixBonus(index)
    if not bonusByIndex then
        bonusByIndex = {}
        local map = Auctionator.Utilities and Auctionator.Utilities.SuffixBonusIDs
        if type(map) == "table" then
            for bonus, i in pairs(map) do
                if not bonusByIndex[i] or bonus < bonusByIndex[i] then bonusByIndex[i] = bonus end
            end
        end
    end
    return bonusByIndex[index]
end

-- The last day (Auctionator's day number) an item was seen on, or nil.
local function newestDay(data)
    if type(data.h) ~= "table" then return nil end
    local newest
    for day in pairs(data.h) do
        local d = tonumber(day)
        if d and (not newest or d > newest) then newest = d end
    end
    return newest
end

-- The day of the most recent scan. Auctionator only records the day an item was seen, not the
-- scan, so "the latest scan" means everything seen on that day or after it. A day counts as a
-- scan when it saw at least a tenth of the items of the busiest day; searching for a few items
-- in Auctionator also stamps them with today, and that must not hide the real scan.
-- Returns day, ageDays; nil when no item has a day.
Pr.SCAN_SHARE = 0.1
function Pr.ScanDay()
    local db = database()
    if not db then return nil end
    local counts, busiest = {}, 0
    for key, data in pairs(db) do
        if type(key) == "string" and type(data) == "table" then
            local day = newestDay(data)
            if day then
                counts[day] = (counts[day] or 0) + 1
                if counts[day] > busiest then busiest = counts[day] end
            end
        end
    end
    local scan
    for day, count in pairs(counts) do
        if count >= busiest * Pr.SCAN_SHARE and (not scan or day > scan) then scan = day end
    end
    if not scan then return nil end
    local now = today()
    return scan, now and math.max(0, now - scan) or nil
end

-- Calls fn(itemID, suffix, price, ageDays, day) for every item Auctionator has a price for.
-- suffix is 0 or the suffix's bonus ID; ageDays and day are nil when unknown.
-- Returns the number of entries visited.
function Pr.Each(fn)
    local db = database()
    if not db then return 0 end
    local now = today()
    local count = 0
    for key, data in pairs(db) do
        if type(key) == "string" and type(data) == "table" and type(data.m) == "number" and data.m > 0 then
            local id, suffix = tonumber(key), 0
            if not id then
                local sid, index = key:match("^gr:(%d+):(%d+)$")
                id = tonumber(sid)
                suffix = id and suffixBonus(tonumber(index))
            end
            if id and suffix then
                local newest = newestDay(data)
                local age = now and newest and math.max(0, now - newest) or nil
                count = count + 1
                fn(id, suffix, data.m, age, newest)
            end
        end
    end
    return count
end

-- "12g 50s", "85s", "40c"
function Pr.Money(copper)
    copper = math.floor(copper or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return s > 0 and (g .. "g " .. s .. "s") or (g .. "g") end
    if s > 0 then return c > 0 and (s .. "s " .. c .. "c") or (s .. "s") end
    return c .. "c"
end

-- Every part that isn't zero: "12g 50s 3c". For boxes the amount is typed back into.
function Pr.MoneyExact(copper)
    copper = math.floor(copper or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

-- Typed money to copper: "5g 20s 10c", "50s", "75c", "1g50s". A bare number is gold ("2", "1.5").
-- Empty text is 0; text that isn't money gives nil.
local UNIT = { g = 10000, s = 100, c = 1 }
function Pr.ParseMoney(text)
    text = tostring(text or ""):lower():match("^%s*(.-)%s*$")
    if text == "" then return 0 end
    local plain = tonumber(text)
    if plain then return plain >= 0 and math.floor(plain * 10000 + 0.5) or nil end
    text = text:gsub("%s+", "")
    local total, used = 0, 0
    for number, unit in text:gmatch("(%d*%.?%d+)([gsc])") do
        total = total + tonumber(number) * UNIT[unit]
        used = used + #number + 1
    end
    if used ~= #text then return nil end
    return math.floor(total + 0.5)
end

-- "today", "yesterday", "3 days ago"
function Pr.AgeText(days)
    if not days then return "an unknown time ago" end
    if days == 0 then return "today" end
    if days == 1 then return "yesterday" end
    return days .. " days ago"
end
