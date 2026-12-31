/*
 * 3D Reaction-Diffusion simulation shader (GLSL)
 * Implements Gray-Scott model in 3D with 6-neighbor Laplacian
 * Self-initializing: detects empty buffer and seeds on first frame
 */

#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

#include "shared/hash.glsl"
#include "shared/spawn.glsl"

uniform float time;
uniform int seed;
uniform int volumeSize;
uniform float feed;
uniform float kill;
uniform float rate1;
uniform float rate2;
uniform float speed;
uniform int iterations;
uniform int colorMode;
uniform float weight;
uniform bool resetState;
uniform int layoutMode;
uniform float layoutScale;
uniform float layoutSpread;
uniform int layoutCount;
uniform float layoutRotation;
uniform float layoutOffsetX;
uniform float layoutOffsetY;
uniform float layoutOffsetZ;
uniform float layoutJitter;
uniform float density;
uniform int seedVolActive;
uniform int seedGeoActive;
uniform sampler2D seedGeoTex;
uniform sampler2D stateTex;
uniform sampler2D seedTex;  // 3D input volume atlas (inputTex3d)

out vec4 fragColor;

// Helper to convert 3D voxel coords to 2D atlas texel coords
ivec2 atlasTexel(ivec3 p, int volSize) {
    // Wrap coordinates for periodic boundary
    ivec3 wrapped = ivec3(
        (p.x + volSize) % volSize,
        (p.y + volSize) % volSize,
        (p.z + volSize) % volSize
    );
    return ivec2(wrapped.x, wrapped.y + wrapped.z * volSize);
}

// Sample state at voxel coordinate with wrapping
vec4 sampleState(ivec3 voxel, int volSize) {
    return texelFetch(stateTex, atlasTexel(voxel, volSize), 0);
}

// Decode the source atlas at its own resolution, including smaller seed volumes.
ivec2 seedCoord(vec3 uv, int size) {
    ivec3 cell = min(ivec3(uv * float(size)), ivec3(size - 1));
    return ivec2(cell.x, cell.y + cell.z * size);
}

