# cellularAutomata

2D cellular automata with rule presets

## Description

Classic 2D cellular automata simulation supporting various rule sets including Conway's Game of Life and many others. Features zoom levels, smoothing interpolation, and optional texture input for seeding.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| seedTex | surface | none | - | Texture |
| zoom | int | x32 | x1/x2/x4/x8/x16/x32/x64 | Zoom |
| smoothing | int | constant | constant/linear/hermite/catmullRom3x3/catmullRom4x4/bSpline3x3/bSpline4x4 | Smoothing |
| layout | int | random | random/grid/center/ring/clusters/spiral/bars/cross/border/radial/wave/checker/corners/image | Starting pattern. Image samples seedTex at initialization and falls back to random without a source. |
| seed | int | 1 | 1 to 100 | Repeatable starting sample |
| layoutScale | float | 0.5 | 0.05 to 1 | Size of the pattern relative to the domain |
| layoutSpread | float | 0.25 | 0 to 1 | Width of strokes or radius of clusters |
| layoutCount | int | 5 | 1 to 16 | Repetitions of the pattern |
| layoutRotation | float | 0 | -180 to 180 | Rotate about the center in degrees |
| layoutOffsetX | float | 0 | -0.5 to 0.5 | Shift the center along X in domain units |
| layoutOffsetY | float | 0 | -0.5 to 0.5 | Shift the center along Y in domain units |
| layoutJitter | float | 0 | 0 to 1 | Random displacement from the pattern |
| density | float | 50 | 1 to 100 | Initial occupied cells in percent |
| speed | float | 10 | 1-100 | Speed |
| resetState | boolean | false | - | State |
| ruleIndex | int | classicLife | classicLife/highlife/seeds/coral/dayNight/lifeWithoutDeath/replicator/amoeba/maze/gliderWalk/diamoeba/size2x2/morley/anneal/size34Life/simpleReplicator/waffles/pondLife | Rules |
| weight | float | 0 | 0-100 | Input weight |
| source | int | 0 | 0-7 | - |
