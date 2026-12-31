struct Uniforms {
    particleDepth: f32,
    time: f32,
    frame: i32,
    resolution: vec2<f32>,
    seed: i32,
    stateSize: i32,
    layoutMode: i32,
    layoutScale: f32,
    layoutSpread: f32,
    layoutCount: i32,
    layoutRotation: f32,
    layoutOffsetX: f32,
    layoutOffsetY: f32,
    layoutOffsetZ: f32,
    layoutJitter: f32,
    fieldActive: f32,
    attrition: f32,
    fadeIn: f32,
    fadeOut: f32,
    resetState: u32,
    diffuseActive: f32,
};

// Bindings: uniforms at 0, then textures consecutively (no samplers for textureLoad)
@group(0) @binding(0) var<uniform> u: Uniforms;
@group(0) @binding(1) var xyzTex: texture_2d<f32>;
@group(0) @binding(2) var velTex: texture_2d<f32>;
@group(0) @binding(3) var rgbaTex: texture_2d<f32>;
@group(0) @binding(4) var inputTex: texture_2d<f32>;
@group(0) @binding(5) var diffuseTex: texture_2d<f32>;
@group(0) @binding(6) var inputTex3d: texture_2d<f32>;
@group(0) @binding(7) var heightTex: texture_2d<f32>;
#include "shared/hash.wgsl"
#include "shared/spawn.wgsl"
#include "shared/pointVolume.wgsl"

struct Outputs {
    @location(0) outXYZ: vec4<f32>,
    @location(1) outVel: vec4<f32>,
    @location(2) outRGBA: vec4<f32>,
};

// Weighted reservoir sampling on birth only. A dark or absent source
// keeps the same seeded fallback as the random layout.
fn birthPosition(slot: u32, cycle: u32) -> vec3f {
    let volume: bool = u.particleDepth > 0.0;
    let s: NmSpawn = NmSpawn(u.layoutMode, u.layoutScale, u.layoutSpread, u.layoutCount, u.layoutRotation,
        vec3f(u.layoutOffsetX, u.layoutOffsetY, u.layoutOffsetZ), u.layoutJitter, u32(u.seed));
    let total: u32 = u32(u.stateSize * u.stateSize);
    var p: vec3f = nm_spawn_birth(slot, total, s, volume, s.seed ^ cycle);
    if (!volume) { p.z = 0.5; }
    let atlas: bool = volume && hasPointVolume();
    let imageMode: bool = u.layoutMode == 13 && (u.diffuseActive > 0.5 || u.fieldActive > 0.5 || atlas);
    if (imageMode || (u.layoutMode == 0 && atlas)) {
        let key: u32 = nm_hash_uvec2(vec2u(slot, s.seed ^ cycle)) ^ 0x8da6b343u;
        var sum: f32 = 0.0;
        var probes: i32 = 16;
        if (!imageMode) {
            sum = max(0.0, pointDensity(pointVolume(p).color));
            probes = 1;
        }
        for (var i: i32 = 0; i < probes; i++) {
            let draw: u32 = nm_rand_u32(key, u32(i));
            var candidate: vec3f = nm_spawn_draw(draw);
            if (!volume) { candidate.z = 0.5; }
            var weight: f32 = 0.0;
            if (imageMode && u.diffuseActive > 0.5) {
                weight = pointDensity(textureLoad(diffuseTex, vec2i(candidate.xy * vec2f(textureDimensions(diffuseTex, 0))), 0));
            } else if (imageMode && u.fieldActive > 0.5) {
                weight = pointDensity(textureLoad(heightTex, vec2i(candidate.xy * vec2f(textureDimensions(heightTex, 0))), 0));
            } else if (atlas) {
                weight = pointDensity(pointVolume(candidate).color);
            }
            sum += max(0.0, weight);
            if (nm_rand_f32(draw, 3u) * sum < weight) { p = candidate; }
        }
    }
    return vec3f(p.xy, (p.z - 0.5) * u.particleDepth);
}

