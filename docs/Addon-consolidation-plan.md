# Addon migration plan: Whutevr

Reviewed November 4, 2026, using Whutevr as the baseline. CanIMogIt's selected tooltip features and Account Wide's approved Interface Sync policies are now implemented; the other migrations remain planned. See [CanIMogIt implementation and handover](CanIMogIt-migration.md).

The subsequent [Account Wide settings audit](AccountWide-settings-audit.md) supersedes the broad initial Interface Sync scope below. It covers all 38 toggles and 507 saved CVars, with a [per-key ledger](AccountWide-cvar-ledger.md) and [JSON inventory](AccountWide-cvar-audit.json). Chattynator, Platynator, CooldownManagerCentered, and BetterPersonalResourceDisplay are confirmed permanent. The character CVar review is complete: 79 sharing policies (all four camera values already captured locally), 48 explicit CVar omissions and six additional Platynator renderer exclusions. FindCrafter auto-join is omitted. All 337 unowned client entries explicitly stay per PC, including all graphics and audio client settings. No portability decisions remain pending and no graphics/audio replay or exporter is selected. Raid-reset entries are explicitly approved as shown, overriding the hidden source snapshot.

## Baseline and evidence

Use **Whutevr - Tichondrius** as the reference character. Its saved data is newer than the Whutevr copy on Proudmoore. The character's `AddOns.txt` enables all four requested addons, along with WhatevrOCD, Baganator, Masque, Chattynator, Platynator, and Transmog Upgrade Master.

Evidence comes from the installed Retail addons under `Interface/AddOns`, their account `SavedVariables`, and Whutevr's character directory under `WTF/Account/<account>/Tichondrius/Whutevr`. These are persisted settings, not a live inspection of WoW. The account-wide UI profile's latest save explicitly identifies `Whutevr-Tichondrius` as its source.

| Installed addon | Version inspected | Settings used for this plan | Proposed destination |
| --- | --- | --- | --- |
| Account Wide Interface Settings (`AccWideUILayoutSelection`) | v2.5.2 | Whutevr's `Default` AceDB profile, including inherited defaults | General > Interface Sync; existing feature owners retain their settings |
| Can I Mog It? (`CanIMogIt`) | 12.1.5-1 | Account-wide `CanIMogItOptions` | Tooltips > Collection Status |
| ExtraQuestButton | 120100.73-Release | Layout profiles; Whutevr's cache includes the `DK` layout | General > Quests > Quest Item Button |
| Skyriding Falcon (`Falcon`) | 0.8.11 | `FalconGlobalSettings`; global settings are enabled | Combat & HUD > Skyriding |

The destinations above are proposed sections in the existing settings pages, not new sidebar pages.

## 1. ExtraQuestButton

### Enabled behavior to preserve

- Contextual quest-item button with target-specific items taking precedence, followed by quest-item priority and distance selection.
- Distance threshold **1,000 yards**; `trackingOnly=false`, `zoneOnly=false`. Do not restrict the replacement to tracked quests: that would reduce the current scope.
- Button scale **1**, default artwork, artwork opacity **1**, cooldown text visible. All 28 saved layout profiles share these values; their positions differ.
- `DK` layout position: **BOTTOM**, x **-244.999725**, y **209.556168**. Resolve the active layout through the game at import time and preserve layout-specific positions rather than assigning this position to every layout.
- Whutevr binds **Z** to `EXTRAACTIONBUTTON1`; no dedicated ExtraQuestButton binding was found. Preserve the fallback to the extra-action binding, including both keys if two are configured.
- Native extra-action buttons retain priority over the fallback binding; the quest button hides during pet battles. Preserve item counts, cooldowns, range indication, tooltip, and Edit Mode movement.
- Masque profile `Default` skins the button with **Blizzard Modern - Dark**, with a backdrop. The saved `artworkStyle=Default` alone does not describe its final appearance.

The source also supplies item blacklists, target-item mappings, quest-item mappings, completion exceptions, map/coordinate fallbacks, and priority overrides in `data.lua`. These are part of selection parity even though they are not checkbox options.

