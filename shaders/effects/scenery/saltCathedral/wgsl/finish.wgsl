// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    uplight: f32,
    brine: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }

fn camera(t: f32) -> vec3f {
    var bob: f32 = 0.025 * sin(2.0 * t);
    return vec3f(0.55 * (uniforms.travel - 0.5), 1.62 + 0.48 * (uniforms.altitude - 0.5) + bob, 1.8 * (uniforms.approach - 0.5));
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    var yz: vec2f = turn(vec2f(film.y, 0.741), -(0.061 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.06 * (uniforms.travel - 0.5));
    return normalize(vec3f(xz.x, yz.x, xz.y));
}

// The axes of the original shot. The program view turns about a level
// frame at its heading, the tilt stays in the film.
fn shot() -> mat3x3f {
    var a: f32 = -(0.061 - 0.03 * (uniforms.altitude - 0.5));
    var b: f32 = -0.06 * (uniforms.travel - 0.5);
    return mat3x3f(vec3f(cos(b),0.0,sin(b)),vec3f(-sin(a)*sin(b),cos(a),sin(a)*cos(b)),vec3f(-cos(a)*sin(b),-sin(a),cos(a)*cos(b)));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    if (rigChanged()) {
        var axes: mat3x3f = shot();
        eye = rigOrigin(eye,axes[0],vec3f(0.0,1.0,0.0),cross(axes[0],vec3f(0.0,1.0,0.0)),2.5);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    if (!rigChanged()) { return viewRay(uv,t); }
    var film: vec2f = rigFov() * (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    var axes: mat3x3f = shot();
    return rigDirection(normalize(axes[0]*film.x+axes[1]*film.y+axes[2]*0.741),axes[0],vec3f(0.0,1.0,0.0),cross(axes[0],vec3f(0.0,1.0,0.0)));
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c, vec3f(0.0));
    var peak: f32 = max(light.r, max(light.g, light.b));
    var y: f32 = dot(light, vec3f(0.24, 0.68, 0.08));
    var hot: f32 = smoothstep(1.35, 6.2, y);
    var x: vec3f = mix(light, vec3f(y), 0.22 * hot);
    var film: vec3f = x * (x + vec3f(0.038)) / (x * (x + vec3f(0.25)) + vec3f(0.32));
    var colorGain: vec3f = light * ((peak + 0.056) / (peak * (peak + 0.28) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

// One standing sheet of motes, z along the hall, fk its number.
fn moteSheet(p: vec2f, z: f32, fk: f32, dist: f32, depth: f32, t: f32) -> vec3f {
    var span: f32 = 0.62 + 0.035 * abs(z);
    var flow: vec2f = (p - vec2f(0.34 * sin(t + z * 0.7), 0.24 * cos(2.0 * t + z * 0.5))) / span + vec2f(z * 11.0, fk * 4.3);
    var cell: vec2f = floor(flow);
    var id: f32 = hashCell(vec2i(cell));
    var shift: vec2f = vec2f(id, hashCell(vec2i(cell + vec2f(7.0, 29.0))));
    var delta: vec2f = fract(flow) - vec2f(0.5) - (shift - vec2f(0.5)) * 0.64;
    delta += vec2f(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.075;
    var blur: f32 = min(0.018, 0.0034 * abs(dist - (2.2 + 12.0 * uniforms.focus)));
    var rad: f32 = (0.0016 + 0.0024 * id + 0.38 * blur + dist * 0.00060) / span;
    var r: f32 = dot(delta, delta) / sq(rad);
    var glint: f32 = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
    var fade: f32 = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth - dist);
    var cyanMix: f32 = smoothstep(0.4, 0.85, 0.5 + 0.5 * sin(z * 0.65 + id * 3.0));
    var uBoost: f32 = 0.45 + 0.85 * uniforms.uplight;
    var col: vec3f = mix(vec3f(2.25, 1.55, 0.85), vec3f(0.65, 1.55, 1.95), cyanMix) * uBoost;
    return col * (exp(-r) + 0.07 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 55.0);
}

// Sparkling crystalline salt dust & damp mineral mist motes illuminated by amber and cyan floor sconces.
fn saltMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var sense: f32 = 1.0;
    var start: f32 = 0.0;
    var weight: f32 = 1.0;
    if (rigChanged()) {
        // The sheets stand still in the hall, on both sides of the eye.
        var at: f32 = (clamp(eye.z, -36.0, 36.0) - 2.2) / 3.2;
        start = ceil(at);
        if (ray.z < 0.0) { sense = -1.0; start = floor(at); }
        weight = smoothstep(0.1, 0.3, abs(ray.z));
    }
    if (weight > 0.0) {
        for (var k: i32 = 0; k < 6; k++) {
            var fk: f32 = start + sense * f32(k);
            var z: f32 = fk * 3.2 + 2.2;
            var dist: f32 = sense * (z - eye.z) / max(0.08, abs(ray.z));
            if (dist <= 0.45 || dist >= depth) { continue; }
            var p: vec2f = eye.xy + ray.xy * dist;
            if (abs(p.x) > 5.2 || p.y < 0.05 || p.y > 6.6 || abs(z) > 36.0) { continue; }
            light += moteSheet(p, z, fk, dist, depth, t) * weight;
        }
    }
    if (weight < 1.0) {
        // Straight across the nave a second set runs along it.
        for (var k: i32 = 0; k < 4; k++) {
            var x: f32 = f32(k) * 2.2 - 3.3;
            var dist: f32 = (x - eye.x) * (2.0 * step(0.0, ray.x) - 1.0) / max(0.08, abs(ray.x));
            if (dist <= 0.45 || dist >= depth) { continue; }
            var p: vec2f = eye.zy + ray.zy * dist;
            if (abs(p.x) > 36.0 || p.y < 0.05 || p.y > 6.6) { continue; }
            light += moteSheet(p, 4.0 + x, f32(k) + 40.0, dist, depth, t) * (1.0 - weight);
        }
    }
    return light * uniforms.motes * 0.82;
}

fn sampleGlow(uv: vec2f) -> vec3f {
    var dims: vec2f = vec2f(textureDimensions(glowTex, 0));
    var xy: vec2f = clamp(uv * dims - vec2f(0.5), vec2f(0.0), dims - vec2f(1.001));
    var i: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var c00: vec3f = textureLoad(glowTex, i, 0).rgb;
    var c10: vec3f = textureLoad(glowTex, i + vec2i(1, 0), 0).rgb;
    var c01: vec3f = textureLoad(glowTex, i + vec2i(0, 1), 0).rgb;
    var c11: vec3f = textureLoad(glowTex, i + vec2i(1, 1), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(worldTex, 0));
    var pixel: vec2i = clamp(vec2i(uv * vec2f(dims)), vec2i(0), dims - vec2i(1));
    var scene: vec4f = textureLoad(worldTex, pixel, 0);
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var radiance: vec3f = scene.rgb + sampleGlow(uv) * 0.22;
    radiance += saltMotes(station(t), gaze(uv, t), scene.a, t);
    var grain: f32 = (hashCell(vec2i(vec2f(pixel))) - 0.5) * 0.0065;
    return vec4f(clamp(expose(radiance) + vec3f(grain), vec3f(0.0), vec3f(1.0)), 1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
