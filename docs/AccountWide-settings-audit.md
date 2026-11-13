# Account Wide Interface Settings: Whutevr migration audit

The character preference and client-portability decisions are complete. All graphics settings and all other reviewed unowned client settings stay per PC. The approved replacement is now implemented with source-addon ownership gating. In-game handover and effect/persistence verification remain pending; see [implementation and handover](AccountWide-migration.md).

Baseline: **Whutevr - Tichondrius**, source profile **Default**, installed **AccWideUILayoutSelection v2.5.2**. Permanent addons: **Chattynator, Platynator, CooldownManagerCentered, BetterPersonalResourceDisplay**. Existing WhatevrOCD controllers remain owners of their features.

The [complete CVar ledger](AccountWide-cvar-ledger.md) lists all 507 entries once. The [canonical JSON inventory](AccountWide-cvar-audit.json) preserves exact snapshots, selected values/modes, explicit omissions, owners, PC decisions and implementation requirements. Its schema version describes this audit data, not the addon's runtime SavedVariables schema.

## Current decisions

| Character-replay disposition | CVars |
| --- | --- |
| Selected sharing policies | **79** |
| Explicit user omissions | **48** |
| Direct existing addon/controller owners | **30** |
| Additional Platynator renderer/scale exclusions | **6** |
| Other native server-account settings | **7** |
| Other client-scoped settings; no character replay | **337** |
| **Total inventory** | **507** |

The reference identifies 145 server-character, 16 server-account and 346 client-scoped entries. Within the 145 character entries, 12 direct owners + 6 renderer exclusions + 48 explicit omissions + 79 selections account for every key. There are no unanswered character CVar decisions.

Of the 79 selected policies, **73 have reviewed replacement values**, **two merge tutorial progress**, and **four use Whutevr-captured camera values, already present in this installation**. Preserve all subsequent user changes; the preset is a migration seed.

**All 337 unowned client entries explicitly stay per PC:** 277 graphics, 53 audio, four nameplate, one soft-targeting, camera bobbing and the minimap tracking dropdown. The user selected all graphics as a group and answered No for the remaining audio/nameplate/targeting entries. **No cross-PC transfer or generic client replay is selected.** Existing owners and native server-account storage retain their separate treatment.

The large graphics/audio lists are source-addon behavior, not new replacement requirements: installed SaveFunction.lua reads System_Graphics/System_Audio via GetCVar and LoadFunction.lua reapplies saved values via SetCVarIfChanged. Whutevr has both categories enabled, with 279 graphics and 60 audio saved entries. Reviewing every internal field as a potential cross-PC feature expanded the discussion unnecessarily; omitting these categories needs no exporter, hardware profile, or engine-tuning implementation.

**FindCrafter auto-join is omitted.** Preserve existing channel membership and Chattynator's windows; no new channel manager is selected.

## Explicit omissions

Later instructions omit all party/raid frame syncing (27 earlier approvals) and all PvP-related syncing (13 further approvals). Together with the eight previous omissions, 48 CVars are excluded. PvP exclusions cover all ten arena/PvP settings, the honor-bar preference, battleground calendar filter and battlefield map. The two unrelated global/target preferences in the source raidFrames group remain shared.

| Preference | CVar / behavior | Handling |
| --- | --- | --- |
| Next-spell assisted-combat highlight | `assistedCombatHighlight` | No generic capture/application; do not force the snapshot's off value |
| Interrupt/school-lockout display mode | `lossOfControlInterrupt` | Preserve the character's native mode |
| Disarm display mode | `lossOfControlDisarm` | Preserve the character's native mode |
| Full loss-of-control display mode | `lossOfControlFull` | Preserve the character's native mode |
| Root display mode | `lossOfControlRoot` | Preserve the character's native mode |
| Silence display mode | `lossOfControlSilence` | Preserve the character's native mode |
| Empty legacy raid position | `raidFramesPosition` | Exclude; no automatic Edit Mode layout selection/sync |
| Legacy raid-only dispel filter | `showDispelDebuffs` | Exclude standalone replay of the old value |
| Custom-channel auto-join | FindCrafter | Do not automatically join or leave channels |
| PvP settings | Ten arena/PvP CVars, showHonorAsExperience, calendarShowBattlegrounds, showBattlefieldMinimap | Do not capture/apply; leave current values under native/existing control |

