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
    gust: f32,
    furl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

const TAU: f32 = 6.28318530718;
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sun() -> vec3f { return normalize(vec3f(0.136,0.135,1.0)); }

fn quadrant(p: vec2f, sector: f32) -> vec2f {
    if (sector==1.0) { return vec2f(p.y,-p.x); }
    if (sector==2.0) { return -p; }
    if (sector==3.0) { return vec2f(-p.y,p.x); }
    return p;
}
fn heightAt(p: vec2f) -> f32 {
    var h: f32 = noise2(0.419*p)*0.14+0.04*noise2(p*2.1);
    var range: f32 = smoothstep(3.0,14.0,p.y);
    var rolling: f32 = 0.45*sin(p.x*0.33+p.y*0.43)+0.21*sin(p.x*0.738-p.y*0.17);
    return h+0.024*p.x-0.043*p.y+range*rolling;
}
// Each plant owns a quadratic raceme, curved translucent wings and a
// knotted seed head. Both the low sun and camera use this same pose.
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var t: f32 = TAU*fract(uniforms.time);
    var g: f32 = floor(pixel.y/9.0);
    var j: f32 = floor(pixel.y)-g*9.0;
    var sector: f32 = floor(g/28.0);
    g -= sector*28.0;
    if (sector>0.0 && (viewShift<=0.0 || g<0.5)) { return vec4f(0.0); }
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var b: f32 = hashCell(vec2i(vec2f(g,j+23.0)));
    var c: f32 = hashCell(vec2i(vec2f(g,j+45.0)));
    var z: f32 = 3.61+(g-3.0)*0.558;
    var x: f32 = (seed-0.5)*z*1.83;
    var h: f32 = 1.06+0.886*hashCell(vec2i(vec2f(g,31.0)));
    var size: f32 = 0.281+0.197*hashCell(vec2i(vec2f(g,13.0)));
    var lean: f32 = -0.21+0.41*hashCell(vec2i(vec2f(g,91.0)));
    var tilt: f32 = (seed-0.47)*1.93;
    if (g == 0.0) {
        x = 0.739;
        z = 1.63;
        h = 1.318;
        size = 0.866;
        lean = -0.267;
        tilt = -0.399;
    }
    if (g == 1.0) {
        x = -0.617;
        z = 1.45;
        h = 0.955;
        size = 0.442;
        lean = 0.142;
        tilt = 0.556;
    }
    if (g == 2.0) {
        x = -1.731;
        z = 2.79;
        h = 1.402;
        size = 0.398;
        lean = -0.183;
    }
    if (g == 3.0) {
        x = -1.81;
        z = 4.52;
        h = 1.537;
        tilt = -0.31;
    }
    if (g == 4.0) { x = 0.063; z = 3.01; h = 1.102; size = 0.292; tilt = -0.65; }
    if (g == 5.0) { x = -3.91; z = 5.09; h = 2.873; size = 0.472; tilt = 0.126; lean = 0.214; }
    if (g == 6.0) { x = 2.474; z = 4.36; h = 2.762; size = 0.448; tilt = 1.033; }
    if (g == 7.0) { x = -1.339; z = 2.54; h = 1.78; size = 0.282; tilt = -0.017; lean = 0.248; }
    if (g == 8.0) { x = -1.463; z = 1.61; h = 0.926; size = 0.461; tilt = 0.336; }
    if (g == 9.0) { x = 0.93; z = 2.97; h = 1.31; size = 0.344; tilt = 1.02; }
    if (g == 10.0) { x = 0.917; z = 2.0; h = 0.904; size = 0.268; tilt = -0.92; }
    if (g >= 11.0 && g < 23.0) {
        z = 2.83+5.12*sq(hashCell(vec2i(vec2f(g,912.0))));
        x = (0.366*(floor((g-11.0)/3.0)-1.5)+0.388*(seed-0.5))*z;
        h = 0.89+0.792*hashCell(vec2i(vec2f(g,37.0)));
        size = 0.221+0.167*seed;
        tilt = -1.79+3.04*hashCell(vec2i(vec2f(g,94.0)));
    }
    if (g >= 23.0) {
        z = 3.35+(g-23.0)*0.78;
        x = (0.263*(g-25.0)+0.44*(seed-0.5))*z;
        h = 1.103+0.326*hashCell(vec2i(vec2f(g,721.0)));
        size = 0.28+0.19*seed;
        tilt = 1.42*seed-0.97;
    }
    if (g == 21.0) { x = -0.162; z = 2.27; h = 1.245; size = 0.214; tilt = 1.24; }
    if (g == 22.0) { x = 0.333; z = 2.92; h = 1.36; size = 0.282; tilt = 0.514; }
    if (g == 13.0) { h *= 0.74; }
    if (sector>0.0) {
        var place: vec2f = quadrant(vec2f(x,z),sector);
        x = place.x;
        z = place.y;
        h *= (0.84+0.19*seed)*max(0.0001,viewShift);
        size *= (0.76+0.29*b)*max(0.0001,viewShift);
        tilt += 0.31*sin(g*3.7+sector);
    }
    var sweep: f32 = 0.086+0.179*uniforms.gust*sin(t*2.0+0.478*z+1.32*x)+0.053*cos(t+z);
    var fall: f32 = lean+sweep;
    var root: vec3f = vec3f(x,heightAt(vec2f(x,z))-0.021,z);
    var bend: vec3f = root+vec3f(-0.52*lean+0.39*sweep,0.582,0.039)*h;
    var head: vec3f = root+vec3f(fall,1.0-0.33*sq(fall),0.084*sin(6.0*seed+t))*h;
    var radius: f32 = 0.0051+size*0.018;
    if (j < 0.5) {
        if (pixel.x < 1.0) { return vec4f(root,2.0); }
        if (pixel.x < 2.0) { return vec4f(bend,radius); }
        if (pixel.x < 3.0) { return vec4f(head,radius*0.68); }
        return vec4f(0.0);
    }
    var stem: vec3f = normalize(head-bend);
    var origin: vec3f = head;
    var axis: vec3f = stem;
    var yaw: f32 = seed-0.41;
    var key: f32 = a;
    var scale: f32 = 0.057*size;
    var extent: vec3f = vec3f(0.574,0.862,0.704)*scale;
    if (j < 4.5) {
        var hand: f32 = 4.0*fract(j*0.5)-1.0;
        var rear: f32 = step(2.5,j);
        var angle: f32 = 0.439+0.608*uniforms.furl+0.145*a+0.087*sin(t*3.0+g+j);
        angle += rear*0.277;
        var fan: f32 = hand*angle+tilt+0.397*fall;
        axis = normalize(vec3f(sin(fan),cos(fan),-0.081+0.482*rear+0.238*(c-0.5)));
        yaw = -0.453*hand+(seed-0.43)*1.42-0.19*sin(t+g)+0.348*rear;
        if (g == 5.0 || g == 6.0) { yaw *= 0.213; }
        if (g >= 11.0) { yaw += 1.19*(hashCell(vec2i(vec2f(g,57.0)))-0.5); }
        if (g == 5.0 || g == 7.0) { yaw += 0.57-0.579*hand; }
        if (g == 1.0) { yaw *= -0.399; }
        var span: f32 = size*(0.926+0.208*a)*(1.0-0.262*rear);
        if (g < 0.5 && hand < 0.0) { span *= 0.856; }
        extent = vec3f(span*(0.292+0.094*b),span*0.5,span*(0.058+0.047*c));
        origin = head+axis*extent.y;
    } else {
        key = 1.5;
        var phi: f32 = j*2.399963+seed;
        var lateral: vec3f = vec3f(cos(phi),0.0,sin(phi));
        axis = normalize(stem+0.84*lateral);
        origin = head+scale*(0.392*lateral+(j-6.86)*0.415*stem);
        extent *= 0.59+0.37*a;
    }
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x < 1.0) { return vec4f(origin,key); }
    if (pixel.x < 2.0) { return vec4f(right,extent.x); }
    if (pixel.x < 3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
