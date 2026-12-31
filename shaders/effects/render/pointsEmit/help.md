# pointsEmit

Initialize and maintain agent state for particle systems

## Description

This is the starting point for all agent-based effects. It creates and manages three state textures:
- **xyz**: Agent positions (x, y, z, alive_flag)
- **vel**: Spatial velocity per simulation second and a signed birth seed
- **rgba**: Agent colors (sampled from input texture)

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| stateSize | int | x256 | x64/x128/x256/x512/x1024/x2048 | State size |
| depth | float | 0 | 0-1 | Set the thickness of a spatial layout relative to its width. Zero keeps the planar layout. |
| layout | int | random | random/grid/center/ring/clusters/spiral/bars/cross/border/radial/wave/checker/corners/image | Starting pattern. Image samples diffuseTex, heightTex or the input volume at initialization and falls back to random without a source. |
| seed | int | 1 | 1 to 100 | Repeatable starting sample |
| layoutScale | float | 0.5 | 0.05 to 1 | Size of the pattern relative to the domain |
| layoutSpread | float | 0.25 | 0 to 1 | Width of strokes or radius of clusters |
| layoutCount | int | 5 | 1 to 16 | Repetitions of the pattern. The default grid uses the full particle lattice. |
| layoutRotation | float | 0 | -180 to 180 | Rotate about the center in degrees |
| layoutOffsetX | float | 0 | -0.5 to 0.5 | Shift the center along X in domain units |
| layoutOffsetY | float | 0 | -0.5 to 0.5 | Shift the center along Y in domain units |
| layoutOffsetZ | float | 0 | -0.5 to 0.5 | Shift the center along Z in domain units |
| layoutJitter | float | 0 | 0 to 1 | Random displacement from the pattern |
| attrition | float | 0 | 0-10 | Chance of replacing each particle per simulation tick, in percent. |
| fadeIn | float | 0.1 | 0-1 | Seconds for replacement particles to reach full brightness and opacity. |
| fadeOut | float | 0.13 | 0-1 | Seconds to dim before a scheduled replacement. |
| resetState | boolean | false | - | State |
| heightTex | surface | none | - | Height map forwarded down the particle pipeline (unset reads chained input) |
| diffuseTex | surface | none | - | Diffuse map forwarded down the particle pipeline (unset reads chained input) |

## Notes

The initial population skips fade-in. Particles scheduled for early replacement can already be dimming at startup. The emitter uses the slot, seed and simulation tick to predict replacements. Each fade follows simulation time across loop boundaries. A short-lived particle can start dimming before it reaches full brightness. Set either time to zero for an immediate transition. The renderers scale the deposit once, leaving source colors and trail decay independent.

Agent count by stateSize:
- 64 × 64 = 4,096 agents
- 128 × 128 = 16,384 agents
- 256 × 256 = 65,536 agents
- 512 × 512 = 262,144 agents
- 1024 × 1024 = 1,048,576 agents
- 2048 × 2048 = 4,194,304 agents

Use `resetState` to repeat the starting pattern. Positive depth turns the grid into a lattice, a single ring into a torus, multiple rings into nested shells and the spiral into a helix. The spatial frame spans two world units across. Use `ortho` or `perspective` on either renderer to see its depth. The camera and lens can change without reseeding particles.
