# Auto Flask module plan

Status: implemented November 6, 2026, in `WhatevrAutoFlask.lua`. Automated
verification is complete; current-client manual acceptance remains. See
[setup and behavior](AutoFlask.md).

## Recommended behavior

Add an independent **Auto Flask** module, modeled on Auto Potion, that maintains
one account macro named `AutoFlask`. Put that macro on an action bar once. It uses
the highest-priority enabled flask currently in the player's bags, with priorities
resolved for the player's active specialization. The player presses the macro to
consume a flask; login, bag changes, and spec changes only update its selection.

Start with one account-wide Default list. Every spec uses that list until the
player enables **Use Custom Priorities For This Spec**. Customization copies the
Default list on first use and then saves an independent ordered list and enabled
items for that spec. Later Default edits affect inheriting specs, while customized
specs retain their choices. Switching custom priorities off resumes Default use
and retains the custom list for later reuse. **Copy Default** explicitly replaces
the saved custom list with a fresh copy.

This keeps setup small for one seasonal main: configure Default once and create
overrides only for specs with different flask preferences. Lists are account-wide
by numeric specialization ID, so two characters of the same spec share preferences.
Per-character overrides and named profiles are deferred unless a real need arises.

## Settings experience

Add an **Auto Flask** sidebar page beside Auto Potion and an independent switch on
Modules. Match the existing fitted insets, yellow headings, thin gold dividers,
item-link tooltips, checkboxes, and priority arrows documented in Settings-layout.md.

1. **Macro Status:** active spec, resolved list (Default or spec override), selected
   flask link and carried count, and Rebuild Macro. Show waiting, missing-stock,
   all-disabled, full-macro-list, or ownership-conflict states explicitly.
2. **Flask Priorities:** an **Edit Priorities For** dropdown containing Default and
   this character's specs. Initially select the active spec; mark its use of Default
   clearly when it inherits. Inactive specs can be configured without changing spec.
3. Spec views expose **Use Custom Priorities For This Spec** and **Copy Default**.
   Inherited rows display the Default list with editing disabled. Selecting Default
   edits that list directly. Copy Default is available only for a custom list.
4. Each item/rank has an enable checkbox, priority number, item icon/link, bag count,
   and up/down controls, following Auto Potion. Rank 1 and Rank 2 remain independently
   orderable, allowing either quality-first or cheaper-flask-first preferences.

The editor selection and active runtime spec are separate. Browsing Frost while
playing Blood changes only the editor. Changing an inactive spec's settings must
not put Frost's flask into the active Blood macro.

The accompanying conversation mockup uses a Death Knight and illustrative flask
labels/counts; it does not propose specific best-in-slot flasks or item IDs.

## Selection and fallback rules

- Resolve the active spec's enabled custom list, otherwise Default. Never continue
  into Default after exhausting a custom list: the custom list fully defines its
  allowed flasks and their fallback order.
- Select the first enabled item with a readable positive count in carried bags.
  Skip absent or disabled items; exclude bank stock. Do not select by price,
  simulated performance, or role automatically.
- If none of the enabled items are carried, keep the highest-priority enabled item
  as the macro's tooltip/use target and show **No Allowed Flasks In Bags**. Do not
  select a different flask outside the resolved list. If everything is disabled,
  use `#showtooltip` alone and show **No Flasks Enabled**.
- A transiently unavailable spec, unreadable inventory count, or incomplete API
  result is a waiting state. Preserve the last valid macro and retry on appropriate
  readiness events instead of guessing a different selection. A confirmed character
  without a specialization can use Default.
- Spec changes affect the next flask use. Existing flask buffs retain normal game
  behavior; automatic replacement, buff reminders, and aura-based consumption gates
  are outside this first version.
- Start the module disabled. Seed the first list with catalog ordering and no
  enabled flasks, so initial setup explicitly chooses allowed items. Append future
  catalog additions disabled to saved lists. Preserve the order of existing items
  and remove obsolete/invalid references through versioned validation.

