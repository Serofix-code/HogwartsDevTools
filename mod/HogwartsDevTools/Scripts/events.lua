-- Events and timers for the console and script mods.
--
-- No game functions are hooked (a native hook crashed the game once). Instead the
-- game state is checked a few times a second and events fire when something changed.
--
-- Every subscription, timer and key bind remembers who made it (the script mod that was
-- running at the time, or "console"), so a mod can be unloaded or reloaded cleanly.

local U = require("util")
local npcinfo = require("npcinfo")
local timectl = require("timectl")

local M = {}

-- Who is running right now. The mod loader sets this around a mod's code, and every
-- callback runs with the owner that registered it, so nested registrations inherit it.
M.current_owner = "console"

local function run_as(owner, label, fn, ...)
    local prev = M.current_owner
    M.current_owner = owner
    local ok, err = xpcall(fn, debug.traceback, ...)
    M.current_owner = prev
    if not ok then U.log("[%s] error in %s: %s", tostring(owner), label, tostring(err)) end
    return ok
end
M.run_as = run_as

---------------------------------------------------------------- events

local Event = {}
Event.__index = Event

function Event:Subscribe(fn)
    if type(fn) ~= "function" then error("Subscribe needs a function", 2) end
    local id = self.next_id
    self.next_id = id + 1
    self.subs[id] = { fn = fn, owner = M.current_owner }
    return id
end

function Event:Unsubscribe(id) self.subs[id] = nil end

-- A callback that errors is removed, so one broken mod can't spam the log every frame.
function Event:Fire(...)
    local ids = {}
    for id in pairs(self.subs) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local s = self.subs[id]
        if s and not run_as(s.owner, self.name, s.fn, ...) then
            self.subs[id] = nil
            U.log("[%s] its %s subscription was removed after the error", tostring(s.owner), self.name)
        end
    end
end

M.list = {
    { "Tick", "(dt)", "every frame" },
    { "SessionLoaded", "(mapName)", "the player is in the world (after start or a loading screen)" },
    { "MapChanged", "(old, new)", "a different map is loaded" },
    { "NPCSpawned", "(npc)", "a character appeared near you (loaded in)" },
    { "NPCDespawned", "(name)", "a character went away (unloaded). Gets its name, the object is gone" },
    { "NPCDied", "(npc)", "a character's health reached 0" },
    { "PlayerHealthChanged", "(old, new)", "your health changed" },
    { "PlayerDied", "()", "your health reached 0" },
    { "HourChanged", "(old, new)", "the in-game hour changed" },
    { "ModLoaded", "(id)", "a script mod finished loading" },
    { "ModUnloaded", "(id)", "a script mod was unloaded" },
}

M.events = {}
for _, e in ipairs(M.list) do
    M.events[e[1]] = setmetatable({ name = e[1], subs = {}, next_id = 1 }, Event)
end

function M.fire(name, ...) M.events[name]:Fire(...) end

---------------------------------------------------------------- timers

local timers, next_timer = {}, 1

function M.timer(ms, fn, every)
    if type(fn) ~= "function" then error("timer needs a function", 2) end
    local id = next_timer
    next_timer = id + 1
    timers[id] = { at = os.clock() + ms / 1000, every = every and ms / 1000 or nil, fn = fn, owner = M.current_owner }
    return id
end

function M.cancel(id) timers[id] = nil end

---------------------------------------------------------------- key binds

-- UE4SS can't remove a key bind once made, so each key is registered once and runs
-- whatever handlers are in its list right now.
local key_handlers = {}   -- "F" or "CTRL+F" -> { id -> { fn, owner } }
local next_key = 1

function M.bind_key(name, fn, modifier)
    if not Key[name] then error("unknown key " .. tostring(name), 2) end
    local mod = modifier and ModifierKey[modifier:upper()] or nil
    if modifier and not mod then error("unknown modifier " .. tostring(modifier), 2) end
    local slot = (modifier and modifier:upper() .. "+" or "") .. name
    if not key_handlers[slot] then
        key_handlers[slot] = {}
        local handlers = key_handlers[slot]
        local function dispatch()
            ExecuteInGameThread(function()
                for _, h in pairs(handlers) do run_as(h.owner, "key " .. slot, h.fn) end
            end)
        end
        if mod then RegisterKeyBind(Key[name], { mod }, dispatch) else RegisterKeyBind(Key[name], dispatch) end
    end
    local id = next_key
    next_key = id + 1
    key_handlers[slot][id] = { fn = fn, owner = M.current_owner }
    return id
end

function M.unbind_key(id)
    for _, handlers in pairs(key_handlers) do handlers[id] = nil end
end

