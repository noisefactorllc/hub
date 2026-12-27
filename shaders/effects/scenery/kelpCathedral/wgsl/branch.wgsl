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
    var eye: vec3f = camera();
    var t: f32 = phase();
    var q: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.21);
    var a: f32 = 0.041*cos(2.0*t+0.37);
    q = q*cos(a)+vec2f(-q.y,q.x)*sin(a);
    var aim: vec3f = vec3f(reefCenterX(shiftZ()+9.71),3.01+0.17*sin(t),11.71);
    var dir: vec3f = normalize(aim-eye);
    var lateral: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),dir));
    return normalize(dir*0.821+lateral*q.x+cross(dir,lateral)*q.y);
}
// Encode both ray slopes on a finite interval. Project the entire
// envelope including leaves which protrude into the central channel.
fn bounds(a: vec3f, b: vec3f) -> vec4f {
    var lo: f32 = max(0.0,a.z);
    var hi: f32 = max(0.0,b.z);
    var m: vec2f = mix(vec2f(lo),vec2f(hi),step(vec2f(0.0),a.xy));
    var n: vec2f = mix(vec2f(hi),vec2f(lo),step(vec2f(0.0),b.xy));
    var low: vec2f = a.xy/max(abs(a.xy)+m,vec2f(0.000001));
    var high: vec2f = b.xy/max(abs(b.xy)+n,vec2f(0.000001));
    return vec4f(low-vec2f(0.0001),high+vec2f(0.0001));
}
// Quantize only after projecting the whole blade. A node straddling
// the plane at the eye contributes to both sets of tiles.
fn viewTiles(lower: vec3f, upper: vec3f, divisions: f32) -> vec4f {
    if (upper.z<0.0 || lower.z>17.75) { return vec4f(127.0,127.0,0.0,0.0); }
    var q: vec4f = bounds(lower,upper);
    var index: vec4f = floor((q+vec4f(1.0))*vec4f(divisions,36.0,divisions,36.0));
    var limit: vec2f = vec2f(2.0*divisions-1.0,71.0);
    return clamp(index,vec4f(0.0),vec4f(limit,limit));
}
// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(-0.263,0.638,0.925)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }
fn sunChart(p: vec3f) -> vec2f {
    return p.xz+(SURF_Y-p.y)*slopeSun()+vec2f(0.0,shiftZ());
}
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.x);
    var a: vec4f = textureLoad(nodeTex,vec2i(id,0),0);
    var b: vec4f = textureLoad(nodeTex,vec2i(id,1),0);
    var x: vec4f = textureLoad(nodeTex,vec2i(id,2),0);
    var y: vec4f = textureLoad(nodeTex,vec2i(id,3),0);
    var w: vec3f = abs(normalize(vec3f(-x.y,x.w,x.x)))*y.z;
    var d: vec3f = vec3f(x.x*x.z,y.x-y.y,x.y*x.z);
    if (pixel.y>=1.0) {
        // Project the bowed lamina into the plane normal to the light
        // path. Its two halves fall at different optical depths.
        var mid: vec3f = a.xyz+d*0.5+vec3f(0.0,0.25*y.y,0.0);
        var proj: vec2f = sunChart(a.xyz);
        var u: vec2f = sunChart(mid)-proj;
        var v: vec2f = sunChart(a.xyz+d)-proj;
        var width: f32 = 0.037+0.671*y.z;
        if (pixel.y<2.0) {
            var m: vec2f = min(u,min(v,vec2f(0.0)))-vec2f(width);
            var n: vec2f = max(u,max(v,vec2f(0.0)))+vec2f(width);
            var center: vec2f = 0.5*(m+n)+proj;
            center.y = wrapMod(center.y,24.0);
            return vec4f(center,(n-m)*0.5+vec2f(0.0001));
        }
        if (pixel.y<3.0) { return vec4f(proj,u); }
        if (pixel.y<4.0) { return vec4f(v,width,0.5+0.5*y.w); }
        return vec4f(a.y,mid.y,a.y+d.y,0.0);
    }
    var peak: f32 = sq(y.x)/(4.0*y.y);
    var lo: vec3f = min(vec3f(0.0),d)-w;
    var hi: vec3f = vec3f(max(0.0,d.x),peak,max(0.0,d.z))+w;
    var radius: vec3f = vec3f(0.097*a.w);
    var lower: vec3f = min(a.xyz+min(lo,-radius),b.xyz-radius);
    var upper: vec3f = max(a.xyz+max(hi,radius),b.xyz+radius);
    var eye: vec3f = camera();
    lower = lower-eye-vec3f(0.00001);
    upper = upper-eye+vec3f(0.00001);
    // The authored forward shot keeps its finer bins across the entire row.
    if (!rigChanged()) { return 129.0*viewTiles(lower,upper,48.0); }
    var ahead: vec4f = viewTiles(lower,upper,24.0);
    // Mirror the depth interval, choosing the preceding repeat by the
    // holdfast so both ends of a swaying stipe stay in the same period.
    var repeatZ: f32 = 0.0;
    if (b.w-eye.z>3.3) { repeatZ = PERIOD_Z; }
    var behind: vec4f = viewTiles(vec3f(lower.xy,repeatZ-upper.z),vec3f(upper.xy,repeatZ-lower.z),24.0);
    return ahead+128.0*(behind+vec4f(48.0,0.0,48.0,0.0));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
