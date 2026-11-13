# Can I Mog It? tooltip migration

Implemented from the November 4, 2026 review of **Whutevr - Tichondrius**, using Can I Mog It? **12.1.5-1** as the reference. Collection/source matching, item exceptions, binding colors, concise text, and the seven required tooltip icons are adapted from the installed addon by RoseTwiddler/TorelTwiddler, Ami Yuy, and gewoonnico. The original project is [CanIMogIt](https://gitlab.com/toreltwiddler/CanIMogIt).

## Included

- Equipment appearance tooltips: **Learned.**, **Learned from another item.**, or **Not learned.** Both known and unknown results are shown.
- Original blue, yellow BoE, and pink Warbound icons/text. Binding is read from each displayed tooltip, so two copies of the same item can have different binding colors.
- Matching appearances across sources of the same equipment subclass, including universal cosmetic sources. An appearance collected only on an incompatible armor type does not mark the hovered item as learned.
- The concise wording combines known cross-character states as the original non-verbose setting does. It does not suppress equipment because Whutevr cannot currently equip it.
- Decor ownership, including items placed in a house. Missing catalog data remains pending rather than appearing unowned. Both the installed catalog counts and newer aggregate stored/placed counts are supported.
- Item exceptions from the reference addon, including hidden shoulders/belt and excluded starter/boost equipment.
- Known-decor merchant markers share the ownership query, retaining the existing tooltip-based fallback.

Bag overlays, sets, source locations, verbose text, catalyst information, toys, pets, mounts, and ensembles remain excluded, matching Whutevr's reviewed settings. Transmog Upgrade Master keeps its existing upgrade/catalyst displays.

The feature runs independently of CanIMogIt. Its copied icons are under `Textures/CollectionStatus`; it does not refer to the original addon's icon directory. It does not scan all appearances, modify source saved variables, or change Blizzard's native appearance-tooltip setting.

## Settings and handover

**Tooltips > Collection Status** contains two enabled-by-default controls:

- **Collection Status Tooltips**: the independent equipment/decor master switch.
- **Decor Ownership**: the decor sub-option.

These defaults capture Whutevr's reviewed preset. Later WhatevrOCD choices remain saved; source settings are not reimported on every login. The controls are independent of the unit-tooltip enhancement switch.

While **Can I Mog It?** is loaded, it remains the tooltip owner and WhatevrOCD's replacement does no classification or collection-event work. **Disable Can I Mog It? for Whutevr and reload** to hand over to WhatevrOCD. Keep the source installed for comparison or rollback. Re-enabling it and reloading returns ownership to it without duplicate status lines.

## Runtime behavior

The implementation is the `WhatevrCollectionStatus.lua` section of `WhatevrTooltips.lua`. Its feature domain uses the account-wide `collectionStatus` saved root. One guarded item-tooltip hook covers ordinary item, item-link, reward, and comparison tooltip contexts. The controller cleans up its event listeners and displayed text when disabled.

Collection results use a **512-entry cache keyed by full item link**. Binding context is not cached with appearance identity. Pending metadata is not cached as an unlearned appearance; requests are deduplicated and capped at **128 outstanding item IDs**. Only visible pending tooltips receive up to three brief retries. Collection/storage events invalidate results and update owned tooltip text without adding duplicate lines or replacing native comparison data. There is no idle ticker or whole-collection scan.

The [client's transmog API definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/TransmogItemsDocumentation.lua) and [housing catalog definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/HousingCatalogUIDocumentation.lua) were checked alongside the installed reference source. Unsupported or restricted queries fail without a misleading status line.

## Validation

Automated coverage in `tests/WhatevrCollectionStatus_test.lua` exercises exact and alternate sources, incompatible armor and cosmetic sources, item variants, binding colors, pending item/source/catalog data, source coexistence, duplicate callbacks, updates, recycled tooltip lines, restricted reads, disable/re-enable, cache eviction, and request backpressure. Settings and bundle tests cover the section's independent enable switch and production load order.

Manual checks on Whutevr remain necessary:

1. With CanIMogIt still enabled, verify one collection-status line.
2. Disable CanIMogIt and reload. Hover known, unknown, and alternate-source items in bags, merchant, quest rewards, chat links, and comparison tooltips.
3. Compare BoE, bound, and Warbound copies, plus other armor types and non-transmoggable equipment.
4. Check stored, placed-only, and unowned decor; collect a new appearance/decor item and verify that a visible tooltip updates.
5. Check Baganator, Transmog Upgrade Master, and vendor markers; toggle each new option and reload to confirm persistence.
