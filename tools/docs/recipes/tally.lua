-- Counts who you've taken down, kept between sessions.
local data = Ext.Mod.GetData()
data.downed = data.downed or {}

Ext.Events.NPCDied:Subscribe(function(npc)
    local name = Ext.NPC.GetName(npc)
    data.downed[name] = (data.downed[name] or 0) + 1
    Ext.Mod.SaveData()
    print(name .. " down, " .. data.downed[name] .. " so far")
end)
