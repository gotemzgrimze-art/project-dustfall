# Dustfall cinematic loading screen v2

The existing `DustfallWelcome` screen now has the Project Dustfall mission presentation, a cratered Moon, a bounded starfield, responsive branding, a Liquid Glass status panel, a scanner, and rotating gameplay tips. The existing onboarding panel remains attached to the same GUI. `Moon.client.luau` creates the screen before waiting for shared Moon modules.

## Readiness and failure behavior

The loading screen reaches `READY FOR DEPLOYMENT` only after the world reports `Ready`, the loaded profile sets `CoinsReady`, permanent cleaning restoration sets `CleaningReady`, the character root reports `PlanetControllerReady`, and the local camera and movement controllers have started. A Moon boot error prevents completion. The terrain bar uses the generator's actual `Progress` attribute and stays below full until the world is ready. Other stages show an indeterminate scanner. A slow load shows a diagnostic after 45 seconds. The art-only dismiss control hides Moon decoration and leaves the readiness gate and status visible.

The readiness screen is created once on join and has `ResetOnSpawn=false`. The tutorial still appears after verified readiness, including on first join. The screen removes its Moon, brand, stars, and status panel after the deployment transition. Reduced motion disables the Moon and scanner movement.

## Visual assets

`assets/release/Dustfall_LoadingMoon.png` is rendered from the existing `assets/Dustfall_CartoonMoon_GameReady.glb` by `tools/render_loading_screen.py`. `assets/release/Dustfall_LoadingScreen_V2_Preview.png` is a 1920 by 1080 composition preview built with that render. The PNGs are source assets for Studio upload. No Roblox image ID is configured. Until one is uploaded, the runtime draws a native UI Moon with craters, so the loading screen remains functional. To enable the GLB render, upload `Dustfall_LoadingMoon.png` and set `art.Image` in `src/moon/client/ReleaseUI.luau` to the resulting image asset ID.

The preview depicts the uploaded-art version. The runtime's native Moon fallback is simpler. Native Roblox text sizing, safe-area placement, image upload, Moon opacity, and mobile appearance need Studio inspection. No custom startup audio is configured because this repository has no uploaded loading-audio ID.

## Changed files

- `src/moon/client/ReleaseUI.luau` upgrades the existing loading UI and readiness transition.
- `src/moon/client/Moon.client.luau` starts the screen earlier and acknowledges local controller readiness.
- `tools/check_release.py` verifies the new stage text, controller gate, tutorial continuation, and art-only dismissal.
- `tools/render_loading_screen.py` creates the Moon render and composition preview from the existing GLB.
- The two PNGs under `assets/release/` are the generated visual assets.

## Verification

- All 34 `tools/check_*.py` suites passed with `.venv/bin/python` and `--luau-dir /tmp/dustfall-tools/luau`. This includes release, client lifecycle, UI, persistence, economy, gameplay, vacuum, robot, asset, and layout checks.
- Rojo built `default.project.json` successfully.
- Every active Luau file in `src/` compiled successfully.
- The 900 by 900 Moon PNG and 1920 by 1080 preview were confirmed readable. The composition preview was opened and inspected.

Roblox Studio startup timing, native GUI layout, live profile loading, terrain generation, and device behavior were not tested in this environment. The current startup path is `StarterPlayerScripts/MoonRuntime`, so Roblox's default loading UI may appear before client scripts replicate. No separate `ReplicatedFirst` screen was introduced.
