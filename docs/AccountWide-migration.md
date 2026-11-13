# Account Wide Interface Settings implementation and handover

The approved replacement is implemented in [WhatevrInterfaceSync.lua](../WhatevrInterfaceSync.lua). It is a separate controller inside WhatevrOCD, with two checkboxes under **General > Interface Sync**: **Share Interface Settings** and **Include This Character**. No Apply or camera-capture button is needed. The original addon and its saved profile remain untouched.

## Included scope

The runtime registry contains exactly the **79 approved policies** from the [audit inventory](AccountWide-cvar-audit.json):

- 73 reviewed preference values, including the six remaining explicit overrides.
- Two tutorial-progress fields, applied by adding completed bits through the native bitfield API.
- Four camera preferences. All four are already saved in the current installation; on a new installation, missing values are automatically captured from **Whutevr - Tichondrius**.

There are no handlers for the 337 local settings, 48 declined CVars, existing addon owners, or native account-wide preferences. PvP preferences, battlefield-map controls, graphics/audio export, chat windows, FindCrafter joining, bag sorting, and automatic Edit Mode layout selection are outside this controller.

## Behavior

The versioned account root is `WhatevrOCDDB.interfaceSync`; character exclusion is stored in `WhatevrOCDCharDB.interfaceSync`. Reviewed values seed missing entries before any character can contribute changes. Unknown or malformed entries are discarded from this controller's own values table. Future unsupported database versions are left untouched and inactive.

While **AccWideUILayoutSelection** is loaded, the replacement neither applies nor captures preferences. Once it owns the feature, it waits five seconds after initial loading, checks current CVar storage and writeability, and writes only changed values. Application during combat or an encounter is deferred to the relevant end event. Unsupported, locked, rejected or non-persistent writes are retained as diagnostics, without a polling/retry loop.

Later changes in Blizzard settings update the shared values through selected CVar events. A character whose initial value could not be applied cannot replace that reviewed seed with its local value. Logout captures eligible settings; tutorial progress always merges. Ordinary zone loading screens do not reapply login preferences or snap the camera.

Action-bar visibility preferences still share the `enableMultiActionBars` CVar. Interface Sync leaves the visible rebuild to Blizzard's native world/action-bar events; a changed mask may therefore appear on the next native refresh or reload. It never calls `MultiActionBar_Update` from addon code, because that writes tainted visibility state into protected bars and can affect later native cooldown updates.

Party and raid frame syncing is entirely excluded by the later user instruction. The 27 previously selected frame CVars and all Edit Mode APIs, adapters, layout writes, hooks and events have been removed. Existing frame entries are pruned from Interface Sync's own saved values; game CVars and saved layouts are not reset or restored. Global threat warnings and target-frame aura filtering remain shared because they are unrelated to party/raid frame layout or presentation. All ten arena/PvP settings, the honor-bar preference, battleground calendar filter and battlefield-map syncing are also excluded by the subsequent PvP removal request. Reload after updating to unload hooks from the previous version and clear existing taint.

Existing captured camera values are preserved. Automatic seeding of a missing camera value is restricted to Whutevr on Tichondrius, after loading and outside combat, encounters, vehicles, taxis, flying and pet battles. Normal distance uses `GetCameraZoom`; the other three fields use Whutevr's current native saved camera values. Historical audit camera values are never fallbacks. Normal distance also adjusts the visible zoom. Pitch, pet-battle and vehicle distances use the native saved-camera CVars, matching the source mechanism; verify their effect across the appropriate transitions in game.

Disabling sharing or excluding a character stops capture/application and leaves the last applied game values in place. Re-enabling applies the shared values before accepting new edits.

## In-game handover

1. Disable **Account Wide Interface Settings** for the characters that will use the replacement, then reload on **Whutevr - Tichondrius**. Leave WhatevrOCD enabled.
2. Shared values apply automatically five seconds after initial loading. All four camera values are already saved in this installation. Only on a new installation with missing camera values does Whutevr need to supply an ordinary, grounded baseline automatically.
3. Run `/what interfacesync` to see pending camera seeds or unsupported/rejected settings. `/what interfacesync apply` retries application on request; `/what interfacesync save` captures eligible current values.
4. Check Whutevr's selected preferences, then log into a second character. Later changes made in Blizzard settings should follow to the other character on its next login.
5. Test **Include This Character** and **Share Interface Settings**, then restore the desired controls. Confirm local graphics/audio and permanent addon settings remain unchanged.

Do not remove the original addon until the in-game checks pass. Keeping it loaded intentionally keeps this replacement inactive.

## Verification

Automated checks cover registry parity with the audit, explicit overrides, alt seed protection, source-addon coexistence including late loading, native scope changes, read-only/rejected writes, later edits, tutorial unions, deferred application, camera origin/context, stale frame/PvP-entry cleanup, absence of party/raid frame, battlefield-map and Edit Mode access, character exclusions, disable/re-enable, load-delay controls and ordinary zone transitions. The runtime files compile under Lua 5.1.

Manual checks remain required for the current WoW client: native secure-CVar permissions, party/raid and PvP exclusions, action-bar visibility, map/calendar filters, native meter/defensive systems, tutorial persistence, the four camera transitions, logout/reload and second-character behavior. These checks have not been performed by the automated harness.

The remaining CVar and tutorial helpers were checked against these primary sources:

- [CVar API and write flags](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/CVarDocumentation.lua).
- [Tutorial bitfield format and native helpers](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedXMLBase/CvarUtil.lua).
