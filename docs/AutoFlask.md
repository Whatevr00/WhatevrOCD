# Auto Flask

Auto Flask maintains one account macro named `AutoFlask`. It selects the first
enabled flask in your priority list that you currently carry. Press the macro to
drink it; automatic updates only change the macro's selection.

## First setup

1. Reload WoW after syncing the addon, then open `/what settings`.
2. On **Modules**, enable **Auto Flask**. The module starts disabled.
3. Open **Auto Flask** and choose **Default (All Specs)** under **Edit Priorities For**.
4. Check the flasks you want to allow, and use the up/down arrows to arrange them.
   New lists start with no enabled flasks. Each regular/Fleeting version and quality
   rank is separate, so your preferred source and quality can come first.
5. Open Blizzard's macro window and put **AutoFlask** on your action bar.

The page shows carried counts and the active macro target. Item names support
normal item tooltips and link clicks. **Rebuild Macro** retries reconciliation
without changing your saved preferences.

## Different specs

Every spec uses Default initially. To customize one, select that spec in **Edit
Priorities For**, then enable **Use Custom Priorities For This Spec**. The first
customization copies Default; its ordering and enabled items then remain independent.

You can configure an inactive spec. The editor selection never changes your actual
spec or makes its list active. **Active Spec** and **Priorities** in Macro Status
identify the list used by the macro.

Turning custom priorities off resumes live Default inheritance and retains the
custom list. Turning them on again restores it. **Copy Default** explicitly replaces
the chosen spec's custom list with a fresh copy of Default.

Lists are saved account-wide by specialization ID. Two characters with the same
spec share preferences, while the shared macro is rebuilt from the character/spec
you are currently playing and that character's bags.

## Missing stock and updates

- If a preferred flask is missing, the macro moves down the active list to the next
  enabled flask you carry. Banks and the Warband bank do not count as carried stock.
- If none are carried, the macro retains the first enabled item's tooltip/use
  target and shows **No Allowed Flasks In Bags**. A custom spec list does not fall
  through into Default or use unchecked flasks.
- If no items are enabled, the macro contains only `#showtooltip` and shows
  **No Flasks Enabled**.
- Combat, incomplete spec data, unavailable counts, and inventory batches defer
  updates. After waiting, the module resolves your current spec and bags again.
  Transient data reads have bounded retries, then wait for relevant game events.
- Disabling the module stops events and queued work while preserving preferences
  and the existing macro. Future catalog additions are appended unchecked.
- Changing specs affects your next macro use. Existing buffs follow normal game
  rules; the module does not replace buffs automatically or display buff reminders.

## Macro ownership and action bars

The module updates its existing account macro in place. Recognized generated
duplicates are consolidated after their action-bar references are moved to the
retained account macro, including references on hidden bar pages. An occupied
cursor postpones cleanup. A recognized character-only copy can be moved to an
account macro when an account slot is available.

An unrelated macro named `AutoFlask` is left unchanged and reported as a conflict.
Rename that personal macro before rebuilding. Full macro storage, unreadable data,
or failed writes produce a status message instead of silent success.

Action Bar Profiles recognizes Auto Flask as the owner of generated contents. It
reuses the current macro when restoring an older bar setup instead of restoring an
old flask item selection. Auto Potion retains its own independent settings/macros.

## Supported Midnight flasks

Both ranks of each regular and Fleeting flask are included. IDs and rank ordering
were checked against live item tooltips on November 6, 2026. Fleeting IDs are not
consistently ordered by rank.

| Flask | Regular Rank 2 / Rank 1 | Fleeting Rank 2 / Rank 1 |
| --- | --- | --- |
| Blood Knights | 241324 / 241325 | 245931 / 245930 |
| Magisters | 241322 / 241323 | 245933 / 245932 |
| Shattered Sun | 241326 / 241327 | 245929 / 245928 |
| Thalassian Resistance | 241320 / 241321 | 245926 / 245927 |

Item data: [Blood Knights](https://nether.wowhead.com/tooltip/item/241324),
[Magisters](https://nether.wowhead.com/tooltip/item/241322),
[Shattered Sun](https://nether.wowhead.com/tooltip/item/241326), and
[Thalassian Resistance](https://nether.wowhead.com/tooltip/item/241320).
The same endpoint was checked for every listed ID. Runtime reads use Blizzard's
[specialization API](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpecializationInfoDocumentation.lua)
and [carried-item count API](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua).

## Verification

Automated tests cover profile inheritance/copying, independent ordering and enabled
items, rank mapping, inactive-spec editing, missing/disabled stock, unreadable data,
schema normalization, same-spec characters, combat and inventory batching, readiness
retries, disable/re-enable, macro ownership/conflicts/full storage, duplicate cleanup
and action-slot preservation, failed writes, settings links/counts/layout/navigation,
and Action Bar Profiles' handling of current generated contents.

Manual acceptance in the current client remains: configure two different spec lists,
switch specs, deplete stock, relog, check a same-spec alt, and restore a saved bar
layout. Confirm that the macro target changes while the action-bar button remains
in place. In-game rendering and protected API behavior still need this manual check.
