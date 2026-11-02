# EnhanceQoL migration review

Review the remaining items one at a time before starting further migrations.
Approval during this review queues an item for later implementation.

## Queued for later

None remaining from the approved queue.

## Completed

- [x] Keystone Helper: ready check plus left-click 10-second/right-click 5-second
  pull timers, Blizzard + DBM broadcasts and current party announcements. One
  enabled-by-default option in Combat & HUD > Instance Automation. See
  [helper migration details](Keystone-helper-migration.md).

- [x] Enhanced vendor purchases: Stack and MAX quantity buttons and confirmed,
  cancellable bulk orders, including non-stackable items. Enabled by default in
  General > Vendors. EnhanceQoL was already disabled for this feature. See
  [vendor purchase details](Vendor-bulk-purchase-migration.md).

- [x] Automatic keystone start after a local Blizzard pull countdown. Enabled by
  default in Combat & HUD > Instance Automation. The key must already be slotted
  and its window remain open. See [keystone start details](Auto-keystone-start-migration.md).

- [x] Group death alerts: text only, all roles, class-colored names, two-second
  duration, and the current fixed font/color/position. One enable checkbox in
  General > Group Finder. No sound or TTS support. See
  [death alert migration details](Group-death-alert-migration.md).

- [x] Sound muting: migrated all 31 enabled selections (446 unique sound IDs) into
  Audio & Sounds. Existing overlaps are merged; new groups default enabled.
  See [sound migration details](EnhanceQoL-sound-migration.md).

## Skipped

- Cursor Ring.
- Mouse Trail.
- Group Tools panel (target markers, world markers, and countdown buttons).
- Hide action bars 1 and 6 while skyriding.

Earlier migration decisions remain in effect; this list records the current review.
