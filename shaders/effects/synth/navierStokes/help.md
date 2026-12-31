# navierStokes

Stable-fluids Navier-Stokes solver

## Description

2D incompressible fluid simulation using Stam's stable-fluids method. On reset (or first frame),
the selected layout seeds the velocity and dye fields; the rest
of the solver evolves them. Each subsequent frame: semi-Lagrangian advect velocity and dye,
compute divergence, solve a pressure Poisson equation with Jacobi iterations, and subtract the
pressure gradient so the velocity is divergence-free. Renders the dye channel in monochrome
(apply a palette downstream for color). Press the stir button to re-seed.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| forceTex | surface | none | - | Optional input surface |
| zoom | int | x4 | x1/x2/x4/x8/x16/x32 | Sim resolution divider |
| iterations | int | 20 | 4-40 | Jacobi pressure iterations |
| smoothing | int | linear | constant/linear/hermite/catmullRom3x3/catmullRom4x4/bSpline3x3/bSpline4x4 | Display interpolation |
| speed | float | 60 | 5-145 | Timestep multiplier |
| dyeDecay | float | 99 | 80-100 | Dye persistence per frame (×0.01) |
| velocityDecay | float | 99 | 80-100 | Velocity drag per frame (×0.01) |
| inputForce | float | 0 | 0-100 | Mix input luminance gradient into velocity |
| inputDye | float | 0 | 0-100 | Mix input brightness into dye |
| layout | int | random | random/grid/center/ring/clusters/spiral/bars/cross/border/radial/wave/checker/corners/image | Starting pattern. Image samples forceTex at initialization and falls back to random without a source. |
| seed | int | 1 | 1 to 100 | Repeatable starting sample |
| layoutScale | float | 0.5 | 0.05 to 1 | Size of the pattern relative to the domain |
| layoutSpread | float | 0.25 | 0 to 1 | Width of strokes or radius of clusters |
| layoutCount | int | 5 | 1 to 16 | Repetitions of the pattern or number of random vortices |
| layoutRotation | float | 0 | -180 to 180 | Rotate about the center in degrees |
| layoutOffsetX | float | 0 | -0.5 to 0.5 | Shift the center along X in domain units |
| layoutOffsetY | float | 0 | -0.5 to 0.5 | Shift the center along Y in domain units |
| layoutJitter | float | 0 | 0 to 1 | Random displacement from the pattern |
| inputIntensity | float | 0 | 0-100 | Output blend with input texture |
| resetState | boolean | false | - | Re-stir the fluid |
