-- Trainer menu. Insert opens it, arrow keys move and change values, Enter runs the line.
-- You keep playing while it's open.

local U = require("util")
local cfg = require("config")
local ui = require("ui")
local Ext = require("ext")
local timectl = require("timectl")
local npcactions = require("npcactions")
local noclip = require("noclip")
local freecam = require("freecam")
local overlay = require("overlay")
local npcinfo = require("npcinfo")

local M = { open = false, auto_heal = false }

local box, built_gen = nil, -1
local sel = 1
local hooks = {}   -- set by main: panel_on(), panel_toggle(), console_toggle()

function M.init(h) hooks = h end

local function onoff(b) return b and "ON" or "off" end

local SPEEDS = { 0.1, 0.25, 0.5, 1.0, 1.5, 2.0, 4.0 }
local function speed_step(dir)
    local cur = timectl.speed or 1
    local idx = 4
    for i, v in ipairs(SPEEDS) do if math.abs(v - cur) < 0.001 then idx = i end end
    idx = math.max(1, math.min(#SPEEDS, idx + dir))
    Ext.Time.SetSpeed(SPEEDS[idx])
end

local function hour_text()
    local h = timectl.hour
    if type(h) ~= "number" then return "?" end
    return string.format("%02d:00", math.floor(h) % 24)
end

local function heal_player()
    local ok, err = pcall(Ext.Player.Heal)
    if not ok then U.log("trainer: heal failed: %s", tostring(err)) end
end

local ITEMS = {
    { text = function() return "Noclip: " .. onoff(noclip.on) end, enter = noclip.toggle },
    { text = function() return "Freecam: " .. onoff(freecam.on) end, enter = freecam.toggle },
    { text = function() return "Teleport me to the camera" end, enter = function()
        local cam = freecam.location()
        if not cam then U.log("trainer: turn freecam on first") return end
        freecam.toggle()
        Ext.Player.Teleport(cam.X, cam.Y, cam.Z)
    end },
    { text = function() return "NPC overlay: " .. onoff(overlay.on) end, enter = overlay.toggle },
    { text = function() return "Dev panel: " .. onoff(hooks.panel_on and hooks.panel_on()) end,
        enter = function() if hooks.panel_toggle then hooks.panel_toggle() end end },
    { text = function() return string.format("Game speed:  < %.2fx >   (Enter resets)", timectl.speed or 1) end,
        left = function() speed_step(-1) end, right = function() speed_step(1) end,
        enter = function() Ext.Time.SetSpeed(1.0) end },
    { text = function() return "Time of day:  < " .. hour_text() .. " >" end,
        left = function() timectl.advance(-1) end, right = function() timectl.advance(1) end,
        enter = function() timectl.read_hour() end },
    { text = function() return "Freeze all NPCs: " .. onoff(timectl.frozen) end, enter = timectl.toggle_freeze },
    { text = function() return "Auto heal me: " .. onoff(M.auto_heal) end,
        enter = function() M.auto_heal = not M.auto_heal end },
    { text = function()
        local hp, max = npcinfo.health(U.pawn())
        return string.format("Heal me   (%s/%s)", hp and string.format("%.0f", hp) or "?", max and string.format("%.0f", max) or "?")
    end, enter = heal_player },
    { text = function() return "Target NPC: freeze / unfreeze" end, enter = npcactions.toggle_freeze },
    { text = function() return "Target NPC: heal" end, enter = npcactions.heal },
    { text = function() return "Target NPC: knock out" end, enter = npcactions.knock_out },
    { text = function() return "Target NPC: bring here" end, enter = npcactions.bring },
    { text = function() return "Open lock / solve Arithmancy door" end, enter = Ext.World.OpenLock },
    { text = function() return "Open console" end, enter = function()
        M.close()
        if hooks.console_toggle then hooks.console_toggle() end
    end },
}

local function render()
    if not M.open or not box then return end
    local out = { "Trainer        Up/Down pick, Left/Right change, Enter do it, Insert closes", "" }
    for i, item in ipairs(ITEMS) do
        local ok, t = pcall(item.text)
        out[#out + 1] = (i == sel and ">  " or "    ") .. (ok and t or "?")
    end
    out[#out + 1] = ""
    out[#out + 1] = "Target NPC = the one in the middle of the screen"
    ui.box_text(box, table.concat(out, "\n"))
end

local function build()
    if built_gen == ui.generation and box and U.valid(box.border) then return true end
    box = ui.make_box(cfg.trainer.font_size, { R = 1, G = 0.95, B = 0.7, A = 1 }, { R = 0.05, G = 0.03, B = 0, A = 0.8 })
    if not box then return false end
    U.try(function() box.slot:SetPosition({ X = cfg.trainer.x, Y = cfg.trainer.y }) end)
    built_gen = ui.generation
    return true
end

function M.toggle()
    if M.open then M.close() return end
    if not build() then U.log("trainer: could not build the UI") return end
    M.open = true
    timectl.read_hour()
    ui.show_box(box, true)
    render()
end

function M.close()
    if not M.open then return end
    M.open = false
    if box then ui.show_box(box, false) end
end

local function run(field)
    local item = ITEMS[sel]
    local fn = item and item[field]
    if not fn then return end
    local ok, err = pcall(fn)
    if not ok then U.log("trainer: %s", tostring(err)) end
    render()
end

function M.up() sel = (sel - 2) % #ITEMS + 1 render() end
function M.down() sel = sel % #ITEMS + 1 render() end
function M.left() run("left") end
function M.right() run("right") end
function M.enter() run("enter") end

-- Every second from main.
function M.tick_slow()
    if M.auto_heal then
        local hp, max = npcinfo.health(U.pawn())
        if hp and max and hp < max then pcall(Ext.Player.Heal) end
    end
    render()
end

return M