float seedWeight(vec3 uv) {
    if (seedVolActive != 0) {
        ivec2 sz = textureSize(seedTex, 0);
        if (sz.x > 1 && sz.y == sz.x * sz.x) {
            vec3 rgb = texelFetch(seedTex, seedCoord(uv, sz.x), 0).rgb;
            return clamp(dot(rgb, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
        }
    }
    if (seedGeoActive != 0) {
        ivec2 sz = textureSize(seedGeoTex, 0);
        if (sz.x > 1 && sz.y == sz.x * sz.x) {
            return clamp(texelFetch(seedGeoTex, seedCoord(uv, sz.x), 0).a, 0.0, 1.0);
        }
    }
    return 1.0;
}

float initialDensity(ivec3 voxel, int size) {
    vec3 uv = (vec3(voxel) + 0.5) / float(size);
    NmSpawn s = NmSpawn(layoutMode, layoutScale, layoutSpread, layoutCount, layoutRotation,
        vec3(layoutOffsetX, layoutOffsetY, layoutOffsetZ), layoutJitter, nm_seed_u32(seed));
    float mask = layoutMode == 13 ? seedWeight(uv) : nm_spawn_mask_3d(uv, vec3(1.0 / float(size)), s);
    float draw = nm_hash_to_unorm(nm_cell_hash3(voxel, nm_seed_u32(seed)));
    return step(1.0 - mask * (density * 0.01), draw);
}

// 3D Laplacian using 6-neighbor stencil (face neighbors only)
// Standard discrete Laplacian for uniform 3D grid
vec2 laplacian3D(ivec3 voxel, int volSize) {
    vec4 center = sampleState(voxel, volSize);
    
    // 6-neighbor stencil (face-adjacent neighbors)
    vec4 xp = sampleState(voxel + ivec3(1, 0, 0), volSize);
    vec4 xn = sampleState(voxel + ivec3(-1, 0, 0), volSize);
    vec4 yp = sampleState(voxel + ivec3(0, 1, 0), volSize);
    vec4 yn = sampleState(voxel + ivec3(0, -1, 0), volSize);
    vec4 zp = sampleState(voxel + ivec3(0, 0, 1), volSize);
    vec4 zn = sampleState(voxel + ivec3(0, 0, -1), volSize);
    
    // Standard discrete 3D Laplacian: sum of neighbors - 6 * center
    // State layout: .r = B (density), .a = A (chemical)
    vec2 neighborSum = xp.ra + xn.ra + yp.ra + yn.ra + zp.ra + zn.ra;
    vec2 lap = neighborSum - 6.0 * center.ra;
    
    return lap;
}

void main() {
    int volSize = volumeSize;
    
    // Decode voxel position from atlas
    ivec2 pixelCoord = ivec2(gl_FragCoord.xy);
    int x = pixelCoord.x;
    int y = pixelCoord.y % volSize;
    int z = pixelCoord.y / volSize;
    ivec3 voxel = ivec3(x, y, z);
    
    // Bounds check
    if (x >= volSize || y >= volSize || z >= volSize) {
        fragColor = vec4(0.0);
        return;
    }
    
    // Current state
    vec4 state = sampleState(voxel, volSize);
    float b = state.r;  // Chemical B (density, used by render3d)
    float a = state.a;  // Chemical A (simulation state)
    
    // Self-initialization: detect empty buffer (first frame) or reset requested
    bool bufferIsEmpty = (state.r == 0.0 && state.g == 0.0 && state.b == 0.0 && state.a == 0.0);
    
    if (bufferIsEmpty || resetState) {
        fragColor = vec4(vec3(initialDensity(voxel, volSize)), 1.0);
        return;
    }

    // Compute Laplacian for diffusion
    vec2 lap = laplacian3D(voxel, volSize);
    
    // Gray-Scott parameters (scaled from UI values)
    // Note: Laplacian in 3D is 6x larger than normalized form,
    // so we scale diffusion rates down by 6 to maintain stability
    float f = feed * 0.001;       // Feed rate
    float k = kill * 0.001;       // Kill rate
    float r1 = rate1 * 0.01 / 6.0;  // Diffusion rate A (scaled for 3D)
    float r2 = rate2 * 0.01 / 6.0;  // Diffusion rate B (scaled for 3D)
    // This pass is executed `iterations` times per frame (pipeline repeat).
    // To keep the solver stable and make "speed" behave like a per-frame control,
    // we scale the per-iteration timestep down by the iteration count.
    float iterF = max(1.0, float(iterations));
    float s = (speed * 0.01) / iterF;
    
    // Gray-Scott reaction-diffusion equations
    // lap.x = Lap(B) from .r, lap.y = Lap(A) from .a
    float newA = a + (r1 * lap.y - a * b * b + f * (1.0 - a)) * s;
    float newB = b + (r2 * lap.x + a * b * b - (k + f) * b) * s;
    
    // Apply input weight blending from seedTex (inputTex3d)
    if (weight > 0.0) {
        ivec2 coord = atlasTexel(voxel, volSize);
        vec4 seedVal = all(lessThan(coord, textureSize(seedTex, 0))) ? texelFetch(seedTex, coord, 0) : vec4(0.0);
        float seedLum = 0.299 * seedVal.r + 0.587 * seedVal.g + 0.114 * seedVal.b;
        // Seed influences chemical B (the visible one)
        newB = mix(newB, seedLum, weight * 0.01);
    }
    
    // Clamp for numerical stability
    newA = clamp(newA, 0.0, 1.0);
    newB = clamp(newB, 0.0, 1.0);
    
    // .r = B (density for render3d), .a = A (simulation state)
    // .rgb = visualization colors, .a = chemical A
    vec3 outRgb;
    if (colorMode == 0) {
        outRgb = vec3(newB);
    } else {
        outRgb = vec3(newB, newA, 1.0 - newB);
    }

    fragColor = vec4(outRgb, newA);
}
