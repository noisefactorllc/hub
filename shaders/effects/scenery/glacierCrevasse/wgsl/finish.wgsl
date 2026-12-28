// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    subsurface: f32,
    glaze: f32,
    spindrift: f32,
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
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
fn caveCenterX(pz: f32) -> f32 {
    var a: f32 = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
fn camera(t: f32) -> vec3f {
    var bob: f32 = 0.033*sin(2.0*t+0.3);
    var z: f32 = 1.71+24.0*fract(uniforms.time)+1.85*(uniforms.approach-0.5);
    var x: f32 = caveCenterX(z)+0.83*(uniforms.travel-0.5);
    return vec3f(x,0.748+0.57*(uniforms.altitude-0.5)+bob,z+24.0);
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var z: f32 = 1.71+24.0*fract(uniforms.time)+1.85*(uniforms.approach-0.5);
    var lift: f32 = 0.25+0.073*(uniforms.altitude-0.5)+0.017*cos(2.0*t);
    var yaw: f32 = (caveCenterX(z+7.61)-caveCenterX(z))/7.61-0.087*(uniforms.travel-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.791),-lift);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.75);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    if (!rigChanged()) { return viewRay(uv,t); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5),t));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5),t),axes[0],axes[1],axes[2]);
}


fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c, vec3f(0.0));
    var peak: f32 = max(light.r, max(light.g, light.b));
    var y: f32 = dot(light, vec3f(0.24, 0.68, 0.08));
    var hot: f32 = smoothstep(1.35, 6.2, y);
    var x: vec3f = mix(light, vec3f(y), 0.20 * hot);
    var film: vec3f = x * (x + vec3f(0.036)) / (x * (x + vec3f(0.25)) + vec3f(0.32));
    var colorGain: vec3f = light * ((peak + 0.056) / (peak * (peak + 0.28) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

fn iceCrystals(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    if (abs(ray.z) < 0.00001) { return light; }
    var sAmp: f32 = 0.45 + 0.85 * uniforms.spindrift;
    for (var k: i32 = 0; k < 6; k++) {
        var line: f32 = floor(eye.z/3.0)+sign(ray.z)*f32(k);
        var fk: f32 = line-8.0*floor(line/8.0);
        var z: f32 = fk*3.0+1.87;
        var dist: f32 = (line*3.0+1.87-eye.z)/ray.z;
        if (dist <= 0.40 || dist >= depth) { continue; }
        var p: vec2f = eye.xy + ray.xy * dist;
        if (abs(p.x) > 4.6 || p.y < 0.05 || p.y > 6.2) { continue; }
        var span: f32 = 0.54 + 0.03 * z;
        var flow: vec2f = (p - vec2f(0.55 * sin(t + z * 0.6), -0.45 * cos(t + z * 0.4))) / span + vec2f(z * 11.0, fk * 5.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id, hashCell(vec2i(cell + vec2f(7.0, 29.0))));
        var delta: vec2f = fract(flow) - vec2f(0.5) - (shift - vec2f(0.5)) * 0.53;
        delta += vec2f(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.08;
        var blur: f32 = 0.0044 * abs(dist - (1.8 + 12.0 * uniforms.focus));
        var rad: f32 = (0.0020 + 0.0032 * id + 0.68 * blur + dist * 0.00080) / span;
        var r: f32 = dot(delta, delta) / sq(rad);
        var cellFade: f32 = 1.0-smoothstep(0.092,0.148,length(delta));
        var glint: f32 = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
        var fade: f32 = smoothstep(0.40, 1.6, dist) * smoothstep(0.0, 0.50, depth - dist)*(1.0-smoothstep(13.0,16.7,dist));
        fade *= smoothstep(0.05,0.31,p.y)*(1.0-smoothstep(5.7,6.2,p.y))*(1.0-smoothstep(4.15,4.6,abs(p.x)));
        var col: vec3f = mix(vec3f(0.55, 0.88, 1.05), vec3f(1.45, 1.75, 2.05), id) * sAmp;
        light += col * (exp(-r) + 0.09 * exp(-0.18 * r)) * cellFade * fade * glint / (1.0 + blur * 50.0);
    }
    return light * uniforms.motes * 1.10;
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
    radiance += iceCrystals(station(t), gaze(uv, t), scene.a, t);
    var grain: f32 = (hashCell(vec2i(vec2f(pixel))) - 0.5) * 0.006;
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
