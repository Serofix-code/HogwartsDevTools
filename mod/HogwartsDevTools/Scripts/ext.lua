-- Ext: the Lua API you get in the console.
-- Everything here goes through the same checked code the keys use, and returns plain
-- values or game objects (UObjects) you can pass back in.

local U = require("util")
local npcinfo = require("npcinfo")
local inspect = require("inspect")
local timectl = require("timectl")
local npcactions = require("npcactions")
local noclip = require("noclip")
local freecam = require("freecam")
local overlay = require("overlay")
local lockpick = require("lockpick")
local arithmancy = require("arithmancy")

local Ext = {}
local DOC = {}   -- "Ext.X.Y(args)" -> one line of help, filled by def()

local function def(path, signature, help, fn)
    local t = Ext
    local parts = {}
    for p in path:gmatch("[^%.]+") do parts[#parts + 1] = p end
    for i = 1, #parts - 1 do
        t[parts[i]] = t[parts[i]] or {}
        t = t[parts[i]]
    end
    t[parts[#parts]] = fn
    DOC[#DOC + 1] = { "Ext." .. path .. signature, help }
end

local function vec(v) return v and { X = v.X, Y = v.Y, Z = v.Z } or nil end

local function location(a)
    return U.try(function() return vec(U.to_vec(a:K2_GetActorLocation())) end)
end

local function teleport(a, x, y, z)
    if type(x) == "table" then x, y, z = x.X, x.Y, x.Z end
    local ok, err = pcall(function() a:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, {}, true) end)
    if not ok then error("teleport failed: " .. tostring(err), 0) end
    return true
end

local function state_info(a)
    local info = U.try(function() return a:GetObjectStateInfo() end)
    if not U.valid(info) then info = U.try(function() return a.CachedCharacterStateInfo end) end
    return U.valid(info) and info or nil
end

-- Calls info.fname(value) only if it takes exactly one number.
local function call_number(obj, fname, value)
    local sig, params = U.signature(obj, fname)
    if sig ~= "n" then
        error(fname .. " takes " .. U.fmt_params(params) .. ", not calling it", 0)
    end
    obj[fname](obj, value)
end

---------------------------------------------------------------- Player

def("Player.Get", "()", "the player character", function() return U.pawn() end)
def("Player.GetPosition", "()", "{X, Y, Z} in cm", function() return location(U.pawn()) end)
def("Player.Teleport", "(x, y, z)", "move the player (cm, or one {X,Y,Z} table)", function(x, y, z)
    return teleport(U.pawn(), x, y, z)
end)
def("Player.GetHealth", "()", "health, max health", function() return npcinfo.health(U.pawn()) end)
def("Player.Heal", "()", "full health", function()
    local info = state_info(U.pawn())
    if not info then error("no health info on the player", 0) end
    info:RestoreHealthToMax()
    return npcinfo.health(U.pawn())
end)
def("Player.SetHealth", "(n)", "set health (if the game takes a plain number)", function(n)
    local info = state_info(U.pawn())
    if not info then error("no health info on the player", 0) end
    call_number(info, "SetHealth", n)
    return npcinfo.health(U.pawn())
end)

---------------------------------------------------------------- NPC

local function npc_list(max_m)
    local player = U.pawn()
    local ploc = player and location(player)
    local list = {}
    for _, a in ipairs((U.all_characters())) do
        if U.valid(a) and a ~= player then
            local d = ploc and location(a) and U.dist(location(a), ploc) or 0
            if not max_m or d <= max_m * 100 then list[#list + 1] = { a = a, d = d } end
        end
    end
    table.sort(list, function(x, y) return x.d < y.d end)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.a end
    return out
end

def("NPC.GetAll", "()", "every loaded character but you, closest first", function() return npc_list(nil) end)
def("NPC.GetNearby", "(meters)", "characters within this range, closest first", function(m)
    return npc_list(m or 30)
end)
def("NPC.GetTarget", "()", "the character in the middle of the screen", function() return inspect.pick_target() end)
def("NPC.Info", "(npc)", "table with name, actor, health, state, task, animation, distance", function(a)
    a = a or inspect.pick_target()
    if not U.valid(a) then return nil end
    local hp, max = npcinfo.health(a)
    local p, l = location(U.pawn()), location(a)
    return {
        Name = npcinfo.display_name(a), Actor = U.name(a), Class = U.class_name(a),
        Health = hp, MaxHealth = max, State = npcinfo.state(a), Task = npcinfo.task(a),
        Animation = npcinfo.anim(a), Distance = p and l and U.dist(p, l) / 100 or nil, Position = l,
    }
end)
def("NPC.GetName", "(npc)", "display name", function(a) return npcinfo.display_name(a) end)
def("NPC.GetHealth", "(npc)", "health, max health", function(a) return npcinfo.health(a) end)
def("NPC.Teleport", "(npc, x, y, z)", "move a character", function(a, x, y, z) return teleport(a, x, y, z) end)
def("NPC.Freeze", "(npc, on)", "freeze (true) or unfreeze (false)", function(a, on)
    return timectl.freeze_actor(a, on ~= false)
end)
def("NPC.Heal", "(npc)", "full health", function(a)
    local info = state_info(a)
    if not info then error("no health info", 0) end
    info:RestoreHealthToMax()
    return npcinfo.health(a)
end)
def("NPC.KnockOut", "()", "knock out the one in the middle of the screen", function() npcactions.knock_out() end)
def("NPC.Bring", "()", "put the one in the middle of the screen in front of you", function() npcactions.bring() end)

---------------------------------------------------------------- Time

def("Time.GetHour", "()", "hour of the day", function() return timectl.read_hour() end)
def("Time.SetHour", "(h)", "jump forward to this hour (0 to 23)", function(h) timectl.set_hour(h) return timectl.read_hour() end)
def("Time.AddHours", "(h)", "move the clock forward", function(h) timectl.advance(h) return timectl.read_hour() end)
def("Time.SetSpeed", "(x)", "game speed, 1 is normal", function(x)
    local gs = U.cdo("/Script/Engine.Default__GameplayStatics")
    gs:SetGlobalTimeDilation(U.world(), x)
    timectl.speed = x
    return x
end)
def("Time.FreezeNPCs", "(on)", "freeze everyone but you", function(on)
    if (on ~= false) ~= timectl.frozen then timectl.toggle_freeze() end
    return timectl.frozen
end)

---------------------------------------------------------------- World, camera, tools

def("World.GetMap", "()", "current map name", function()
    return U.try(function() return U.world():GetFName():ToString() end)
end)
def("World.Find", "(className)", "all objects of a class (slow, walks every object)", function(c)
    return FindAllOf(c) or {}
end)
def("World.FindFirst", "(className)", "first object of a class (slow)", function(c) return FindFirstOf(c) end)
def("World.OpenLock", "()", "open the closest lock or solve the closest Arithmancy door", function()
    if not arithmancy.solve_closest() then lockpick.unlock_closest() end
end)
def("Camera.Freecam", "(on)", "freecam on or off", function(on)
    if (on ~= false) ~= freecam.on then freecam.toggle() end
    return freecam.on
end)
def("Camera.GetPosition", "()", "camera position", function()
    return freecam.location() or U.try(function() return vec(U.to_vec(U.pc().PlayerCameraManager:GetCameraLocation())) end)
end)
def("Debug.Noclip", "(on)", "noclip on or off", function(on)
    if (on ~= false) ~= noclip.on then noclip.toggle() end
    return noclip.on
end)
def("Debug.Overlay", "(on)", "NPC overlay on or off", function(on)
    if (on ~= false) ~= overlay.on then overlay.toggle() end
    return overlay.on
end)

---------------------------------------------------------------- Log

def("Log.Info", "(msg)", "write to the mod log", function(msg) U.log("[info] %s", tostring(msg)) end)
def("Log.Warn", "(msg)", "write a warning to the mod log", function(msg) U.log("[warn] %s", tostring(msg)) end)
def("Log.Error", "(msg)", "write an error to the mod log", function(msg) U.log("[error] %s", tostring(msg)) end)
def("Log.Path", "()", "where HogwartsDevTools.log is", function() return require("logfile").path end)

---------------------------------------------------------------- Reflection

def("Dump", "(value)", "print a table, or every property and function of a game object", function(v)
    if type(v) == "userdata" and U.valid(v) then
        inspect.object(v, "")
    else
        U.log("%s", Ext.Str(v))
    end
end)
def("Reflection.GetClass", "(obj)", "class name", function(o) return U.class_name(o) end)
def("Reflection.GetClassChain", "(obj)", "class > parent > ...", function(o) return inspect.class_chain(o) end)
def("Reflection.GetProperties", "(obj)", "list of property names", function(o)
    local out = {}
    local cls = o:GetClass()
    while U.valid(cls) do
        U.try(function() cls:ForEachProperty(function(p) out[#out + 1] = p:GetFName():ToString() end) end)
        cls = U.try(function() return cls:GetSuperStruct() end)
    end
    return out
end)
def("Reflection.GetFunctions", "(obj)", "list of function names", function(o)
    local out = {}
    local cls = o:GetClass()
    while U.valid(cls) do
        U.try(function() cls:ForEachFunction(function(f) out[#out + 1] = f:GetFName():ToString() end) end)
        cls = U.try(function() return cls:GetSuperStruct() end)
    end
    return out
end)
def("Reflection.GetParams", "(obj, fname)", "parameters of one function", function(o, fname)
    local fn = U.find_function(o, fname)
    if not fn then return nil end
    return U.fmt_params(U.fn_params(fn))
end)
def("Reflection.IsValid", "(obj)", "still alive?", function(o) return U.valid(o) end)

---------------------------------------------------------------- Timers, events, keys, mods

local events = require("events")
local scriptmods = require("scriptmods")

def("Timer.WaitFor", "(ms, fn)", "run fn once after ms, returns an id", function(ms, fn)
    return events.timer(ms, fn, false)
end)
def("Timer.RepeatEvery", "(ms, fn)", "run fn every ms, returns an id", function(ms, fn)
    return events.timer(ms, fn, true)
end)
def("Timer.Cancel", "(id)", "stop a timer", function(id) events.cancel(id) end)

Ext.Events = events.events
for _, e in ipairs(events.list) do
    DOC[#DOC + 1] = { "Ext.Events." .. e[1] .. ":Subscribe(fn)", "fn" .. e[2] .. " " .. e[3] }
end
DOC[#DOC + 1] = { "Ext.Events.X:Unsubscribe(id)", "stop listening (Subscribe returns the id)" }

def("Input.Bind", "(key, fn, modifier)", "run fn on a key, like \"J\" or \"F12\", modifier \"CONTROL\"/\"SHIFT\"/\"ALT\"",
    function(key, fn, modifier) return events.bind_key(key, fn, modifier) end)
def("Input.Unbind", "(id)", "remove a key bind", function(id) events.unbind_key(id) end)

local function owner_mod()
    local id = events.current_owner
    if not scriptmods.mods[id] then error("only works inside a script mod", 3) end
    return id
end
def("Mod.List", "()", "installed script mods", function() return scriptmods.list_text() end)
def("Mod.Reload", "(id)", "reload one script mod, or all with no id", function(id) return scriptmods.reload(id) end)
def("Mod.Unload", "(id)", "unload a script mod", function(id) return scriptmods.unload(id) end)
def("Mod.GetData", "()", "a table that's kept between sessions (inside a script mod)", function()
    return scriptmods.get_data(owner_mod())
end)
def("Mod.SaveData", "()", "write that table to disk", function() return scriptmods.save_data(owner_mod()) end)

---------------------------------------------------------------- printing values

local function str(v, depth, seen)
    depth = depth or 0
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t ~= "table" and t ~= "userdata" then return tostring(v) end
    if t == "userdata" then
        if U.valid(v) then
            return string.format("<%s %s>", U.class_name(v), U.name(v))
        end
        return "<" .. tostring(v) .. ">"
    end
    seen = seen or {}
    if seen[v] then return "{...}" end
    seen[v] = true
    if depth > 3 then return "{...}" end
    local parts, n = {}, 0
    for k, val in pairs(v) do
        n = n + 1
        if n > 40 then parts[#parts + 1] = "..." break end
        local key = type(k) == "number" and "" or (tostring(k) .. " = ")
        parts[#parts + 1] = key .. str(val, depth + 1, seen)
    end
    return "{ " .. table.concat(parts, ", ") .. " }"
end

Ext.Str = str
DOC[#DOC + 1] = { "Ext.Str(value)", "value as readable text" }

function Ext.Help(filter)
    local lines = {}
    for _, d in ipairs(DOC) do
        if not filter or d[1]:lower():find(filter:lower(), 1, true) then
            lines[#lines + 1] = string.format("%-34s %s", d[1], d[2])
        end
    end
    return table.concat(lines, "\n")
end

-- The list behind Ext.Help, for building the docs page.
Ext._docs = DOC

scriptmods.init(Ext)

return Ext
