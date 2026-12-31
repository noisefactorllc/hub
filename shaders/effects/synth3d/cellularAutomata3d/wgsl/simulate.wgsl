/*
 * 3D Cellular Automata simulation shader (WGSL)
 * Implements various 3D CA rules with Moore (26) or Von Neumann (6) neighborhoods
 * Self-initializing: detects empty buffer and seeds on first frame
 */


#include "shared/hash.wgsl"
#include "shared/spawn.wgsl"

struct Uniforms {
    volumeSize: i32,
    seed: i32,
    ruleIndex: i32,
    neighborMode: i32,
    speed: f32,
    density: f32,
    weight: f32,
    resetState: i32,
    colorMode: i32,
    layoutMode: i32,
    layoutScale: f32,
    layoutSpread: f32,
    layoutCount: i32,
    layoutRotation: f32,
    layoutOffsetX: f32,
    layoutOffsetY: f32,
    layoutOffsetZ: f32,
    layoutJitter: f32,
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

// The state keeps alive in red and age in green. render3d reads density from
// red and shades with the RGB color unless it is gray, so mono writes alive to
// every channel, and age keeps the age in green and shades young cells red and
// older cells toward yellow.
fn packState(alive: f32, age: f32) -> vec4<f32> {
    if (u.colorMode == 1) {
        return vec4<f32>(alive, age, 0.0, 1.0);
    }
    return vec4<f32>(alive, alive, alive, 1.0);
}

// Count alive neighbors using Moore neighborhood (26 neighbors)
fn countMooreNeighbors(voxel: vec3<i32>, volSize: i32) -> i32 {
    var count: i32 = 0;
    for (var dz: i32 = -1; dz <= 1; dz = dz + 1) {
        for (var dy: i32 = -1; dy <= 1; dy = dy + 1) {
            for (var dx: i32 = -1; dx <= 1; dx = dx + 1) {
                if (dx == 0 && dy == 0 && dz == 0) { continue; }
                let neighbor = sampleState(voxel + vec3<i32>(dx, dy, dz), volSize);
                if (neighbor.r > 0.5) { count = count + 1; }
            }
        }
    }
    return count;
}

// Count alive neighbors using Von Neumann neighborhood (6 neighbors)
fn countVonNeumannNeighbors(voxel: vec3<i32>, volSize: i32) -> i32 {
    var count: i32 = 0;
    let xp = sampleState(voxel + vec3<i32>(1, 0, 0), volSize);
    let xn = sampleState(voxel + vec3<i32>(-1, 0, 0), volSize);
    let yp = sampleState(voxel + vec3<i32>(0, 1, 0), volSize);
    let yn = sampleState(voxel + vec3<i32>(0, -1, 0), volSize);
    let zp = sampleState(voxel + vec3<i32>(0, 0, 1), volSize);
    let zn = sampleState(voxel + vec3<i32>(0, 0, -1), volSize);
    
    if (xp.r > 0.5) { count = count + 1; }
    if (xn.r > 0.5) { count = count + 1; }
    if (yp.r > 0.5) { count = count + 1; }
    if (yn.r > 0.5) { count = count + 1; }
    if (zp.r > 0.5) { count = count + 1; }
    if (zn.r > 0.5) { count = count + 1; }
    
    return count;
}

// Check if cell should be born
fn shouldBeBorn(n: i32, rule: i32) -> bool {
    if (rule == 0) { return n == 4; }                                   // 445M
    if (rule == 1) { return n >= 6 && n <= 8; }                         // 678 678
    if (rule == 2) { return n >= 9; }                                   // Amoeba
    if (rule == 3) { return n == 4 || n == 6 || n == 8 || n == 9; }     // Builder1
    if (rule == 4) { return n == 3; }                                   // Builder2 (3D Life)
    if (rule == 5) { return n >= 13; }                                  // Clouds
    if (rule == 6) { return n == 1 || n == 3; }                         // Crystal
    if (rule == 7) { return (n >= 5 && n <= 7) || n == 12; }            // Diamoeba
    if (rule == 8) { return n >= 4 && n <= 7; }                         // Pyroclastic
    if (rule == 9) { return n == 4; }                                   // Slow Decay
    if (rule == 10) { return n >= 5 && n <= 8; }                        // Spikey
    return false;
}

// Check if cell should survive
fn shouldSurvive(n: i32, rule: i32) -> bool {
    if (rule == 0) { return n == 4; }                                    // 445M
    if (rule == 1) { return n >= 6 && n <= 8; }                          // 678 678
    if (rule == 2) { return (n >= 5 && n <= 7) || n == 12 || n == 13 || n == 15; }  // Amoeba
    if (rule == 3) { return (n >= 3 && n <= 6) || n == 9; }              // Builder1
    if (rule == 4) { return n == 2 || n == 3; }                          // Builder2 (3D Life)
    if (rule == 5) { return n >= 13; }                                   // Clouds
    if (rule == 6) { return n == 1 || n == 2 || n == 4; }                // Crystal
    if (rule == 7) { return n >= 5 && n <= 8; }                          // Diamoeba
    if (rule == 8) { return n >= 6 && n <= 8; }                          // Pyroclastic
    if (rule == 9) { return n == 3 || n == 4; }                          // Slow Decay
    if (rule == 10) { return n == 5 || n == 6 || n == 9; }               // Spikey
    return false;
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
    var alive = state.r;
    var age = state.g;
    
    // Self-initialization or reset: detect empty buffer (first frame) or reset button
    let bufferIsEmpty = (state.r == 0.0 && state.g == 0.0 && state.b == 0.0 && state.a == 0.0);
    
    if (bufferIsEmpty || u.resetState != 0) {
        return packState(initialDensity(voxel, volSize), 0.0);
    }

    // Count neighbors based on neighborhood mode
    var neighbors: i32;
    if (u.neighborMode == 0) {
        neighbors = countMooreNeighbors(voxel, volSize);
    } else {
        neighbors = countVonNeumannNeighbors(voxel, volSize);
    }
    
    // Apply CA rules
    var newAlive: f32 = 0.0;
    var newAge: f32 = age;
    
    if (alive > 0.5) {
        // Cell is alive - check survival
        if (shouldSurvive(neighbors, u.ruleIndex)) {
            newAlive = 1.0;
            newAge = min(age + 0.01, 1.0);  // Age increases while alive
        } else {
            newAlive = 0.0;
            newAge = 0.0;
        }
    } else {
        // Cell is dead - check birth
        if (shouldBeBorn(neighbors, u.ruleIndex)) {
            newAlive = 1.0;
            newAge = 0.0;
        } else {
            newAlive = 0.0;
            newAge = 0.0;
        }
    }
    
    // Speed control - interpolate between states
    let animSpeed = u.speed * 0.01;
    var finalAlive = mix(alive, newAlive, animSpeed);
    let finalAge = mix(age, newAge, animSpeed);
    
    // Apply input weight blending from seedTex (inputTex3d)
    if (u.weight > 0.0) {
        let coord = atlasTexel(voxel, volSize);
        var seedVal = vec4f(0.0);
        if (all(coord < vec2i(textureDimensions(seedTex, 0)))) {
            seedVal = textureLoad(seedTex, coord, 0);
        }
        let seedLum = 0.299 * seedVal.r + 0.587 * seedVal.g + 0.114 * seedVal.b;
        finalAlive = mix(finalAlive, seedLum, u.weight * 0.01);
    }
    
    return packState(finalAlive, finalAge);
}
