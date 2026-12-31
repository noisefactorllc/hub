# cellularAutomata3d

3D cellular automata simulation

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
| density | float | 50 | 1 to 100 | Initial occupied cells in percent |
| ruleIndex | int | rule445M | rule445M/rule678/amoeba/builder1/builder2/clouds/crystalGrowth/diamoeba/pyroclastic/slowDecay/spikeyGrowth | Rules |
| neighborMode | int | moore | moore/vonNeumann | Neighborhood |
| speed | int | 1 | 0-10 | Sim speed |
| colorMode | int | mono | mono/age | Mono uses grayscale. In age mode, live cells shift from red toward yellow as they age. |
| resetState | boolean | false | - | State |
| seedVol | volume | none | - | Source volume |
| seedGeo | geometry | none | - | Source geometry |
| weight | float | 0 | 0-100 | Input weight |

Density sets the probability that a cell within the starting pattern is alive.
