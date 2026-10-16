# Numbered feature and improvement backlog — October 15, 2026

The [code review and completed fixes](2026-10-15-code-review.md) came first. This document preserves the original suggestion numbers. The user subsequently approved **1, 3, 6, 7, 8, 10, 17, and 18**, with Gold implemented as a tab in the existing Inventory Manager. See the [implementation and validation report](2026-10-15-approved-features.md) for those changes. The user later permanently rejected and removed bank preview (3) and bulk editing/import previews (part of 18). Do not reintroduce these systems. Search and original direct imports were subsequently removed at user request as well. All other unapproved numbers are proposals for future work.

## Evidence used

I inventoried 143 installed addon directories and inspected selected source and persisted settings for WhatevrOCD, Leatrix Plus, EnhanceQoL, Plumber, ExtraQuestButton, AccWideUILayoutSelection, NoAutoClose, Baganator, and several smaller addons. The most recently saved character addon list includes the principal addons in that group. SimpleCombatLogger, CooldownGlows, Glider, and MouseoverActionSettings are listed disabled on that character; installation alone does not imply active runtime work.

Persisted settings reflect the last save, not a verified live session. Some of the local Leatrix migration code was already uncommitted when this review began and has defaults that are not yet represented in the saved WhatevrOCD account file. No third-party code or saved settings were changed. No chat history, contact names, account identifiers, or character identifiers are reproduced here.

The installed EnhanceQoL Vendor TOC declares it load-on-demand. Several other addons already gate work by visibility or module settings. A larger source tree does not by itself establish that a replacement will be faster. A copied feature should be small, its original runtime feature should be disabled after handover, and its measured work should decrease. These suggestions do not call for wholesale addon copies.

## Highest priority

1. **Detect overlapping feature owners and provide a handover checklist.**

   **Evidence:** Leatrix's persisted `EnhanceDressup`, `ShowReadyTimer`, `SetWeatherDensity`, `MaxCameraZoom`, `KeepAudioSynced`, `MuteGameSounds`, and `MuteMountSounds` are explicitly `On`. EnhanceQoL also has `keepAudioSynced=true`. The local WhatevrOCD migration provides several of the same behaviors. Plumber and EnhanceQoL both have instance-difficulty indicators enabled in their saved settings.

   **Proposal:** show a read-only overlap page listing the feature, detected source addon, WhatevrOCD setting, and the exact source setting to change. Start with audio restart ownership, queue timers, dressing room, camera/weather, sound muting, and instance-difficulty labels. Reuse the existing Leatrix migration handover documentation. Do not automatically disable an entire addon that still provides unrelated features.

   **Performance rationale:** removing duplicate handlers and competing writes is more defensible than adding another implementation. Audio device-change events are a particularly useful first check because two owners may restart the same system.

   **Effort:** small–medium. **Done when:** the overlap list matches installed/saved configuration, missing addons are harmless, and selecting one owner eliminates duplicate behavior after reload.

2. **Add opt-in runtime diagnostics and a repeatable profiling recipe.**

   **Proposal:** collect per-module callback counts, elapsed time, pending deferred keys, cache sizes, and maximum batch size only while diagnostics are enabled. Add a short capture/report command and a reset action. Report slow operations and repeated failures without reading secret combat values.

   **Performance rationale:** the current tests prove reduced work, but live measurements would identify whether action bars, styling, inventory scans, or another module dominates on this UI. Keep diagnostic timing and formatting off the normal path when disabled.

   **Effort:** medium. **Done when:** normal mode has no timing calls or polling, a capture can compare the same bank/combat/map scenario, and reports distinguish WhatevrOCD work from other addons.

3. **Bank preview permanently rejected and removed at user request.** Do not reimplement a bank preview tab or its supporting system.

4. **Improve withdrawal packing into existing partial stacks.**

   **Evidence:** the current immutable withdrawal plan reserves empty bag slots. This is predictable, but it can report bags full even when matching partial stacks have capacity.

   **Proposal:** plan partial-stack capacity first, reserve capacity per destination, then reserve empty slots for the remainder. Preserve source/destination revalidation, locked-slot exclusions, and per-transfer acknowledgement.

   **Performance rationale:** fewer destination slots and potentially fewer moves, using the same inventory snapshot. This is a behavioral extension requiring more validation than a simple scan optimization.

   **Effort:** medium–large. **Done when:** several sources can safely fill one partial stack, reservations never overlap, and full bags with spare stack capacity restock correctly.

