# Action Bar Profiles

Implemented as `WhatevrActionBarProfiles.lua`, with controls under **Action Bars > Action Bar Profiles**. The feature starts disabled. Current-client manual validation remains to be done; the automated tests use a simulated WoW environment.

## Set up your mains

1. Enable **Action Bar Profiles** in WhatevrOCD's Action Bars settings. If copying from **Key Bind Profiles**, keep the old addon enabled during these manual captures.
2. Log into your main and check **Use This Character as Main for Specs**. Select the class specs it should supply, such as Blood, Frost and Unholy. Each checkbox shows its spec icon. Spec checkboxes are greyed out until the parent is checked. Existing assignments appear selected automatically.
3. Activate each selected spec and wait for loading to finish. Configure its intended bars and keybinds, or let the old addon load them, then click **Backup This Spec**. That button is enabled only for the active selected main spec. After checking a spec, the button updates automatically when loading finishes; no reload is needed. Selecting an inactive spec never captures another spec's bars; its first capture waits until it becomes active.
4. Another character can supply different specs. Unchecking the parent pauses this character's main role while retaining its selected specs and saved backups. Unchecking one spec pauses only that assignment. While Key Bind Profiles is loaded, this module only captures when explicitly requested; automatic saving and binding application are paused.
5. After copying all required specs, disable **Key Bind Profiles** and reload. Its original profiles and MySlot exports remain intact. This module can now load each saved main spec's bindings and save changes automatically.
6. Log out or reload after configuring or changing the main. Log into a matching alt, activate the desired spec and wait for loading to finish. Use the apply actions below. Alt application is always manual. Talent import has its own button.

Only designated mains update source templates. An alt cannot become the source by being the last character played. Changing a source requires assigning the new main explicitly.

Each designated main spec has its own saved keybind profile. On login/reload or when switching into that spec, the module loads its saved keybinds into the character-specific binding set before resuming automatic capture. It leaves the main's live action bars in place. Keybind edits then update only that spec's profile. Assign and configure each spec once to establish its initial bindings; a spec that is an alt for another source still requires manual application.

## What is saved and restored

The module saves normal player action-slot contents, persistent bindings including additional/gamepad keys and binding contexts, the complete character-macro collection, referenced account macros, and the active applied talent build's native export string, including class, specialization and hero talents. Unused character macros are included so a confirmed replacement can copy the whole collection. It skips transient vehicle/override pages. Each class/spec keeps its current backup and bounded history for recovery.

Unapplied talent edits are excluded. If talents are being previewed, still loading or cannot be exported, the same main's last complete talent backup is retained while bars, macros and bindings can still be saved. A diagnostic explains when a talent export was skipped. A new source never inherits the previous main's talent data. Talent changes create backup revisions even when bars and keybinds stay the same.

Outfit buttons, toys and profession actions (including fishing, cooking, profession flyouts and crafting recipes) are ignored. Their slots on the main stay local on each alt. Existing ignored buttons on an alt are also protected from replacement or clearing. These exclusions apply to direct action buttons; macros retain their normal identity and reuse rules. Keybinds are copied when you manually apply the setup.

Account macros are reused by scope, name and contents, with identical-content matching after a rename. A same-name macro with different contents is reported as a conflict. Ordinary restores do not create account macros or overwrite existing macro bodies. Auto Potion remains responsible for its own generated macros; their current entries are reused.

Blank, numeric and duplicate macro names are supported when capturing action buttons. Capture preserves the button's actual account/character macro identity. Ambiguous macros are inspected through a temporary cursor copy while their original buttons stay on the bar; changing spell/item display information does not invalidate the macro. Logout uses the last resolved identity or retains the last complete snapshot when that identity needs refreshing.

The full-backup and macros-only actions open a choice when character macros are involved:

- **Add Missing:** preserve the current macro collection and reuse matching character macros. The full-backup action adds missing macros required by its bars/keybinds; the macros-only action adds all missing saved character macros, including unused entries. Repeated names such as Mouse or Mount are resolved by their bodies. There is no separate restoration checkbox; older opt-outs are removed.
- **Replace All:** clear only character macros and copy all character macros from the main's saved collection, including unused entries and duplicate names. Account macros are kept and reused. The alt's old macros are not saved.
- **Cancel:** leave the setup unchanged.

