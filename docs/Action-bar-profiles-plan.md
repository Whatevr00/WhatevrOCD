# Action Bar Profiles module plan

Status: implemented November 5, 2026, in `WhatevrActionBarProfiles.lua`. Automated verification is complete; current-client manual acceptance remains. See [setup and recovery](Action-bar-profiles.md).

## Purpose and agreed behavior

Designate a main character for each class/spec through an enabled parent checkbox and individual class-spec choices. Back up that main's action-bar contents, macro references and keybinds automatically, load its independent keybind profile when entering each saved main spec, then manually set up matching alts from its latest saved template. Offer complete backup, macros-only and main-bars-only application. Alts never publish changes to the main's template or apply a setup in response to game events.

For example, Whutevr can be the source for Blood, Frost and Unholy separately. Those assignments are explicit choices; the module must not automatically promote the last character played to main. Each spec needs an initial capture while it is active on its designated main.

Account macros are shared objects: restoring bars should reference existing account macros, without making copies or rewriting their contents. Macro bodies remain in the backup for recovery.

Talent extension: back up the active applied build as an optional native export string. Ignore unapplied edits and retain the same source's last complete talent export on a transient failure. Include talent changes in revision comparison. A separate **Apply Talents Loadout** button imports through WoW's native talent UI, reuses an already active or matching shared-action-bar loadout, and otherwise creates a native loadout without overwriting or deleting existing ones. Verify completion with bounded read-only callbacks. Respect pending edits, class/spec context, native restrictions and loadout capacity. Full restore, macros-only and main-bars restore remain unchanged and never apply talents. Old snapshots remain usable without talent data and acquire it on the next main capture.

## First-version scope

- Retail, within the same WoW account and installation's SavedVariables. One source and one current bar template per class/spec; per-talent-loadout templates and cross-account distribution are later work.
- Action-slot contents on normal saved player bar pages, including empty slots. Resolve spells, items, macros and other supported persistent action types by stable identity. Transient vehicle, possession and override actions must not replace the underlying template.
- Outfit buttons, toys and profession actions stay local. Skip those source slots and protect existing excluded buttons on the destination, including from empty-slot clearing. Macros and keybinds retain their normal rules.
- All persistent keybind commands, including addon click commands and both keys when a command has two bindings. Temporary override bindings are not templates.
- Account macro reuse and optional recovery of genuinely missing macros. Character macro restoration follows its own per-character scope and also reuses matches.
- Automatic main capture and per-spec main keybind loading on login/spec changes, manual alt application through the button or slash command, Save Now, automatic backups and recovery commands. Main keybind loading never restores its action slots.
- Source assignment and clear source/spec/version/status and unresolved-action reporting. The former Follow Main setting is removed, and saved follow preferences have no effect.

Pet action-bar layouts, click-casting profiles, talent changes, Cooldown Manager layouts, UI geometry, sharing services, historical MySlot export decoding, and Classic support are outside the first version. Normal bindings for pet commands remain covered by keybind capture. Seed templates by capturing the actual main; retain existing MySlot saves untouched.

## Data model and ownership

- Proposed file: `WhatevrActionBarProfiles.lua`; module/storage key: `actionBarProfiles`. Add it to the TOC after the shared core/platform helpers and register its controller through `core:RegisterModule`.
- Register both account and character database roots through `core:RegisterDatabaseRootKey` before core pruning. Account storage holds a schema version, sources indexed by numeric class/spec IDs, source GUID/name/realm, current snapshots and bounded history. Character storage holds main-role preferences. Diagnostics and pending macro confirmations stay in memory; no alt setup is saved.
- Identify sources by GUID and retain name/realm for display. Do not use a localized spec name or a mutable profile label as an identity.
- Snapshots contain a revision, capture time, source identity, class/spec, client build, payload version, covered slot ranges and component completion flags. Stable content comparison creates a revision only when contents change.
- Macro descriptors contain scope, name, body and icon; action slots reference descriptors. Capture all character macros, including unused entries, plus referenced account macros. Mark complete collections explicitly so older referenced-only snapshots cannot authorize destructive replacement. Raw macro indices are resolved fresh on the destination, never treated as durable identities.
- Register explicit schema migrations and validate nested records without pruning dynamic class/spec, slot, binding or GUID keys as if they were fixed setting names. Preserve stored snapshots when disabling the feature.
- Retain five previous distinct main snapshots per class/spec. Never capture a pre-application alt backup. Remove legacy alt restore data on character load. Ordinary no-change logins do not generate history entries.

## Capturing the main