### Implementation approach

Add an independently controlled quest-item module, proposed file `WhatevrQuestItemButton.lua`. Use a secure item-action button and secure visibility/binding handling. Coalesce quest, bag, target, zone, and tracking events with the existing deferred-work helpers. Refresh the candidate set on structural changes; run distance checks only while quest items are candidates, including candidates currently outside the threshold so movement can make them eligible.

Keep the displayed item and secure action consistent. Defer item attributes, bindings, position changes, and protected visibility changes until combat ends. Avoid combat-restricted range queries and secret target/aura values. Register a WhatevrOCD Masque group and seed its appearance without editing Masque's source-addon group. Preserve layout create/rename/delete behavior, using LibEditMode if needed after checking existing bundled dependencies.

**Acceptance:** On Whutevr, test Z with and without a real extra-action button, target-specific items, two eligible quests, out-of-range movement, untracked quests, completed/abandoned quests, item depletion, pet battles, layout changes, and entering combat during a candidate change. Disable/re-enable and reload without stale bindings or actions. A replacement limited to native quest special items is an intermediate implementation, not a full replacement.

**Effort:** Medium; secure input and selection exceptions are the main work.

## 2. Skyriding Falcon

### Enabled behavior to preserve

| Setting | Active global value |
| --- | --- |
| Presentation | Clean style; speed bar plus vigor/charge cells |
| Dimensions | Cell width 36; speed height 14; charge height 14; padding 0; positions not swapped |
| Position | BOTTOM, x -11.213684, y 279.521332; scale 1 |
| Speed text | Visible; ARIALN, size 14, right aligned |
| Visibility | Hide when grounded and fully charged; no additional bar-hiding flags |
| Second Wind | Enabled, represented with the charge bars |
| Whirling Surge | Always show while the HUD is eligible; right anchor; size 28; display cooldown |
| Colors | Separate low-speed, Thrill, ground-skimming, vigor, and Second Wind colors; speed colors do not recolor vigor |
| Surface | Falcon Smooth texture, dark background/border, shadow alpha 0.4, inside glow alpha 0 |
| Falcon sound muting | No selections (`mutedSoundsBitfield=0`) |

The older `Modern` and `BlizzUI2026` profiles contain different positions and grounded visibility. They are inactive because `FalconGlobalSettingsEnabled=true`. Likewise, old `whirlingSurgeMode` fields do not override the current `BuffSettings.Visibility=3` behavior.

### Implementation approach

Add a separate Skyriding controller, proposed file `WhatevrSkyriding.lua`. Preserve the global profile rather than importing obsolete layout profiles as active preferences. Use guarded gliding, spell-charge, and cooldown queries for speed, vigor, Second Wind, and Whirling Surge. Read maximum charges from the game. Verify the source's speed normalization and Thrill/ground-skimming assumptions against the current client before reproducing them.

Use events for mount/flight and charge/cooldown transitions; sample speed only while needed and stop updates when hidden or disabled. Support races and dismount/zone transitions; the inspected Falcon deliberately excludes Derby racing. Preserve smooth recharge feedback without an idle polling loop.

Match the active geometry, colors, text, and texture. Ship any required media with the replacement under applicable source terms or use an explicitly reviewed native equivalent; do not leave a texture path pointing into the disabled Falcon addon. Check native vigor UI behavior during the handover without adding unrelated action-bar hiding. The previously skipped EnhanceQoL feature that hides action bars 1 and 6 remains out of scope.

Falcon also exposes controls for native flying visual effects. They are game settings, not reliable evidence from its profile fields; inspect Whutevr's live settings before adding any enforcement. No Falcon sound categories need migration.

**Acceptance:** Compare grounded/full, grounded/recharging, takeoff, low speed, Thrill, ground skimming, vigor spending/recharge, Second Wind, Whirling Surge ready/on cooldown, racing, ordinary flight, dismounting, zone changes, and Edit Mode. Confirm no speed updates remain when the feature is disabled or inactive.