Older snapshots contain only referenced macros and offer Add Missing or Cancel. After updating, use **Backup This Spec** on each main spec once to enable full replacement. The prompt shows current and incoming macro counts. Changing character/spec, source snapshot or character macros invalidates an open choice. Combat, a busy cursor and the old binding addon also prevent replacement.

If Add Missing runs out of room, restoration reports its capacity (for example, **No free character macro slots (30/30)**) and preserves buttons for missing macros. Free unused character macros manually or use confirmed replacement. Clearing a character macro also removes its old action-bar references; replacement then applies the saved bars. Account slots are never used as overflow. Failed macro-creation calls have their own diagnostics.

Applying overwrites the selected parts of the alt's setup directly. No alt backup or undo is created, including during macro replacement or a failed application. Existing alt restore data from older versions is removed when that character loads. A failed application can be retried from the main's saved backup.

Applying to an alt uses the character-specific Blizzard binding set and overwrites its existing character bindings. The module does not save changes to the shared account binding set.

Explicitly empty template slots clear corresponding destination slots. Missing spells/items, unavailable macros and failed operations leave a diagnostic; missing actions preserve the destination slot. An incomplete or unreadable source capture retains its last complete template.

Empty slots can be reported by the client as a macro with ID zero and no name. Native empty-slot checks handle these without inspecting the cursor. A stale occupied entry with the same zero-ID marker is treated as empty only after a successful inspection confirms it has no macro object; real macros with no currently available spell remain macros.

Pet commands and abilities on player action bars retain their pet-specific action IDs, including zero. They are restored from the matching entry in the current pet spellbook, without moving the pet's own action-bar buttons. A dismissed pet does not prevent source capture. If a matching pet command is unavailable on an alt, its existing button is preserved. Summon the matching pet and apply the relevant bars again to restore that command.

## Controls and recovery

- **Backup This Spec:** capture the selected main's active spec and full character-macro collection immediately. It is greyed out unless this character is the active spec's enabled main. Works while Key Bind Profiles is enabled so its current keybinds can be copied without writing bindings or creating macros. `/what barprofiles save` does the same capture.
- **Apply This Spec's Backup:** apply the complete saved bars, keybinds and chosen macro handling to the active alt spec.
- **Apply This Spec's Macros:** copy the saved character-macro collection through Add Missing or Replace All. It does not apply the saved bar layout or keybinds. Replacement removes old macro buttons as part of clearing their macros; the prompt explains this.
- **Apply This Spec's Main Action Bars:** update only Blizzard action bars **1, 2, 3 and 6**, restoring missing macros needed by those slots. Other bars, keybinds and the remaining macro collection stay local. This action does not offer bulk macro replacement.
- **Apply Talents Loadout:** import the current spec's saved talent build through WoW's Talents window. It is separate from full restore, macros-only restore and main-bars restore; those actions never apply talents. Older backups need a new **Backup This Spec** capture on their main before this button is enabled. A matching active build is left alone. Matching saved loadouts that use shared action bars are reused; otherwise the native import creates a `WhatevrOCD` loadout for this spec. No existing loadout is overwritten or deleted. A full loadout list, pending talent edits, combat, a busy cursor or native talent restrictions produce a diagnostic. Import completion is verified, and unfinished or failed application leaves the Talents window available for review. The module does not restore bars, macros or keybinds as part of this button; WoW can update buttons when learned abilities change.
- **Clear All Action Bars:** after confirmation, empty every normal player action-bar page, including hidden pages and direct outfits, toys and professions. Macros, keybinds and temporary vehicle/override/pet bars are kept. No alt restore backup is created. On a main, an entirely empty layout does not automatically overwrite its saved backup; use **Backup This Spec** to save an intentionally empty layout.
- **Clear All Keybinds:** after confirmation, remove button bindings for player bars **1–8**, including extra keys, gamepad keys and native button-click bindings. Other controls, direct macro bindings and separate pet/stance/extra-action bindings are kept. When account bindings were active, copy the current remaining controls into character-specific bindings; shared account bindings are kept. Requires disabling Key Bind Profiles first. A main records the cleared bindings in its own spec backup under the normal capture rules.

