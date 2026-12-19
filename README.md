# HogwartsDevTools

A UE4SS Lua mod for Hogwarts Legacy with dev tools and a Lua console: a debug panel, info boxes over NPC heads, noclip, a freecam, a trainer menu, time controls, NPC tools, an instant lock opener and an Arithmancy door solver.

Tested on the Steam version, build 1.0.2206568, with UE4SS 4.0.0.

## Keys

| Key | What it does |
|---|---|
| F5 | Dev panel: map, FPS, player and camera position, rotation, what's on |
| F6 | NPC overlay: name, actor, health, state, behavior tree, animation, distance, LOD |
| F7 | Noclip. WASD to move, Space/E up, Ctrl/Q down, Shift fast, Alt slow |
| F8 | Freecam with the same controls. Mouse wheel changes the speed |
| F9 | Writes everything about the NPC in the middle of the screen to `UE4SS.log` |
| F10 | Writes lock and nearby puzzle door details to `UE4SS.log` |
| F11 | Solves the closest Arithmancy door, or else opens the closest locked door or chest (6 m) |
| Ctrl+F9 | Full `.jmap` reflection dump of the game. Takes a while |
| ` | Lua console |
| Insert | Trainer menu. Arrow keys and Enter |
| Ctrl+F5 | Game speed: 0.5x, 0.25x, 0.1x, 2x, 1x |
| Ctrl+F6 | Freeze every NPC and creature, you keep moving |
| Ctrl+F7 / Ctrl+F8 | Time of day one hour back / forward |
| Shift+F5 | Freeze or unfreeze the NPC in the middle of the screen |
| Shift+F6 | Heal that NPC |
| Shift+F7 | Knock that NPC out. Save first if it's a story character |
| Shift+F8 | Bring that NPC in front of you |

F1 to F4 switch spell sets in the game, so the mod stays off those. You can change every key in `config.lua`.

## Console

With `ConsoleEnabled = 1` a Windows console window opens next to the game. Click into it, type Lua and press Enter, the result prints right there. There's also an in-game version: press ` to open it. Type Lua, press Enter and the result shows up. Up/Down goes through what you typed before, ` or Esc closes it. Type `help` for every command, or `help npc` to filter.

```lua
Ext.Time.SetHour(20)
Ext.NPC.Info()
for _, n in ipairs(Ext.NPC.GetNearby(20)) do print(Ext.NPC.GetName(n), Ext.NPC.GetHealth(n)) end
Ext.Dump(Ext.NPC.GetTarget())
Ext.Timer.RepeatEvery(1000, function() print(Ext.Time.GetHour()) end)
```

There's Ext.Player, Ext.NPC, Ext.Time, Ext.World, Ext.Camera, Ext.Debug, Ext.Reflection, Ext.Timer, Ext.Events.Tick and Ext.Dump so far. The game only moves time forward, so going back an hour skips ahead 23 hours like waiting would.

## Install

1. Get [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS/releases) 4.0.0 or newer and put `dwmapi.dll` and the `ue4ss` folder into `Hogwarts Legacy\Phoenix\Binaries\Win64`.
2. Open `ue4ss\UE4SS-settings.ini` and set:
   ```ini
   [EngineVersionOverride]
   MajorVersion = 4
   MinorVersion = 27

   [Hooks]
   HookProcessConsoleExec = 0
   ```
   The console hook crashes this game, so keep it off. For the console window also set this under `[Debug]`:
   ```ini
   ConsoleEnabled = 1
   ```
3. Copy the `HogwartsDevTools` folder into `ue4ss\Mods`, or run `install.ps1` from this repo.
4. Make sure `ue4ss\Mods\mods.txt` has the line `HogwartsDevTools : 1`.

I'd also turn off the stock UE4SS mods in `mods.txt`. Some of them don't get along with each other on this game.

To remove it, delete the `HogwartsDevTools` folder. To remove UE4SS too, delete `dwmapi.dll` and the `ue4ss` folder.

## Settings

Everything is in `Scripts/config.lua`: keys, overlay range and size, which overlay lines to show, noclip and freecam speed, mouse sensitivity, and how far F11 reaches and how it opens locks. Set `respect_alohomora_level = true` if you only want F11 to open locks your Alohomora level allows.

With `EnableHotReloadSystem = 1` in the UE4SS settings, Ctrl+R reloads the mod after you change something. Turn the panel and overlay off first, or the old boxes stay on screen until you restart.

## Good to know

- NPCs in this game have no AI controller. The overlay shows their behavior tree instead of a task.
- LOD is only a forced LOD. The real LOD level isn't readable from Lua on UE 4.27.
- The animation line shows the playing montage, or else the anim blueprint. Reading the state machine name crashes this game, so the mod doesn't.
- The freecam follows the game's camera rotation, so the game's own up/down limit still applies.
- Single player only. Don't use it anywhere online.

## License

The source code is public. See [LICENSE](LICENSE) for what you can do with it.

UE4SS is made by the UE4SS team and has its own license. It's not included here.
