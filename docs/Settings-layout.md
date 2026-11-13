# Settings layout

Use the Appearance page as the visual model for related settings:

- Enclose each group in a fitted inset with a continuous background reaching its
  inside edges. Do not stretch the border to fill unused viewport space.
- Use a large yellow header and a thin gold divider, without a black header strip.
- When a group has a master checkbox, use that checkbox as the header inside the
  inset. Keep ordinary option labels white and descriptions smaller and gray.
- Use two columns when there is enough space, falling back to one on narrow pages.
  Master groups read down each column; custom editors retain their required width.
- Preserve explicitly arranged columns, such as General on the left and per-bar
  cooldown modes on the right of Action Bars.
- Keep slider values in the checkbox position beside their titles.
- Use Title Case for setting labels, headings, and dropdown choices, including
  words such as In, When, and The. Preserve item-link markup and command spelling.
- Disable dependent controls when their controlling toggle is off, including
  nested dependencies. Independent features retain their own controls.
- Describe what settings do; omit migration history and statements about saved
  values that can become stale when the user changes them.

The shared renderer applies the model to all settings groups. It recognizes
master checkboxes through their dependencies or the initializer's `sectionMaster`
flag. Appearance uses `category.layout = "optionsInset"` for its page-wide group.
Existing settings, defaults, and enabled states must remain unchanged by layout.

## Sidebar organization

The settings registry retains feature-owned categories and their IDs. The sidebar
combines their sections into pages by task; existing numeric links open the new page
and scroll to the original feature's section. No settings or storage keys move.

| Page | Contents |
| --- | --- |
| General | General features, commands, notifications, quests, social settings, camera, environment, XP/reputation, group invites, Auction House, Crafting Orders, bag buttons, vendor markers, Dungeon Journal, Automations (item, loot, and purchase confirmations), Character Sheet, Trading Post, Unit Frames, Dressing Room, Minimap, Waypoints, Damage Meter |
| Action Bars | General bar controls above per-bar cooldown modes in two full-width insets |
| Appearance | Transformations, profession equipment, and Dark Mode |
| Audio & Sounds | Output, emotes, game sounds, mount sounds, dungeon dialogue, profession sounds, warlock sounds, and other selected sounds |
| Combat & HUD | Indicators, durability and mana displays, pet reminders, keystone automation, BigWigs integration |
| Tooltips | Unit details, styling, realm information, Group Finder flags, chat-link tooltips, IDs |
| Auto Potion | Macro status and potion selection/priorities |
| Auto Flask | Macro status, default flask priorities, and optional spec overrides |
| Currency | Currency display and per-currency controls |
| Inventory Manager | Inventory Manager, junk, deposits, gold, Auction Mail |
| Stack Tracker | Tracked auras, stack thresholds, and display settings |
| Compatibility Checks | Overlapping features from other addons |
| /Commands | Read-only command reference, including aliases, arguments, and feature requirements |
| Modules | Module enable switches |

Small sidebar gaps separate Auto Potion and Compatibility Checks from the preceding groups.

Use **Jump to section** for individual features on the combined pages. Currency,
Tooltips, and Audio retain separate pages because their detailed controls warrant
dedicated space. Auto Potion and Auto Flask also keep their own pages. Smaller related features and inventory sub-tabs stay grouped.

Ordered editors can set `layoutSingleColumn` on their section header to keep
priority rows vertical even when the settings window has room for two columns.

Inventory Manager keeps its shortcut full width, then packs its sections into
the shorter of two columns. Its export buttons and item-level editor fit within
those columns; `layoutCompact` prevents custom rows from forcing full-width breaks.
All Junk controls share one inset, and all Deposits controls share another;
their list management and rule subsections use smaller headings inside the group.
The page stacks sections vertically at narrower widths.
