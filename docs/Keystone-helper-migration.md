# Keystone Helper migration

Captured the EnhanceQoL 13.16.1 Default profile on account `57246143#2` on October 31, 2026:

- `pullTimerLongTime=10`, `pullTimerShortTime=5`.
- `PullTimerType=4`: Blizzard native countdown plus DBM `D4` pull messages.
- `noChatOnPullTimer=false`: party announcements at start, during the countdown, completion and user cancellation.
- `enableKeystoneHelper=false`: EnhanceQoL's helper was disabled, so no source saved-variable changes are needed.

**Combat & HUD > Instance Automation > Keystone Helper** is enabled by default. The ready-check and pull-timer controls appear in the keystone window for an out-of-combat party leader. No extra duration, appearance or broadcast settings are exposed.

Left-click starts 10 seconds and right-click starts 5 seconds. Either click cancels a running timer, including the native countdown, DBM pull broadcast and a pending WhatevrOCD automatic key start. Closing the window, losing permission, entering combat, disabling the option or addon shutdown cancels its pending work. DBM broadcasts use `INSTANCE_CHAT` for instance groups and `PARTY` for other parties. The protocol is optional; neither DBM nor EnhanceQoL is required.

The ready-check button uses the native ready-check API, shows Checking while pending, and resets on READY_CHECK_FINISHED (with a timeout fallback).

The helper relies on the separately configurable automatic keystone-start feature. It never starts a key itself: the native countdown event triggers the existing guarded key-start logic. Countdown completion still works if automatic start is disabled. Integration tests cover automatic window closure at the timer deadline without sending an erroneous cancellation announcement.

Only a running timer schedules one-second updates; there is no idle OnUpdate loop. Actual native button placement, countdown broadcasts and ready checks still require an in-game check.
