# Lunar missions and contracts

> Persistence update: [current saving behavior](PERSISTENCE.md) supersedes any older session-only dust or three-second autosave descriptions below. Handheld dust and personal cleaned-cell masks now persist; routine saves are staggered around 60 seconds.


Four sequential contracts are integrated into the existing server dust ledger,
inventory, selling pipeline and `DustfallPlayerData_v1` profile. There is no new
currency, DataStore, daily reset, random quest or permanent HUD overlay.

| Contract | Accepted objective | Bonus Coins |
|---|---|---:|
| First Sweep | Collect 20 Dust | 25 |
| Dust Delivery | Sell 30 Dust | 35 |
| Lunar Shift | Collect 100 Dust | 100 |
| Bulk Shipment | Sell 200 Dust | 150 |

[Player progression](PLAYER_PROGRESSION.md) now adds once-only claim XP rewards
of 50/75/125/200. First Sweep and Dust Delivery require Level 1; Lunar Shift and
Bulk Shipment require Level 5 to accept. Existing accepted contracts remain
claimable. Both sequential prerequisites and level eligibility apply.

## Install and play

1. Stop Play, run `rojo serve default.project.json`, and sync the current project.
   Existing mappings include all new modules. Alternatively regenerate/run
   `studio/InstallLargeMoon.luau` in the edit-mode Command Bar.
2. Start Play in your existing published test place with Studio DataStore access
   enabled. Keep the existing store name and `_Studio` suffix. A failed profile
   load disables mission actions rather than overwriting data with defaults.
3. Find **LUNAR CONTRACTS** to the left of your base construction plot. The console
   exists before the floor is purchased and remains outside the walls/entrance.
4. Approach and press **E — VIEW MISSIONS** (native touch prompt / gamepad X).
   Select **ACCEPT CONTRACT**, physically clean or sell dust, return and select
   **CLAIM REWARD**. Claiming unlocks the next contract; it does not auto-accept it.
5. The compact existing Liquid Glass menu shows descriptions, objective amounts,
   progress bars, bonus Coins, active/claimable/claimed states and locked jobs.
   Close with ×, Escape or B. Small progress/completion notices use the existing
   HUD status area; reward confirmation uses the existing gold Coins notice.

Both HUD selling and collection-station E selling count. Dust collected before
accepting a collect mission does not count. Previously held dust sold *after*
accepting a delivery mission does count. Sales initiated before acceptance do
not retroactively count, even when a delayed write finishes afterward. Excess
progress is clamped; it never carries into the next unaccepted contract.

## Authority, saving and retry behavior

- `Vacuum.server.luau` calls the server mission hook only after real dust cells
  have been removed and credited to inventory. Debug cleaning, construction
  footprint clearing, particles and rejected vacuum requests never call it.
- Collect progress is an absolute, bounded server snapshot. It is merged with
  `max(saved, snapshot)` for the same active collect mission; retries cannot add
  it twice. Saves are batched every three seconds and merged into other profile
  writes. Collection continuing during an in-flight write remains dirty for the
  next save, rather than being overwritten by the older result.
- Delivery progress and normal sale Coins commit atomically in `Ledger.sell`.
  The existing sale sequence prevents a retried sale from counting twice. The
  sale transaction captures which mission was accepted when the sale began.
- Acceptance is durably confirmed before progress starts. Reward Coins and the
  claimed flag commit in one UpdateAsync profile record. Per-player request
  locks, server proximity/ownership/prerequisite checks and durable mission IDs
  prevent rapid clicks, response-loss retries and reconnects from granting again.
- Saved `missions={version=1, claimed={...}, active=..., progress=...}` records
  preserve all existing Coins, equipment, receipts, base and unknown progression
  fields. Claimed flags also identify completed missions and paid rewards.
- Clean logout/shutdown flushes the latest snapshot through the existing profile
  release. An abrupt server crash or persistent save outage can lose progress
  since the last successful batch; the three-second interval is not a guarantee
  against crashes. Failed/uncertain reward writes are retried without a new ID;
  a lost session requires rejoining and never grants a speculative reward.

