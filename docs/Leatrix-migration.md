# Personal Leatrix Plus migration

Selected behavior and data were adapted from Leatrix Plus 12.1.09 by Leatrix with author permission for this personal addon. The preset captures the active settings reviewed on October 14, 2026. Runtime operation does not require Leatrix Plus.

## Included

- Camera distance factor 2.6.
- Weather density High (3), including raid weather.
- Trading Post combat-preview animation unchecked by default.
- Dungeon/raid proposal and battleground entry countdowns.
- Dressing-room item-removal buttons, hidden model positioning controls, and model zoom multiplier 3.
- System-default audio output, with device-change restarts deferred until movies/cinematics finish.
- Emote muting while resting, in pet battles, and in Leatrix's selected social areas.
- The 15 game-sound and 26 mount-sound categories selected in the captured profile.
- An additional enabled **DK Horsemen** game-sound category: 1366181, 1366182, 1366183, and 1366184.
- The 24 selected profession, toy, holiday, and item transformation categories. Fishing appearance stays visible during fishing and is removed afterward; cancellation waits until combat ends.

The October 30 minimap migration adds the active minimap preset: square shape, black border width 3, cluster scale 1.1, unclamped positioning, and mouseover addon buttons. The addon compartment menu stays visible. Original custom buttons retain their own handlers rather than being replaced with proxy icons. LibDBIcon is optional; no Leatrix runtime dependency is added.

Disabled parent features and obsolete saved settings were excluded. The preset supplies initial defaults. Later changes in WhatevrOCD remain saved across reloads and are not replaced by another import.

## Settings

- **Blizzard UI:** Maximum Camera Zoom, Environment, Trading Post.
- **HUD Indicators:** Queue Entry Countdowns.
- **Audio:** output device, emotes, and individual sound categories.
- **Appearance:** transformation removal and individual categories.
- **Dressing Room:** enable switch, item buttons, model zoom speed.
- **Map > Minimap:** enhancement switch, square shape, mouseover buttons, edge positioning, scale, and border width. Frame changes wait until combat ends.

## Handover from Leatrix Plus

Disable Leatrix Plus and reload to hand over the minimap. Alternatively, turn off Enhance Minimap in Leatrix and reload. WhatevrOCD waits while loaded Leatrix has Enhance Minimap enabled. Other transferred features should also remain off in Leatrix: Enhance Dressup, Show Ready Timer, Set Weather Density, Max Camera Zoom, Silence Rested Emotes, Keep Audio Synced, Mute Game Sounds, Mute Mount Sounds, and Remove Transforms. WhatevrOCD does not edit Leatrix's saved settings.

## In-game checks

1. Verify the imported selections and values in WhatevrOCD settings.
2. Check camera zoom, world/raid weather, and the Trading Post preview checkbox.
3. Open the dressing room and remove individual items; check character, mount, pet, and transmog preview zoom. Disable/re-enable the enhancement and verify original controls return.
4. Trigger dungeon and PvP queue prompts. Confirm timers stop when the prompt closes or the feature is disabled.
5. Test selected sound categories, resting, a pet battle, and changing the system output device during and after a movie.
6. Apply a selected transformation outside combat and during combat, and check fishing gear through channel completion.
7. Disable LTP and reload. Check square shape, border, 110% scale, Edit Mode edge placement, mouseover buttons (including Zygor, WIM and other custom icons), and addon compartment access. Test FarmHud and minimap rotation. Disable/re-enable WhatevrOCD's minimap enhancement and verify restoration; reload and switch characters to verify saved choices.
