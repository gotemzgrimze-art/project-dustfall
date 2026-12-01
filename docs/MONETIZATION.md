# Robux storefront and Prismatic Cyclone X

Implementation is connected to the existing equipment, dust inventory, selling,
Coins profile and Liquid Glass HUD. **Marketplace purchases are UNCONFIGURED**:
all three Developer Product IDs and the Game Pass ID are zero. No product/pass
was created, uploaded, purchased or published from this environment.

## Storefront

One 48px glass shopping-bag button sits beside the left navigation. It reuses the
existing maximum 540×430 glass window. Click again, ×, Escape or gamepad B to
close it. The left sidebar has COINS, PREMIUM VACUUMS, CODES and MORE; both panes
scroll on short/mobile screens. COINS is selected on every open. Codes and More
are Coming Soon; there are no fake codes, redemption controls or extra HUD icons.
No startup prompts, timers or scarcity claims exist.

Regular Coins-priced MK1–MK5 equipment remains in its existing workstation/Tools
interface. Robux offers and Prismatic acquisition/equipping appear only inside
the single storefront. The ordinary equipped-tool HUD still shows its real name.

## Required Creator Hub setup

1. Stop Play, sync Rojo and publish the updated **same experience**. Keep the
   existing player-data store; do not rename or delete it.
2. In Creator Hub → Creations → your Dustfall experience → **Monetization →
   Developer Products**, choose **Create developer product** for each row:

   | Product | Reward | Default global Robux price |
   |---|---:|---:|
   | Small Coin Pack | 500 Coins | 49 |
   | Medium Coin Pack | 2,500 Coins | 149 |
   | Large Coin Pack | 6,500 Coins | 299 |

   Set the name/description, supply your square product icon and save. From each
   product's ⋯ menu choose **Copy Asset ID**. Use those Developer Product IDs,
   rather than an image ID, place ID or Game Pass ID.
3. In `src/vacuum/shared/MonetizationConfig.luau`, replace the three `ProductId=0`
   values with their corresponding IDs. IDs must be distinct. Do not reuse an ID
   for a different reward later; retain dispatch for already-sold products.
4. In **Monetization → Passes → Create pass**, create **PRISMATIC CYCLONE X**.
   Supply its icon/description. Open its Sales settings, enable sale and set its
   **default global price to 399 Robux**. Copy the pass ID from the pass's ⋯ menu.
5. Set `Prismatic.GamePassId=0` in `MonetizationConfig.luau` to that real pass ID.
   This must be the pass's ID, not its underlying product ID or thumbnail ID.
6. Sync/rebuild and publish again. Test using your own controlled test experience
   and accounts. Run Creator Hub's dynamic-price check if using managed pricing
   or price optimization. Labels query `GetProductInfoAsync` **on the client**;
   regional/personalized offers can differ from the setup prices above.
7. Free trials are optional. Only enable them after verifying the trial-start,
   expiry and reconnect checklist below on the current engine. Roblox's current
   guide schedules player trial availability from December 2, 2026. This code
   distinguishes `Owned` from `Active`; it never saves a trial as an unlock.