---------------------------------------------------------------- cleanup

-- Removes everything a script mod registered.
function M.remove_owner(owner)
    local n = 0
    for _, ev in pairs(M.events) do
        for id, s in pairs(ev.subs) do
            if s.owner == owner then ev.subs[id] = nil n = n + 1 end
        end
    end
    for id, t in pairs(timers) do
        if t.owner == owner then timers[id] = nil n = n + 1 end
    end
    for _, handlers in pairs(key_handlers) do
        for id, h in pairs(handlers) do
            if h.owner == owner then handlers[id] = nil n = n + 1 end
        end
    end
    return n
end

function M.counts()
    local out = {}
    for _, e in ipairs(M.list) do
        local n = 0
        for _ in pairs(M.events[e[1]].subs) do n = n + 1 end
        out[#out + 1] = string.format("%s: %d", e[1], n)
    end
    local t = 0
    for _ in pairs(timers) do t = t + 1 end
    out[#out + 1] = "timers: " .. t
    return table.concat(out, "   ")
end

---------------------------------------------------------------- every frame

function M.tick(dt)
    local now = os.clock()
    for id, t in pairs(timers) do
        if now >= t.at then
            if not run_as(t.owner, "timer " .. id, t.fn) then
                timers[id] = nil
            elseif t.every and timers[id] then
                t.at = now + t.every
            else
                timers[id] = nil
            end
        end
    end
    if next(M.events.Tick.subs) then M.fire("Tick", dt) end
end

---------------------------------------------------------------- checking the game state

local st = {
    map = nil,         -- map name last time
    pawn = nil,        -- player object last time
    pawn_id = nil,
    gone = true,       -- no player yet, the next one starts a session
    session_map = nil,
    hp = nil,          -- player health last time
    hour = nil,
    npcs = {},         -- full name -> { obj, name, dead }
}

local function anyone(name) return next(M.events[name].subs) ~= nil end

local function map_name()
    return U.try(function() return U.world():GetFName():ToString() end)
end

-- Every 250 ms from main.
function M.poll()
    local pawn = U.pawn()
    local map = map_name()

    if map and st.map and map ~= st.map then M.fire("MapChanged", st.map, map) end
    if map then st.map = map end

    if not pawn then
        st.pawn, st.pawn_id = nil, nil
        st.gone = true          -- loading screen or main menu
        return
    end
    local pid = U.id(pawn)
    st.pawn = pawn
    if pid ~= st.pawn_id then
        st.pawn_id = pid
        st.hp = nil
        -- Mounting or flying swaps the player character without a loading screen.
        -- That's not a new session.
        if st.gone or map ~= st.session_map then
            st.gone = false
            st.session_map = map
            st.npcs = {}
            st.fresh = true
            M.fire("SessionLoaded", map or "?")
        end
    end

    if anyone("PlayerHealthChanged") or anyone("PlayerDied") then
        local hp = npcinfo.health(pawn)
        if hp and st.hp and hp ~= st.hp then
            M.fire("PlayerHealthChanged", st.hp, hp)
            if hp <= 0 and st.hp > 0 then M.fire("PlayerDied") end
        end
        st.hp = hp
    end

    if anyone("HourChanged") then
        local h = timectl.read_hour()
        if type(h) == "number" then
            h = math.floor(h)
            if st.hour and h ~= st.hour then M.fire("HourChanged", st.hour, h) end
            st.hour = h
        end
    end
end

-- Every second from main: who came, who went, who died.
function M.poll_npcs()
    if not st.pawn then return end
    if not (anyone("NPCSpawned") or anyone("NPCDespawned") or anyone("NPCDied")) then
        st.fresh = true   -- start clean when someone subscribes, no flood of old NPCs
        return
    end
    local seen = {}
    local first = st.fresh
    st.fresh = false
    for _, a in ipairs((U.all_characters())) do
        if U.valid(a) then
            local key = U.try(function() return a:GetFullName() end)
            if key and U.id(a) ~= st.pawn_id then
                seen[key] = true
                local e = st.npcs[key]
                if not e then
                    e = { obj = a, name = npcinfo.display_name(a), dead = false }
                    st.npcs[key] = e
                    if not first then M.fire("NPCSpawned", a) end
                end
                if anyone("NPCDied") and not e.dead then
                    local hp = npcinfo.health(a)
                    if hp and hp <= 0 then
                        e.dead = true
                        if not first then M.fire("NPCDied", a) end
                    end
                end
            end
        end
    end
    for key, e in pairs(st.npcs) do
        if not seen[key] then
            st.npcs[key] = nil
            M.fire("NPCDespawned", e.name)
        end
    end
end

return M
