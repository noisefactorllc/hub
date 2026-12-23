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

fn sq(a: f32) -> f32 { return a*a; }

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

fn plantSite(p: vec2f, reverseSide: bool) -> vec2f {
    if (reverseSide) { return vec2f(-p.x,-2.8-p.y); }
    return p;
}
fn plantPart(pixel: vec2f, reverseSide: bool) -> vec4f {
    var t: f32 = tau();
    var i: f32 = floor(pixel.y);
    var a: f32 = hashCell(vec2i(vec2f(i,9.0)));
    var b: f32 = hashCell(vec2i(vec2f(i,17.0)));
    var c: f32 = hashCell(vec2i(vec2f(i,32.0)));
    var s: f32 = 1.0-4.0*fract(0.5*i);
    var z: f32 = 1.483+5.73*sq(a);
    var x: f32 = s*(0.497+0.635*z*b);
    var r: f32 = 0.037+0.101*sq(c);
    if (s > 0.0 && i < 108.0) { r *= 0.68; }
    var h: f32 = 0.27+0.258*b;
    if (i >= 138.0) {
        var j: f32 = i-138.0;
        var level: f32 = floor(j/18.0);
        var index: f32 = j-level*18.0;
        var f: f32 = floor(index/6.0);
        var lane: f32 = index-f*6.0;
        var side: f32 = (lane-2.5)/2.5;
        var px: f32 = 3.041;
        var pz: f32 = 4.61;
        if (f > 0.5) { px = -3.811; pz = 7.862; }
        if (f > 1.5) { px = -2.027; pz = 4.26; }
        var bend: f32 = (side*0.68+0.61*(a-0.5))*(1.0+abs(side)*0.11);
        var jr: f32 = hashCell(vec2i(vec2f(index,55.0)));
        var sep: f32 = 0.28+0.095*jr;
        var base: vec2f = vec2f(px+0.417*side,pz+(jr-0.5)*0.556);
        var foot: vec3f = vec3f(base.x,silt(plantSite(base,reverseSide)).x-0.071,base.y);
        var center: vec3f = foot+vec3f(side*0.227,sep*(1.0-0.34*abs(side)),(jr-0.5)*0.19)*(level+0.601);
        var axis: vec3f = normalize(vec3f(bend,0.97,0.269*(b-0.5)));
        if (pixel.x < 1.0) { return vec4f(center,0.192+0.075*c); }
        if (pixel.x < 2.0) { return vec4f(axis,level); }
        return vec4f(center,b);
    }
    var purple: bool = i >= 108.0;
    if (purple) { r *= 0.513; h += 0.217; }
    if (i == 0.0) { x = -0.581; z = 1.091; r = 0.196; h = 0.381; }
    if (i == 1.0) { x = -1.071; z = 1.394; r = 0.184; h = 0.48; }
    if (i == 2.0) { x = -1.47; z = 3.211; r = 0.204; h = 0.711; }
    if (i == 108.0) { x = -0.859; z = 1.812; r = 0.101; h = 0.927; }
    if (i == 109.0) { x = -0.141; z = 2.321; r = 0.11; h = 0.617; }
    if (i>2.5 && i<107.5 && s>0.0 && x < 1.09+0.239*z) { x = -x; }
    if (i == 110.0) { x = -0.581; z = 3.43; r = 0.119; h = 0.993; }
    if (i == 111.0) { x = -1.57; z = 4.611; r = 0.147; h = 1.114; }
    if (i == 3.0) { x = -1.131; z = 3.715; r = 0.151; h = 0.671; }
    if (i == 4.0) { x = -1.827; z = 4.106; r = 0.171; h = 0.694; }
    var root: vec3f = vec3f(x,silt(plantSite(vec2f(x,z),reverseSide)).x-0.034,z);
    var gust: f32 = uniforms.wind*(0.143*sin(t*2.0+0.78*x+1.65*z)+0.048*cos(t*3.0+5.49*c));
    var axis: vec3f = normalize(vec3f(0.31*(b-0.45)+gust,0.811,-0.383+0.304*a));
    var joint: vec3f = root+vec3f(gust*0.354,0.454*h,0.031*cos(t+4.21*c));
    var tip: vec3f = root+vec3f(gust*h,0.999*h-0.54*gust*gust,0.046*sin(2.0*t+i));
    if (pixel.x < 1.0) { return vec4f(tip,r); }
    if (pixel.x < 2.0) { return vec4f(axis,b); }
    if (pixel.x < 3.0) { return vec4f(joint,c); }
    return vec4f(root,a);
}
fn draw(pixel: vec2f) -> vec4f {
    var reverseSide: bool = pixel.y>=192.0;
    var index: vec2f = pixel;
    if (reverseSide) {
        if (!rigChanged()) { return vec4f(0.0); }
        index.y -= 192.0;
    }
    var point: vec4f = plantPart(index,reverseSide);
    if (reverseSide) {
        var shift: f32 = -2.8;
        if (pixel.x>=1.0 && pixel.x<2.0) { shift = 0.0; }
        point = vec4f(-point.x,point.y,shift-point.z,point.w);
    }
    return point;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
