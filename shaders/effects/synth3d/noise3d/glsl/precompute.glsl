#version 300 es
precision highp float;
precision highp int;

#include "shared/hash.glsl"

// OCTAVES, COLOR_MODE, RIDGES are compile-time #defines injected by the
// expander. Baking them lets the GLSL compiler unroll the fbm4D loop and
// dead-code-eliminate the unused color/ridges branches.
uniform vec2 tileOffset;
uniform vec2 fullResolution;
uniform float time;
uniform float scale;
uniform int seed;
uniform int volumeSize;
uniform float speed;

// MRT outputs: volume cache and geometry buffer
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 geoOut;

// Volume dimensions - stored as 2D atlas
// Atlas layout: volumeSize x (volumeSize * volumeSize)
// Pixel (x, y) maps to 3D coordinate (x, y % volumeSize, y / volumeSize)

const float TAU = 6.283185307179586;
const int W_CELLS = 4;  // Period length in w-axis lattice units for seamless time loop
const float W_PERIOD = float(W_CELLS);

// Fold signed lattice cells to unsigned without a branch in the octave loop.
uvec4 foldIvec4(ivec4 c) {
    return uvec4(
        uint(abs(c.x)) * 2u + uint(c.x < 0),
        uint(abs(c.y)) * 2u + uint(c.y < 0),
        uint(abs(c.z)) * 2u + uint(c.z < 0),
        uint(abs(c.w)) * 2u + uint(c.w < 0)
    );
}

// Gradient from the integer lattice cell - returns normalized 4D vector
vec4 grad4(ivec4 cell, uint octSeed) {
    uint base = nm_hash_uvec4(foldIvec4(cell)) ^ octSeed;
    float h1 = nm_hash_to_unorm(nm_hash_u32(base));
    float h2 = nm_hash_to_unorm(nm_hash_u32(base ^ 0x9e3779b9u));
    float h3 = nm_hash_to_unorm(nm_hash_u32(base ^ 0x85ebca6bu));
    float h4 = nm_hash_to_unorm(nm_hash_u32(base ^ 0xc2b2ae35u));
    vec4 g = vec4(
        h1 * 2.0 - 1.0,
        h2 * 2.0 - 1.0,
        h3 * 2.0 - 1.0,
        h4 * 2.0 - 1.0
    );
    return normalize(g);
}

