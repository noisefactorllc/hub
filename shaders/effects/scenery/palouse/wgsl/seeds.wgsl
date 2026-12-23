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
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn camera() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.41*(uniforms.travel-0.5)+0.073*sin(2.0*t),1.61+0.4*(uniforms.altitude-0.5)+0.04*sin(3.0*t),0.86*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
}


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
// Project the entire bent stalk onto the rig, with the same axes as viewRay.
fn filmVector(v: vec3f) -> vec3f {
    var q: vec3f = vec3f(v.x,v.y,-v.z);
    var film: vec3f = viewMatrix[0].xyz*q.x+viewMatrix[1].xyz*q.y+viewMatrix[2].xyz*q.z;
    return vec3f(film.xy,-film.z);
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

fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var t: f32 = fract(uniforms.time)*6.28318531;
    var rear: bool = pixel.y>=26.0;
    if (rear && viewShift==0.0) { return vec4f(0.0); }
    var k: f32 = floor(pixel.y);
    if (rear) { k -= 26.0; }
    var i: i32 = i32(k);
    var side: f32 = 1.0-4.0*fract(0.5*k);
    var a: f32 = hashCell(vec2i(vec2f(k,31.0)));
    var b: f32 = hashCell(vec2i(vec2f(k,67.0)));
    var c: f32 = hashCell(vec2i(vec2f(k,4.0)));
    var z: f32 = 1.65+3.36*a;
    var x: f32 = side*(0.29+b*2.71);
    var h: f32 = 0.44+0.329*c;
    if (i == 0) { x = -2.571; z = 1.74; h = 2.761; }
    if (i == 1) { x = -2.412; z = 1.88; h = 2.231; }
    if (i == 2) { x = -2.367; z = 2.08; h = 1.401; }
    if (i == 3) { x = 1.182; z = 2.21; h = 0.861; }
    if (rear) { x = -x; z = -2.0-z; }
    if (i > 3 && rut(vec2f(x,z)) < 0.116) { return vec4f(0.0); }

    var root: vec3f = vec3f(x,fieldData(vec2f(x,z)).x-0.071,z);
    var gust: f32 = uniforms.wind*(0.29+0.113*sin(2.0*t+z*1.91)+0.089*sin(4.0*t+x*2.21));
    var tip: vec3f = root+vec3f((0.129+gust)*h+0.081*b,h*(1.0-0.21*gust),0.046*sin(t*3.0+k));
    var base: vec3f = root;
    var joint: vec3f = mix(base,tip,0.51)-vec3f((0.216+0.231*gust)*h,0.0,0.0);
    var axis: vec3f = normalize(vec3f(0.651+gust+0.26*b,0.861-0.91*gust-0.23*b,0.57*c-0.31));
    var head: vec3f = tip+axis*(0.203+0.11*b);

    if (pixel.x < 1.0) { return vec4f(root,1.0); }
    if (pixel.x < 2.0) { return vec4f(joint,b); }
    if (pixel.x < 3.0) { return vec4f(tip,c); }
    if (pixel.x < 4.0) { return vec4f(head,a); }
    var eye: vec3f = station();
    var p: vec3f = root-eye;
    var q: vec3f = head+axis*0.29-eye;
    var m: vec3f = tip-eye;
    var control: vec3f = joint-eye;
    if (viewShift>0.0) {
        p = filmVector(p);
        q = filmVector(q);
        m = filmVector(m);
        control = filmVector(control);
        var nearZ: f32 = min(min(p.z,m.z),min(q.z,control.z));
        var farZ: f32 = max(max(p.z,m.z),max(q.z,control.z));
        if (farZ< -0.27) { return vec4f(1.0,1.0,-1.0,-1.0); }
        if (nearZ<0.32) { return vec4f(-100000.0,-100000.0,100000.0,100000.0); }
    }
    var lo: vec2f = min(min(p.xy/p.z,q.xy/q.z),m.xy/m.z);
    var hi: vec2f = max(max(p.xy/p.z,q.xy/q.z),m.xy/m.z);
    var elbow: vec3f = control;
    lo = min(lo,elbow.xy/elbow.z);
    hi = max(hi,elbow.xy/elbow.z);
    var pad: f32 = 0.261/max(0.09,min(p.z,min(q.z,m.z)));
    if (viewShift>0.0) {
        var extent: f32 = max(max(abs(lo.x),abs(hi.x)),max(abs(lo.y),abs(hi.y)));
        pad = 0.27*(1.0+extent)/(min(min(p.z,m.z),min(q.z,control.z))-0.27);
    }
    return vec4f(lo-vec2f(pad),hi+vec2f(pad));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