**Effort:** Medium; display fidelity and current flight API behavior are the main work.

## 3. Can I Mog It?

### Enabled behavior to preserve

- Concise collection-status item tooltips for equippable, transmoggable equipment. Include both known and unknown results (`showUnknownOnly=false`).
- Resolve exact collected sources, appearances learned from another item, and character eligibility before applying the current concise text mapping. Non-verbose mode combines some cross-character known states; preserve that simpler output. Respect binding and item variants.
- Decor ownership tooltips are enabled. Decor is an explicit exception to the equippable-item filter and must remain visible.
- Bag/icon overlays, set information, source-location tooltips, verbose text, toys, pets, mounts, ensembles, catalyst details, and debug output are all disabled. `iconLocation=TOPRIGHT` is retained configuration for a disabled overlay feature, not a request for new icons.

WhatevrOCD already marks known merchant collectibles and owned decor in `WhatevrVendors.lua`; that is only a partial overlap. It does not replace collection-status item tooltips. Transmog Upgrade Master is also enabled on Whutevr and should retain ownership of upgrade/catalyst opportunity displays.

### Implementation approach

Add an item collection-status section to the existing tooltip system, with its own controller and enable switch. Use source/appearance collection queries for equipment and housing-catalog ownership data for decor. Keep unknown/pending item data distinct from an uncollected result; count placed decor as owned as well as stored decor.

Cache by full item link or resolved source identity, not just item ID. Bound caches and invalidate affected results after transmog/decor collection events. Share ownership classification with merchant markers where it preserves their existing behavior. Add one guarded tooltip hook, suppress duplicate lines, and retain the current disabled overlay and collectible categories. Do not add a full appearance database scan or a dependency on CanIMogIt's runtime.

**Acceptance:** On Whutevr, compare exact-known sources, appearances known through another source, unknown appearances, BoE/Warbound items, other armor types, unusable/non-transmoggable equipment, uncached items, and decor stored/placed/unowned. Check bags, merchant, quest reward, item-link, and comparison tooltips; learn an appearance/decor item and verify refresh. Check coexistence with Transmog Upgrade Master, Baganator, and existing vendor markers.

**Effort:** Medium to large. A basic known/unknown line is quick, but it does not cover the enabled source and character distinctions.

## 4. Account Wide Interface Settings

### Effective configuration

Whutevr uses the `Default` profile. AceDB omits values that match defaults: the four saved `syncToggles` entries are not the full feature list. Combining them with installed defaults enables **33 Retail-supported category toggles**. Some are conditional, have no saved data, or are bypassed by another addon; this is not a count of 33 active writes.

The profile contains **507 saved CVar entries across 27 groups**, including **279 graphics** and **60 audio** entries. All names occur in the installed source registry and a build-matched CVar reference; live writeability and visible effects still require validation. Reference storage flags identify **16 server-account, 145 server-character, and 346 client-scoped entries**. After excluding 12 per-character keys owned by permanent controllers, **133 per-character candidates** remain for preference review. Client-scoped portability is a separate, per-setting decision.

