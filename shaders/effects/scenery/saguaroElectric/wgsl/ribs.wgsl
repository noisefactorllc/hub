// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    lightning: f32,
    rain: f32,
    spines: f32,
    wind: f32,
    blossoms: f32,
    petals: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = tau();
    var x: f32 = 1.61*(uniforms.travel-0.5)+0.067*sin(2.0*t);
    var z: f32 = 1.88*(uniforms.approach-0.5)+0.118*cos(3.0*t);
    return vec3f(x,0.653+1.52*uniforms.altitude+0.027*sin(3.0*t),z);
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
fn heading() -> vec3f {
    var angle: f32 = 0.19*(uniforms.travel-0.5)-0.026*sin(tau());
    return vec3f(-sin(angle),0.0,cos(angle));
}
fn steer(ray: vec3f) -> vec3f {
    var h: vec3f = heading();
    return rigDirection(ray,vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h);
}
fn station() -> vec3f {
    var h: vec3f = heading();
    return rigOrigin(camera(),vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h,5.0);
}
// Widen the far end of the fan for panoramic lenses.
fn fanSlope() -> f32 {
    return 0.0042+0.00284*max(0.0,uniforms.resolution.x/uniforms.resolution.y*rigFov()-1.86);
}
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The bed is a logarithmic fan. Rotate its axes under the eye,
// but sample relief and moisture at their world positions.
fn terrainAxis() -> vec2f {
    var f: vec3f = steer(vec3f(0.0,0.0,1.0));
    var u: vec3f = steer(vec3f(0.0,1.0,0.0));
    var h: vec2f = f.xz-f.y*u.xz;
    if (dot(h,h)<0.000001) { return vec2f(0.0,1.0); }
    return normalize(h);
}
fn reach() -> f32 {
    return 1.0+max(station().y-4.0,0.0)*0.125;
}
fn fanCenter() -> vec2f {
    var down: f32 = -steer(vec3f(0.0,0.0,1.0)).y;
    var setback: f32 = smoothstep(0.46,0.92,down)*max(0.0,station().y)*1.22*rigFov()/reach();
    return camera().xz+vec2f(0.0,setback);
}
fn inFan(v: vec2f) -> vec2f {
    var h: vec2f = terrainAxis();
    return vec2f(dot(v,vec2f(h.y,-h.x)),dot(v,h));
}
fn fanPoint(p: vec2f) -> vec2f {
    return fanCenter()+inFan(p-station().xz)/reach();
}
fn worldPoint(q: vec2f) -> vec2f {
    var h: vec2f = terrainAxis();
    var v: vec2f = (q-fanCenter())*reach();
    return station().xz+v.x*vec2f(h.y,-h.x)+v.y*h;
}
fn valley(z: f32) -> f32 {
    var u: f32 = abs(z+1.4);
    if (u<1.0) { return 0.5*(u*u+1.0)-1.4; }
    return u-1.4;
}

fn bedSample(p: vec2f) -> vec4f {
    var g: vec2f = vec2f(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
    g = clamp(g,vec2f(0.0),vec2f(638.99,638.99));
    var a: vec2i = vec2i(floor(g));
    var f: vec2f = fract(g);
    var lo: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}
fn silt(p: vec2f) -> vec4f {
    if (!rigChanged()) { return bedSample(p); }
    var q: vec2f = fanPoint(p);
    q.y = max(-1.5,q.y);
    var field: vec4f = bedSample(q);
    field.x *= reach();
    return field;
}

// Join the column and its upturned arms with overlapping capsules.
// Store the local arc length so the ribs wrap around the elbow.
fn elbow(f: f32, branch: vec3f, side: vec3f, up: vec3f, len: f32, rise: f32) -> vec3f {
    var a: f32 = 1.5707963*min(1.0,f);
    return branch+side*len*sin(a)+up*(0.713*len*(1.0-cos(a))+rise*max(0.0,f-1.0));
}
fn plantPart(pixel: vec2f, reverseSide: bool) -> vec4f {
    var n: i32 = i32(floor(pixel.y));
    var group: i32 = n/16;
    var j: i32 = n%16;
    var g: f32 = f32(group);
    var r: f32 = hashCell(vec2i(vec2f(g,8.0)));
    var s: f32 = hashCell(vec2i(vec2f(g,9.0)));
    var c: f32 = hashCell(vec2i(vec2f(g,21.0)));
    var signX: f32 = 1.0-4.0*fract(g*0.5);
    var z: f32 = 15.41+48.0*s;
    var x: f32 = signX*(0.081+0.94*r)*z;
    var height: f32 = 1.033+3.11*c;
    var thick: f32 = (0.031+0.022*r)*height;
    if (group == 0) { x = -4.041; z = 5.53; height = 5.785; thick = 0.311; }
    if (group == 1) { x = 5.51; z = 7.32; height = 4.099; thick = 0.219; }
    if (group == 2) { x = -5.676; z = 12.331; height = 4.106; thick = 0.193; }
    if (group > 2 && z < 14.0 && abs(x) < 2.68) { x += 4.0*signX; }
    var foot: vec2f = vec2f(x,z);
    if (reverseSide) { foot = vec2f(-x,-2.8-z); }
    var y: f32 = silt(foot).x-0.127;
    var root: vec3f = vec3f(x,y,z);
    var up: vec3f = normalize(vec3f((s-0.5)*0.139,1.0,(r-0.5)*0.095));
    var a: vec3f = root;
    var b: vec3f = a+height*up;
    var radius: f32 = thick;
    var lengthA: f32 = 0.0;
    if (j > 0) {
        var k: f32 = f32((j-1)/5);
        var slot: f32 = f32((j-1)%5);
        var id: f32 = hashCell(vec2i(vec2f(g,k+35.0)));
        var f: f32 = hashCell(vec2i(vec2f(g,k+58.0)));
        var theta: f32 = 0.313+2.553*k+2.17*s+0.33*id;
        if (group == 0) { theta = 2.922*k-0.163; }
        if (group == 1) { theta = 3.14159*k+0.328; }
        if (group == 2) { theta = 2.767*k-0.431; }
        if (k == 2.0 && group < 3) { theta = -1.192; }
        var level: f32 = 0.238+0.337*f;
        if (group == 0) { level = 0.412+0.109*k; }
        if (group == 1) { level = 0.267+0.096*k; }
        var joint: vec3f = root+height*level*up;
        var side: vec3f = vec3f(cos(theta),0.0,sin(theta));
        var span: f32 = height*(0.128+0.122*id);
        var rise: f32 = height*(1.046-level)*(0.106+0.474*hashCell(vec2i(vec2f(g,k+19.0))));
        var start: f32 = slot*0.25;
        var end: f32 = (slot+1.0)*0.25;
        if (slot == 4.0) { end = 2.0; }
        a = elbow(start,joint,side,up,span,rise);
        b = elbow(end,joint,side,up,span,rise);
        radius *= 0.631+0.128*f;
        lengthA = 1.331*start*span;
    }
    if (pixel.x < 1.0) { return vec4f(a,radius); }
    return vec4f(b,lengthA);
}
fn draw(pixel: vec2f) -> vec4f {
    var reverseSide: bool = pixel.y>=576.0;
    var index: vec2f = pixel;
    if (reverseSide) {
        if (!rigChanged()) { return vec4f(0.0); }
        index.y -= 576.0;
    }
    var point: vec4f = plantPart(index,reverseSide);
    if (reverseSide) { point = vec4f(-point.x,point.y,-2.8-point.z,point.w); }
    return point;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