5. **Add named restocking presets and explicit context selection.**

   **Proposal:** save named lists for raiding, Mythic+, gathering, and alts. Begin with manual selection; optionally select a preset on specialization or instance changes later. Show the active preset in Inventory Manager and invalidate queued plans when it changes.

   **Performance rationale:** a single active rule set can reuse existing store and coordinator code. Context changes should be event-driven, with no periodic inventory or zone scan.

   **Effort:** medium. **Done when:** preset switching preserves ownership precedence, queued actions follow the selected preset, and switching does not modify unrelated character settings.

6. **Put explicit bounds on long-session caches after measuring their growth.**

   **Evidence:** item-link and quest metadata caches retain useful results throughout a session. Many distinct item variants can grow a full-link cache even when the visible inventory is small.

   **Proposal:** expose cache sizes in diagnostics first. If growth is material, add bounded retention or prune entries not referenced by visible/equipped/current inventory data at appropriate lifecycle boundaries. Preserve pending data and avoid replacing useful caches with repeated API queries.

   **Performance rationale:** target memory retention and garbage collection during long sessions; do not trade a small memory saving for expensive cache misses on every tooltip.

   **Effort:** medium. **Done when:** a long-session fixture shows bounded growth and repeated visible-item reads keep their cache hit rate.

## Small feature candidates from installed addons

7. **Integrate automatic repair into the merchant workflow.**

   **Evidence/source:** EnhanceQoL's saved `autoRepair` and `autoRepairGuildBank` are enabled. The implementation is in `EnhanceQoL/EnhanceQoL.lua` around `ShouldUseGuildBankAutoRepairForCurrentContext` and the merchant-show hook.

   **Proposal:** add repair, guild-fund preference, fallback behavior, and one combined merchant summary beside the existing junk-sale summary. Reuse merchant lifecycle handling and perform the repair once per visit.

   **Performance rationale:** a compact merchant feature can share existing work. The installed repair implementation is already small and event-driven; expect consolidation and consistency rather than a large FPS gain. Disable the original repair feature after migration.

   **Effort:** small. **Done when:** guild limits, insufficient personal funds, non-repair merchants, and repeated merchant events produce correct results without duplicate repairs or summaries.

8. **Add Warband gold balancing as a coordinator phase.**

   **Evidence/source:** EnhanceQoL's private saved settings enable automatic gold balancing and withdrawals with a default target of 15,000 gold. `EnhanceQoL/EnhanceQoL.lua`, `AutoSyncWarbandGold`, implements the focused behavior.

   **Proposal:** put gold balancing in the existing bank coordinator with a default target, optional per-character overrides, and an exclusion switch. Keep it separate from item ownership rules and summarize it once.

   **Performance rationale:** reuse bank-open state and ordered phases; do not introduce a money ticker. Only one addon should own balancing after handover.

   **Effort:** small–medium. **Done when:** deposit/withdrawal limits and insufficient Warband funds are handled, excluded characters are untouched, and another balance attempt cannot loop on the resulting money event.

9. **Add a focused keystone helper.**

   **Evidence/source:** EnhanceQoL has `autoInsertKeystone`, `autoKeyStart`, and `enableKeystoneHelper` enabled. Related source is in `EnhanceQoLDungeonRaid/EnhanceQoLMythicPlus.lua` and `Init.lua`.

   **Proposal:** start with inserting the carried keystone when the correct interaction opens and displaying its dungeon/level. Keep starting a run an explicit, separately configured interaction. Do not bring over the full timer, group tools, and dungeon UI.

   **Performance rationale:** a small interaction-driven helper can avoid scanning bags outside the interaction. Replacing only this feature will not remove other EnhanceQoL work while its other modules remain enabled.

   **Effort:** small–medium. **Done when:** missing keys, changed bag slots, interaction closure, and combat restrictions all leave a usable native UI.

