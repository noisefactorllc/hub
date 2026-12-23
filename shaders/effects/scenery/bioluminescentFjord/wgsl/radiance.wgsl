// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    biolum: f32,
    snow: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var profileTex: texture_2d<f32>;
@group(0) @binding(2) var curtainTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }

fn cell(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn axisX(z: f32) -> f32 {
    var a: f32 = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
fn kayak() -> vec3f {
    var z: f32 = PERIOD_Z*fract(uniforms.travel);
    var t: f32 = TAU*fract(uniforms.time);
    return vec3f(0.57*axisX(z)+1.44*(uniforms.drift-0.5)+0.12*sin(t),1.584+0.61*(uniforms.altitude-0.5)+0.041*cos(2.0*t),z);
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hash21(cell(i)), hash21(cell(i + vec2f(1.0, 0.0))), u.x),
               mix(hash21(cell(i + vec2f(0.0, 1.0))), hash21(cell(i + vec2f(1.0, 1.0))), u.x), u.y);
}

fn curtains(d: vec3f, ix: i32) -> vec3f {
    if (d.y<0.064) { return vec3f(0.0); }
    var el: f32 = asin(d.y);
    var col: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<28; i++) {
        var sheet: vec4f = textureLoad(curtainTex,vec2i(ix,i),0);
        var z: f32 = f32(i)/27.0;
        var fold: f32 = el-sheet.x;
        var echo: f32 = sheet.z+0.21*el;
        col += vec3f(0.006,0.017,0.018)*exp(-sq(echo*18.3))*sheet.w;
        if (abs(fold)>0.131) { continue; }
        var weight: f32 = exp(-sq(fold*34.0));
        var lower: f32 = smoothstep(0.27,0.47,z)*exp(-4.63*max(0.0,z-0.48));
        var edge: f32 = exp(-sq((z-0.46)*10.8));
        var green: vec3f = vec3f(0.047,0.356,0.186)*lower+vec3f(0.127,0.216,0.091)*edge;
        var violet: vec3f = vec3f(0.073,0.019,0.122)*exp(-sq((z-0.763)*4.1));
        col += (green+violet)*(weight*sheet.y);
    }
    return col*uniforms.aurora*0.212*smoothstep(0.064,0.198,d.y);
}
fn elevation(x: i32, i: i32) -> f32 {
    return textureLoad(profileTex,vec2i(x,i/4),0)[i%4];
}
fn relief(q: vec2f) -> f32 {
    var f: vec2f = fract(q);
    var x: i32 = i32(q.x);
    var i: i32 = i32(q.y);
    return mix(mix(elevation(x,i),elevation(x+1,i),f.x),mix(elevation(x,i+1),elevation(x+1,i+1),f.x),f.y);
}

fn draw(pixel: vec2f) -> vec4f {
    var az: f32 = (pixel.x/992.0-0.5)*1.92;
    var grade: f32 = pixel.y/496.0*1.001-0.081;
    var along: vec2f = vec2f(sin(az),cos(az));
    var d: vec3f = normalize(vec3f(along.x,grade,along.y));
    var eye: vec3f = kayak();
    var ix: i32 = i32(pixel.x);
    var prev: f32 = -1.0;
    var endRow: i32 = 48;
    if (grade>textureLoad(curtainTex,vec2i(ix,28),0).x) { endRow = 0; }
    for (var j: i32 = 0; j<endRow; j++) {
        var h: vec4f = textureLoad(profileTex,vec2i(ix,j),0);
        h -= vec4f(eye.y)+(vec4f(28.0,28.5,29.0,29.5)+vec4f(f32(j)*2.0))*grade;
        if (max(max(h.x,h.y),max(h.z,h.w))>=0.0) {
            for (var k: i32 = 0; k<4; k++) {
                if (h[k]>=0.0) {
                    var i: f32 = f32(j*4+k)-h[k]/max(0.0001,h[k]-prev);
                    var dist: f32 = 28.0+0.5*i;
                    var p: vec3f = vec3f(eye.x+dist*along.x,eye.y+grade*dist,dist*along.y+0.57*cos(TAU*uniforms.travel));
                    var q: vec2f = clamp(vec2f(f32(ix),i),vec2f(2.0),vec2f(988.0,188.0));
                    var x: f32 = relief(q+vec2f(1.0,0.0))-relief(q-vec2f(1.0,0.0));
                    var z: f32 = relief(q+vec2f(0.0,1.0))-relief(q-vec2f(0.0,1.0));
                    var u: vec2f = vec2f(p.x-0.44*p.y,p.z+0.51*p.y);
                    var crag: f32 = noise2(u*1.95);
                    var grit: f32 = noise2(u*6.23);
                    var n: vec3f = normalize(vec3f(-x/(dist*0.00387)+crag-0.5,0.96,-z+grit-0.5));
                    var key: f32 = sat(dot(n,normalize(vec3f(-0.66,0.39,-0.71))));
                    var frost: f32 = smoothstep(1.27,12.4,p.y)*(0.26+0.96*n.y+0.27*crag+0.24*grit);
                    var mask: f32 = smoothstep(0.513,0.895,frost+0.75*(uniforms.snow-0.5));
                    var gneiss: vec3f = vec3f(0.012,0.015,0.021)*(0.43+grit+0.74*crag);
                    var ice: vec3f = vec3f(0.139,0.158,0.192)*(0.35+0.63*grit);
                    var color: vec3f = mix(gneiss,ice,mask)*(0.427+key);
                    var air: f32 = 0.57*smoothstep(34.0,119.0,dist);
                    return vec4f(mix(color,vec3f(0.026,0.043,0.081),air),dist);
                }
                prev = h[k];
            }
        }
        prev = h.w;
    }
    var t: f32 = TAU*fract(uniforms.time);
    var sky: vec3f = mix(vec3f(0.059,0.083,0.149),vec3f(0.003,0.007,0.027),smoothstep(0.0,0.57,d.y));
    var uv: vec2f = vec2f(az,d.y)*89.0;
    var s: vec2f = floor(uv);
    var star: f32 = hash21(cell(s));
    if (star>0.857) {
        var r: vec2f = fract(uv)-vec2f(0.19)-0.62*vec2f(hash21(cell(s+vec2f(1.0))),hash21(cell(s+vec2f(6.0))));
        sky += vec3f(0.39,0.44,0.512)*exp(-dot(r,r)*194.0)*uniforms.stars*(0.68+0.32*sin(2.0*t+14.1*star));
    }
    return vec4f(sky+curtains(d,ix),156.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
