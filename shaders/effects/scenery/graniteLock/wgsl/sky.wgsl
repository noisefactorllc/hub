// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

fn tide() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn level() -> f32 { return -0.291+0.761*uniforms.fill+0.037*sin(2.0*tide()); }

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

fn authoredEye() -> vec3f {
    var t: f32 = tide();
    return vec3f(-2.465+0.876*(uniforms.travel-0.5)+0.171*cos(t),1.916+0.487*(uniforms.altitude-0.5),0.43+1.549*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var p: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    var along: f32 = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    var bank: f32 = smoothstep(2.88,4.08,abs(p.x));
    var quay: f32 = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    var corridor: f32 = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    var crest: f32 = smoothstep(2.97,3.91,abs(p.x))*corridor;
    var sill: f32 = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    var landing: f32 = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    var floorY: f32 = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    var grove: f32 = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var shift: f32 = length(camera()-authoredEye());
    var pivot: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,1.0,max(shift*0.87,pivot*1.37));
}

fn viewRay(uv: vec2f) -> vec3f {
    var narrow: f32 = 1.0-smoothstep(0.69,1.31,uniforms.resolution.x/uniforms.resolution.y);
    var screen: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    var yz: vec2f = turn(vec2f(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    var xz: vec2f = turn(vec2f(screen.x,yz.y),-0.216-0.059*narrow+0.091*(uniforms.travel-0.5));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Logarithmic radial spacing preserves detail in the nearer glens.
fn ridgeDistance(row: f32) -> f32 { return 13.0*exp2(row/47.0); }
fn skySpan() -> f32 {
    if (!rigChanged()) { return 3.144; }
    var blend: f32 = max(vistaMotion(),smoothstep(1.05,1.35,rigFov()));
    return mix(3.144,6.28318530718,blend);
}
fn compass(col: f32) -> vec2f {
    var a: f32 = (col-895.5)*(skySpan()/1792.0);
    return vec2f(sin(a),cos(a));
}
// Sample the glen in the ground plane. Sharp ridgelines alternate
// with saddles that descend toward the glow at the head of the lock.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var r: f32 = ridgeDistance(floor(pixel.y));
    var p: vec2f = eye.xz+r*compass(floor(pixel.x));
    var depth: f32 = length(p);
    if (rigChanged()) { depth = max(depth,0.001); }
    var q: vec2f = p*vec2f(0.027,0.034)+vec2f(57.31,19.79);
    var gran: f32 = 0.0;
    var detail: f32 = 0.0;
    var gain: f32 = 1.0;
    var amplitude: f32 = 0.56;
    for (var i: i32 = 0; i < 6; i++) {
        var a: f32 = noise2(q);
        var crest: f32 = 1.0-abs(2.0*a-1.0);
        gran += amplitude*gain*sq(crest);
        detail += amplitude*a;
        q = vec2f(1.83*q.x+1.07*q.y,1.83*q.y-1.07*q.x)+vec2f(12.41,3.731);
        gain = sat(1.38*crest);
        amplitude *= 0.493;
    }
    var motion: f32 = vistaMotion();
    var passDir: f32 = p.x/depth;
    var gap: f32 = bell((passDir-0.427+0.053*cos(p.y*0.187))*6.45);
    var highlands: f32 = smoothstep(22.0,151.0,depth);
    var slope: f32 = 0.16+0.079*highlands+0.091*gran+0.053*detail-0.076*gap;
    var knoll: f32 = 0.026*sin(0.187*p.y+0.081*p.x)+0.018*cos(0.29*p.y-0.067*p.x);
    var mass: f32 = slope+knoll+0.042*bell((passDir-0.119)*5.87);
    if (motion > 0.0) {
        // Keep the forward sunset saddle ahead of the lock, open a matching
        // rear glen, and calm periodic knoll terracing on flanking/rear peaks.
        var fwd: f32 = smoothstep(-0.25,0.35,p.y/depth);
        var authoredCone: f32 = smoothstep(0.15,0.65,p.y/depth)*(1.0-smoothstep(0.55,0.85,abs(passDir)));
        var smoothKnoll: f32 = knoll*(0.16+0.84*authoredCone);
        var backGlen: f32 = bell((passDir+0.06+0.045*sin(p.y*0.09))*5.2)*(1.0-fwd);
        var rearMass: f32 = 0.16+0.079*highlands+0.091*gran+0.053*detail-0.076*gap*fwd-0.055*backGlen+smoothKnoll+0.042*bell((passDir-0.119)*5.87)*fwd;
        mass = mix(mass,rearMass,motion);
    }
    var h: f32 = mass*depth;
    if (motion > 0.0) {
        // Lower the immediate canal trough and ease the near ring below a
        // moved camera so distant ridges rise cleanly behind the foreground moor.
        var inZ: f32 = smoothstep(-58.0,-34.0,p.y)*(1.0-smoothstep(42.0,68.0,p.y));
        var inX: f32 = 1.0-smoothstep(5.5,22.0,abs(p.x));
        var trough: f32 = inZ*inX;
        var floorH: f32 = 0.85+2.1*smoothstep(4.5,16.0,abs(p.x));
        var carved: f32 = mix(h,min(h,floorH),trough);
        var nearEase: f32 = smoothstep(13.0,42.0,r);
        var nearFloor: f32 = min(carved,min(eye.y-1.5,2.4));
        carved = mix(nearFloor,carved,nearEase);
        h = mix(h,carved,motion);
    }
    return vec4f((h-eye.y)/r,h,highlands,detail);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