These setup steps follow the current [Developer Products](https://create.roblox.com/docs/production/monetization/developer-products),
[Passes](https://create.roblox.com/docs/production/monetization/passes) and
[regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing) guides.

The `ProposedRobux` fields are setup notes, never displayed purchase prices.
Missing/ambiguous IDs, unavailable product information or off-sale offers disable
the buttons. A fresh product query also occurs immediately before prompting.
Current pass owners can equip even if the pass is subsequently taken off sale.

## Durable coin-pack receipts

`Monetization.server.luau` starts payment handling independently of long-running
Moon generation. There is exactly one `MarketplaceService.ProcessReceipt`
assignment, in `ReceiptService.start()`. It dispatches only configured Coin packs.
No client event or `PromptProductPurchaseFinished` callback awards Coins.

The existing `CoinLedger` commits `Coins += pack.Coins` and
`receipts[PurchaseId]={productId,coins}` **in the same UpdateAsync player record**.
Ownership/session locks still apply. The durable purchase ID makes callback
replays, duplicate deliveries and lost committed responses idempotent. Receipt
IDs are retained; they are not pruned on logout. Existing base, equipment, sales
and unknown progression fields remain preserved.

The receipt is acknowledged with `PurchaseGranted` only after a successful
durable result. Missing players/profiles, unknown products, failed writes or
lost sessions return `NotProcessedYet`. The handler retries transient busy/save
conditions for up to 30 seconds. Roblox does not promise a time-based redelivery;
its documented opportunities include another purchase or rejoining. Never mark
an unverified grant fulfilled. See [ProcessReceipt](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService#ProcessReceipt).

Coins grants, normal selling, equipment purchases and base construction all use
the same account serialization and DataStore. There is no competing balance or
receipt store. Existing Studio saves use the existing `_Studio` suffix. The
client receives only a server-confirmed `+X COINS` notice, deduplicated by receipt
ID. A readiness handshake replays confirmations that arrived before the HUD.
The native prompt-finished event merely releases the prompt UI state.

## Premium entitlement and inventory behavior

`EquipmentDefinitions.ById.PRISMATIC` defines **1,200 capacity, 65 dust/second,
6-stud radius**, unlimited battery, its model and effects. It is excluded from
the ordinary Coins shop and cannot be bought with Coins.

`PassEntitlementService` calls the documented
`MarketplaceService:GetPassOwnershipAsync(player, passId)`. `Owned` means a
purchased pass; `Active` also covers a trial. A completed pass prompt triggers a
fresh server query, rather than trusting the completion boolean as ownership.
Join and storefront checks handle existing owners. Equip performs a fresh check.
Continuous use is protected by a five-second verification lease, renewed during
premium use; a known trial end time also stops access. There is no session-long
ownership cache. Service failure blocks premium use, and an older engine lacking
this API fails closed with an unavailable state rather than inventing ownership.

Premium access and selection are runtime-only. The last saved ordinary vacuum
remains the restore/fallback choice; pass owners can equip Prismatic again after
rejoining. No `owned.PRISMATIC=true` or trial benefit is saved. Old/corrupt saved
premium ownership is ignored by the equipment normalizer.

On confirmed revocation/unverifiable access, collection stops and the existing
equipment service swaps to the saved ordinary vacuum once inventory transactions
are free. If 1,100 dust is held and MK1 is the fallback, the HUD may temporarily
show **1,100 / 30 — STORAGE FULL**. All 1,100 units remain in the **same** inventory,
no more can be collected, and both selling methods still pay exactly 1:1. Nothing
is deleted, converted automatically or moved into a second hidden balance.

## Actual premium model and sound

`assets/prismatic_cyclone_x` contains:

- `Prismatic_Cyclone_X_HighDetail.glb`: 65,464 triangles, editable source pieces.
- `Prismatic_Cyclone_X_GameReady.glb`: 10,744 triangles across 14 component meshes.
- `Label.png`, `Preview.png`: original branding and actual-mesh CPU preview.
- `Motor_Start.wav`, `Motor_Loop.wav`, `Motor_Stop.wav`: original synthesized audio.
- `manifest.json`: mesh budgets and generated/unavailable formats.

The model is assembled independently from the earlier vacuum designs: six solid
curved armor petals, titanium chassis, open vents, exposed axial rotor, wide
hollow nozzle, large filter/chamber, side pods and three distinct RGB groups.
`tools/build_prismatic.py` reproduces all exports and the `PrismaticGeometry*`
runtime modules using Python/trimesh. Blender was unavailable, so **no `.blend`,
FBX or baked normal map was generated**. The optional existing Blender conversion
script now includes Prismatic if you run it in an installed Blender environment.

Real runtime meshes use the existing mesh pipeline, subject to Roblox's
[EditableMesh access/budget requirements](https://create.roblox.com/docs/reference/engine/classes/EditableMesh).
If denied, the Output warning identifies the functional primitive fallback as
**provisional**, not the finished premium model. For production imported visuals:

1. Import the **GameReady** GLB in Studio, keeping its component node names.
2. Select the imported model in edit mode. Set `EQUIPMENT_ID="PRISMATIC"` at the
   top of `studio/PrepareVacuumImport.luau` and run that script in the Command Bar.
3. Save the resulting `ServerStorage/DustfallAssets/VacuumPRISMATIC` template in
   the place. The same Tool/pose/fill pipeline then uses the imported MeshParts.

Three RGB material groups cycle on the client at at most 15 color updates per
second. Only those groups and a subtle chamber tint change; there are no extra
dynamic lights or bloom. Brightness gently responds to suction. Roblox's reduced
motion preference stops hue cycling. Turbine/fill animation remains cosmetic;
authoritative dust quantities and radius/rate validation remain shared.

Upload the three WAVs under the experience owner, grant the experience access,
and assign the real IDs to the Prismatic `Sound.StartId`, `LoopId`, `StopId` fields
in `EquipmentDefinitions.luau`. Those fields remain blank until uploaded, so
**motor audio is currently silent**. No audio/model IDs were fabricated.

## Reproduction and verification

```sh
.venv/bin/python tools/build_prismatic.py
.venv/bin/python tools/check_prismatic_assets.py
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-monetization.rbxlx
python3 tools/check_monetization.py --luau-dir /tmp/dustfall-tools/luau
```

The monetization harness executes production scripts against isolated engine,
Marketplace and DataStore doubles. Synthetic product IDs and sound URIs exist
only in that temporary harness. There are no production free-item buttons or
Studio bypass grants. Tests cover receipts and response loss, concurrent selling,
trial/owned/nonowner checks, periodic revocation, preserved overfull inventory,
premium mesh/RGB/fill/motor hooks, real dust removal, dynamic-price button states,
native prompt dispatch types, all four tabs, UI cleanup and receipt reload.

An integration test found first-tick credit could include time before suction.
`Vacuum.server.luau` now bounds each tool's rate budget by its activation time.
An expired verification lease suspends collection while a fresh query is pending;
it does not repeatedly destroy an otherwise entitled player's Tool.

### Native acceptance still required

No Roblox Studio or live Marketplace connection is available here. In-engine
appearance/input, native prompts, real Robux payment, regional offers, current
ownership API rollout, refunds/trials, uploads and live cloud behavior are **NOT
TESTED**. After entering real IDs:

1. Check one icon, toggle/×/Escape/B, four categories, portrait/landscape scrolling,
   safe areas, readable prices and no extra UI after respawn.
2. Query actual offers on two accounts/regions. Cancel each prompt: no Coins or
   ownership. Confirm the three pack payouts, persistence and a single notice.
3. Confirm an existing pass owner, a new purchase and a nonowner. Trial access
   must be temporary; test expiry/refund/reconnect and no permanent saved unlock.
4. Equip Prismatic; inspect actual mesh, RGB, nozzle pose, chamber empty/half/full,
   motor startup/loop/shutdown, and gray particles flowing into the mouth.
5. Walk/clean on top, sides and underside with a second client observing removal.
   Fill 1,200, stop at full, and sell through HUD and collector E at exactly 1:1.
6. End access with more than the fallback capacity held. Confirm no additional
   premium cleaning, one fallback Tool, all dust preserved and normal selling.
7. Test a reconnect during fulfillment and server shutdown while a receipt/save
   is pending. Verify durable receipt history and no repeated grant.

## Source/file map

New: `MonetizationConfig.luau`, `MarketplaceCatalog.luau`, `MonetizationShop.luau`,
`Monetization.server.luau`, `ReceiptService.luau`, `PassEntitlementService.luau`,
generated `PrismaticGeometry*.luau`, premium asset directory, `build_prismatic.py`,
`check_prismatic_assets.py`, `check_monetization.py`, and this guide.

Modified: `HUDLayout.luau`, `LiquidGlassHUD.luau`, `EquipmentShop.luau`,
`EquipmentDefinitions.luau`, `CoinLedger.luau`, `EconomyService.luau`,
`EquipmentService.luau`, `VacuumInventory.luau`, `Vacuum.server.luau`,
`Vacuum.client.luau`, `VacuumVisuals.luau`, `PrepareVacuumImport.luau`, optional Blender converter,
installer generator/generated installer, test boundary double, and existing
economy/equipment/gameplay/Moon/UI tests for the new dependencies and startup.
`README.md` links here. Moon, terrain, gravity, base and dust-renderer source
remain unchanged.

### Automated results

Passed: `rojo build`, Luau compilation (including the installer/import helper),
`check_monetization.py`, `check_prismatic_assets.py`, `check_economy.py`,
`check_equipment.py`, `check_gameplay.py`, `check_ui.py`, `check_base.py`,
`check_client_lifecycle.py`, `check_storage_feedback.py`, `check_vacuum.py` and
`check_moon.py` (including built-place startup inspection). Standalone analysis
has no extra diagnostics after missing Roblox globals/types are separated;
full Roblox-aware API/type analysis remains unavailable. These results do not
verify live Marketplace payments or any native acceptance item above.
