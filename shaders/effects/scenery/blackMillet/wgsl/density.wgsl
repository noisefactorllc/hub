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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldTex: texture_2d<f32>;
@group(0) @binding(2) var lobesTex: texture_2d<f32>;

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn cloudNoise(p: vec3f) -> f32 {
    var f: vec3f = fract(p);
    f = f*f*(vec3f(3.0)-2.0*f);
    var cell: vec2f = floor(p.xy)+floor(p.z)*vec2f(17.0,7.0);
    cell -= vec2f(128.0,16.0)*floor(cell/vec2f(128.0,16.0));
    var i: vec2i = vec2i(cell);
    var a: vec2f = mix(textureLoad(fieldTex,i,0).xy,textureLoad(fieldTex,i+vec2i(1,0),0).xy,f.x);
    var b: vec2f = mix(textureLoad(fieldTex,i+vec2i(0,1),0).xy,textureLoad(fieldTex,i+vec2i(1),0).xy,f.x);
    var pair: vec2f = mix(a,b,f.y);
    return mix(pair.x,pair.y,f.z);
}

// Wind shears the plume to the right. The atlas follows that shear to
// keep samples concentrated in the active region above the fire line.
fn voxel(pixel: vec2f) -> vec3f {
    var ij: vec2i = vec2i(pixel)/128;
    var z: f32 = (f32(ij.x+ij.y*8)+0.5)/64.0;
    var uv: vec2f = pixel/128.0-vec2f(ij);
    return vec3f((uv.x-0.5)*0.85,uv.y*0.75,(z-0.5)*0.768);
}

fn draw(pixel: vec2f) -> vec4f {
    var local: vec3f = voxel(pixel);
    var h: f32 = local.y;
    var t: f32 = tau();
    var phase: f32 = fract(uniforms.time);
    var scale: f32 = 0.147+h;
    var x: f32 = local.x-0.013*sin(15.0*h+t)-0.008*sin(28.0*h-2.0*t);
    var r: f32 = length(vec2f(x,local.z)*vec2f(0.87,1.16));
    var width: f32 = 0.075+0.444*h;
    if (r/width>=1.71 || h>=0.741) { return vec4f(0.0); }
    var cycle: f32 = 4.53*log(scale/0.143)-3.0*phase;
    var row: i32 = i32(floor(cycle))+6;
    var mass: f32 = -2.0;
    // Billows grow and curl about a drifting core. Smaller vortices
    // roll under the outer edge as the plume entrains clear air.
    var flow: vec3f = vec3f(x,scale,local.z);
    for (var j: i32 = -1; j<=2; j++) {
        var lobe: vec4f = textureLoad(lobesTex,vec2i(row+j,0),0);
        var q: vec3f = (flow-lobe.xyz)*lobe.w;
        var tip: vec3f = textureLoad(lobesTex,vec2i(row+j,1),0).xyz;
        var center: f32 = 0.363-length(q*vec3f(0.939,1.06,1.139));
        var hood: f32 = 0.256-length(q-1.17*tip);
        var curl: f32 = 0.187-length(q-tip*vec3f(-1.277,0.41,1.295)-vec3f(0.0,0.088,-0.093));
        var shoulder: f32 = 0.159-length(q-tip*vec3f(0.68,-0.63,1.43)-vec3f(0.137,0.127,-0.057));
        var flank: f32 = 0.178-length(q-tip*vec3f(-0.84,0.57,1.42)-vec3f(-0.138,0.11,-0.041));
        var d: f32 = max(max(center,max(hood,curl)),max(shoulder,flank));
        // Remove a lobe only after its contribution has gone to zero.
        var edge: f32 = abs(f32(j)-fract(cycle));
        mass = max(mass,d-smoothstep(1.43,2.0,edge)*0.72);
    }
    // Even with every noise sample at its maximum, the fringe adds
    // less than 0.175. Empty voxels cannot scatter or cast shadows.
    if (mass+0.175+0.119*uniforms.veil-0.069 < -0.004) { return vec4f(0.0); }
    var q: vec3f = vec3f(14.72*x+6.0*h,16.0*h-16.0*phase,16.61*local.z);
    var roll: f32 = cloudNoise(q+vec3f(1.3,0.414,9.9));
    var cap: f32 = cloudNoise(q+vec3f(0.71*roll));
    var w: vec3f = 2.0*q+vec3f(1.39*cap,1.74*roll,0.41+1.43*cap);
    var a: f32 = cloudNoise(w);
    var b: f32 = cloudNoise(2.0*w+vec3f(1.13*a));
    var c: f32 = cloudNoise(4.0*w+vec3f(2.41*b));
    var fringe: f32 = 0.143*(cap-0.52)+0.113*(a-0.49)+0.058*(b-0.51)+0.036*(c-0.46);
    var plume: f32 = mass+fringe+0.119*uniforms.veil-0.069;
    var envelope: f32 = (1.0-smoothstep(1.13,1.71,r/width))*smoothstep(0.001,0.054,h);
    envelope *= 1.0-smoothstep(0.319,0.382,max(abs(local.z),abs(local.x)*0.849));
    envelope *= 1.0-smoothstep(0.639,0.741,h);
    var d: f32 = smoothstep(-0.004,0.076,plume)*envelope;
    var charred: f32 = 0.263+0.441*cap+0.132*a+0.086*c;
    return vec4f(d,charred,fringe,plume);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