## Module and storage design

Runtime file: `WhatevrAutoFlask.lua`; module ID: `autoflask`;
controller: `core.AutoFlask`; account database root: `flaskMacros`.

```lua
WhatevrOCDDB.flaskMacros = {
  version = 1,
  defaultProfile = { itemOrder = {}, disabledItems = {} },
  specProfiles = {
    -- Numeric spec ID; example only.
    [250] = { useCustom = true, itemOrder = {}, disabledItems = {} },
  },
  ownedMacros = {},
}
```

Register the root before core database pruning. Validate nested dynamic spec/item
keys and migrate explicitly. Keep the item catalog immutable; resolve profile order
into a separate list. Auto Potion currently mutates its catalog to apply ordering,
which should not be copied for multiple simultaneously stored spec lists.

Use the current client's specialization API with guarded reads and stable numeric
spec IDs, never localized names or spec slot numbers. Blizzard's generated API
documentation distinguishes the specialization index from the returned `specId`:
[SpecializationInfoDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpecializationInfoDocumentation.lua).

## Runtime and existing integrations

- Mirror Auto Potion's coalesced bag updates, inventory-batch listener, deferred-work
  owner, macro-index invalidation, combat deferral, and cursor-aware retry behavior.
  Add player spec-change readiness handling and ignore other units' spec changes.
- Reconcile after login, settled spec changes, relevant bag changes, settings edits,
  macro changes, and module re-enable. No continuous polling or aura scan is needed.
- Generate a short `#showtooltip item:ID` plus `/use item:ID` macro for the resolved
  selection. Update the same account macro in place, preserving action-bar references.
  No macro per spec, per character, or cast sequence is needed.
- When work is deferred, recompute the current spec, list, and bag selection before
  writing. Discard stale callbacks; the newest context wins. Disabling unregisters
  listeners and cancels pending work while retaining preferences and the last macro.
- Reuse Auto Potion's ownership/conflict behavior and managed-duplicate handling:
  recognize generated bodies, preserve unrelated same-name macros, defer if the
  cursor is occupied, and report full macro storage or failed writes.
- Extend Action Bar Profiles' generated-macro recognition to Auto Flask. That code
  currently recognizes only Auto Potion; restoring an old snapshot must reuse the
  current owned AutoFlask macro instead of restoring its previous item selection.
- Keep Auto Potion's potion preferences independent. Start from its proven pattern;
  extract a small shared macro-ownership helper only if implementation needs it.

## Implementation and acceptance

1. Confirm the supported current-client flask catalog and quality-specific item IDs.
   Add storage validation and pure profile resolution/selection first.
2. Add macro ownership, deferred reconciliation, inventory/spec lifecycle, and
   Action Bar Profiles integration. Register the module and TOC entry.
3. Add settings with the editor/runtime distinction, inherited read-only rows,
   item links/counts, and persistent checkbox/order behavior.
4. Verify shared defaults, independent custom lists, toggling inheritance, explicit
   copying, same-spec alts, rank choices, missing stock, all-disabled lists, catalog
   updates, and malformed saved data. Verify that browsing an inactive spec never
   changes the active selection.
5. Verify combat/spec readiness, unavailable counts, rapid spec changes, pending
   callback cancellation, macro conflicts/duplicates/full storage, stable bar
   references, and restoring older Action Bar Profiles snapshots without reverting
   generated flask contents. Run relevant core, settings, saved-variable, Auto Potion,
   and Action Bar Profiles regressions.
6. Run the required sync script after project changes. Manual acceptance should
   cover two specs with deliberately different lists, bag depletion, relogging,
   switching characters, and restoration of a saved action-bar setup.

Raid/Mythic+ presets, talent-loadout overrides, character-specific lists, automatic
best-flask recommendations, and flask-buff reminders can be separate later work.
