-- In-game Lua console. Opens with the console key (` by default), runs what you type
-- with the Ext API, and also shows the mod's log lines.

local U = require("util")
local cfg = require("config")
local ui = require("ui")
local Ext = require("ext")
local logfile = require("logfile")

local M = { open = false }

local MAX_LINES = 400
local lines = {}
local history, hist_pos = {}, nil
local out_box, in_box, built_gen = nil, nil, -1

local function add_line(s)
    for l in tostring(s):gmatch("[^\n]+") do
        if #l > 180 then l = l:sub(1, 177) .. "..." end
        lines[#lines + 1] = l
    end
    while #lines > MAX_LINES do table.remove(lines, 1) end
end

local function refresh()
    if not out_box or not M.open then return end
    local n = cfg.console.lines
    local from = math.max(1, #lines - n + 1)
    local shown = {}
    for i = from, #lines do shown[#shown + 1] = lines[i] end
    ui.box_text(out_box, table.concat(shown, "\n"))
end

-- Output of commands typed in the Windows console goes straight back to that window,
-- without the log's timestamps. Everything else goes to the log as usual.
local win_out = nil
local from_window = false

local function out(s)
    add_line(s)
    logfile.write("console", s)
    if from_window and win_out then
        win_out:write(tostring(s), "\n")
        win_out:flush()
    else
        print("[HogwartsDevTools] [console] " .. tostring(s) .. "\n")
    end
    refresh()
end

-- UE4SS errors and crash summaries show up in the console too.
logfile.on_line(function(msg)
    add_line(msg)
    refresh()
end)

-- Mod log lines show up in the console too.
table.insert(U.log_sinks, function(msg)
    add_line(msg)
    refresh()
end)

local function build()
    if built_gen == ui.generation and out_box and U.valid(out_box.border) then return true end
    out_box = ui.make_box(cfg.console.font_size, { R = 0.85, G = 0.95, B = 1, A = 1 }, { R = 0, G = 0, B = 0, A = 0.8 })
    in_box = ui.make_input(cfg.console.width)
    if not out_box or not in_box then return false end
    U.try(function() in_box.slot:SetPosition({ X = cfg.console.x, Y = cfg.console.y }) end)
    U.try(function() out_box.slot:SetPosition({ X = cfg.console.x, Y = cfg.console.y + 40 }) end)
    U.try(function() in_box.input:SetHintText(FText("Lua or a command. help, clear, Ext.Help()")) end)
    built_gen = ui.generation
    return true
end

---------------------------------------------------------------- input focus

local function wbl() return U.cdo("/Script/UMG.Default__WidgetBlueprintLibrary") end

local function focus_input()
    local pc = U.pc()
    local lib = wbl()
    if not pc or not lib then return end
    local sig = U.signature(lib, "SetInputMode_UIOnlyEx") or ""
    local args = { pc, in_box.input, 0 }
    for i = 4, #sig do args[i] = false end
    U.try_logged("SetInputMode_UIOnlyEx", function() lib:SetInputMode_UIOnlyEx(table.unpack(args)) end)
    U.try(function() pc.bShowMouseCursor = true end)
    U.try_logged("SetKeyboardFocus", function() in_box.input:SetKeyboardFocus() end)
end

local function release_input()
    local pc = U.pc()
    local lib = wbl()
    if pc and lib then
        local sig = U.signature(lib, "SetInputMode_GameOnly") or "o"
        local args = { pc }
        for i = 2, #sig do args[i] = false end
        U.try_logged("SetInputMode_GameOnly", function() lib:SetInputMode_GameOnly(table.unpack(args)) end)
        U.try(function() pc.bShowMouseCursor = false end)
    end
end

local function set_input(s)
    U.try(function() in_box.input:SetText(FText(s or "")) end)
end

local function get_input()
    return U.try(function() return in_box.input:GetText():ToString() end) or ""
end

---------------------------------------------------------------- running things

local env = setmetatable({}, { __index = _G })
env.Ext = Ext
env.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[i] = type(v) == "string" and v or Ext.Str(v)
    end
    out(table.concat(parts, "  "))
end

local BUILTIN = {
    help = function(arg)
        out("Type Lua and press Enter. Results are printed. Up/Down for history, ` or Esc closes.")
        out("Commands: help [word], clear, version, history, mods, reload [mod id], events")
        out(Ext.Help(arg ~= "" and arg or nil))
    end,
    clear = function() lines = {} refresh() end,
    version = function() out("HogwartsDevTools " .. (M.version or "?") .. ", Lua " .. _VERSION) end,
    history = function() for i, h in ipairs(history) do out(i .. "  " .. h) end end,
    mods = function() out(require("scriptmods").list_text()) end,
    reload = function(arg)
        local sm = require("scriptmods")
        if arg ~= "" then sm.reload(arg) else sm.reload() end
        out(sm.list_text())
    end,
    events = function() out(require("events").counts()) end,
}

