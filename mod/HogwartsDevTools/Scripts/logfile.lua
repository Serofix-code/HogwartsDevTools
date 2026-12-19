-- One log for everything: HogwartsDevTools.log in the mod folder.
-- It gets our own lines, console commands and results, error lines UE4SS writes
-- (from any mod), and a summary of the game's last crash report.
-- The game itself doesn't write a log (logging is stripped from the release build).
-- The previous session's file is kept as HogwartsDevTools.old.log.

local U = require("util")

local M = { path = nil }

local file = nil
local listeners = {}   -- the console adds itself to show mirrored lines

function M.on_line(fn) listeners[#listeners + 1] = fn end

local function mod_dir()
    local src = debug.getinfo(1, "S").source or ""
    src = src:gsub("^@", ""):gsub("/", "\\")
    return src:match("^(.*)\\Scripts\\[^\\]+$")
end

local function stamp()
    return os.date("%H:%M:%S")
end

function M.write(tag, msg)
    if not file then return end
    local prefix = stamp() .. "  " .. (tag ~= "" and ("[" .. tag .. "] ") or "")
    for line in tostring(msg):gmatch("[^\n]+") do file:write(prefix, line, "\n") end
    file:flush()
end

-- Lines that didn't come through U.log (so they aren't printed to UE4SS.log twice).
local function mirror(tag, msg)
    M.write(tag, msg)
    -- Crash summaries also go to UE4SS.log and its console window.
    if tag == "game" then print("[HogwartsDevTools] [game] " .. msg .. "\n") end
    for _, fn in ipairs(listeners) do pcall(fn, "[" .. tag .. "] " .. msg) end
end

---------------------------------------------------------------- UE4SS.log errors

local ue = { f = nil, rest = "" }
local INTERESTING = { "error", "fail", "exception", "assert", "fatal", "crash", "stack traceback" }

local function interesting(line)
    if line:find("[HogwartsDevTools]", 1, true) then return false end
    -- UE4SS lists memory offsets at startup, some have Error or Fail in their name.
    if line:match("^%[[^%]]+%]%s*[%w_:]+ = 0x%x+%s*$") then return false end
    local l = line:lower()
    for _, k in ipairs(INTERESTING) do
        if l:find(k, 1, true) then return true end
    end
    return false
end

local function poll_ue4ss()
    if not ue.f then return end
    local data = ue.f:read("a")
    if not data or data == "" then return end
    data = ue.rest .. data
    local last_nl = data:match(".*()\n")
    if not last_nl then ue.rest = data return end
    ue.rest = data:sub(last_nl + 1)
    for line in data:sub(1, last_nl):gmatch("[^\r\n]+") do
        if interesting(line) then
            mirror("ue4ss", (line:gsub("^%[[%d%-: %.]+%]%s*", "")))
        end
    end
end

---------------------------------------------------------------- game crash reports

local function read_all(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local function list(cmd)
    local out = {}
    local p = io.popen(cmd)
    if not p then return out end
    for l in p:lines() do out[#out + 1] = l end
    p:close()
    return out
end

local function report_last_crash(dir)
    local base = os.getenv("LOCALAPPDATA")
    if not base then return end
    local crashes = base .. "\\Hogwarts Legacy\\Saved\\Crashes"
    local names = list('dir /b /ad /o-d "' .. crashes .. '" 2>nul')
    local newest = names[1]
    if not newest then return end

    local seen_file = dir .. "\\last_crash.txt"
    local seen = (read_all(seen_file) or ""):gsub("%s+", "")
    if seen == newest then return end
    local f = io.open(seen_file, "w")
    if f then f:write(newest) f:close() end

    local folder = crashes .. "\\" .. newest
    local when = "?"
    for _, n in ipairs(list('dir /b "' .. folder .. '\\*.dmp" 2>nul')) do
        local y, mo, d, h, mi = n:match("_(%d+)%.(%d+)%.(%d+)_(%d+)%.(%d+)%.dmp$")
        if y then when = string.format("%s-%s-%s %s:%s", y, mo, d, h, mi) end
    end
    local xml = read_all(folder .. "\\CrashContext.runtime-xml") or ""
    local err = xml:match("<ErrorMessage>(.-)</ErrorMessage>") or "?"
    local stack = xml:match("<CallStack>(.-)</CallStack>") or ""
    local frames = {}
    for module, off in stack:gmatch("(%S+) 0x%x+ %+ (%x+)") do
        if module ~= "ntdll" and module ~= "KERNELBASE" then
            frames[#frames + 1] = module .. "+" .. off
            if #frames >= 8 then break end
        end
    end
    mirror("game", string.format("a crash report from %s: %s", when, err))
    if #frames > 0 then mirror("game", "  top of the stack: " .. table.concat(frames, " > ")) end
    mirror("game", "  full report: " .. folder)
end

---------------------------------------------------------------- start / poll

function M.start()
    local dir = mod_dir()
    if not dir then U.log("logfile: can't tell where the mod folder is") return end
    M.path = dir .. "\\HogwartsDevTools.log"
    os.remove(dir .. "\\HogwartsDevTools.old.log")
    os.rename(M.path, dir .. "\\HogwartsDevTools.old.log")
    file = io.open(M.path, "w")
    if not file then U.log("logfile: can't write %s", M.path) return end
    M.write("", "HogwartsDevTools log, " .. os.date("%Y-%m-%d %H:%M:%S"))

    table.insert(U.log_sinks, function(msg) M.write("mod", msg) end)

    -- UE4SS.log sits two folders up (ue4ss\Mods\HogwartsDevTools). Read it from the start
    -- once, so errors from before the mod loaded show up too.
    ue.f = io.open(dir .. "\\..\\..\\UE4SS.log", "rb")
    poll_ue4ss()

    local ok, err = pcall(report_last_crash, dir)
    if not ok then M.write("mod", "crash report check failed: " .. tostring(err)) end
end

-- Every second from main.
function M.poll()
    local ok, err = pcall(poll_ue4ss)
    if not ok then M.write("mod", "UE4SS.log read failed: " .. tostring(err)) end
end

return M
