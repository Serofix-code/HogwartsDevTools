-- Drop under 30% health and the world slows down for 3 seconds.
Ext.Events.PlayerHealthChanged:Subscribe(function(old, new)
    local _, max = Ext.Player.GetHealth()
    if max and new < old and new < max * 0.3 then
        Ext.Time.SetSpeed(0.3)
        Ext.Timer.WaitFor(3000, function() Ext.Time.SetSpeed(1) end)
    end
end)
