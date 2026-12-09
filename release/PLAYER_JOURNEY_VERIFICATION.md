# Project Dustfall player journey verification

Development branch `feature/owner-admin-panel`. Audited baseline `4111b1f4ec76a49dcc37c53eab6eb1d41de0bd51`. Verified gameplay commit `2be49f5c3b79f4b663cbb92df400939ca9ef85c7`. The report commit contains the same gameplay and test files. A clean clone can resolve its exact SHA with `git log -1 --format=%H -- release/PLAYER_JOURNEY_VERIFICATION.md`.

## First session

| Step | What a player sees and does | Production handoff and evidence |
|---|---|---|
| Join | The loading screen waits for the generated Moon, the profile, cleaned-surface restoration and the avatar controller. A new profile starts with 0 Coins, 0 Dust and 0 XP at Level 1. | `Moon.server.luau` provisions the avatar. `EconomyService.open` leases the profile and publishes inventory/XP. `CleaningStatisticsService` restores coverage. `ReleaseUI.attach` gates the onboarding guide. The journey harness starts the real server entries against generated terrain and storage doubles, including a three-attempt load failure and recovery. |
| Equip and clean | MK1 is owned for free. Use **Equip Vacuum** in the guide or select it in the backpack. The first guide objective is 10 permanent Dust. | The tool is intentionally selected by the player. `Vacuum.server.luau` preserves a valid held starter through profile recovery, and confirms removal before inventory, XP and Clean Score advance. The UI labels the appropriate cleaning input. |
| Sell | Use **Sell Dust** in the guide or beside storage. A built collector offers the same sale through its interaction prompt. | Both HUD actions use `SellButtonController`, then `SellService` and the leased profile. Each carried Dust pays one Coin. Replay of the same atomic sale cannot pay twice. Selling grants no XP. |
| Build | Choose **Mark Floor Pad**, follow the HUD direction and walk onto the free pad. Continue floor → walls → roof → collector when ready. | The guide prefers the actual owned pad landmark and falls back to the server map summary. The server pad checks contact, ownership, readiness, level, prerequisites and funds. The guide advances when floor assembly completes. |
| Take a contract | Scroll down **Moon Map → Globe** to **Lunar Contracts**. Accept First Sweep at the outdoor terminal before cleaning for contract credit. Return there to claim. Once claimed, accept Dust Delivery before selling the next load. | Both terminals exist before floor construction. First Sweep credits 20 manual permanent Dust and pays 25 Coins and 50 XP. Dust Delivery credits 30 sold Dust and pays 35 Coins and 75 XP. Claims and progress survive a rejoin. |
| Upgrade | Visit the outdoor Vacuum Shop once MK2 is eligible. Buy it, then Equip it. An owned vacuum can be equipped from the equipment UI without returning to the shop. | Real shop requests authorize proximity for purchase. The test earned over the 235 XP requirement with four MK1 loads and the first two claims, bought MK2 once, and completed a delayed equipment switch after avatar reset. |
| Explore | Use **Mark Base** from the Moon map or **H** to return. The level panel and map show upcoming region eligibility. | The map uses the same spherical waypoints. The server checks region eligibility on actual permanent cleaning and at event placement/collection boundaries. |

For a 10–15 minute Studio session, try join/equip/clean/sell and build the free floor in the first few minutes. Then visit the mission terminal, claim First Sweep, sell for Dust Delivery, and follow the equipment terminal waypoint. This is a playtest route. Actual pacing depends on travel, vacuum aim and Roblox startup time.

## Progression and economy

| Vacuum | Level | Coin price | Stock capacity | Base Dust/s | Radius |
|---|---:|---:|---:|---:|---:|
| MK1 | 1 | Free | 30 | 5 | 2.5 |
| MK2 | 3 | 75 | 75 | 8 | 3.0 |
| MK3 | 10 | 300 | 150 | 12 | 3.5 |
| MK4 | 20 | 1,000 | 300 | 20 | 4.0 |
| MK5 | 32 | 4,000 | 650 | 35 | 5.0 |
| Prismatic | 1 | Verified entitlement | 1,200 | 65 | 6.0 |

Source of truth is `EquipmentDefinitions`, `LevelConfig` and `ProgressionUnlocks`. Level strength affects collection rate. The silo raises handheld capacity by 30%, rounded up. Every free region gate can be reached with the starter: Starter Grounds 1, Dust Plains 5, Crater Fields 12, Meteor Highlands 22 and Dark Side 35. Cleaning XP requires actual new dust removal. The later Lunar Shift and Bulk Shipment contracts both require Level 5 and the preceding claims. Each accepts partial trips toward its objective, so a larger vacuum is optional for completing the contract chain.

- Starter construction costs no Coins. Solar costs 500 Coins at Level 5 after the collector chain, Silo costs 1,500 at Level 10 after Solar, Research Laboratory costs 3,000 at Level 15 after Solar and Silo, and Processing Facility costs 6,000 at Level 20 after the Laboratory. The Garage costs 3,000 at Level 30 after the collector. Its pad runs independently of expansion construction. R1 costs 2,000 after the Garage.
- The sale ledger commits Coins, sold inventory, delivery-mission progress and processing progress together. Equipment purchases use durable ownership as the retry key. Mission claims store the reward and claim flag in the same write. Construction uses a durable stage flag. An interrupted successful write can be replayed without charging or awarding again.
- Event selection uses level gates and readiness. Event dust fills the same handheld inventory and can earn collection XP, but skips permanent coverage, Clean Score, tutorial cleaning and permanent collection missions. Robot collection uses permanent coverage and separate cargo; unloading pays 1 Coin per delivered Dust without awarding handheld XP or mission credit.
- Slow profile loads continue retrying. The loading UI preserves the readiness gate and advises rejoining after prolonged waiting. Save responses can be delayed or become uncertain; the same transaction is retried. An explicitly lost session requires rejoin. A saved construction whose model assembly throws also instructs the player to rejoin to rebuild the plot. There is no safe offline progress while the profile is unavailable.
- Legacy profiles retain existing Coins, progression, ownership, construction and cleaned masks. Established profiles with no tutorial record skip onboarding. The valid inventory range now accepts an overfull carried balance after a tool/entitlement change, while subsequent collection still uses the equipped capacity.

