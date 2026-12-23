// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var groupTex: texture_2d<f32>;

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


fn swing() -> f32 {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    var x: f32 = -viewMatrix[0].z;
    var z: f32 = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan2(x,z);
}

fn survey() -> f32 {
    var pitch: f32 = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    var lens: f32 = max(0.0,rigFov()-1.0);
    var pole: f32 = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}



fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn rail() -> vec3f {
    var t: f32 = phase();
    return vec3f(9.672+24.0*fract(uniforms.travel)-0.713*sin(t),0.881+uniforms.altitude*0.673+0.037*cos(2.0*t),0.07*sin(t));
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
fn lagoonAxis(p: vec3f) -> vec3f {
    let xz = turn(p.xz,0.479-0.317*(uniforms.drift-0.5));
    return vec3f(xz.x,p.y,xz.y);
}

// The virtual eye in the water reflects this same translated origin.
fn camera() -> vec3f {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),lagoonAxis(vec3f(1.0,0.0,0.0)),lagoonAxis(vec3f(0.0,1.0,0.0)),lagoonAxis(vec3f(0.0,0.0,1.0)),0.961);
}


// Conservative projected bounds. The mirror eye has the same XZ origin.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var az: f32 = (pixel.x/1536.0-0.5)*survey()-0.479+swing();
    var large: u32 = 0u;
    var small: u32 = 0u;
    // Secondary rays leave any point on the swash. Bin their origins
    // independently of the eye, splitting left and right travel.
    var row: f32 = floor(pixel.x/128.0);
    var startX: f32 = (pixel.x-128.0*row)*0.1875;
    var startZ: f32 = row*0.375;
    var leftBits: u32 = 0u;
    var rightBits: u32 = 0u;
    var slope: f32 = tan(az);
    var span: f32 = max(abs(tan(az+0.000335*survey())-slope),abs(tan(az-0.000335*survey())-slope));
    for (var k: i32 = 0; k<45; k++) {
        var pos: vec3f = textureLoad(groupTex,vec2i(0,k),0).xyz;
        var box: vec3f = textureLoad(groupTex,vec2i(1,k),0).xyz;
        var dz: f32 = pos.z-eye.z;
        var x: f32 = wrapMod(eye.x+slope*dz-pos.x+12.0,24.0)-12.0;
        var allowance: f32 = box.x+abs(slope)*box.z+(abs(dz)+box.z)*span;
        // Only select clusters in front of this bearing. At a transverse
        // lane the samples can straddle the pole and need both signs.
        if ((abs(x)<=allowance+0.002 && dz*sign(cos(az))+box.z>=-0.002) || abs(cos(az))<0.064) {
            if (k<21) { large |= 1u<<u32(k); }
            else { small |= 1u<<u32(k-21); }
        }
        if (k>=21 && pos.z+box.z>=startZ-0.002 && pos.z-box.z<=startZ+3.377) {
            var rel: f32 = startX-pos.x;
            var reach: f32 = box.x+1.597;
            if (abs(wrapMod(rel+10.5,24.0)-12.0)<=reach) { leftBits |= 1u<<u32(k-21); }
            if (abs(wrapMod(rel+13.5,24.0)-12.0)<=reach) { rightBits |= 1u<<u32(k-21); }
        }
    }
    return vec4f(f32(large),f32(small),f32(leftBits),f32(rightBits));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
