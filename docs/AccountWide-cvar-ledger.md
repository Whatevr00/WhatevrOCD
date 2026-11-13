# Account Wide Interface Settings: complete CVar ledger

Baseline: **Whutevr - Tichondrius**, source profile **Default**, installed source **v2.5.2**. All **507 saved entries across 27 groups** are listed once. See [the audit and decisions](AccountWide-settings-audit.md) for feature-level findings and the review sequence, or [the JSON inventory](AccountWide-cvar-audit.json) for exact values and metadata.

The character selection and client-portability decisions are complete. All 337 unowned client entries are explicitly LOCAL: 277 graphics, 53 audio, four nameplate, one soft-targeting, camera bobbing and the minimap tracking dropdown. The user approved graphics as a group; other entries have individual popup answers. No CVar decisions remain unanswered. Later user instructions remove all party/raid frame syncing (27 earlier approvals) and all PvP-related syncing (13 further approvals); 79 sharing policies remain. The selected policies are now implemented; [in-game handover and verification](AccountWide-migration.md) remain pending. Only **KEEP** means the user approved sharing a preference. Other dispositions follow the explicit omissions, established owners and native-storage rationale below. Cross-PC choices are separate from cross-character sharing. The JSON approvedValue is the selected migration value for KEEP rows; the Whutevr snapshot column remains historical evidence. All explicit overrides are stated in the evidence column. For tutorial fields, approvedMode=merge-seen means seed progress for a union; never replay the whole field. Camera approvedMode=capture-whutevr has an unset approved value until fresh Whutevr capture; never use the historical snapshot as fallback.

## Reading the ledger

All 507 saved CVars appear once. KEEP means the user selected character sharing, including four camera capture policies and two merge-only tutorial policies. OMIT is an explicit user omission; OWNER and PLATY are established ownership exclusions. ACCOUNT is already account-scoped; CLIENT has no server-character storage flag and receives no generic character replay.

Snapshot/default values remain historical evidence. approvedValue plus approvedMode define the selected policy: replace uses the reviewed value; merge-seen uses seed completion only, never whole-field replacement; capture-whutevr has no approved value until a fresh Whutevr capture. Native scope A/C/L means server-account/server-character/neither server flag in the reference. L alone does not prove archiving or live effect; implementation must validate live flags.

| PC policy | Meaning |
| --- | --- |
| LOCAL | User chose to keep this preference per PC. Exclude it from cross-PC imports/exports; preserve the local client value. |
| WOW-CHAR | Reference server-character scope: leave native cross-PC persistence to WoW. Character sharing is selected separately; no additional PC-transfer feature is approved. |
| OWNER | Use the owning addon's existing settings path; no second generic export. |
| ACCOUNT | Server-account setting; follows this WoW account without a PC-specific export. |
| OMIT | User excluded this setting from the migration; do not automatically export it to another PC without a later explicit selection. |

## battlefieldMap (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `showBattlefieldMinimap` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |

## calendarFilters (6)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `calendarShowResets` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved showing this calendar entry and sharing the preference across characters; cross-PC export remains a separate choice. Approved value 1 (show) overrides the saved Whutevr snapshot 0 (hide). |
| `calendarShowBattlegrounds` | `"0"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `calendarShowHolidays` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved showing this calendar entry and sharing the preference across characters; cross-PC export remains a separate choice. |
| `calendarShowWeeklyHolidays` | `"0"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `calendarShowDarkmoon` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved showing this calendar entry and sharing the preference across characters; cross-PC export remains a separate choice. |
| `calendarShowLockouts` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved showing this calendar entry and sharing the preference across characters; cross-PC export remains a separate choice. |

## actionBars (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `enableMultiActionBars` | `"127"` | `"0"` | C | KEEP | WOW-CHAR | 127 duplicates the saved visible state of bars 2-8. Preserve a single representation through the appropriate supported API. User approved cross-character sharing; cross-PC export remains a separate choice. |

## assistedCombat (2)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `assistedCombatHighlight` | `"0"` | `"0"` | C | OMIT | OMIT | User chose No — omit. This excludes synchronization; it does not force highlighting off on another character. |
| `assistedCombatReduceHighlights` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | Controls reduced spell-alert animations when Single-Button Assistant is on an action bar. This setting is independent of assistedCombatHighlight; no sharing/omission decision has been made yet. User explicitly approved sharing this stored preference across characters. Cross-PC exporting remains a separate decision. |

