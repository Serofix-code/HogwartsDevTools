-- Labels over NPC heads, drawn with the UMG label pool in ui.lua.
-- scan(): finds characters (slow, every scan_ms)
-- refresh(): picks the closest and rebuilds their text (every refresh_ms)
-- update(): moves the labels to where the heads are on screen (every frame)

local U = require("util")
local cfg = require("config")
local info = require("npcinfo")
local ui = require("ui")
local freecam = require("freecam")

local M = { on = false, entries = {}, count = 0, scan_time_ms = 0 }

local known = {}  -- all characters found by the last scan

function M.view_location()
    local fc = freecam.location()
    if fc then return fc end
    local pc = U.pc()
    if not pc then return nil end
    return U.try(function() return U.to_vec(pc.PlayerCameraManager:GetCameraLocation()) end)
end

function M.scan()
    if not M.on then return end
    local t0 = os.clock()
    local list, how = U.all_characters()
    known = list
    M.scan_time_ms = (os.clock() - t0) * 1000
    M.scan_method = how
end

local function build_text(actor, dist_m)
    local f = cfg.fields
    local lines = {}
    local function add(s) lines[#lines + 1] = s end

    if f.name then add(info.display_name(actor)) end
    if f.actor then
        local idx = info.object_index(actor)
        add("Actor: " .. info.actor_name(actor) .. (idx and ("  #" .. idx) or ""))
    end
    if f.health then
        local hp, max = info.health(actor)
        if hp then
            add(string.format("Health: %d / %d", math.floor(hp + 0.5), math.floor((max or hp) + 0.5)))
        else
            add("Health: ?")
        end
    end
    if f.state then add("State: " .. (info.state(actor))) end
    if f.task then
        add("Tree: " .. (info.task(actor) or "none"))
        local t = info.npc_type(actor)
        if t then add("NPC type: " .. tostring(t)) end
    end
    if f.animation then
        local anim, kind = info.anim(actor)
        add("Animation: " .. anim .. (kind and ("  [" .. kind .. "]") or ""))
    end
    if f.distance then add(string.format("Distance: %.1fm", dist_m)) end
    if f.lod then
        local lod, kind = info.lod(actor)
        add("LOD: " .. (lod and (tostring(lod) .. " (" .. kind .. ")") or "?"))
    end
    return table.concat(lines, "\n")
end

function M.refresh()
    if not M.on then return end
    local view = M.view_location()
    if not view then M.entries = {} return end
    local player = U.pawn()
    local player_loc = player and U.try(function() return U.to_vec(player:K2_GetActorLocation()) end) or view
    local maxd = cfg.overlay.max_distance_m * 100

    local found = {}
    local alive = {}
    for _, actor in ipairs(known) do
        if U.valid(actor) then
            alive[#alive + 1] = actor
            if cfg.overlay.show_player or actor ~= player then
                local loc = U.try(function() return U.to_vec(actor:K2_GetActorLocation()) end)
                if loc then
                    local d = U.dist(loc, view)
                    if d <= maxd then found[#found + 1] = { actor = actor, d = d, loc = loc } end
                end
            end
        end
    end
    known = alive
    table.sort(found, function(a, b) return a.d < b.d end)

    local entries = {}
    for i = 1, math.min(#found, ui.label_count()) do
        local a = found[i].actor
        local dist_m = (a == player) and 0 or U.dist(found[i].loc, player_loc) / 100
        entries[#entries + 1] = {
            actor = a,
            text = build_text(a, dist_m),
            z = info.capsule_half_height(a) + cfg.overlay.head_offset_cm,
        }
    end
    M.entries = entries
    M.count = #found
end

local wll = nil
function M.update()
    if not M.on then return end
    if not ui.ensure(false) then return end
    local pc = U.pc()
    if not pc then ui.hide_labels() return end
    if not U.valid(wll) then wll = U.cdo("/Script/UMG.Default__WidgetLayoutLibrary") end
    if not wll then return end

    local n = ui.label_count()
    for i = 1, n do
        local e = M.entries[i]
        local pos = nil
        if e and U.valid(e.actor) then
            local loc = U.try(function() return e.actor:K2_GetActorLocation() end)
            if loc then
                local out = {}
                local on_screen = U.try_logged("ProjectWorldLocationToWidgetPosition", function()
                    return wll:ProjectWorldLocationToWidgetPosition(pc, { X = loc.X, Y = loc.Y, Z = loc.Z + e.z }, out, false)
                end)
                if not M.logged_projection then
                    M.logged_projection = true
                    U.log("first projection: on_screen=%s x=%s y=%s", tostring(on_screen), tostring(out.X), tostring(out.Y))
                end
                if on_screen and out.X then pos = { X = out.X, Y = out.Y } end
            end
        end
        ui.label(i, pos, e and e.text or nil)
    end
end

function M.toggle()
    M.on = not M.on
    if M.on then
        ui.ensure(true)
        M.scan()
        M.refresh()
        U.log("overlay on (%d characters via %s, scan took %.1f ms)", #known, tostring(M.scan_method), M.scan_time_ms)
    else
        M.entries = {}
        ui.hide_labels()
        U.log("overlay off")
    end
end

return M
