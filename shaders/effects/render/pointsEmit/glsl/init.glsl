#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform float particleDepth;

// Standard uniforms
uniform float time;
uniform int frame;
uniform vec2 resolution;
uniform int seed;

// Effect parameters
uniform int stateSize;
uniform int layoutMode;
uniform float layoutScale;
uniform float layoutSpread;
uniform int layoutCount;
uniform float layoutRotation;
uniform float layoutOffsetX;
uniform float layoutOffsetY;
uniform float layoutOffsetZ;
uniform float layoutJitter;
uniform float fieldActive;
uniform float attrition; // Percent per simulation tick
uniform float fadeIn;
uniform float fadeOut;
uniform bool resetState; // Force all agents to respawn
uniform float diffuseActive;

// Inputs
uniform sampler2D xyzTex;
uniform sampler2D velTex;
uniform sampler2D rgbaTex;
uniform sampler2D inputTex;  // Chained input for coloring agents
uniform sampler2D diffuseTex;
uniform sampler2D inputTex3d;
uniform sampler2D heightTex;
#include "shared/hash.glsl"
#include "shared/spawn.glsl"
#include "shared/pointVolume.glsl"

// Outputs (MRT)
layout(location = 0) out vec4 outXYZ;
layout(location = 1) out vec4 outVel;
layout(location = 2) out vec4 outRGBA;

// Weighted reservoir sampling on birth only. A dark or absent source
// keeps the same seeded fallback as the random layout.
vec3 birthPosition(uint slot, uint cycle) {
    bool volume = particleDepth > 0.0;
    NmSpawn s = NmSpawn(layoutMode, layoutScale, layoutSpread, layoutCount, layoutRotation,
        vec3(layoutOffsetX, layoutOffsetY, layoutOffsetZ), layoutJitter, uint(seed));
    uint total = uint(stateSize * stateSize);
    vec3 p = nm_spawn_birth(slot, total, s, volume, s.seed ^ cycle);
    if (!volume) { p.z = 0.5; }
    bool atlas = volume && hasPointVolume();
    bool imageMode = layoutMode == 13 && (diffuseActive > 0.5 || fieldActive > 0.5 || atlas);
    if (imageMode || (layoutMode == 0 && atlas)) {
        uint key = nm_hash_uvec2(uvec2(slot, s.seed ^ cycle)) ^ 0x8da6b343u;
        float sum = 0.0;
        int probes = 16;
        if (!imageMode) {
            sum = max(0.0, pointDensity(pointVolume(p).color));
            probes = 1;
        }
        for (int i = 0; i < probes; i++) {
            uint draw = nm_rand_u32(key, uint(i));
            vec3 candidate = nm_spawn_draw(draw);
            if (!volume) { candidate.z = 0.5; }
            float weight = 0.0;
            if (imageMode && diffuseActive > 0.5) {
                weight = pointDensity(texelFetch(diffuseTex, ivec2(candidate.xy * vec2(textureSize(diffuseTex, 0))), 0));
            } else if (imageMode && fieldActive > 0.5) {
                weight = pointDensity(texelFetch(heightTex, ivec2(candidate.xy * vec2(textureSize(heightTex, 0))), 0));
            } else if (atlas) {
                weight = pointDensity(pointVolume(candidate).color);
            }
            sum += max(0.0, weight);
            if (nm_rand_f32(draw, 3u) * sum < weight) { p = candidate; }
        }
    }
    return vec3(p.xy, (p.z - 0.5) * particleDepth);
}

