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
    curl: f32,
    pulse: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn driftX(z: f32) -> f32 {
    return 0.269*z-0.86*sin(0.386*z)-0.387*cos(0.877*z-0.47)-0.162;
}

// Each crown anchors a spiral of roots behind the ceiling, flares
// outward and trails into an individual gravity-drawn pendant.
fn draw(pixel: vec2f) -> vec4f {
    var row: f32 = floor(pixel.y);
    var groupId: f32 = floor(row/48.0);
    var k: f32 = row-groupId*48.0;
    var t: f32 = tau();
    var rnd: f32 = hashCell(vec2i(vec2f(row,89.0)));
    var key: f32 = hashCell(vec2i(vec2f(row,59.0)));
    var r: f32 = sqrt((k+0.35)/48.0);
    var u: f32 = floor(pixel.x)/64.0;
    var angle: f32 = 2.3999632*k+1.41*groupId+0.32*rnd;
    var z: f32 = 5.312+max(groupId-2.0,0.0)*3.42;
    var x: f32 = driftX(z)+1.43*cos(groupId*2.73);
    if (groupId<0.5) { x = -2.55; z = 5.07; }
    if (groupId==1.0) { x = -1.33; z = 5.92; }
    if (groupId==2.0) { x = -4.321; z = 5.75; }
    if (groupId==3.0) { x = -0.254; }
    if (groupId==4.0) { x = 2.52; }
    if (groupId==5.0) { x = 3.78; }
    if (groupId==6.0) { x = 3.214; }
    var nearG: f32 = 1.0-smoothstep(1.0,2.0,groupId);
    var sway: f32 = 0.44+0.58*uniforms.curl;
    var roll: f32 = 0.345*groupId+0.97*sin(t+0.65*groupId)+0.30*cos(2.0*t-0.74);
    var az: f32 = angle+0.66*sin(3.34*u+0.27*groupId)+0.18*sin(roll);
    var height: f32 = 0.373+1.26*rnd+0.893*r+0.105*sin(roll*2.0+key);
    height += 0.76*(1.0-nearG)+0.31*smoothstep(10.3,16.1,z);
    if (groupId==2.0) { height += 0.27+0.24*key; }
    if (groupId>=3.0) { height += 0.46*key; }
    var y: f32 = mix(6.11,height,u);
    var spread: f32 = 0.33+0.58*smoothstep(0.11,0.84,u);
    var root: f32 = smoothstep(0.06,0.37,u);
    var bend: f32 = (0.638*sin(7.64*u+roll+0.691)+0.083*sin(11.2*u-2.0*t-0.12))*(1.0-smoothstep(0.53,0.93,u));
    var extension: f32 = smoothstep(0.56,0.88,u);
    x += root*(sway*bend+0.891*spread*r*cos(az));
    x += 0.052*sin(9.80*u+angle+t)*u+extension*(0.13*key+0.216*cos(t+1.14*groupId));
    x += nearG*0.306*cos(1.48*y+0.22+0.5*sin(t))*(1.0-smoothstep(0.64,0.91,u));
    z += 0.512*r*sin(angle)+0.237*key+0.11*u*cos(2.0*t+key*4.0);
    return vec4f(x,y,z,key);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
