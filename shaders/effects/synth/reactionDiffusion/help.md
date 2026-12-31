# reactionDiffusion

Gray-Scott reaction-diffusion

## Description

Implements the Gray-Scott model of reaction-diffusion, producing organic, self-organizing patterns. The simulation models two virtual chemicals that diffuse and react, creating spots, stripes, and complex patterns depending on the feed and kill rates.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| seedTex | surface | none | - | Texture |
| zoom | int | x8 | x1/x2/x4/x8/x16/x32/x64 | Zoom |
| smoothing | int | linear | constant/linear/hermite/catmullRom3x3/catmullRom4x4/bSpline3x3/bSpline4x4 | Smoothing |
| speed | float | 100 | 10-145 | Speed |
| resetState | boolean | false | - | State |
| layout | int | random | random/grid/center/ring/clusters/spiral/bars/cross/border/radial/wave/checker/corners/image | Starting pattern. Image samples seedTex at initialization and falls back to random without a source. |
| seed | int | 1 | 1 to 100 | Repeatable starting sample |
| layoutScale | float | 0.5 | 0.05 to 1 | Size of the pattern relative to the domain |
| layoutSpread | float | 0.25 | 0 to 1 | Width of strokes or radius of clusters |
| layoutCount | int | 5 | 1 to 16 | Repetitions of the pattern |
| layoutRotation | float | 0 | -180 to 180 | Rotate about the center in degrees |
| layoutOffsetX | float | 0 | -0.5 to 0.5 | Shift the center along X in domain units |
| layoutOffsetY | float | 0 | -0.5 to 0.5 | Shift the center along Y in domain units |
| layoutJitter | float | 0 | 0 to 1 | Random displacement from the pattern |
| density | float | 5 | 1 to 100 | Initial occupied cells in percent |
| sourceF | int | slider | slider/sliderInput/brightness/darkness/red/green/blue | Feed source |
| feed | float | 70 | 10-110 | Feed value |
| sourceK | int | slider | slider/sliderInput/brightness/darkness/red/green/blue | Kill source |
| kill | float | 67 | 45-70 | Kill value |
| sourceR1 | int | slider | slider/sliderInput/brightness/darkness/red/green/blue | Rate 1 source |
| rate1 | float | 92 | 50-120 | Rate 1 value |
| sourceR2 | int | slider | slider/sliderInput/brightness/darkness/red/green/blue | Rate 2 source |
| rate2 | float | 22 | 20-50 | Rate 2 value |
| iterations | int | 8 | 1-32 | Iterations |
| weight | float | 0 | 0-100 | Input weight |
| inputIntensity | float | 0 | 0-100 | Input mix |