1. Verify that the current GUID is the configured source for the active class/spec and that normal player bars are ready. Never seed from a follower or an unidentified spec.
2. Coalesce relevant action-slot and macro changes through the existing deferred-work helpers. Capture main keybind edits synchronously while the active spec is ready, so a rapid spec switch cannot lose them. Do not poll while idle. Suppress capture during restoration and discard callbacks from an older spec or controller generation.
3. Capture into a candidate record. Publish it atomically only when all required components are complete and readable. An API failure, unknown action type or transient bar state must not be interpreted as an empty setup.
4. During spec transitions, retain the last complete snapshot under its original spec. On login or entry into a saved main spec, restore only that spec's bindings into the character-specific set before capturing its live bars. Resolve bound macros at their current indices and leave account bindings untouched. A failed load must pause source capture and retain the incoming snapshot; explicit macro recovery remains available. Do not read already-switched bars as the departing spec's setup or capture inherited bindings into the incoming spec's profile. Same-spec events must not reload bindings over current edits.
5. Finalize synchronously on `PLAYER_LOGOUT`, including `/reload`. Use a final validated capture when possible, otherwise retain the last complete candidate. Do not depend on timers or asynchronous export encoding at shutdown.

Logout finalizes the active spec; it cannot freshly inspect every inactive spec. Earlier complete captures retain the other specs. WoW persists SavedVariables during normal logout/reload; a hard crash can lose changes since the last persistence point. An addon-side in-memory snapshot does not force a disk write.

## Applying a main's setup to an alt

1. Require an explicit apply action, an enabled module, a matching class/spec source and a complete template. A missing template leaves the character's setup intact. Full application includes bars/keybinds/macros. Macros-only handles the character collection and never applies saved bar layouts/keybinds. Main-bars-only changes slots 1-12, 49-72 and 145-156 (Blizzard bars 1, 2, 3 and 6), restores only required macro dependencies, and never bulk-clears macros or writes keybinds. Partial success must not mark the complete backup applied.
   When character macros are involved, offer Add Missing, Replace All, and Cancel. Only the explicit replacement choice may clear character macros. It requires a complete saved main collection; the prompt states that existing character macros are not backed up. Account macros remain intact. Legacy saves offer Add Missing/Cancel and request a new main capture for full replacement. Revalidate character/spec, source and live character macros when a choice is accepted.
2. Require login/spec/talent-loadout transitions to have finished populating native bars. Loading, combat and temporary bar states reject the manual request with a diagnostic. The user must apply again when ready; never queue automatic application for a later event.
3. Resolve the whole operation before changing bars: macros, spells/items, slot coverage and binding commands. If the cursor is occupied, reject application without disturbing the player's cursor contents.
4. Compare live destination values only as needed to apply changed slots. Never capture or store an alt snapshot. Explicit empty source slots clear destination slots within the covered ranges. For an unavailable spell/item or unresolved macro, preserve that destination slot and report the omission.
5. Apply keybinds directly to the character-specific binding set so applying one template does not rewrite other characters' shared account bindings. Do not save the alt's previous binding selection or contents.
6. Report success only after verifying the resulting changed slots/bindings. On interruption or failure report partial application and allow another explicit attempt from the main's backup. There is no alt undo or saved restore point; never publish follower state.

Run this check only when explicitly requested. Login, reload, spec/talent changes, macro/keybind changes, learned spells and pet events may establish readiness but must never apply an alt's setup. Compare actual contents to avoid redundant writes. Alts keep their local changes until the next manual application.

## Macro restore rules

- Search the intended scope first. For account descriptors, use an existing account macro with matching name and body; then consider an identical body under another name. Normalize line endings only, without changing macro commands.
- Never choose a same-name macro with different contents silently. Report the conflict and preserve the destination slot. Do not overwrite, delete, rename or duplicate the existing account macro.
- Ordinary synchronization creates no account macros. An explicit Recover Missing Macros action may create one account macro only when no matching macro or name conflict exists. Re-index immediately after creation so later slots/restores reuse that copy.
- Ordinary character-macro restoration matches by scope and body, with exact name/body matches preferred. Repeated character macro names are valid: preserve existing different bodies and create a genuinely missing required body once when space is available. The Add Missing/Replace All prompt replaces the old restoration checkbox, and legacy opt-outs are cleared. Account name conflicts remain protected. Report a full macro list with its used/maximum capacity and a rejected creation distinctly. This path never deletes macros or uses another scope as overflow. Do not convert account macros into per-character copies as a fallback.
- Confirmed character-macro replacement is separate from missing-macro restoration: delete only character indices in descending order, copy the complete saved main collection once, and rebuild all macro references from fresh indices. Include unused and identical duplicate entries. Overwrite the alt collection without backing it up; retry failures from the main's saved collection. Ordinary restoration never deletes macros, and no path uses account macros as overflow.
- Editing a shared account macro changes it for its existing users. Old snapshot bodies are recovery data, not instructions to revert that shared macro automatically. A stale snapshot conflict needs resolution rather than duplication.
- Auto Potion remains owner of its generated macro contents. Resolve a uniquely identified generated macro through that owner's current identity; reuse its current version instead of restoring an older body. Ambiguous or missing generated macros are reported and left for their owner to resolve.
- Repeated restoration must be idempotent: macro counts and contents remain unchanged unless the user explicitly recovers a missing macro or enables restoration of a missing character macro.

