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
    humidity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn authoredEye(t: f32) -> vec3f {
    var stepBob: f32 = 0.028 * sin(4.0 * t);
    return vec3f(0.48 * (uniforms.travel - 0.5), 1.56 + 0.38 * (uniforms.altitude - 0.5) + stepBob, 1.6 * (uniforms.approach - 0.5) - 0.231 + 9.6 * fract(uniforms.time));
}
fn aisleOffset() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.8);
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var pan: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
fn camera(t: f32) -> vec3f {
    var eye: vec3f = authoredEye(t);
    if (!rigChanged()) { return eye; }
    var drift: vec3f = aisleOffset();
    var x: f32 = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    var down: f32 = min(0.0,drift.y);
    var up: f32 = max(0.0,drift.y);
    var span: f32 = max(0.0,abs(drift.z)-9.6);
    var z: f32 = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    var lift: f32 = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3f(x,lift,z);
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y, 0.914), -(0.109 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.06 * (uniforms.travel - 0.5));
    if (!rigChanged()) { return normalize(vec3f(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3f(xz.x, yz.x, xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c, vec3f(0.0));
    var peak: f32 = max(light.r, max(light.g, light.b));
    var y: f32 = dot(light, vec3f(0.24, 0.68, 0.08));
    var hot: f32 = smoothstep(1.35, 6.2, y);
    var x: vec3f = mix(light, vec3f(y), 0.22 * hot);
    var film: vec3f = x * (x + vec3f(0.038)) / (x * (x + vec3f(0.24)) + vec3f(0.32));
    var colorGain: vec3f = light * ((peak + 0.056) / (peak * (peak + 0.27) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

// Humid drifting greenhouse pollen & fine mist motes catching warm amber lantern glow.
fn authoredMistMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var lBoost: f32 = 0.35 + 0.85 * uniforms.lanterns;
    for (var k: i32 = 0; k < 6; k++) {
        var section: f32 = floor(eye.z/3.2)+f32(k)*sign(ray.z);
        var fk: f32 = section-3.0*floor(section/3.0);
        var z: f32 = fk*3.2+1.7;
        var dist: f32 = (section*3.2+1.7-eye.z)/rigDivide(ray.z);
        if (dist <= 0.45 || dist >= depth) { continue; }
        var p: vec2f = eye.xy + ray.xy * dist;
        if (abs(p.x) > 4.8 || p.y < 0.05 || p.y > 4.2) { continue; }
        var span: f32 = 0.60 + 0.04 * z;
        var flow: vec2f = (p - vec2f(0.32 * sin(t + z * 0.6), 0.24 * cos(2.0 * t + z * 0.4))) / span + vec2f(z * 11.0, fk * 5.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id, hashCell(vec2i(cell + vec2f(7.0, 29.0))));
        var delta: vec2f = fract(flow) - vec2f(0.5) - (shift - vec2f(0.5)) * 0.53;
        delta += vec2f(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.075;
        var blur: f32 = min(0.022, 0.0038 * abs(dist - (2.2 + 12.5 * uniforms.focus)));
        var rad: f32 = (0.0020 + 0.0028 * id + 0.44 * blur + dist * 0.00072) / span;
        var r: f32 = dot(delta, delta) / sq(rad);
        var glint: f32 = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
        var fade: f32 = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth - dist);
        fade *= (1.0-smoothstep(13.0,17.5,dist))*(1.0-smoothstep(0.092,0.148,length(delta)));
        fade *= (1.0-smoothstep(4.35,4.8,abs(p.x)))*smoothstep(0.05,0.21,p.y)*(1.0-smoothstep(3.37,4.2,p.y));
        var warmZone: f32 = (1.0 - smoothstep(0.4, 3.0, length(vec2f(abs(p.x) - 2.68, p.y - 3.16))));
        var col: vec3f = mix(vec3f(0.32, 0.62, 0.85), vec3f(2.85, 1.72, 0.54) * lBoost, warmZone);
        light += col * (exp(-r) + 0.09 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 50.0);
    }
    return light * uniforms.motes * 1.10;
}

// Follow the ray through a drifting lattice. Particle centers and their soft
// edges stay inside their cells, so a grazing ray never loses a neighbor.
fn airborneMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var limit: f32 = min(17.5,depth);
    if (limit <= 0.45 || uniforms.motes <= 0.0) { return vec3f(0.0); }
    var light: vec3f = vec3f(0.0);
    var lBoost: f32 = 0.35 + 0.85 * uniforms.lanterns;
    var pitch: vec3f = vec3f(1.16,1.16,1.6);
    var wind: vec3f = vec3f(0.32*sin(t),0.24*cos(2.0*t),0.27*sin(2.0*t+0.43));
    var grid: vec3f = (eye-wind)/pitch;
    var cell: vec3f = floor(grid);
    var sense: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var spacing: vec3f = pitch/max(abs(ray),vec3f(0.0000001));
    var nextT: vec3f = (vec3f(0.5)+sense*(vec3f(0.5)-fract(grid)))*spacing;
    for (var k: i32 = 0; k < 30; k++) {
        // Wrap the identity over the same walk as the ribs and lamps.
        var ring: f32 = cell.z-6.0*floor(cell.z/6.0);
        var key: vec2f = cell.xy + ring*vec2f(41.0,83.0);
        var id: f32 = hashCell(vec2i(key));
        var shift: vec3f = vec3f(id,hashCell(vec2i(key+vec2f(7.0,29.0))),hashCell(vec2i(key+vec2f(13.0,61.0))));
        var flutter: vec3f = vec3f(sin(t*2.0+id*39.0),cos(t+id*61.0),sin(t+id*31.0));
        var rel: vec3f = (cell-grid+vec3f(0.5)+(shift-vec3f(0.5))*0.53-flutter*0.075)*pitch;
        var dist: f32 = dot(rel,ray);
        var radial: vec3f = rel-dist*ray;
        var d2: f32 = dot(radial,radial);
        if (dist > 0.45 && dist < limit && d2 < sq(0.148)) {
            var p: vec3f = eye+rel;
            var blur: f32 = min(0.022, 0.0038 * abs(dist - (2.2 + 12.5 * uniforms.focus)));
            var rad: f32 = 0.0020 + 0.0028 * id + 0.44 * blur + dist * 0.00072;
            var r: f32 = d2 / sq(rad);
            var glint: f32 = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
            var fade: f32 = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth-dist);
            fade *= (1.0-smoothstep(13.0,17.5,dist))*(1.0-smoothstep(0.092,0.148,sqrt(d2)));
            var shell: f32 = length(vec2f(p.x,max(0.0,p.y-4.1)));
            fade *= (1.0-smoothstep(4.35,4.8,shell))*smoothstep(0.05,0.21,p.y);
            fade *= 1.0-0.53*smoothstep(3.37,5.6,p.y);
            var dz: f32 = (fract(p.z/3.2)-0.5)*3.2;
            var warmZone: f32 = 1.0-smoothstep(0.4,3.0,length(vec3f(abs(p.x)-2.68,p.y-3.16,dz)));
            var col: vec3f = mix(vec3f(0.32, 0.62, 0.85), vec3f(2.85, 1.72, 0.54) * lBoost, warmZone);
            light += col * (exp(-r) + 0.09 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 50.0);
        }
        var crossing: f32 = min(nextT.x,min(nextT.y,nextT.z));
        if (crossing >= limit) { break; }
        var advance: vec3f = step(nextT,vec3f(crossing));
        cell += advance*sense;
        nextT += advance*spacing;
    }
    return light * uniforms.motes * 1.10;
}

fn mistMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var amount: f32 = vistaMotion();
    if (amount <= 0.0) { return authoredMistMotes(eye,ray,depth,t); }
    var c: vec3f = airborneMotes(eye,ray,depth,t);
    if (amount >= 1.0) { return c; }
    return mix(authoredMistMotes(eye,ray,depth,t),c,amount);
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
    var radiance: vec3f = scene.rgb + sampleGlow(uv) * 0.28;
    radiance += mistMotes(camera(t), viewRay(uv, t), scene.a, t);
    radiance *= 1.04;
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
