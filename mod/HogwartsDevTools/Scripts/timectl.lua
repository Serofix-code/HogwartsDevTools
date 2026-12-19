-- Time controls: game speed, freezing everyone but you, and the time of day.

local U = require("util")
local cfg = require("config")

local M = { speed = 1.0, frozen = false, hour = nil }

---------------------------------------------------------------- game speed

local speed_index = 0

local function set_speed(v)
    local gs = U.cdo("/Script/Engine.Default__GameplayStatics")
    local world = U.world()
    if not gs or not world then return end
    local ok, err = pcall(function() gs:SetGlobalTimeDilation(world, v) end)
    if ok then
        M.speed = v
        U.log("time: game speed %.2fx", v)
    else
        U.log("time: SetGlobalTimeDilation failed: %s", tostring(err))
    end
end

function M.cycle_speed()
    local steps = cfg.time.speeds
    speed_index = speed_index % #steps + 1
    set_speed(steps[speed_index])
end

---------------------------------------------------------------- freeze everyone but you

-- Actors we froze, so unfreezing only touches those. The NPC tools share this.
M.frozen_by_us = {}

function M.freeze_actor(a, on)
    local key = U.try(function() return a:GetFullName() end)
    if not key then return false end
    local ok = pcall(function() a.CustomTimeDilation = on and 0.0 or 1.0 end)
    if ok then M.frozen_by_us[key] = on and a or nil end
    return ok
end

local function freeze_pass()
    local player = U.pawn()
    local n = 0
    for _, a in ipairs((U.all_characters())) do
        if U.valid(a) and a ~= player then
            if U.try(function() return a.CustomTimeDilation end) ~= 0.0 then
                if M.freeze_actor(a, true) then n = n + 1 end
            end
        end
    end
    return n
end

function M.toggle_freeze()
    M.frozen = not M.frozen
    if M.frozen then
        U.log("time: froze %d characters", freeze_pass())
    else
        local n = 0
        for key, a in pairs(M.frozen_by_us) do
            if U.valid(a) and M.freeze_actor(a, false) then n = n + 1 end
            M.frozen_by_us[key] = nil
        end
        U.log("time: unfroze %d characters", n)
    end
end

-- Called every second so NPCs that stream in later freeze too.
function M.tick_slow()
    if M.frozen then freeze_pass() end
end

---------------------------------------------------------------- time of day

-- The game has AdvanceHours and GetHourOfTheDay, but which class owns them isn't known until
-- the game runs, so the first press looks them up and logs what it found.
local tod = { searched = false }

local function find_function_object(name)
    -- Try UE4SS's lookup first, then a full object walk.
    for _, try_find in ipairs({
        function() return FindObject("Function", name, 0, 0) end,
        function() return FindObject("Function", name) end,
    }) do
        local f = U.try(try_find)
        if U.valid(f) and U.try(function() return f:GetFName():ToString() end) == name then return f end
    end
    -- Slow fallback, capped at 5 seconds.
    local found
    local t0 = os.clock()
    U.try(function()
        ForEachUObject(function(obj)
            if found or os.clock() - t0 > 5 then return end
            if U.try(function() return obj:GetFName():ToString() end) == name
                and U.class_name(obj) == "Function" then
                found = obj
            end
        end)
    end)
    return found
end

-- An object to call a function on: the class default object for function libraries
-- (static functions), otherwise a live instance of the class.
local function target_for(fn)
    local cls = U.try(function() return fn:GetOuter() end)
    if not U.valid(cls) then return nil end
    local cname = U.try(function() return cls:GetFName():ToString() end) or "?"
    local path = U.try(function() return cls:GetFullName() end) or ""
    path = path:gsub("^%S+%s+", "")
    local is_library = false
    local c = cls
    while U.valid(c) do
        local n = U.try(function() return c:GetFName():ToString() end)
        if n == "BlueprintFunctionLibrary" then is_library = true break end
        c = U.try(function() return c:GetSuperStruct() end)
    end
    if is_library then
        local cdo = StaticFindObject(path:gsub("%.([^%.]+)$", ".Default__%1"))
        return U.valid(cdo) and cdo or nil, cname, true
    end
    local inst = U.try(function() return FindFirstOf(cname) end)
    return U.valid(inst) and inst or nil, cname, false
end

-- Functions are looked up once. The Scheduler they're called on can come and go with
-- loading screens, so that's looked up again when it's gone, at most every 10 seconds.
local function lookup()
    if not tod.searched then
        tod.searched = true
        local t0 = os.clock()
        for _, name in ipairs({ "AdvanceHours", "GetHourOfTheDay" }) do
            local fn = find_function_object(name)
            if fn then
                tod[name] = { fn = fn, params = U.fn_params(fn), tried = os.clock() }
                local obj, cname, lib = target_for(fn)
                tod[name].obj = obj
                U.log("time: %s found on %s%s %s, target %s", name, cname or "?", lib and " (library)" or "",
                    U.fmt_params(tod[name].params), obj and U.name(obj) or "none yet")
            else
                U.log("time: %s not found", name)
            end
        end
        U.log("time: lookup took %.0f ms", (os.clock() - t0) * 1000)
        return
    end
    local now = os.clock()
    for _, name in ipairs({ "AdvanceHours", "GetHourOfTheDay" }) do
        local e = tod[name]
        if e and not U.valid(e.obj) and now - e.tried > 10 then
            e.tried = now
            e.obj = target_for(e.fn)
        end
    end
end

-- Builds the argument list from the logged signature: a world context object (if asked for)
-- and one number. Anything else isn't called.
local function args_for(params, number)
    local args, used_number = {}, false
    for _, p in ipairs(params) do
        if p.type == "ObjectProperty" and p.name:lower():find("world") then
            args[#args + 1] = U.pawn()
        elseif U.NUMBER[p.type] and not used_number then
            args[#args + 1] = number
            used_number = true
        else
            return nil
        end
    end
    if number ~= nil and not used_number then return nil end
    return args
end

function M.read_hour()
    lookup()
    local g = tod.GetHourOfTheDay
    if not g or not g.obj then return nil end
    local args = args_for(g.params, nil)
    if not args then return nil end
    local h = U.try(function() return g.obj:GetHourOfTheDay(table.unpack(args)) end)
    if type(h) == "number" then M.hour = h end
    return M.hour
end

function M.advance(hours)
    lookup()
    local a = tod.AdvanceHours
    if not a or not a.obj then U.log("time: can't change the time of day here") return end
    -- Going back is done by going forward, in case the game only counts up.
    if hours < 0 then hours = hours + 24 end
    local args = args_for(a.params, hours)
    if not args then
        U.log("time: AdvanceHours takes %s, not calling it", U.fmt_params(a.params))
        return
    end
    local before = M.read_hour()
    local ok, err = pcall(function() a.obj:AdvanceHours(table.unpack(args)) end)
    U.log("time: AdvanceHours(%s) %s, hour %s -> %s", tostring(hours), ok and "ok" or ("failed: " .. tostring(err)),
        tostring(before), tostring(M.read_hour()))
end

-- Jumps forward to the given hour (0 to 23), the way waiting would.
function M.set_hour(h)
    local cur = M.read_hour()
    if type(cur) ~= "number" then U.log("time: can't read the hour") return end
    local diff = (math.floor(h) - math.floor(cur)) % 24
    if diff == 0 then U.log("time: it's already %d", math.floor(cur)) return end
    M.advance(diff)
end

function M.hour_back() M.advance(-cfg.time.hour_step) end
function M.hour_forward() M.advance(cfg.time.hour_step) end

return M