## uiMisc (12)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `missingTransmogSourceInItemTooltips` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `guildRewardsUsable` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | A saved filter preference; do not discard it merely because the value matches the default. User approved cross-character sharing; cross-PC export remains a separate choice. |
| `equipmentManager` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `guildRewardsCategory` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User explicitly approved sharing this stored preference across characters. Cross-PC exporting remains a separate decision. |
| `showCustomSetDetails` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `AutoPushSpellToActionBar` | `"0"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showHonorAsExperience` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `collapseExpandBuffs` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showOutfitDetails` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `miniDressUpFrame` | `"1"` | `"0"` | C | KEEP | WOW-CHAR | Small dressing-room mode is a preference; review its value 1 rather than discarding it as temporary window geometry. User approved cross-character sharing; cross-PC export remains a separate choice. |
| `guildNewsFilter` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | A saved filter preference; do not discard it merely because the value matches the default. User explicitly approved sharing this stored preference across characters. Cross-PC exporting remains a separate decision. |
| `miniCommunitiesFrame` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## blockTrades (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `blockTrades` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## softTarget (7)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `SoftTargetEnemyArc` | `"2"` | `"2"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `SoftTargetEnemyRange` | `"45.000000"` | `"45.000000"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `SoftTargetEnemy` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `SoftTargetFriendRange` | `"45.000000"` | `"45.000000"` | C | KEEP | WOW-CHAR | Parent off: SoftTargetFriend=0; User approved cross-character sharing; cross-PC export remains a separate choice. |
| `SoftTargetFriend` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `SoftTargetFriendArc` | `"2"` | `"2"` | C | KEEP | WOW-CHAR | Parent off: SoftTargetFriend=0; User approved cross-character sharing; cross-PC export remains a separate choice. |
| `SoftTargetForce` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |

## damageMeter (2)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `damageMeterResetOnNewInstance` | `"1"` | `"0"` | C | KEEP | WOW-CHAR | Distinct from WhatevrOCD's optional auto-reset controller, whose default is off. User approved cross-character sharing; cross-PC export remains a separate choice. |
| `damageMeterEnabled` | `"1"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## blockChannelInvites (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `blockChannelInvites` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## worldMap (25)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `questPOILocalStory` | `"0"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showDungeonEntrancesOnMap` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `mapFade` | `"0"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `questPOIWQ` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `scrollToLogQuest` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `digSites` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. User override: 1 -> 0. |
| `worldQuestFilterEquipment` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `primaryProfessionsFilter` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `questPOI` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showDelveEntrancesOnMap` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `dragonRidingRacesFilterWQ` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `contentTrackingFilter` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `miniWorldMap` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `worldQuestFilterReputation` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `worldQuestFilterAnima` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `worldQuestFilterResources` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `secondaryProfessionsFilter` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showQuestObjectivesInLog` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `worldQuestFilterProfessionMaterials` | `"0"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `dragonRidingRacesFilter` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. User override: 0 -> 1. |
| `worldQuestFilterGold` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showTamersWQ` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. User override: 1 -> 0. |
| `questLogOpen` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `showTamers` | `"0"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `worldQuestFilterArtifactPower` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## autoLoot (2)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `autoLootRate` | `"150"` | `"150"` | C | KEEP | WOW-CHAR | Default 150; do not duplicate a loot-speed module without a reason. User approved cross-character sharing; cross-PC export remains a separate choice. |
| `autoLootDefault` | `"1"` | `"0"` | A | ACCOUNT | ACCOUNT | The enable preference is already server-account scoped; autoLootRate is a separate per-character key. |

## mouseoverCast (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `enableMouseoverCast` | `"1"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## systemGraphics (279)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `vrsValarUseWeberFechner` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `colorblindWeaknessFactor` | `"0.5"` | `"0.5"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `ssaoMagicNormals` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `physicsLevel` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `DynamicRenderScaleMin` | `"0.333333"` | `"0.333333"` | L | CLIENT | LOCAL | Parent off: DynamicRenderScale=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsLiquidDetail` | `"2"` | `"2"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ClipCursor` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `graphicsSpellDensity` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `NotchedDisplayMode` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `Gamma` | `"1.2000000476837"` | `"1.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `sunShafts` | `"2"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `hwDetect` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTBeginDraw` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDgroundEffectFade` | `"70"` | `"70"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoShadowMult` | `"1.1"` | `"1.1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDspellClutter` | `"2"` | `"2"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValarAlwaysOn` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `farclip` | `"10000"` | `"1000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDVolumeFog` | `"1"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDprojectedTextures` | `"1"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `useShadowMapping` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDSSAO` | `"3"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsEnvironmentDetail` | `"9"` | `"6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `gxMTDisable` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDWaterDetail` | `"2"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ThreadPoolLimitLP` | `"6"` | `"6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentSpecular` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoFadeOutFrom` | `"50.0"` | `"50.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTAlphaM2` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `volumeFogInterior` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `useMaxFPS` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `entityLodOffset` | `"10"` | `"10"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `dynamicLod` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `DriverVersionCheck` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `SkyCloudLOD` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsGroundClutter` | `"6"` | `"6"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsShadowQuality` | `"3"` | `"3"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `MSAAAlphaTest` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RenderFormat` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `wmoLodDist` | `"400"` | `"300"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDfarclip` | `"7000"` | `"1000"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDgroundEffectDensity` | `"80"` | `"16"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `wmoDoodadDist` | `"2000"` | `"2000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `sceneOcclusionEnable` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoShadowPower` | `"1.34"` | `"1.34"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ssaoMagicThresholdHigh` | `"50"` | `"50"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `FrameBufferCacheForceNoHeaps` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTTerrain` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDlodObjectCullSize` | `"18"` | `"15"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `shadowRt` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `wmoLodDistScale` | `"1.0"` | `"1.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDshadowBlendCascades` | `"1"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoDetailShadowStrength` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `videoOptionsVersion` | `"49"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsSSAO` | `"3"` | `"3"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ThreadPoolLimitHP` | `"6"` | `"6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `cacaoBilateralSimilarityDistanceSigma` | `"0.01"` | `"0.01"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RenderScaleDowngradeBackgroundMinSize` | `"720"` | `"720"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `M2UseInstancing` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `hotReloadModels` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `locateViewerMaxJobs` | `"32"` | `"32"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `volumeFogDisableShadows` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `shadowMode` | `"3"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsOutlineMode` | `"2"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoSharpness` | `".98"` | `".98"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `horizonStart` | `"4000"` | `"800"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `useTargetFPS` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `userFontScale` | `"0.8571"` | `"1.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `gxMTTriggerOnBeginDrawComplete` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ffxNether` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `graphicsParticleDensity` | `"3"` | `"4"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldPreloadHighResTextures` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `occlusionMaxJobs` | `"5"` | `"5"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `volumeFogLevel` | `"1"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValarWeberFechnerConstant` | `"1.000000"` | `"1.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldBaseMip` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `wmoPortalInteriorFade` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `particleMTDensity` | `"70"` | `"100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `textureFilteringMode` | `"5"` | `"5"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDweatherDensity` | `"3"` | `"2"` | L | OWNER | OWNER | WhatevrOCD weather controller; Parent off: RAIDsettingsEnabled=0 |
| `graphicsProjectedTextures` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentTextureLevel` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `MSAAQuality` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `forceClusteredShading` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `specular` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsShadowQuality` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `teleportMaxNoLoadDist` | `"200"` | `"200"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `shadowTextureSize` | `"2048"` | `"1024"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTMisc` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `reflectionMode` | `"0"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxAdapter` | `""` | `""` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoHorizonAngleThresh` | `"0.4"` | `"0.4"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `dnMTUpdate` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsWorldGeo` | `"1x1"` | `"1x1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsGroundClutter` | `"9"` | `"6"` | L | CLIENT | LOCAL | High-level graphics UI setting, not an internal engine parameter; optional per-PC quality-profile review. Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `raidGraphicsOutlineMode` | `"2"` | `"2"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDsettingsEnabled` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `targetFPS` | `"60"` | `"60"` | L | CLIENT | LOCAL | Parent off: useTargetFPS=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDlodObjectFadeScale` | `"100"` | `"100"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxMaxFrameLatency` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDreflectionMode` | `"0"` | `"3"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTLightShafts` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxAFRDevicesCount` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `Brightness` | `"45"` | `"50.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `graphicsSSAO` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `groundEffectFade` | `"70"` | `"70"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentTexCacheSize` | `"32"` | `"32"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsComputeEffects` | `"2"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsQuality` | `"6"` | `"6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `assaoNormals` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `colorblindSimulator` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `screenshotFormat` | `"jpeg"` | `"jpeg"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `reflectionDownscale` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTVolFog` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `entityShadowFadeScale` | `"50"` | `"50"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `AllowSoftwareRenderer` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDParticulatesEnabled` | `"1"` | `"1"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsProjectedTextures` | `"1"` | `"1"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ffxLingeringVenari` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `RAIDshadowTextureSize` | `"2048"` | `"1024"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `CMAA2HalfFloat` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoAdaptiveQualityLimit` | `".45"` | `".45"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `maxLightDist` | `"2048"` | `"2048"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ResizeConstraints` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDparticleDensity` | `"80"` | `"100"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `groundEffectDensity` | `"256"` | `"16"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `waterDetail` | `"2"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `DepthBasedOpacity` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `groundEffectDist` | `"320"` | `"70"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `M2ForceAdditiveParticleSort` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `screenshotSizeOverride` | `"0x0"` | `"0x0"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `LowLatencyMinInterval` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTOpaqueM2NoReflect` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `streamingCameraMaxRadius` | `"250"` | `"250"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ThreadPoolLimitMP` | `"6"` | `"6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoRadius` | `"1.85"` | `"1.85"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDrefraction` | `"2"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDentityShadowFadeScale` | `"25"` | `"10"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `showfootprintparticles` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDwmoLodDist` | `"400"` | `"650"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `useMaxFPSBk` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `RAIDsunShafts` | `"2"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `maxFPSLoading` | `"10"` | `"10"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `TerrainLodDiv` | `"768"` | `"768"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `lodObjectSizeScale` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsLiquidDetail` | `"2"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `videoOptionsVersionDefault` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxPrismEnabled` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `terrainLodDist` | `"650"` | `"400"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDTerrainLodDiv` | `"512"` | `"768"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDlodObjectCullDist` | `"30"` | `"30"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDterrainMipLevel` | `"0"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDclusteredShading` | `"1"` | `"1"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDDepthBasedOpacity` | `"1"` | `"1"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `horizonClip` | `"10000"` | `"1600"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `nearclip` | `"0.2"` | `"0.2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTOpaqueWMO` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ResampleSharpness` | `"0"` | `"0.2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldPreloadSort` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoShadowClamp` | `".98"` | `".98"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsSpellDensity` | `"1"` | `"1"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `SSAOType` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTOutlines` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `streamingCameraLookAheadTime` | `"2000"` | `"2000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDshadowNumCascades` | `"3"` | `"1"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxSlowShaderWarnThreshold` | `"30000"` | `"30000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `forceLODCheck` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentTexLoadLimit` | `"16"` | `"16"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `entityLodDist` | `"10"` | `"10"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `cameraFov` | `"90"` | `"90.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `RAIDdoodadLodScale` | `"100"` | `"100"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `CMAA2ExtraSharpness` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vsync` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `OutlineEngineMode` | `"2"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValar` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDshadowMode` | `"3"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldViewCullMaxJobs` | `"32"` | `"32"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDgraphicsQuality` | `"6"` | `"6"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValarLPUseCornerSampling` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoTemporalSSRadiusOffset` | `"1.0"` | `"1.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `terrainMipLevel` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDhorizonClip` | `"7000"` | `"1600"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDhorizonStart` | `"1900"` | `"800"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `lodObjectCullSize` | `"14"` | `"15"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsTextureResolution` | `"2"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTShadow` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTDecals` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentEmissive` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDrippleDetail` | `"1"` | `"2"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `daltonize` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `refraction` | `"2"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `shadowNumCascades` | `"3"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDterrainLodDist` | `"500"` | `"400"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `maxFPS` | `"200"` | `"120"` | L | CLIENT | LOCAL | Parent off: useMaxFPS=0; Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `M2UseThreads` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `MaxCharacterComponentLoadStartsPerFrame` | `"4"` | `"4"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoBlurPassCount` | `"2"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `volumeFogDisableNoise` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `Contrast` | `"55"` | `"50.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `bodyQuota` | `"100"` | `"100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `lodObjectMinSize` | `"20"` | `"20"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValarUseAsyncCompute` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsDepthEffects` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RenderScale` | `"1"` | `"1.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `RAIDOutlineEngineMode` | `"2"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `textureErrorColors` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `shadowSoft` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `lodObjectCullDist` | `"30"` | `"30"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `wmoPortalFadeScale` | `"1000"` | `"1000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTAlphaPass` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentCompress` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `componentThread` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `AllowSoftwareRendererDX12` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldLoadSort` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsParticles` | `"1x1"` | `"1x1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValarUseMotionVectors` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `particleDensity` | `"50"` | `"100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `particulatesEnabled` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `shadowBlendCascades` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `volumeFogUse16BitTexture` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTOpaqueM2` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `volumeFog` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsViewDistance` | `"6"` | `"6"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDshadowSoft` | `"0"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `rippleDetail` | `"1"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `LowLatencyMode` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsTextureResolution` | `"2"` | `"2"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoTemporalSSAngleOffset` | `"0.0"` | `"0.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsEnvironmentDetail` | `"6"` | `"6"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `screenshotQuality` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `weatherDensity` | `"3"` | `"2"` | L | OWNER | OWNER | WhatevrOCD weather controller |
| `lodObjectFadeScale` | `"150"` | `"100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDworldBaseMip` | `"0"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ResampleQuality` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RenderScaleDowngradeForegroundMinSize` | `"1080"` | `"1080"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ResampleAlwaysSharpen` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDshadowRt` | `"0"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDVolumeFogLevel` | `"2"` | `"2"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `CMAA2Quality` | `"3"` | `"3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTPrepass` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDcomponentTextureLevel` | `"0"` | `"0"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsDepthEffects` | `"3"` | `"3"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `assaoFadeOutTo` | `"300.0"` | `"300.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `clusteredShading` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDgroundEffectDist` | `"200"` | `"70"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `animFrameSkipLOD` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsComputeEffects` | `"3"` | `"3"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ssaoMagicThresholdLow` | `"25"` | `"25"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxApi` | `"d3d12"` | `"auto"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ffxGlow` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `projectedTextures` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `SSAO` | `"3"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ffxVenari` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `HardwareCursor` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `cursorSizePreferred` | `"-1"` | `"-1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `vrsValarEnvLuma` | `"0.050000"` | `"0.050000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `raidGraphicsParticleDensity` | `"4"` | `"4"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `graphicsViewDistance` | `"9"` | `"6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `doodadLodScale` | `"150"` | `"100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `vrsValarGPUMode` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxNewResolution` | `"0x0"` | `"0x0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldIntersectMaxJobs` | `"32"` | `"32"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `gxMTRefraction` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldPreloadNonCriticalTimeout` | `"45"` | `"45"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `worldPreloadNonCritical` | `"2"` | `"2"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `spellClutter` | `"2"` | `"4"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ForceResolutionDefaultToMaxSize` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `reloadUIOnAspectChange` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDlodObjectMinSize` | `"0"` | `"20"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDparticleMTDensity` | `"100"` | `"100"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ffxAntiAliasingMode` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `streamingCameraRadius` | `"100"` | `"100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `maxFPSBk` | `"60"` | `"30"` | L | CLIENT | LOCAL | Parent off: useMaxFPSBk=0; Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `volumeFogDisableLightScattering` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `RAIDentityLodDist` | `"10"` | `"10"` | L | CLIENT | LOCAL | Parent off: RAIDsettingsEnabled=0 Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `ffxDeath` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `GxMonitor` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `DynamicRenderScale` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |
| `GxAllowCachelessShaderMode` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit group instruction: all graphics settings can be per PC. |

## spellOverlay (2)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `spellActivationOverlayOpacity` | `"0.55000001192093"` | `"0.650000"` | A | ACCOUNT | ACCOUNT | — |
| `displaySpellActivationOverlays` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## lossOfControl (6)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `lossOfControlInterrupt` | `"2"` | `"2"` | C | OMIT | OMIT | User omitted synchronization of this individual loss-of-control display mode. Preserve each character's setting; the separately approved master lossOfControl=1 remains enabled. |
| `lossOfControl` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `lossOfControlDisarm` | `"2"` | `"2"` | C | OMIT | OMIT | User omitted synchronization of this individual loss-of-control display mode. Preserve each character's setting; the separately approved master lossOfControl=1 remains enabled. |
| `lossOfControlFull` | `"2"` | `"2"` | C | OMIT | OMIT | User omitted synchronization of this individual loss-of-control display mode. Preserve each character's setting; the separately approved master lossOfControl=1 remains enabled. |
| `lossOfControlRoot` | `"2"` | `"2"` | C | OMIT | OMIT | User omitted synchronization of this individual loss-of-control display mode. Preserve each character's setting; the separately approved master lossOfControl=1 remains enabled. |
| `lossOfControlSilence` | `"2"` | `"2"` | C | OMIT | OMIT | User omitted synchronization of this individual loss-of-control display mode. Preserve each character's setting; the separately approved master lossOfControl=1 remains enabled. |

## systemAudio (60)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `Sound_EnableEmoteSounds` | `"0"` | `"1"` | L | OWNER | OWNER | WhatevrOCD conditional emote controller; Saved 0 may be a temporary conditional mute; it is not evidence that the user wants emotes globally muted. |
| `VoiceVADSensitivity` | `"57"` | `"43"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_DSPBufferSize` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `PushToTalkSound` | `"1"` | `"0"` | A | ACCOUNT | ACCOUNT | — |
| `autojoinBGVoice` | `"0"` | `"0"` | A | ACCOUNT | ACCOUNT | — |
| `Sound_EncounterWarningsVolume` | `"1.000000"` | `"1.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `ChatAmbienceVolume` | `"0.3"` | `"0.3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `VoiceChatMasterVolumeScale` | `"0.000000"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `Sound_EnableGameplaySFX` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `VoiceOutputDevice` | `""` | `""` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `VoiceOutputVolume` | `"50"` | `"50"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnableSoundWhenGameIsInBG` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableAmbience` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_DialogVolume` | `"0.69999998807907"` | `"1.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `VoicePushToTalkKeybind` | `"\u0060"` | `"\u0060"` | A | ACCOUNT | ACCOUNT | — |
| `autojoinPartyVoice` | `"0"` | `"0"` | A | ACCOUNT | ACCOUNT | — |
| `Sound_MaxCacheSizeInBytes` | `"134217728"` | `"134217728"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnableReverb` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `VoiceInputDevice` | `""` | `""` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnablePetSounds` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnablePingSounds` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_OutputDriverName` | `"System Default"` | `"Primary Sound Driver"` | L | CLIENT | LOCAL | The paired output index is owned by WhatevrOCD; do not copy this device label independently. The paired output index is owned by WhatevrOCD; do not copy this device label independently. Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_AmbienceVolume` | `"0.75"` | `"0.6"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `VoiceSelfMuted` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnableArmorFoleySoundForOthers` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnablePetBattleMusic` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `VoiceEnableWhenGameIsInBG` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `Sound_EnableArmorFoleySoundForSelf` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_MusicVolume` | `"0.10000000149012"` | `"0.4"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableMixMode2` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_VoiceChatOutputDriverIndex` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `VoiceSelfDeafened` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_VoiceChatInputDriverIndex` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `VoiceCommunicationMode` | `"0"` | `"0"` | A | ACCOUNT | ACCOUNT | — |
| `ChatSoundVolume` | `"0.4"` | `"0.4"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `Sound_SFXVolume` | `"0.25"` | `"1.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableErrorSpeech` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_PingVolume` | `"1.0"` | `"1.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_OutputSampleRate` | `"44100"` | `"44100"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_ZoneMusicNoDelay` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableAllSound` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_OutputDriverIndex` | `"0"` | `"0"` | L | OWNER | OWNER | WhatevrOCD output-device controller |
| `Sound_VoiceChatInputDriverName` | `"Primary Sound Capture Driver"` | `"Primary Sound Capture Driver"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_MaxCacheableSizeInBytes` | `"174762"` | `"174762"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_NumChannels` | `"128"` | `"64"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnablePositionalLowPassFilter` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `Sound_GameplaySFX` | `"1.000000"` | `"1.000000"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `VoiceInputVolume` | `"50"` | `"50"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `FootstepSounds` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `SoundPerf_VariationCap` | `"32"` | `"32"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_VoiceChatOutputDriverName` | `"Primary Sound Driver"` | `"Primary Sound Driver"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnableMusic` | `"0"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableSFX` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_ListenerAtCharacter` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `Sound_MasterVolume` | `"1"` | `"1.0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableEncounterWarningsSounds` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_EnableDSPEffects` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `Sound_EnableDialog` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this audio value. |
| `Sound_AlternateListener` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |
| `ChatMusicVolume` | `"0.3"` | `"0.3"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. |

