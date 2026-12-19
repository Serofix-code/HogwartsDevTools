-- HogwartsDevTools: dev panel, NPC debug overlay, noclip and freecam for Hogwarts Legacy.
-- Needs UE4SS. Keys are in config.lua.

local U = require("util")
local cfg = require("config")
local noclip = require("noclip")
local freecam = require("freecam")
local overlay = require("overlay")
local inspect = require("inspect")
local ui = require("ui")
local lockpick = require("lockpick")
local arithmancy = require("arithmancy")

local VERSION = "0.4.0"

local panel_on = false
local fps = 60
local map_name = "?"

---------------------------------------------------------------- every frame

-- os.clock() is wall time on Windows, so frame time needs no engine call.
local last_clock = os.clock()
local function delta_seconds()
    local now = os.clock()
    local dt = now - last_clock
    last_clock = now
    if dt <= 0 or dt > 0.25 then dt = 1 / 60 end
    return dt
end

local tick_errors = 0
local function tick()
    local ok, err = pcall(function()
        local dt = delta_seconds()
        fps = fps * 0.95 + (1 / dt) * 0.05
        if freecam.on then freecam.tick(dt) end
        if noclip.on then noclip.tick(dt, freecam.on) end
        if overlay.on then overlay.update() end
    end)
    if not ok then
        tick_errors = tick_errors + 1
        if tick_errors <= 5 then U.log("tick error: %s", tostring(err)) end
    end
end

if EngineTickAvailable then
    LoopInGameThreadAfterFrames(1, tick)
else
    LoopInGameThreadWithDelay(16, tick)
    U.log("EngineTick hook not available, ticking every 16 ms")
end

---------------------------------------------------------------- slower work

local function panel_text()
    local k = cfg.keys
    local lines = {
        string.format("HogwartsDevTools %s   %s panel  %s overlay  %s noclip  %s freecam  %s inspect",
            VERSION, k.panel, k.overlay, k.noclip, k.freecam, k.inspect),
        string.format("Map: %s    FPS: %.0f", map_name, fps),
    }
    local function add(s) lines[#lines + 1] = s end

    local pawn, pc = U.pawn(), U.pc()
    if pawn then
        local loc = U.try(function() return pawn:K2_GetActorLocation() end)
        if loc then add(string.format("Player: X %.0f  Y %.0f  Z %.0f  (cm)", loc.X, loc.Y, loc.Z)) end
        add("Pawn: " .. U.name(pawn))
    else
        add("Player: none")
    end
    if pc then
        local c = freecam.location() or U.try(function() return pc.PlayerCameraManager:GetCameraLocation() end)
        local r = freecam.rotation() or U.try(function() return pc.PlayerCameraManager:GetCameraRotation() end)
        if c then add(string.format("Camera: X %.0f  Y %.0f  Z %.0f", c.X, c.Y, c.Z)) end
        if r then add(string.format("Rotation: pitch %.1f  yaw %.1f", r.Pitch, r.Yaw)) end
    end
    add(string.format("Noclip: %s   Freecam: %s%s",
        noclip.on and "ON" or "off", freecam.on and "ON" or "off",
        freecam.on and string.format(" (%d cm/s, wheel changes it)", math.floor(freecam.speed or 0)) or ""))
    add(string.format("Overlay: %s   %d NPCs in range   scan %.1f ms",
        overlay.on and "ON" or "off", overlay.count, overlay.scan_time_ms or 0))
    return table.concat(lines, "\n")
end

LoopInGameThreadWithDelay(cfg.overlay.refresh_ms, function()
    local ok, err = pcall(function()
        overlay.refresh()
        if panel_on then
            local world = U.world()
            if world then map_name = U.name(world) end
            ui.panel(panel_text())
        end
    end)
    if not ok then U.log("refresh error: %s", tostring(err)) end
end)

LoopInGameThreadWithDelay(cfg.overlay.scan_ms, function()
    local ok, err = pcall(overlay.scan)
    if not ok then U.log("scan error: %s", tostring(err)) end
end)

---------------------------------------------------------------- keys

local function bind(name, fn)
    local key = Key[name]
    if not key then U.log("unknown key '%s' in config", tostring(name)) return end
    RegisterKeyBind(key, function()
        ExecuteInGameThread(function()
            U.log("key %s", name)
            local ok, err = pcall(fn)
            if not ok then U.log("key %s error: %s", name, tostring(err)) end
        end)
    end)
end

bind(cfg.keys.panel, function()
    panel_on = not panel_on
    if panel_on then ui.panel(panel_text()) else ui.panel(nil) end
end)
bind(cfg.keys.overlay, overlay.toggle)
bind(cfg.keys.noclip, noclip.toggle)
bind(cfg.keys.freecam, freecam.toggle)
bind(cfg.keys.inspect, function() inspect.run() end)
bind(cfg.keys.lockprobe, function() inspect.lockpick() inspect.puzzle() end)
bind(cfg.keys.unlock, function()
    -- An unsolved Arithmancy door in range wins, otherwise the closest lock.
    if not arithmancy.solve_closest() then lockpick.unlock_closest() end
end)

-- Lock hooks need the game's native classes, so set up once they exist.
local lock_setup_done = false
LoopInGameThreadWithDelay(5000, function()
    if lock_setup_done then return end
    lock_setup_done = true
    local ok, err = pcall(lockpick.setup)
    if not ok then U.log("lockpick setup error: %s", tostring(err)) end
end)

-- Ctrl + inspect key: full reflection dump (.jmap) for finding class and property names.
-- Big file, the game freezes for a bit while it writes.
RegisterKeyBind(Key[cfg.keys.inspect], { ModifierKey.CONTROL }, function()
    ExecuteInGameThread(function()
        U.log("writing .jmap dump, this takes a while")
        DumpJMAP(true)
        U.log(".jmap dump done")
    end)
end)

U.log("loaded %s", VERSION)