@fragment
fn main(@builtin(position) coord: vec4<f32>) -> Outputs {
    let stateCoord = vec2<i32>(coord.xy);
    let slot = u32(stateCoord.x + stateCoord.y * u.stateSize);
    let agentSeed = nm_hash_uvec2(vec2u(slot, u32(u.seed)));

    // Read previous state using textureLoad (works in non-uniform control flow)
    let pPos = textureLoad(xyzTex, stateCoord, 0);
    let pVel = textureLoad(velTex, stateCoord, 0);
    let pCol = textureLoad(rgbaTex, stateCoord, 0);
    
    var needsRespawn = u.resetState != 0u || pPos.w < 0.5;
    // Use the same slot draw for the warning and for the eventual replacement.
    // The clock runs at 60 simulation ticks per second across loop boundaries.
    var outgoing = 1.0;
    if (u.attrition > 0.0) {
        let threshold = u32(u.attrition * (16777216.0 / 100.0));
        let draw = agentSeed * 1664525u + u32(u.frame);
        needsRespawn = needsRespawn || (nm_hash_u32(draw) >> 8u) < threshold;
        let ticks = u32(floor(clamp(u.fadeOut, 0.0, 1.0) * 60.0 + 0.5));
        for (var offset = 1u; offset < ticks; offset++) {
            if ((nm_hash_u32(draw + offset) >> 8u) < threshold) {
                outgoing = smoothstep(0.0, f32(ticks), f32(offset));
                break;
            }
        }
    }
    // Ramp only replacement slots. Sample at the end of the tick to keep
    // births strictly above 1.5, even when the next tick is another birth.
    var incoming = 1.0;
    if (u.fadeIn > 0.0 && u.resetState == 0u && u.frame > 0 && (needsRespawn || pPos.w < 1.0 || pPos.w > 1.5)) {
        let previous = select(pPos.w, pPos.w - 1.0, pPos.w > 1.5);
        let coverage = select(clamp(previous * 2.0 - 1.0, 0.0, 1.0), 0.0, needsRespawn);
        // Invert the quadratic ease to advance one tick without storing age
        // in an extra surface. An earlier death can only reduce coverage.
        let edge = sqrt(0.5 * min(coverage, 1.0 - coverage));
        let phase = select(1.0 - edge, edge, coverage < 0.5);
        let next = min(1.0, phase + 1.0 / max(1.0, u.fadeIn * 60.0));
        let edgeDistance = min(next, 1.0 - next);
        let eased = 2.0 * edgeDistance * edgeDistance;
        incoming = select(1.0 - eased, eased, next < 0.5);
    }
    let alive = 0.5 + 0.5 * min(incoming, outgoing);

    if (!needsRespawn) {
        var color = pCol;
        if (u.diffuseActive < 0.5) { color = pointColor(pPos.xyz, u.particleDepth, pCol); }
        return Outputs(vec4f(pPos.xyz, alive), pVel, color);
    }

    let cycle = select(nm_hash_u32(u32(u.frame)), 0u, u.resetState != 0u || u.frame <= 0);
    let newPos = birthPosition(slot, cycle);

    // Sample color from diffuseTex when active, otherwise chained inputTex
    // Use textureLoad to avoid uniform control flow issue
    var sampledCol: vec4<f32>;
    if (u.diffuseActive > 0.5) {
        let dDims = textureDimensions(diffuseTex);
        let dCoord = clamp(vec2<i32>(newPos.xy * vec2<f32>(dDims)), vec2<i32>(0), vec2<i32>(dDims) - vec2<i32>(1));
        sampledCol = textureLoad(diffuseTex, dCoord, 0);
    } else if (hasPointVolume()) {
        sampledCol = pointVolume(pointUVW(newPos, u.particleDepth)).color;
    } else {
        let texDims = textureDimensions(inputTex);
        let texCoord = clamp(vec2i(newPos.xy * vec2f(texDims)), vec2i(0), vec2i(texDims) - vec2i(1));
        sampledCol = textureLoad(inputTex, texCoord, 0);
    }
    // Use sampled color when diffuseTex is active or chained input has content (alpha > 0), otherwise white
    let newCol = select(vec4<f32>(1.0), sampledCol, u.diffuseActive > 0.5 || hasPointVolume() || sampledCol.a > 0.0);
    
    // Adding one preserves the warning and marks a birth for the whole tick.
    let variation = nm_hash_to_unorm(nm_hash_u32((agentSeed + 101u) ^ cycle)) - 0.5;
    return Outputs(vec4f(newPos, alive + 1.0), vec4f(0.0, 0.0, 0.0, variation), newCol);
}