function M.run(line, window)
    from_window = window and true or false
    local ok, err = pcall(M.run_inner, line)
    from_window = false
    if not ok then U.log("console error: %s", tostring(err)) end
end

function M.run_inner(line)
    line = (line or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if line == "" then return end
    if not from_window then out("> " .. line) end
    if history[#history] ~= line then history[#history + 1] = line end
    hist_pos = nil

    -- "reload Me.MyMod" is a command, "reload(...)" or "reload = 1" is Lua.
    local word, rest = line:match("^(%a+)$")
    if not word then word, rest = line:match("^(%a+)%s+([^=%(].*)$") end
    if word and BUILTIN[word] then
        BUILTIN[word](rest or "")
        return
    end

    -- A bare word that isn't a known name: say so instead of printing nil.
    if line:match("^[%a_][%w_]*$") and env[line] == nil then
        out("! unknown command '" .. line .. "'. Type help for the list.")
        return
    end

    local fn, err = load("return " .. line, "=console", "t", env)
    if not fn then fn, err = load(line, "=console", "t", env) end
    if not fn then out("! " .. tostring(err)) return end
    local res = table.pack(pcall(fn))
    if not res[1] then
        out("! " .. tostring(res[2]))
        return
    end
    for i = 2, res.n do out(Ext.Str(res[i])) end
end

---------------------------------------------------------------- the Windows console window

-- UE4SS opens a real console window when ConsoleEnabled = 1 in UE4SS-settings.ini.
-- A background loop waits for a typed line there and hands it to the game thread.
-- Nothing in the background loop touches the game or the UI, only the console handle.
function M.start_window()
    local inp = io.open("CONIN$", "r")
    if not inp then
        U.log("console: no Windows console to read from. Set ConsoleEnabled = 1 in UE4SS-settings.ini")
        return
    end
    win_out = io.open("CONOUT$", "w")
    if win_out then
        win_out:write("\nHogwartsDevTools console. Click here, type Lua and press Enter. Type help for the list.\n")
        win_out:flush()
    end
    LoopAsync(50, function()
        local line = inp:read("l")
        if line == nil then return true end
        if line:match("%S") then
            ExecuteInGameThread(function() M.run(line, true) end)
        end
        return false
    end)
end

---------------------------------------------------------------- keys (called by main)

function M.toggle()
    if M.open then M.close() return end
    if not build() then U.log("console: could not build the UI") return end
    M.open = true
    ui.set_interactive(true)
    ui.show_box(out_box, true)
    U.try(function() in_box.border:SetVisibility(0) end)
    set_input("")
    refresh()
    focus_input()
end

function M.close()
    if not M.open then return end
    M.open = false
    ui.show_box(out_box, false)
    U.try(function() in_box.border:SetVisibility(1) end)
    ui.set_interactive(false)
    release_input()
end

function M.enter()
    local line = get_input()
    set_input("")
    M.run(line)
    focus_input()
end

function M.history_step(dir)
    if #history == 0 then return end
    hist_pos = (hist_pos or (#history + 1)) + dir
    if hist_pos < 1 then hist_pos = 1 end
    if hist_pos > #history then
        hist_pos = nil
        set_input("")
    else
        set_input(history[hist_pos])
    end
    focus_input()
end

return M