## raidFrames (31)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `raidFramesHealthBarColor` | `"FF2B9305"` | `"FF2B9305"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesPosition` | `""` | `""` | C | OMIT | OMIT | User explicitly omitted this legacy field. Preserve native/current layout or filter handling; never import the historical empty position or independently replay the legacy dispel flag. |
| `raidFramesDispelIndicatorOverlay` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDispelIndicatorAnimatedBorder` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesCenterBigDefensive` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `threatWarning` | `"3"` | `"3"` | C | KEEP | WOW-CHAR | Final user choice: share selected-target opacity 100%, threat warnings always, or all-type raid dispel indicators as applicable. |
| `raidFramesDisplayIncomingHeals` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `showDispelDebuffs` | `"1"` | `"1"` | C | OMIT | OMIT | User explicitly omitted this legacy field. Preserve native/current layout or filter handling; never import the historical empty position or independently replay the legacy dispel flag. |
| `raidFramesHealthBarColorBG` | `"FF141414"` | `"FF141414"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDispelIndicatorType` | `"2"` | `"2"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesHeight` | `"36"` | `"36"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayClassColor` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `noBuffDebuffFilterOnTarget` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `raidOptionSortMode` | `"role"` | `"role"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayAggroHighlight` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidOptionDisplayMainTankAndAssist` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayDebuffs` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `showPartyPets` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayOnlyHealerPowerBars` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayLargerRoleSpecificDebuffs` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `showCastableBuffs` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDispelIndicatorOverlayAnimation` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayPowerBars` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesWidth` | `"72"` | `"72"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesHealthText` | `"none"` | `"none"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidFramesDisplayOnlyDispellableDebuffs` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidOptionKeepGroupsTogether` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidOptionLocked` | `"lock"` | `"lock"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidOptionIsShown` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidOptionDisplayPets` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |
| `raidOptionShowBorders` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit all party/raid frame syncing. Existing game values are left in place. |