10. **Add missing-enchant/socket indicators to the existing Character Sheet overlays.**

    **Evidence:** EnhanceQoL's `showMissingEnchantOverlayOnCharframe` is enabled. WhatevrOCD already owns equipment display signatures and cached item snapshots.

    **Proposal:** extend that existing equipment refresh with subtle missing-enchant and empty-socket indicators, plus an explanation on hover. Scope the first version to relevant equipped slots and current usable equipment.

    **Performance rationale:** reuse equipment changes and cached metadata. Do not recursively request tooltip data from a tooltip callback or scan every bag item for equipment warnings.

    **Effort:** medium. **Done when:** changes refresh the affected slots, pending item data resolves, and unsuitable/leveling items do not generate misleading warnings.

11. **Evaluate a limited contextual quest-item button.**

    **Evidence/source:** ExtraQuestButton is enabled. Its saved profile uses a 1,000-yard distance threshold and has `trackingOnly=false` and `zoneOnly=false`. `ExtraQuestButton/addon.lua` starts a two-second state ticker; its button code also controls range updates.

    **Proposal:** support a small, explicit set of quest items or currently tracked quest items first, with the existing icon style and saved position. Keep required secure action changes out of combat. Only run movement/range checks while a candidate item is relevant; stop them when no candidate exists.

    **Performance rationale:** limiting the candidate set offers a concrete opportunity to reduce idle work. Position-dependent behavior still needs bounded checks; promising a completely event-only equivalent would be inaccurate.

    **Effort:** medium–large. **Done when:** the restricted implementation demonstrably performs fewer idle checks, item choice remains useful, and secure clicks work in combat without changing protected attributes.

12. **Add a compact instance-entry readiness warning.**

    **Evidence:** EnhanceQoL has durability warnings, class buff reminders, food/flask/weapon-buff tracking, and group reminders enabled. WhatevrOCD already has pet and combat indicators.

    **Proposal:** begin with a durability warning and a small readiness summary on instance entry or a manual check. Add other checks only when their data is reliable. Suppress repeated warnings and avoid reproducing the entire class-buff subsystem.

    **Performance rationale:** evaluate on entry, equipment/buff changes, or a user action. Reuse existing per-player events and avoid continuous group scans.

    **Effort:** medium. **Done when:** entering an instance gives one actionable warning, fixes clear it, and rested/outside-instance behavior follows the user's preference.

13. **Create a single minimap button drawer, if consolidation is wanted.**

    **Evidence:** the Leatrix saved file explicitly hides minimap addon buttons, and EnhanceQoL has minimap-button mouseover behavior enabled. Other installed addons also provide minimap UI.

    **Proposal:** a drawer for registered addon launchers, with one chosen owner for button hiding. Prefer existing launcher registration interfaces and react to late-loaded addons. Avoid collecting unrelated native minimap controls.

    **Performance rationale:** the useful target is repeated discovery/styling by several owners. A drawer should not rescan all minimap children on every frame.

    **Effort:** medium. **Done when:** late-loaded launchers work, disabled addons leave no stale entries, and original parent/position behavior can be restored.

14. **Show contextual vendor currency costs using existing tracker metadata.**

    **Evidence/source:** Plumber's `MerchantPrice` is enabled; see `Plumber/Modules/MerchantPrice.lua`. Its update handler batches work and removes its `OnUpdate`, so it should not be described as a permanent frame loop.

    **Proposal:** show only the currencies required by the visible merchant page and the player's available amounts. Reuse cached currency/item display information where compatible. Detach merchant-specific events on close.

    **Performance rationale:** shared metadata and a smaller display may reduce duplicate work, but retain Plumber's implementation unless profiling supports the change. Copying its entire merchant UI would exceed the intended scope.

    **Effort:** medium. **Done when:** extended costs, item tokens, page changes, and affordability update correctly while the merchant is open, with no merchant refresh work after closing.

15. **Add a quest-item destruction explanation.**

    **Evidence/source:** Plumber's `QuestItemDestroyAlert` is enabled; the focused module is `Plumber/Modules/StaticPopup_QuestItemDestroyAlert.lua`.

    **Proposal:** show the associated quest and completion context when the user is about to destroy a quest item. Preserve explicit user confirmation and leave ordinary destruction prompts alone.

    **Performance rationale:** hook the relevant interaction and load only the selected item's quest data. This is mainly a usability feature; migrate it only if reducing duplicated popup handling or removing an otherwise unnecessary source feature.

    **Effort:** small–medium. **Done when:** loading failures leave the native prompt usable and warnings accurately distinguish current quests from completed ones.

