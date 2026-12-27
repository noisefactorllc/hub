// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    foliage: f32,
    daylight: f32,
    steam: f32,
    ripple: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var frondsTex: texture_2d<f32>;

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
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

fn palmView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var w: f32 = season();
    return vec3f(-1.417+0.846*(uniforms.travel-0.5)+0.137*sin(w*2.0),0.119+uniforms.altitude*0.199,-0.411+1.071*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.38);
    // Keep the drifting lens between the stone rails and below the vault.
    var run: f32 = max(0.0,abs(eye.z)-1.26);
    var travelLimit: f32 = mix(7.46,14.06,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),1.26)+run/(1.0+run/travelLimit));
    var reach: f32 = max(0.0,abs(eye.x)-2.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),2.0)+reach/(1.0+reach/0.58));
    var headroom: f32 = 3.551+sqrt(3.07*3.07-eye.x*eye.x)-1.12;
    var rise: f32 = max(0.0,eye.y-1.12);
    eye.y = max(0.077,min(1.12,eye.y)+rise/(1.0+rise/headroom));
    return eye;
}
fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/48;
    if (groupId>=16 && palmView()<=0.0) { return vec4f(0.0); }
    var mirror: i32 = i32(pixel.y)/36;
    var eye: vec3f = camera();
    if (mirror>0) { eye.y = -eye.y; }
    var tile: vec2f = floor(pixel)-vec2f(f32(groupId)*48.0,f32(mirror)*36.0);
    var lo: vec2f = tile/vec2f(24.0,18.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0/24.0,1.0/18.0);
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var h: vec2f = sqrt(high*high+hi*hi);
    var l: vec2f = sqrt(low*low+lo*lo);
    var margin: f32 = 0.051*f32(mirror);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var k: i32 = 20*lane+j;
            var a: vec4f = textureLoad(frondsTex,vec2i(k,2*groupId),0);
            var b: vec4f = textureLoad(frondsTex,vec2i(k,2*groupId+1),0);
            if ((groupId>=12 && groupId<16) || groupId>=22) {
                a.w += margin;
                b.w += margin;
                var u: vec3f = a.xyz-eye;
                var v: vec3f = b.xyz-eye;
                if (u.z<0.0 && v.z<0.0) {
                    u.z = -u.z;
                    v.z = -v.z;
                } else if (u.z*v.z<=0.0) {
                    mask = mask | (1u<<u32(j));
                    continue;
                }
                var r0: vec2f = max(u.xy*low-u.z*lo+l*a.w,v.xy*low-v.z*lo+l*b.w);
                var r1: vec2f = max(u.z*hi-u.xy*high+h*a.w,v.z*hi-v.xy*high+h*b.w);
                if (min(min(r0.x,r0.y),min(r1.x,r1.y))> -0.007) { mask = mask | (1u<<u32(j)); }
                continue;
            }
            var start: vec3f = a.xyz-eye;
            var tip: vec3f = start+a.w*vec3f(b.x,b.z-b.w,b.y);
            var control: vec3f = start+0.5*a.w*vec3f(b.x,b.z,b.y);
            if (start.z<0.0 && tip.z<0.0) {
                start.z = -start.z;
                tip.z = -tip.z;
                control.z = -control.z;
            } else if (start.z*tip.z<=0.0) {
                mask = mask | (1u<<u32(j));
                continue;
            }
            var r: vec2f = max(start.xy*low-start.z*lo,tip.xy*low-tip.z*lo);
            var s: vec2f = max(start.z*hi-start.xy*high,tip.z*hi-tip.xy*high);
            r = max(r,control.xy*low-control.z*lo)+l*(a.w*0.17+margin+0.001);
            s = max(s,control.z*hi-control.xy*high)+h*(a.w*0.17+margin+0.001);
            if (min(min(r.x,r.y),min(s.x,s.y))>0.0) { mask = mask | (1u<<u32(j)); }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
