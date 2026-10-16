# Code and performance review — October 15, 2026

The work in this pass concentrates on runtime code, repeated API calls, asynchronous inventory operations, and module lifecycle correctness. Feature ideas are in [the separate numbered backlog](2026-10-15-feature-suggestions.md).

The checkout already contained uncommitted Leatrix migration files, TOC changes, settings changes, and their tests. Those changes were preserved. This pass did not commit, push, modify other installed addons, or change saved settings in WTF.

## Completed changes

1. **Currency events refresh only the currencies that changed.**

   `WhatevrCurrency.lua` now accumulates distinct tracked IDs rather than turning the second different ID into a full scan. Duplicate events for an ID coalesce. An unrelated currency ID does not schedule work. General currency events and full refreshes still override targeted requests, in either arrival order. Stale item counts still receive a full refresh when the tracker becomes visible.

   Validation: `WhatevrCurrencyUpdates_test.lua` checks API reads, mixed broad/targeted event order, duplicate IDs, unrelated IDs, and refresh after re-enable.

2. **Currency startup and shutdown recover cleanly.**

   Enabling the module now anchors it and queues its initial refresh immediately, including when enabled after login. Shutdown stops active row fades and resets visibility state. Previously, re-enabling could leave the tracker hidden or waiting on an animation under a hidden parent.

   Validation: `WhatevrTrackerLifecycle_test.lua` starts a row fade, disables the module mid-animation, and verifies that re-enabling shows and renders the tracker again.

3. **Character Sheet settings use one refresh pass.**

   `WhatevrCharSheet.lua` clears signatures before a full settings refresh. It no longer refreshes individual integrations and then immediately refreshes all of them again. A full refresh also subsumes individual refresh requests in the same batch.

   Validation: `WhatevrCharacterRefresh_test.lua` checks the refresh sequence and ensures only the full pass runs for a settings change.

4. **Character Sheet refreshes retain requests raised during rendering.**

   The controller detaches the current dirty flags and selected equipment slots before calling UI code. Requests raised by hooks during that work belong to the next batch. Previously, the final reset could erase those new requests.

   Validation: targeted and full refresh callbacks both request follow-up work; the tests verify delivery in the next batch.

5. **Stack Tracker normalizes its database once and reads the correct icon.**

   `WhatevrStackTracker.lua` caches its initialized database instead of validating and recreating its saved position on every setting/count read. A small metadata adapter selects the name, link, quality, and tenth `GetItemInfo` result before passing them through the core's eight-result safety boundary. Resolved metadata avoids both redundant icon fallbacks. Failed reads do not expose an error string as an item name, and a secret icon is rejected before use. Invalid infinite saved item IDs are rejected.

   Validation: `WhatevrStackTrackerMetadata_test.lua` exercises the actual core safety helper, icon precedence, API read counts, stable position-table identity, protected reads, secret icons, and missing APIs.

6. **Inventory Manager keeps completed item display entries.**

   `WhatevrInventoryManager.lua` ignores item-data notifications for already loaded display entries. Tooltip-related load notifications no longer discard completed metadata and refresh the page unnecessarily. Pending/failed entries retain their existing recovery and bounded retry behavior.

   Validation: `WhatevrInventoryAutomation_test.lua` checks display-object identity after a redundant success notification, alongside its existing late-success and retry tests.

7. **Auto Potion filters candidates before reading item counts.**

   `WhatevrAutoPotion_macros.lua` reads a count only for an enabled item in the requested sequence group, and only when ownership is required. Fallback selection does not need inventory counts. Priority and generated macro bodies remain the same.

   Validation: `WhatevrAutoPotionSafety_test.lua` checks exact generated sequence text and per-item count reads, including the unowned fallback path.

8. **World Quest collection deduplicates rejected and unresolved quests, too.**

   `WhatevrWorldQuests_model.lua` marks a quest seen before building it. A quest reported on several candidate maps is inspected once per collection even when its data is missing or it fails the current filter. Reward equipment classification is passed into item-level resolution instead of being repeated. Requests for the same pending reward item coalesce across rewards, quests, and collections. Consuming a load result permits a new request; an API failure does not leave a permanent pending marker.

   Validation: `WhatevrWorldQuestPerformance_test.lua` covers three duplicate map results, multiple rewards sharing an item, repeated collections, failed requests, consumed results, and loaded item levels.

9. **Restocking skips unused scans and obsolete withdrawal actions.**

   `WhatevrRestocking_engine.lua` completes empty-rule phases before building inventory snapshots. After a deposit, bank snapshots are invalidated and rebuilt only when another partial-stack placement actually needs one. Whole-stack moves still rebuild carried inventory from confirmed state. Each withdrawal action records its rule's destination and target; a removed or changed rule invalidates that queued action before transfer.

   Validation: `WhatevrRestockingPerformance_test.lua` checks empty-rule scan counts, whole-stack bank scan avoidance, and removal of a rule while an earlier transfer is in flight. Existing snapshot and bank coordinator tests continue to pass.

10. **Bank deposit processing is iterative and respects current settings.**

    `WhatevrAutoBankDeposit.lua` separates per-entry validation from queue advancement. Skipped or ineligible entries advance in a loop instead of recursively growing the Lua stack. Before a queued entry moves, it checks current item ownership and destination enablement. Disabling the integration stops its remaining queue.

    Validation: `WhatevrDepositQueue_test.lua` processes 3,000 ineligible entries with bounded stack depth and changes ownership, destination enablement, and runtime enablement between transfer confirmations. Existing protected-read and unavailable-bank tests pass.

