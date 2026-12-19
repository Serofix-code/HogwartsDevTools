-- Things to do to the NPC in the middle of the screen (same pick as F9):
-- freeze, heal, knock out, and bring them to you.

local U = require("util")
local inspect = require("inspect")
local timectl = require("timectl")
local npcinfo = require("npcinfo")

local M = {}

local function target()
    local a = inspect.pick_target()
    if not a then U.log("npc: nobody in the middle of the screen") end
    return a
end

local function state_info(a)
    local info = U.try(function() return a:GetObjectStateInfo() end)
    if not U.valid(info) then info = U.try(function() return a.CachedCharacterStateInfo end) end
    return U.valid(info) and info or nil
end

local function health_text(a)
    local hp, max = npcinfo.health(a)
    if not hp then return "?" end
    return string.format("%.0f/%.0f", hp, max or 0)
end

function M.toggle_freeze()
    local a = target()
    if not a then return end
    local frozen = U.try(function() return a.CustomTimeDilation end) == 0.0
    timectl.freeze_actor(a, not frozen)
    U.log("npc: %s %s", npcinfo.display_name(a), frozen and "unfrozen" or "frozen")
end

function M.heal()
    local a = target()
    if not a then return end
    local info = state_info(a)
    if not info then U.log("npc: %s has no health info", U.name(a)) return end
    local sig, params = U.signature(info, "RestoreHealthToMax")
    if sig ~= "" then
        U.log("npc: RestoreHealthToMax takes %s, not calling it", U.fmt_params(params))
        return
    end
    local before = health_text(a)
    local ok, err = pcall(function() info:RestoreHealthToMax() end)
    U.log("npc: healed %s %s, health %s -> %s", npcinfo.display_name(a), ok and "" or tostring(err),
        before, health_text(a))
end

-- Health to 0 through the game's own health functions, so its death or knockdown logic runs.
function M.knock_out()
    local a = target()
    if not a then return end
    local info = state_info(a)
    if not info then U.log("npc: %s has no health info", U.name(a)) return end
    local before = health_text(a)
    local hp = npcinfo.health(a) or 0

    local sig_adj, p_adj = U.signature(info, "AdjustHealth")
    local sig_set, p_set = U.signature(info, "SetHealth")
    local ok, err, how
    if sig_adj and sig_adj:match("^nb*$") then
        -- AdjustHealth(amount, bools...): pass false for the extra flags.
        local args = { -(hp + 1) }
        for i = 2, #p_adj do args[i] = false end
        how = "AdjustHealth"
        ok, err = pcall(function() info:AdjustHealth(table.unpack(args)) end)
    elseif sig_set and sig_set:match("^nb*$") then
        local args = { 0 }
        for i = 2, #p_set do args[i] = false end
        how = "SetHealth"
        ok, err = pcall(function() info:SetHealth(table.unpack(args)) end)
    else
        U.log("npc: no usable health function. AdjustHealth %s, SetHealth %s",
            U.fmt_params(p_adj), U.fmt_params(p_set))
        return
    end
    local dead = U.try(function() return info:IsDead() end)
    U.log("npc: knocked out %s via %s %s, health %s -> %s, dead %s", npcinfo.display_name(a), how,
        ok and "" or tostring(err), before, health_text(a), tostring(dead))
end

function M.bring()
    local a = target()
    local pawn = U.pawn()
    if not a or not pawn then return end
    local loc = U.try(function() return U.to_vec(pawn:K2_GetActorLocation()) end)
    local fwd = U.try(function() return U.to_vec(pawn:GetActorForwardVector()) end)
    if not loc or not fwd then return end
    local dest = { X = loc.X + fwd.X * 200, Y = loc.Y + fwd.Y * 200, Z = loc.Z + 20 }
    local ok, err = pcall(function() a:K2_SetActorLocation(dest, false, {}, true) end)
    U.log("npc: brought %s to you %s", npcinfo.display_name(a), ok and "" or tostring(err))
end

return M
