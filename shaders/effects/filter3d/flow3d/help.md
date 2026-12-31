# flow3d

3D agent-based flow field

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| volumeSize | int | x32 | x16/x32/x64/x128 | Volume size |
| layout | int | random | random/grid/center/ring/clusters/spiral/bars/cross/border/radial/wave/checker/corners/image | Starting pattern. Image samples the input volume at initialization and falls back to random without a source. |
| seed | int | 1 | 1 to 100 | Repeatable starting sample |
| layoutScale | float | 0.5 | 0.05 to 1 | Size of the pattern relative to the domain |
| layoutSpread | float | 0.25 | 0 to 1 | Width of strokes or radius of clusters |
| layoutCount | int | 5 | 1 to 16 | Repetitions of the pattern. The default grid uses the full particle lattice. |
| layoutRotation | float | 0 | -180 to 180 | Rotate about the center in degrees |
| layoutOffsetX | float | 0 | -0.5 to 0.5 | Shift the center along X in domain units |
| layoutOffsetY | float | 0 | -0.5 to 0.5 | Shift the center along Y in domain units |
| layoutOffsetZ | float | 0 | -0.5 to 0.5 | Shift the center along Z in domain units |
| layoutJitter | float | 0 | 0 to 1 | Random displacement from the pattern |
| resetState | boolean | false | - | Restart the particles and clear their trails |
| behavior | int | obedient | none/obedient/crosshatch/unruly/chaotic/randomMix/meandering | Behavior |
| density | int | 20 | 1-100 | Density |
| stride | float | 1 | 0.1-10 | Stride |
| strideDeviation | float | 0.05 | 0-0.5 | Stride Deviation |
| kink | float | 1 | 0-10 | Kink |
| intensity | int | 90 | 0-100 | Trail Persistence |
| inputIntensity | int | 50 | 0-100 | Input Intensity |
| lifetime | int | 30 | 0-60 | Lifetime |
