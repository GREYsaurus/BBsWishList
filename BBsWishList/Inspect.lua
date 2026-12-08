-- BB's Wish List: reads another player's gear by inspecting them (they must be close by).
--   Inspect.Start("target") asks the game for the unit's gear; the answer arrives with
--   INSPECT_READY and is saved as that character's snapshot.
-- Nothing here is protected, but inspect data can be unreadable in combat, so it isn't tried then.
local _, ns = ...
local C, S, Code = ns.C, ns.Snapshots, ns.Code

local I = {}
ns.Inspect = I

I.TIMEOUT = 6        -- seconds to wait for the game's answer
I.RETRY = 0.4        -- item links can arrive a moment after the answer
I.MAX_TRIES = 5

local pending       -- { unit, guid, name, id }
local serial = 0

local function done(ok, message, key)
    local job = pending
    pending = nil
    if ClearInspectPlayer then pcall(ClearInspectPlayer) end
    if message then ns.Print(message) end
    if job and job.callback then job.callback(ok, key) end
    ns.Fire("INSPECT_DONE", ok, key)
end

local function sameUnit(job)
    return C.Safe(UnitGUID(job.unit)) == job.guid
end

-- True while some equipped item's link hasn't arrived yet.
local function linksMissing(unit, slots)
    if not GetInventoryItemID then return false end
    for _, slot in ipairs(Code.SLOTS) do
        if not slots[slot] and C.Safe(GetInventoryItemID(unit, slot)) then return true end
    end
    return false
end

local function capture(job, try)
    if pending ~= job then return end
    if not sameUnit(job) then return done(false, "Inspect stopped: your target changed.") end
    local unit = job.unit
    local slots = S.ReadSlots(unit)
    if linksMissing(unit, slots) and try < I.MAX_TRIES then
        return C.After(I.RETRY, function() capture(job, try + 1) end)
    end
    if not next(slots) then return done(false, "Inspect found no gear on " .. job.name .. ".") end

    local _, _, classId = UnitClass(unit)
    local level = C.Safe(UnitLevel(unit))
    classId = C.Safe(classId)
    if not Code.CLASSES[classId] or type(level) ~= "number" or level < 1 then
        return done(false, "Inspect couldn't read " .. job.name .. "'s class or level.")
    end

    local config = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
    local spec, talents = S.SpecFromPoints(S.TalentPoints(classId, config))
    if spec == 0 then
        -- The game gave no talents for them: keep the spec from an earlier snapshot of the same class.
        local old = S.Get(job.name)
        if old and old.class == classId then spec, talents = old.spec or 0, old.talents or "" end
    end

    local _, key = S.Save({
        name = job.name,
        region = C.Region(),
        class = classId,
        level = math.min(level, 60),
        spec = spec,
        talents = talents,
        time = time(),
        source = "i",
        slots = slots,
    }, true)
    done(true, "Saved " .. key .. " from inspect.", key)
end

-- Starts inspecting a unit (default: your target). Returns true when the request went out;
-- otherwise false and the reason. callback(ok, key) runs when it finishes.
function I.Start(unit, callback)
    unit = unit or "target"
    if pending then return false, "Still inspecting " .. pending.name .. "." end
    if not UnitExists(unit) or not UnitIsPlayer(unit) then return false, "Target a player first." end
    local name = C.UnitKey(unit)
    local guid = C.Safe(UnitGUID(unit))
    if not name or not guid then return false, "That player's name can't be read right now." end
    if UnitIsUnit(unit, "player") then
        local key = S.RefreshSelf()
        if callback then callback(key ~= nil, key) end
        return key ~= nil, key and "Your gear was read again." or "Your gear can't be read right now."
    end
    if InCombatLockdown and InCombatLockdown() then return false, "You can't inspect in combat." end
    if CanInspect and not CanInspect(unit) then return false, name .. " is too far away to inspect." end
    if not NotifyInspect then return false, "This client has no inspect." end

    serial = serial + 1
    local job = { unit = unit, guid = guid, name = name, id = serial, callback = callback }
    pending = job
    NotifyInspect(unit)
    C.After(I.TIMEOUT, function()
        if pending == job and not job.answered then done(false, "No answer from the game for " .. name .. ". Move closer and try again.") end
    end)
    return true, "Inspecting " .. name .. "…"
end

function I.Busy()
    return pending ~= nil
end

ns.On("INSPECT_READY", function(_, guid)
    local job = pending
    if not job or job.answered then return end
    guid = C.Safe(guid)
    if guid and guid ~= job.guid then return end
    job.answered = true
    capture(job, 1)
end)
