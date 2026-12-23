// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    steam: f32,
    minerals: f32,
    turquoise: f32,
    sunlight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var mistTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const TIER_SCALE: f32 = 3.08;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn camera() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var x: f32 = 0.62+(uniforms.drift-0.5)*2.37+0.163*sin(t*2.0);
    var y: f32 = 2.164+1.31*uniforms.altitude+0.171*cos(3.0*t);
    return vec3f(x,y,fract(uniforms.travel)*PERIOD_Z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var f: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.34);
    var pan: f32 = (uniforms.drift-0.5)*0.26-0.021+0.019*sin(2.0*t);
    var lift: f32 = -0.205+0.071*(uniforms.altitude-0.5)+0.011*cos(t);
    var aim: vec3f = normalize(vec3f(pan,lift,1.0));
    var u: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),aim));
    return normalize(0.923*aim+u*f.x+cross(aim,u)*f.y);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

fn dawn() -> vec3f { return normalize(vec3f(-0.418,0.354,1.0)); }

fn vapor(p: vec3f) -> vec2f {
    var q: vec3f = (p-vec3f(-12.8,0.0,0.0))/vec3f(0.2,0.135,0.375);
    if (q.x <= 0.0 || q.x >= 127.0 || q.y <= 0.0 || q.y >= 47.0) { return vec2f(0.0); }
    var z: i32 = i32(floor(wrapMod(q.z,64.0)));
    var base: vec2i = vec2i(q.xy)+vec2i(128*(z%8),48*(z/8));
    var f: vec3f = fract(q);
    var a: vec4f = mix(textureLoad(mistTex,base,0),textureLoad(mistTex,base+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(mistTex,base+vec2i(0,1),0),textureLoad(mistTex,base+vec2i(1,1),0),f.x);
    var c: vec4f = mix(a,b,f.y);
    return mix(c.xy,c.zw,f.z);
}

fn applySteamPlumes(eye: vec3f, ray: vec3f, depth: f32, t: f32, sunDir: vec3f, jitter: f32) -> vec4f {
    if ((ray.y > 0.32 && !rigChanged()) || depth < 2.11) { return vec4f(0.0,0.0,0.0,1.0); }
    // A ray from above meets the steam at its top.
    var entry: f32 = 0.0;
    var veil: f32 = 0.0;
    if (rigChanged() && eye.y>6.34) {
        if (ray.y>=0.0) { return vec4f(0.0,0.0,0.0,1.0); }
        entry = (eye.y-6.34)/(-ray.y);
        if (depth-entry<2.11) { return vec4f(0.0,0.0,0.0,1.0); }
        // The plumes recede with the terraces beneath them.
        let reach = 1.0+0.07*max(0.0,eye.y-4.0);
        veil = smoothstep(0.0,4.0,entry)*smoothstep(29.0*reach,47.51*reach,depth);
        if (veil>=1.0) { return vec4f(0.0,0.0,0.0,1.0); }
    }
    var stride: f32 = (min(depth-entry,28.1)-2.1)/36.0;
    var trans: f32 = 1.0;
    var glow: vec3f = vec3f(0.0);
    var scatter: f32 = 0.243+0.757*pow(sat(dot(ray,sunDir)),3.63);
    for (var i: i32 = 0; i < 36; i++) {
        var d: f32 = (f32(i)+jitter)*stride+2.1;
        var p: vec3f = eye+ray*(entry+d);
        if (p.y < 0.0 || p.y > 6.345) { break; }
        var fog: vec2f = vapor(p);
        if (fog.x < 0.004) { continue; }
        var edge: f32 = noise2(p.xy*4.71+vec2f(0.73*sin(t)+1.41*fog.x+1.17*sin(p.z*TAU/8.0),0.56*cos(t)+0.94*sin(p.z*TAU/3.0)));
        var dens: f32 = fog.x*(0.141+1.27*sq(edge))*smoothstep(3.4,7.41,d)*(1.0-smoothstep(22.0,28.1,d));
        var alpha: f32 = 1.0-exp(-1.64*uniforms.steam*dens*stride);
        var light: vec3f = vec3f(0.133,0.148,0.189)+vec3f(1.79,0.917,0.39)*(fog.y/fog.x)*scatter*(0.47+uniforms.sunlight);
        glow += light*alpha*trans;
        trans *= 1.0-alpha;
    }
    return vec4f(glow*(1.0-veil),mix(trans,1.0,veil));
}
fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(landTex,0));
    var id: vec2i = min(vec2i(uv*vec2f(size)+vec2f(0.0008)),size-vec2i(1));
    var depth: f32 = textureLoad(landTex,id,0).a;
    // Wrap the interleaved gradient in fixed point before conversion.
    // This keeps the steam jitter in phase on both renderers.
    let cell = vec2u(id) / 2u;
    let phase = cell.x*288237660u+cell.y*25070368u;
    let gradient = f32(phase >> 8u)*(1.0/16777216.0);
    let jitter = 0.21+0.58*fract(52.9829189*gradient);
    return applySteamPlumes(station(),gaze(uv),depth,TAU*fract(uniforms.time),dawn(),jitter);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