| Scope | Reviewed state and proposed handling |
| --- | --- |
| Input/combat | Approved for sharing: mouseover casting on, auto self-cast on, empower tap off, and automatic placement of new spells off. Native External Defensives and spell-activation overlays are also approved as on. Spell-overlay opacity and auto-loot enable already have server-account scope. Auto-loot interval 150 milliseconds is approved for sharing. Assisted-combat highlighting is explicitly omitted. All six combat-targeting and six character soft-target settings are approved; auto-attack after assisting and stop-auto-attack on target change are explicitly on. Loss-of-control banner is on; its five event-type modes are explicitly omitted. Reduced spell-alert animations with Single-Button Assistant are approved on, separately from omitted next-spell highlighting. |
| Action bars and unit frames | All extra bars 2-8 shown; use one representation of duplicate visibility. All party/raid frame syncing is now explicitly omitted, superseding earlier approvals. The unrelated global threat-warning and target-aura filter preferences remain shared. All ten arena/PvP settings are also explicitly omitted. No Edit Mode frame adapter or layout integration remains. |
| Nameplates | Platynator will remain permanently enabled. Exclude its 25 direct overlaps with the 38 saved nameplate CVars, plus its nameplate sizing and friendly/enemy click-region handling. PRD enabled on and game-object distance 60 are approved. Six more native renderer/scale fields are excluded under Platynator; selected-target alpha is approved at 100%, and four other client-only keys receive no generic character replay. See the ownership inventory below. |
| Maps and UI | Approved: map fading off, local-story offers hidden, profession-material world quests hidden, pet-battle map icons hidden, calendar weekly holidays hidden, and calendar raid resets, holidays, Darkmoon Faire and raid lockouts shown. Equipment Manager, the buff-collapse button, custom-set/outfit details and small dressing-room mode are also approved as on. The other reviewed map filters are now approved too: ordinary races shown, pet-battle world quests and dig sites hidden, remaining listed filters follow selected values. Quest-log open state 1 is now approved too, completing the saved map group. Indoor/outdoor minimap zoom 0, eleven miscellaneous UI preferences and merging both tutorial-progress fields are also approved. PvP-related honor-bar replacement, battleground calendar events and battlefield-map syncing are omitted. Selected guild-reward category and guild-news filters are now approved. Zone-map geometry and whole tutorial-bitfield replacement remain excluded. All four camera-sharing policies are approved, awaiting fresh Whutevr capture rather than historical snapshot values. |
| Cooldown Manager and Damage Meter | Omit cooldownViewerEnabled because permanent CooldownManagerCentered writes it. Native meter enabled and reset on new instance are approved as on. Saved meter-window data uses a legacy schema absent from the current manual loader's expected path; omit automatic layout imports. |
| Social | Allowing trades and chat-channel invites is approved for sharing (both blocking CVars=0). Guild invites, neighborhood invites, location visibility, and custom-channel sync toggles inherit enabled defaults. No explicit saved values were found for guild/neighborhood/location settings; do not invent values. Blizzard channel policies are all `default`. FindCrafter auto-join is explicitly omitted; do not migrate a channel manager or change existing memberships. |
| Chat windows | Excluded from migration: Chattynator will remain permanently enabled and own chat windows. Omit the `chatWindow` and `chatWindowPosition` save/load paths, their saved-data imports, and replacement settings. This includes tabs, fonts, colors, visibility, locking/docking, message types, position, and dimensions. Custom-channel membership syncing is a separate path that the source does not disable for Chattynator. |
| Graphics and audio | Both explicitly enabled in the source. Their 339 entries are client-scoped or native server-account settings. Exclude generic character replay. All 277 unowned graphics and 53 unowned audio client entries explicitly stay per PC, including engine/device values and stored raid overrides. The other nine entries have native account storage or existing owners. No generic graphics/audio replay or cross-PC exporter is selected. |
| Disabled/unsupported | Edit Mode layout sync and its default opt-in are explicitly off. Bag organization, modifier-key syncing, custom CVars, experimental syncs, resolution-specific profiles, and FCF close protection are off through defaults. Gamepad's default toggle is on, but the source's gamepad path is unsupported on Retail. Exclude these from the replacement scope. |

### Permanent Platynator ownership

Whutevr's per-character Platynator file selects profile `DEFAULT`. In installed Platynator **539**, that profile has `apply_cvars=true`, and its display controller also applies its own behavior settings. Account Wide Interface Settings has no equivalent of its Chattynator guard for Platynator: these are deliberate migration exclusions to avoid two owners, rather than source features already switched off automatically.

Case-insensitive comparison of Platynator's CVar writes and visibility mappings against the 38 saved Account Wide nameplate CVars identifies these **25 direct overlaps** to skip:

