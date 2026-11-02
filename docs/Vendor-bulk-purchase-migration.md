# Enhanced vendor purchase migration

Adapted from the installed EnhanceQoL 13.16.1 `EnhanceQoLVendor/BulkBuy.lua` and its English labels on October 31, 2026. WhatevrOCD has no EnhanceQoL or Ace library dependency for this feature.

**General > Vendors > Enhanced Vendor Purchases** is enabled by default.

Shift-clicking a vendor item opens the native quantity dialog with **Stack** and **MAX** buttons. These only change the selected quantity; native **Okay** confirms the order. Shift-linking to a focused EditBox, dressing-room clicks and unrelated uses of StackSplitFrame remain native. A separate dialog owner supplies the purchase callback; merchant button callbacks and shared native dialog scripts are not replaced. The dialog's layout is restored when it closes or is reused.

MAX accounts for compatible free bag slots, unlocked partial stacks of the same item variant, available stock, gold, currency/item costs, bundle quantities and unique ownership (including bank items). Unknown item data or cost types do not permit bulk purchasing.

An order purchases chunks within the merchant API's per-call limit, including one-at-a-time purchases of non-stackable items. It waits for the expected item-count increase before submitting another chunk. A visible progress dialog has a Cancel button and can be closed with Escape. The next request rechecks the merchant identity, offer signature, cost and limits. Price/offer changes, merchant closure, combat, UI errors, missing delivery after five seconds, disabling the option and addon shutdown stop further requests. A cancelled request already sent to the game is not rolled back or retried.

EnhanceQoL's Default profile on account `57246143#2` already has `vendorBulkBuy=false`, so no source saved-variable changes are needed. The native in-game dialog and actual purchase delivery still need manual testing in WoW.
