// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var claySampler: sampler;
@group(0) @binding(2) var clayTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn gradeY(z: f32) -> f32 { return 0.117*z; }

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn shotEye() -> vec3f {
    var t: f32 = turnTime();
    var z: f32 = -0.041+0.79*(uniforms.approach-0.5)+0.071*sin(2.0*t);
    return vec3f(0.503+0.399*(uniforms.travel-0.5),1.213+0.371*(uniforms.altitude-0.5)+gradeY(z),z);
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    // Follow the grade between the firing chambers and the shelves.
    var slide: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.5);
    var reach: f32 = 11.75;
    if (slide.z<0.0) { reach = 15.21; }
    var dz: f32 = slide.z/sqrt(1.0+(slide.z/reach)*(slide.z/reach));
    var z: f32 = origin.z+dz;
    var under: f32 = smoothstep(0.4,2.7,-z);
    var recentre: f32 = smoothstep(0.0,2.4,abs(dz));
    var mid: f32 = mix(origin.x,-0.095+under*0.153,recentre);
    var width: f32 = 0.758+under*0.213-mid;
    if (slide.x<0.0) { width = 1.033+mid; }
    var x: f32 = mid+slide.x/sqrt(1.0+(slide.x/width)*(slide.x/width));
    var ground: f32 = gradeY(z)+0.121*(min(0.0,z)-min(0.0,origin.z))+0.113*max(0.0,z-7.5);
    var bank: f32 = smoothstep(1.3,4.7,z);
    var head: f32 = origin.y-gradeY(origin.z)+0.229*bank;
    var clearance: f32 = head-0.673-0.245*bank;
    if (slide.y>0.0) {
        var gate: f32 = min(abs(z+6.8),abs(z+16.8));
        clearance = mix(2.01,3.79,smoothstep(0.73,3.1,gate))-head;
    }
    var climb: f32 = slide.y/clearance;
    return vec3f(x,ground+head+slide.y/sqrt(1.0+climb*climb),z);
}

fn clayAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*958.999;
    return textureSampleLevel(clayTex,claySampler,(q+vec2f(0.5))/960.0,0.0);
}
fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/vec2f(1280.0,384.0);
    var q: vec2f = uv*vec2f(2.19,0.911)-vec2f(1.313,0.0);
    var t: f32 = turnTime();
    var c: vec3f = vec3f(1.117,1.491,1.731)*(1.191-0.57*q.y);
    for (var i: i32 = 0; i<4; i++) {
        var k: f32 = f32(i);
        var x: f32 = q.x+0.009*k*camera().x;
        var n: f32 = noise2(vec2f(4.711*x,43.39*k));
        var edge: f32 = 0.581-0.079*k+0.133*n+0.031*noise2(vec2f(71.1*x,k));
        var skip: f32 = sin(17.13*x+2.391*k);
        var need: f32 = 0.039*hashCell(vec2i(vec2f(floor(x*139.71),k)));
        var pine: f32 = 1.0-abs(fract(x*139.71)-0.5)*2.0;
        var h: f32 = q.y-edge-0.081*skip;
        var mist: vec4f = clayAt(vec2f(x*1.91+0.131*sin(t),q.y*9.711+0.117*cos(t))+vec2f(k*2.41));
        var fog: f32 = smoothstep(0.39,0.79,mist.x-h*3.171-0.131);
        var woods: vec3f = vec3f(0.147,0.231,0.217)*(0.71+0.67*mist.y);
        var air: vec3f = mix(vec3f(0.857,0.891,0.957),woods,0.31*k);
        c = mix(c,air,smoothstep(-0.001,0.001,need*pine-h));
        c += fog*vec3f(0.139,0.171,0.211);
    }
    return vec4f(c,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
