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
        lockprobe = "F10", -- write lock and nearby puzzle door details into UE4SS.log
        console = "OEM_THREE", -- the ` / ~ key under Esc: Lua console
        trainer = "INS",       -- Insert: trainer menu
        unlock  = "F11",  -- solve the closest Arithmancy door, or open the closest lock
    },

    -- Hold Ctrl with these for time controls.
    time_keys = {
        speed = "F5",         -- cycle game speed (see time.speeds)
        freeze_all = "F6",    -- freeze every NPC and creature, you keep moving
        hour_back = "F7",     -- time of day back
        hour_forward = "F8",  -- time of day forward
    },

    -- Hold Shift with these to act on the NPC in the middle of the screen.
    npc_keys = {
        freeze = "F5",        -- freeze or unfreeze them
        heal = "F6",          -- full health
        knock_out = "F7",     -- health to 0 (story characters may not like this, save first)
        bring = "F8",         -- put them 2 m in front of you
    },

    time = {
        speeds = { 0.5, 0.25, 0.1, 2.0, 1.0 }, -- Ctrl+F5 steps through these
        hour_step = 1,                         -- hours per Ctrl+F7 / Ctrl+F8
    },

    console = {
        x = 20, y = 20,       -- top left corner
        width = 1100,
        lines = 22,           -- output lines shown
        windows_console = true, -- also take commands typed in the UE4SS console window (needs ConsoleEnabled = 1)
        font_size = 11,
    },

    trainer = {
        x = 20, y = 380,
        font_size = 12,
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
        range_m = 6,                     -- F11 looks this far for a door or lock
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
