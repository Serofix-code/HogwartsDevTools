-- Reads debug info from one NPC. Every read is wrapped, a missing field shows "?".
-- Field names come from the F9 inspector on real NPCs (BP_Student_C, BP_Tier3_Character_C, ...).
-- Hogwarts Legacy NPCs have no AI controller: the behavior tree lives on the character
-- (NPC_Character.BTComponent / BehaviorTreePtr) and state lives in CachedCharacterStateInfo.

local U = require("util")

local M = {}

---------------------------------------------------------------- names

function M.actor_name(actor)
    return U.name(actor)
end

function M.display_name(actor)
    -- A per-NPC character ID shows up on some NPCs as OverrideCharacterID.
    local id = U.try(function() return actor.OverrideCharacterID:ToString() end)
    if id and id ~= "None" and id ~= "" then return id end
    return U.pretty_name(U.class_name(actor))
end

function M.object_index(actor)
    return U.try(function() return actor:GetInternalIndex() end)
end

---------------------------------------------------------------- health
-- Looked up on the state info object, then on the actor. Only UFunctions that
-- really exist on the class get called, so nothing is guessed blind.

local HEALTH_FNS = { "GetHealth", "GetCurrentHealth", "GetHitPoints" }
local MAX_FNS = { "GetMaxHealth", "GetMaxHitPoints" }

local function call_first(obj, names)
    for _, n in ipairs(names) do
        if U.has_function(obj, n) then
            local v = U.try(function() return obj[n](obj) end)
            if type(v) == "number" then return v end
        end
    end
    return nil
end

function M.health(actor)
    local info = U.try(function() return actor.CachedCharacterStateInfo end)
    for _, obj in ipairs({ info, actor }) do
        if U.valid(obj) then
            local hp = call_first(obj, HEALTH_FNS)
            if hp then return hp, call_first(obj, MAX_FNS) end
        end
    end
    return nil
end

---------------------------------------------------------------- state

local STANCES = { [0] = "Stand" }  -- filled in as we learn the enum, numbers show otherwise

function M.state(actor)
    local v = U.try(function() return actor:GetVelocity() end)
    local speed = v and math.sqrt(v.X * v.X + v.Y * v.Y) or 0
    local motion
    if speed < 10 then motion = "Idle"
    elseif speed < 200 then motion = "Walking"
    elseif speed < 500 then motion = "Jogging"
    else motion = "Running" end
    local stance = U.try(function() return actor.CurrentCreatureStance end)
    local gait = U.try(function() return actor.CurrentCreatureGait end)
    -- On some characters these come back as objects, not numbers. Only show plain values.
    if type(stance) ~= "number" then stance = nil end
    if type(gait) ~= "number" then gait = nil end
    local extra = ""
    if stance and stance ~= 0 then extra = extra .. " stance " .. (STANCES[stance] or tostring(stance)) end
    if gait and gait ~= 0 then extra = extra .. " gait " .. tostring(gait) end
    return motion .. extra, speed
end

---------------------------------------------------------------- AI

function M.task(actor)
    local tree = U.try(function() return actor.BehaviorTreePtr end)
    local tree_name = U.valid(tree) and U.name(tree) or nil
    local bt = U.try(function() return actor.BTComponent end)
    local running = nil
    if U.valid(bt) and U.has_function(bt, "IsRunning") then
        running = U.try(function() return bt:IsRunning() end)
    end
    if not tree_name and not U.valid(bt) then return nil end
    local s = tree_name or "?"
    if running == false then s = s .. " (stopped)" end
    return s
end

function M.npc_type(actor)
    return U.try(function() return actor.NPCType end)
end

---------------------------------------------------------------- animation

function M.anim(actor)
    local mesh = U.try(function() return actor.Mesh end)
    if not U.valid(mesh) then return "?", nil end
    local inst = U.try(function() return mesh:GetAnimInstance() end)
    if not U.valid(inst) then return "?", nil end

    local montage = U.try(function() return inst:GetCurrentActiveMontage() end)
    if U.valid(montage) then
        local name = U.name(montage)
        local section = U.try(function() return inst:Montage_GetCurrentSection(montage):ToString() end)
        if section and section ~= "None" then name = name .. " / " .. section end
        return name, "montage"
    end
    -- Don't call GetCurrentStateName here. In UE 4.27 shipping it indexes the anim
    -- blueprint's node list without checking the node is a state machine, and on this
    -- game's NPCs that reads garbage and crashes (seen in a crash dump).
    return U.class_name(inst), "animbp"
end

function M.lod(actor)
    local mesh = U.try(function() return actor.Mesh end)
    if not U.valid(mesh) then return nil end
    -- PredictedLODLevel isn't reflected in UE 4.27, so Lua only sees a forced LOD.
    local forced = U.try(function() return mesh.ForcedLodModel end)
    if forced and forced > 0 then return forced - 1, "forced" end
    return 0, "auto"
end

function M.capsule_half_height(actor)
    return U.try(function() return actor.CapsuleComponent:GetScaledCapsuleHalfHeight() end) or 90
end

return M