## tutorialTooltips (2)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `closedExtraAbiltyTutorials` | `"\u0002@nQ@@pL@D@BP@@\u0060A"` | `""` | C | KEEP | WOW-CHAR | User approved sharing by merging completion progress. approvedValue is seed progress only; merge with the character's existing seen bits and preserve Baganator/other writers. Never replay the whole saved field as a replacement. Validate the current bitfield adapter before application. Cross-PC export remains a separate decision. |
| `closedInfoFrames` | `"\u0002@e\u007f\u007fc\u007fo~SXTfFB~VLA[wz\u007fw_@zwA"` | `""` | C | KEEP | WOW-CHAR | User approved sharing by merging completion progress. approvedValue is seed progress only; merge with the character's existing seen bits and preserve Baganator/other writers. Never replay the whole saved field as a replacement. Validate the current bitfield adapter before application. Cross-PC export remains a separate decision. |

## empowerTap (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `empowerTapControls` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## selfCast (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `autoSelfCast` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## camera (5)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `cameraSavedDistance` | `"34.000072"` | `"5.550000"` | C | KEEP | WOW-CHAR | User approved sharing from a fresh Whutevr baseline at migration. Historical values are evidence only; approvedValue remains unset pending capture. Verify the current camera adapter before application. |
| `cameraBobbing` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `cameraSavedPetBattleDistance` | `"10.000966"` | `"10.000000"` | C | KEEP | WOW-CHAR | User approved sharing from a fresh Whutevr baseline at migration. Historical values are evidence only; approvedValue remains unset pending capture. Verify the current camera adapter before application. |
| `cameraSavedPitch` | `"43.199680"` | `"10.000000"` | C | KEEP | WOW-CHAR | User approved sharing from a fresh Whutevr baseline at migration. Historical values are evidence only; approvedValue remains unset pending capture. Verify the current camera adapter before application. |
| `cameraSavedVehicleDistance` | `"49.999100"` | `"-1.000000"` | C | KEEP | WOW-CHAR | User approved sharing from a fresh Whutevr baseline at migration. Historical values are evidence only; approvedValue remains unset pending capture. Verify the current camera adapter before application. |

