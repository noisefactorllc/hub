// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

// Cache the animated terrain height and dust density in separate texture channels.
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
    let cell = vec2u(vec2i(floor(p))) * vec2u(1597334677u,3812015801u);
    let next = cell + vec2u(1597334677u,3812015801u);
    var h = vec4u(cell.x,next.x,cell.x,next.x) ^ vec4u(cell.y,cell.y,next.y,next.y);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    let r = vec4f(h ^ (h >> vec4u(16u)))*2.32830643654e-10;
    var f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(r.x,r.y,f.x),mix(r.z,r.w,f.x),f.y);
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

// A single pair of neighbouring cell distances controls both the
// displaced salt lip in the height field and its glancing highlights.
fn mineral(p: vec2f) -> vec4f {
    var base: vec2f = floor(p);
    var f: vec2f = fract(p);
    var nearest: f32 = 8.0;
    var second: f32 = 8.0;
    var pore: vec2f = vec2f(0.0);
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var g: vec2f = vec2f(f32(i),f32(j));
            var cell: vec2f = base+g;
            var seed: vec2f = vec2f(hashCell(vec2i(cell+vec2f(13.0,29.0))),hashCell(vec2i(cell+vec2f(57.0,83.0))));
            var r: vec2f = f-g-vec2f(0.19)-0.62*seed;
            var d: f32 = dot(r,r);
            if (d < nearest) {
                second = nearest;
                nearest = d;
                pore = r;
            } else { second = min(second,d); }
        }
    }
    return vec4f(sqrt(nearest),sqrt(second)-sqrt(nearest),pore);
}

fn saltJoint(p: vec2f) -> f32 {
    var warp: vec2f = vec2f(noise2(p*2.77),noise2(p*7.13));
    return mineral(p*vec2f(0.504,0.604)+warp*vec2f(0.073,0.028)).y;
}

fn basin(p: vec2f) -> f32 {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var wave: f32 = sin(0.61*p.x+0.36*p.y-2.0*phase+1.6*sin(p.y*0.28+phase));
    var channel: f32 = abs(7.2*sin((p.x-1.85*sin(p.y*0.34)-0.055*p.y)*0.14));
    var heave: f32 = uniforms.upheaval*pow(0.5+0.5*wave,4.0);
    var bed: f32 = smoothstep(0.92,6.4,channel+1.9*noise2(p*0.65));
    var q: vec2f = p*vec2f(0.34,0.56);
    var ridge: f32 = strata(q+vec2f(noise2(q*1.7),0.0));
    var rock: f32 = 0.035*ridge+bed*((1.42+2.0*heave)*ridge*ridge-0.085+0.47*heave);
    var joint: f32 = saltJoint(p);
    var lip: f32 = smoothstep(0.0,0.093,joint)*(1.0-smoothstep(0.098,0.31,joint));
    var uplift: f32 = 0.064*lip-0.017*(1.0-smoothstep(0.0,0.075,joint));
    // Crags rise in ledges along an inclined bedding plane.
    var layer: f32 = 3.52*rock+0.17*p.x-0.063*p.y+0.29*noise2(p*1.34);
    var face: f32 = rock+0.087*(smoothstep(0.39,0.61,fract(layer))-fract(layer));
    var shelf: f32 = smoothstep(0.17,0.59,rock)*(0.37+0.57*noise2(p*vec2f(4.6,2.1)));
    return mix(rock,face,shelf)+uplift*(0.47+0.69*ridge)*(1.0-smoothstep(0.12,0.43,rock));
}


@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let uv = pos.xy/768.0;
    var origin: vec2f = floor(vec2f((uniforms.travel-0.5)*72.0,(uniforms.approach-0.5)*10.0)*16.0)/16.0;
    if (rigChanged()) {
        // Shift the height cache toward the look direction, snapped to the world grid.
        var lead: vec2f = 18.0*(rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0)).xz-vec2f(0.0,1.0));
        origin = floor((rigOrigin(vec3f((uniforms.travel-0.5)*72.0,1.9+3.9*uniforms.altitude,(uniforms.approach-0.5)*10.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0).xz+lead)*16.0)/16.0;
    }
    // Red stores terrain height. Green stores the drifting dust density field.
    var groundPoint: vec2f = origin+(uv-vec2f(0.5,0.0))*48.0;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var orbit: vec2f = vec2f(cos(phase),sin(phase));
    var p: vec2f = uv*vec2f(24.0,16.0)-vec2f(10.0,3.0);
    var billow: f32 = strata(p+0.35*vec2f(noise2(p*2.1+orbit*0.2),noise2(p*1.7)));
    // Cache finer shear in the same volume slice as the broad dust banks.
    var streak: vec2f = p*vec2f(1.9,5.8)+vec2f(0.73,1.37)*(billow-0.5)+orbit*0.56;
    var gust: f32 = noise2(streak)+0.44*noise2(2.47*streak+orbit);
    return vec4f(basin(groundPoint),billow,gust,1.0);
}
