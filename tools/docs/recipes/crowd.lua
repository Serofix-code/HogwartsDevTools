-- After each loading screen, how many characters are around.
Ext.Events.SessionLoaded:Subscribe(function(map)
    Ext.Timer.WaitFor(5000, function()
        print(map .. ": " .. #Ext.NPC.GetAll() .. " characters loaded")
    end)
end)