## externalDefensives (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `externalDefensivesEnabled` | `"1"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## combatMisc (6)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `TargetAutoEnemy` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `TargetAutoLock` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `assistAttack` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. User override: 0 -> 1. |
| `TargetAutoFriend` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `stopAutoAttackOnTargetChange` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. User override: 0 -> 1. |
| `TargetEnemyAttacker` | `"1"` | `"1"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## nameplates (38)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `showVKeyCastbarOnlyOnTarget` | `"0"` | `"0"` | C | PLATY | OWNER | Platynator (native renderer replaced / scale fixed); Installed Platynator moves Blizzard UnitFrame to its hidden parent and unregisters its cast-bar events, then renders its own cast bar/text/auras. Its recommended CVars force minScale=maxScale=1. Omit the native presentation fields and inactive distance interpolation; this is rendering ownership, not a claim of a direct CVar write. |
| `nameplateShowEnemyMinus` | `"1"` | `"1"` | A | OWNER | OWNER | Platynator |
| `showVKeyCastbarSpellName` | `"1"` | `"1"` | C | PLATY | OWNER | Platynator (native renderer replaced / scale fixed); Installed Platynator moves Blizzard UnitFrame to its hidden parent and unregisters its cast-bar events, then renders its own cast bar/text/auras. Its recommended CVars force minScale=maxScale=1. Omit the native presentation fields and inactive distance interpolation; this is rendering ownership, not a claim of a direct CVar write. |
| `nameplateShowDebuffsOnFriendly` | `"1"` | `"1"` | C | PLATY | OWNER | Platynator (native renderer replaced / scale fixed); Installed Platynator moves Blizzard UnitFrame to its hidden parent and unregisters its cast-bar events, then renders its own cast bar/text/auras. Its recommended CVars force minScale=maxScale=1. Omit the native presentation fields and inactive distance interpolation; this is rendering ownership, not a claim of a direct CVar write. |
| `nameplateMinAlpha` | `"0.6"` | `"0.600000"` | C | OWNER | OWNER | Platynator |
| `nameplateNotSelectedAlpha` | `"-1"` | `"-1.000000"` | L | OWNER | OWNER | Platynator |
| `nameplateShowAll` | `"1"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplateMaxDistance` | `"60"` | `"60.000000"` | C | OWNER | OWNER | Platynator |
| `nameplatePlayRemovalAnimation` | `"1"` | `"1"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `nameplateMaxScaleDistance` | `"10"` | `"10.000000"` | C | PLATY | OWNER | Platynator (native renderer replaced / scale fixed); Installed Platynator moves Blizzard UnitFrame to its hidden parent and unregisters its cast-bar events, then renders its own cast bar/text/auras. Its recommended CVars force minScale=maxScale=1. Omit the native presentation fields and inactive distance interpolation; this is rendering ownership, not a claim of a direct CVar write. |
| `nameplateTargetBehindMaxDistance` | `"30"` | `"0.100000"` | C | OWNER | OWNER | Platynator |
| `nameplateShowEnemies` | `"1"` | `"1"` | A | OWNER | OWNER | Platynator |
| `nameplateSimplifiedScale` | `"0.6"` | `"0.300000"` | L | OWNER | OWNER | Platynator |
| `nameplateSelectedAlpha` | `"1"` | `"1.000000"` | C | KEEP | WOW-CHAR | Final user choice: share selected-target opacity 100%, threat warnings always, or all-type raid dispel indicators as applicable. |
| `nameplateShowSelf` | `"1"` | `"0"` | C | KEEP | WOW-CHAR | BetterPersonalResourceDisplay (prompt only); User approved cross-character sharing; cross-PC export remains a separate choice. |
| `nameplateMaxScale` | `"1"` | `"1.000000"` | C | OWNER | OWNER | Platynator |
| `nameplateMotionSpeed` | `"0.03"` | `"0.025000"` | L | OWNER | OWNER | Platynator |
| `nameplateShowEnemyMinions` | `"1"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplateShowEnemyPets` | `"1"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplateMinScaleDistance` | `"10"` | `"10.000000"` | C | PLATY | OWNER | Platynator (native renderer replaced / scale fixed); Installed Platynator moves Blizzard UnitFrame to its hidden parent and unregisters its cast-bar events, then renders its own cast bar/text/auras. Its recommended CVars force minScale=maxScale=1. Omit the native presentation fields and inactive distance interpolation; this is rendering ownership, not a claim of a direct CVar write. |
| `nameplateSelectedScale` | `"1.1"` | `"1.200000"` | C | OWNER | OWNER | Platynator |
| `nameplateMaxAlphaDistance` | `"40"` | `"40.000000"` | C | OWNER | OWNER | Platynator |
| `nameplateForceShowUnitName` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `nameplateMinAlphaDistance` | `"-100000"` | `"10.000000"` | C | OWNER | OWNER | Platynator |
| `nameplateGameObjectMaxDistance` | `"60"` | `"30.000000"` | C | KEEP | WOW-CHAR | 60 versus reference default 30; separate game-object plate preference, not proven covered by Platynator. User approved cross-character sharing; cross-PC export remains a separate choice. |
| `nameplateUseClassColorForFriendlyPlayerUnitNames` | `"0"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplateMinScale` | `"1"` | `"0.800000"` | C | OWNER | OWNER | Platynator |
| `nameplateShowCastBars` | `"1"` | `"1"` | C | PLATY | OWNER | Platynator (native renderer replaced / scale fixed); Installed Platynator moves Blizzard UnitFrame to its hidden parent and unregisters its cast-bar events, then renders its own cast bar/text/auras. Its recommended CVars force minScale=maxScale=1. Omit the native presentation fields and inactive distance interpolation; this is rendering ownership, not a claim of a direct CVar write. |
| `nameplateBottomInset` | `"0.1"` | `"0.100000"` | L | OWNER | OWNER | Platynator |
| `nameplateShowEnemyGuardians` | `"1"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplateMaxAlpha` | `"1"` | `"1.000000"` | C | OWNER | OWNER | Platynator |
| `nameplateShowEnemyTotems` | `"1"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplatePlayerMaxDistance` | `"60"` | `"60.000000"` | C | OWNER | OWNER | Platynator |
| `nameplateOccludedAlphaMult` | `"0.23"` | `"0.400000"` | C | OWNER | OWNER | Platynator |
| `nameplateTopInset` | `"0.08"` | `"0.080000"` | L | OWNER | OWNER | Platynator |
| `nameplateShowAllPersonalAuras` | `"0"` | `"0"` | L | CLIENT | LOCAL | Player-cast auras on nameplates, not the personal resource display. Player-cast auras on nameplates, not the personal resource display. Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |
| `nameplateShowFriendlyNPCs` | `"1"` | `"0"` | A | OWNER | OWNER | Platynator |
| `nameplateCheckDistanceForTarget` | `"0"` | `"0"` | L | CLIENT | LOCAL | Explicit PC-portability decision: keep per PC; do not import/export this value. Explicit No — keep per PC popup answer. |

