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
    spines: f32,
    swell: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var crownTex: texture_2d<f32>;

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

fn radioView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn spinOf(group: f32, layer: f32) -> f32 {
    var side: f32 = 2.0*step(0.25,fract(0.5*group))-1.0;
    var phase: f32 = 6.28318531*fract(uniforms.time);
    var spin: f32 = side*phase;
    if (layer<0.8) { spin = -spin+1.97; }
    if (layer<0.5) { spin = 2.0*side*phase-1.27; }
    return spin+0.713*group;
}

// Depths along the seaward and cliff-side banks. W stores the outer radius.
fn colony(g: f32) -> vec4f {
    if (g==12.0) { return vec4f(6.631,3.371,0.379,1.141); }
    if (g==13.0) { return vec4f(-6.419,6.933,0.813,1.039); }
    if (g==14.0) { return vec4f(-2.113,3.547,-6.957,1.379); }
    if (g==15.0) { return vec4f(3.514,5.917,-7.137,0.933); }
    if (g==16.0) { return vec4f(8.176,3.321,-8.711,0.974); }
    if (g==17.0) { return vec4f(-8.413,6.157,-7.213,0.683); }
    if (g==18.0) { return vec4f(1.639,2.991,-13.813,0.967); }
    if (g==19.0) { return vec4f(-4.057,7.184,-15.313,0.871); }
    if (g==20.0) { return vec4f(15.791,6.619,-2.271,0.791); }
    if (g==21.0) { return vec4f(-14.317,7.531,5.919,0.883); }
    if (g==22.0) { return vec4f(6.473,6.181,-19.39,0.647); }
    if (g==23.0) { return vec4f(-11.531,7.793,-18.417,0.961); }
    if (g==24.0) { return vec4f(13.671,4.531,-16.391,0.541); }
    if (g==25.0) { return vec4f(-0.791,5.079,-27.441,0.871); }
    if (g==26.0) { return vec4f(11.573,4.107,6.311,0.663); }
    return vec4f(-10.539,7.417,11.61,0.811);
}

// Store the local frame and the surface key once per solid.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/32.0);
    if (g>=12.0 && radioView()<=0.0) { return vec4f(0.0); }
    var j: f32 = floor(pixel.y)-g*32.0;
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var c: f32 = hashCell(vec2i(vec2f(g,j+45.0)));
    var key: f32 = a;

    var z: f32 = 6.14+g*2.51;
    var r: f32 = 0.431+0.435*seed;
    var x: f32 = (hashCell(vec2i(vec2f(g,4.0)))-0.5)*z*1.47;
    if (g == 0.0) { r = 1.473; x = 2.519; }
    if (g == 1.0) { x = -0.123; r = 0.987; }
    if (g >= 2.0) { z += 5.51; }
    if (g == 2.0) { x = -2.31; }
    if (g == 3.0) { x = 16.81; }
    if (g == 4.0) { x = 0.37; }
    if (g == 7.0) { x = 24.91; }
    var theta: f32 = j*2.39996+0.21*g;
    var h: f32 = (j-0.5)*0.06451613-1.0;
    var m: f32 = sqrt(max(0.0,1.0-h*h));
    var direction: vec3f = vec3f(m*cos(theta),h,m*sin(theta));
    var yaw: f32 = theta;
    if (j>0.0) {
        // Select a nearby silica junction in the unrotated atlas, so
        // every quill stays bonded to a moving outer strut.
        var best: f32 = -2.0;
        var angles: vec2f = vec2f(theta,asin(h));
        var socket: vec2f = angles;
        for (var k: i32 = 0; k<57; k++) {
            var u: f32 = f32(k);
            var radius: f32 = 0.039*sqrt(u);
            var pt: vec2f = angles+vec2f(cos(u*2.39996)/max(0.25,m),sin(u*2.39996))*radius;
            if (abs(pt.y)>1.55) { continue; }
            var ij: vec2i = vec2i(floor(pt*122.2309963+vec2f(384.0,192.0)));
            ij.x = (ij.x+768)%768;
            var node: vec4f = textureLoad(crownTex,ij,0);
            if (g>=12.0 && node.x> -0.0005) { continue; }
            var score: f32 = node.y-2.17*radius*radius-19.7*max(0.0,node.x);
            if (score>best) {
                best = score;
                socket = (vec2f(ij)+vec2f(0.5)-vec2f(384.0,192.0))/122.2309963;
            }
        }
        yaw = socket.x-spinOf(g,1.0);
        direction = vec3f(cos(yaw)*cos(socket.y),sin(socket.y),sin(yaw)*cos(socket.y));
    }
    if (j == 0.0) { direction = vec3f(0.0,1.0,0.0); }
    var center: vec3f = vec3f(x+0.27*cos(t+g),r+0.97+0.51*uniforms.swell*sin(2.0*t+g),z);
    if (g==1.0) { center.y += 3.71; }
    if (g >= 2.0) { center.y += 0.21+seed*6.31; }
    if (g>=12.0) {
        var site: vec4f = colony(g);
        center = site.xyz+vec3f(0.27*cos(t+g),0.51*uniforms.swell*sin(2.0*t+g),0.0);
        r = site.w*max(0.00001,smoothstep(0.0,1.0,radioView()));
    }
    var extent: vec3f = vec3f(r);
    if (j > 0.0) {
        var reach: f32 = 0.19+0.48*uniforms.spines+0.28*a;
        var seat: f32 = 0.5*max(0.0,reach-0.23*uniforms.spines-0.221);
        center += direction*r*(1.03+0.23*uniforms.spines+seat);
        extent = r*vec3f(0.0131+0.0091*c,reach-seat,0.0159);
        key = 2.0;
    }

    var axis: vec3f = normalize(direction);
    var right: vec3f = normalize(cross(axis,vec3f(-sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x < 1.0) { return vec4f(center,key); }
    if (pixel.x < 2.0) { return vec4f(right,extent.x); }
    if (pixel.x < 3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
