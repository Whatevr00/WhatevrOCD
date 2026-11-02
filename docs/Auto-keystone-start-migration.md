# Automatic keystone start migration

EnhanceQoL 13.16.1's Default profile on account `57246143#2` had `autoKeyStart=true` on October 31, 2026. Its `enableKeystoneHelper=false` setting meant the original automatic start was dormant: EnhanceQoL calls StartChallengeMode only when its own local helper button's timer reaches zero.

The replacement uses native `START_PLAYER_COUNTDOWN` events initiated by the player. This supports WhatevrOCD's `/pull` and `/what pull` commands, plus other local countdowns which use Blizzard's countdown API. Countdown events initiated by other players and DBM-only addon messages do not arm automatic start. No keystone helper buttons, ready checks, or chat announcements are added.

**Combat & HUD > Instance Automation > Start Keystone After Pull Countdown** is enabled by default.

The keystone window must be open, with a key slotted, when the countdown starts. At expiry, the same window must still be open and the key's dungeon and level must still match. Combat, active encounters, active challenges, restricted data and unavailable APIs prevent automatic start. Countdown cancellation or replacement, closing the window, entering the world, combat, a challenge starting, disabling the option or shutting down the addon cancels pending work.

The implementation uses one deferred callback per armed countdown, with no tickers or polling. The keystone window stays available if the native start call raises an error or returns false. Actual protected-client behavior still requires an in-game check.

Only EnhanceQoL's `autoKeyStart` setting is disabled during handover, after making a byte-for-byte backup while WoW is closed. All other keystone and helper preferences are preserved.
