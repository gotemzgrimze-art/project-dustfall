# Project Dustfall game bible

**Creator-approved design direction**

Use this document to decide what belongs in Project Dustfall and how it should feel. It takes precedence over conflicting design suggestions in older briefs, balance reviews, asset handoffs and implementation reports. Those documents still describe useful work and technical constraints.

When a decision is ambiguous, preserve this vision. If a proposal would change it, bring the decision to the creator and record the approved change here.

## The experience

Project Dustfall is a cozy, cartoon-styled indie cleaning simulator inspired by *Moon Sweepers*. Exploring a little farther around the spherical Moon, clearing a satisfying trail through the dust and coming home to a growing base should feel relaxing and rewarding.

The player removes accumulated dust, sells the collected material, upgrades equipment and gradually constructs a lunar base. **The pleasure of cleaning and seeing the Moon and base transform is the heart of the game.** Every major mechanic should support that experience.

A good session leaves a change the player can point to. They might see a stretch of exposed rock where they worked, recognize a new tool in their hands or spot a finished building as they come over a ridge. Keep those changes easy to notice during ordinary play.

## Movement should feel familiar

Aim for the responsiveness of regular Roblox character movement everywhere on the Moon, including its underside. Spherical gravity keeps the player oriented to the surface. Realistic lunar physics is outside the design goal.

- Walking starts promptly, turns cleanly and stops predictably when the player releases input. Minimize input latency.
- Feet feel planted across slopes and crater edges. Idle, walking, running, jumping and landing animations follow the character’s actual motion.
- Jumps feel comfortable and controlled. The camera follows the curve of the Moon smoothly and keeps the cleaning path easy to see.

Avoid sluggish astronaut movement, excessive inertia, unnecessary bouncing and exaggerated gravitational effects. Judge movement while using the vacuum as well as with empty hands.

## Art and interface

Aim for the charm of a handcrafted cartoon 3D world. Give each object a readable silhouette, rounded shapes and proportions that make sense beside the player and neighboring objects. Use soft lighting and a harmonious palette. Judge the scene from the normal gameplay camera.

- **Cleaning** should make the boundary between loose dust and exposed rock satisfying to watch. Keep the result visible through suction effects.
- **Scenery** should help players recognize a region, find their way or notice a place worth exploring. Vary formations deliberately. Leave quiet stretches of terrain where players can see their work.
- **Equipment and buildings** should communicate their purpose through shape, color and motion. A moving joint that explains how a tool works earns its detail. Repeated mechanical trim with no readable purpose adds clutter.
- **Interfaces** follow the Retro Lunar Workshop rules below. Keep attention on the Moon.

Avoid generic AI-generated sci-fi styling, mismatched assets, excessive cyan glow, gradients, bloom and decorative overlays. Use consistency and careful placement to make the world feel finished. Adding detail or repeating procedural decorations cannot substitute for those choices.

### Retro Lunar Workshop

**Liquid Glass is retired.** The creator approved [this visual reference](https://chatgpt.com/s/i_6b223c1c953881919bfca5b6a51291c0) for its soft silhouettes, friendly heavy lettering, illustrated tools, breathing room and clear distinction between a selection and its details. Draw original Dustfall shapes and icons. Keep the game recognizably a cozy indie workshop. Generic AI-generated simulator dashboards, reflective overlays, neon outlines and background blur are out of scope.

Use opaque lunar cream (#F1E2C6), deep slate ink (#293C49), teal (#389FA8), amber (#E7AB46), rust (#C86750) and leaf green (#84B98B). Reserve the brightest paints for illustrations, progress and selection. Use darker shades under white button labels. Pair state colors with words or symbols. Use a real model where players need to recognize a tool or building. Respect reduced motion, safe areas and input preferences.

## Progression and reasons to return

The main progression should take **a couple of days of meaningful play**. The active hours and session lengths are open questions for playtesting. This target does not require a calendar gate or a mandatory wait.

Players should regularly see an improvement in their equipment, base or surroundings. When a stretch feels repetitive, check how long players work between visible changes, whether they understand the next goal and whether the upgrade feels useful. Avoid prolonged grinding and artificial barriers.

The reasons to come back are already in the world. Players can finish their base, unlock better equipment, continue permanent Moon restoration and enjoy seeing the results of earlier sessions. Avoid adding artificial retention mechanics simply because other simulators use them.

## Solo now, multiplayer later

Protect the current solo experience and permanent player progress. Multiplayer is a future objective. When making major architectural decisions, identify assumptions about who owns the Moon, buildings and cleaning progress. Keep those assumptions easy to revisit where practical.

**The multiplayer world-ownership model remains undecided.** Do not commit to a particular model or destabilize solo play to implement multiplayer prematurely.

## How to make decisions

1. **Mechanics first.** Make moving, cleaning and returning to base feel good and work reliably.
2. **Artistic consistency second.** Make the world, tools, effects and interface feel like parts of the same game.
3. **Content quantity third.** Add content when it serves a clear player need. Ease of generation is never a reason to ship it.

Before approving a feature, describe what the player will do, what they will notice and why it improves the core experience. Consider whether simplifying an existing interaction would achieve the same result.

Play the game regularly in Roblox Studio. Walk a crater rim, clean a curved path, sell a load, work toward an upgrade and return to a previously cleaned area. Watch where players hesitate, what they enjoy and which changes they notice without prompting. Give native playtest observations priority over unsupported assumptions about movement feel, visual quality, pacing and enjoyment.

The standard is a game that feels made with care. Players should remember the Moon they restored.