// Quintic interpolation for smooth transitions
float quintic(float t) {
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

// 4D gradient noise - Perlin-style with quintic interpolation
// w-axis is periodic with period W_PERIOD for seamless time looping
float noise4D(vec4 p, uint octSeed) {
    vec4 i = floor(p);
    vec4 f = fract(p);
    
    vec4 u = vec4(quintic(f.x), quintic(f.y), quintic(f.z), quintic(f.w));
    
    // Integer lattice cells with wrapped w indices for periodicity
    ivec4 cell = ivec4(i);
    int iw0 = cell.w & (W_CELLS - 1);
    int iw1 = (iw0 + 1) & (W_CELLS - 1);
    ivec4 base0 = ivec4(cell.xyz, iw0);
    ivec4 base1 = ivec4(cell.xyz, iw1);
    
    // 16 corners of 4D hypercube with wrapped w
    // w=0 corners
    float n0000 = dot(grad4(base0 + ivec4(0,0,0,0), octSeed), f - vec4(0,0,0,0));
    float n1000 = dot(grad4(base0 + ivec4(1,0,0,0), octSeed), f - vec4(1,0,0,0));
    float n0100 = dot(grad4(base0 + ivec4(0,1,0,0), octSeed), f - vec4(0,1,0,0));
    float n1100 = dot(grad4(base0 + ivec4(1,1,0,0), octSeed), f - vec4(1,1,0,0));
    float n0010 = dot(grad4(base0 + ivec4(0,0,1,0), octSeed), f - vec4(0,0,1,0));
    float n1010 = dot(grad4(base0 + ivec4(1,0,1,0), octSeed), f - vec4(1,0,1,0));
    float n0110 = dot(grad4(base0 + ivec4(0,1,1,0), octSeed), f - vec4(0,1,1,0));
    float n1110 = dot(grad4(base0 + ivec4(1,1,1,0), octSeed), f - vec4(1,1,1,0));
    // w=1 corners
    float n0001 = dot(grad4(base1 + ivec4(0,0,0,0), octSeed), f - vec4(0,0,0,1));
    float n1001 = dot(grad4(base1 + ivec4(1,0,0,0), octSeed), f - vec4(1,0,0,1));
    float n0101 = dot(grad4(base1 + ivec4(0,1,0,0), octSeed), f - vec4(0,1,0,1));
    float n1101 = dot(grad4(base1 + ivec4(1,1,0,0), octSeed), f - vec4(1,1,0,1));
    float n0011 = dot(grad4(base1 + ivec4(0,0,1,0), octSeed), f - vec4(0,0,1,1));
    float n1011 = dot(grad4(base1 + ivec4(1,0,1,0), octSeed), f - vec4(1,0,1,1));
    float n0111 = dot(grad4(base1 + ivec4(0,1,1,0), octSeed), f - vec4(0,1,1,1));
    float n1111 = dot(grad4(base1 + ivec4(1,1,1,0), octSeed), f - vec4(1,1,1,1));
    
    // Quadrilinear interpolation
    // First along x
    float nx000 = mix(n0000, n1000, u.x);
    float nx100 = mix(n0100, n1100, u.x);
    float nx010 = mix(n0010, n1010, u.x);
    float nx110 = mix(n0110, n1110, u.x);
    float nx001 = mix(n0001, n1001, u.x);
    float nx101 = mix(n0101, n1101, u.x);
    float nx011 = mix(n0011, n1011, u.x);
    float nx111 = mix(n0111, n1111, u.x);
    
    // Then along y
    float nxy00 = mix(nx000, nx100, u.y);
    float nxy10 = mix(nx010, nx110, u.y);
    float nxy01 = mix(nx001, nx101, u.y);
    float nxy11 = mix(nx011, nx111, u.y);
    
    // Then along z
    float nxyz0 = mix(nxy00, nxy10, u.z);
    float nxyz1 = mix(nxy01, nxy11, u.z);
    
    // Finally along w
    return mix(nxyz0, nxyz1, u.w);
}

// FBM using 4D noise with periodic w for time. OCTAVES is a compile-time
// #define so the loop bound is static; RIDGES likewise. Every octave fills
// 0 to 1, and the RMS weight norm keeps that range for each octave count.
float fbm4D(vec4 p) {
    float amplitude = 0.5;
    float frequency = 1.0;
    float sum = 0.0;
    float weightNormAcc = 0.0;
    uint baseSeed = nm_seed_u32(seed);

    for (int i = 0; i < OCTAVES; i++) {
        vec4 pos = vec4(p.xyz * frequency, p.w);
        uint octSeed = nm_hash_u32(baseSeed ^ nm_hash_u32(uint(i)));
        float n = clamp(noise4D(pos, octSeed) * 2.6, -1.0, 1.0);
        sum += n * 0.5 * amplitude;
        weightNormAcc += amplitude * amplitude;
        frequency *= 2.0;
        amplitude *= 0.5;
    }
    float invRms = 1.0 / sqrt(max(weightNormAcc, 1e-12));
    float value = clamp(0.5 + sum * invRms, 0.0, 1.0);
    if (RIDGES) {
        value = 4.0 * value * (1.0 - value);
    }
    return value;
}

void main() {
    vec2 globalCoord = gl_FragCoord.xy + tileOffset;
    // Use uniform for volume size
    int volSize = volumeSize;
    float volSizeF = float(volSize);
    
    // Atlas is volSize x (volSize * volSize)
    // Pixel (x, y) maps to 3D coordinate (x, y % volSize, y / volSize)
    
    ivec2 pixelCoord = ivec2(gl_FragCoord.xy);
    
    int x = pixelCoord.x;
    int y = pixelCoord.y % volSize;
    int z = pixelCoord.y / volSize;
    
    // Bounds check
    if (x >= volSize || y >= volSize || z >= volSize) {
        fragColor = vec4(0.0);
        geoOut = vec4(0.5, 0.5, 0.5, 0.0);  // neutral normal, zero density
        return;
    }
    
    // Convert to normalized 3D coordinates in [-1, 1] world space (bounding box)
    // This matches the bounding box used in the main raymarching shader
    vec3 p = vec3(float(x), float(y), float(z)) / (volSizeF - 1.0) * 2.0 - 1.0;
    
    // Scale for noise density (same as main shader)
    vec3 scaledP = p * scale;
    
    // Linear time traversal with periodic w-axis
    // time goes 0->1, map to 0->W_PERIOD for one complete loop
    // speed multiplies time to control animation speed
    float w = time * speed * W_PERIOD;
    
    // Compute 4D FBM noise at this point with time as w
    vec4 p4d = vec4(scaledP, w);
    float noiseVal = fbm4D(p4d);

    // Compute analytical gradient using finite differences in noise space
    // Use small epsilon scaled to the noise frequency
    float eps = 0.01 / scale;
    float nx = fbm4D(vec4(scaledP + vec3(eps, 0.0, 0.0), w));
    float ny = fbm4D(vec4(scaledP + vec3(0.0, eps, 0.0), w));
    float nz = fbm4D(vec4(scaledP + vec3(0.0, 0.0, eps), w));

    // Gradient points from low to high density
    vec3 gradient = vec3(nx - noiseVal, ny - noiseVal, nz - noiseVal) / eps;

    // Normal points outward (from high to low density), encode in [0,1] range
    vec3 normal = normalize(-gradient + vec3(1e-6));

    // Output volume data based on COLOR_MODE (compile-time #define).
    if (COLOR_MODE == 0) {
        fragColor = vec4(noiseVal, noiseVal, noiseVal, 1.0);
    } else {
        // For RGB color mode, compute 3 different noise channels with offsets
        float g = fbm4D(vec4(scaledP, w) + vec4(0.0, 0.0, 0.0, 1.33));
        float b = fbm4D(vec4(scaledP, w) + vec4(0.0, 0.0, 0.0, 2.67));
        fragColor = vec4(noiseVal, g, b, 1.0);
    }
    
    // Output analytical geometry: normal.xyz encoded [0,1], density in w
    geoOut = vec4(normal * 0.5 + 0.5, noiseVal);
}
