@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn projectPlane(plane: vec2f) -> vec3f {
    if (!rigChanged()) { return vec3f(plane, 1.0); }
    let offset = -viewMatrix[3].xyz;
    let eye = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let localRay = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
    let ray = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    let side = 2.0 * step(0.0, eye.z) - 1.0;
    let facing = -side * ray.z;
    let distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    let hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3f(hit, smoothstep(0.045, 0.18, facing));
}

const TAU: f32 = 6.28318530718;

fn rot(v: vec2f, a: f32) -> vec2f {
    return cos(a) * v + sin(a) * vec2f(-v.y, v.x);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn pulse(t: f32) -> f32 {
    return 0.5 + 0.5 * cos(t);
}

fn ridge(x: f32) -> f32 {
    var v: f32 = max(0.0, x);
    var v2: f32 = v * v;
    return v2 * v2 * v2;
}

fn pigment(tint: f32) -> vec3f {
    var dye: vec3f = vec3f(0.5) + 0.5 * cos(TAU * (vec3f(hue + tint) + vec3f(0.0, 0.67, 0.33)));
    return dye * dye + vec3f(0.016, 0.008, 0.028);
}

// Pixel footprint controls the core. The wider optical halo stays in field units.
fn neon(d: f32, width: f32, tint: f32) -> vec3f {
    var span: f32 = max(width, 0.55 * fwidth(d));
    var core: f32 = bell(d / span) * (width / span);
    var halo: f32 = bell(d / (span + 4.0 * width)) * (width / span);
    return pigment(tint) * (1.95 * core + 0.55 * glow * halo) + vec3f(0.55 * core * core);
}

// Smooth lattice field. Integer corner products stay inside exact f32 range.
fn grit(p: vec2f) -> f32 {
    var base: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var u: vec4f = vec4f(base.x) + vec4f(0.0, 1.0, 0.0, 1.0);
    var v: vec4f = vec4f(base.y) + vec4f(0.0, 0.0, 1.0, 1.0);
    u -= 251.0 * floor(u / 251.0);
    v -= 241.0 * floor(v / 241.0);
    var z: vec4f = (u + vec4f(57.0)) * (v + vec4f(83.0)) + u * u + v * v;
    z -= 257.0 * floor(z / 257.0);
    z = fract(z * z / 263.0);
    return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

fn relief(p: vec2f) -> f32 {
    var q: vec2f = vec2f(1.69 * p.x - 1.34 * p.y, 1.34 * p.x + 1.69 * p.y);
    return 0.56 * grit(p) + 0.29 * grit(q) + 0.15 * grit(5.17 * p);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let proj = projectPlane((position.xy - 0.5 * resolution) / resolution.y);
    var delta = (2.0 * position.xy - resolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * resolution.y; }
    var p: vec2f = delta / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    // Refracted light and suspended motes behind the ray.
    var veil: f32 = p.x - 0.46 * p.y + 0.21 * sin(3.7 * p.y + 2.0 * t);
    var ray: f32 = 8.0 * veil + 1.1 * sin(4.5 * veil - t) - 2.0 * t;
    var shaft: f32 = ridge(cos(ray)) + 0.49 * ridge(cos(13.0 * veil + 1.76 * sin(4.5 * veil - t) - 3.0 * t + 0.6 * sin(17.0 * veil + t)));
    var dust: vec2f = p * 3.0 + vec2f(0.34 * sin(2.0 * t + p.y), 8.0 * t / TAU);
    var tile: vec2f = floor(dust);
    var grain: vec2f = fract(vec2f(tile.x, fract(tile.y * 0.125) * 8.0) * vec2f(0.1977, 0.1643));
    grain += vec2f(dot(grain, grain.yx + vec2f(15.19)));
    var scatter: f32 = 18.0 * fract((grain.x + grain.y) * grain.y);
    var mote: vec2f = fract(dust) - vec2f(0.5) - 0.26 * sin(vec2f(scatter, 2.3 * scatter));
    var sparks: f32 = (1.0 - smoothstep(0.08, 0.237, length(mote))) * bell(length(mote) * (17.0 + 10.0 * sin(scatter))) * ridge(cos(4.0 * scatter - 2.0 * t));
    col = pigment(0.043) * (0.168 + 0.14 * shaft) * bell(1.6 * (p.y - 0.76));
    col += pigment(0.24) * (0.16 * bell(1.57 * length(p)) + (0.34 + 0.37 * 0.16f) * sparks);

    // Sun shafts spread from a moving lens on the surface of the water.
    var driftUV: vec2f = p + vec2f(0.21 * sin(t), -0.073 * cos(2.0 * t));
    var depthUV: f32 = max(0.15, 1.47 - p.y);
    var beamUV: f32 = (p.x - 0.36 + 0.28 * cos(t)) / depthUV;
    var mist: f32 = relief(3.7 * driftUV + 0.47 * vec2f(cos(t + 1.16 * p.y), sin(2.0 * t - 1.43 * p.x)));
    var shaftField: f32 = relief(vec2f(6.3 * beamUV, 9.87 + 0.89 * sin(t)));
    var lensLight: f32 = smoothstep(0.472, 0.97, shaftField + 0.25 * mist) * bell(0.63 * beamUV);
    var surface: vec2f = vec2f(4.1 * beamUV + 0.46 * cos(t), 7.24 / depthUV + 0.57 * sin(2.0 * t));
    var caustics: f32 = relief(surface + vec2f(mist, shaftField));
    var laceLight: f32 = bell(16.4 * (caustics - 0.528));
    var sunlight: vec3f = mix(pigment(0.215), vec3f(0.89, 0.95, 1.0), 0.233);
    col += sunlight * (0.09 + 1.07 * lensLight + 0.4 * mist) * bell(1.23 * depthUV);
    col += sunlight * (0.26 + 1.42 * lensLight) * laceLight * smoothstep(0.31, 1.16, p.y);
    col += pigment(0.043) * (0.26 + lensLight) * bell((mist - 0.58) * 9.2) * bell(1.8 * p.y);

    // View from above. Project travelling sand ripples through the refracted light.
    var seafloorZ: f32 = 1.47 / max(0.64,0.97 - p.y);
    var bottom: vec2f = vec2f(p.x * seafloorZ + 0.21,seafloorZ + 0.092 * sin(2.0 * t));
    var trench: f32 = length(vec2f(bottom.x + 0.46 * sin(3.01 * bottom.y - t), 0.46 * bottom.y));
    var swell: f32 = 8.1 * bottom.y + 2.0 * sin(1.73 * bottom.x + t + 1.24 * cos(1.63 * bottom.y - 2.0 * t)) + 4.0 * t;
    var sandUV: vec2f = vec2f(cos(swell), sin(swell)) + vec2f(bottom.x * 2.16, 0.34 * sin(3.77 * p.x));
    var gritSand: f32 = relief(sandUV);
    var sand: f32 = bell(2.87 * (p.y + 0.633 - 0.21 * mist));
    var furrows: f32 = smoothstep(-0.77, 0.63, sin(4.0 * swell + 3.24 * gritSand + 2.78 * bottom.x));
    var web: f32 = bell(16.7 * (relief(bottom * 4.83 + sandUV * 0.41) - 0.57));
    var dunes: vec3f = mix(pigment(0.132), pigment(0.038), furrows * 0.77) * (0.171 + 0.79 * gritSand);
    dunes += sunlight * (0.79 * web + 0.47 * lensLight + 0.36 * laceLight) * (0.33 + 0.84 * furrows);
    col = mix(col, dunes, smoothstep(-0.17, 0.72, -p.y) * (0.47 + 0.43 * sand));
    var bank: f32 = smoothstep(0.91, 1.61, trench + gritSand * 0.47 - 0.73 * p.y);
    col *= 1.0 - 0.44 * bank;

    // Successive wavefronts bend into the channel at different depths.
    // The same optical coordinate drives the filaments and their caustics.
    var inside: f32 = 0.0;
    for (var sheet: i32 = 0; sheet < 5; sheet++) {
        var z: f32 = f32(sheet) * 0.25;
        var across: f32 = p.x * (1.34 - 0.54 * z);
        var arrival: f32 = 2.0 * t - 3.12 * across - 3.5 * z + 0.76 * sin(t + 2.46 * across);
        var curl: f32 = sin(arrival) + 0.27 * sin(2.0 * arrival + 1.13 * z);
        var spread: f32 = 0.23 + 0.14 * cos(3.67 * across - 1.73 * z + t);
        var height: f32 = 0.247 + 0.147 * curl + 0.24 * cos(2.03 * across + 1.6 * z - t) - 0.41 * z;
        var offset: f32 = (p.y - height) / spread;
        var fold: f32 = offset + 0.56 * sin(1.84 * offset + 2.91 * across + 2.4 * z - t);
        var focus: f32 = ridge(cos(arrival - 0.67 * fold));
        var drift: f32 = 0.57 * sin(2.0 * t - 1.42 * fold + 3.74 * across + z);
        var warp: vec2f = vec2f(4.73 * across + 0.71 * fold - drift, 2.6 * fold + drift + z);
        var reef: f32 = grit(warp);
        var trace: f32 = fold + 0.099 * (reef - 0.5);
        var envelope: f32 = bell(1.86 * trace) * (1.0 - smoothstep(1.03, 2.31, abs(offset)));
        var row: f32 = 3.61 * trace + 0.23 * curl + 0.093 * sin(8.13 * across + 3.0 * t);
        var vein: f32 = bell(13.0 * cell(row)) * (1.0 - smoothstep(0.18, 0.52, fwidth(row)));
        var ripples: f32 = bell(12.0 * (reef - 0.56));
        var glint: f32 = ridge(cos(19.1 * across + 2.0 * t + 1.31 * trace));
        var density: f32 = envelope * (0.47 + 0.38 * reef + 0.14 * focus);
        col *= 1.0 - 0.42 * density;
        var foil: vec3f = pigment(0.128 * sin(1.67 * trace + arrival) + 0.023 * z);
        var transmitted: vec3f = sunlight * (0.11 + 1.54 * lensLight + 0.83 * focus + 0.42 * shaft);
        col += density * (foil * (0.14 + 0.53 * vein + 0.21 * ripples) + transmitted * (0.16 + 0.61 * ripples + glint * vein));
        col += neon(trace, 0.021, 0.01 + 0.126 * z) * (0.12 + 0.76 * focus) * (0.32 + 0.61 * reef);
        col += sunlight * bell(19.7 * (trace + 0.47)) * (0.07 + glint * reef);
        inside = max(inside, density * z);
    }

    // Near-field caustics refract through the troughs at a steeper angle.
    var edge: f32 = smoothstep(0.54, 1.39, abs(p.x)) * 0.34;
    var highWater: f32 = p.y + 0.89 - edge * mist + 0.18 * cos(3.74 * p.x - t + 0.5 * swell);
    var trough: f32 = 1.0 - smoothstep(-0.27, 0.43, highWater);
    var closeUV: vec2f = vec2f(bottom.x * 7.63, bottom.y * 14.21 + 0.37 * sin(t));
    var rough: f32 = relief(closeUV + vec2f(0.53 * sandUV.y, 0.52 * gritSand));
    var lace: f32 = rough + 0.12 * sin(swell + 2.0 * mist) - 0.58;
    var blur: f32 = 0.029 + 0.54 * fwidth(lace);
    var residue: f32 = bell(lace / blur) * (0.029 / blur) * (0.28 + 0.71 * furrows);
    var glass: vec3f = pigment(0.17 + 0.06 * rough) * (0.063 + 0.37 * rough * web);
    glass += sunlight * (0.41 + 0.69 * lensLight) * residue;
    col = mix(col, glass + 0.23 * col, trough * (0.92 - 0.74 * inside));

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
