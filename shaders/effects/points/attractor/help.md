# attractor

Strange attractors: chaotic dynamic systems visualization

## Description

Particles start in the layout supplied by pointsEmit, scaled to the selected attractor. They follow trajectories in 3D attractor space. Best viewed with 3D orthographic projection (`viewMode: ortho`) in pointsRender.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| diffuseTex | surface | none | - | Particle color map; none preserves the existing particle color |
| stateSize | int | 256 | - | - |
| attractor | int | lorenz | lorenz/rossler/aizawa/thomas/halvorsen/chen/dadras | Attractor |
| startSpread | float | 1 | 0.1-2 | Scale the emitter positions around the starting center of the selected attractor |
| seed | int | 1 | 1-100 | Seed for replacing particles that escape from the attractor |
| speed | float | 1 | 0.01-2 | Speed |
| viewMode | int | 1 | - | - |
