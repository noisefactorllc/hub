// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldTex: texture_2d<f32>;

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

// Continue the inland columns past the edge of the authored plateau.
fn fieldColumn(x: f32) -> f32 {
    if (x<0.0 && rigChanged()) {
        var m: f32 = -x-1.0;
        m -= 16.0*floor(m/16.0);
        return min(m,15.0-m);
    }
    return clamp(x,0.0,47.0);
}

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

fn sq(a: f32) -> f32 { return a*a; }

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }

fn course() -> f32 {
    return 48.0*fract(uniforms.travel)-3.2*sin(6.28318530718*fract(uniforms.travel));
}
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
fn coveCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

fn positionAt(scroll: f32, t: f32) -> vec3f {
    var dx: f32 = coveCenterX(scroll)+1.37*(uniforms.drift-0.5)-0.33;
    return vec3f(dx,1.29+0.044*cos(2.0*t),0.0);
}
// Project the sheared lattice into annular sectors around the eye.
// A sector fits in a disc of radius sqrt(.5^2 + (r*pi/256)^2).
// Include the columns' circumradius and maximum oblique cap rise.
fn draw(pixel: vec2f) -> vec4f {
    var scroll: f32 = course();
    var eye: vec3f = positionAt(scroll,6.28318530718*fract(uniforms.time));
    if (rigChanged()) {
        var turnA: f32 = 6.28318530718*fract(uniforms.travel);
        var yaw: f32 = 0.307-0.061*cos(turnA)+0.241*sin(turnA);
        var right: vec3f = normalize(vec3f(1.0,0.0,-yaw));
        var up: vec3f = vec3f(0.0,1.0,0.0);
        eye = rigOrigin(eye,right,up,cross(right,up),1.2);
    }
    var e: vec2f = eye.xz+vec2f(0.0,scroll)+vec2f(0.091,-0.057)*eye.y;
    var theta: f32 = (pixel.x/256.0-0.5)*6.28318530718;
    var mid: vec2f = e+pixel.y*vec2f(sin(theta),cos(theta));
    var reach: f32 = 0.339+sqrt(0.251+sq(0.01228*(pixel.y+0.5)));
    var floorH: f32 = -100.0;
    var under: f32 = 100.0;
    var over: f32 = -100.0;
    for (var j: i32 = -2; j<=2; j++) {
        var row: f32 = floor(2.0*mid.y+0.5)+f32(j);
        var phase: f32 = fract(0.5*row);
        for (var i: i32 = -2; i<=2; i++) {
            var col: f32 = floor(mid.x*1.732050808-phase+0.5)+f32(i);
            var offset: vec2f = vec2f((col+phase)*0.577350269,row*0.5)-mid;
            if (dot(offset,offset)>sq(reach)) { continue; }
            var id: vec2i = vec2i(i32(fieldColumn(col+24.0)),i32(wrapMod(row,96.0)));
            var k: vec4f = textureLoad(fieldTex,id,0);
            if (k.y<=-1.0 && k.z<=-0.67) { continue; }
            if (k.z> -0.67) { floorH = max(floorH,k.z); }
            if (k.y> -1.0) {
                if (k.x<=-0.7) { floorH = max(floorH,k.y); }
                else { under = min(under,k.x); over = max(over,k.y); }
            }
        }
    }
    return vec4f(floorH+0.224-eye.y,under-0.224-eye.y,over+0.224-eye.y,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
