// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var nodeTex: texture_2d<f32>;
@group(0) @binding(2) var maskTex: texture_2d<f32>;
@group(0) @binding(3) var selectTex: texture_2d<f32>;
@group(0) @binding(4) var waterTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const SURF_Y: f32 = 9.4;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hash21(vec2i(i)), hash21(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hash21(vec2i(i + vec2f(0.0, 1.0))), hash21(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn phase() -> f32 { return TAU*fract(uniforms.time); }
fn shiftZ() -> f32 { return PERIOD_Z*fract(uniforms.travel); }
fn reefCenterX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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

fn shotEye() -> vec3f {
    var t: f32 = phase();
    var yaw: f32 = (uniforms.surge-0.5)*0.91+0.139*sin(t);
    var lift: f32 = 2.769+(uniforms.altitude-0.5)*1.13+0.17*cos(t);
    return vec3f(0.761*reefCenterX(shiftZ())+yaw,lift,0.0);
}
fn diveZ(z: f32) -> f32 {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

// Follow the winding channel. Keep unit travel near the authored camera
// and approach each bank, the rock floor and the surface continuously.
fn camera() -> vec3f {
    var eye: vec3f = shotEye();
    if (!rigChanged()) { return eye; }
    var offset: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    eye.z = diveZ(offset.z);
    var bend: f32 = reefCenterX(shiftZ()+eye.z);
    eye.x += 0.761*(bend-reefCenterX(shiftZ()));
    var width: f32 = 1.62-sign(offset.x)*(eye.x-bend);
    var strafe: f32 = offset.x/width;
    eye.x += offset.x/sqrt(1.0+strafe*strafe);

    // The envelope bounds the bilinear reef in the channel, including
    // the near ray interval. Rise gently as the shingle banks steepen.
    var bank: f32 = abs(eye.x-bend);
    var low: f32 = 1.35+1.10*smoothstep(0.20,3.03,bank);
    eye.y += 1.03*smoothstep(0.90,3.13,bank);
    var room: f32 = eye.y-low;
    if (offset.y>0.0) { room = 7.67-eye.y; }
    var lift: f32 = offset.y/room;
    eye.y += offset.y/sqrt(1.0+lift*lift);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = shotEye();
    var t: f32 = phase();
    var q: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.21);
    if (rigChanged()) { q *= rigFov(); }
    var a: f32 = 0.041*cos(2.0*t+0.37);
    q = q*cos(a)+vec2f(-q.y,q.x)*sin(a);
    var aim: vec3f = vec3f(reefCenterX(shiftZ()+9.71),3.01+0.17*sin(t),11.71);
    var dir: vec3f = normalize(aim-eye);
    var lateral: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),dir));
    let axis = normalize(dir*0.821+lateral*q.x+cross(dir,lateral)*q.y);
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn firstBit(mask: u32) -> i32 {
    return i32(bitcast<u32>(f32(mask&(~mask+1u)))>>23u)-127;
}
fn tileAt(ray: vec3f) -> vec2i {
    if (rigChanged()) {
        let slope = ray.xy/(abs(ray.xy)+vec2f(max(0.0000001,abs(ray.z))));
        var tile = clamp(vec2i((slope+vec2f(1.0))*vec2f(24.0,36.0)),vec2i(0),vec2i(47,71));
        if (ray.z<0.0) { tile.x += 48; }
        return tile;
    }
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.0000001,ray.z)));
    return clamp(vec2i((q+vec2f(1.0))*vec2f(48.0,36.0)),vec2i(0),vec2i(95,71));
}
// Project along the rolled width axis to obtain a quadratic in ray
// depth. Test both crossings since the first may miss the frayed edge.
fn traceBlade(eye: vec3f, ray: vec3f, nearest: vec4f, id: i32) -> vec4f {
    var a: vec4f = textureLoad(nodeTex,vec2i(id,0),0);
    var b: vec4f = textureLoad(nodeTex,vec2i(id,1),0);
    var x: vec4f = textureLoad(nodeTex,vec2i(id,2),0);
    var y: vec4f = textureLoad(nodeTex,vec2i(id,3),0);
    if (ray.z<0.0 && b.w-eye.z>3.3 && rigChanged()) {
        a.z -= PERIOD_Z;
        b.z -= PERIOD_Z;
    }
    var p: vec3f = eye-a.xyz;
    var delta: vec3f = b.xyz-a.xyz;
    var axis: vec3f = delta-ray*dot(delta,ray);
    var f: f32 = sat(dot(axis,p)/max(0.0000001,dot(axis,axis)));
    var stem: vec3f = p-f*delta;
    var along: f32 = -dot(stem,ray);
    var radius: f32 = 0.019*a.w;
    var best: vec4f = nearest;
    var side: vec3f = stem+along*ray;
    var offset: f32 = sq(radius)-dot(side,side);
    if (offset>0.0) {
        var d: f32 = along-sqrt(offset);
        if (d>0.09 && d<best.x) { best = vec4f(d,f,2.0,f32(id)); }
    }
    // A gas bladder flares from the base of every blade.
    var fac: vec3f = vec3f(1.0,0.641,1.0);
    var bead: vec3f = (p-a.w*vec3f(x.x*0.037,0.031,x.y*0.037))*fac;
    var dir: vec3f = ray*fac;
    var k: f32 = 1.0/dot(dir,dir);
    var dist: f32 = -dot(dir,bead)*k;
    var r: vec3f = bead+dist*dir;
    var discrim: f32 = sq(0.041*a.w)-dot(r,r);
    if (discrim>0.0) {
        var d: f32 = dist-sqrt(k*discrim);
        if (d>0.09 && d<best.x) { best = vec4f(d,0.0,3.0,f32(id)); }
    }
    var lateral: vec2f = vec2f(-x.y,x.x);
    var ox: f32 = dot(p.xz,x.xy)/x.z;
    var vx: f32 = dot(ray.xz,x.xy)/x.z;
    var ow: f32 = dot(p.xz,lateral);
    var vw: f32 = dot(ray.xz,lateral);
    var c: f32 = (p.y-x.w*ow)+(y.y*ox-y.x)*ox;
    var m: f32 = ray.y-x.w*vw+(2.0*y.y*ox-y.x)*vx;
    var h: f32 = y.y*vx*vx;
    var disc: f32 = m*m-4.0*h*c;
    if (disc<=0.0) { return best; }
    var q: f32 = -0.5*(m+(2.0*step(0.0,m)-1.0)*sqrt(disc));
    if (abs(q)<0.0000001) { return best; }
    for (var i: i32 = 0; i<2; i++) {
        var d: f32 = c/q;
        if (i==1) {
            if (h<0.0000000001) { break; }
            d = q/h;
        }
        if (d<0.09 || d>=best.x) { continue; }
        var u: f32 = ox+d*vx;
        if (u<0.0 || u>1.0) { continue; }
        var w: f32 = (ow+d*vw)*sqrt(1.0+x.w*x.w);
        if (abs(w)>y.z) { continue; }
        var edge: f32 = 0.79+0.131*sin(17.0*u+13.1*y.w)+0.079*sin(53.0*u+39.0*y.w);
        var width: f32 = y.z*edge*sqrt(max(0.0,4.0*u*(1.0-u)))*(1.0-0.29*u);
        if (abs(w)<width) { best = vec4f(d,u,w/max(0.000001,width),f32(id)); }
    }
    return best;
}
fn thicket(eye: vec3f, ray: vec3f, stop: f32) -> vec4f {
    var tile: vec2i = tileAt(ray);
    var groups: vec4f = textureLoad(selectTex,tile,0);
    var best: vec4f = vec4f(stop,0.0,0.0,-1.0);
    for (var k: i32 = 0; k<4; k++) {
        var pages: u32 = u32(groups[k]);
        for (var i: i32 = 0; i<24; i++) {
            if (pages==0u) { break; }
            var page: i32 = firstBit(pages);
            pages = pages&(pages-1u);
            var word: u32 = u32(textureLoad(maskTex,tile+vec2i(96*page,0),0)[k]);
            for (var j: i32 = 0; j<24; j++) {
                if (word==0u) { break; }
                var id: i32 = page*96+k*24+firstBit(word);
                word = word&(word-1u);
                best = traceBlade(eye,ray,best,id);
            }
        }
    }
    return best;
}
fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(waterTex,0));
    var r: vec2f = textureLoad(waterTex,min(vec2i(uv*vec2f(size)),size-vec2i(1)),0).xy;
    var blade: vec4f = thicket(camera(),viewRay(uv),min(17.73,min(r.x,r.y)));
    if (blade.w<0.0) { blade.x = min(r.x,r.y); }
    return blade;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