The loss-of-control **master banner remains enabled**. Reduced spell-alert animations with Single-Button Assistant remain **on**, independently of the omitted next-spell highlight.

## User overrides of Whutevr's snapshot

| Preference | CVar | Snapshot | Approved seed |
| --- | --- | --- | --- |
| Calendar raid resets | `calendarShowResets` | 0 / hidden | **1 / shown** |
| Ordinary skyriding races | `dragonRidingRacesFilter` | 0 / hidden | **1 / shown** |
| Pet-battle world quests | `showTamersWQ` | 1 / shown | **0 / hidden** |
| Archaeology dig sites | `digSites` | 1 / shown | **0 / hidden** |
| Auto-attack after assisting | `assistAttack` | 0 | **1 / on** |
| Stop auto-attack on target change | `stopAutoAttackOnTargetChange` | 0 | **1 / on** |

Use approvedValue, not savedValue, for these seeds. Earlier raid sorting/grouping approvals are superseded by the later instruction to omit all party/raid frame syncing.

## Selected behavior by group

| Group | Selected policy |
| --- | --- |
| Input | Mouseover cast on, auto self-cast on, empower tap off, automatic new-spell placement off. Auto-loot enable is already native account-wide; share the separate 150-millisecond interval. |
| Combat/soft targeting | All six target/attack settings and six character soft-target settings selected. Enemy soft targeting gamepad-only; friendly off; both arcs use normal targeting areas and both ranges 45. Stored friendly preferences are deliberately retained for later enablement. |
| Spell alerts and defensive HUD | Spell-activation overlays and External Defensives on. Overlay opacity already account-wide; CooldownManagerCentered owns the Cooldown Manager enable flag. |
| Damage Meter | Enabled, reset on entering a new instance on. No automatic legacy meter-window layout import. |
| Action bars | All extra bars 2-8 shown. Use one supported representation of the visibility mask/booleans. |
| Raid/party frames | Entirely omitted by the later user instruction. No frame CVars, Edit Mode adapters, layout saves, hooks or events are used. |
| Global/target UI | Global threat warnings always and normal target-frame aura filtering remain shared; these two unrelated preferences happen to be listed in the source raidFrames category. |
| Arena/PvP | Entirely omitted by the later user instruction, together with honor-bar replacement, battleground calendar events and the battlefield map. No current values are changed. |
| Maps/calendar | All 25 world-map and five calendar CVars selected, including quest-log open state. Preserve the exact chosen filters and overrides in JSON. |
| Minimap | Indoor/outdoor zoom 0 / fully zoomed out shared. Tracking-dropdown show-all remains per PC. |
| Miscellaneous UI/social | Eleven UI keys and allowing trades/channel invitations selected; the honor-bar preference is omitted. Guild filters/category use the saved defaults. Missing guild/neighborhood/location payloads do not create new settings or false values. |
| Tutorial progress | Merge both dismissed-progress fields; never replace a character's whole bitfield. |
| Camera | Four Whutevr-captured values are already saved locally. Missing values on a new installation capture automatically. Camera bobbing remains per PC. |
| Nameplates/PRD | Share PRD enable on, game-object distance 60, selected-target opacity 100%. Platynator/BPRD own rendering and visibility rules. |

## Camera and tutorial application modes

All four camera rows use **approvedMode=capture-whutevr**, **approvedValue=null**, capture character **Whutevr - Tichondrius**. All four values are now confirmed present in the local Interface Sync account store; the null policy seeds describe new-install behavior and do not clear existing captured values. Normal distance/pitch disagree between the source-addon snapshot (34.000072 / 43.199680) and character config (39 / 56.060940). Pet/vehicle historical values are also evidence only. Capture a qualified fresh baseline during migration, validate the current camera APIs, and skip these fields until seeds exist. Another character must never become their initial seed.

Both tutorial rows use **approvedMode=merge-seen**. Their approvedValue is seed progress only. Union seen completion with the character's current bits and preserve other writers such as Baganator. Verify the current bitfield adapter; never send the whole old snapshot as replacement.

All other selected rows default to replacement using their reviewed value. Live validation, combat/encounter deferral and source-owner gating remain required.

## Permanent ownership exclusions

