-- Freecam: spawns a CameraActor, makes it the view target and flies it around.
-- Mouse look reads the raw MouseX/MouseY axes itself, so the game's own camera
-- limits (pitch clamp, collision, auto-centering) don't apply. Movement has
-- acceleration so starts and stops are smooth.
--
-- WASD move, Space/E up, Ctrl/Q down, Shift fast, Alt slow, mouse wheel speed.

local U = require("util")
local cfg = require("config")

local M = { on = false, cam = nil, speed = nil }

local MOVE_NONE, MOVE_FALLING = 0, 3

local yaw, pitch = 0, 0
local vel = { X = 0, Y = 0, Z = 0 }
local pos = nil
local raw_look = true   -- false if the game doesn't fill the mouse axes, then we follow the control rotation
local ctrl_start = nil
local zero_frames = 0

function M.enable()
    local pc, pawn, world = U.pc(), U.pawn(), U.world()
    if not pc or not world then U.log("freecam: no player controller or world yet") return end

    local pcm = pc.PlayerCameraManager
    local loc = U.try(function() return U.to_vec(pcm:GetCameraLocation()) end)
    local rot = U.try(function() return pcm:GetCameraRotation() end)
    if not loc or not rot then U.log("freecam: could not read the camera") return end
    local fov = U.try(function() return pcm:GetFOVAngle() end) or 90

    local cam = U.try_logged("SpawnActor CameraActor", function()
        return world:SpawnActor(U.class("/Script/Engine.CameraActor"), loc, { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = 0 })
    end)
    if not U.valid(cam) then U.log("freecam: spawning the camera failed") return end
    M.cam = cam
    U.try(function() cam.CameraComponent:SetFieldOfView(fov) end)
    U.try(function() cam.CameraComponent.bConstrainAspectRatio = false end)

    yaw, pitch = rot.Yaw, rot.Pitch
    pos = loc
    vel = { X = 0, Y = 0, Z = 0 }
    M.speed = M.speed or cfg.freecam.speed
    raw_look = true

    U.try(function() pc:SetViewTargetWithBlend(cam, 0.0, 0, 0.0, false) end)
    U.try(function() pc:SetIgnoreMoveInput(true) end)
    ctrl_start = U.try(function() return pc:GetControlRotation() end)
    zero_frames = 0
    if pawn then U.try(function() pawn.CharacterMovement:SetMovementMode(MOVE_NONE, 0) end) end
    M.on = true
    U.log("freecam on (fov %.0f)", fov)
end

function M.disable()
    local pc, pawn = U.pc(), U.pawn()
    if pc then
        if pawn then U.try(function() pc:SetViewTargetWithBlend(pawn, 0.0, 0, 0.0, false) end) end
        U.try(function() pc:ResetIgnoreMoveInput() end)
    end
    if pawn and not require("noclip").on then
        U.try(function() pawn.CharacterMovement:SetMovementMode(MOVE_FALLING, 0) end)
    end
    if U.valid(M.cam) then U.try(function() M.cam:K2_DestroyActor() end) end
    M.cam = nil
    M.on = false
    U.log("freecam off")
end

function M.toggle()
    if M.on then M.disable() else M.enable() end
end


function M.tick(dt)
    if not M.on then return end
    local pc, cam = U.pc(), M.cam
    if not pc or not U.valid(cam) then M.on = false return end
    local c = cfg.freecam

    -- look
    if raw_look then
        local mx, my = U.axis(pc, "MouseX"), U.axis(pc, "MouseY")
        if mx == nil or my == nil then
            raw_look = false
            U.log("freecam: mouse axes not readable, following the control rotation instead")
        else
            if mx == 0 and my == 0 then zero_frames = zero_frames + 1 else zero_frames = -1000000 end
            -- Axes stay at 0 but the control rotation moves: the game reads the mouse
            -- some other way, so follow the control rotation.
            if zero_frames > 30 and ctrl_start then
                local r = U.try(function() return pc:GetControlRotation() end)
                if r and (math.abs(r.Yaw - ctrl_start.Yaw) > 1 or math.abs(r.Pitch - ctrl_start.Pitch) > 1) then
                    raw_look = false
                    U.log("freecam: mouse axes read 0, following the control rotation instead")
                end
            end
            local s = c.look_sensitivity
            yaw = yaw + mx * s
            pitch = pitch + (c.invert_y and -my or my) * s
            if pitch > 89 then pitch = 89 elseif pitch < -89 then pitch = -89 end
        end
    end
    if not raw_look then
        local r = U.try(function() return pc:GetControlRotation() end)
        if r then yaw, pitch = r.Yaw, r.Pitch end
    end
    local rot = { Pitch = pitch, Yaw = yaw, Roll = 0 }

    -- speed from the mouse wheel
    if U.key_pressed(pc, "MouseScrollUp") then M.speed = math.min(M.speed * 1.25, 50000) end
    if U.key_pressed(pc, "MouseScrollDown") then M.speed = math.max(M.speed / 1.25, 50) end

    -- move with acceleration
    local dir, mult = U.fly_input(pc, rot)
    local target = { X = 0, Y = 0, Z = 0 }
    if dir then
        local sp = M.speed * mult
        target = { X = dir.X * sp, Y = dir.Y * sp, Z = dir.Z * sp }
    end
    if c.smoothing and c.smoothing > 0 then
        local k = 1 - math.exp(-c.smoothing * dt)
        vel.X = vel.X + (target.X - vel.X) * k
        vel.Y = vel.Y + (target.Y - vel.Y) * k
        vel.Z = vel.Z + (target.Z - vel.Z) * k
    else
        vel = target
    end
    pos = { X = pos.X + vel.X * dt, Y = pos.Y + vel.Y * dt, Z = pos.Z + vel.Z * dt }

    cam:K2_SetActorLocationAndRotation(pos, rot, false, {}, true)
end

function M.location()
    if M.on and pos then return pos end
    return nil
end

function M.rotation()
    if M.on then return { Pitch = pitch, Yaw = yaw, Roll = 0 } end
    return nil
end

return M
