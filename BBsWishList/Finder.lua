-- BB's Wish List: finds upgrades for a saved character from every registered item source.
-- Work is spread over frames; listen for "FINDER_CHANGED" and read Finder.Rows() / Status().
--
-- Item sources are pluggable, so quest, dungeon, crafted and vendor tables can be added later:
--   Finder.RegisterSource({
--     id = "ah", label = "Auction house",
--     Available = function(key) return true end,          -- key: the character being scored
--     Each = function(key, emit) emit(itemID, suffix, price, ageDays) end,
--   })
local _, ns = ...
local C, S, Sc, P, Pr = ns.C, ns.Snapshots, ns.Scoring, ns.Pawn, ns.Prices

local F = {}
ns.Finder = F

F.MAX_AHEAD = 10        -- items up to this many levels above the character are scored ("for later")
F.FRAME_MS = 8          -- time budget per frame
F.MAX_PASSES = 5        -- items whose data hasn't loaded are retried at least this often
F.MAX_TOTAL = 60        -- and then for as long as more of them keep arriving, up to this many passes

local sources = {}
local values = {}        -- values[scale][link] = number
local job

function F.RegisterSource(source)
    sources[#sources + 1] = source
end

local function now()
    return debugprofilestop and debugprofilestop() or 0
end

local function valueOf(scale, link)
    local cache = values[scale]
    if not cache then
        cache = {}
        values[scale] = cache
    end
    local v = cache[link]
    if v == nil then
        v = P.Value(link, scale)
        if v ~= nil then cache[link] = v end
    end
    return v
end

local function changed()
    ns.Fire("FINDER_CHANGED")
end

local function finish(message)
    if not job then return end
    job.state = "done"
    job.message = message
    changed()
end

-- Step 1: value the character's saved gear.
local function buildContext()
    local snapshot = job.entry.snapshot
    local items, missing = {}, 0
    for slot, it in pairs(snapshot.slots) do
        local link = S.Link(it)
        local _, _, _, equipLoc = C.GetItemInfoInstant(it.id)
        local value = valueOf(job.scale, link)
        if value == nil then
            missing = missing + 1
            if C.RequestItem then C.RequestItem(it.id) end
        end
        items[slot] = { id = it.id, suffix = it.suffix or 0, value = value or 0, equipLoc = equipLoc }
    end
    return Sc.Context(snapshot.class, snapshot.level, items), missing
end

-- Step 2: collect candidates the character's class could ever use.
local function collect()
    local snapshot = job.entry.snapshot
    local seen, queue = {}, {}
    for _, source in ipairs(sources) do
        if not source.Available or source.Available(job.key) then
            source.Each(job.key, function(id, suffix, price, age)
                local _, _, _, equipLoc, _, itemClass, subclass = C.GetItemInfoInstant(id)
                if not equipLoc or not Sc.Usable(snapshot.class, snapshot.level, itemClass, subclass, equipLoc) then return end
                local key = id .. ":" .. suffix .. ":" .. source.id
                local cand = seen[key]
                if cand then
                    if price < cand.price then cand.price, cand.age = price, age end
                else
                    cand = { id = id, suffix = suffix, price = price, age = age, equipLoc = equipLoc, source = source.id, sourceLabel = source.label }
                    cand.link = S.Link(cand)
                    seen[key] = cand
                    queue[#queue + 1] = cand
                end
            end)
        end
    end
    return queue
end

-- Step 3: score one candidate. Returns false when its data isn't loaded yet.
local function score(cand)
    local name, _, quality, _, minLevel = C.GetItemInfo(cand.link)
    if not name then
        if C.RequestItem then C.RequestItem(cand.id) end
        return false
    end
    local level = job.ctx.level
    minLevel = minLevel or 0
    if minLevel > level + F.MAX_AHEAD then return true end
    local value = valueOf(job.scale, cand.link)
    if value == nil then return false end
    cand.value = value
    local r = Sc.Compare(job.ctx, cand)
    if r then
        r.link, r.id, r.suffix = cand.link, cand.id, cand.suffix
        r.name, r.quality, r.minLevel = name, quality or 1, minLevel
        r.price, r.age, r.source, r.sourceLabel = cand.price, cand.age, cand.source, cand.sourceLabel
        r.equipLoc = cand.equipLoc
        r.later = minLevel > level
        job.rows[#job.rows + 1] = r
    end
    return true
end

local step

local function schedule(delay)
    local mine = job
    C.After(delay or 0, function()
        if job == mine and job.state == "running" then step() end
    end)
end

function step()
    if job.phase == "gear" then
        local ctx, missing = buildContext()
        job.gearPasses = (job.gearPasses or 0) + 1
        if missing > 0 and job.gearPasses < F.MAX_PASSES then
            job.message = "Reading " .. job.key .. "'s gear…"
            changed()
            return schedule(0.7)
        end
        job.ctx, job.unread = ctx, missing
        job.scanAge = select(2, Pr.ScanDay())
        job.queue = collect()
        job.total = #job.queue
        job.phase, job.at, job.waiting, job.pass = "items", 1, {}, 1
        if job.total == 0 then
            return finish(job.noSource or "Nothing this character can use was in the latest Auctionator scan. Scan the auction house with Auctionator first.")
        end
    end

    local started = now()
    local queue = job.queue
    while job.at <= #queue do
        local cand = queue[job.at]
        job.at = job.at + 1
        if score(cand) then
            job.done = job.done + 1
        else
            job.waiting[#job.waiting + 1] = cand
        end
        if now() - started > F.FRAME_MS then break end
    end

    if job.at <= #queue then
        changed()
        return schedule(0)
    end
    -- The game sends item data a batch at a time: keep going while each pass loads more.
    local left = #job.waiting
    if left > 0 then
        job.stalled = (job.left and left >= job.left) and (job.stalled or 0) + 1 or 0
        job.left = left
    end
    if left > 0 and (job.pass < F.MAX_PASSES or (job.stalled < 2 and job.pass < F.MAX_TOTAL)) then
        job.queue, job.waiting, job.at, job.pass = job.waiting, {}, 1, job.pass + 1
        changed()
        return schedule(1)
    end
    job.skipped = #job.waiting
    finish()
end

-- Starts (or restarts) the search for a saved character. Returns false and a reason when it
-- can't start.
function F.Start(key)
    local entry
    entry, key = S.Entry(key)
    job = { key = key, entry = entry, state = "done", rows = {}, done = 0, total = 0 }
    if not entry or not entry.snapshot then
        return finish("No gear saved for this character yet.")
    end
    if not P.Ready() then
        return finish("Pawn isn't loaded. Enable Pawn to score items.")
    end
    job.scale = P.ScaleFor(entry)
    if not job.scale then
        return finish("No Pawn scale fits this character. Pick one with the Scale button.")
    end
    if not Pr.Installed() then
        job.noSource = "Auctionator isn't loaded. Enable it and scan the auction house."
    elseif not Pr.Available() then
        job.noSource = "Auctionator's price data can't be read (it may have changed in an update)."
    end
    job.state, job.phase = "running", "gear"
    changed()
    schedule(0)
end

function F.Stop()
    if job and job.state == "running" then finish("Stopped.") end
end

function F.Key()
    return job and job.key
end

function F.Rows()
    return job and job.rows or {}
end

function F.Scale()
    return job and job.scale
end

-- { state = "idle" | "running" | "done", text }
function F.Status()
    if not job then return { state = "idle", text = "" } end
    if job.state == "running" then
        if job.phase == "gear" then return { state = "running", text = job.message or "Reading gear…" } end
        local text = "Scoring " .. job.done .. " of " .. job.total .. " items…"
        if (job.pass or 1) > 1 then text = text .. "  ·  waiting for the game to load " .. (job.left or 0) .. " more" end
        return { state = "running", text = text }
    end
    if job.message then return { state = "done", text = job.message } end
    local parts = { #job.rows .. (#job.rows == 1 and " upgrade" or " upgrades") .. " from " .. job.total .. " items in the scan " .. Pr.AgeText(job.scanAge) }
    if (job.unread or 0) > 0 then parts[#parts + 1] = job.unread .. " equipped items couldn't be read (counted as empty)" end
    if (job.skipped or 0) > 0 then parts[#parts + 1] = job.skipped .. " items hadn't loaded: press Find again" end
    return { state = "done", text = table.concat(parts, "  ·  ") }
end

-- Forget cached values (Pawn scales were edited).
function F.ClearValues()
    values = {}
end

-- Source: the auction house, from Auctionator's most recent scan only, so the list is what was
-- for sale then and not everything Auctionator has ever priced.
F.RegisterSource({
    id = "ah",
    label = "Auction house",
    Available = function() return Pr.Available() end,
    Each = function(_, emit)
        local scan = Pr.ScanDay()
        Pr.Each(function(id, suffix, price, age, day)
            if not scan or (day and day >= scan) then emit(id, suffix, price, age) end
        end)
    end,
})