| Owner | Exclusion |
| --- | --- |
| Chattynator | All native chat window/color/filter/font/tab/geometry imports and controls. Source automatic paths already guard against it. |
| Platynator | 25 direct CVar overlaps plus nameplate size/click/hit-region adapters; its temporary overrides must not become persistent generic preferences. |
| Platynator rendering | Four native cast/aura fields (`showVKeyCastbarOnlyOnTarget`, `showVKeyCastbarSpellName`, `nameplateShowCastBars`, `nameplateShowDebuffsOnFriendly`) are excluded because the native UnitFrame/cast bars are hidden and replaced. Two scale-distance fields are excluded because this profile forces minScale=maxScale=1. These six are additional behavior exclusions, not direct-write claims. |
| CooldownManagerCentered | `cooldownViewerEnabled`; it enables the native system itself. |
| BetterPersonalResourceDisplay | PRD presentation/visibility rules. Its enable prompt does not replace the explicitly selected shared `nameplateShowSelf=1` flag. |
| WhatevrOCD | `weatherDensity`, `RAIDweatherDensity`, `Sound_OutputDriverIndex`, conditional `Sound_EnableEmoteSounds`. Never turn captured temporary emote mute into a permanent base mute. |

Selected-target alpha is an engine setting, separate from the six hidden/native presentation exclusions, and is approved at 1. The four other non-overlap client nameplate keys explicitly stay per PC and receive no generic character replay.

Party/raid frame syncing is now excluded by user request, regardless of other enabled frame addons.

## Non-CVar payloads and unused machinery

| Payload / feature | Final treatment |
| --- | --- |
| Seven extra-bar booleans | Selected visibility duplicates mask 127; use one representation |
| Ten native chat windows and manual channel visibility | Omit under permanent Chattynator |
| FindCrafter membership restoration | Explicitly omitted; preserve existing memberships |
| Eight Blizzard channel policies | All default; no forced join/leave behavior to preserve |
| Nameplate geometry and click adapters | Delegate to Platynator; old per-type/self geometry is fallback data, not an active import target |
| Battlefield/zone map | Entirely omitted with PvP-related settings; no visibility synchronization, geometry import, frame access or addon-load adapter |
| Legacy damage-meter windows | Snapshot has old damageMeter.special; current manual loader expects absent retailTaintables.damageMeter. No automatic window import |
| Bag sorting | Category and experimental paths off; ignore stale stored sort direction |
| Guild/neighborhood invite and location visibility payloads | No saved values; no fabricated false values/new enforcement |
| Edit Mode layout selection/default opt-in | Excluded; Interface Sync has no Edit Mode APIs, adapters, layout writes, hooks or events |
| Modifier keys, custom CVar registry, experimental adapters, FCF close protection | Off; omit |
| Gamepad category path | Installed source does not support its category on Retail; native soft-target settings are separately selected |
| Screen-resolution/multiple-profile machinery | Resolution-specific mode off and one Default baseline; omit unused infrastructure |
| Minimap launcher | Hidden in source; existing WhatevrOCD settings shell suffices |

## All source category toggles

AceDB stores deviations from defaults. Resolving all 38 toggles yields 34 on, of which 33 have a supported Retail source path; gamepad is unsupported. Enabled does not establish a payload or active write. Each category's final treatment is below.

