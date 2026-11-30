# Player progression

Progression is connected to the existing Moon, dust ledger, equipment, missions,
base pads, Liquid Glass HUD and `DustfallPlayerData_v1` profile. There is no new
DataStore, currency, premium entitlement flag or client XP-grant remote.

## Play and configure

1. Stop Play, run `rojo serve default.project.json` and sync. Restart Play.
   Existing Rojo folder mappings include every new module automatically.
   `studio/InstallLargeMoon.luau` is also regenerated for the offline installer.
2. Use the existing published test place with Studio API access enabled. Never
   rename the current production store or Studio suffix to test this feature.
3. Missing progression starts at Level 1 and 0 XP. Equip the existing MK1, collect
   real dust and watch the small level/XP display beneath the Moon/zone label.
4. Click/tap that display to open the progression details in the existing menu.
   It shows strength, the next region and equipment purchase requirement, and
   upcoming mission/base eligibility. Escape/B or the existing close button exits.
5. Continue cleaning, selling and claiming contracts. Unlocks apply immediately;
   no respawn is required. Exploring locked regions remains unrestricted.

`vacuum/shared/LevelConfig.luau` contains the XP curve, maximum level, safety bound
and save interval. `ProgressionUnlocks.luau` is the single requirements table;
equipment, mission and building definitions receive their `MinLevel` from it.
The existing Moon region classifier is used unchanged for dust-cell eligibility.
Its geological `Level` field is an ordinal zone number, not the player's level.
The HUD now labels that ordinal **ZONE**, separately from the player's **LEVEL**.

## Gameplay rules

- Level L to L+1 requires `100 + 35*(L-1)` XP. Cumulative threshold for level L is
  `100*(L-1) + 35*(L-1)*(L-2)/2`. Level 50 begins at 46,060 total XP.
- Only server-confirmed dust removal **and** inventory credit awards collection
  XP, at exactly 1 XP per Dust. Capacity, nozzle/range/occlusion checks and the
  authoritative dust resource state remain shared across every vacuum.
- Cleaning pauses until the existing profile session is ready. Failed requests,
  full inventory, debug cleaning, construction clearing and visual effects grant
  no XP. Selling remains exactly 1 Dust = 1 Coin and grants no additional XP.
- Effective server collection rate is the equipped definition's base rate times
  `1 + min((level-1)*0.01, 0.40)`. Existing fractional token accumulation remains
  in use. Radius, capacity, movement, jumping and gravity are unchanged.
- Level advancement stops at 50; the HUD shows **MAX LEVEL**. Cumulative earned
  XP can continue afterward, bounded at 1,000,000,000,000 as an overflow guard.
  This guard is not a spendable XP balance or an additional level.
- Robux Coin packs, pass ownership and equipping equipment grant no XP.

| Region | Cleaning level |
|---|---:|
| Starter Grounds | 1 |
| Dust Plains | 5 |
| Crater Fields | 12 |
| Meteor Highlands | 22 |
| Dark Side | 35 |

The server classifies each candidate dust cell using its actual spherical
surface direction. When a nozzle overlaps a boundary, eligible cells can be
removed while locked cells remain in the authoritative state and visual layer.
A throttled notice explains the required level. Premium equipment uses this same
predicate and cannot bypass it.

| Regular vacuum | Purchase level | Coins |
|---|---:|---:|
| MK1 | 1 | Free |
| MK2 | 3 | 75 |
| MK3 | 10 | 300 |
| MK4 | 20 | 1,000 |
| MK5 | 32 | 4,000 |

Unlocking purchase eligibility does not grant equipment. Both request validation
and the durable purchase transform check level; failed purchases deduct nothing.
Already owned legitimate regular vacuums are grandfathered: they remain equippable
and restore normally even below their new purchase requirement. Premium access
continues to use the existing live pass/trial entitlement system, without a level
requirement. Both types still obey capacity and region rules.

| Existing contract | Accept level | Claim Coins | Claim XP |
|---|---:|---:|---:|
| First Sweep | 1 | 25 | 50 |
| Dust Delivery | 1 | 35 | 75 |
| Lunar Shift | 5 | 100 | 125 |
| Bulk Shipment | 5 | 150 | 200 |

The sequential chain and explicit acceptance remain required. Coin reward, XP
reward and claimed flag commit together. Retried claims cannot award XP again.
Contracts already claimed in older saves receive no retroactive reward. Existing
accepted contracts can still be completed and claimed after migration.

Only the four existing contracts are playable. Specialist (12), Industrial (22)
and Elite (35) tiers are configuration milestones for future content. No new
zone-specific contracts are presented as implemented.

The existing four free starter construction stages stay available at Level 1.
The [Robot Garage](CLEANING_ROBOTS.md) is now live at Level 30 for 3,000 Coins.
Future Storage/Solar/Workshop/Factory definitions have levels 15/18/25/35.
Those four buildings still have **no live models, purchases or pads**.
The reusable pad projection supports grey level/prerequisite locks, red
insufficient-Coins states and green eligible/affordable states. Its label and
color refresh on level changes. Server validation independently checks level.
Purchased older buildings remain owned; the re-entry requirement is preserved.

## Saving and migration

The current profile gains only:

```text
progression = { version = 1, totalXP = integer, collectionXP = integer }
```

