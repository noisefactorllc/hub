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
    ascend: f32,
    bankAngle: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}


// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
fn procession(z: f32, t: f32) -> f32 {
    var a: f32 = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}
fn floorAt(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}


// Cull the far return behind the eye. Materials repeat once per loop,
// while the curve continues to rise past the last visible foreground tread.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var row: i32 = i32(pixel.y);
    var groupId: i32 = row/6;
    var j: i32 = row%6;
    var k: f32 = f32(groupId*4+j%4);
    var s: f32 = 128.0*fract((k-32.0*fract(uniforms.time))/128.0)-6.0;
    var z: f32 = 0.81*s;
    var x: f32 = procession(z,t);
    var slope: f32 = (procession(z+0.405,t)-procession(z-0.405,t))/0.81;
    var bank: f32 = (0.031+uniforms.bankAngle*0.117)*sin(0.197*z+0.47*sin(t));
    var height: f32 = s*(0.171+0.031*uniforms.ascend)+0.00311*max(0.0,s-11.0)*max(0.0,s-11.0);
    var center: vec3f = vec3f(x,height,z);
    // As step height falls below the pixel footprint, carry the rise
    // along the tread tangent so the outer stringer remains continuous.
    var pitch: f32 = (0.171+0.031*uniforms.ascend+0.00622*max(0.0,s-11.0))/0.81;
    var incline: f32 = pitch/(1.0+slope*slope)*smoothstep(7.31,27.0,z)*0.97;
    var axis: vec3f = normalize(vec3f(bank-incline*slope,1.0,-bank*slope-incline));
    var right: vec3f = normalize(cross(axis,vec3f(slope,0.0,1.0)));
    var front: vec3f = cross(right,axis);
    var depth: f32 = 0.461*sqrt(1.0+slope*slope+incline*incline*(1.0+slope*slope)*(1.0+slope*slope))+0.139;
    var thickness: f32 = 0.189+0.121*smoothstep(9.0,31.0,z);
    var key: f32 = k-32.0*floor(k/32.0);
    var extent: vec3f = vec3f(1.691,thickness,depth);
    if (j>=4) {
        var side: f32 = f32(2*j-9);
        var lift: f32 = 0.031+(0.217+0.171*hashCell(vec2i(vec2f(key,side))))*smoothstep(14.31,29.0,z);
        center += side*right*1.633+axis*(thickness-0.041);
        center.y += lift*0.5;
        extent = vec3f(0.031,lift*0.5,0.031);
        axis = vec3f(0.0,1.0,0.0);
        right = normalize(vec3f(1.0,0.0,-slope));
        front = cross(right,axis);
        key = 41.0;
    }
    if (row>=192) {
        var id: f32 = f32((row-192)/2);
        var side: f32 = f32((row%2)*2-1);
        var seed: f32 = hashCell(vec2i(vec2f(id+1.0,side+8.0)));
        var hz: f32 = 3.771+id*1.977+1.31*seed;
        var hx: f32 = side*(3.731+2.21*seed+id*0.177)+0.87*procession(hz,0.0);
        if (id==0.0) {
            hz = 5.61-0.117*side;
            hx = -5.019;
            if (side>0.0) { hx=4.61; }
        }
        var tall: f32 = 2.341+1.411*seed-0.51*smoothstep(0.0,0.5,side)*exp(-0.131*(id-3.0)*(id-3.0));
        var w: f32 = 0.117+0.117*seed;
        if (id==0.0) { tall=6.031-0.71*side; w=0.421; }
        var yaw: f32 = 0.091*side+0.29*(seed-0.5);
        center = vec3f(hx,floorAt(vec2f(hx,hz))+tall*0.5-0.911,hz);
        axis = vec3f(0.0,1.0,0.0);
        right = vec3f(cos(yaw),0.0,-sin(yaw));
        front = cross(right,axis);
        extent = vec3f(w,tall*0.5,w);
        key = 42.0;
    }
    if (pixel.x<1.0) { return vec4f(center,key); }
    if (pixel.x<2.0) { return vec4f(right,extent.x); }
    if (pixel.x<3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