| Category | Source toggle | Treatment | Detail |
| --- | --- | --- | --- |
| `editModeLayout` | Off | omit-disabled | Off; no automatic layout selection or import. |
| `editModeOnByDefault` | Off | omit-disabled | Off; do not opt new characters/specs into Edit Mode syncing. |
| `actionBars` | On | keep-approved | All seven extra bars (2-8) approved as shown across characters. Saved visibility duplicates CVar mask 127; use one supported representation. |
| `nameplates` | On | partial-approved | 25 direct Platynator overlaps plus six native-renderer/scale-distance fields excluded. PRD enable 1, game-object distance 60 and selected-target alpha 1 approved. The four remaining client-only keys explicitly stay per PC and receive no generic character replay. |
| `raidFrames` | On | partial-approved | All party/raid frame settings and adapters are explicitly omitted. Two unrelated source-category settings remain shared: global threatWarning=3 and target-frame noBuffDebuffFilterOnTarget=0. The other 29 category entries are omitted, including the two previously declined legacy fields. |
| `blockChannelInvites` | On | keep-approved | blockChannelInvites=0 approved: allow chat-channel invitations across characters. |
| `blockGuildInvites` | On | omit-no-snapshot | Toggle on, no saved value. Do not turn missing data into false or copy a hypothetical behavior. |
| `blockTrades` | On | keep-approved | blockTrades=0 approved: allow trade requests across characters. |
| `blockNeighborhoodInvites` | On | omit-no-snapshot | Toggle on, no saved value. No current payload to migrate. |
| `locationVisibility` | On | omit-no-snapshot | Toggle on, no saved value. No current payload to migrate. |
| `autoLoot` | On | partial-approved | autoLootRate=150 milliseconds approved for sharing. autoLootDefault=1 already has native server-account storage; omit duplicate replay. |
| `softTarget` | On | partial-approved | All six per-character settings approved: enemy gamepad-only, friend off, both selection arcs 2 and ranges 45. The dormant friendly range/arc are intentionally included for later enablement. Client-scoped SoftTargetForce explicitly stays per PC and receives no generic character replay. |
| `tutorialTooltips` | On | keep-approved | Both tutorial progress fields approved with merge-seen policy. Use seed progress only for a union with existing completion; never replace whole bitfields. |
| `battlefieldMap` | On | omit-approved | Explicitly omitted with PvP-related settings. No battlefield/zone-map CVar, visibility control, geometry import or addon-load adapter remains. |
| `mouseoverCast` | On | keep-approved | enableMouseoverCast=1 approved for sharing across characters. |
| `selfCast` | On | keep-approved | autoSelfCast=1 approved for sharing, including future edits even though 1 matches the reference default. |
| `empowerTap` | On | keep-approved | empowerTapControls=0 approved for sharing, including future edits even though 0 matches the reference default. |
| `cooldownViewer` | On | omit-owner | CooldownManagerCentered unconditionally writes cooldownViewerEnabled=1 in refresh/enable paths. |
| `assistedCombat` | On | partial-approved | Next-spell highlighting omitted. Reduced spell-alert animations with Single-Button Assistant approved on (1), independently of next-spell highlighting. |
| `lossOfControl` | On | partial-approved | Master banner enabled (1) approved. User omitted all five event-type mode CVars; preserve per-character interrupt, disarm, full-control, root and silence modes. |
| `bagOrganisation` | Off | omit-disabled | Off; experimental syncs also off. Ignore stale sortBagsRightToLeft data. |
| `arenaFrames` | On | omit-approved | All ten arena/PvP settings explicitly omitted by the later user instruction. No arena frame, enemy-pet/cast-bar, PvP power/health/class-color or diminishing-returns preference is synchronized. |
| `spellOverlay` | On | partial-approved | displaySpellActivationOverlays=1 approved. Opacity already has native server-account storage; omit its generic replay. |
| `damageMeter` | On | keep-approved | damageMeterEnabled=1 and damageMeterResetOnNewInstance=1 approved for sharing. Legacy window data remains outside automatic layout migration. |
| `externalDefensives` | On | keep-approved | externalDefensivesEnabled=1 approved for sharing; retain the native buff tracker. |
| `worldMap` | On | keep-approved | All 25 saved map keys approved, including remembered quest-log open state 1. Ordinary races shown; pet-battle world quests and dig sites hidden are explicit overrides. |
| `minimap` | On | partial-approved | Indoor/outdoor zoom 0 approved for character sharing. Tracking-dropdown show-all explicitly stays per PC. |
| `calendarFilters` | On | partial-approved | Five filters remain shared: show raid resets, holidays, Darkmoon Faire and raid lockouts; hide weekly holidays. Battleground events are omitted with PvP settings. calendarShowResets=1 overrides the saved snapshot 0. |
| `camera` | On | partial-approved | Four camera-sharing policies use Whutevr-captured values, all already present in the local Interface Sync account store. Existing values are preserved; a new installation captures only missing values automatically. Policy seeds remain null. Bobbing stays per PC. |
| `gamepad` | On | omit-unsupported-path | Toggle defaults on but this installed source's gamepad path is not supported on Retail. Do not expand migration scope. |
| `combatMisc` | On | keep-approved | All six target/attack preferences approved. Auto-attack after an assist and stop auto-attack on target change are both explicitly changed from saved 0 to approved 1. Other approved values follow Whutevr. |
| `uiMisc` | On | partial-approved | Eleven saved UI preferences remain shared. Honor-bar replacement is explicitly omitted with PvP settings; other reviewed UI preferences retain their approved values. |
| `chatWindow` | On | omit-owner | Chattynator permanent; source already bypasses window save/load with it. No window/color/filter/settings migration. |
| `chatWindowPosition` | On | omit-owner | Chattynator permanent; omit native chat geometry paths and imports. |
| `chatChannels` | On | omit-approved | User declined FindCrafter auto-join. Existing channel membership is untouched; eight Blizzard join/leave policies are default and need no replacement manager. |
| `systemGraphics` | On | omit-approved | User explicitly chose to keep all graphics settings per PC. All 279 source entries are client-scoped: 277 unowned entries are explicitly local and two weather fields retain their existing controller. Omit generic graphics replay and cross-PC export, including stored raid overrides and internal engine/device values. |
| `systemAudio` | On | omit-approved | All 53 unowned client audio entries explicitly stay per PC. Five account CVars already follow the WoW account and two values retain existing controllers. Omit generic audio replay and cross-PC export. |
| `systemModifierKeys` | Off | omit-disabled | Off; no modifier binding migration. |

