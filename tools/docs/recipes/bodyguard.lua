-- Look at someone and press Ctrl+G. They keep showing up next to you.
local guard

Ext.Input.Bind("G", function()
    guard = Ext.NPC.GetTarget()
    print(guard and ("following you: " .. Ext.NPC.GetName(guard)) or "nobody in the middle of the screen")
end, "CONTROL")

Ext.Timer.RepeatEvery(2000, function()
    if not guard or not Ext.Reflection.IsValid(guard) then return end
    local info = Ext.NPC.Info(guard)
    if info and info.Distance and info.Distance > 6 then
        local me = Ext.Player.GetPosition()
        Ext.NPC.Teleport(guard, me.X + 200, me.Y, me.Z)
    end
end)
