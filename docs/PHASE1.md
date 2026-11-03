# Phase 1: spherical movement prototype

This is a Studio-playtest candidate, not a verified release. No Roblox engine
is available in the development container. Physics, replication, touch controls,
avatar collision, and camera comfort must pass the checklist below in Studio.

## Install in a fresh Baseplate

1. Open a new Baseplate in Roblox Studio and stay in **Edit** mode.
2. Open **View > Command Bar** (use Studio's window search if the layout differs).
3. Open `studio/InstallPhase1.luau`, copy its entire contents, paste into the
   Command Bar, and press Enter. This script needs no paid plugins or HTTP access.
4. The installer replaces only its own named scripts and removes the stock
   `Workspace.Baseplate` and `Workspace.SpawnLocation`. Use a fresh place as directed.
5. Press **Play**, not Run. Two planets and your character appear automatically.
6. Keep **Output** open. Stop and report the first error with the file and line
   if initialization fails.

The scene generates during Play and disappears when Play stops; this is expected.
Save the place with its installed scripts. They regenerate the scene next time.
After source changes, regenerate the installer using
`python3 tools/build_studio_installer.py`, stop Play, and reinstall.

Rojo is an optional alternative: sync `default.project.json` into a fresh place,
remove the stock Baseplate and SpawnLocation, and press Play. Do not use both
installation methods in the same place or duplicate controllers will run.

## Script locations and responsibilities

| Studio path (Command Bar installation) | Source | Responsibility |
| --- | --- | --- |
| ReplicatedStorage/Dustfall/Config | src/shared/Config.luau | Radii, centers, speed, gravity and recovery tuning |
| ReplicatedStorage/Dustfall/PlanetMath | src/shared/PlanetMath.luau | Safe tangent frames and source hysteresis |
| ServerScriptService/DustfallPrototypeScripts/PlanetWorld | src/server/PlanetWorld.luau | Generate spherical surfaces, markers and scenery |
| ServerScriptService/DustfallPrototypeScripts/Movement | src/server/Movement.server.luau | Spawn, physics, jump validation, input limits and recovery |
| ServerScriptService/DustfallPrototypeScripts/SpaceEnvironment | src/server/SpaceEnvironment.server.luau | Space lighting |
| StarterPlayer/StarterPlayerScripts/DustfallPrototypeScripts/Movement | src/client/Movement.client.luau | Input, local horizon camera and charge HUD |

Rojo places server and client scripts directly in their respective script
containers. Both arrangements use the same relative dependencies.

The server creates `ReplicatedStorage/Dustfall/MovementInput` at runtime. Clients
wait for it, and send only movement vectors, look direction, and charge/release
intent. Charge duration, speed, grounded status and recovery are computed by the
server. Remote input is validated and throttled; physics assemblies are owned by
the server. There are no reward, purchase, cleaning or data-saving remotes yet.

## Controls and first jump

- WASD or left stick: walk. Mobile uses Roblox's normal movement thumbstick.
- Right mouse drag, right stick, or right-side touch swipe: orbit the camera.
- Mouse wheel: camera distance.
- Tap Space/A/Hold Jump button: normal hop on release.
- Hold the same input for 1.4 seconds, then release: full planet jump.

At spawn you stand on the first Moon's +Y pole. Rotate the camera to see the blue
test Moon to your right, center it horizontally, keep the default slightly
downward camera pitch, then hold/release a full jump. The launch has a radial
upward component. There is limited WASD/stick steering in flight. Grounded and
source status appear on the HUD. Your launch point and aim matter; no automatic
target snapping or teleporting is used for travel.

A numerical approximation of the configured gravity/launch gives a landing on
planet 2 after about 3.1 seconds when launching from `(0,113.15,0)` toward +X at
the default camera pitch. This checks tuning only; it does not test Roblox physics.

Missing a jump for 22 seconds, or drifting farther than 650 studs from the current
source, resets the character to the first Moon. This emergency recovery is the
only positional reset besides spawning; normal travel remains physical.

## Movement design and risks

Both planets have radius 110, with centers 290 studs apart (70-stud surface gap).
All players share the first spawn for this phase. Personal ownership and four
planet slots belong to Phase 4.

Global gravity is zero. A VectorForce applies radial gravity, tangent walking
acceleration, and a damped ground-support spring. A welded ball collider provides
orientation-independent contact. AlignOrientation rotates the character toward
the radial normal. The Humanoid's automatic state evaluation and autorotation
are disabled to avoid conflict with global-Y locomotion. The camera transports
its heading as local up changes, smooths rotation, and raycasts for obstruction.

Source selection retains the current planet until another is substantially
closer. The dead band prevents rapid switching near the midpoint; gravity fades
with altitude, with a minimum influence so empty space is not gravity-free.
Character orientation and camera orientation smooth the resulting source change.
This is an initial transition model, not a full n-body simulation.

Main risks to test are collision stability at speed, camera roll during source
changes, slopes and crater collision, and network latency. Server physics favors
authority over immediate responsiveness; prediction/reconciliation is a later
improvement if multiplayer testing shows excessive latency.

## Reproducible Studio acceptance checklist

Use a default R15 avatar first. Repeat movement with R6 afterward.

- [ ] Play in a fresh Baseplate: two worlds appear, no stock ground remains,
  character spawns on the cyan landing marker, Output has no errors.
- [ ] Walk from the top down a side, across the underside, and back to the top.
  Stay upright relative to the surface; do not fall off or lose camera control.
- [ ] Walk forward and backward and strafe around both poles. Orbit camera while
  moving. There should be no abrupt pole flip or persistent spinning.
- [ ] Tap jump 10 times; release in air and hold again in air. No repeat airborne
  jumps should occur. Release movement input and confirm walking stops.
- [ ] Aim at planet 2 as described above and fully charge/release. Cross space
  physically; verify source changes once and landing settles without bouncing.
- [ ] Repeat in the other direction from the second planet. Try partial charges
  and several approach angles; record which trajectories consistently succeed.
- [ ] Deliberately miss a launch. Recovery returns you to the first marker
  within the configured timeout, with zero residual velocity.
- [ ] Reset character three times; repeat walking and jumping. No duplicate
  camera, collider, HUD or event handling should accumulate.
- [ ] Test **Server & Clients** with two clients. Both spawn safely, see each
  other's movement, and can land on either planet without controlling each other.
- [ ] Test with simulated network latency. Record input delay and landing jitter.
- [ ] Use Studio's device emulator: thumbstick, touch look and Hold Jump must
  work together without the jump touch rotating the camera.
- [ ] Open chat/type while moving or charging. Input should stop collecting
  movement intent; no charge should remain after respawn.

Stop Phase 1 advancement on a failed movement/landing test. Supply the first
Output error (if any), avatar type, test step, and whether it happens solo or
with multiple clients so the controller can be debugged before adding dust.

## Current limitations

- Default walk/run/jump animations are not integrated with custom state handling.
  The physical controller is usable for testing but animation polish is pending.
- Spherical colliders and noncolliding crater markers are placeholders. Markers
  are scenery, not recessed terrain. The generated cratered GLB remains in assets;
  it is not automatically imported or used as collision in this phase.
- The 4-stud sphere collider is tuned for default avatars. Extreme avatar scaling,
  steps, buildings and steep mesh slopes need additional collision work.
- All loose physics objects are weightless because global gravity is zero.
  Adding radial gravity to non-character assemblies is a separate future task.
- The prototype assumes fixed centers/radii from Config; replacing planet visuals
  must preserve these or update the configuration.
- No saving, ownership, economy, vacuum, automation, or removable dust is included.

The shared configuration/math and world/movement split provide a practical
foundation. Later phases should add separate services for planet ownership,
dust, cleaning, inventory, economy and persistence, plus client controllers for
cleaning effects and UI, following the master brief.
