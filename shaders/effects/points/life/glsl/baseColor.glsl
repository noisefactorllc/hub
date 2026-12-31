#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

#include "shared/hash.glsl"
#include "shared/spawn.glsl"

uniform sampler2D xyzTex;
uniform sampler2D rgbaTex;
uniform sampler2D baseColorTex;
uniform sampler2D dataTex;
uniform sampler2D diffuseTex;
uniform float diffuseActive;
uniform float particleDepth;
uniform int typeCount;
uniform int speciesLayout;
uniform float speciesRotation;
uniform int seed;

layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 outData;

// Classify before force evaluation. A neighbor sees exactly the same type
// on the birth tick, without repeating the spatial search for each pair.
int birthType(uint slot, vec3 pos) {
    uint key = uint(seed);
    if (speciesLayout == 0 || (speciesLayout == 13 && diffuseActive < 0.5)) {
        return int(nm_hash_uvec2(uvec2(slot, key)) % uint(typeCount));
    }
    vec3 p = vec3(nm_spawn_rotate(pos.xy - 0.5, -speciesRotation), 0.0);
    if (particleDepth > 0.0) { p.z = pos.z / particleDepth; }

    float phase = nm_rand_f32(key, 0u);
    float t;
    if (speciesLayout == 1) {
        t = fract(2.0 * p.x + phase);
    } else if (speciesLayout == 2) {
        t = fract(2.0 * length(p) + phase);
    } else if (speciesLayout == 3) {
        float theta = dot(p.xy, p.xy) > 0.0 ? atan(p.y, p.x) : 0.0;
        t = fract(theta / NM_SPAWN_TAU + phase);
    } else if (speciesLayout == 4) {
        int nearest = 0;
        float best = 1e10;
        for (int i = 0; i < typeCount; ++i) {
            uint group = nm_hash_uvec2(uvec2(uint(i), key));
            vec3 center = nm_spawn_draw(group) - 0.5;
            if (particleDepth <= 0.0) { center.z = 0.0; }
            vec3 delta = p - center;
            float d = dot(delta, delta);
            if (d < best) { best = d; nearest = i; }
        }
        return nearest;
    } else if (speciesLayout == 5) {
        vec3 tile = floor((p + 0.5) * float(2 * typeCount) + phase);
        if (particleDepth <= 0.0) { tile.z = 0.0; }
        return (int(tile.x + tile.y + tile.z) + 4 * typeCount) % typeCount;
    } else if (speciesLayout == 13) {
        ivec2 size = textureSize(diffuseTex, 0);
        ivec2 pixel = clamp(ivec2((p.xy + 0.5) * vec2(size)), ivec2(0), size - 1);
        vec4 color = texelFetch(diffuseTex, pixel, 0);
        t = dot(color.rgb, vec3(0.2126, 0.7152, 0.0722)) * color.a;
    } else {
        t = p.x + 0.5;
    }
    return min(typeCount - 1, int(clamp(t, 0.0, 1.0) * float(typeCount)));
}

void main() {
    ivec2 coord = ivec2(gl_FragCoord.xy);
    vec4 xyz = texelFetch(xyzTex, coord, 0);
    if (xyz.w < 0.5) {
        fragColor = vec4(0.0);
        outData = vec4(0.0);
        return;
    }
    vec4 base = texelFetch(baseColorTex, coord, 0);
    if (xyz.w > 1.5 || base.a == 0.0) { base = texelFetch(rgbaTex, coord, 0); }
    fragColor = vec4(base.rgb, max(base.a, 1.0 / 255.0));

    vec4 data = texelFetch(dataTex, coord, 0);
    if (xyz.w > 1.5 || data.y == 0.0) {
        uint slot = uint(coord.x + coord.y * textureSize(xyzTex, 0).x);
        data = vec4(float(birthType(slot, xyz.xyz)), 0.0, 0.0, 0.0);
    }
    outData = data;
}
