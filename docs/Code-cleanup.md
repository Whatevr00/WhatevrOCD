# Runtime code cleanup

The initial consolidation reduced WhatevrOCD from 96 to 36 addon Lua files (62.5%). The current addon loads **41** root Lua files, including Professions, Interface Sync, Action Bar Profiles, Macros, and Auto Flask added after that consolidation. The earlier cleanup reduced the count from 104 to 96.

## Feature bundles

The TOC loads static feature bundles and standalone controllers directly. Each bundled feature has its own initialization function and local scope, so an early return exits only that feature. Initializers receive the addon name and the namespace required by that feature. Bundle boundaries retain the feature names used by tests and settings routing; later controllers and feature changes follow the current TOC.

Section boundary comments identify the original feature names inside a bundle. They are navigation labels, not separately loaded runtime files. There is no production file-alias registry, dynamic loader, or external build step.

| Bundle | Feature sections |
| --- | --- |
| `WhatevrSettings.lua` | Settings, Settings_pages |
| `WhatevrOCD.lua` | OCD |
| `WhatevrPlatform.lua` | TempUIScale, Midnight, Cache, FeatureDomains |
| `WhatevrInterfaceSync.lua` | InterfaceSync |
| `WhatevrActionBarProfiles.lua` | ActionBarProfiles |
| `WhatevrMacros.lua` | Macros |
| `WhatevrAutomation.lua` | Automation, EasyDestroy |
| `WhatevrBlizzardUI.lua` | BlizzardUI |
| `WhatevrTooltips.lua` | UnitTooltips, TooltipRealm_data, TooltipRealms, TooltipDetails, CollectionStatus |
| `WhatevrShortcuts.lua` | Shortcuts |
| `WhatevrVendors.lua` | VendorMarkers, VendorBulkBuy |
| `WhatevrJournalLootSpecs.lua` | JournalLootSpecs |
| `WhatevrCombat.lua` | CombatIndicators, DurabilityWarning, HealerMana |
| `WhatevrMaps.lua` | Map, Minimap |
| `WhatevrIntegrations.lua` | Integrations |
| `WhatevrPresets.lua` | Presets |
| `WhatevrPresentation.lua` | QualityOfLife, Audio, Appearance, DressingRoom |
| `WhatevrGroupTools.lua` | QueueTimers, GroupDeathAlerts, Keystone |
| `WhatevrFeatureSettings.lua` | FeatureDomains_options, General |
| `WhatevrDarkMode.lua` | DarkMode, DarkMode_options |
| `WhatevrInteractions.lua` | RightClickModifier, AuctionHouse, AnniversaryQuiz, AutoQuest, FriendNotes |
| `WhatevrMasque.lua` | MasqueSkins, MasqueBlizzardBars |
| `WhatevrStackTracker.lua` | StackTracker, StackTracker_options |
| `WhatevrParagonReputation.lua` | ParagonReputation |
| `WhatevrFavoriteContacts.lua` | FavoriteContacts_store, FavoriteContacts_icons, FavoriteContacts_ui, FavoriteContacts_integrations, FavoriteContacts |
| `WhatevrWorldQuests.lua` | WorldQuests_model, WorldQuests_ui, WorldQuests |
| `WhatevrCharSheet.lua` | CharSheet_model, CharSheet_ui, EquipmentWarnings, CharSheet_integrations, CharSheet |
| `WhatevrCurrency.lua` | Currency_data, Currency, Currency_options |
| `WhatevrDamageMeter.lua` | DamageMeter, DamageMeter_options |
| `WhatevrTooltipID.lua` | TooltipID |
| `WhatevrBank.lua` | BankCoordinator, ItemOwnership |
| `WhatevrInventory.lua` | Gold, AuctionMail, InventoryManager, Gold_ui, AuctionMail_ui |
| `WhatevrAutoBankDeposit.lua` | AutoBankDeposit_store, AutoBankDeposit_ui, AutoBankDeposit |
| `WhatevrRestocking.lua` | Restocking_store, Restocking_model, Restocking_engine, Restocking_ui |
| `WhatevrAutoJunkLoot.lua` | AutoJunkLoot_store, AutoJunkLoot_rules, MerchantRepair, AutoJunkLoot_seller, AutoJunkLoot_ui, AutoJunkLoot_options, AutoJunkLoot |
| `WhatevrFeatureOverlaps.lua` | FeatureOverlaps |
| `WhatevrAutoPotion.lua` | AutoPotion_data, AutoPotion_store, AutoPotion_macros, AutoPotion_options, AutoPotion |
| `WhatevrAutoFlask.lua` | AutoFlask |
| `WhatevrPetReminder.lua` | PetReminder_model, PetReminder_ui, PetReminder |
| `WhatevrActionBarTweaks.lua` | ActionBarTweaks, ActionBarTweaks_options |
| `WhatevrProfessions.lua` | Profs, Profs_ProfessionTracker, Profs_MoxieVendor, Profs_ReagentTracker, Profs_Settings |

