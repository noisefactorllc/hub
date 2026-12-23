// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rift: f32,
    sunHeight: f32,
    dust: f32,
    wind: f32,
    ash: f32,
    unfold: f32,
    upheaval: f32,
    particles: f32,
    focus: f32,
    aperture: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

// Integer avalanche keeps the same masonry and rock field on both backends.
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn strata(origin: vec2f) -> f32 {
    var p: vec2f = origin;
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    for (var i: i32 = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

// One row per distant range. The view direction along X is shared
// by all pixels in a screen column, even on a portrait canvas.
fn draw(pixel: vec2f) -> vec4f {
    var orbit: f32 = sin(6.28318530718*fract(uniforms.time));
    var eyeX: f32 = (uniforms.travel-0.5)*72.0;
    var film: f32 = (pixel.x/uniforms.resolution.x-0.5)*max(uniforms.resolution.x/uniforms.resolution.y,1.37);
    var viewX: f32 = (film-0.002*eyeX+0.09*orbit)/1.13;
    var k: f32 = floor(pixel.y);
    // Store successive quarters of the panorama in separate rows.
    // The authored shot uses only the first set of rows.
    var sector: f32 = floor(k/3.0);
    if (sector > 0.0 && !rigChanged()) { return vec4f(0.0); }
    k -= 3.0*sector;
    var x: f32 = viewX+eyeX/(165.0-32.0*k)+k*9.3;
    // For the rig, cache by azimuth so pitch and roll can share a ridge
    // without shearing it across the image. Outside the forward view,
    // bend the noise domain around the camera instead of repeating it.
    var arc: f32 = 0.0;
    if (sector > 0.0) {
        var theta: f32 = ((sector-1.0+pixel.x/uniforms.resolution.x)*0.25-0.5)*6.28318530718;
        var dir: vec2f = vec2f(sin(theta),cos(theta));
        var position: vec2f = rigOrigin(vec3f((uniforms.travel-0.5)*72.0,1.9+3.9*uniforms.altitude,(uniforms.approach-0.5)*10.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0).xz;
        var dist: f32 = 165.0-32.0*k;
        var wrap: f32 = 1.0-smoothstep(0.18,0.71,dir.y);
        var projected: f32 = dir.x/max(0.36,dir.y);
        var offset: vec2f = (position-vec2f(0.0,(uniforms.approach-0.5)*10.0))/dist;
        x = mix(projected,1.48*dir.x,wrap)+offset.x+k*9.3;
        arc = wrap*((1.0-dir.y)*1.35+offset.y);
    }
    var ridge: f32 = strata(vec2f(5.0*x,12.0+k+5.0*arc));
    var ruins: f32 = hashCell(vec2i(vec2f(floor(x*230.0),k+floor(arc*230.0))));
    var tower: f32 = pow(ruins,8.0);
    var shelf: f32 = strata(vec2f(6.3*x-0.45*k,12.1-k+6.3*arc));
    var mesa: f32 = smoothstep(0.51,0.583,shelf);
    var escarpment: f32 = 0.051*mesa*(1.0-0.3*k);
    var edge: f32 = 0.18*ridge-0.051-0.023*k+0.028*tower;
    edge += escarpment+0.036*smoothstep(0.34,0.78,shelf);
    return vec4f(x,edge,tower,shelf);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