void main() {
    // Current coordinate in state texture
    ivec2 stateCoord = ivec2(gl_FragCoord.xy);
    uint slot = uint(stateCoord.x + stateCoord.y * stateSize);
    uint agentSeed = nm_hash_uvec2(uvec2(slot, uint(seed)));

    // Read previous state using texelFetch for pixel parity with WGSL
    vec4 pPos = texelFetch(xyzTex, stateCoord, 0);
    vec4 pVel = texelFetch(velTex, stateCoord, 0);
    vec4 pCol = texelFetch(rgbaTex, stateCoord, 0);
    
    bool needsRespawn = resetState || pPos.w < 0.5;
    // Use the same slot draw for the warning and for the eventual replacement.
    // The clock runs at 60 simulation ticks per second across loop boundaries.
    float outgoing = 1.0;
    if (attrition > 0.0) {
        uint threshold = uint(attrition * (16777216.0 / 100.0));
        uint draw = agentSeed * 1664525u + uint(frame);
        needsRespawn = needsRespawn || (nm_hash_u32(draw) >> 8u) < threshold;
        uint ticks = uint(floor(clamp(fadeOut, 0.0, 1.0) * 60.0 + 0.5));
        for (uint offset = 1u; offset < ticks; ++offset) {
            if ((nm_hash_u32(draw + offset) >> 8u) < threshold) {
                outgoing = smoothstep(0.0, float(ticks), float(offset));
                break;
            }
        }
    }
    // Ramp only replacement slots. Sample at the end of the tick to keep
    // births strictly above 1.5, even when the next tick is another birth.
    float incoming = 1.0;
    if (fadeIn > 0.0 && !resetState && frame > 0 && (needsRespawn || pPos.w < 1.0 || pPos.w > 1.5)) {
        float previous = pPos.w > 1.5 ? pPos.w - 1.0 : pPos.w;
        float coverage = needsRespawn ? 0.0 : clamp(previous * 2.0 - 1.0, 0.0, 1.0);
        // Invert the quadratic ease to advance one tick without storing age
        // in an extra surface. An earlier death can only reduce coverage.
        float edge = sqrt(0.5 * min(coverage, 1.0 - coverage));
        float phase = coverage < 0.5 ? edge : 1.0 - edge;
        float next = min(1.0, phase + 1.0 / max(1.0, fadeIn * 60.0));
        float edgeDistance = min(next, 1.0 - next);
        float eased = 2.0 * edgeDistance * edgeDistance;
        incoming = next < 0.5 ? eased : 1.0 - eased;
    }
    float alive = 0.5 + 0.5 * min(incoming, outgoing);

    if (!needsRespawn) {
        outXYZ = vec4(pPos.xyz, alive);
        outVel = pVel;
        outRGBA = diffuseActive > 0.5 ? pCol : pointColor(pPos.xyz, particleDepth, pCol);
        return;
    }

    uint cycle = resetState || frame <= 0 ? 0u : nm_hash_u32(uint(frame));
    vec3 newPos = birthPosition(slot, cycle);

    // Sample color from diffuseTex when active, otherwise chained inputTex
    // Use texelFetch to avoid uniform control flow issue
    vec4 sampledCol;
    if (diffuseActive > 0.5) {
        ivec2 dDims = textureSize(diffuseTex, 0);
        ivec2 dCoord = clamp(ivec2(newPos.xy * vec2(dDims)), ivec2(0), dDims - 1);
        sampledCol = texelFetch(diffuseTex, dCoord, 0);
    } else if (hasPointVolume()) {
        sampledCol = pointVolume(pointUVW(newPos, particleDepth)).color;
    } else {
        ivec2 texDims = textureSize(inputTex, 0);
        ivec2 texCoord = clamp(ivec2(newPos.xy * vec2(texDims)), ivec2(0), texDims - 1);
        sampledCol = texelFetch(inputTex, texCoord, 0);
    }
    // Use sampled color when diffuseTex is active or chained input has content (alpha > 0), otherwise white
    vec4 newCol = (diffuseActive > 0.5 || hasPointVolume() || sampledCol.a > 0.0) ? sampledCol : vec4(1.0);
    
    // Adding one preserves the warning and marks a birth for the whole tick.
    float variation = nm_hash_to_unorm(nm_hash_u32((agentSeed + 101u) ^ cycle)) - 0.5;
    outXYZ = vec4(newPos, alive + 1.0);
    outVel = vec4(0.0, 0.0, 0.0, variation);
    outRGBA = newCol;
}
