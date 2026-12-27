// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashPetal(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

// Pack overlapping cupped florets on the dome of a blossom.
// The outermost free ends contribute to both silhouette and relief.
fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/144.0;
    var p: vec2f = 2.0*fract(uv)-vec2f(1.0);
    var variant: f32 = floor(uv.x)+3.0*floor(uv.y);
    var r: f32 = length(p);
    var az: f32 = atan2(p.y,p.x);
    var best: f32 = -1.0;
    var shade: f32 = 0.0;
    var rib: f32 = 0.0;
    var hue: f32 = 0.0;
    for (var j: i32 = 0; j<8; j++) {
        var k: f32 = f32(j);
        var petals: f32 = 5.0+4.0*k;
        var a: f32 = az*(petals/6.2831853)+0.337*k+0.269*variant;
        var idx: f32 = floor(a+0.5);
        var wrap: f32 = idx-petals*floor(idx/petals);
        var seed: f32 = hashPetal(vec2i(vec2f(wrap+37.0*variant,k)));
        var angle: f32 = (a-idx+0.411*(seed-0.5))*6.2831853/petals;
        var center: f32 = 0.041+k*0.112+0.087*(seed-0.5);
        var u: f32 = r*sin(angle)*11.1;
        var v: f32 = (r*cos(angle)-center)*6.73;
        u += 0.157*cos(3.41*v+9.17*seed);
        var lip: f32 = 0.091*sin(11.3*u+seed)+0.057*sin(u*24.1);
        var q: f32 = (v-lip)*(v-lip)+u*u*(1.173-0.49*clamp(v,-1.0,1.0));
        if (q>1.0) { continue; }
        var height: f32 = 0.719*sqrt(max(0.0,1.0-center*center))+0.093*v+0.039*u*u+0.021*lip+0.077*seed;
        if (height>best) {
            best = height;
            rib = (0.53+0.47*sin(15.73*u+2.11*v))*(0.639+0.361*seed);
            shade = (0.477+0.563*v+0.231*sqrt(max(0.0,1.0-q)))*(0.641+0.811*seed);
            hue = seed;
        }
    }
    return vec4f(best,shade,rib,hue);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
