# reactionDiffusion3d

3D reaction-diffusion simulation

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| volumeSize | int | x32 | x16/x32/x64/x128 | Volume size |
| layout | int | random | random/grid/center/ring/clusters/spiral/bars/cross/border/radial/wave/checker/corners/image | Starting pattern. Image samples seedVol or seedGeo at initialization and falls back to random without a source. |
| seed | int | 1 | 1 to 100 | Repeatable starting sample |
| layoutScale | float | 0.5 | 0.05 to 1 | Size of the pattern relative to the domain |
| layoutSpread | float | 0.25 | 0 to 1 | Width of strokes or radius of clusters |
| layoutCount | int | 5 | 1 to 16 | Repetitions of the pattern |
| layoutRotation | float | 0 | -180 to 180 | Rotate about the center in degrees |
| layoutOffsetX | float | 0 | -0.5 to 0.5 | Shift the center along X in domain units |
| layoutOffsetY | float | 0 | -0.5 to 0.5 | Shift the center along Y in domain units |
| layoutOffsetZ | float | 0 | -0.5 to 0.5 | Shift the center along Z in domain units |
| layoutJitter | float | 0 | 0 to 1 | Random displacement from the pattern |
| density | float | 5 | 1 to 100 | Initial occupied cells in percent |
| iterations | int | 8 | 1-32 | Iterations |
| feed | float | 110 | 10-110 | Feed rate |
| kill | float | 62 | 45-70 | Kill rate |
| rate1 | float | 120 | 50-120 | Diffuse rate A |
| rate2 | float | 30 | 20-80 | Diffuse rate B |
| speed | int | 100 | 10-200 | Sim speed |
| colorMode | int | mono | mono/gradient | Color mode |
| resetState | boolean | false | - | State |
| seedVol | volume | none | - | Source volume |
| seedGeo | geometry | none | - | Source geometry |
| weight | float | 0 | 0-100 | Input weight |

## Notes

Adjust feed and kill rates to achieve different pattern types. Common ranges:
- Spots: feed ~55, kill ~62
- Stripes: feed ~42, kill ~63
- Coral: feed ~62, kill ~61
