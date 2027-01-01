// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    wind: f32,
    ember: f32,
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

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sq(a: f32) -> f32 { return a*a; }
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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn authoredEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.823*(uniforms.travel-0.5)+0.127*sin(phase),0.933+0.274*uniforms.altitude+0.21*sq(uniforms.approach),1.071*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}


// Continue the forward projection from its last pixel centre around
// the ash field to its first. The two end samples belong to the front.
fn ridgeEdge() -> f32 { return atan(639.5/424.0); }
fn ridgePitch() -> f32 { return (6.28318530718-2.0*ridgeEdge())/2049.0; }

fn ridgeDirection(column: f32) -> vec2f {
    var angle: f32 = ridgeEdge()+(column-1279.0)*ridgePitch();
    return vec2f(sin(angle),cos(angle));
}

// Each row advances in Z across the original field. At its sides
// ease into radial steps without changing the signed world coordinates.
fn ridgeStep(eye: vec3f, bearing: vec2f) -> vec3f {
    var forward: f32 = smoothstep(0.04,0.50,bearing.y);
    var advance: f32 = mix(0.78,bearing.y,forward);
    return vec3f(bearing/advance,min(7.5,eye.z*forward));
}

fn ridgeCoords(p: vec2f) -> vec2f {
    var reach: f32 = length(p);
    var side: f32 = 1.0-smoothstep(0.04,0.50,p.y/max(0.0001,reach));
    return vec2f(p.x+0.47*side*p.y,mix(p.y,0.78*reach,side));
}

// A terrain slice for each camera bearing. The fire front follows a
// saddle on the middle ridge, with folded gullies facing the viewer.
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn draw(pixel: vec2f) -> vec4f {
    // Within this aspect range the authored shot stays inside the front
    // projection even at maximum pitch, yaw and roll. Keep the surround
    // for other lenses and whenever the program camera moves.
    if (pixel.x>=1280.0 && !rigChanged() && uniforms.resolution.y>0.0 &&
        uniforms.resolution.x>=0.5*uniforms.resolution.y && uniforms.resolution.x<=1.9*uniforms.resolution.y &&
        abs(uniforms.approach)<=1.0 && abs(uniforms.wind)<=1.0) { return vec4f(0.0); }
    var eye: vec3f = camera();
    var z: f32 = 8.5+(pixel.y-0.5)*0.33;
    var x: f32 = eye.x+(pixel.x-640.0)/424.0*(z-eye.z);
    var p: vec2f = vec2f(x,z);
    if (pixel.x>=1280.0) {
        var stride: vec3f = ridgeStep(eye,ridgeDirection(pixel.x-0.5));
        p = eye.xz+(z-stride.z)*stride.xy;
    } else if (eye.z>7.5) {
        p = eye.xz+(z-7.5)*vec2f((pixel.x-640.0)/424.0,1.0);
    }
    var ridge: vec2f = ridgeCoords(p);
    x = ridge.x;
    z = ridge.y;
    var swell: f32 = noise2(p*0.17);
    var hill: f32 = fbm(p*vec2f(0.133,0.173)+vec2f(0.38*swell));
    var twist: f32 = 1.29*hill+0.36*noise2(p*0.937);
    var r: f32 = abs(noise2(vec2f(0.78*x+z*0.47,0.29*z)+vec2f(0.94*hill))*2.0-1.0);
    var b: f32 = 1.0-abs(2.0*noise2(p*vec2f(2.11,0.83)+vec2f(r*0.473))-1.0);
    var gully: f32 = sq(b)*0.17+0.46*sq(r)+hill*0.38;
    var prom: f32 = smoothstep(0.073,0.48,abs(x)/max(z,0.0001));
    var fold: f32 = 1.09+0.43*sin(0.37*x-0.17)+0.21*cos(0.149*x)+0.36*hill;
    var saddle: f32 = 32.7+2.61*sin(0.19*x)-3.71*hill;
    var middle: f32 = 3.03+0.46*sin(0.237*x-0.23)+0.53*hill+0.26*swell;
    var hilltop: f32 = 4.56+4.91*prom+1.56*sin(0.163*x-1.76)+1.04*hill;
    var crest: f32 = fold*bell((z-19.1+2.7*twist)/5.34);
    crest = max(crest,middle*bell((z-saddle)/6.91));
    crest = max(crest,hilltop*bell((z-59.7+4.0*sin(0.126*x)+1.5*hill)/13.27));
    var height: f32 = 0.31+crest+0.69*hill+gully*0.89-1.18;
    var activeFire: f32 = noise2(vec2f(0.409*x,0.394*z));
    var line: f32 = saddle-1.83+0.72*hill+0.36*twist;
    var hot: f32 = bell((z-line)*1.89)*smoothstep(0.537,0.877,activeFire);
    hot = max(hot,bell((z-line)*1.31)*0.86*bell((x-4.2)*0.483)*smoothstep(0.28,0.61,noise2(vec2f(1.91*x,12.7))));
    var grit: f32 = noise2(p*vec2f(2.71,1.27));
    height += 0.195*sq(grit)*smoothstep(43.0,56.0,z);
    return vec4f(height,hot,hill,gully);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
