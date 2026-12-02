# Lunar events implementation and Studio handoff

The Rojo game now has one server scheduler under `src/events/server/LunarEventService.luau`. It waits for the player's economy profile, restored cleaning mask, and generated Moon; evaluates an eligible event after 600 seconds; warns for 60 seconds; expires an unfinished event after its configured duration; and waits at least 600 seconds before selecting another. Rarity weights are 55/30/12/3 and are renormalized over eligible categories. Active events are session scoped. The current solo admission guard remains in force.

`release/ProjectDustfallEvents.rbxlx` is a Rojo-built handoff place for Studio playtesting. It contains the Luau event system and fallback event geometry. The GLB props still need manual import into that place as described below.

The vacuum server checks temporary `EventDust` before permanent dust, using its existing nozzle, capacity and collection rate. One tick credits one resource layer. Successful event removal fills the same inventory and awards normal collection XP. It never calls the permanent dust confirmation path, so Clean Score, permanent masks, region percentages and restoration milestones are unchanged. Robots remain on the permanent dust service.

Rewards use `EconomyService.eventReward` and `CoinLedger.eventReward`. Coins, XP, unlocks and a per-instance grant key commit in the same player profile update. A confirmed objective queues its grant immediately in the live account, so a normal PlayerRemoving or BindToClose save includes it even if the asynchronous reward worker has not started. Failed final saves retain the frozen account and queue for retry. Completed objects wait for a confirmed grant; an unavailable DataStore keeps the event in `REWARD_PENDING` and retries while the player remains connected. Active event deposits do not persist across sessions. An abrupt process crash before any profile update can still lose a just-completed session event; this is not a cross-key durable event journal.

## Event content

| Event | Region | Rarity | Server objective | Coins / XP |
|---|---|---|---|---|
| Dust Surge | Starter Grounds | Common | Clean 100 temporary Dust | 100 / 50 |
| Supply Pod Landing | Starter Grounds | Uncommon | Clean 150, E to activate; fixed server roll for 250 bonus Coins at 10% | 200 / 100 |
| Golden Micrometeor | Starter Grounds | Rare | Clean 200, E to recover | 500 / 200 |
| Static Dust Drift | Dust Plains | Common | Clean 250 in 3 deposits | 250 / 125 |
| Buried Research Probe | Dust Plains | Uncommon | Clean 300 in 3 deposits, E at probe | 450 / 200 |
| Silver Regolith Vein | Dust Plains | Rare | Clean 400 in 2 deposits, E to recover | 900 / 350 |
| Crater Dustfall | Crater Fields | Common | Clean 400 around an existing crater | 450 / 225 |
| Lost Survey Rover | Crater Fields | Uncommon | Clean 450 in 3 deposits, E to restore | 800 / 350 |
| Meteor Fragment Shower | Crater Fields | Rare | Clean and E-recover 5 sites; tier at 3, delta at 5 | 1,500–2,000 / 600–750 |
| Mineral Tremor | Meteor Highlands | Common | Clean 500 in 4 deposits | 650 / 350 |
| Fallen Mining Satellite | Meteor Highlands | Uncommon | Clean 600 in 4 deposits, E to activate | 1,200 / 500 |
| Ancient Impact Core | Meteor Highlands | Rare | Clean 900 in 5 deposits, E to recover | 2,500 / 1,000 |
| Electrostatic Bloom | Dark Side | Common | Clean 700 in 5 deposits | 1,000 / 500 |
| Ghost Signal | Dark Side | Uncommon | Clean and E-activate 3 sites in order | 2,000 / 900 |
| Lunar Anomaly | Dark Side | Rare | Clean and E-scan 3 sites, then central beacon | 5,000 / 2,000 |
| Great Meteor Storm | Moon-wide, Level 12 | Legendary | Clean/recover 3 regional sites, then central core; tier at 3 | 4,500–7,500 / 1,800–3,000 |
| Lunar Eclipse Anomaly | Moon-wide, Level 35 | Legendary | Clean/scan 5 regional sites, then central beacon; tier at 5 | 7,000–10,000 / 2,800–4,000 |

The generic objective engine is connected for all 17 rows, including tier deltas and saved first-time unlock records. Research Probe records `ResearchProbeData` for a future Research Lab; it does not grant a technology that does not exist. Physical sites remain hidden during the warning and appear when the event activates. The client shows short, noncolliding arrival streaks for meteors, pod/satellite drops, and surface pulses for signal/anomaly events. These are brief presentation cues, not full object animations. Detailed narrative animations such as a pod shell opening, a restored rover driving, localized tremors, sky-wide meteors and eclipse lighting are not implemented. No event audio IDs are configured. These presentation elements must be completed before calling the event update fully polished.

## 3D assets and manual Studio import

`assets/events/manifest.json` lists 11 original props. Each has an editable source GLB and a lower-cost GameReady GLB in `assets/events/`. `assets/events/EventPropsPreview.png` is rendered from those exact GameReady exports. Regenerate them with `.venv/bin/python tools/build_event_props.py`; validate with `.venv/bin/python tools/check_event_assets.py`. No event prop has been uploaded to Roblox Studio from this environment.

Import the `_GameReady.glb` files through Studio's 3D Importer. In Edit mode, select one imported root Model, edit `modelName` in `studio/PrepareEventImport.luau` to its exact manifest key, and run that helper in the Command Bar. Repeat for the 11 names. It stores templates under `ServerStorage/DustfallEventAssets`. Save and publish the place so the server can clone them. The runtime uses imported templates only when found; `SiteN` exposes `ImportedVisual` and `VisualTemplate` attributes to verify selection. Missing imports keep the functional, anchored, noncolliding geometry fallback. No fabricated MeshIds are used.

## Current test boundary

`tools/check_events.py` executes the production selector, temporary dust accounting and reward ledger against Luau doubles. `tools/check_event_runtime.py` executes the production scheduler and temporary deposit service against a synthetic spherical terrain. Rojo build and Luau compilation verify packaging and syntax. These checks do not prove native Studio input, prompt activation, terrain reachability, imported mesh appearance, particles, replication, DataStore outages or real-time travel balance. Test those in Studio before public release.

At 5 Dust/s, the starter vacuum needs 20 seconds of suction for Dust Surge's 100 Dust, plus inventory selling. Its 100 bonus Coins plus ordinary 100 sale Coins can buy MK2 after its Level 3 requirement. The 7,500 and 10,000 Coin legendary rewards are large relative to the 4,000 Coin MK5; their rarity and high level gates limit frequency, but playtest their effect on progression before release. No economy values were changed.
