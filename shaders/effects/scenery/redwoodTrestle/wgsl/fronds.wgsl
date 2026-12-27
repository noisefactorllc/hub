// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    mist: f32,
    foliage: f32,
    water: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Gently meandering coastal redwood ravine creek centerline.
fn creekCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

fn channelAt(p: vec2f) -> vec4f {
    var grid: vec2f = vec2f(clamp(p.x*32.0+255.5,0.001,510.999),wrapMod(p.y*32.0-0.5,768.0));
    var i: vec2i = vec2i(grid);
    var j: vec2i = vec2i(i.x,(i.y+1)%768);
    var f: vec2f = fract(grid);
    var a: vec4f = mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(landTex,j,0),textureLoad(landTex,j+vec2i(1,0),0),f.x);
    return mix(a,b,f.y);
}

// A single stem position for bark and crown, including the deck clearing.
fn treeRoot(row: f32, side: f32, fc: f32) -> vec3f {
    var r: f32 = wrapMod(row,6.0);
    var a: f32 = hash21(vec2i(vec2f(r*73.0+fc*31.0,side*190.0+50.0)));
    var b: f32 = hash21(vec2i(vec2f(r*117.0+fc*59.0,side*290.0+130.0)));
    var z: f32 = (row+0.5)*4.0;
    var x: f32 = creekCenterX(z)+side*(4.71+fc*2.23+1.15*(a-0.5));
    var depth: f32 = z+(b-0.5)*2.1;
    return vec3f(x,a,depth);
}
fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.y)/15;
    var j: f32 = f32(i32(pixel.y)%15);
    var row: f32 = f32(groupId/2)+floor(fract(uniforms.travel)*32.0)-3.0;
    var side: f32 = f32(groupId%2)*2.0-1.0;
    var id: f32 = wrapMod(row,32.0);
    var key: vec2f = vec2f(id,side);
    var seed: f32 = hash21(vec2i(key));
    var b: f32 = hash21(vec2i(key+vec2f(103.0,19.0)));
    var a: f32 = hash21(vec2i(key+vec2f(177.0,51.0+j)));
    var z: f32 = row*0.75+0.39*(seed-0.5);
    var x: f32 = creekCenterX(z)+side*(2.07+1.74*b);
    var bridge: f32 = wrapMod(z-0.45*x-1.5,PERIOD_Z)-12.0;
    if (abs(bridge)<1.64) { x += side*1.72; }
    var foot: vec3f = vec3f(x,channelAt(vec2f(x,z)).x-0.035,z);
    var t: f32 = TAU*fract(uniforms.time);
    var theta: f32 = j*2.39996+seed*TAU;
    var sweep: f32 = 0.046*sin(t*2.0+theta*0.24+id)+0.028*sin(t*5.0+x);
    var chord: vec3f = vec3f(cos(theta),0.17+0.067*j+0.22*a+sweep,sin(theta));
    var scale: f32 = (0.70+0.52*seed+0.27*a)*(1.09-0.024*j)*(0.86+0.27*sat(uniforms.foliage));
    var species: f32 = 0.09+a*0.86;
    if (b>0.68) { species += 1.0; }
    if (groupId>=64) {
        var cluster: i32 = groupId-64;
        var trunkRow: f32 = floor(fract(uniforms.travel)*6.0)+f32(cluster/4);
        var stem: vec3f = treeRoot(trunkRow,side,0.0);
        var clearance: f32 = abs(wrapMod(stem.z-0.45*stem.x-1.5,PERIOD_Z)-12.0);
        var treeId: f32 = wrapMod(trunkRow,6.0);
        var tier: f32 = f32((cluster/2)%2);
        a = hash21(vec2i(vec2f(treeId+side*17.0,j+tier*52.0)));
        b = hash21(vec2i(vec2f(treeId+side*131.0,83.0+tier)));
        foot = vec3f(stem.x,3.21+3.18*b+2.98*tier+0.35*(a-0.5),stem.z);
        if (clearance*0.9119215<1.94) { foot.y = 60.0; }
        var yaw: f32 = (j-7.0)*0.39+4.73*b;
        chord = vec3f(cos(yaw),0.13+0.49*(a-0.69)+0.043*sin(t*2.0+yaw+treeId),sin(yaw));
        species = 2.09+0.75*a;
        scale = 1.43+0.88*a+0.76*b;
    }
    var along: vec3f = normalize(chord);
    var lateral: vec3f = normalize(cross(along,vec3f(0.0,1.0,0.0)));
    var rise: vec3f = normalize(cross(lateral,along));
    var roll: f32 = (a-0.5)*1.37+sweep;
    if (species>2.0) { roll = 0.56*sin(j*4.06+a)+0.27; }
    var across: vec3f = lateral*cos(roll)+rise*sin(roll);
    var face: vec3f = normalize(cross(across,along));
    if (pixel.x < 1.0) { return vec4f(foot+0.5*along*scale,species); }
    if (pixel.x < 2.0) { return vec4f(along,0.5*scale); }
    if (pixel.x < 3.0) { return vec4f(across,0.14*scale); }
    var arch: f32 = 0.207+0.066*fract(species)+0.014*sin(17.03*species+2.0*t);
    if (species>2.0) { arch = 0.054+0.039*fract(species); }
    return vec4f(face,arch);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
