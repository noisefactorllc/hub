#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
uniform sampler2D densityTex;
out vec4 fragColor;

// Offset the shadow probes in the same sheared coordinates as the eye.
ivec2 slot(int z) {
    return ivec2(z % 8, z / 8) * 128;
}

float extinction(vec3 p) {
    if (min(p.x, min(p.y, p.z)) < 0.0 || p.x >= 128.0 || p.y >= 128.0 || p.z >= 48.0) { return 0.0; }
    return texelFetch(densityTex, slot(int(p.z)) + ivec2(p.xy), 0).x;
}

vec4 draw(vec2 pixel) {
    vec4 core = texelFetch(densityTex, ivec2(pixel), 0);
    if (core.x < 0.002) { return vec4(0.0); }
    ivec2 id = ivec2(pixel) / 128;
    vec3 p = vec3(pixel - 128.0 * vec2(id), float(id.x + 8 * id.y) + 0.5);

    vec3 l = vec3(1.13, 1.371, -0.329);
    float nearDepth = extinction(p + l);
    float hull = extinction(p + 2.271 * l) + 1.38 * extinction(p + 4.76 * l);
    float sky = extinction(p + 8.17 * l) + 1.82 * extinction(p + 13.38 * l) + 2.24 * extinction(p + 21.71 * l);
    float roof = extinction(p + vec3(1.0, 4.0, -2.84)) + extinction(p + vec3(-3.7, 8.0, -0.131));
    float light = exp(-0.98 * nearDepth - 0.62 * hull - 0.52 * sky);
    float ambient = exp(-0.96 * roof);

    // Sample the vent side separately so the lower lips can glow in shadow.
    float under = extinction(p + vec3(0.0, -2.15, -0.82)) + 1.15 * extinction(p + vec3(0.95, -5.1, -1.05));
    float shadow = extinction(p + vec3(1.15, 1.25, 0.78)) + extinction(p + vec3(-1.15, 1.02, 0.62));
    float facing = clamp(0.32 + 0.92 * (0.55 * shadow - nearDepth), 0.0, 1.0);
    float billowCrevice = smoothstep(0.18, 0.84, core.w) * (0.28 + 0.72 * facing);

    float underOpen = exp(-3.45 * under);
    float lobeLip = smoothstep(0.78, 1.62, shadow);
    float flame = core.y * (0.004 + 0.085 * underOpen * core.z + 1.68 * exp(-4.10 * under) * lobeLip);

    float phase = 6.28318530718 * fract(time);
    float pulse = 0.5 + 0.5 * cos(3.0 * phase - 0.121 * p.y);
    float energy = (0.42 + 0.74 * eruption) * (0.56 + 0.92 * pulse);

    vec3 ashShadow = vec3(0.011, 0.014, 0.025) * (0.34 + 0.66 * ambient);
    vec3 ashTop = vec3(0.072, 0.092, 0.142) * light + vec3(0.015, 0.022, 0.044) * ambient;
    vec3 gas = (ashShadow + ashTop) * (0.34 + 1.06 * billowCrevice);

    // The hottest pockets progress from ember red through amber.
    float upper = smoothstep(18.0,66.0,p.y);
    float source = 0.443+0.557*smoothstep(27.0,92.0,p.x);
    float silver = source*upper*(0.31*ambient+0.81*light)*(0.169+0.83*facing);
    gas += vec3(0.141,0.187,0.269)*silver*(0.61+0.73*core.w);
    float heat = clamp(flame * energy * (1.0-0.716*upper), 0.0, 4.0);
    float coreT = clamp(heat * 0.46, 0.0, 1.0);
    vec3 moltenEdge = vec3(1.88, 0.28, 0.018);
    vec3 moltenMid = vec3(2.55, 0.68, 0.065);
    vec3 moltenCore = vec3(3.10, 1.48, 0.24);
    vec3 fireCol = mix(moltenEdge, moltenMid, smoothstep(0.08, 0.55, coreT));
    fireCol = mix(fireCol, moltenCore, smoothstep(0.50, 0.96, coreT));
    gas += fireCol * heat * (0.68 + 0.44 * core.w);

    float flash = 0.5 + 0.5 * cos(5.0 * phase + 1.27 * sin(3.0 * phase) + 0.26);
    gas += vec3(0.018, 0.022, 0.048) * pow(flash, 16.0) * charge * core.z;

    float opacity = 1.0 - exp(-2.72 * core.x);
    return vec4(gas * opacity, opacity);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
