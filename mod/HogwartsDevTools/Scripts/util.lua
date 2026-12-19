local UEHelpers = require("UEHelpers")

local M = {}

-- Extra places log lines go to (the console adds itself here).
M.log_sinks = {}

function M.log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    print("[HogwartsDevTools] " .. msg .. "\n")
    for _, sink in ipairs(M.log_sinks) do pcall(sink, msg) end
end

-- pcall that returns the value or nil. Failed reads should never take the mod down.
function M.try(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
    return nil
end

-- Same, but logs the error once per tag. For finding out why something returns nothing.
local logged = {}
function M.try_logged(tag, fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
    if not logged[tag] then
        logged[tag] = true
        M.log("%s failed: %s", tag, tostring(result))
    end
    return nil
end

function M.valid(obj)
    if obj == nil then return false end
    local ok, result = pcall(function() return obj:IsValid() end)
    return ok and result == true
end

function M.name(obj)
    return M.try(function() return obj:GetFName():ToString() end) or "?"
end

function M.class_name(obj)
    return M.try(function() return obj:GetClass():GetFName():ToString() end) or "?"
end

---------------------------------------------------------------- cached lookups
-- UE4SS's fast object lookup fails its self test on this game, so FindAllOf scans
-- every object in memory. Never call it per frame. The player controller is cached
-- and only searched again (at most once a second) when it goes invalid.

local cached_pc = nil
local last_pc_search = -10

function M.pc()
    if M.valid(cached_pc) then return cached_pc end
    local now = os.clock()
    if now - last_pc_search < 1.0 then return nil end
    last_pc_search = now
    local pc = UEHelpers.GetPlayerController()
    if M.valid(pc) then
        cached_pc = pc
        return pc
    end
    return nil
end

function M.pawn()
    local pc = M.pc()
    if not pc then return nil end
    local pawn = M.try(function() return pc.Pawn end)
    if M.valid(pawn) then return pawn end
    return nil
end

function M.world()
    local pc = M.pc()
    if not pc then return nil end
    local w = M.try(function() return pc:GetWorld() end)
    if M.valid(w) then return w end
    return nil
end

local cdo_cache = {}
function M.cdo(path)
    local o = cdo_cache[path]
    if M.valid(o) then return o end
    o = StaticFindObject(path)
    if M.valid(o) then cdo_cache[path] = o return o end
    return nil
end

local class_cache = {}
function M.class(path)
    local c = class_cache[path]
    if M.valid(c) then return c end
    c = StaticFindObject(path)
    if M.valid(c) then class_cache[path] = c return c end
    return nil
end

-- Does this object's class (or a parent) have a UFunction with this name?
-- Calling only functions that exist keeps us away from guessing.
local fn_cache = {}
function M.has_function(obj, fname)
    local cls = M.try(function() return obj:GetClass() end)
    if not M.valid(cls) then return false end
    local key = M.try(function() return cls:GetAddress() end) or 0
    local set = fn_cache[key]
    if not set then
        set = {}
        local c = cls
        while M.valid(c) do
            M.try(function()
                c:ForEachFunction(function(f) set[f:GetFName():ToString()] = true end)
            end)
            c = M.try(function() return c:GetSuperStruct() end)
        end
        fn_cache[key] = set
    end
    return set[fname] == true
end

-- All Character actors in the world. Uses the world's actor list (GetAllActorsOfClass),
-- which is far smaller than the global object array FindAllOf walks here.
-- All actors of a class, fast. On this game FindAllOf walks every object, so it's only the fallback.
function M.all_actors(class_path, short_name)
    local world = M.world()
    local gs = M.cdo("/Script/Engine.Default__GameplayStatics")
    local cls = M.class(class_path)
    if world and gs and cls then
        local out = {}
        local ok = M.try_logged("GetAllActorsOfClass", function()
            gs:GetAllActorsOfClass(world, cls, out)
            return true
        end)
        if ok and #out > 0 then
            local list = {}
            for i = 1, #out do
                local a = out[i]
                if type(a) == "userdata" and a.get then a = M.try(function() return a:get() end) or a end
                list[#list + 1] = a
            end
            return list, "GetAllActorsOfClass"
        end
    end
    return FindAllOf(short_name) or {}, "FindAllOf"
end

function M.all_characters()
    return M.all_actors("/Script/Engine.Character", "Character")
end

-- "BP_Sebastian_C_142" -> "Sebastian"
function M.pretty_name(raw)
    local s = raw or "?"
    s = s:gsub("_C_%d+$", ""):gsub("_C$", "")
    s = s:gsub("^BP_", ""):gsub("^Biped_", ""):gsub("^NPC_", "")
    s = s:gsub("_Character$", ""):gsub("_", " ")
    return s
end

---------------------------------------------------------------- math

function M.to_vec(v)
    return { X = v.X, Y = v.Y, Z = v.Z }
end

function M.dist(a, b)
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Forward and right vectors from a rotator in degrees (UE: X forward, Y right, Z up).
function M.basis(rot)
    local p, y = math.rad(rot.Pitch), math.rad(rot.Yaw)
    local fwd = { X = math.cos(p) * math.cos(y), Y = math.cos(p) * math.sin(y), Z = math.sin(p) }
    local right = { X = -math.sin(y), Y = math.cos(y), Z = 0 }
    return fwd, right
end

---------------------------------------------------------------- input

local key_cache = {}
function M.fkey(name)
    local k = key_cache[name]
    if not k then
        k = { KeyName = FName(name) }
        key_cache[name] = k
    end
    return k
end

function M.key_down(pc, name)
    return M.try(function() return pc:IsInputKeyDown(M.fkey(name)) end) == true
end

function M.key_pressed(pc, name)
    return M.try(function() return pc:WasInputKeyJustPressed(M.fkey(name)) end) == true
end

function M.axis(pc, name)
    return M.try(function() return pc:GetInputAxisKeyValue(M.fkey(name)) end)
end

-- Wanted move direction from WASD, Space/E up, Ctrl/Q down, relative to a view rotation.
-- Returns a unit-ish vector or nil, plus the speed multiplier from Shift/Alt.
function M.fly_input(pc, rot)
    local fwd, right = M.basis(rot)
    local mx, my, mz = 0, 0, 0
    local function add(v, s) mx = mx + v.X * s; my = my + v.Y * s; mz = mz + v.Z * s end
    if M.key_down(pc, "W") then add(fwd, 1) end
    if M.key_down(pc, "S") then add(fwd, -1) end
    if M.key_down(pc, "D") then add(right, 1) end
    if M.key_down(pc, "A") then add(right, -1) end
    if M.key_down(pc, "SpaceBar") or M.key_down(pc, "E") then mz = mz + 1 end
    if M.key_down(pc, "LeftControl") or M.key_down(pc, "Q") then mz = mz - 1 end
    local len = math.sqrt(mx * mx + my * my + mz * mz)
    local mult = 1
    if M.key_down(pc, "LeftShift") then mult = mult * 4 end
    if M.key_down(pc, "LeftAlt") then mult = mult * 0.25 end
    if len < 0.001 then return nil, mult end
    return { X = mx / len, Y = my / len, Z = mz / len }, mult
end

-- The HogwartsDevTools folder (the one with Scripts in it).
function M.mod_dir()
    local src = debug.getinfo(1, "S").source or ""
    src = src:gsub("^@", ""):gsub("/", "\\")
    return src:match("^(.*)\\Scripts\\[^\\]+$") or "."
end

-- A stable id for a game object. Two Lua values for the same object aren't always ==.
function M.id(o)
    return M.try(function() return o:GetAddress() end) or M.try(function() return o:GetFullName() end)
end

---------------------------------------------------------------- calling game functions safely

-- The UFunction called fname on obj's class chain, or nil.
function M.find_function(obj, fname)
    local found
    local cls = M.try(function() return obj:GetClass() end)
    while M.valid(cls) and not found do
        M.try(function()
            cls:ForEachFunction(function(f)
                if not found and f:GetFName():ToString() == fname then found = f end
            end)
        end)
        cls = M.try(function() return cls:GetSuperStruct() end)
    end
    return found
end

-- Parameters of a UFunction as { {name=, type=}, ... }, without the return value and without
-- the local variables Blueprint functions list next to their parameters.
function M.fn_params(fn)
    local list = {}
    M.try(function()
        fn:ForEachProperty(function(p)
            local n = p:GetFName():ToString()
            if n ~= "ReturnValue" and not (n:find("^CallFunc_") or n:find("^K2Node_") or n:find("^Temp_")) then
                local t = M.try(function() return p:GetClass():GetFName():ToString() end) or "?"
                list[#list + 1] = { name = n, type = t }
            end
        end)
    end)
    return list
end

function M.fmt_params(list)
    local parts = {}
    for _, p in ipairs(list or {}) do parts[#parts + 1] = p.name .. ": " .. p.type end
    return "(" .. table.concat(parts, ", ") .. ")"
end

local NUMBER = { FloatProperty = true, DoubleProperty = true, IntProperty = true }
M.NUMBER = NUMBER

-- Signature of obj.fname as a short string of kinds: "" for none, "n" per number,
-- "o" per object, "b" per bool, "?" otherwise. nil if the function doesn't exist.
function M.signature(obj, fname)
    local fn = M.find_function(obj, fname)
    if not fn then return nil end
    local list = M.fn_params(fn)
    local kinds = {}
    for _, p in ipairs(list) do
        kinds[#kinds + 1] = NUMBER[p.type] and "n" or (p.type == "ObjectProperty" and "o")
            or (p.type == "BoolProperty" and "b") or "?"
    end
    return table.concat(kinds), list
end

return M
