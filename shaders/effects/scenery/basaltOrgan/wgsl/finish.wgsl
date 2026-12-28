// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    swell: f32,
    sunlight: f32,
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

fn camera() -> vec3f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var bob: f32 = 0.09 * uniforms.swell * sin(2.0 * t + 0.5);
    return vec3f(1.05 * (uniforms.travel - 0.5), 1.56 + 0.36 * (uniforms.altitude - 0.5) + bob, 2.2 * (uniforms.approach - 0.5));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    film = turn(film, 0.018 * uniforms.swell * cos(t + 0.3));
    var yz: vec2f = turn(vec2f(film.y, 0.827), -(0.084 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.09 * (uniforms.travel - 0.5));
    return normalize(vec3f(xz.x, yz.x, xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c, vec3f(0.0));
    var peak: f32 = max(light.r, max(light.g, light.b));
    var y: f32 = dot(light, vec3f(0.24, 0.68, 0.08));
    var hot: f32 = smoothstep(1.4, 6.4, y);
    var x: vec3f = mix(light, vec3f(y), 0.22 * hot);
    var film: vec3f = x * (x + vec3f(0.036)) / (x * (x + vec3f(0.24)) + vec3f(0.32));
    var colorGain: vec3f = light * ((peak + 0.056) / (peak * (peak + 0.27) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

// One standing sheet of droplets, z along the cave, fk its number, x across.
fn spraySheet(p: vec2f, x: f32, z: f32, fk: f32, dist: f32, depth: f32, t: f32) -> vec3f {
    var span: f32 = 0.62 + 0.04 * abs(z);
    var flow: vec2f = (p - vec2f(0.45 * sin(t + z * 0.7), 0.28 * cos(2.0 * t + z))) / span + vec2f(z * 11.0, 3.7 * fk);
    var cell: vec2f = floor(flow);
    var id: f32 = hashCell(vec2i(cell));
    var shift: vec2f = vec2f(id, hashCell(vec2i(cell + vec2f(7.0, 23.0))));
    var delta: vec2f = fract(flow) - vec2f(0.5) - (shift - vec2f(0.5)) * 0.64;
    delta += vec2f(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.075;
    var blur: f32 = 0.0023 * abs(dist - (2.0 + 13.0 * uniforms.focus));
    var rad: f32 = (0.0022 + 0.0034 * id + 0.65 * blur + dist * 0.00085) / span;
    var r: f32 = dot(delta, delta) / sq(rad);
    var glint: f32 = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
    var fade: f32 = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth - dist);
    var archLit: f32 = (1.0 - smoothstep(0.4, 3.4, abs(x - 0.5))) * smoothstep(0.0, 14.0, z);
    var sunScale: f32 = 0.45 + 0.85 * uniforms.sunlight;
    var col: vec3f = mix(vec3f(0.38, 0.84, 0.80), vec3f(2.85, 2.00, 0.92) * sunScale, archLit);
    return col * (exp(-r) + 0.10 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 52.0);
}

// Sunlit coastal sea-spray droplets drifting smoothly along the cavern air current.
fn sprayMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var sense: f32 = 1.0;
    var start: f32 = 0.0;
    var weight: f32 = 1.0;
    if (rigChanged()) {
        // The sheets stay in the cave, on both sides of a turned eye.
        var at: f32 = clamp(eye.z, -9.0, 21.0) - 2.2;
        start = ceil((at + 0.45) / 3.1);
        if (ray.z < 0.0) { sense = -1.0; start = floor((at - 0.45) / 3.1); }
        weight = smoothstep(0.1, 0.3, abs(ray.z));
    }
    if (weight > 0.0) {
        for (var k: i32 = 0; k < 6; k++) {
            var fk: f32 = start + sense * f32(k);
            var z: f32 = fk * 3.1 + 2.2;
            var dist: f32 = sense * (z - eye.z) / max(0.08, abs(ray.z));
            if (dist <= 0.45 || dist >= depth) { continue; }
            var p: vec2f = eye.xy + ray.xy * dist;
            if (abs(p.x) > 4.2 || p.y < -0.1 || p.y > 5.2 || z < -9.0 || z > 21.0) { continue; }
            light += spraySheet(p, p.x, z, fk, dist, depth, t) * weight;
        }
    }
    if (weight < 1.0) {
        // Straight across the cave a second set runs along it.
        for (var k: i32 = 0; k < 4; k++) {
            var x: f32 = f32(k) * 2.1 - 3.15;
            var dist: f32 = (x - eye.x) * (2.0 * step(0.0, ray.x) - 1.0) / max(0.08, abs(ray.x));
            if (dist <= 0.45 || dist >= depth) { continue; }
            var p: vec2f = eye.zy + ray.zy * dist;
            if (p.x < -9.0 || p.x > 21.0 || p.y < -0.1 || p.y > 5.2) { continue; }
            light += spraySheet(p, x, 4.0 + x, f32(k) + 40.0, dist, depth, t) * (1.0 - weight);
        }
    }
    return light * uniforms.motes * 0.79;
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
    var q: vec2f = clamp(uv*vec2f(dims)-vec2f(0.5),vec2f(0.0),vec2f(dims)-vec2f(1.001));
    var i: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var lo: vec4f = mix(textureLoad(worldTex,i,0),textureLoad(worldTex,i+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(worldTex,i+vec2i(0,1),0),textureLoad(worldTex,i+vec2i(1),0),f.x);
    var scene: vec4f = mix(lo,hi,f.y);
    scene.a = textureLoad(worldTex,pixel,0).a;
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var radiance: vec3f = scene.rgb + sampleGlow(uv) * 0.20;
    radiance += sprayMotes(station(), gaze(uv), scene.a, t);
    radiance *= 1.02;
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
