-- Example script mod. Copy this folder, change the ID in mod.json and start from here.
-- print() writes to HogwartsDevTools.log and the console, with the mod's ID in front.
-- After editing, type "reload Serofix.ExampleMod" in the console. No restart needed.

local data = Ext.Mod.GetData()          -- kept between sessions in data.lua
data.sessions = (data.sessions or 0) + 1
Ext.Mod.SaveData()

Ext.Events.SessionLoaded:Subscribe(function(map)
    print("hello from " .. MOD.Name .. ", session " .. data.sessions .. ", map " .. map)
end)

Ext.Events.HourChanged:Subscribe(function(old, new)
    print(string.format("it's %02d:00 now", new))
end)

Ext.Events.NPCDied:Subscribe(function(npc)
    print(Ext.NPC.GetName(npc) .. " went down")
end)

-- Ctrl+J: info about the NPC in the middle of the screen.
Ext.Input.Bind("J", function()
    local info = Ext.NPC.Info()
    if info then print(info) else print("nobody in the middle of the screen") end
end, "CONTROL")

-- Runs when the mod is unloaded or reloaded. Events, timers and keys are removed for you.
function OnUnload()
    print("bye")
end
