-- Prints Ext._docs as tab separated lines, with the game functions stubbed out.
-- Used by build.py: lua api_dump.lua <path to Scripts>
package.path = arg[1] .. "/?.lua;" .. package.path
Key = setmetatable({}, { __index = function(_, k) return k end })
ModifierKey = { CONTROL = 1, SHIFT = 2, ALT = 3 }
function RegisterKeyBind() end
function ExecuteInGameThread(f) f() end
function LoopInGameThreadWithDelay() end
function StaticFindObject() end
function FindAllOf() end
function FindFirstOf() end
package.preload["UEHelpers"] = function() return {} end
print = function() end
local Ext = require("ext")
for _, d in ipairs(Ext._docs) do io.write(d[1], "\t", d[2], "\n") end
