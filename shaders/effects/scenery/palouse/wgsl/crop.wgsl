// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    twist: f32,
    lightning: f32,
    sunbreak: f32,
    wind: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var hillsTex: texture_2d<f32>;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
fn camera() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.41*(uniforms.travel-0.5)+0.073*sin(2.0*t),1.61+0.4*(uniforms.altitude-0.5)+0.04*sin(3.0*t),0.86*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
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

// Reflect the tile grid, including its shared vertices. The cell walk and
// the pressure of the wheel tracks use the same coordinates as the normals.
fn mirrorCell(grid: vec2f) -> vec2f {
    var lo: vec2f = vec2f(48.0,8.0);
    var span: vec2f = vec2f(416.0,272.0);
    var u: vec2f = grid-lo;
    u -= floor(u/(2.0*span))*(2.0*span);
    return lo+span-abs(u-span);
}
fn survey(p: vec2f) -> vec2f {
    var cell: vec2f = p/vec2f(0.25,0.19)+vec2f(255.5,10.5);
    if (cell.x>=48.0 && cell.y>=8.0 && cell.x<464.0 && cell.y<280.0) { return p; }
    return (mirrorCell(cell)-vec2f(255.5,10.5))*vec2f(0.25,0.19);
}
fn fieldData(p: vec2f) -> vec3f {
    var coord: vec2f = p/vec2f(0.25,0.19)+vec2f(255.5,10.5);
    var slopeSign: vec2f = vec2f(1.0);
    if (viewShift>0.0 && (coord.x<48.0 || coord.y<8.0 || coord.x>=464.0 || coord.y>=280.0)) {
        var period: vec2f = floor((coord-vec2f(48.0,8.0))/vec2f(416.0,272.0));
        slopeSign -= 4.0*fract(period*0.5);
        coord = mirrorCell(coord);
    }
    var k: vec2i = clamp(vec2i(floor(coord)),vec2i(0),vec2i(510,382));
    var w: vec2f = fract(coord);
    var a: vec3f = textureLoad(hillsTex,k,0).xyz;
    var b: vec3f = textureLoad(hillsTex,k+vec2i(1,0),0).xyz;
    var c: vec3f = textureLoad(hillsTex,k+vec2i(0,1),0).xyz;
    var d: vec3f = textureLoad(hillsTex,k+vec2i(1),0).xyz;
    return mix(mix(a,b,w.x),mix(c,d,w.x),w.y)*vec3f(1.0,slopeSign);
}

// The wheel pair, crop buffers and the eroded clay all follow this meander.
fn lane(point: vec2f) -> f32 {
    var p: vec2f = point;
    if (viewShift>0.0) { p = survey(point); }
    var z: f32 = p.y;
    return p.x+0.397*z+0.011+0.187*z*smoothstep(3.91,9.37,z)-0.21*z*smoothstep(9.1,14.57,z)+0.057*sin(z*1.357);
}
fn rut(p: vec2f) -> f32 {
    return abs(abs(lane(p))-0.441);
}

fn keyLight(p: vec2f, t: f32) -> f32 {
    var ray: f32 = 0.33*p.x-0.78*p.y+0.88*sin(0.531*p.y+0.227*p.x)+0.51*sin(t*2.0);
    var v: f32 = 0.39+0.29*sin(ray+t)+0.41*noise2(p*0.33+vec2f(sin(t),cos(t)));
    var level: f32 = smoothstep(0.49,0.87,v);
    var ridge: f32 = exp(-sq(0.091*(p.x-13.1))-sq(0.37*(p.y-19.2)));
    return (0.331+0.731*max(level,ridge))*(0.273+0.974*uniforms.sunbreak);
}
fn depthRow(row: f32) -> f32 {
    return 1.06+row*0.144+0.083*hashCell(vec2i(vec2f(row,19.0)))+0.00083*row*row;
}
fn originX(id: vec2f) -> f32 {
    return (id.x-63.5+0.79*(hashCell(vec2i(id))-0.5))*0.3125;
}
// Invert the quadratic row pitch to locate a small patch of standing wheat.
// Tuft IDs stay in the field as the texture window follows the camera.
fn rowOf(z: f32) -> f32 {
    var strip: f32 = floor((z-1.06)/11.88);
    var dz: f32 = max(0.0,z-1.06-strip*11.88);
    return strip*61.0+2.0*dz/(0.144+sqrt(0.020736+0.00332*dz));
}
fn rowZ(row: f32) -> f32 {
    var strip: f32 = floor(row/61.0);
    return strip*11.88+depthRow(row-strip*61.0);
}

// Pin each tuft to the relief once. The wind front reaches its ears later than its roots.
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var id: vec2f = floor(pixel);
    var z: f32 = 0.0;
    if (viewShift>0.0) {
        var eye: vec3f = station();
        id += vec2f(floor(eye.x*3.2),floor(rowOf(eye.z))-96.0);
        z = rowZ(id.y);
    } else {
        if (id.y>=61.0) { return vec4f(0.0); }
        z = depthRow(id.y);
    }
    var x: f32 = originX(id);
    var p: vec2f = vec2f(x,z);
    var d: f32 = rut(p);
    var rank: f32 = smoothstep(0.182,0.422,d+0.031*hashCell(vec2i(id+vec2f(0.0,173.0))));
    var t: f32 = fract(uniforms.time)*6.28318531;
    var sun: f32 = keyLight(p,t);
    var wave: f32 = 0.531*sin(2.0*t-2.37*z+0.81*x)+0.319*sin(3.0*t+2.13*x-1.81*z);
    var seed: f32 = hashCell(vec2i(id+vec2f(7.0,0.0)));
    var bend: f32 = (0.209+uniforms.wind*(0.59+0.56*wave)+0.361*(seed-0.5))*(0.52+0.48*smoothstep(0.23,0.761,d));
    var height: f32 = (0.409+0.316*seed)*(0.79+0.21*rank-0.086*wave)*rank;
    var shoulder: f32 = smoothstep(0.61,1.73,abs(lane(p)));
    height *= 1.0-0.621*smoothstep(2.0,7.3,z)*(1.0-shoulder);
    var distant: f32 = smoothstep(4.7,12.0,z);
    if (viewShift>0.0) { distant *= 1.0-smoothstep(12.0,18.0,z); }
    height *= 1.0-0.646*distant;
    return vec4f(fieldData(p).x-0.035,height,bend,sun);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