11. **Merchant sales have independent timeouts and yield between confirmed sales.**

    `WhatevrAutoJunkLoot_seller.lua` cancels a completed sale/lock timeout before advancing. The next stack receives its own full confirmation interval. Confirmed sales resume through a zero-delay owned callback, avoiding a recursive chain when the API acknowledges several moves immediately. Cancelling a session also cancels that queued continuation.

    Validation: `WhatevrJunkSellerLifecycle_test.lua` uses a simulated clock to confirm a second sale near the first sale's deadline, unlock a waiting item, process 400 immediately acknowledged sales, and cancel between confirmations. It verifies exact sale totals and inventory-batch cleanup.

12. **Ownership notifications preserve the newest state, and repeated alerts retain their full duration.**

    `WhatevrItemOwnership.lua` merges previously failed item notifications with fresh changes, with fresh ownership winning for the same item. Successful delivery clears the obsolete retry payload. Unregistered listeners lose their retry payload. Reentrant changes are delivered after the current batch reaches all listeners, preserving ordering for every listener.

    `WhatevrCombatIndicators.lua` explicitly cancels the prior fade request before scheduling the newest alert's two-second interval. The core deferred queue intentionally coalesces against the first deadline, so replacing the callback alone was insufficient.

    `WhatevrOCD.lua` also rejects NaN, infinity, overflowing numeric item strings, and secret item inputs at the shared parsing boundary.

    Validation: the ownership tests cover merge/retry ordering, listener replacement, and reentrant notification delivery. The tracker lifecycle test verifies that a repeated dispel alert does not fade at the previous alert's deadline. Core tests cover non-finite IDs.

## Deterministic performance evidence

These are API-call/allocation counts from controlled test fixtures, not FPS estimates or live WoW CPU measurements.

| Scenario | Original behavior | Updated behavior |
| --- | --- | --- |
| Two tracked currency IDs change in one batch, with three currencies configured | Reads all 3 | Reads the 2 changed IDs once each |
| Untracked currency ID changes | Reads all 3 configured currencies | No queued refresh and no reads |
| Character Sheet settings change | Individual surfaces, then all surfaces | One full pass after clearing signatures |
| Stack Tracker has fully cached metadata | 3 metadata/icon API calls | 1 metadata API call |
| Forty Stack Tracker setting reads after initialization | Recreates saved position 40 times | Preserves the existing table |
| Four unresolved equipment rewards share one item | 4 item-data requests per collection | 1 request until a result is consumed |
| Classifying those four equipment rewards | 8 inventory-type reads | 4 reads |
| One missing quest appears on three queried maps | 3 quest-data requests in the collection | 1 request |
| Restocking has no configured rules | Builds snapshots anyway | No snapshot builds |
| Confirmed whole-stack excess deposit | Immediately rebuilds a bank snapshot | No bank snapshot unless partial placement needs it |
| Two-group potion selection with a disabled candidate | Reads irrelevant/disabled candidates repeatedly | Reads each selected eligible candidate once |
| Large ineligible deposit queue | Recursive advancement | Constant-depth iterative advancement |

## Verification

1. The original 25 Lua test files passed before edits. The temporary Python test runner initially needed the repository added to its import path for packaging tests; this was a runner setup issue.
2. The repository's `scripts/run_tests.sh` passed after the changes: **32 Lua test files**, including **7 new files**, and **5 Python packaging tests**. It also syntax-checks **75 root Lua files**.
3. There was no native Lua CLI on PATH. The test script ran using a temporary command-line adapter backed by Lupa's **Lua 5.1** runtime, installed outside the repository. The adapter starts a fresh runtime for each test. No runtime dependency was added to the addon or repository.
4. Twelve regression scenarios were separately run against their original module from `git show HEAD:<file>`, without replacing working-tree files. All twelve failed at their new regression assertion; the updated modules pass them.
5. `git diff --check` passed.
6. The required `scripts/sync_to_wow.sh` was run after code changes. WhatevrOCD and the existing FarmHud/TestFlight companion copies synced successfully.

## Review scope and remaining validation

The review covered the 75-file TOC structure and concentrated implementation work on the core safety boundary, deferred/event work, currency and item displays, character UI refreshes, world quest rewards, bank/restocking queues, junk sales, ownership notifications, potion selection, and alert lifecycle. Existing action bar, damage meter, dark mode, tooltip, migration, and packaging regression coverage was retained.

The saved BugGrabber log also contains historical WhatevrOCD taint reports involving native map tooltips and Damage Meter internals. The current code already avoids several of those native update paths, and the existing tests cover those boundaries. Old log entries cannot establish whether an issue still reproduces. No live WoW combat/taint test was performed in this session.

1. **Manual check:** reload WoW; open the character sheet and bags, change a Character Sheet setting, and verify overlays and flyouts update once without missing updates.
2. **Manual check:** while rested, disable/re-enable Currency; remove a currency row during its fade, toggle again, and verify visibility and layout recover.
3. **Manual check:** open the bank with no rules, whole-stack rules, and partial-stack rules. Verify counts, destinations, summaries, and cursor cleanup.
4. **Manual check:** change or remove a deposit/restocking rule while a bank transfer is waiting. Confirm later queued moves respect the new rule state.
5. **Manual check:** sell multiple junk stacks with normal latency, a locked stack, and a merchant close/reopen. Confirm the summary matches confirmed sales and no batch remains active.
6. **Manual check:** verify potion macro priority and selection after inventory changes; confirm combat still defers macro editing.
7. **Manual check:** open several world maps, search/filter quests, and hover rewards while item data loads. Confirm quest rows, reward levels, and tracking behavior.
8. **Manual check:** trigger repeated failed-dispel alerts and check their display duration. Inspect BugSack for fresh errors after combat and map interactions.

The changes are synced and remain uncommitted for review and manual testing. The performance claims above are limited to reduced work demonstrated by the fixtures; live profiling is needed to quantify CPU time or FPS changes.
