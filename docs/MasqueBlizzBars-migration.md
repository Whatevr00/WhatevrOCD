# Masque Blizzard Bars migration

WhatevrOCD now provides the Blizzard-button bridge previously supplied by
MasqueBlizzBars. Masque itself remains an optional dependency and owns all skin
configuration. No additional settings or saved-variable imports are required.

The integration preserves Masque's **Blizzard Action Bars** namespace and the
original static group IDs, including the upstream left/right bar naming. Existing
per-group skin choices therefore remain in Masque's database.

Coverage includes eight action bars, pet, possess, stance and vehicle buttons,
spell flyouts, extra and zone ability buttons, pet battles, and all four cooldown
viewers. Dynamically created buttons and late-loaded Blizzard frames are discovered
through events and hooks. Registration waits during combat and restricted states.
The separate pet-battle and extra-action event paths replace an overwritten event
handler in the installed source.

Disable **MasqueBlizzBars**, keep **Masque** and **WhatevrOCD** enabled, then reload.
While the standalone addon is loaded, WhatevrOCD yields all button registration to
it. Enabling the standalone addon again and reloading restores its ownership.

Manual checks: compare saved skins on every bar and cooldown viewer; open a spell
flyout; use a vehicle, zone ability and extra-action button; enter a pet battle;
change a Masque skin and disable/re-enable individual Masque groups; resize a
cooldown icon; verify combat and instance transitions without blocked-action errors.

Adapted from the locally installed MasqueBlizzBars 12.1.5.0 by SimGuy. The MIT
copyright and license are retained in `licenses/MasqueBlizzBars.txt`.
