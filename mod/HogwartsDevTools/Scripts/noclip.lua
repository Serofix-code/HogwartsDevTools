-- Noclip: the player flies through everything.
-- Movement is switched off on the character and we move the actor ourselves,
-- so the game's own movement code can't fight us.

local U = require("util")
local cfg = require("config")

local M = { on = false }

local MOVE_NONE, MOVE_FALLING = 0, 3

function M.enable()
    local pawn = U.pawn()
    if not pawn then U.log("noclip: no player pawn yet") return end
    U.try(function() pawn.CharacterMovement:SetMovementMode(MOVE_NONE, 0) end)
    U.try(function() pawn:SetActorEnableCollision(false) end)
    M.on = true
    U.log("noclip on")
end

function M.disable()
    local pawn = U.pawn()
    if pawn then
        U.try(function() pawn:SetActorEnableCollision(true) end)
        -- Falling lets the game land the character and pick its own mode after.
        U.try(function() pawn.CharacterMovement:SetMovementMode(MOVE_FALLING, 0) end)
    end
    M.on = false
    U.log("noclip off")
end

function M.toggle()
    if M.on then M.disable() else M.enable() end
end

function M.tick(dt, paused)
    if not M.on or paused then return end
    local pc = U.pc()
    local pawn = U.pawn()
    if not pc or not pawn then return end
    local rot = U.try(function() return pc.PlayerCameraManager:GetCameraRotation() end)
    if not rot then return end
    local dir, mult = U.fly_input(pc, rot)
    if not dir then return end
    local s = cfg.noclip.speed * mult * dt
    local loc = pawn:K2_GetActorLocation()
    pawn:K2_SetActorLocation({ X = loc.X + dir.X * s, Y = loc.Y + dir.Y * s, Z = loc.Z + dir.Z * s }, false, {}, true)
end

return M
