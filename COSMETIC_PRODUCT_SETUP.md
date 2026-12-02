# Dustfall cosmetic product setup

The cosmetic offers use **four permanent Roblox Passes**. No paid cosmetic is sold through a new Developer Product, and the existing Coin packs and Prismatic Cyclone X offer are unchanged.

| Internal bundle | Suggested price | Contents | Pass ID field | Current status |
|---|---:|---|---|---|
| `VacuumStyle` | 199 Robux | Prismatic, Black Titanium, Golden Lunar, Frozen Crystal, Meteorite skins; Rainbow Cyclone, Golden Stardust, Meteor Sparks effects | `VacuumStyle` | `0` — disabled |
| `Architecture` | 299 Robux | Luxury Observatory, Industrial Blackout, Advanced Research Blue themes | `Architecture` | `0` — disabled |
| `RoverAstronaut` | 199 Robux | Cyber Sweeper, Golden Explorer, Arctic Rover skins; Lunar Commander, Deep Space Explorer, Prismatic Astronaut suits | `RoverAstronaut` | `0` — disabled |
| `Supporter` | 199 Robux | Supporter Accent, separate Supporter Flag decoration, verified nameplate | `Supporter` | `0` — disabled |

Create these four Passes under the **same Roblox experience** in Creator Hub. Set their names, descriptions and prices there. Enter the real numeric IDs in [`CosmeticPassConfig.luau`](src/vacuum/server/CosmeticPassConfig.luau). Keep zero for any offer that is not ready to sell. The Shop asks MarketplaceService for each player's actual price and disables unconfigured offers. A suggested price in source is not a live price.

Pass ownership is checked on the server with `MarketplaceService:GetPassOwnershipAsync` when available, requiring its `Owned` field. The older `UserOwnsGamePassAsync` path is used only when the detailed API is unavailable. Cosmetic equip preferences are stored in the existing profile, while paid ownership is verified again through Roblox. Active free trials do not count as permanent cosmetic ownership. Failed ownership checks do not grant a paid cosmetic. The Shop never opens a purchase prompt without a button press. Roblox documents the `Owned`/`Active` distinction and trial behavior in its [Passes guidance](https://create.roblox.com/docs/production/monetization/passes).

Existing `MonetizationConfig.luau` still contains three Coin Developer Products and the separate Prismatic Cyclone X Pass, all with ID `0` in this repository. Configure these only after reviewing their current gameplay advantages. The existing Prismatic vacuum has stronger capacity, rate and radius than free equipment; this update has **not** changed those purchased benefits. A cosmetic-only conversion needs an owner decision and a check of prior sales.

Before public sale: import and inspect the relevant assets in Studio, configure the Pass IDs, confirm the Roblox offer information shown by the Shop, and perform real test purchases and rejoin tests in a published test experience. No live purchase was performed here.