The settings pane lists role, source and last backup timestamp for every checked spec. A selected spec without a backup shows `not saved`. When no specs are checked, it shows the active spec's status. Diagnostics appear below the status lines. Timestamps use month, day, hour and minute, such as **Nov 07 14:35**, instead of version counts. An unchanged backup refreshes its timestamp without adding duplicate history. Apply actions are enabled on matching alts with a saved backup; login, reload and game events never apply an alt's setup.

**Spec Controllers** lists all class/spec assignments in two balanced columns, keeping each class together. Narrow panes use one column. Each entry, such as `Blood Death Knight - Whutevr`, shows `Last backed up:` to the right on the same line in neutral gray. It shows that spec's saved month/day/hour/minute timestamp, or `Never` when no backup exists. Assigned entries use their class color, with a small gap between classes. Specs without an active main show `Not assigned` in red. Names omit realms. Clicking **Backup This Spec** refreshes both the status pane and controller timestamps immediately.

Commands remain available through `/what barprofiles` followed by `enable`, `disable`, `main` (assign/capture the active main spec), `save`, `apply`, `macros`, or `bars`. Running the command alone prints status.

Advanced recovery remains available through commands without settings-page buttons:

- `/what barprofiles recover`: recreate genuinely missing account macros from the current template once, preserving name conflicts. Apply the setup again afterwards.
- `/what barprofiles previous`: on the main, restore the immediately preceding source snapshot and publish the result as a new version.
- `/what barprofiles recoverprevious`: recover missing account macros from that previous source version before restoring it.

## Runtime and verification

Action-bar and macro capture is coalesced while playing. Main keybind edits are captured immediately so a quick spec switch retains them, with a synchronous final capture on logout/reload. Other specs retain the snapshots captured when they were active. WoW's normal SavedVariables persistence is still required: a hard crash can lose changes since the last logout/reload.

If a main's incoming keybind profile cannot load, its saved snapshot is retained and automatic capture pauses until loading succeeds. A missing macro bound directly to a key must be restored before that profile can load; `/what barprofiles recover` remains available during this pause. Existing snapshots from before automatic main keybind loading may already contain another spec's bindings. Configure and save the intended bindings once for any affected spec.

Automatic main capture waits for combat to end, normal bars to return and the player's cursor to be empty. Deferred capture/readiness work re-checks the current character/spec and is canceled on disable or transitions. Busy-state retries are bounded; there is no idle polling loop. A manual application blocked by loading, combat, temporary bars or an occupied cursor must be requested again when ready; it is never queued for later automatic application.

The first version uses one template per class/spec within the same account/installation. Alts keep local edits until the next manual application. Talent import is manual and separate from the existing restore actions. Click-cast profiles, pet action-bar layouts, UI geometry, bar styling, historical MySlot export import and cross-account transfer are outside this version. Existing Interface Sync and Action Bar Tweaks retain their responsibilities.

Automated coverage includes source-only automatic publication, independent main keybinds across spec changes and reloads, rapid keybind edits, failed-load retention and recovery, manual-only alt application through both button and command, legacy follow preferences, event isolation, spec isolation, synchronous logout, macro reuse/renames/reindexing/recovery/conflicts, generated macro ownership, contextual/gamepad bindings, account-binding isolation, direct overwrites without alt backups, removal of old alt restore data, missing actions, partial failures, combat/cursor rejection, per-spec manual migration while Key Bind Profiles is enabled, automatic handover after disabling it, stale callbacks, disabled lifecycle and schema validation. The repository Lua and Python suites are run alongside these checks.

Manual acceptance: on Whutevr and a second DK, verify all three spec checkboxes, parent/backup enablement, inline timestamps, distinct main keybinds loading on spec changes and reload, automatic main saving through logout/reload, alt login/spec changes preserving local bars, each of the three apply scopes, native talent-loadout timing, both binding keys, macro counts, partial/missing-spell reports, direct application without alt backups, and current-client protected API behavior. Do not remove the original addon profiles before that handover check.
