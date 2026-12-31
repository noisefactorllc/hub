/*
 * 3D Reaction-Diffusion simulation shader (WGSL)
 * Implements Gray-Scott model in 3D with 6-neighbor Laplacian
 * Self-initializing: detects empty buffer and seeds on first frame
 */


#include "shared/hash.wgsl"
#include "shared/spawn.wgsl"

struct Uniforms {
    volumeSize: i32,
    seed: i32,
    feed: f32,
    kill: f32,
    rate1: f32,
    rate2: f32,
    speed: f32,
    weight: f32,
    iterations: i32,
    colorMode: i32,
    resetState: i32,
    layoutMode: i32,
    layoutScale: f32,
    layoutSpread: f32,
    layoutCount: i32,
    layoutRotation: f32,
    layoutOffsetX: f32,
    layoutOffsetY: f32,
    layoutOffsetZ: f32,
    layoutJitter: f32,
    density: f32,
    seedVolActive: i32,
    seedGeoActive: i32,
}
@group(0) @binding(0) var<uniform> u: Uniforms;
@group(0) @binding(1) var stateTex: texture_2d<f32>;
@group(0) @binding(2) var seedTex: texture_2d<f32>;
@group(0) @binding(3) var seedGeoTex: texture_2d<f32>;

// Helper to convert 3D voxel coords to 2D atlas texel coords with wrapping
fn atlasTexel(p: vec3<i32>, volSize: i32) -> vec2<i32> {
    // Wrap coordinates for periodic boundary
    let wrapped = vec3<i32>(
        (p.x + volSize) % volSize,
        (p.y + volSize) % volSize,
        (p.z + volSize) % volSize
    );
    return vec2<i32>(wrapped.x, wrapped.y + wrapped.z * volSize);
}

// Sample state at voxel coordinate with wrapping
fn sampleState(voxel: vec3<i32>, volSize: i32) -> vec4<f32> {
    return textureLoad(stateTex, atlasTexel(voxel, volSize), 0);
}

// Decode the source atlas at its own resolution, including smaller seed volumes.
fn seedCoord(uv: vec3f, size: i32) -> vec2i {
    let cell = min(vec3i(uv * f32(size)), vec3i(size - 1));
    return vec2i(cell.x, cell.y + cell.z * size);
}

fn seedWeight(uv: vec3f) -> f32 {
    if (u.seedVolActive != 0) {
        let sz = vec2i(textureDimensions(seedTex, 0));
        if (sz.x > 1 && sz.y == sz.x * sz.x) {
            let rgb = textureLoad(seedTex, seedCoord(uv, sz.x), 0).rgb;
            return clamp(dot(rgb, vec3f(0.299, 0.587, 0.114)), 0.0, 1.0);
        }
    }
    if (u.seedGeoActive != 0) {
        let sz = vec2i(textureDimensions(seedGeoTex, 0));
        if (sz.x > 1 && sz.y == sz.x * sz.x) {
            return clamp(textureLoad(seedGeoTex, seedCoord(uv, sz.x), 0).a, 0.0, 1.0);
        }
    }
    return 1.0;
}

fn initialDensity(voxel: vec3i, size: i32) -> f32 {
    let uv = (vec3f(voxel) + 0.5) / f32(size);
    let s = NmSpawn(u.layoutMode, u.layoutScale, u.layoutSpread, u.layoutCount, u.layoutRotation,
        vec3f(u.layoutOffsetX, u.layoutOffsetY, u.layoutOffsetZ), u.layoutJitter, nm_seed_u32(u.seed));
    var mask: f32;
    if (u.layoutMode == 13) {
        mask = seedWeight(uv);
    } else {
        mask = nm_spawn_mask_3d(uv, vec3f(1.0 / f32(size)), s);
    }
    let draw = nm_hash_to_unorm(nm_cell_hash3(voxel, nm_seed_u32(u.seed)));
    return step(1.0 - mask * (u.density * 0.01), draw);
}

