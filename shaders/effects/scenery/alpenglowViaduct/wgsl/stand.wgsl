// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    lamps: f32,
    mist: f32,
    pines: f32,
    dusk: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gorgeTex: texture_2d<f32>;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var uv: vec2f = vec2f((((p+vec2i(1000000000))%vec2i(1000000))*1031)%vec2i(1000000))*0.000001;
    var p3: vec3f = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    var term: vec3f = min(p3*(p3.yzx+vec3f(33.33)),vec3f(35.0));
    var pair: f32 = min(term.x+term.y,70.0);
    p3 += vec3f(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hash21(vec2i(round((i)*100.0))), hash21(vec2i(round((i + vec2f(1.0, 0.0))*100.0))), u.x),
               mix(hash21(vec2i(round((i + vec2f(0.0, 1.0))*100.0))), hash21(vec2i(round((i + vec2f(1.0, 1.0))*100.0))), u.x), u.y);
}

fn viaductX(z: f32) -> f32 {
    return 1.7 + 0.012 * z * z;
}
// Continuous filtering in world space keeps the same ledges under the firs
// and along the skyline at every camera elevation.
fn strata(tc: vec2f) -> vec4f {
    var pos: vec2f = clamp(tc*vec2f(0.80,0.75)-vec2f(0.5),vec2f(0.0,-96.0),vec2f(702.999,382.999));
    var ip: vec2i = vec2i(floor(pos))+vec2i(0,96);
    var f: vec2f = fract(pos);
    return mix(mix(textureLoad(gorgeTex,ip,0),textureLoad(gorgeTex,ip+vec2i(1,0),0),f.x),
               mix(textureLoad(gorgeTex,ip+vec2i(0,1),0),textureLoad(gorgeTex,ip+vec2i(1,1),0),f.x),f.y);
}

fn groundProfile(xz: vec2f) -> vec2f {
    return strata((xz+vec2f(66.0,40.0))*6.25).xy;
}

fn faceProfile(xy: vec2f) -> f32 {
    return strata((xy+vec2f(29.0,6.0))*vec2f(10.0,16.0)).z;
}

fn gorgeHeight(xz: vec2f) -> f32 {
    var h: vec2f = groundProfile(xz);
    if (xz.y > 12.0 && xz.y > faceProfile(vec2f(xz.x,h.y))+0.12) { return max(h.x,h.y); }
    return h.x;
}

// A world-space stand inventory. Precompute slope, bedding and clearances
// once per root instead of repeating height samples for every viewing ray.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2f = floor(pixel)-vec2f(36.0,32.0);
    var h: f32 = hash21(vec2i(round((cell*vec2f(7.3,11.7)+vec2f(2.1,4.3))*100.0)));
    var h2: f32 = hash21(vec2i(round((cell*vec2f(13.1,3.9)+vec2f(5.7,19.1))*100.0)));
    var h3: f32 = hash21(vec2i(round((cell*vec2f(3.7,17.1)+vec2f(17.3,8.9))*100.0)));
    var xz: vec2f = (cell+vec2f(0.38)+0.24*vec2f(h2,h3))*1.86;
    var y: f32 = gorgeHeight(xz);
    var dx: f32 = gorgeHeight(xz+vec2f(0.66,0.0))-y;
    var dz: f32 = gorgeHeight(xz+vec2f(0.0,0.66))-y;
    var slope: f32 = length(vec2f(dx,dz))*1.515;
    var high: f32 = smoothstep(14.0,20.0,y);
    var exposure: f32 = smoothstep(4.0,17.0,xz.x)*(1.0-high);
    var seed: f32 = noise2(xz*0.12);
    var tall: f32 = (2.6+3.74*h)*(0.73+0.38*sat(uniforms.pines))*(1.0-0.24*high)*(0.83+0.40*seed);
    tall *= 1.0-0.62*exposure;
    if (h < 0.036 || y < -3.48 || slope > 3.75+0.51*h2) { return vec4f(0.0); }
    if (xz.x>18.0 && xz.x<37.2 && y+tall>10.0 && xz.y < -6.0 && xz.y > -24.0) { return vec4f(0.0); }
    if (abs(xz.x-viaductX(xz.y))<1.83 && y<15.0 && (abs(xz.y)>13.0 || y+tall>6.32 || abs(wrapMod(xz.y,6.0)-3.0)>1.9)) { return vec4f(0.0); }
    return vec4f(xz,y-0.25,tall);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
