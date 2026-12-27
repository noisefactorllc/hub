// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

fn phase() -> f32 { return fract(uniforms.time)*6.28318530718; }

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

fn goldView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = phase();
    return vec3f(-1.111+0.779*(uniforms.travel-0.5),1.277+0.319*(uniforms.altitude-0.5),1.017*(uniforms.approach-0.5)-0.371+0.111*sin(t*2.0));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Walk along the pool between the inner walls. Give the piers and
    // their stepped capitals room where the camera crosses the landing.
    if (eye.z>11.0) { eye.z = 11.0+4.0*(eye.z-11.0)/(eye.z-7.0); }
    if (eye.z< -4.0) { eye.z = -4.0+3.0*(eye.z+4.0)/(-1.0-eye.z); }
    var leftPier: f32 = 1.0-smoothstep(0.53,1.8,abs(eye.z-3.127));
    var rightPier: f32 = 1.0-smoothstep(0.65,2.2,abs(eye.z-4.931));
    var upper: f32 = smoothstep(2.41,3.03,eye.y);
    var limitX: f32 = 3.88;
    if (eye.x<0.0) { limitX -= (0.62+0.64*upper)*leftPier; }
    else { limitX -= (2.39+0.57*upper)*rightPier; }
    var overX: f32 = max(0.0,abs(eye.x)-limitX+0.61);
    eye.x = sign(eye.x)*(min(abs(eye.x),limitX-0.61)+0.61*overX/(0.61+overX));
    var landing: f32 = (1.0-smoothstep(1.68,2.59,abs(eye.z-2.941)))*(1.0-smoothstep(0.85,1.36,eye.x));
    var plinth: f32 = (1.0-smoothstep(0.751,1.56,abs(eye.z-4.931)))*smoothstep(1.03,1.61,eye.x);
    var floorY: f32 = 0.213+1.21*max(landing,plinth);
    if (eye.y<floorY+0.19) { eye.y = floorY+0.0361/(floorY+0.38-eye.y); }
    if (eye.y>9.0) { eye.y = 9.0+5.0*(eye.y-9.0)/(eye.y-4.0); }
    return eye;
}

// Tile lists for the real and reflected camera. Orthogonal box extents
// project onto each of the four tile planes separately.
fn draw(pixel: vec2f) -> vec4f {
    var tree: i32 = i32(pixel.x)/80;
    var intervals: vec2f = vec2f(40.0,32.0);
    var reflected: f32 = floor(pixel.y/64.0);
    var eye: vec3f = camera();
    eye.y *= 1.0-2.0*reflected;
    var tile: vec2f = floor(pixel)-vec2f(80.0*f32(tree),64.0*reflected);
    var lo: vec2f = tile/intervals-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/intervals;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var k: i32 = 80*tree+20*lane+j;
            var o: vec3f = textureLoad(poseTex,vec2i(0,k),0).xyz-eye;
            var u: vec4f = textureLoad(poseTex,vec2i(1,k),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,k),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,k),0);
            var r: vec3f = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
            if (rigChanged()) {
                // Fold the full depth interval about the eye plane, even
                // when a beam extends into both ray hemispheres.
                var upper: f32 = abs(o.z)+r.z;
                var lower: f32 = max(0.0,abs(o.z)-r.z);
                o.z = (upper+lower)*0.5;
                r.z = (upper-lower)*0.5;
            }
            var nearL: vec2f = o.xy*low-o.z*lo+low*r.xy+abs(lo)*r.z;
            var nearR: vec2f = o.z*hi-o.xy*high+high*r.xy+abs(hi)*r.z;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.011) {
                mask = mask | (1u<<u32(j));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
