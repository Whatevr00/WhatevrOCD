# Module and comment review — 2026-11-18

Reviewed the working tree, including its pre-existing uncommitted changes: all 41 WhatevrOCD runtime Lua files and all 58 companion Lua files outside third-party library directories. Removing one inactive TestFlight file leaves 98 runtime Lua files in this scope. Bundled libraries and license files retain their upstream contents.

## Findings and changes

- Removed nine unused root helpers: core.PrintError, FavoriteContacts Store.SaveManual, CharSheet Model.InvalidateItemID, AuctionMail.GetCharacterName, InventoryManager.InvalidateItems, two profession list formatters, and the private settings APIs RegisterAddOnSetting/SetOnValueChangedCallback. Removed their unused callback storage/dispatch; live controls use feature-owned proxy getters and setters.
- Removed unused SettingsPanel imports, unused bindings, a write-only Trading Post button reference, and an unused routing argument. UI creation calls with side effects remain.
- Shared Automation's identical Initialize and Apply implementations through one local function.
- Fixed decor purchase confirmation: Lua's logical-and expression discarded pcall's second result, leaving isDecor nil and the confirmation branch unreachable. The guarded safe-call path now retains both results. Regression cases cover decor, non-decor, lookup errors, missing links, and disabling before the callback runs.
- Removed FarmHud's always-nil MinimapFunctionHijacked gate and unreachable diagnostic branch, an unused option predicate and empty lookup table, unused trail state/imports, a no-op UpdateScale method, and an uncalled private ToggleButtons wrapper.
- Removed TestFlight's unused PrintLegend helper and inactive ItemFlyout file, TOC line, and namespace entry. Its addon-loaded callback was never registered; the active flyout hooks in modules/GUI.lua remain.
- Removed TestFlight's unreachable order-allocation condition and an ineffective quality/price loop. Profit callers still receive a copied allocation table; normal and concentration selection behavior is preserved.
- Rewrote runtime comments for current behavior, ownership, events, retries, and UI integration. Added module summaries; corrected obsolete file references and reagent-panel ownership; removed commented-out experiments and redundant narration. Feature markers, type annotations, meaningful data labels, source credits, and copyright notices remain. Vague TODOs now describe the implemented behavior or current limitation.

## Root module coverage

Every root file received syntax/reference checks and a comment pass. “Cleanup” identifies files with executable changes in this review.

| Module | Result |
| --- | --- |
| `WhatevrSettings.lua` | Cleanup and current comments |
| `WhatevrOCD.lua` | Cleanup and current comments |
| `WhatevrPlatform.lua` | Current comments; no unused executable code confirmed |
| `WhatevrInterfaceSync.lua` | Current comments; no unused executable code confirmed |
| `WhatevrActionBarProfiles.lua` | Current comments; no unused executable code confirmed |
| `WhatevrMacros.lua` | Current comments; no unused executable code confirmed |
| `WhatevrAutomation.lua` | Cleanup and current comments |
| `WhatevrBlizzardUI.lua` | Current comments; no unused executable code confirmed |
| `WhatevrTooltips.lua` | Current comments; no unused executable code confirmed |
| `WhatevrShortcuts.lua` | Current comments; no unused executable code confirmed |
| `WhatevrVendors.lua` | Current comments; no unused executable code confirmed |
| `WhatevrJournalLootSpecs.lua` | Current comments; no unused executable code confirmed |
| `WhatevrCombat.lua` | Current comments; no unused executable code confirmed |
| `WhatevrMaps.lua` | Current comments; no unused executable code confirmed |
| `WhatevrIntegrations.lua` | Current comments; no unused executable code confirmed |
| `WhatevrPresets.lua` | Current comments; no unused executable code confirmed |
| `WhatevrPresentation.lua` | Cleanup and current comments |
| `WhatevrGroupTools.lua` | Current comments; no unused executable code confirmed |
| `WhatevrFeatureSettings.lua` | Current comments; no unused executable code confirmed |
| `WhatevrDarkMode.lua` | Cleanup and current comments |
| `WhatevrInteractions.lua` | Current comments; no unused executable code confirmed |
| `WhatevrMasque.lua` | Current comments; no unused executable code confirmed |
| `WhatevrStackTracker.lua` | Cleanup and current comments |
| `WhatevrParagonReputation.lua` | Current comments; no unused executable code confirmed |
| `WhatevrFavoriteContacts.lua` | Cleanup and current comments |
| `WhatevrWorldQuests.lua` | Current comments; no unused executable code confirmed |
| `WhatevrCharSheet.lua` | Cleanup and current comments |
| `WhatevrCurrency.lua` | Cleanup and current comments |
| `WhatevrDamageMeter.lua` | Cleanup and current comments |
| `WhatevrTooltipID.lua` | Current comments; no unused executable code confirmed |
| `WhatevrBank.lua` | Current comments; no unused executable code confirmed |
| `WhatevrInventory.lua` | Cleanup and current comments |
| `WhatevrAutoBankDeposit.lua` | Current comments; no unused executable code confirmed |
| `WhatevrRestocking.lua` | Current comments; no unused executable code confirmed |
| `WhatevrAutoJunkLoot.lua` | Current comments; no unused executable code confirmed |
| `WhatevrFeatureOverlaps.lua` | Current comments; no unused executable code confirmed |
| `WhatevrAutoPotion.lua` | Current comments; no unused executable code confirmed |
| `WhatevrAutoFlask.lua` | Current comments; no unused executable code confirmed |
| `WhatevrPetReminder.lua` | Current comments; no unused executable code confirmed |
| `WhatevrActionBarTweaks.lua` | Current comments; no unused executable code confirmed |
| `WhatevrProfessions.lua` | Cleanup and current comments |

All non-library companion Lua modules received syntax/static analysis and a comment pass. FarmHud, TestFlight, and the WhatevrProfs saved-variable bridge retain separate addon identities.

## Retained compatibility and lifecycle code

Saved-variable migrations still accept older installations and character data. Supported client API fallbacks, optional integrations, callback entry points, disable/re-enable restoration, and capability-gated objective-tracker extensions remain active paths. Small duplicated helpers stay local where feature lifecycles or error contexts differ. Companion utility methods reached through TestFlight's dynamically prefixed chain API, native mixin overrides, public integration methods, and optional developer diagnostics were retained; a missing literal call is not evidence that those interfaces are dead.

No named unused local, unused local function, or write-only local remains in the reviewed non-library runtime files. Underscore placeholders preserve required return-value positions. WoW globals and implicit callback arguments were reviewed separately. The OrdersPage loop warning comes from its repeat/while continue idiom, rather than an unreachable feature.

## Validation

- scripts/run_tests.sh: all 91 Lua test files and 8 Python tests pass under Lua 5.1.
- All 41 root files and 57 remaining companion Lua files compile under Lua 5.1.
- Code-only diffs were compared with an original-working-tree snapshot independently of the comment rewrites.
- Git whitespace checks pass.

The temporary Lua 5.1 launcher uses the existing Lupa runtime; tooling and snapshots are outside the repository. In-game UI, purchase, and companion behavior still need manual smoke testing after reload.
