# life

Type-based attraction/repulsion particle simulation

## Description

Each particle keeps the species assigned at birth as it moves. The force matrix sets attraction and repulsion between species. Adjust the matrix seed separately to change those interactions.

## Parameters

| Parameter | Type | Default | Range | Description |
|-----------|------|---------|-------|-------------|
| diffuseTex | surface | none | - | Particle color; none keeps each particle's birth color (or type color when useTypeColor is enabled) |
| stateSize | int | 256 | - | - |
| speciesLayout | int | random | random/bands/rings/sectors/clusters/checker/gradient/image | Assign types at birth. Image uses diffuse map luminance and falls back to random without a map |
| speciesRotation | float | 0 | -180-180 | Rotate the assignment pattern around the center in degrees |
| seed | int | 1 | 1-100 | Seed for species placement, mass and initial motion |
| typeCount | int | 6 | 2-8 | Types |
| attractionScale | float | 1 | 0-5 | Attraction |
| repulsionScale | float | 1 | 0-5 | Repulsion |
| minRadius | float | 0.01 | 0.001-0.05 | Min radius |
| maxRadius | float | 0.08 | 0.02-0.2 | Max radius |
| maxSpeed | float | 0.003 | 0.0005-0.01 | Max speed |
| friction | float | 0.1 | 0-1 | Friction |
| boundaryMode | int | wrap | wrap/bounce | Boundary |
| matrixSeed | int | 42 | 0-1000 | Matrix seed |
| symmetricForces | boolean | false | - | Symmetric |
| useTypeColor | boolean | false | - | Show types |
