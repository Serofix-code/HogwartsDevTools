-- Script mods: Lua mods that run on top of HogwartsDevTools and use the Ext API.
--
-- Each one is a folder in HogwartsDevTools\ScriptMods with a mod.json and a main.lua:
--   { "ID": "Me.MyMod", "Name": "My Mod", "Author": "Me", "Version": "1.0.0",
--     "EntryPoint": "main.lua", "Dependencies": [], "Enabled": true }
-- Everything a mod registers (events, timers, keys) is tracked, so it can be reloaded
-- from the console without restarting the game.

local U = require("util")
local events = require("events")

local M = { mods = {}, order = {} }
local Ext = nil   -- set by init, ext.lua needs this module too

function M.init(ext) Ext = ext end

local function root()
    return U.mod_dir() .. "\\ScriptMods"
end

---------------------------------------------------------------- tiny JSON reader

local function json_decode(s)
    local pos = 1
    local function ws() pos = s:find("[^ \t\r\n]", pos) or (#s + 1) end
    local function fail(msg) error(string.format("mod.json: %s at character %d", msg, pos), 0) end
    local value
    local function str()
        pos = pos + 1
        local out = {}
        while true do
            local c = s:sub(pos, pos)
            if c == "" then fail("unfinished string") end
            if c == '"' then pos = pos + 1 break end
            if c == "\\" then
                local n = s:sub(pos + 1, pos + 1)
                local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" }
                if n == "u" then
                    out[#out + 1] = utf8.char(tonumber(s:sub(pos + 2, pos + 5), 16) or 63)
                    pos = pos + 6
                else
                    out[#out + 1] = map[n] or n
                    pos = pos + 2
                end
            else
                out[#out + 1] = c
                pos = pos + 1
            end
        end
        return table.concat(out)
    end
    function value()
        ws()
        local c = s:sub(pos, pos)
        if c == "{" then
            pos = pos + 1
            local t = {}
            ws()
            if s:sub(pos, pos) == "}" then pos = pos + 1 return t end
            while true do
                ws()
                if s:sub(pos, pos) ~= '"' then fail("expected a key") end
                local k = str()
                ws()
                if s:sub(pos, pos) ~= ":" then fail("expected :") end
                pos = pos + 1
                t[k] = value()
                ws()
                local d = s:sub(pos, pos)
                pos = pos + 1
                if d == "}" then return t end
                if d ~= "," then fail("expected , or }") end
            end
        elseif c == "[" then
            pos = pos + 1
            local t = {}
            ws()
            if s:sub(pos, pos) == "]" then pos = pos + 1 return t end
            while true do
                t[#t + 1] = value()
                ws()
                local d = s:sub(pos, pos)
                pos = pos + 1
                if d == "]" then return t end
                if d ~= "," then fail("expected , or ]") end
            end
        elseif c == '"' then
            return str()
        elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
        elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
        elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil
        else
            local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
            if not num or num == "" then fail("unexpected '" .. c .. "'") end
            pos = pos + #num
            return tonumber(num)
        end
    end
    local v = value()
    return v
end
M.json_decode = json_decode

---------------------------------------------------------------- saved data (Ext.Mod.GetData)

local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if t ~= "table" then return "nil" end
    local parts = {}
    local inner = indent .. "  "
    for k, val in pairs(v) do
        local key
        if type(k) == "string" and k:match("^[%a_][%w_]*$") then key = k
        elseif type(k) == "number" or type(k) == "string" then key = "[" .. serialize(k) .. "]"
        end
        if key then parts[#parts + 1] = inner .. key .. " = " .. serialize(val, inner) end
    end
    if #parts == 0 then return "{}" end
    return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
end

local function read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

function M.get_data(id)
    local m = M.mods[id]
    if not m then error("only script mods have saved data", 2) end
    if not m.data then
        m.data = {}
        local src = read_file(m.dir .. "\\data.lua")
        if src then
            local fn = load(src, "=data.lua", "t", {})
            local ok, t = pcall(fn or function() end)
            if ok and type(t) == "table" then m.data = t end
        end
    end
    return m.data
end

function M.save_data(id)
    local m = M.mods[id]
    if not m or not m.data then return false end
    local f = io.open(m.dir .. "\\data.lua", "w")
    if not f then return false end
    f:write("return ", serialize(m.data), "\n")
    f:close()
    return true
end

---------------------------------------------------------------- finding mods

local function list_dirs(path)
    local out = {}
    local p = io.popen('dir /b /ad "' .. path .. '" 2>nul')
    if not p then return out end
    for l in p:lines() do out[#out + 1] = l end
    p:close()
    table.sort(out)
    return out
end

local function read_manifest(folder)
    local dir = root() .. "\\" .. folder
    local m = { ID = folder, Name = folder, Author = "?", Version = "?", EntryPoint = "main.lua",
        Dependencies = {}, Enabled = true }
    local src = read_file(dir .. "\\mod.json")
    if src then
        local ok, t = pcall(json_decode, src)
        if not ok then return nil, tostring(t) end
        if type(t) ~= "table" then return nil, "mod.json isn't an object" end
        for k, v in pairs(t) do m[k] = v end
    elseif not read_file(dir .. "\\main.lua") then
        return nil, "no mod.json or main.lua"
    end
    return { id = tostring(m.ID), name = tostring(m.Name), author = tostring(m.Author),
        version = tostring(m.Version), entry = tostring(m.EntryPoint), deps = m.Dependencies or {},
        enabled = m.Enabled ~= false, dir = dir, folder = folder, loaded = false }
end

function M.discover()
    local found = {}
    for _, folder in ipairs(list_dirs(root())) do
        local info, err = read_manifest(folder)
        if info then
            if found[info.id] then
                U.log("script mods: %s is in two folders (%s and %s), using the first", info.id,
                    found[info.id].folder, folder)
            else
                local old = M.mods[info.id]
                if old then info.data = old.data end
                found[info.id] = info
            end
        else
            U.log("script mods: skipped %s: %s", folder, err)
        end
    end
    return found
end

-- Dependencies first, then by name.
local function load_order(mods)
    local order, state = {}, {}
    local ids = {}
    for id in pairs(mods) do ids[#ids + 1] = id end
    table.sort(ids)
    local function visit(id, chain)
        if state[id] == "done" then return true end
        if state[id] == "busy" then return false, "dependency loop: " .. chain end
        local m = mods[id]
        state[id] = "busy"
        for _, dep in ipairs(m.deps) do
            if not mods[dep] then return false, "needs " .. tostring(dep) .. ", which isn't installed" end
            if not mods[dep].enabled then return false, "needs " .. tostring(dep) .. ", which is turned off" end
            local ok, err = visit(dep, chain .. " > " .. dep)
            if not ok then return false, err end
        end
        state[id] = "done"
        order[#order + 1] = id
        return true
    end
    local problems = {}
    for _, id in ipairs(ids) do
        if mods[id].enabled then
            local ok, err = visit(id, id)
            if not ok then problems[id] = err end
        end
    end
    return order, problems
end

---------------------------------------------------------------- loading

local function make_env(m)
    local env = setmetatable({}, { __index = _G })
    env.Ext = Ext
    env.MOD = { ID = m.id, Name = m.name, Version = m.version, Author = m.author, Dir = m.dir }
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            parts[i] = type(v) == "string" and v or Ext.Str(v)
        end
        U.log("[%s] %s", m.id, table.concat(parts, "  "))
    end
    -- require inside a script mod loads files from that mod's own folder first.
    local cache = {}
    env.require = function(name)
        if cache[name] ~= nil then return cache[name] end
        local path = m.dir .. "\\" .. name:gsub("%.", "\\") .. ".lua"
        local chunk = loadfile(path, "t", env)
        if not chunk then return require(name) end
        local result = chunk()
        if result == nil then result = true end
        cache[name] = result
        return result
    end
    return env
end

local function load_one(m)
    m.env = make_env(m)
    local chunk, err = loadfile(m.dir .. "\\" .. m.entry, "t", m.env)
    if not chunk then
        m.error = tostring(err)
        m.env = nil
        U.log("script mods: %s didn't load: %s", m.id, m.error)
        return false
    end
    local ok = events.run_as(m.id, "main", chunk)
    if not ok then
        events.remove_owner(m.id)
        m.error = "error while loading, see the line above"
        return false
    end
    m.loaded = true
    m.error = nil
    U.log("script mods: loaded %s %s by %s", m.name, m.version, m.author)
    events.fire("ModLoaded", m.id)
    return true
end

function M.unload(id)
    local m = M.mods[id]
    if not m or not m.loaded then return false end
    if m.env and type(rawget(m.env, "OnUnload")) == "function" then
        events.run_as(id, "OnUnload", m.env.OnUnload)
    end
    local n = events.remove_owner(id)
    m.loaded = false
    m.env = nil
    U.log("script mods: unloaded %s (%d registrations removed)", id, n)
    events.fire("ModUnloaded", id)
    return true
end

function M.load_all()
    for id in pairs(M.mods) do M.unload(id) end
    M.mods = M.discover()
    local order, problems = load_order(M.mods)
    for id, err in pairs(problems) do
        M.mods[id].error = err
        U.log("script mods: %s not loaded: %s", id, err)
    end
    M.order = order
    local n = 0
    for _, id in ipairs(order) do
        if load_one(M.mods[id]) then n = n + 1 end
    end
    U.log("script mods: %d loaded from %s", n, root())
    return n
end

-- Reloads one mod (re-reading its folder), or all of them when id is nil.
function M.reload(id)
    if not id then return M.load_all() end
    local m = M.mods[id]
    if not m then error("no script mod " .. tostring(id), 2) end
    M.unload(id)
    local info, err = read_manifest(m.folder)
    if not info then error(err, 2) end
    info.data = m.data
    M.mods[info.id] = info
    if not info.enabled then U.log("script mods: %s is turned off in its mod.json", id) return false end
    return load_one(info)
end

function M.list_text()
    local lines = {}
    local ids = {}
    for id in pairs(M.mods) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local m = M.mods[id]
        local status = m.loaded and "loaded" or (not m.enabled and "off") or ("not loaded: " .. tostring(m.error or "?"))
        lines[#lines + 1] = string.format("%-28s %-8s %-14s %s", id, m.version, m.author, status)
    end
    if #lines == 0 then return "no script mods in " .. root() end
    return table.concat(lines, "\n")
end

return M
