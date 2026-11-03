# Personal tooltip migration

The October 30, 2026 migration transfers the enabled behavior and selected values from the local EnhanceQoLTooltip profile. WhatevrOCD runs independently of EnhanceQoLTooltip. Its settings now live under **WhatevrOCD > Tooltips**.

- Faction/PvP lines and health bars hidden; player names and class lines class-colored.
- Guild names use the fixed yellow RGB color (1, 0.82, 0). Use Coloured Names controls both guild and player-name coloring. Guild rank is not shown.
- Target-of-target uses unit colors and full realm names.
- Equipped average item level is enabled; specialization and inspect modifier controls were removed. Inspect requests use a 1.25-second cooldown, a two-second timeout, and a 64-entry, 30-second cache. They skip combat and an open Inspect UI, abandon ownership when another addon inspects, and never clear a request they no longer own.
- Show Mythic+ Information controls the overall rating and season dungeon breakdown together. Shift is always required for the dungeon breakdown. The separate best-run display was removed.
- Realm information uses the selected **connected realms** field. Legacy saved language/type booleans were superseded by EnhanceQoL's selected-fields table; those fields remain off. Group Finder realm tooltips and language/region flags remain enabled.
- Cursor-right anchoring, horizontal offset 20, vertical offset 0, and 100% scale are fixed; their controls were removed.

Previously disabled item/spell/currency IDs, inline icons, automatic housing previews, mounts, NPC links, quest IDs, and tooltip-hiding rules remain disabled; WhatevrOCD's existing ID feature remains independent. This migration does not enable every option offered by EnhanceQoL.

Tooltip ID does not force native tooltip-data replays in combat or for unit tooltips. For NPCs, it retains only a readable GUID and data-instance number, then adds or toggles its own ID text on Shift changes. Secret unit tokens and native line data are not cached or replayed. Other restricted tooltips retain their native refresh behavior; readable non-unit tooltips outside combat and item comparisons still use their normal refresh paths.

Realm facts were extracted from the installed EnhanceQoLTooltip generated dataset, sourced from Blizzard Game Data API on May 16, 2026. They are a bundled snapshot, not a live realm service. Realm flag TGA assets were migrated from the installed EnhanceQoL Assets directory. The tooltip behaviors were reimplemented from the installed EnhanceQoLTooltip sources; the generated data and flag assets retain that provenance.

Manual checks: hover self/nearby players and NPCs; inspect a player while hovering another; open/close the native Inspect window; check target changes, rating/dungeon rows, connected realms, and Group Finder flags; compare item/reference/shopping tooltip scale and cursor anchoring. Toggle features and the details master switch to verify cleanup. Try restricted unit data in combat. Source options should be off before testing ownership.
