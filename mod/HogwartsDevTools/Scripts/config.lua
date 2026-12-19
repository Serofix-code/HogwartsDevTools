-- Settings for HogwartsDevTools. Edit and press Ctrl+R in game (UE4SS hot reload) to apply.
-- Turn the panel and overlay off before Ctrl+R, or the old ones stay on screen until restart.
-- Key names are the ones from UE4SS's Key table, like "F5", "NUM_ONE", "INS".
-- F1 to F4 switch spell sets in the game, so the defaults stay away from them.

return {
    keys = {
        panel   = "F5",   -- dev panel in the top left
        overlay = "F6",   -- text over NPC heads
        noclip  = "F7",   -- fly through walls
        freecam = "F8",   -- detached camera, the player stays put
        inspect = "F9",   -- write details of the NPC you look at into UE4SS.log
        lockprobe = "F10", -- write details of the open lockpick minigame into UE4SS.log
        unlock  = "F11",  -- open the closest locked lock (range in lockpick below)
    },

    overlay = {
        max_distance_m = 40,   -- NPCs further away are skipped
        max_npcs = 16,         -- closest ones win
        refresh_ms = 300,      -- how often the text is rebuilt (positions update every frame)
        scan_ms = 3000,        -- how often the NPC list is searched again
        font_size = 10,
        head_offset_cm = 35,   -- how far above the capsule top the box sits
        show_player = false,
    },

    -- Each field can be switched off on its own. If the game crashes with the
    -- overlay on, turn these off one by one to find the read that causes it.
    fields = {
        name = true,
        actor = true,
        health = true,
        state = true,
        task = true,
        animation = true,
        distance = true,
        lod = true,
    },

    noclip = {
        speed = 1200,          -- cm per second. Shift x4, Alt x0.25
    },

    freecam = {
        speed = 1200,          -- cm per second. Shift x4, Alt x0.25, mouse wheel changes it
        look_sensitivity = 2.5,
        smoothing = 10,        -- higher stops and starts faster, 0 turns smoothing off
        invert_y = false,
    },

    lockpick = {
        range_m = 6,                     -- F11 opens the closest locked lock within this range
        respect_alohomora_level = false, -- true: only open locks your Alohomora level allows
        open_door = true,                -- also swing the door or lid open
        throw_lock = true,               -- the padlock pops off like after the minigame
        from_minigame = false,           -- tell the game it was solved in the minigame (untested)
    },

    panel = {
        x = 20,
        y = 160,
        font_size = 10,
    },
}
