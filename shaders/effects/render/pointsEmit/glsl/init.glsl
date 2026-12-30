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
uniform int layoutMode; // 0=Random, 1=Grid, 2=Center, 3=Ring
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
#include "shared/pointVolume.glsl"

// Outputs (MRT)
layout(location = 0) out vec4 outXYZ;
layout(location = 1) out vec4 outVel;
layout(location = 2) out vec4 outRGBA;

// Integer-based hash for cross-platform determinism
uint hash_uint(uint seed) {
    uint state = seed * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float hash(uint seed) {
    return float(hash_uint(seed)) / 4294967295.0;
}

vec2 hash2(uint seed) {
    return vec2(hash(seed), hash(seed + 1u));
}

vec3 volumePosition(uint slot, uint cycle) {
    // Decorrelate neighboring slots and stagger rebirths without moving survivors.
    uint key = hash_uint(slot ^ hash_uint(uint(seed) + 73u) ^ cycle);
    float a = hash(key);
    float b = hash(key + 1u);
    float c = hash(key + 2u);
    float t = (float(slot) + a) / float(stateSize * stateSize);
    float tau = 6.28318530718;

    if (layoutMode <= 1) {
        // Split the slot bits across the axes. Every cell has exactly one occupant.
        // GLSL ES 3.00 has no findMSB. Count the bits of the power-of-two side.
        uint bits = 0u;
        for (uint side = uint(stateSize); side > 1u; side >>= 1u) { bits += 2u; }
        uint nx = 1u << ((bits + 2u) / 3u);
        uint ny = 1u << ((bits + 1u) / 3u);
        uint nz = 1u << (bits / 3u);
        vec3 cell = vec3(float(slot % nx), float((slot / nx) % ny), float(slot / (nx * ny)));
        // Stratification keeps adjacent candidates within sensing range.
        vec3 offset = layoutMode == 1 ? vec3(0.5) : vec3(a, b, c);
        return (cell + offset) / vec3(float(nx), float(ny), float(nz)) - vec3(0.5);
    }
    if (layoutMode == 2 || layoutMode == 4) {
        // Uniform solid-angle samples and equal mass per unit volume.
        float h = a * 2.0 - 1.0;
        float r = sqrt(max(0.0, 1.0 - h * h));
        vec3 ball = vec3(r * cos(tau * b), r * sin(tau * b), h) * pow(c, 1.0 / 3.0);
        if (layoutMode == 2) { return ball * 0.09; }
        uint groupKey = hash_uint(uint(seed) * 12345u + uint(t * 5.0) * 31u);
        vec3 center = vec3(hash(groupKey), hash(groupKey + 17u), hash(groupKey + 37u)) - vec3(0.5);
        return center * 0.68 + ball * 0.14;
    }
    if (layoutMode == 3) {
        // A toroidal rim. Jitter neighboring slots to avoid angular banding at low density.
        float angle = tau * t + (hash(key + 3u) - 0.5) * 0.03;
        float tube = 0.058 * sqrt(c);
        float major = 0.356 + tube * cos(tau * b);
        return vec3(major * cos(angle), major * sin(angle), tube * sin(tau * b));
    }
    if (layoutMode == 5) {
        // A tapered helix with a fine helical strand inside the larger coil.
        float phase = tau * (3.0 * t + hash(uint(seed)));
        float radius = 0.105 + 0.29 * t;
        float twist = phase * 5.0 + (b - 0.5) * 3.0;
        float width = 0.028 * sqrt(c);
        return vec3(vec2(cos(phase), sin(phase)) * (radius + width * cos(twist)),
            (t - 0.5) * 0.86 + width * sin(twist));
    }
    return vec3(a, b, c) - vec3(0.5);
}

void main() {
    // Current coordinate in state texture
    ivec2 stateCoord = ivec2(gl_FragCoord.xy);
    vec2 uv = gl_FragCoord.xy / float(stateSize);
    
    // Agent seed for random generation - compute early for attrition check
    uint agentSeed = uint(stateCoord.x + stateCoord.y * stateSize) + uint(seed);
    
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
        needsRespawn = needsRespawn || (hash_uint(draw) >> 8u) < threshold;
        uint ticks = uint(floor(clamp(fadeOut, 0.0, 1.0) * 60.0 + 0.5));
        for (uint offset = 1u; offset < ticks; ++offset) {
            if ((hash_uint(draw + offset) >> 8u) < threshold) {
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

    uint cycle = resetState || particleDepth <= 0.0 ? 0u : uint(fract(time) * 16777216.0);
    vec2 rnd = hash2(agentSeed);
    vec3 newPos = vec3(0.0);
    if (particleDepth > 0.0) {
        vec3 p = volumePosition(agentSeed - uint(seed), cycle);
        // Weight random births by volume density without moving authored layouts.
        if (layoutMode == 0 && hasPointVolume()) {
            uint key = hash_uint(agentSeed ^ cycle ^ 0x8da6b343u);
            vec3 alt = vec3(hash(key), hash(key + 1u), hash(key + 2u));
            float a = max(0.0, pointDensity(pointVolume(p + vec3(0.5)).color));
            float b = max(0.0, pointDensity(pointVolume(alt).color));
            if (hash(key + 3u) * (a + b) < b) { p = alt - vec3(0.5); }
        }
        newPos = vec3(p.xy + 0.5, p.z * particleDepth);
    } else if (layoutMode == 0) { // Random
        newPos = vec3(rnd, 0.0);
    } else if (layoutMode == 1) { // Grid
        newPos = vec3(uv, 0.0);
    } else if (layoutMode == 2) { // Center
        newPos = vec3(0.5 + (rnd - 0.5) * 0.1, 0.0);
    } else if (layoutMode == 3) { // Ring
        float angle = rnd.x * 6.28318;
        float radius = 0.3 + rnd.y * 0.1;
        newPos = vec3(0.5 + vec2(cos(angle), sin(angle)) * radius, 0.0);
    } else if (layoutMode == 4) { // Clusters
        // 5 random cluster centers based on seed
        uint clusterSeed = uint(seed) * 12345u;
        float clusterId = floor(rnd.x * 5.0);
        uint centerSeed = clusterSeed + uint(clusterId) * 31u;
        vec2 center = vec2(hash(centerSeed), hash(centerSeed + 17u));
        // Agents spread around center with ~15% radius
        float r = hash(agentSeed + 2u) * 0.15;
        float a = hash(agentSeed + 3u) * 6.28318;
        newPos = vec3(center + vec2(cos(a), sin(a)) * r, 0.0);
        // Wrap to [0,1]
        newPos.xy = fract(newPos.xy);
    } else if (layoutMode == 5) { // Spiral
        // Archimedean spiral from center
        float t = rnd.x * 20.0;
        float r = t * 0.02;  // Spiral expands slowly
        float a = t * 6.28318;
        newPos = vec3(0.5 + vec2(cos(a), sin(a)) * r, 0.0);
        // Clamp to valid range
        newPos.xy = clamp(newPos.xy, 0.0, 1.0);
    }
    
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
    float variation = hash((agentSeed + 101u) ^ cycle) - 0.5;
    outXYZ = vec4(newPos, alive + 1.0);
    outVel = vec4(0.0, 0.0, 0.0, variation);
    outRGBA = newCol;
}
