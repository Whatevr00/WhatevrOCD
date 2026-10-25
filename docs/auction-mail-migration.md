# Auction Mail migration

Auction Mail now lives in WhatevrOCD > Inventory Manager > Auction Mail (`/what auctionmail`). Its enable switch is in the new settings window under Inventory Automation > Auction Mail.

On first use, existing WhatevrProfs recipients, item IDs, enable state, and all characters’ Keep here exclusions are copied to WhatevrOCDDB.auctionMail. WhatevrProfs is an optional dependency so its saved variables are available before migration when enabled. Existing source data remains intact as a backup; explicit edits in WhatevrOCD prevent later imports from replacing the new preferences. If WhatevrProfs is disabled before the first migration, enable it for one login to load its saved data.

The old WhatevrProfs runtime and settings page have been retired. Its profession launcher’s Auction Mail shortcut forwards to the new tab. WhatevrOCD works independently after migration.

The tab provides a shared recipient and item list, carried counts, per-character Keep here controls, individual removal, and item drag/link input. Standard item tooltips are retained. Item entry accepts typed/pasted IDs or links and dragged items; Inventory Manager does not intercept Shift-clicks. Rows use the same scrolling list, native inset, compact entry controls, and white Auction House-style column labels as the other inventory tabs.

At a mailbox, Prepare Auction Mail attaches at most twelve eligible stacks, one confirmed attachment at a time. It skips locked and bound items and Keep here exclusions. It refuses existing attachments, gold, COD, combat, and an occupied cursor. A two-second attachment timeout stops without retries. The mailbox must remain on Send Mail during preparation. Sending requires a separate click; the recipient, attachment snapshot, and gold/COD fields are checked again immediately before SendMail. Closing the mailbox or disabling integration cancels preparation. The addon never sends mail automatically or loops to send another batch.

Validation covers saved-data migration, exclusion preservation, recipient edits, the five-tab manager, mailbox preconditions, asynchronous attachment acknowledgment/timeout, twelve-stack limits, reagent bags, manual confirmation, changed recipients, pending-send deduplication, and removal/Keep here controls. Native WoW rendering and actual mail delivery require an in-game check after syncing both addons and reloading.