## Confirmed defects and fixes

| Defect | Production fix |
|---|---|
| A legitimately filled Prismatic with a silo holds 1,560 Dust. The 1,200 unit save guard rejected its inventory snapshot before a save or sale could proceed. | `src/vacuum/server/CoinLedger.luau` derives the allowed durable maximum from the largest configured silo-adjusted capacity, preserving the legacy allowance. This changes validation of carried Dust. Prices, capacity calculations and entitlement checks use their existing rules. |
| Silo completion tried to revoke/set the current capacity through an operation that rejects while a sale or equip is locked. A single failed call could leave the built silo with a stale capacity. | `VacuumInventory.increaseCapacity` applies a capacity increase without changing carried Dust, its revision, or any transaction lock. `EquipmentService.refreshCapacity` uses it for the silo. |
| A restored MK1 replaced the same valid provisional tool and could take it out of the player's hands. | `Vacuum.server.luau` reuses that single valid tool during restore and carries forward the held state when a replacement must be made. Equipment swaps and avatar resets still use the ordinary spawn path. |
| A definitive equipment-session failure left the equipment job and inventory lock in the pending state. | `EquipmentService.request` ends the matching job, clears the equip lock and returns the existing rejoin result. The profile remains protected by the session gate. |
| A locked inventory temporarily has zero collection room even when the tank has free space. Suction reported **Storage Full** during an active transaction. | `VacuumInventory.isFull` checks the actual quantity and capacity. The vacuum still pauses when collection room is locked. |
| The guide's generic sale action gave directions instead of using the available sale. Marking the floor pad depended on a cached map snapshot, which could be absent before the radar or map opened. | `ReleaseUI` routes the sale through the existing shared HUD handler, points to the owned local floor pad when available, and explains how to find the first contract. |
| Level milestones advertised construction for unimplemented Workshop and Factory entries. | `ProgressionUnlocks.milestones` only announces current construction levels, names the buildings and avoids suggesting that meeting a level satisfies the other purchase requirements. |

## Verification

The new `tools/check_player_journey.py` runs `tests/player_journey.spec.luau` with real server entry points, model and profile code, remote callbacks, pad transitions, robot state machine and restoration. It exercises an empty profile, first full tank, two missions, tutorial/free chain, Level 3 MK2, reset in flight, all region gates, Solar/Silo and a concurrent sale, Garage/R1, robot cleaning, disconnect and restored coverage, definitively lost equip session and the maximum legitimate stored load. It earns the early progress by vacuuming. Late fixtures advance XP and supply Dust through server APIs to avoid replaying thousands of brush strokes. Existing suites cover the full robot delivery cycle, all vacuum tiers, older saves, event rewards and idempotency, and the live guide callbacks with UI doubles.

Run from repository root with Rojo 7.7.1, Python with the asset requirements, and `LUAU_DIR` pointing to `luau` and `luau-compile`.

```bash
rojo build default.project.json -o /tmp/DustfallPlayerJourney.rbxlx
find src studio tests -type f -name '*.luau' -print0 | xargs -0 "$LUAU_DIR/luau-compile" --null
for suite in tools/check_*.py; do
  case "$suite" in
    tools/check_moon.py) python3 "$suite" --luau-dir "$LUAU_DIR" --place /tmp/DustfallPlayerJourney.rbxlx ;;
    tools/check_release.py) python3 "$suite" --luau-dir "$LUAU_DIR" ;;
    *) if rg -q -- '--luau-dir' "$suite"; then python3 "$suite" --luau-dir "$LUAU_DIR"; else python3 "$suite"; fi ;;
  esac || exit 1
done
git diff --check
```

Rojo build, full Luau compilation, `git diff --check` and all 37 `tools/check_*.py` suites passed. The first full runner omitted the argument inherited by the new suite. A minimal event fixture also lacked the production equipment definitions now read by the ledger. The final run supplies the correct argument and loads the real definitions in that fixture.

## Studio checks

1. Fetch the development branch and run `git switch --detach 2be49f5c3b79f4b663cbb92df400939ca9ef85c7` in a clean checkout. Sync using `rojo serve default.project.json --port 34872`. In an isolated Studio test place, connect the plugin to `localhost:34872` and start Play with a fresh Studio test profile. The existing [F7 instructions](SOL_GAMEPLAY_AND_UI_AUDIT.md#g-studio-handoff) also apply to this revision.
2. Verify the MK1 guide, the first 10 Dust, both sale buttons, and the floor pad waypoint without opening the map first. Try keyboard, touch and controller prompts. Visit the outdoor mission and vacuum terminals before building the floor.
3. Equip an upgrade, check the silo display and sell while the silo assembles. Reset during a shop transaction. Rejoin and check carried Dust, tutorial, mission claims, purchased structures, robot and cleaning trail.
4. Verify robot navigation and unloading, event objective prompts, loaded model clearance, and real Studio DataStore behavior. Capture F7 Dust, the server/client Output, the reproducible action and the exact Git SHA on failure.

Native Studio spawning, input, rendering, pad contact, device usability, live cloud saves and Marketplace entitlement verification remain untested in this pass.