| Platynator-owned behavior | Saved CVar keys excluded from Interface Sync |
| --- | --- |
| Visibility and friendly name colors | `nameplateShowAll`, `nameplateShowEnemies`, `nameplateShowEnemyMinus`, `nameplateShowEnemyMinions`, `nameplateShowEnemyPets`, `nameplateShowEnemyTotems`, `nameplateShowEnemyGuardians`, `nameplateShowFriendlyNPCs`, `nameplateUseClassColorForFriendlyPlayerUnitNames` |
| Distance | `nameplateMaxDistance`, `nameplatePlayerMaxDistance`, `nameplateTargetBehindMaxDistance` |
| Opacity | `nameplateMaxAlpha`, `nameplateMaxAlphaDistance`, `nameplateMinAlpha`, `nameplateMinAlphaDistance`, `nameplateNotSelectedAlpha`, `nameplateOccludedAlphaMult` |
| Scaling | `nameplateMaxScale`, `nameplateMinScale`, `nameplateSelectedScale`, `nameplateSimplifiedScale` |
| Movement and screen insets | `nameplateMotionSpeed`, `nameplateTopInset`, `nameplateBottomInset` |

Also omit replacement nameplate size and friendly/enemy click-through/hit-region adapters: Platynator owns these through `C_NamePlate` / `C_NamePlateManager` and its profile. Keep stacking, friendly visibility inside instances, and nameplate designs in Platynator. Do not copy its temporary CVar overrides back into the generic Interface Sync profile.

The **13 remaining saved keys** are not directly written by the reviewed Platynator paths: `nameplateShowSelf`, `nameplateSelectedAlpha`, `nameplateMaxScaleDistance`, `nameplateMinScaleDistance`, `nameplateGameObjectMaxDistance`, `nameplatePlayRemovalAnimation`, `nameplateForceShowUnitName`, `nameplateCheckDistanceForTarget`, `nameplateShowAllPersonalAuras`, `nameplateShowDebuffsOnFriendly`, `nameplateShowCastBars`, `showVKeyCastbarOnlyOnTarget`, and `showVKeyCastbarSpellName`. All exist in the build-matched reference; review their actual effects under Platynator's renderer. BetterPersonalResourceDisplay is also permanent, but only prompts to enable nameplateShowSelf; it does not continuously enforce or synchronize that flag. The user approved sharing PRD enabled as on and game-object nameplate distance 60; BPRD retains its appearance and visibility rules.

Evidence: installed `Platynator/Display/CVars.lua`, `Display/Initialize.lua`, `Core/Utilities.lua`, and Whutevr's selected `PLATYNATOR_CONFIG.Profiles.DEFAULT`. `Core/Utilities.lua` uses temporary CVar writes where the client supports them, so capturing effective values into another persistent profile would also blur ownership.

Account Wide Interface Settings' [feature documentation](https://github.com/NinerBull/AccWideUILayoutSelection#readme) corroborates its broad synchronization scope and the current manual-only Retail limitations. The local installed source and Whutevr's saved state determine this plan's selections.

### Implementation approach

The implemented WhatevrInterfaceSync.lua controller follows the completed character selection with a versioned account-wide `interfaceSync` root and explicit per-key ownership and sharing policies. Seed the approved values, using Whutevr's snapshot except where the user chose an explicit override, then respect subsequent changes. The JSON approvedValue and approvedMode jointly define each selected policy. Camera values stay null pending fresh Whutevr capture; tutorial values are union seeds, never whole-field replacements. The 79 shared CVar policies, 48 explicit CVar omissions, FindCrafter omission and 337 per-PC exclusions define the implemented scope. See [Interface Sync implementation and handover](AccountWide-migration.md); in-game verification remains pending.

