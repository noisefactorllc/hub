// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    mist: f32,
    wind: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn pathX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
}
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

fn trail(t: f32) -> vec3f {
    var z: f32 = fract(uniforms.time)*PERIOD_Z+1.46*(uniforms.approach-0.5);
    var bob: f32 = 0.026*sin(4.0*t);
    return vec3f(pathX(z)+0.63*(uniforms.travel-0.5),1.473+0.37*(uniforms.altitude-0.5)+bob,z);
}

fn groveAxes(t: f32) -> mat3x3f {
    var eye: vec3f = trail(t);
    var aim: vec3f = vec3f(pathX(eye.z+9.46),1.85+0.28*(uniforms.altitude-0.5),eye.z+9.46);
    var f: vec3f = normalize(aim-eye);
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    return mat3x3f(r,cross(f,r),f);
}

fn camera(t: f32) -> vec3f {
    var eye: vec3f = trail(t);
    if (rigChanged()) {
        let axes = groveAxes(t);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.65);
    }
    return eye;
}

fn groveFrame(t: f32) -> mat3x3f {
    let a = groveAxes(t);
    return mat3x3f(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    var aim: vec3f = vec3f(pathX(eye.z+9.46),1.85+0.28*(uniforms.altitude-0.5),eye.z+9.46);
    var f: vec3f = normalize(aim-eye);
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    if (rigChanged()) { return normalize(groveFrame(t)*vec3f(film*rigFov(),0.98)); }
    return normalize(0.98*f+r*film.x+cross(f,r)*film.y);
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

// Falling silver monsoon rain streaks & warm out-of-focus rain-mist droplets catching the stone lantern light.
fn monsoonRain(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var rAmp: f32 = 0.30 + 0.95 * uniforms.rain;
    var lBoost: f32 = 0.40 + 0.85 * uniforms.lanterns;
    var slant: f32 = 0.053 + 0.093 * uniforms.wind;
    for (var k: i32 = 0; k < 5; k++) {
        var fk: f32 = f32(k);
        var z: f32 = fk * 2.8 + 1.8;
        var dist: f32 = (z - 1.46*(uniforms.approach-0.5)) / max(0.08, ray.z);
        if (rigChanged()) {
            var across: f32 = mix(abs(ray.z),abs(ray.x),smoothstep(0.65,0.85,abs(ray.x)));
            var shift: f32 = eye.z-fract(uniforms.time)*PERIOD_Z;
            dist = (z-sign(ray.z)*shift)/max(0.08,across);
        }
        if (dist <= 0.45 || dist >= depth) { continue; }
        var p: vec2f = eye.xy + ray.xy * dist;
        if (abs(p.x) > 5.5 || p.y < 0.02 || p.y > 7.5) { continue; }
        // Diagonal falling raindrop streaks .
        var spanX: f32 = 0.24 + 0.024 * z;
        var spanY: f32 = 1.95 + 0.10 * z;
        var fall: f32 = fract(uniforms.time) * 8.0;
        var crossWind: f32 = p.x;
        if (rigChanged()) { crossWind = mix(p.x,eye.z-fract(uniforms.time)*PERIOD_Z+ray.z*dist,smoothstep(0.65,0.85,abs(ray.x))); }
        var flow: vec2f = vec2f((crossWind + p.y * slant) / spanX + fk * 7.0, (p.y / spanY) + fall + fk * 3.1);
        var cell: vec2f = floor(flow);
        var id: f32 = hash21(vec2i(floor((vec2f(cell.x, wrapMod(cell.y, 8.0) + fk * 19.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
        var f: vec2f = fract(flow) - vec2f(0.5);
        var dx: f32 = f.x - (id - 0.5) * 0.65;
        var dy: f32 = f.y;
        var blur: f32 = min(0.010, 0.0022 * abs(dist - (2.2 + 12.5 * uniforms.focus)));
        var wx: f32 = (0.00078 + 0.17 * blur) / spanX;
        var wy: f32 = 0.092 + 0.058 * id;
        var streak: f32 = exp(-sq(dx / max(0.0038, wx))) * (1.0 - smoothstep(0.0, wy, abs(dy)));
        var fade: f32 = smoothstep(0.65, 2.4, dist) * smoothstep(0.0, 0.55, depth - dist);
        var warmL: f32 = exp(-sq((abs(p.x) - 1.55) * 1.4)) * exp(-sq((p.y - 1.25) * 1.2));
        var col: vec3f = mix(vec3f(0.45, 0.58, 0.52), vec3f(1.85, 1.18, 0.45) * lBoost, warmL * 0.72);
        light += col * streak * fade * (0.22 + 0.78 * id) / (1.0 + blur * 55.0);
    }
    return light * rAmp * 0.24;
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
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var radiance: vec3f = scene.rgb + sampleGlow(uv) * 0.24;
    radiance += monsoonRain(camera(t), viewRay(uv, t), scene.a, t);
    var grain: f32 = (hash21(vec2i(floor((vec2f(pixel))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))) - 0.5) * 0.006;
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
