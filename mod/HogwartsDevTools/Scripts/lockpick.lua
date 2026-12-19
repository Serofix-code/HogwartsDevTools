-- Alohomora lockpicking.
--
-- What we know (from the F10 probe):
--  * Every lock is a LockableComponent (doors use PadlockComponent). It has Locked,
--    Unlock, UnlockButtonPressed, UnlockTimeReached, OnLockSphereHit, CanPlayerUseAlohomoraOnLock.
--  * The minigame asset is BP_AlohomoraLock, but no instance existed when F10 ran.
--
-- This file does two things:
--  1. Discovery: logs every call to the lock functions (with parameters) and dumps any
--     actor with "Alohomora" in its class name the moment it begins play. One normal
--     lockpick with this on shows the whole flow in UE4SS.log.
--  2. F11: unlocks the closest locked lock (Unlock with the measured six bool flags,
--     and only if that signature still matches).

local U = require("util")
local cfg = require("config")

local M = { class_path = nil, unlock_params = nil }

local WATCH = { "OnLockSphereHit", "Unlock", "UnlockButtonPressed", "UnlockButtonReleasedEarly",
    "UnlockTimeReached", "UnlockIfLinked", "OnPlayerRemovedLock", "PlayerHitByMunitions",
    "CanPlayerUseAlohomoraOnLock", "CanPlayerOpenLock" }

local function find_class()
    for _, module in ipairs({ "Phoenix", "HogwartsLegacy", "Game", "Lockable", "Lockables" }) do
        local path = "/Script/" .. module .. ".LockableComponent"
        local c = StaticFindObject(path)
        if U.valid(c) then return path end
    end
    return nil
end

-- "Name : Type" list of a UFunction's parameters.
local function params_of(fn_path)
    local fn = StaticFindObject(fn_path)
    if not U.valid(fn) then return nil end
    local list = {}
    U.try(function()
        fn:ForEachProperty(function(p)
            local n = p:GetFName():ToString()
            local t = U.try(function() return p:GetClass():GetFName():ToString() end) or "?"
            list[#list + 1] = { name = n, type = t }
        end)
    end)
    return list
end

local function fmt_params(list)
    if not list then return "?" end
    local parts = {}
    for _, p in ipairs(list) do parts[#parts + 1] = p.name .. ": " .. p.type end
    return "(" .. table.concat(parts, ", ") .. ")"
end

local function owner_name(comp)
    local o = U.try(function() return comp:GetOwner() end)
    return U.valid(o) and U.name(o) or "?"
end

local call_counts = {}

function M.setup()
    M.class_path = find_class()
    if not M.class_path then
        U.log("lockpick: LockableComponent class not found, lock tools off")
        return
    end
    U.log("lockpick: class %s", M.class_path)

    for _, fname in ipairs(WATCH) do
        local path = M.class_path .. ":" .. fname
        local params = params_of(path)
        U.log("lockpick: %s%s", fname, fmt_params(params))
        if fname == "Unlock" then M.unlock_params = params end

        -- The CanPlayer* checks may run every frame for the UI prompt, so only log a few.
        local limit = fname:find("^CanPlayer") and 3 or 50
        local ok, err = pcall(function()
            RegisterHook(path, function(ctx)
                local n = (call_counts[fname] or 0) + 1
                call_counts[fname] = n
                if n <= limit then
                    local comp = U.try(function() return ctx:get() end)
                    U.log("lockpick: call %s #%d on %s", fname, n, comp and owner_name(comp) or "?")
                end
            end)
        end)
        if not ok then U.log("lockpick: could not hook %s: %s", fname, tostring(err)) end
    end

    -- Catch the minigame actor when it spawns.
    local dumped = {}
    RegisterBeginPlayPostHook(function(actor)
        local a = U.try(function() return actor:get() end) or actor
        local cname = U.class_name(a)
        if cname:find("Alohomora") then
            U.log("lockpick: actor began play: %s", U.try(function() return a:GetFullName() end) or cname)
            if not dumped[cname] then
                dumped[cname] = true
                ExecuteInGameThread(function() require("inspect").object(a, "alohomora actor") end)
            end
        end
    end)
end

---------------------------------------------------------------- F11 instant unlock

local function closest_locked()
    local pawn = U.pawn()
    if not pawn then return nil end
    local ploc = U.try(function() return U.to_vec(pawn:K2_GetActorLocation()) end)
    if not ploc then return nil end
    local best, best_d = nil, cfg.lockpick.range_m * 100
    -- Slow on this game (full object walk), fine for one key press.
    for _, comp in ipairs(FindAllOf("LockableComponent") or {}) do
        if U.valid(comp) and U.try(function() return comp.Locked end) == true then
            local owner = U.try(function() return comp:GetOwner() end)
            local loc = U.valid(owner) and U.try(function() return U.to_vec(owner:K2_GetActorLocation()) end)
            if loc then
                local d = U.dist(loc, ploc)
                if d < best_d then best, best_d = comp, d end
            end
        end
    end
    return best, best_d
end

function M.unlock_closest()
    if not M.class_path then U.log("lockpick: not set up") return end
    local comp, d = closest_locked()
    if not comp then U.log("lockpick: no locked lock within 6 m") return end
    U.log("lockpick: closest locked lock on %s, %.1f m", owner_name(comp), d / 100)

    local c = cfg.lockpick
    if c.respect_alohomora_level and U.try(function() return comp:CanPlayerUseAlohomoraOnLock() end) == false then
        U.log("lockpick: your Alohomora level is too low for this lock")
        return
    end

    -- Measured signature (game build 1.0.2206568):
    -- Unlock(OpenLockable, ThrowLock, PlaySoundsAndEffects, DoChild, FromMinigame, AllowStreamingDoorsToKeepOpen)
    local p = M.unlock_params or {}
    local expected = { "OpenLockable", "ThrowLock", "PlaySoundsAndEffects", "DoChild", "FromMinigame",
        "AllowStreamingDoorsToKeepOpen" }
    for i, name in ipairs(expected) do
        if not p[i] or p[i].name ~= name or p[i].type ~= "BoolProperty" then
            U.log("lockpick: Unlock signature changed %s, not calling it", fmt_params(p))
            return
        end
    end
    if #p ~= #expected then
        U.log("lockpick: Unlock signature changed %s, not calling it", fmt_params(p))
        return
    end

    local ok, err = pcall(function()
        comp:Unlock(c.open_door, c.throw_lock, true, true, c.from_minigame, false)
    end)
    U.log("lockpick: Unlock() %s%s", ok and "called" or "failed: ", ok and "" or tostring(err))
    U.log("lockpick: Locked is now %s", tostring(U.try(function() return comp.Locked end)))
end

return M
