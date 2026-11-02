# EnhanceQoL sound migration

Captured the enabled selections from account `57246143#2`, Default profile, EnhanceQoL 13.16.1 on October 31, 2026.

All 31 selections (446 unique sound file IDs) are covered. Existing matching mount groups are reused; trains and bikes gain the missing IDs. Twenty-five additional groups are enabled by default. Unselected EnhanceQoL sounds and extra event playback are not enabled.

WhatevrAudio computes one union of all enabled groups, so disabling a group never unmutes a sound still selected by another. Muting is applied on configuration changes and released on module shutdown; no polling or combat event handlers are needed for these selections.

## Selected groups

| EnhanceQoL key | Label | WhatevrOCD key | IDs |
| --- | --- | --- | --- |
| `sounds_class_class_warlock_succubus_butt_slap` | Succubus whip | `sounds_class_class_warlock_succubus_butt_slap` | 2 |
| `sounds_class_class_warlock_summon_felguard` | Summon Felguard | `sounds_class_class_warlock_summon_felguard` | 4 |
| `sounds_class_class_warlock_summon_imp` | Summon Imp | `sounds_class_class_warlock_summon_imp` | 1 |
| `sounds_class_class_warlock_summon_succubus` | Summon Succubus | `sounds_class_class_warlock_summon_succubus` | 4 |
| `sounds_dungeon_cinderbrew_meadery_npc` | Cinderbrew Meadery NPCs | `sounds_dungeon_cinderbrew_meadery_npc` | 23 |
| `sounds_dungeon_den_of_nalorakk_zuljarra` | Zul'Jarra (Den of Nalorakk) | `sounds_dungeon_den_of_nalorakk_zuljarra` | 34 |
| `sounds_dungeon_dundun` | Abundance (Dundun talking head only) | `sounds_dungeon_dundun` | 3 |
| `sounds_dungeon_mechagon_npc` | Mechagon Workshop NPCs | `sounds_dungeon_mechagon_npc` | 33 |
| `sounds_dungeon_priory_of_the_sacred_flame_npc` | Priory of the Sacred Flame NPCs | `sounds_dungeon_priory_of_the_sacred_flame_npc` | 11 |
| `sounds_dungeon_rookery_npc` | Rookery NPCs | `sounds_dungeon_rookery_npc` | 10 |
| `sounds_dungeon_stonevault` | The Stonevault | `sounds_dungeon_stonevault` | 3 |
| `sounds_dungeon_valeera` | Delves (Valeera in-combat comments) | `sounds_dungeon_valeera` | 39 |
| `sounds_dungeon_windrunner_spire_lirath_windrunner` | Lirath Windrunner (Windrunner Spire) | `sounds_dungeon_windrunner_spire_lirath_windrunner` | 28 |
| `sounds_dungeon_xalatath` | Xal'atath voice lines in dungeons | `sounds_dungeon_xalatath` | 26 |
| `sounds_emotes_train` | Train emotes | `MuteTrains` | 59 |
| `sounds_misc_eating` | Eating | `sounds_misc_eating` | 1 |
| `sounds_mounts_banlu` | Ban-Lu | `MuteBanLu` | 25 |
| `sounds_mounts_grand_expedition_yak` | Grand Expedition Yak Merchants | `MuteTravelers` | 14 |
| `sounds_mounts_mount_chopper` | Chopper | `MuteBikes` | 16 |
| `sounds_mounts_mount_g99_breakneck` | G-99 Breakneck | `sounds_mounts_mount_g99_breakneck` | 38 |
| `sounds_mounts_mount_mimiron_head` | Mimiron's Head | `MuteGyrocopters` | 4 |
| `sounds_mounts_mount_storm_gryphon` | Storm Gryphon summoning | `MuteDragonriding` | 13 |
| `sounds_mounts_mount_the_dreadwake` | The Dreadwake | `sounds_mounts_mount_the_dreadwake` | 12 |
| `sounds_mounts_peafowl` | Peafowl cry | `sounds_mounts_peafowl` | 4 |
| `sounds_mounts_soundMutePterodactyl` | Night Pterrorwing | `sounds_mounts_soundMutePterodactyl` | 16 |
| `sounds_mounts_wonderwing_20` | Wonderwing 2.0 squeak | `sounds_mounts_wonderwing_20` | 5 |
| `sounds_professions_alchemy` | Alchemy | `sounds_professions_alchemy` | 3 |
| `sounds_professions_herbalism` | Herbalism | `sounds_professions_herbalism` | 4 |
| `sounds_professions_mining` | Mining | `sounds_professions_mining` | 5 |
| `sounds_professions_skinning` | Skinning | `sounds_professions_skinning` | 3 |
| `sounds_trinkets_soundMuteGazeOfTheAlnseer` | Gaze of the Alnseer | `sounds_trinkets_soundMuteGazeOfTheAlnseer` | 3 |