## Implementation and acceptance

The source saves its shared profile on database/profile shutdown (logout/reload), supports manual save/load, and begins staged loading after the first loading screen with a five-second delay. Relevant work is deferred in combat/encounters. It is not blanket continuous CVar enforcement, and later characters can replace its shared snapshot; Whutevr is our chosen migration seed.

1. The implemented controller has a versioned explicit registry of the 79 selected policies, with mode/owner/scope handling. Do not import the whole source profile or the 337 client entries. Existing source data stays intact.
2. Keep the replacement inactive while Account Wide remains owner. Seed reviewed literal values first; only Whutevr can provide the four pending camera seeds. Respect later user edits and character exclusions.
3. Apply only supported, writable changed values when their systems are ready. Validate live GetCVarInfo flags and protected/secure behavior, defer combat/encounter work, suppress capture during application, and avoid polling or capturing another addon's temporary overrides.
4. Validate the current camera adapters and tutorial merge. Party/raid frame policies and the entire Edit Mode integration are removed; prune old frame entries only from Interface Sync, leaving current game values in place.
5. Omit generic graphics/audio replay and cross-PC export. Honor all 337 explicit keep-per-PC decisions. FindCrafter auto-join is omitted; native account settings and established owners need no duplicate controls.
6. On Whutevr and a second character, test save/reload/login, later edits, missing seeds, locked/unsupported values, deferred application, owner coexistence, source handover and disable/re-enable behavior. Only then retire Account Wide Interface Settings.

## Evidence and verification

Inputs are persisted installed source and Whutevr/account/client saved data, not a live game inspection. The [generated CVar resource](https://github.com/Ketho/BlizzardInterfaceResources/blob/live/Resources/CVars.lua), blob `0149c56bceba39a92e59a8b628133834458c4737`, matches [12.1.5 build 70448 / Interface 120105](https://github.com/Ketho/BlizzardInterfaceResources/blob/live/README.md). Parse its main live table only, excluding PTR. All 507 keys occur in that reference and the installed 739-key registry; no removed key is established. Reference presence does not prove visible effect or live writeability.

The [CVar API definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/CVarDocumentation.lua) describe native storage, lock, secure and readonly flags. When both server-storage flags are false, that alone does not prove archiving; numeric default comparison uses tolerance 0.000001 and never establishes that future sharing is unnecessary.

Installed Platynator Display/Initialize.lua hides the native UnitFrame and unregisters native cast bars, CastText/CastBar/AurasNext render replacements, and Display/CVars.lua fixes both scale endpoints. [Blizzard nameplate unit frames](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_NamePlates/Blizzard_NamePlateUnitFrame.lua) and [auras](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_NamePlates/Blizzard_NamePlateAuras.lua) support that ownership split. [Compact raid containers](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.lua) expose group sorting; verify the current setting adapter. [Generated enum values](https://github.com/Ketho/BlizzardInterfaceResources/blob/live/Resources/LuaEnum.lua) identify RaidDispelDisplayType.DisplayAll=2.

Static validation reconciles all 507 unique rows, 27 saved groups, 38 toggles, scope/owner counts, all 79 selections, 48 CVar omissions, six additional renderer exclusions, 337 explicit per-PC decisions and the FindCrafter omission. No CVar selection or portability decisions remain unanswered. Camera values are already captured locally; in-game effect/persistence tests remain. The project-required sync is run after project-file changes. Interface Sync is implemented; manual game verification remains pending.
