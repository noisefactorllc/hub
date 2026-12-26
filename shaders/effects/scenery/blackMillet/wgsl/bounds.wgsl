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
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var grainsTex: texture_2d<f32>;

fn sq(a: f32) -> f32 { return a*a; }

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
    if (!rigChanged()) { return 1.0; }
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0/rigFov(),1.0/rigFov(),-1.0);
}

fn authoredEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.823*(uniforms.travel-0.5)+0.127*sin(phase),0.933+0.274*uniforms.altitude+0.21*sq(uniforms.approach),1.071*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}

// Clip the hull, including the kernel fan, against the eye plane.
// A nearby stem can still lie entirely outside the film.
fn closeUp(a: vec3f, b: vec3f, c: vec3f, radius: f32) -> vec4f {
    var lo: vec3f = min(a,min(b,c))-vec3f(radius);
    var hi: vec3f = max(a,max(b,c))+vec3f(radius);
    if (hi.z<0.0001) { return vec4f(100.0,100.0,-100.0,-100.0); }
    var z: f32 = max(0.0001,lo.z);
    var lower: vec2f = min(lo.xy/z,lo.xy/hi.z);
    var upper: vec2f = max(hi.xy/z,hi.xy/hi.z);
    return vec4f(lower-vec2f(0.013),upper+vec2f(0.013));
}

// Project the control hull into ray slope coordinates. All stems lean
// into the wind independently, so bounds follow their live endpoints.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var eye: vec3f = camera();
    var a: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var b: vec3f = textureLoad(poseTex,vec2i(1,i),0).xyz-eye;
    var c: vec3f = textureLoad(poseTex,vec2i(2,i),0).xyz-eye;
    var p: vec3f = rigFrame(a.xyz-eye);
    b = rigFrame(b);
    c = rigFrame(c);
    var z: f32 = min(p.z,min(b.z,c.z));
    var r: f32 = 1.18*a.w;
    if (i%4==1) { r = 4.93*a.w; }
    if (rigChanged()) { r *= max(1.0,1.0/rigFov()); }
    if (z<0.11) { return closeUp(p,b,c,r); }
    var l: vec2f = min(min(p.xy/p.z,b.xy/b.z),c.xy/c.z);
    var h: vec2f = max(max(p.xy/p.z,b.xy/b.z),c.xy/c.z);
    var pad: f32 = a.w;
    if (rigChanged()) { pad *= max(1.0,1.0/rigFov()); }
    if (i%4==1) {
        // A sphere large enough for a whole foreground awn overfills
        // the tile set. Project its moving end points explicitly.
        var head: i32 = i/4;
        if (head>=240) { head -= 172; }
        if (i<273 || (i>=960 && i<1248)) {
            for (var j: i32 = 0; j<72; j++) {
                for (var k: i32 = 0; k<3; k++) {
                    if (k==2 && head>=12 && head<68) { continue; }
                    var seed: vec3f = textureLoad(grainsTex,vec2i(3*j+k,head),0).xyz-eye;
                    seed = rigFrame(seed);
                    if (seed.z<=0.11) { return closeUp(p,b,c,r); }
                    l = min(l,seed.xy/seed.z);
                    h = max(h,seed.xy/seed.z);
                    z = min(z,seed.z);
                }
            }
        } else if (rigChanged()) { pad *= 1.87; }
        else { pad *= 1.42; }
    }
    if (i%4>=2) { pad *= 1.17; }
    var extra: vec2f = vec2f(0.0035)+(vec2f(1.0)+max(abs(h),abs(l)))*(pad/max(0.0001,z-pad));
    if (rigChanged()) { extra += vec2f(0.012); }
    return vec4f(l-extra,h+extra);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
