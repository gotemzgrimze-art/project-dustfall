# Liquid Glass HUD (retired)

> Historical design notes. Use [Retro Lunar Workshop](GAME_BIBLE.md#retro-lunar-workshop) for current work. Legacy module names remain for compatibility.

> Persistence update: [current saving behavior](PERSISTENCE.md) supersedes any older session-only dust or three-second autosave descriptions below. Handheld dust and personal cleaned-cell masks now persist; routine saves are staggered around 60 seconds.


The active Moon and dust HUDs share one styled ScreenGui named MoonExplorationHUD.
This is simulated frosted glass using translucent layered Frames, rounded corners,
thin reflective strokes, gradients, shallow shadow underlays and short tweens.
It does not implement optical refraction/backdrop blur. No BlurEffect, paid assets,
external image textures or optional UIShadow API are needed.

## Layout and data

| Position | Content / real source |
| --- | --- |
| Top left | Moon, geological region and level from the existing region definitions |
| Top right | Coins attribute from the shared persistent profile; a dash while loading |
| Upper center | ZoneCleaningPercent attribute when present; otherwise real global dust-state progress explicitly labelled Moon cleaning |
| Left | Tools, Base, Robots, Planets and Settings capsules; compact Menu toggle on narrow/short screens |
| Bottom right | Equipped Tool name, Dust/DustCapacity attributes and storage bar; unavailable data shows dashes |

The existing terrain-loading progress, grounded/airborne status, dust renderer
face count/mode and explicit debug collection count remain connected in Settings.
The progress caption shows movement/construction status. Studio checkpoint buttons remain
available inside Settings rather than a separate unstyled overlay.

The current active game supplies a real 30-unit vacuum inventory, persistent Coins,
Sell Dust button and step-on construction stages. See [current base/Coins guide](LUNAR_BASE.md).
Equipment purchases and robot services remain unavailable. The Base menu displays
saved stages and directions to use physical pads. DebugDustCollected remains a
diagnostic count, not storage. Missing data still displays as unavailable.

## Components and files

All new components are ModuleScripts under StarterPlayerScripts/MoonRuntime,
automatically mapped by the existing Rojo project:

- LiquidGlassTheme: requested palette, transparency, corner radii, border and
  animation policy, native accessibility preferences and saved player overrides.
- GlassComponents: reusable panels, capsules, typography, reflective borders and
  progress bars. Buttons brighten on hover/focus and compress on press. Selected
  buttons receive a restrained cyan tint. Full storage uses warm orange.
- HUDLayout: safe-root pixel layout and responsive navigation/menu dimensions.
- HUDModel: read-only data projection; unavailable, zero, invalid and full states.
- LiquidGlassHUD: singleton ScreenGui, menu lifecycle, bindings and settings.

Moon.client now supplies its existing location/loading feed to that singleton.
DustLayer.client supplies its existing diagnostics and real global cleaned-cell
ratio. Its touch debug button is placed beside the existing touch jump action,
above the storage panel. No server scripts, remotes, cleaning calculations,
Moon geometry, gravity, movement, camera, lighting or sky source was changed.

Follow the [Studio guide](../release/NEXT_STUDIO_PLAYTEST.md). Dust and Settings persist with the player profile. Settings shows the last confirmed save and any pending preference edits.

## Menus and accessibility

Settings offers local Reduce transparency, Reduce motion and Simplify effects
controls. Roblox's GuiService.PreferredTransparency multiplier and
ReducedMotionEnabled are respected; overrides can reduce effects further rather
than override an accessibility preference. Low explicit quality settings and
touch-only devices use fewer visible decorative layers and immediate transitions.

The ScreenGui uses CoreUISafeInsets. Smaller viewports stack the progress panel
under the top row and collapse navigation to a scrollable capsule list. Menu
bodies scroll, rather than pushing controls beyond short screens. Touch targets
are at least 40–48 pixels for primary actions. Text remains real TextLabels using
clean Gotham typography; actual glyph fitting/accessibility scaling needs Studio.

The HUD is created once, shared by both feeds, and ResetOnSpawn=false. Character
listeners are replaced on respawn. UI/theme/tween connections are cleaned up when
instances are destroyed. Open/close transitions use a token so an earlier delayed
close cannot hide a newly reopened menu.

## Verification

```bash
python3 tools/check_ui.py --luau-dir /path/to/luau
python3 tools/build_moon_installer.py
rojo build default.project.json -o /tmp/dustfall-glass.rbxlx
python3 tools/check_moon.py --luau-dir /path/to/luau --place /tmp/dustfall-glass.rbxlx
python3 tools/check_dust.py --luau-dir /path/to/luau
python3 tools/analyze_moon.py --luau-dir /path/to/luau --include-dust
```

Headless UI tests execute the real layout, model and theme-policy modules. They
check ten viewport sizes, panel bounds/non-overlap, missing/zero/full/invalid data,
zone versus whole-Moon labels, native preference changes and effect simplification.
This does not execute Roblox's UI renderer, input routing, animation display or
CoreGui. The standalone analyzer still lacks Roblox engine definitions; its
known missing-definition diagnostics must not be described as a clean Studio
typecheck.

Studio acceptance checklist:

1. Confirm only one MoonExplorationHUD appears; no DustDebugHUD/legacy HUD duplicates.
2. Inspect glass readability over bright Starter Grounds and the Dark Side. Check
   border highlights, restrained shadows, progress bars and white text.
3. Open/close every menu repeatedly, including rapid switching and closing during
   an opening transition. Check selected tint, hover, press and gamepad focus.
4. Change real Coins/Dust/DustCapacity attributes in a Studio server test. Verify
   values/bars update; full storage turns orange. Remove attributes: dashes return.
5. Debug-clean dust. Confirm existing collection mechanics still work and the
   Moon cleaning percentage follows the actual state without implying zone data.
6. Reset five times; confirm singleton UI and fresh equipped-tool tracking.
7. Test phone portrait/landscape, tablet and desktop with CoreGui/touch controls.
   Check actual font clipping, scrolling, safe areas and touch-target placement.
8. Toggle Roblox transparency/reduced-motion preferences, then local overrides.
   Check opaque readability and immediate transitions on reduced/simple settings.
9. Verify normal walking, jumping, camera and dust rendering are unchanged.

Native visual quality, interaction, respawn behavior, text metrics and performance
remain unverified until these Studio tests run. No Studio testing is claimed.
