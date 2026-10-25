# UI asset audit — October 21, 2026

Reviewed the active first-party WhatevrOCD, WhatevrProfs (the
`WhatevrItemTracker` checkout), and standalone WhatevrStackTracker sources,
including Lua widgets, XML templates, texture paths, atlases, and Masque skins.
The custom TestFlight reagent panel was included. Deprecated projects and
third-party addon internals were excluded from the modernization changes.

## Updated

| Area | Modern assets / controls |
| --- | --- |
| Settings navigation and content, Inventory text pages, Favorite Contacts manager, Profs item settings | `MinimalScrollBar` connected through `ScrollUtil.InitScrollFrameWithScrollBar`; no legacy scrollbar created |
| Profs spreadsheet window factory | Native `ButtonFrameTemplate`; modern scrollbar when a visible scrollbar is requested; existing wheel-only windows retain that behavior |
| Settings sliders | `MinimalSliderTemplate`, retaining endpoint labels, step rounding, values, and dependency behavior |
| Restocking bank selector | `WowStyle1DropdownTemplate` and radio menus, retaining character-specific bank selection |
| Contacts buttons, mail shortcut, combat edit controls, Profs settings buttons, TestFlight panel buttons | `SharedButtonTemplate` |
| Contacts icon buttons, Stack Tracker button, Profs usable-item buttons | Modern `UI-HUD-ActionBar-IconFrame` atlases; modern pressed/highlight/checked artwork where those states exist |
| Profs launcher and item glow | Modern action-button border/highlight atlases, fitted to the button |
| Combat edit dialog | Native `DialogBorderTranslucentTemplate` |
| Custom Settings navigation, Profs item settings rows/launcher, Prey indicator | Thin solid borders in place of the old decorative tooltip-border texture |
| Blizzard Modern - Dark Masque skin | Modern item normal/pressed atlas overrides in place of old quickslot artwork |
| Dressing Room and Stack Tracker settings item slot | Modern action-button highlight atlas |

## Retained intentionally

- Profs account table cells retain their original tooltip background and border
  artwork. The flat replacement was reverted after visual feedback on the account
  concentration panel; the shared table styling also applies to the other account tables.
- Standalone WhatevrStackTracker already uses native `ActionButtonTemplate` and
  modern bag-slot art. It needed no changes.
- Native window, input-box, checkbox, cooldown, settings-row, and tab templates
  remain in use. An older template name alone does not indicate obsolete art.
- The Inventory transfer text editor retains Blizzard's `InputScrollFrameTemplate`
  and its native editing behavior.
- Item/spell icons, custom Kenzo skin artwork, solid fills/masks, and deliberate
  status-bar texture choices remain intact. Damage Meter defaults to its modern
  Blizzard bar atlas; its explicitly selected alternative textures remain available.
- Masque can override button appearance according to the user's selected skin.

## Verification

- 50 Lua regression tests passed: 48 WhatevrOCD tests and two WhatevrProfs tests.
- 90 first-party Lua source files passed Lua 5.1 syntax checks.
- Five Python release-asset tests passed.
- Remaining legacy scrollbar/button/slider/dropdown/quickslot/dialog/tooltip-border
  references were scanned in the active first-party source files.
- In-game visual confirmation is still required after `/reload`, particularly
  Contacts icon states, Restocking bank selection, Settings sliders, and Profs rows.

## Reference definitions

- [Blizzard minimal scrollbars](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml)
- [Blizzard minimal sliders](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedXML/Shared/Slider/MinimalSlider.xml)
- [Blizzard action-button atlas states](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml)