## arenaFrames (10)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `spellDiminishPVPOnlyTriggerableByMe` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `pvpFramesDisplayOnlyHealerPowerBars` | `"0"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `pvpFramesHealthText` | `"none"` | `"none"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `showArenaEnemyCastbar` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `pvpOptionDisplayPets` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `spellDiminishPVPEnemiesEnabled` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `showArenaEnemyFrames` | `"0"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `pvpFramesDisplayPowerBars` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `showArenaEnemyPets` | `"1"` | `"1"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |
| `pvpFramesDisplayClassColor` | `"1"` | `"0"` | C | OMIT | OMIT | Later user instruction supersedes the earlier sharing approval: omit PvP-related settings, including arena frames, honor display, battleground calendar events and the battlefield map. Current game values remain unchanged. |

## minimap (3)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `minimapTrackingShowAll` | `"1"` | `"0"` | L | CLIENT | LOCAL | Explicit final PC choice: keep this preference per PC; no cross-PC transfer. |
| `minimapZoom` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |
| `minimapInsideZoom` | `"0"` | `"0"` | C | KEEP | WOW-CHAR | User approved cross-character sharing; cross-PC export remains a separate choice. |

## cooldownViewer (1)

| CVar | Whutevr snapshot | Reference default | Scope | Character policy | PC policy | Evidence / qualification |
| --- | --- | --- | --- | --- | --- | --- |
| `cooldownViewerEnabled` | `"1"` | `"0"` | C | OWNER | OWNER | CooldownManagerCentered |

## Reference provenance

[Generated CVar resource](https://github.com/Ketho/BlizzardInterfaceResources/blob/live/Resources/CVars.lua), blob `0149c56bceba39a92e59a8b628133834458c4737`, main live table only; PTR excluded. [Build README](https://github.com/Ketho/BlizzardInterfaceResources/blob/live/README.md): 12.1.5 build 70448 / Interface 120105. [CVar API definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/CVarDocumentation.lua) document live storage/lock/secure/readonly checks. All 507 names occur in both the installed source registry and reference; presence alone does not establish visible effect under another renderer.
