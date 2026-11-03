# Phase 2: starter cleaning loop

## Install and run

Stop Play first. Open `studio/InstallPhase2.luau`, copy the entire file, and
paste/run it in Roblox Studio's Command Bar in **Edit mode**. This installs
complete modular Phase 1 + Phase 2 code, so a fresh Baseplate also works. If
Phase 1 was installed with its Command Bar installer, running this updates the
same named script folders in place. Do not also install a second Rojo copy.

The installer removes stock Baseplate/SpawnLocation objects. It does not import
the cratered GLB or change the existing movement, jumping, camera or planet source.
Press **Play**; generation occurs at runtime. No manual parts, remotes or paid
plugins are required. Use `python3 tools/build_studio_installer.py` to rebuild
the Phase 2 installer after editing source files.

Alternatively sync `default.project.json` with Rojo, remove the two stock
template ground/spawn objects and Play. Rojo installs the same source directly
under the corresponding server/client containers.

## Play the loop

1. Spawn at the first Moon's cyan landing pad. Dust begins outside its clear edge.
2. Equip **Handheld Lunar Vacuum MK1** from the normal Backpack toolbar.
3. Walk toward the brown dust, facing the patches, and hold left mouse/touch tool
   activation. The nozzle must pass within 2.5 studs of a patch center.
4. Hold while walking to draw a clean path. Each block contains one unit and is
   destroyed on collection. The clean Moon surface stays intact.
5. Stop at 30/30. Approach the cyan terminal just beside the pad and use its
   prompt (E on keyboard). Selling 30 dust grants 60 Credits and empties storage.
6. Resume cleaning. Inventory and credits survive character resets in the same
   server, but are **not saved across leaving/rejoining** in this prototype.

Suction glow, a small dust puff, and a brief speck travelling toward the nozzle
provide feedback. No third-party audio ID is assumed: optionally set
`CleaningConfig.SuctionSoundId` to an audio asset your experience can use.

## Exact script placement

All new files below are complete source and included in the installer:

| Studio container | Instance type and name | Repository source |
| --- | --- | --- |
| ReplicatedStorage/Dustfall | ModuleScript CleaningConfig | src/shared/CleaningConfig.luau |
| ServerScriptService/DustfallPrototypeScripts | Script Cleaning | src/server/Cleaning.server.luau |
| Same server folder | ModuleScript DustGenerator | src/server/DustGenerator.luau |
| Same server folder | ModuleScript DustService | src/server/DustService.luau |
| Same server folder | ModuleScript VacuumService | src/server/VacuumService.luau |
| Same server folder | ModuleScript InventoryService | src/server/InventoryService.luau |
| Same server folder | ModuleScript SellService | src/server/SellService.luau |
| StarterPlayer/StarterPlayerScripts/DustfallPrototypeScripts | LocalScript VacuumController | src/client/VacuumController.client.luau |
| Same client folder | LocalScript CleaningHUD | src/client/CleaningHUD.client.luau |

`Cleaning` waits for the Phase 1 Moon, then initializes the services. It creates
`ReplicatedStorage/Dustfall/VacuumIntent` and `DustCollected` RemoteEvents.
The generator creates `Workspace/DustfallPrototype/Moon/DustPatches`.
The vacuum is created in each player's Backpack on every spawn.
The terminal is `Workspace/DustfallPrototype/Moon/TestDustDepot`.

The shared config centralizes patch thickness (0.22), width (2.65), sample count
(540 before reserved-area exclusions), rate (5/s), capacity (30), and sell value
(2 Credits). Dust is anchored, noncolliding, nontouchable, and nonqueryable, so
Phase 1 ground and camera raycasts ignore it. Placement raycasts include only
the existing Surface, not dust, landing markers or decorations. Fibonacci cap
sampling follows surface directions, with a reserved clear spawn/terminal area.
Patch bottom centers sit 0.025 studs above the raycast surface; the spherical
corner gap is small at this width. Highly uneven replacement meshes will need
smaller patches or extra corner sampling.

