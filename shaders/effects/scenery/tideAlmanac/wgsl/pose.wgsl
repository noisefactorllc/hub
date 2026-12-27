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
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn bell(a: f32) -> f32 { return exp(-a*a); }

// Columns interlock from the cliff to the intertidal pavement.
// Store each cell's cap, inradius and the slopes of its tilted top.
fn draw(pixel: vec2f) -> vec4f {
    var index: vec2f = floor(pixel)-vec2f(36.0,40.0);
    var p: vec2f = vec2f(index.x+fract(index.y*0.5),index.y*0.8660254);
    var x: f32 = p.x;
    var z: f32 = p.y;
    var a: f32 = hashCell(vec2i(index));
    var b: f32 = hashCell(vec2i(index+vec2f(71.0,19.0)));
    var c: f32 = hashCell(vec2i(index+vec2f(11.0,37.0)));
    var line: f32 = -1.131-0.117*z+1.431*sin(0.631*z+1.931)+0.417*cos(0.317*z);
    var inland: f32 = line-x;
    var uplift: f32 = (uniforms.heave-0.5)*sin(x*1.931+1.371*z);
    var h: f32 = -2.71;
    if (inland> -1.17 && z>0.0) {
        h = 0.371+0.611*b+0.171*uplift+0.371*inland;
        h += 0.671*smoothstep(1.1,2.1,inland)+0.231*cos(0.89*z);
        h += (0.611+0.919*a)*smoothstep(2.31,3.739,inland);
        h += min(3.0,0.517*max(0.0,inland-4.0));
    }
    if (z<4.51+0.481*sin(1.97*x) && x> -3.0) {
        h = 0.561+0.197*a+0.119*c+0.231*uplift;
        if (x==0.0 && z>3.0) { h -= 0.331; }
        if (x>3.1) { h -= 0.33+0.67*(x-3.1); }
        if (x< -1.0) { h += 0.171+0.37*b; }
        if (x>=0.0 && z>3.8) { h -= 0.411; }
    }
    if (x==2.0 && index.y==4.0) { h = 1.057+0.131*uplift; }
    if (z>=4.51 && z<7.11 && x> -1.71 && x<2.731) {
        h = 0.171+0.319*c+0.161*uplift+0.447*bell(0.911*x);
        if (b<0.29) { h -= 0.517; }
    }
    if (x==0.0 && index.y==6.0) { h -= 0.317; }
    if (x==0.5 && index.y==7.0) { h = 0.811+0.191*uplift; }
    if (z>18.1) { h -= 0.79*(z-18.1); }
    // The basalt ledge curls into a sheltered bight, rises again
    // beyond the channel, and breaks apart into sea stacks.
    if (z<=0.0 && (x<=-3.0 || index.y< -4.0)) {
        var run: f32 = -z;
        var cove: f32 = bell((run-10.37)*0.247);
        var finger: f32 = bell((run-19.31)*0.267);
        var bank: f32 = -3.87-3.91*cove+1.93*finger+1.23*sin(run*0.721)-0.37*cos(run*1.17);
        bank -= 0.39*max(0.0,run-22.0);
        var reach: f32 = bank-x;
        var rib: f32 = 0.83*sin(0.87*x-0.49*z)+0.61*cos(1.71*z+0.91*x);
        var stepUp: f32 = smoothstep(-0.61,3.71,reach);
        var ledge: f32 = 0.21+0.43*b+0.169*uplift+0.311*reach;
        ledge += stepUp*(0.83+0.77*a+0.371*floor(rib*1.21));
        ledge += min(3.61,0.47*max(0.0,reach-3.73));
        ledge += (0.31+0.93*finger)*smoothstep(0.9,3.71,reach);
        if (reach< -1.29) { ledge = -2.71; }
        var shelf: f32 = 0.607+0.197*a+0.119*c+0.193*uplift;
        shelf += 0.43*bell((x+2.31)*0.67)-0.411*max(0.0,run-4.31);
        shelf -= 0.73*max(0.0,x-2.71)+0.61*max(0.0,-x-4.51);
        shelf += 0.11*cos(1.47*x+z)+0.39*(b-0.47);
        h = max(ledge,shelf);
        // Separate radial joints and staggered heights keep the
        // smaller stacks distinct from the receding mainland.
        var skerry: f32 = length(vec2f((x-8.97)*0.83,(z+11.49)*1.17));
        var stack: f32 = 1.719+0.917*a+0.47*b-0.917*skerry;
        stack += 0.57*bell(skerry*0.73)+0.21*uplift;
        var outer: f32 = length(vec2f((x-16.73)+0.41*(z+22.39),0.79*(z+22.39)));
        stack = max(stack,2.19+1.71*a+0.31*b-0.997*outer+0.197*uplift);
        var chain: f32 = length(vec2f(0.63*(x-2.41),z+25.71-1.37*sin(0.63*x)));
        stack = max(stack,0.93+0.93*a+0.19*b-0.91*chain);
        var strand: f32 = length(vec2f(x+1.471,z+17.39));
        stack = max(stack,1.11+0.93*c-0.879*strand);
        h = max(h,stack);
        var fall: f32 = smoothstep(24.31+1.91*sin(0.61*x),33.51,run);
        h = mix(h,-2.71,fall);
    }
    if (index.y>31.0) {
        h = mix(h,-2.71,smoothstep(26.87,32.61+0.71*sin(x*0.71),z));
    }
    if (x< -28.0) {
        h = mix(h,-2.71,smoothstep(28.0,34.67+0.81*cos(z*0.57),-x));
    }
    return vec4f(h,0.469+0.027*b,0.113*(a-0.5),0.107*(c-0.5));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