// 3D Laplacian using 6-neighbor stencil
// Standard discrete Laplacian for uniform 3D grid
fn laplacian3D(voxel: vec3<i32>, volSize: i32) -> vec2<f32> {
    let center = sampleState(voxel, volSize);
    
    // 6-neighbor stencil (face-adjacent neighbors)
    let xp = sampleState(voxel + vec3<i32>(1, 0, 0), volSize);
    let xn = sampleState(voxel + vec3<i32>(-1, 0, 0), volSize);
    let yp = sampleState(voxel + vec3<i32>(0, 1, 0), volSize);
    let yn = sampleState(voxel + vec3<i32>(0, -1, 0), volSize);
    let zp = sampleState(voxel + vec3<i32>(0, 0, 1), volSize);
    let zn = sampleState(voxel + vec3<i32>(0, 0, -1), volSize);
    
    // Standard discrete 3D Laplacian: sum of neighbors - 6 * center
    // State layout: .r = B (density), .a = A (chemical)
    let neighborSum = xp.ra + xn.ra + yp.ra + yn.ra + zp.ra + zn.ra;
    let lap = neighborSum - 6.0 * center.ra;
    
    return lap;
}

@fragment
fn main(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
    let volSize = u.volumeSize;
    
    // Decode voxel position from atlas
    let pixelCoord = vec2<i32>(position.xy);
    let x = pixelCoord.x;
    let y = pixelCoord.y % volSize;
    let z = pixelCoord.y / volSize;
    let voxel = vec3<i32>(x, y, z);
    
    // Bounds check
    if (x >= volSize || y >= volSize || z >= volSize) {
        return vec4<f32>(0.0);
    }
    
    // Current state
    let state = sampleState(voxel, volSize);
    var b = state.r;  // Chemical B (density, used by render3d)
    var a = state.a;  // Chemical A (simulation state)
    
    // Self-initialization: detect empty buffer (first frame) or reset requested
    let bufferIsEmpty = (state.r == 0.0 && state.g == 0.0 && state.b == 0.0 && state.a == 0.0);
    
    if (bufferIsEmpty || u.resetState != 0) {
        return vec4f(vec3f(initialDensity(voxel, volSize)), 1.0);
    }

    // Compute Laplacian for diffusion
    let lap = laplacian3D(voxel, volSize);
    
    // Gray-Scott parameters (scaled from UI values)
    // Note: Laplacian in 3D is 6x larger than normalized form,
    // so we scale diffusion rates down by 6 to maintain stability
    let f = u.feed * 0.001;        // Feed rate
    let k = u.kill * 0.001;        // Kill rate
    let r1 = u.rate1 * 0.01 / 6.0;   // Diffusion rate A (scaled for 3D)
    let r2 = u.rate2 * 0.01 / 6.0;   // Diffusion rate B (scaled for 3D)
    // This pass is executed `iterations` times per frame (pipeline repeat).
    // Scale timestep per-iteration so "speed" behaves like a per-frame control.
    let iterF = max(1.0, f32(u.iterations));
    let s = (u.speed * 0.01) / iterF;
    
    // Gray-Scott reaction-diffusion equations
    // lap.x = Lap(B) from .r, lap.y = Lap(A) from .a
    var newA = a + (r1 * lap.y - a * b * b + f * (1.0 - a)) * s;
    var newB = b + (r2 * lap.x + a * b * b - (k + f) * b) * s;
    
    // Apply input weight blending from seedTex (inputTex3d)
    if (u.weight > 0.0) {
        let coord = atlasTexel(voxel, volSize);
        var seedVal = vec4f(0.0);
        if (all(coord < vec2i(textureDimensions(seedTex, 0)))) {
            seedVal = textureLoad(seedTex, coord, 0);
        }
        let seedLum = 0.299 * seedVal.r + 0.587 * seedVal.g + 0.114 * seedVal.b;
        // Seed influences chemical B (the visible one)
        newB = mix(newB, seedLum, u.weight * 0.01);
    }
    
    // Clamp for numerical stability
    newA = clamp(newA, 0.0, 1.0);
    newB = clamp(newB, 0.0, 1.0);

    // .r = B (density for render3d), .a = A (simulation state)
    // .rgb = visualization colors, .a = chemical A
    var outRgb: vec3<f32>;
    if (u.colorMode == 0) {
        outRgb = vec3<f32>(newB);
    } else {
        outRgb = vec3<f32>(newB, newA, 1.0 - newB);
    }

    return vec4<f32>(outRgb, newA);
}
