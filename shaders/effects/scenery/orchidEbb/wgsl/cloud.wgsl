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
    aperture: f32,
    sway: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;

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

fn bell(x: f32) -> f32 { return exp(-x*x); }

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// A raised rim, excavated floor and pale ejecta follow the spherical limb.
fn caldera(p: vec2f) -> vec2f {
    var u: vec2f = floor(p);
    var f: vec2f = fract(p);
    var c: vec2f = vec2f(hashCell(vec2i(u)),hashCell(vec2i(u+vec2f(7.0,131.0))));
    var d: vec2f = f-vec2f(0.33)-0.34*c;
    var r: f32 = length(d)/(0.091+0.279*c.x*c.y);
    var high: f32 = exp(-sq((r-0.917)*4.97));
    var floorLight: f32 = 1.0-smoothstep(0.39,0.917,r);
    return vec2f(0.441*high+floorLight*(1.19*d.x-0.359),exp(-3.07*r));
}

fn moon(base: vec3f, slope: vec2f) -> vec3f {
    var p: vec2f = (slope-vec2f(0.549,0.334))/0.342;
    var r: f32 = length(p);
    var sky: vec3f = base+vec3f(0.209,0.091,0.157)*exp(-3.67*max(0.0,r-0.919));
    if (r>=1.011) { return sky; }
    var z: f32 = sqrt(max(0.0,1.0-dot(p,p)));
    var n: vec3f = vec3f(p,z);
    var uv: vec2f = p+vec2f(0.269,-0.147)*z;
    var basin: f32 = fbm(uv*3.431+vec2f(z*0.313));
    var scar: f32 = fbm(uv*11.71+vec2f(2.831*basin));
    var high: f32 = smoothstep(0.443,0.611,0.56*basin+0.44*scar);
    var craters: vec2f = caldera(uv*4.879)+0.591*caldera(uv*13.1)+0.359*caldera(uv*27.31);
    var lit: f32 = sat(dot(n,normalize(vec3f(0.921,0.349,0.169))));
    var maria: vec3f = mix(vec3f(0.111,0.071,0.199),vec3f(0.917,0.571,0.741),high);
    var granite: vec3f = maria*(0.419+0.971*lit)*max(0.13,0.319+scar+craters.x);
    granite += vec3f(0.629,0.391,0.351)*craters.y+vec3f(0.291,0.133,0.209)*lit;
    var limb: f32 = exp(-sq((r-0.961)*16.91));
    granite += vec3f(0.419,0.217,0.419)*limb*(0.113+0.891*lit);
    granite += vec3f(0.931,0.511,0.533)*pow(lit,4.181)*(0.211+high);
    var phase: f32 = smoothstep(-0.713,0.971,p.x+0.168*p.y);
    return mix(sky,granite,(0.197+0.733*phase)*(1.0-smoothstep(0.981,1.011,r)));
}

// An illuminated layer above the offshore sea fog, composited in front of the moon.
fn draw(pixel: vec2f) -> vec4f {
    var slope: vec2f = pixel/vec2f(816.0,336.0)*vec2f(2.41,0.963)-vec2f(1.205,0.017);
    var ray: vec3f = normalize(vec3f(slope,1.0));
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var h: f32 = max(0.0,slope.y);
    var sky: vec3f = mix(vec3f(0.613,0.327,0.469),vec3f(0.179,0.113,0.261),smoothstep(0.019,0.561,h));
    sky += vec3f(0.197,0.083,0.061)*bell((slope.x-0.753)*2.41)*exp(-3.721*h);
    sky = moon(sky,slope);
    var gap: f32 = smoothstep(0.016,0.093,h)*(1.0-smoothstep(0.219,0.573,h));
    if (gap<=0.0) { return vec4f(sky,1.0); }
    var through: f32 = 1.0;
    var haze: vec3f = vec3f(0.0);
    var wind: vec3f = vec3f(0.111*sin(t),0.0,0.063*cos(t));
    for (var i: i32 = 0; i<9; i++) {
        var dist: f32 = 3.07+f32(i)*0.77;
        var p: vec3f = ray*dist+wind;
        var q: vec3f = p*vec3f(0.101,0.377,0.147);
        var eddy: vec2f = volumeAt(q);
        var wisps: f32 = volumeAt(q*3.71+vec3f(0.113*eddy.x)).x;
        var height: f32 = (p.y-1.177-0.243*sin(1.811*q.x))/0.41;
        var density: f32 = sat(3.81*(eddy.x-0.469)+0.771*(wisps-0.41)-0.631*height*height);
        var a: f32 = density*gap*(0.47+0.39*uniforms.veil);
        var lit: f32 = sat(0.571+0.17*height-0.083*eddy.y);
        var dusk: vec3f = mix(vec3f(0.251,0.131,0.269),vec3f(1.34,0.574,0.461),lit);
        haze += dusk*a*through;
        through *= 1.0-a;
    }
    return vec4f(haze+through*sky,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
