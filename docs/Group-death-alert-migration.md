# Group death alert migration

Captured the EnhanceQoL 13.16.1 Default profile on account `57246143#2` on October 31, 2026.

The migration includes only the active text alert behavior:

- All roles (tank, healer, damage), with no role overrides or custom messages.
- Class-colored short player name followed by ` died`; suffix text is white.
- Two-second duration; a new alert replaces the old text and restarts the duration.
- Fonts\FRIZQT__.TTF at 28 points, OUTLINE, HIGH frame strata, white RGBA 1/1/1/1.
- CENTER relative to screen CENTER, x=17, y=232, matching saved Edit Mode coordinates.
- Player and party/raid member deaths; pets, outsiders, living units and feign death are excluded.

WhatevrOCD exposes only **Group Death Alerts** under **General > Group Finder**, enabled by default.
No sounds, TTS, role configuration, text customization or extra display controls are added.
The feature listens for `UNIT_DIED`, scans only the current roster when needed, and uses a cancellable one-shot hide timer.
Restricted GUIDs, names and death state are skipped through the shared safe-value readers.
Disabling the feature unregisters its event, cancels the timer and hides the text.

EnhanceQoL's `groupToolsDeathAlertEnabled` is disabled during the saved-variable handover, after backing up the file while WoW is closed. Other Group Tools settings remain untouched.
