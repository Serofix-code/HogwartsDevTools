-- Ctrl+B saves where you stand, Ctrl+N takes you back. Survives restarts.
local data = Ext.Mod.GetData()

Ext.Input.Bind("B", function()
    data.mark = Ext.Player.GetPosition()
    Ext.Mod.SaveData()
    print("saved this spot")
end, "CONTROL")

Ext.Input.Bind("N", function()
    if data.mark then Ext.Player.Teleport(data.mark) end
end, "CONTROL")
