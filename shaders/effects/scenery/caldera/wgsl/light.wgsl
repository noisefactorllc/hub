// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var densityTex: texture_2d<f32>;

// Offset the shadow probes in the same sheared coordinates as the eye.
fn slot(z: i32) -> vec2i {
    return vec2i(z % 8, z / 8) * 128;
}

fn extinction(p: vec3f) -> f32 {
    if (min(p.x, min(p.y, p.z)) < 0.0 || p.x >= 128.0 || p.y >= 128.0 || p.z >= 48.0) { return 0.0; }
    return textureLoad(densityTex, slot(i32(p.z)) + vec2i(p.xy), 0).x;
}

fn draw(pixel: vec2f) -> vec4f {
    var core: vec4f = textureLoad(densityTex, vec2i(pixel), 0);
    if (core.x < 0.002) { return vec4f(0.0); }
    var id: vec2i = vec2i(pixel) / 128;
    var p: vec3f = vec3f(pixel - 128.0 * vec2f(id), f32(id.x + 8 * id.y) + 0.5);

    var l: vec3f = vec3f(1.13, 1.371, -0.329);
    var nearDepth: f32 = extinction(p + l);
    var hull: f32 = extinction(p + 2.271 * l) + 1.38 * extinction(p + 4.76 * l);
    var sky: f32 = extinction(p + 8.17 * l) + 1.82 * extinction(p + 13.38 * l) + 2.24 * extinction(p + 21.71 * l);
    var roof: f32 = extinction(p + vec3f(1.0, 4.0, -2.84)) + extinction(p + vec3f(-3.7, 8.0, -0.131));
    var light: f32 = exp(-0.98 * nearDepth - 0.62 * hull - 0.52 * sky);
    var ambient: f32 = exp(-0.96 * roof);

    // Sample the vent side separately so the lower lips can glow in shadow.
    var under: f32 = extinction(p + vec3f(0.0, -2.15, -0.82)) + 1.15 * extinction(p + vec3f(0.95, -5.1, -1.05));
    var shadow: f32 = extinction(p + vec3f(1.15, 1.25, 0.78)) + extinction(p + vec3f(-1.15, 1.02, 0.62));
    var facing: f32 = clamp(0.32 + 0.92 * (0.55 * shadow - nearDepth), 0.0, 1.0);
    var billowCrevice: f32 = smoothstep(0.18, 0.84, core.w) * (0.28 + 0.72 * facing);

    var underOpen: f32 = exp(-3.45 * under);
    var lobeLip: f32 = smoothstep(0.78, 1.62, shadow);
    var flame: f32 = core.y * (0.004 + 0.085 * underOpen * core.z + 1.68 * exp(-4.10 * under) * lobeLip);

    var phase: f32 = 6.28318530718 * fract(uniforms.time);
    var pulse: f32 = 0.5 + 0.5 * cos(3.0 * phase - 0.121 * p.y);
    var energy: f32 = (0.42 + 0.74 * uniforms.eruption) * (0.56 + 0.92 * pulse);

    var ashShadow: vec3f = vec3f(0.011, 0.014, 0.025) * (0.34 + 0.66 * ambient);
    var ashTop: vec3f = vec3f(0.072, 0.092, 0.142) * light + vec3f(0.015, 0.022, 0.044) * ambient;
    var gas: vec3f = (ashShadow + ashTop) * (0.34 + 1.06 * billowCrevice);

    // The hottest pockets progress from ember red through amber.
    var upper: f32 = smoothstep(18.0,66.0,p.y);
    var source: f32 = 0.443+0.557*smoothstep(27.0,92.0,p.x);
    var silver: f32 = source*upper*(0.31*ambient+0.81*light)*(0.169+0.83*facing);
    gas += vec3f(0.141,0.187,0.269)*silver*(0.61+0.73*core.w);
    var heat: f32 = clamp(flame * energy * (1.0-0.716*upper), 0.0, 4.0);
    var coreT: f32 = clamp(heat * 0.46, 0.0, 1.0);
    var moltenEdge: vec3f = vec3f(1.88, 0.28, 0.018);
    var moltenMid: vec3f = vec3f(2.55, 0.68, 0.065);
    var moltenCore: vec3f = vec3f(3.10, 1.48, 0.24);
    var fireCol: vec3f = mix(moltenEdge, moltenMid, smoothstep(0.08, 0.55, coreT));
    fireCol = mix(fireCol, moltenCore, smoothstep(0.50, 0.96, coreT));
    gas += fireCol * heat * (0.68 + 0.44 * core.w);

    var flash: f32 = 0.5 + 0.5 * cos(5.0 * phase + 1.27 * sin(3.0 * phase) + 0.26);
    gas += vec3f(0.018, 0.022, 0.048) * pow(flash, 16.0) * uniforms.charge * core.z;

    var opacity: f32 = 1.0 - exp(-2.72 * core.x);
    return vec4f(gas * opacity, opacity);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