1. Use the completed character selection to establish the allowlist. Client portability review is complete: all 337 unowned client entries stay per PC. Import only reviewed values before capturing live values, so another character cannot replace the seed on its first login. Resolve the two camera snapshot conflicts before importing any camera geometry.
2. Apply only supported, changed values after the relevant game systems are ready. Defer protected work during combat and encounters. Suppress capture during application and coalesce user-originated changes; avoid permanent polling or repeated whole-profile writes on every zone change.
3. Implement the completed 79-policy selection in stages: input/map/calendar, meter/defensive/action bars, selected nameplate flags, tutorial merge and fresh camera capture. Do not add excluded legacy fields or owner-controlled native widgets. Keep source categories enabled until each selected replacement passes parity checks or omission is explicitly accepted.
4. Honor all 337 explicit keep-per-PC exclusions. Omit graphics/audio replay, cross-PC export and hardware-profile machinery. Do not include generic client/account-scoped login replay. Unsupported selected character keys should be reported/skipped rather than repeatedly retried.
5. Keep native damage-meter/chat manual-only data out of automatic application. Exclude chat-window synchronization entirely because Chattynator is permanent; no replacement window controls or fallback are needed. FindCrafter auto-join is explicitly omitted; do not add a replacement channel manager or change existing memberships. Do not implement automatic Edit Mode selection.

Resolve concrete existing overlaps before switching owners:

- `Sound_EnableEmoteSounds` is saved as `0` in the source audio profile, while WhatevrOCD already applies conditional emote muting. Use an explicit base preference and a temporary conditional override so one does not silently defeat the other.
- `Sound_OutputDriverIndex=0` overlaps WhatevrOCD's output-device sync. Keep the existing audio controller as the sole writer.
- `weatherDensity` and `RAIDweatherDensity` overlap the existing environment controls. Seed their preferences once and exclude them from generic enforcement while that feature owns them. Normalize CVar names when resolving ownership.
- Review UI/font scaling alongside `WhatevrPlatform.lua`; its temporary UI-scale preset is currently unset. Exclude the explicit Platynator-owned nameplate settings above; apply only the completed native nameplate/meter selections, validating their current adapters.

**Acceptance:** Save a preference on Whutevr, reload, then log into a second character and verify the selected categories. Test character exclusions, missing data, unsupported CVars, combat-deferred application, and later user changes. Verify existing audio/weather controllers, visible bars, Platynator, Chattynator, native meter, and camera settings. Confirm party/raid frame CVars and Edit Mode layouts are neither read nor written by Interface Sync. Full source-addon retirement requires coverage or an explicit decision to omit each remaining enabled category.

**Effort:** Large. This is several migrations, not a layout-selection checkbox.

## Handover and implementation sequence

Implementation sequence: **CanIMogIt -> ExtraQuestButton -> Falcon -> Interface Sync in stages**. CanIMogIt is implemented and ready for in-game handover checks. All four are in scope for Whutevr; Interface Sync has the broadest interaction surface.

For each migration:

1. Implement an independently switchable controller, settings, schema registration, cleanup, and meaningful behavior tests. Extend `WhatevrFeatureOverlaps.lua` with source-aware detection.
2. Import source settings once while the source addon is loaded, keeping the replacement inactive during import. Resolve source load order explicitly. WoW cannot read arbitrary unloaded addons' saved files at runtime; a checked-in reviewed preset is a fallback, not a filesystem importer.
3. Keep source settings intact. Disable the source feature/addon and reload before handing control to the replacement; report active-owner conflicts. Keep explicit opt-out choices and subsequent WhatevrOCD edits across reloads.
4. Run focused tests and the existing suite appropriate to each code change, then run `scripts/sync_to_wow.sh` as required by `AGENTS.md`. Perform the relevant acceptance checks on Whutevr before removing that source addon from the enabled set.

The CanIMogIt and Interface Sync implementations preserve source settings and leave addon enablement to the in-game handover. ExtraQuestButton and Falcon remain future work.

Additional Platynator evidence: Display/Initialize.lua hides Blizzard UnitFrame and unregisters its cast-bar events, while custom cast/text/auras provide the replacement. Display/CVars.lua fixes minScale=maxScale=1. Exclude four native cast/aura presentation fields and both scale-distance fields from generic sync; these six are renderer/behavior exclusions in addition to the 25 direct CVar overlaps.
