for _, n in ipairs(Ext.NPC.GetNearby(30)) do local i = Ext.NPC.Info(n) print(i.Name, i.Health, i.Task, string.format("%.1f m", i.Distance or 0)) end
Ext.Time.SetHour(21)
Ext.Time.FreezeNPCs(true) Ext.Camera.Freecam(true)
Ext.Dump(Ext.NPC.GetTarget())
Ext.Reflection.GetFunctions(Ext.Player.Get())
Ext.Timer.RepeatEvery(1000, function() print(Ext.Player.GetHealth()) end)
