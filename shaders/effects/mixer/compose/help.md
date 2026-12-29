# compose

Place a surface over the input. Scale and rotate it around the anchor, then move it by the offset. Pixels outside the overlay keep the input color and alpha.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| overlayTex | surface | none | - | Overlay image. Omit it to keep the input unchanged. |
| anchor | vec2 | vec2(0.5, 0.5) | - | Pivot in normalized image coordinates. The default is the center. |
| offset | vec2 | vec2(0, 0) | - | Move the pivot by fractions of the canvas width and height. |
| scale | float | 1 | 0-4 | Size relative to the canvas. Zero hides the overlay. |
| rotation | float | 0 | -180-180 | Rotation in degrees around the pivot. |
| opacity | float | 1 | 0-1 | Multiply the overlay's opacity by this amount. |
| blend | int | mix | add/burn/darken/diff/dodge/exclusion/hardLight/lighten/mix/multiply/negation/overlay/phoenix/screen/softLight/subtract | Use mix for normal alpha compositing. |

## Notes

To keep a corner fixed while shrinking the overlay, use `compose(overlayTex: read(o1), anchor: vec2(0, 0), scale: 0.5)`.