## Tests and packaging

Focused regression tests use a test-only source reader to compile the relevant feature section without initializing unrelated features. Separate tests execute the shipped settings, optional Masque and complete inventory bundles, check unsupported-class early returns, and verify the full initialization order. Production never loads the test source reader.

All root addon Lua files must appear exactly once in the TOC. Release and sync scripts continue to use that TOC/current source tree; obsolete fragments are removed from the installed addon during sync. No tests, assets or enabled features were removed to meet the file-count goal.

## Earlier runtime improvements

- Minimap hover updates no longer rewrite unchanged alpha or stop idle fade animations; external alpha changes are still corrected.
- Balanced settings columns measure without positioning rows at a dummy location. Only balanced sections cache measurements during their layout pass; final positioning happens once per row.
- Bulk purchases arm the delivery timeout before calling the native purchase API, so synchronous delivery cannot leave a stale timeout for the next request.
- Redundant imports, unused panel references and pass-through wrappers were removed. Keystone start and helper controls share a local cancellation callback.

No in-game frame-rate or memory improvement is claimed without profiling. Native UI behavior still needs an in-game smoke test after reload.

## Performance review (2026-10-31)

The review examined event and timer lifecycles, deferred work, inventory batching, bounded caches, action-bar discovery, world-quest updates, tooltip refreshes, settings rendering, and healer-mana output. Existing scheduler coalescing, inventory transaction rules, action-button caches, and visibility-gated world-quest refreshes were retained. The refactors change internal work without changing settings, defaults, feature initialization order, or transaction behavior. The addon still ships 36 Lua files.

- Realm flag paths and region lookup order are initialized once instead of allocating lookup tables and assembling paths on every call.
- Refreshing an existing inspection-cache entry takes constant time. Only insertion into a full cache scans for an eviction candidate. The 64-entry limit, 30-second freshness interval, inspect throttling, and cleanup behavior are unchanged.
- Tooltip updates reuse their touched-row table, skip unchanged text, color, visibility and scale writes, and read Mythic+ dungeon-run fields only when the Shift-gated breakdown is needed. Native state is read before skipping a write, so external edits are still corrected.
- Settings refreshes skip unchanged checkbox, slider, enabled-state and alpha writes. Width measurement, dynamic dropdown generation and custom-row refreshes continue to run.
- Healer mana uses a shared output function and skips repeated readable display values. Opaque values continue through Blizzard's formatter on every update without caching or comparing them.

Controlled Lua 5.1 fixtures compared the previous implementation with these refactors:

| Work measured | Before | After |
| --- | ---: | ---: |
| Tooltip text/color writes over 20 unchanged updates | 380 | 0 |
| Watched checkbox/slider widget writes over 20 unchanged settings refreshes | 140 | 0 |
| Healer text writes over 20 unchanged readable power updates | 20 | 0 |
| Scale writes over 20 unchanged tooltip notifications | 20 | 0 |
| Inspection-cache scans over 20 own-tooltip updates | 20 | 0 |
| Dungeon-run field reads for one tooltip update without Shift | 2 | 0 |

With garbage collection paused, 10,000 warmed realm-flag lookups allocated approximately 6.7 MiB before and no measured additional Lua memory afterward. These are synthetic allocation and operation measurements, not in-game CPU-time or FPS results. Fewer native writes also require getter calls; their net in-game cost has not been profiled.

Validation: all 78 Lua test files and 6 Python packaging tests pass; all 36 shipped Lua files compile. Regression coverage includes changed values, externally modified UI state, dynamic menus/custom rows, opaque mana values, inspection-cache capacity and eviction, and disable/re-enable cleanup. In-game tooltip, settings and healer-display smoke tests remain necessary.

## Removed-settings follow-up

The removed guild RGB controls still had defaults and runtime preference reads. Those were replaced by constants for the selected color. Old RGB saved values no longer affect rendering and are pruned by the existing feature-domain schema cleanup on initialization. The Use Coloured Names toggle and color restoration on disable remain intact. The unused realm-type field in parsed runtime records and an unreferenced inventory error helper were also removed, and the tooltip migration notes were updated to match the final controls. The upstream realm snapshot retains its original record format.

The audit checked removed tooltip specialization, rank, modifier, anchor, offset, scale, realm-field and target preferences; minimap size/border controls; loot-spec customization; combat highlight style; upgrade-icon customization; and the removed Demonic Healthstone entry. Already-fixed runtime behavior and still-used integrations were retained. Realm locale/time-zone metadata supports active flags, item-upgrade code still draws the fixed upgrade icons, and merged controls still need their underlying feature state. Historical names inside bundle markers and feature-owned source categories are still used by tests and page routing.


## Module and comment review (2026-11-18)

See [the complete review](2026-11-18-module-review.md) for scope, removals, retained compatibility paths, and validation.
