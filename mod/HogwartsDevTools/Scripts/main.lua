-- HogwartsDevTools: dev panel, NPC debug overlay, noclip and freecam for Hogwarts Legacy.
-- Needs UE4SS. Keys are in config.lua.

local U = require("util")
local cfg = require("config")
local logfile = require("logfile")
logfile.start()
local noclip = require("noclip")
local freecam = require("freecam")
local overlay = require("overlay")
local inspect = require("inspect")
local ui = require("ui")
local lockpick = require("lockpick")
local arithmancy = require("arithmancy")
local timectl = require("timectl")
local npcactions = require("npcactions")
local Ext = require("ext")
local events = require("events")
local scriptmods = require("scriptmods")
local console = require("console")
local trainer = require("trainer")

local VERSION = "0.7.0"
console.version = VERSION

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
        events.tick(dt)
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
        "` console   Insert trainer menu",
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
    add(string.format("Time: speed %.2fx   NPCs frozen: %s%s",
        timectl.speed, timectl.frozen and "ON" or "off",
        timectl.hour and string.format("   hour %.1f", timectl.hour) or ""))
    add(string.format("Ctrl+%s speed  Ctrl+%s freeze all  Ctrl+%s/%s hour -/+",
        cfg.time_keys.speed, cfg.time_keys.freeze_all, cfg.time_keys.hour_back, cfg.time_keys.hour_forward))
    add(string.format("Shift+%s freeze NPC  Shift+%s heal  Shift+%s knock out  Shift+%s bring here",
        cfg.npc_keys.freeze, cfg.npc_keys.heal, cfg.npc_keys.knock_out, cfg.npc_keys.bring))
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

local function toggle_panel()
    panel_on = not panel_on
    if panel_on then ui.panel(panel_text()) else ui.panel(nil) end
end
bind(cfg.keys.panel, toggle_panel)

trainer.init({
    panel_on = function() return panel_on end,
    panel_toggle = toggle_panel,
    console_toggle = console.toggle,
})
bind(cfg.keys.console, console.toggle)
bind(cfg.keys.trainer, function()
    if console.open then return end
    trainer.toggle()
end)

-- Enter, arrows and Esc only do something while the console or trainer is open,
-- and they don't write "key" lines to the log.
local function route(name, fn)
    local key = Key[name]
    if not key then return end
    RegisterKeyBind(key, function()
        if not console.open and not trainer.open then return end
        ExecuteInGameThread(function()
            local ok, err = pcall(fn)
            if not ok then U.log("%s error: %s", name, tostring(err)) end
        end)
    end)
end
route("RETURN", function() if console.open then console.enter() else trainer.enter() end end)
route("UP_ARROW", function() if console.open then console.history_step(-1) else trainer.up() end end)
route("DOWN_ARROW", function() if console.open then console.history_step(1) else trainer.down() end end)
route("LEFT_ARROW", function() if not console.open then trainer.left() end end)
route("RIGHT_ARROW", function() if not console.open then trainer.right() end end)
route("ESCAPE", function() if console.open then console.close() else trainer.close() end end)
bind(cfg.keys.overlay, overlay.toggle)
bind(cfg.keys.noclip, noclip.toggle)
bind(cfg.keys.freecam, freecam.toggle)
bind(cfg.keys.inspect, function() inspect.run() end)
bind(cfg.keys.lockprobe, function() inspect.lockpick() inspect.puzzle() end)
bind(cfg.keys.unlock, function()
    -- An unsolved Arithmancy door in range wins, otherwise the closest lock.
    if not arithmancy.solve_closest() then lockpick.unlock_closest() end
end)

if cfg.console.windows_console then
    local ok, err = pcall(console.start_window)
    if not ok then U.log("console window error: %s", tostring(err)) end
end

-- Game events: player and hour every 250 ms, NPCs every second.
LoopInGameThreadWithDelay(250, function()
    local ok, err = pcall(events.poll)
    if not ok then U.log("event check error: %s", tostring(err)) end
end)
LoopInGameThreadWithDelay(1000, function()
    local ok, err = pcall(events.poll_npcs)
    if not ok then U.log("NPC event check error: %s", tostring(err)) end
end)

-- Lock setup needs the game's native classes, so it waits until they exist.
local lock_setup_done = false
LoopInGameThreadWithDelay(5000, function()
    if lock_setup_done then return end
    lock_setup_done = true
    local ok, err = pcall(lockpick.setup)
    if not ok then U.log("lockpick setup error: %s", tostring(err)) end
end)

-- Ctrl and Shift combos for time and NPC tools.
local function bind_mod(name, mod, label, fn)
    local key = Key[name or ""]
    if not key then U.log("unknown key '%s' in config", tostring(name)) return end
    RegisterKeyBind(key, { mod }, function()
        ExecuteInGameThread(function()
            U.log("key %s+%s", label, name)
            local ok, err = pcall(fn)
            if not ok then U.log("key %s+%s error: %s", label, name, tostring(err)) end
        end)
    end)
end

local tk, nk = cfg.time_keys, cfg.npc_keys
bind_mod(tk.speed, ModifierKey.CONTROL, "Ctrl", timectl.cycle_speed)
bind_mod(tk.freeze_all, ModifierKey.CONTROL, "Ctrl", timectl.toggle_freeze)
bind_mod(tk.hour_back, ModifierKey.CONTROL, "Ctrl", timectl.hour_back)
bind_mod(tk.hour_forward, ModifierKey.CONTROL, "Ctrl", timectl.hour_forward)
bind_mod(nk.freeze, ModifierKey.SHIFT, "Shift", npcactions.toggle_freeze)
bind_mod(nk.heal, ModifierKey.SHIFT, "Shift", npcactions.heal)
bind_mod(nk.knock_out, ModifierKey.SHIFT, "Shift", npcactions.knock_out)
bind_mod(nk.bring, ModifierKey.SHIFT, "Shift", npcactions.bring)

LoopInGameThreadWithDelay(1000, function()
    local ok, err = pcall(timectl.tick_slow)
    if not ok then U.log("time tick error: %s", tostring(err)) end
    logfile.poll()
    ok, err = pcall(trainer.tick_slow)
    if not ok then U.log("trainer tick error: %s", tostring(err)) end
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

-- Script mods load last, so everything they use exists.
do
    local ok, err = pcall(scriptmods.load_all)
    if not ok then U.log("script mods error: %s", tostring(err)) end
end