## Authority and permissions

Clients send only active/inactive intent and periodic hold refreshes. Server code
verifies the exact issued Tool is equipped by its recipient, alive character,
root/nozzle distance, range, forward direction, available record, storage space,
and permission. The server selects the target; no target ID, quantity or credit
amount is accepted from a client. A single server heartbeat handles collection
with one-patch maximum accrued rate credit. Idle, death and unequip stop accrual;
no catch-up burst occurs after lag. Stale hold intent expires after 0.8 seconds.

Resource credit and record deletion happen without yielding, preventing duplicate
awards when players contend. The server validates selling distance, alive state,
ownership and cooldown and sells only the interacting player's own inventory.

Phase 1 has a shared test Moon, **not an existing personal-planet service**.
With no OwnerUserId attribute it allows shared cleaning and selling. If a server
sets the Moon's numeric OwnerUserId attribute, only that user may clean unless
AllowVisitorCleaning is true. Visitors keep their collected dust; only the owner
may use an owned terminal. Personal planet allocation is deferred as before.

## Studio acceptance checklist

Repository checks: `python3 tools/check_cleaning.py --luau-dir /path/to/luau`
compiles all source plus the Phase 2 installer, executes the actual inventory
and dust modules with test doubles, and checks analytic spherical placement.
These passed during implementation with official Luau 0.745. The generator
produces 491 patches after exclusions; analytical corner gaps are about 0.041
studs on the current sphere. Test doubles do not verify engine interaction.

Open Output during testing. These tests require the Roblox engine and are not
claimed as passed by repository validation.

- [ ] Start solo: no Output errors; exactly one vacuum; HUD shows 0/30 and 0 Credits.
- [ ] Inspect DustPatches: roughly 480 patches on the +Y starter cap, thin brown
  blocks following curvature. No dust covers the cyan landing marker or terminal.
- [ ] Walk/jump across dust and around the planet: movement is unchanged. Check
  CanCollide, CanTouch and CanQuery are false on dust and the terminal.
- [ ] Equip and hold: nearby blocks disappear completely, effects appear, HUD
  increases, and clean surface remains. Walk while holding to clear a path.
- [ ] Release/unequip/switch window/reset: collection stops. Re-equip to resume.
- [ ] Face away, walk out of range, jump well above patches, or stand on the other
  planet: no out-of-range collection.
- [ ] Hold over available dust for 2 seconds: at most 10 units collected. Keep
  holding: stops at 30, without removing additional blocks while full.
- [ ] Sell 30 at the terminal: 0/30 and 60 Credits. Interact again: no extra credits.
- [ ] Keep holding with full inventory, sell, then continue: only normal rate resumes.
- [ ] Reset character: exactly one replacement vacuum; stored dust/Credits remain.
- [ ] Two-client server test: aim at one remaining patch together. Total player
  inventory gain is exactly one; both clients see the same missing patch.
- [ ] Spam VacuumIntent with true/false from a client while equipped: rate remains
  bounded. Fire while unequipped: no dust reward. Send non-booleans: ignored.
- [ ] Set Moon.OwnerUserId on the server to client A's UserId: B cannot clean.
  Set AllowVisitorCleaning=true: B can clean but cannot sell at A's terminal.
- [ ] Stop/restart Play: dust regenerates; test balances reset (intentional).

If the vacuum cannot reach dust, inspect its Nozzle/SuctionPoint in the equipped
character first. Avatar proportions and grip orientation may need tuning in
VacuumService; do not expand server range to hide a bad model alignment.

This phase uses a bounded scan of fewer than 600 records per active vacuum at
10Hz, not thousands of physics objects. It has no regeneration within a running
server, saving, equipment upgrades, robots or factories. Restart Play to refill
the shared cap after test depletion.
