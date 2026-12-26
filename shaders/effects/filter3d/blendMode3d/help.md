# blendMode3d

Blend two 3D volumes using the selected blend mode.

The current volume is source A. Write source B with `write3d(vol1, none)`
before the blend, then pass `read3d(vol1)` to `blendVol`. If the volumes
have different sizes, each voxel in A uses the nearest voxel in B along
each axis. The geometry input passes through from A. Changing the red
channel can change the density that `render3d` displays.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| volumeSize | int | x64 | x16/x32/x64/x128 | Volume size inherited from source A |
| blendVol | volume | none | - | Source B |
| mode | int | add | add/burn/darken/diff/dodge/exclusion/hardLight/lighten/mix/multiply/negation/overlay/phoenix/screen/softLight/subtract | Blend mode |
| mix | float | 0 | -100-100 | At -100, keep A. At 0, apply the selected mode. At 100, composite B over A. In mix mode, the slider controls the opacity of B throughout. |