## Integration and controls

Add an Action Bar Profiles section to the existing Action Bars page through the shared settings renderer. Offer Enable, Use This Character as Main for Specs, class-specific checkboxes, Backup This Spec, Apply This Spec's Backup, Apply This Spec's Macros, and Apply This Spec's Main Action Bars, Clear All Action Bars, and Clear All Keybinds. Clearing requires confirmation and a safe current context, with no alt restore backup. Empty all normal saved player pages when clearing bars, including transfer exclusions; keep temporary/pet bars and macro collections. Clear only normal player bar button bindings in character scope, preserving the active non-bar controls and shared account binding set. Grey spec choices unless the parent is enabled; retain their selections when the parent is off. Grey Backup This Spec unless the active spec is an enabled main assignment. Existing main assignments migrate naturally. Selecting inactive specs waits for activation before capture, and changing sources archives the old backup rather than capturing an unrelated active spec. Display live role/source/diagnostics and a month/day/hour/minute backup timestamp inline, with no status button or version counts. Recovery remains in slash commands.

Keep descriptions short. Add a read-only Spec Controllers list covering the native class/spec catalog as `Spec Class - Character`, without realm suffixes. Balance class groups across two columns, using one column in narrow panes. Show `Last backed up:` to the right on the same line in neutral gray, using its saved month/day/hour/minute timestamp or Never when no backup exists. Assigned entries use class colors; missing or paused assignments show Not assigned in red. Separate classes with a small gap. Manual actions immediately refresh the settings status and controller timestamps. Names, ownership and timestamps are read live while the static catalog can be cached.

Use `core:Defer`, `core:CancelDeferredOwner` and guarded API reads. Disabling cancels work and unregisters events without deleting templates or resetting bars. Re-enabling reevaluates the current role and spec.

Interface Sync retains bar visibility and UI preferences. Action Bar Tweaks retains bar appearance. Auto Potion retains generated macro contents. The new module owns player action-slot contents and persistent keybind application only.

Key Bind Profiles is an automatic binding writer; while it is loaded, block this module's application and automatic source capture. Allow explicit Backup This Spec to capture the live setup loaded by the old addon for each selected main spec. Manual capture must validate the complete snapshot and must not write bindings or create macros. Report that manual saving is available, rather than blocking migration. After copying all specs, disable the old addon and reload to enable main-spec binding loading and automatic saving. MySlot is a manual importer: defer when its import is in progress if detectable, and make handover validation use a session without competing restore activity. Neither source addon nor its SavedVariables is removed or modified by the module.

## Implementation sequence and verification

1. Implement storage, role selection, schema validation and read-only capture. Test source-only publication, per-spec separation, unchanged-content revisions, malformed data and retention limits.
2. Implement macro resolution and restore planning before adding mutations. Test account reuse, reordered indices, equal bodies with different names, same-name conflicts, missing macros, repeated restores and Auto Potion ownership.
3. Implement direct alt application and binding-set handling. Test empty slots, missing actions, cursor deferral, protected-operation failures, partial results, retries, absence of alt backups, removal of legacy alt restore data and account-binding isolation.
4. Add automatic source capture, independent main-spec binding loading and manual alt application controls. Test login readiness, native loadout timing, rapid spec changes and keybind edits, failed main binding loads, missing bound macros and recovery, stale callbacks, busy-state rejection, synchronous logout, source reassignment, legacy follow preferences and disable/re-enable. Prove that all automatic alt events leave bars, bindings and macros untouched, including when another spec on that character is a main.
5. Run focused Lua tests and relevant saved-variable/core/settings/owner regressions, then the normal repository checks as appropriate. After every project change, run the required `scripts/sync_to_wow.sh` command.
6. Validate in the current client on Whutevr and another DK. Select Blood/Frost/Unholy as main specs, capture each while active, and check checkbox/backup enablement and inline timestamps. Log out/reload; log into matching alts and confirm game events leave local setups intact. Verify full backup, macros-only and bars-1-2-3-and-6 application separately, both binding keys, and macro counts. Change the main, repeat the manual transfer, and prove that playing an alt never changes the source. Verify application stores no alt backup, including after macro replacement and retries.

Current-client action-type coverage, event ordering, protected API behavior, character binding persistence and source-addon handover are implementation verification gates. A supported action with incomplete handling must produce an incomplete capture or an explicit omission, never silent data loss.

Planning and runtime implementation are complete for this first version. In-game acceptance checks remain. While Key Bind Profiles is loaded, only explicit source captures publish templates; binding application and automatic captures stay paused to keep migration snapshots separate by spec.
