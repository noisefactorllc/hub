# mnca

Multi-neighborhood cellular automata

## Description

MNCA extends classic cellular automata by using multiple neighborhood configurations with configurable thresholds and ranges. This creates more complex emergent patterns than traditional single-neighborhood rules.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| seedTex | surface | none | - | Texture |
| zoom | int | x8 | x1/x2/x4/x8/x16/x32/x64 | Zoom |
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
| smoothing | int | constant | constant/linear/hermite/catmullRom3x3/catmullRom4x4/bSpline3x3/bSpline4x4 | Smoothing |
| speed | float | 10 | 1-100 | Speed |
| resetState | boolean | false | - | State |
| weight | float | 0 | 0-100 | Input weight |
| n1v1 | float | 21 | 0-100 | N1 thresh 1 |
| n1r1 | float | 1 | 0-100 | N1 range 1 |
| n1v2 | float | 35 | 0-100 | N1 thresh 2 |
| n1r2 | float | 15 | 0-100 | N1 range 2 |
| n1v3 | float | 75 | 0-100 | N1 thresh 3 |
| n1r3 | float | 10 | 0-100 | N1 range 3 |
| n1v4 | float | 12 | 0-100 | N1 thresh 4 |
| n1r4 | float | 3 | 0-100 | N1 range 4 |
| n2v1 | float | 10 | 0-100 | N2 thresh 1 |
| n2r1 | float | 18 | 0-100 | N2 range 1 |
| n2v2 | float | 43 | 0-100 | N2 thresh 2 |
| n2r2 | float | 12 | 0-100 | N2 range 2 |
| source | int | 0 | 0-7 | - |