`totalXP` is cumulative earned XP; player level and strength are always derived.
`collectionXP` is an absolute lifetime collection counter used to merge batched
saves safely. The merge adds only its positive unsaved difference to `totalXP`,
leaving atomic mission XP intact. Replayed callbacks and lost write responses
cannot add the same collection snapshot twice. Collection that continues while a
write yields remains dirty for the next batch.

XP shares the existing session lock and profile writes, is batched every three
seconds, is merged into other transactions, and flushes on normal logout and
shutdown. A crash or persistent save outage can lose progress since the last
successful save; batching is not a crash-proof persistence guarantee.

Old profiles without reliable lifetime collection data start with zero XP while
retaining Coins, equipment, base, missions, receipts and unknown fields. Coins
are never converted into historical XP. Invalid progression or failed reads block
loading rather than replacing a profile with defaults.

## Verification actually executed

All checks below passed using the installed `/tmp/dustfall-tools` tools:

- `rojo build default.project.json -o /tmp/dustfall-progression.rbxlx`.
- Luau compilation of active source modules and the regenerated Studio installer.
- `check_progression.py`: all thresholds and strength bounds, invalid/overflow
  data, legacy migration/ownership, durable purchase/build/mission gates, actual
  vacuum removal/inventory/XP, full/invalid/debug exclusions, real locked-region
  attempts, per-cell mixed boundaries, save/reconnect/respawn, concurrent save
  merges, once-only mission XP after lost committed responses, and the actual
  progression UI callbacks/bar/details/level-up/MAX LEVEL states.
- `check_gameplay.py`: shared-cell collection/XP accounting for two players,
  renderer replication state, both selling paths, construction, respawn, native
  controller setup and radial force wiring, using explicit engine doubles.
- `check_equipment.py`, `check_missions.py`, `check_economy.py`,
  `check_monetization.py`, `check_base.py`, `check_vacuum.py`, `check_ui.py`,
  `check_client_lifecycle.py`, `check_storage_feedback.py`, `check_moon.py`,
  `check_dust.py` and `check_dust_visuals.py`.
- `analyze_moon.py --include-dust --include-vacuum --include-base`: no additional
  standalone lint/type diagnostics. The analyzer lacks Roblox engine definitions;
  full Roblox-aware type/API validation is **NOT TESTED**.

Python checks take `--luau-dir /tmp/dustfall-tools/luau`. These execute production
Luau against explicit engine/cloud doubles; fixture XP exists only inside tests.
They do not constitute a native gameplay or live Marketplace playtest.

Roblox Studio is unavailable in this environment. **NOT TESTED:** native movement
and cleaning feel, real GUI text layout/touch readability, live saves/rejoins,
physical base-pad contact, actual entitlement changes/purchases, client latency
and multiplayer performance. Use a separate test place/profile to verify:

1. Spawn Level 1, collect 30 Dust, sell it: 30 XP, +30 Coins, empty inventory.
2. Cross 100 XP and check Level 2, remaining XP and the strength increment.
3. Attempt Dust Plains cleaning below Level 5: dust remains; no inventory/XP.
4. Reach Level 5 while standing there: cleaning becomes available immediately.
5. Check level-locked equipment cards, then level-eligible purchases with and
   without enough Coins. Test grandfathered old ownership and pass access.
6. Claim each contract once, check XP/Coins and sequential/level prerequisites.
7. Construct all four free stages at Level 1. Confirm existing owned bases restore.
8. Rejoin mid-progress and respawn; compare XP, equipment, missions and Coins.
9. Inspect UI at desktop/mobile sizes and walk/clean the top, sides and underside.

## Every changed file

New source:

- `src/vacuum/shared/LevelConfig.luau`
- `src/vacuum/shared/ProgressionUnlocks.luau`
- `src/vacuum/server/ProgressionService.luau`
- `src/moon/client/ProgressionUIController.luau`

Modified source:

- `src/vacuum/server/CoinLedger.luau`
- `src/vacuum/server/EconomyService.luau`
- `src/vacuum/server/EquipmentService.luau`
- `src/vacuum/server/MissionService.luau`
- `src/vacuum/server/Vacuum.server.luau`
- `src/vacuum/shared/EquipmentDefinitions.luau`
- `src/vacuum/shared/EquipmentShopModel.luau`
- `src/vacuum/shared/MissionDefinitions.luau`
- `src/base/shared/BaseConfig.luau`
- `src/base/shared/BaseRules.luau`
- `src/base/server/BaseConstructionService.luau`
- `src/base/client/Base.client.luau`
- `src/moon/client/EquipmentShop.luau`
- `src/moon/client/MissionUIController.luau`
- `src/moon/client/LiquidGlassHUD.luau`
- `src/moon/client/HUDLayout.luau`

Tests, installer and documentation:

- `tools/check_progression.py` (new)
- `tools/check_base.py`
- `tools/check_client_lifecycle.py`
- `tools/check_economy.py`
- `tools/check_equipment.py`
- `tools/check_gameplay.py`
- `tools/check_missions.py`
- `tools/check_monetization.py`
- `tools/check_vacuum.py`
- `tools/build_moon_installer.py`
- `studio/InstallLargeMoon.luau`
- `README.md`
- `docs/LUNAR_MISSIONS.md`
- `docs/PLAYER_PROGRESSION.md` (this guide)