## Improvements to WhatevrOCD itself

16. **Make the Currency tracker configurable without a seasonal source edit.**

    **Proposal:** add custom item/currency entries, reorderable sections, thresholds, and an explicit season preset reset. Keep preset data separate from character overrides and preserve user-created entries when seasonal defaults change.

    **Performance rationale:** maintain the same ID-to-entry lookup and batched refresh model introduced in this review. Custom lists should not add a second global scanner or ticker.

    **Effort:** medium. **Done when:** duplicates normalize, invalid IDs receive clear feedback, removal unregisters stale pending metadata, and old settings migrate predictably.

17. **Add an explanation for why an item is protected or managed.**

    **Proposal:** show the winning owner—Restocking, Deposits, or Junk—and the relevant rule directly in Inventory Manager and optionally on bag hover. Link to the existing manager tab rather than adding another configuration surface.

    **Performance rationale:** use current ownership lookups and cached item metadata; no full reconciliation or bag scan should occur on hover.

    **Effort:** small–medium. **Done when:** disabled features still explain persisted ownership correctly, rule changes refresh correctly, and hover never triggers item movement.

18. **Search, direct imports, bulk editing, and import previews removed at user request.** Keep individual item editing and exports. Do not reintroduce the removed controls, filtering, selection, action planner, or import systems.

19. **Provide selective settings export/import with a preview.**

    **Proposal:** export chosen WhatevrOCD domains or restocking presets, show a structured diff before import, and offer account/character scope explicitly. Exclude contact information and unrelated addon data. Accept a validated data format rather than executable Lua.

    **Performance rationale:** this is an on-demand management feature. It should not serialize or traverse the whole database during normal gameplay.

    **Effort:** medium. **Done when:** versioned imports reject malformed values, preserve unknown/newer data safely, and can be cancelled before application.

20. **Create a separate companion-addon compatibility review.**

    **Evidence:** the saved BugGrabber log includes WhatevrProfs API errors outside this repository, in addition to historical WhatevrOCD taint reports. This pass did not alter that installed addon.

    **Proposal:** review the WhatevrProfs source in its own project, reproduce the logged profession/mail errors against the current APIs, and add focused tests there. Keep shared inventory or mail integrations explicit if the projects need to coordinate.

    **Performance rationale:** repeated runtime errors can create substantial avoidable work, but old logs do not prove the current version still fails. Reproduction should precede changes.

    **Effort:** unknown until reproduction. **Done when:** current failures have a reproducible case, fixes are in the owning project, and fresh error logs confirm the affected workflows recover.

## Candidates to defer

21. **Account-wide UI setting synchronization: narrow the intended scope first.**

    **Evidence/source:** AccWideUILayoutSelection is enabled and stores settings in many categories. Its saved profile explicitly disables `editModeLayout` and `editModeOnByDefault`; its `Core.lua` handles much more than selecting a layout.

    **Proposal:** only consider a small whitelist of settings the user actually wants shared. Do not infer that automatic Edit Mode layout switching is desired from the addon name or installation.

    **Performance rationale:** a narrow implementation could have fewer hooks, but replacing two toggles will not replace this addon's other synchronization behavior. There is no measured speedup yet.

    **Effort:** medium–large depending on scope. **Done when:** the selected settings and conflict policy are explicit, per-character overrides survive, and no unintended layout or camera changes occur.

22. **Broad window persistence: retain NoAutoClose until a restricted design is proven.**

    **Evidence/source:** NoAutoClose is enabled. `NoAutoClose/NoAutoClose.lua` handles panel management, combat lockdown, Escape bindings, and secure handlers rather than providing a single hide-hook workaround.

    **Proposal:** if needed, start with persistence for WhatevrOCD-owned unprotected windows. Defer a general replacement for native panels.

    **Performance rationale:** broad protected-frame work has significant correctness cost, and a smaller source file is not evidence of a faster equivalent. This is a poor first migration candidate.

    **Effort:** large for native panels. **Done when:** a limited implementation preserves Escape behavior and combat restrictions without taint, and profiling establishes a reason to expand it.

The suggested order is **1–6 first**, then the small workflow additions that are useful enough to justify handing off their source feature. Larger visual systems, full bag replacements, auction databases, complete cooldown managers, and large profession optimizers should remain separate unless measured evidence supports a much narrower extraction.