Keep mission IDs/order stable and append future definitions. Malformed or
out-of-order saved mission state is rejected instead of resetting progression.

## Terminal and feedback assets

The existing native base factory builds the original white/navy console, rounded
side columns, cyan display, safety markings, ventilation details and antenna.
Placement uses `BasePlacementUtils.ground` at local plot offset `(-22,0,-2)`;
the planet center and actual terrain raycast determine position and radial up.
Only the small terminal footprint is cleared, without resource rewards.

Optional actual meshes are generated in `assets/mission_terminal`:
`Dustfall_MissionTerminal_Source.glb` (9,696 triangles) and
`Dustfall_MissionTerminal_GameReady.glb` (2,704 triangles). Rebuild with
`.venv/bin/python tools/build_mission_terminal.py`.

To use the imported rounded mesh, import the GameReady GLB, select its root Model,
and run the following in the **edit-mode** Command Bar. Preserve export scale and
coordinates. Native geometry works immediately without this optional import.

```luau
assert(not game:GetService("RunService"):IsRunning(), "Stop Play first")
local selected=game:GetService("Selection"):Get()[1]
assert(selected and selected:IsA("Model"), "Select the imported mission terminal")
local storage=game:GetService("ServerStorage")
local assets=storage:FindFirstChild("DustfallBaseAssets")
if not assets then assets=Instance.new("Folder");assets.Name="DustfallBaseAssets";assets.Parent=storage end
assert(not assets:FindFirstChild("MissionTerminal"), "Rename an existing template before replacing")
local model=selected:Clone()
model.Name="MissionTerminal"
model.WorldPivot=CFrame.identity
model.Parent=assets
```

Completion flashes a thin cyan card border and displays a compact notification.
No verified uploaded completion sound is available, so
`MissionDefinitions.CompletionSoundId` is blank. The sound hook is implemented;
configure only a real owned/licensed ID if desired. No audio ID is invented.

## Checks and native acceptance

Run `python3 tools/check_missions.py --luau-dir /tmp/dustfall-tools/luau`.
It executes the production terminal callback, all four contracts, real server
vacuum removal, both selling backend paths, profile transforms and UI callbacks
against explicit engine/DataStore doubles. It verifies acceptance, clamping,
invalid/debug exclusion, failed sales, duplicate claims, lost committed responses,
310 total bonus Coins, progress during in-flight saves, reconnect mid-contract,
stale sessions, progress bars, confirmed notices and E-open/Escape-close wiring.

Roblox Studio is unavailable here. **NOT TESTED:** native E/touch interaction,
terminal appearance/collision/reachability, real text layout, completion audio,
live cloud saving and multiplayer physics/performance. In Studio:

1. Start fresh and existing profiles. Check the terminal before building a floor,
   owner-only access and each of the four cards on desktop and mobile.
2. Clean before accepting: no progress. Accept, vacuum 20, stop at 20, then claim
   once for +25. Spam Claim and reconnect: no extra reward.
3. Accept delivery, sell through HUD and collector E; confirm exact units, 1:1
   sale proceeds and a separate once-only contract bonus.
4. Rejoin with a partially completed Lunar Shift. Finish it, then Bulk Shipment.
   Confirm total mission bonuses are 310 and all four cards become claimed.
5. Check ordinary equipment, the Robux shop, base pads, gravity and movement on
   the top/sides/bottom. No Moon, gravity, camera or dust-renderer source changed.

## Source changes

New: `MissionDefinitions.luau`, `MissionState.luau`, `MissionTerminalRecipe.luau`,
`MissionService.luau`, `MissionTerminal.luau` under the existing vacuum folders;
`moon/client/MissionUIController.luau`; terminal GLBs; generator and mission test.

Modified: `CoinLedger.luau`, `EconomyService.luau`, `Vacuum.server.luau`,
`BaseConstructionService.luau`, `LiquidGlassHUD.luau`, test module dependency
lists, installer generator/generated installer, README and this guide. Existing
inventory, selling, equipment, paid purchase and base balances remain shared.
