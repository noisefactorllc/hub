#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D waveTex;
out vec4 fragColor;

vec4 waveLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(waveTex,a,0),texelFetch(waveTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(waveTex,a+ivec2(0,1),0),texelFetch(waveTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(0.527,0.807,1.0)); }
vec3 sunlight() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return sunlight().xz/sunlight().y; }
vec2 seaUV(vec2 p) {
    return (fract(p/vec2(6.0,9.0))*vec2(384.0,576.0)+vec2(1.0))/vec2(386.0,578.0);
}

vec4 waveAt(vec2 p) { return waveLinear(seaUV(p)); }

// Refract a pencil of light at each surface sample and intersect its
// neighbors with the receiver. Store their differential footprint as
// a conic. Light intensifies where a wave compresses the cross section.
vec3 landing(vec2 p, float depth) {
    vec3 wave = waveAt(p).xyz;
    wave *= vec3(0.566, 0.541, 0.541);
    vec3 n = normalize(vec3(-wave.y, 1.0, -wave.z));
    vec3 r = refract(-airSun(), n, 0.75);
    vec2 shift = depth * slopeSun() + (depth + wave.x) * r.xz / max(0.21, -r.y);
    return vec3(shift, smoothstep(0.0, 0.28, dot(airSun(), n)));
}

vec4 draw(vec2 pixel) {
    float level = floor(pixel.y / 86.0);
    vec2 p = vec2(pixel.x - 62.0 * floor(pixel.x / 62.0) - 7.0, pixel.y - 86.0 * level - 7.0) * 0.125;
    float h = 1.38 + level * 1.82;
    vec3 center = landing(p, h);
    vec2 x = vec2(0.028, 0.0);
    vec2 y = x.yx;
    vec2 a = (landing(p + x, h).xy - landing(p - x, h).xy) / 0.056 + vec2(1.0, 0.0);
    vec2 b = (landing(p + y, h).xy - landing(p - y, h).xy) / 0.056 + vec2(0.0, 1.0);
    float xx = 0.0091 + 0.217 * (a.x * a.x + b.x * b.x);
    float yy = 0.0091 + 0.217 * (a.y * a.y + b.y * b.y);
    float xy = 0.217 * (a.x * a.y + b.x * b.y);
    float det = max(0.00008, xx * yy - xy * xy);
    if (pixel.x < 62.0) { return vec4(8.0 * center.xy, center.z * 0.15915494 * inversesqrt(det), 0.0); }
    return vec4(vec3(yy, -2.0 * xy, xx) * (-0.5 / det), 1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
