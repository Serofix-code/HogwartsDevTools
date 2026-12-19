-- Arithmancy doors (the ones with the animal symbols and two number dials).
--
-- BP_Arithmancy_Door_C has OddDice and EvenDice (BP_ArithmancyDice_C), PuzzleSolved, CheckSolved
-- and PuzzleSovled (sic). Each dial knows its own answer in SolvedDiceValue, has a Solved flag and
-- SetSolved, and its anim blueprint shows the current number in DiceValue.
--
-- F11 near an unsolved door: turns both dials to their answer and calls PuzzleSovled, which
-- opens the door. PuzzleSolved stays false after that, so opened doors are remembered here to
-- keep a second press from opening it again.

local U = require("util")
local cfg = require("config")

local M = {}

local function find_function(obj, fname)
    local found
    local cls = U.try(function() return obj:GetClass() end)
    while U.valid(cls) and not found do
        U.try(function()
            cls:ForEachFunction(function(f)
                if not found and f:GetFName():ToString() == fname then found = f end
            end)
        end)
        cls = U.try(function() return cls:GetSuperStruct() end)
    end
    return found
end

-- Returns the list of parameter names, or nil if the function doesn't exist.
local function params(obj, fname)
    local f = find_function(obj, fname)
    if not f then return nil end
    local list = {}
    U.try(function()
        f:ForEachProperty(function(p)
            local t = U.try(function() return p:GetClass():GetFName():ToString() end) or "?"
            local n = p:GetFName():ToString()
            -- Blueprint functions list their local variables here too.
            if not (n:find("^CallFunc_") or n:find("^K2Node_") or n:find("^Temp_")) then
                list[#list + 1] = n .. ": " .. t
            end
        end)
    end)
    return list
end

-- Calls obj:fname() only if it exists and takes nothing.
local function call_plain(obj, fname)
    local p = params(obj, fname)
    if not p then
        U.log("arithmancy: %s has no %s", U.class_name(obj), fname)
        return false
    end
    if #p > 0 then
        U.log("arithmancy: %s takes (%s), not calling it", fname, table.concat(p, ", "))
        return false
    end
    local ok, err = pcall(function() obj[fname](obj) end)
    if not ok then U.log("arithmancy: %s failed: %s", fname, tostring(err)) end
    return ok
end

local hooked = false
local function hook_once(door, dice)
    if hooked then return end
    hooked = true
    local function hook(obj, fname)
        local cls = U.try(function() return obj:GetClass():GetFullName() end)
        if not cls then return end
        local path = cls:gsub("^%S+%s+", "") .. ":" .. fname
        local n = 0
        local ok = pcall(function()
            RegisterHook(path, function()
                n = n + 1
                if n <= 20 then U.log("arithmancy: call %s #%d", fname, n) end
            end)
        end)
        if not ok then U.log("arithmancy: could not hook %s", path) end
    end
    for _, f in ipairs({ "CheckSolved", "PuzzleSovled", "InteractionInitiated" }) do hook(door, f) end
    if dice then
        for _, f in ipairs({ "SetSolved", "InteractionInitiated" }) do hook(dice, f) end
    end
end

local function closest_door()
    local pawn = U.pawn()
    local ploc = pawn and U.try(function() return U.to_vec(pawn:K2_GetActorLocation()) end)
    if not ploc then return nil end
    local best, best_d = nil, cfg.lockpick.range_m * 100
    for _, door in ipairs(FindAllOf("BP_Arithmancy_Door_C") or {}) do
        if U.valid(door) then
            local loc = U.try(function() return U.to_vec(door:K2_GetActorLocation()) end)
            local d = loc and U.dist(loc, ploc)
            if d and d < best_d then best, best_d = door, d end
        end
    end
    return best, best_d
end

local function dial_info(dice)
    local answer = U.try(function() return dice.SolvedDiceValue end)
    local shown = U.try(function() return dice.AnimBP.DiceValue end)
    local solved = U.try(function() return dice.Solved end)
    return answer, shown, solved
end

local opened = {}

-- Returns true if a door was in range (so F11 doesn't also go looking for locks).
function M.solve_closest()
    local door, d = closest_door()
    if not door then return false end
    local name = U.name(door)
    if U.try(function() return door.PuzzleSolved end) == true then
        U.log("arithmancy: %s (%.1f m) is already solved", name, d / 100)
        return false
    end
    if opened[name] then
        U.log("arithmancy: %s was already opened", name)
        return false
    end

    local dials = {}
    for _, key in ipairs({ "OddDice", "EvenDice" }) do
        local dice = U.try(function() return door[key] end)
        if U.valid(dice) then dials[#dials + 1] = { key = key, dice = dice } end
    end
    U.log("arithmancy: solving %s, %.1f m, puzzle %s", name, d / 100,
        tostring(U.try(function() return door.PuzzleNumber end)))
    if #dials ~= 2 then
        U.log("arithmancy: expected 2 dials, found %d, stopping", #dials)
        return true
    end
    hook_once(door, dials[1].dice)

    for _, dl in ipairs(dials) do
        local answer, shown, solved = dial_info(dl.dice)
        U.log("arithmancy: %s answer %s, showing %s, solved %s", dl.key, tostring(answer), tostring(shown), tostring(solved))
        if type(answer) == "number" then
            -- Turn the dial to the right number so the door looks right too.
            U.try(function() dl.dice.AnimBP.DiceValue = answer end)
        end
    end

    if call_plain(door, "PuzzleSovled") then
        opened[name] = true
        U.log("arithmancy: %s opened", name)
    end
    return true
end

return M
