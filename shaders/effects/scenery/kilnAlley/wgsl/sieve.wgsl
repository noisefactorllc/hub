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
@group(0) @binding(1) var latheTex: texture_2d<f32>;

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn gradeY(z: f32) -> f32 { return 0.117*z; }

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2f = floor(pixel);
    var divisions: vec2f = vec2f(64.0,46.0);
    var rear: bool = false;
    if (rigChanged()) {
        divisions.x = 32.0;
        rear = tile.x>=64.0;
        if (rear) { tile.x -= 64.0; }
    }
    var lo: vec2f = tile/divisions-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/divisions;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var k: i32 = 20*lane+j;
            var a: vec4f = textureLoad(latheTex,vec2i(0,k),0);
            var b: vec4f = textureLoad(latheTex,vec2i(1,k),0);
            var p: vec3f = a.xyz-camera();
            var r: f32 = 1.1*a.w;
            if (rear) { p.z = -p.z; }
            if (p.z< -r) { continue; }
            var n: vec2f = (p.xy+vec2f(r,b.x*1.01))*low-p.z*lo+abs(lo)*r;
            var f: vec2f = p.z*hi-(p.xy-vec2f(r,0.0))*high+abs(hi)*r;
            if (min(min(n.x,n.y),min(f.x,f.y))>=0.0) { mask = mask | (1u<<u32(j)); }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
