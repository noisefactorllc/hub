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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var atlasTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn stormDir() -> vec3f { return normalize(vec3f(0.47, 0.42, 0.82)); }

fn stormSurges(t: f32) -> vec2f {
    var s1: f32 = pow(sat(0.46 + 0.54 * sin(t - 0.45) + 0.24 * sin(3.0 * t + 0.55)), 2.8);
    var s2: f32 = pow(sat(0.42 + 0.58 * cos(2.0 * t + 1.05)), 3.6);
    return vec2f(s1, s2);
}

fn fieldAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(atlasTex,i,0),textureLoad(atlasTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(atlasTex,i+vec2i(0,1),0),textureLoad(atlasTex,i+vec2i(1,1),0),f.x),f.y);
}
// March through a sloping deck of low scud, lit from within the storm.
// Wind shear varies with height and the optical depth tracks the flash.
fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/vec2f(576.0,288.0);
    var dir: vec2f = (uv-vec2f(0.5,0.137))*vec2f(2.847,1.261);
    var fold: f32 = clamp(dir.y-0.713,0.0,0.291);
    dir.y = min(dir.y,0.713)+fold/(1.0-fold*2.983);
    var t: f32 = loopTime();
    var surge: vec2f = stormSurges(t);
    var wind: vec2f = vec2f(cos(t),sin(t));
    var source: vec2f = vec2f(0.514,0.516);
    var charge: f32 = (0.31+0.71*uniforms.ion)*(0.7+0.97*surge.x);
    var halo: f32 = ridge(length((dir-source)*vec2f(1.0,1.2)),0.276);
    var vein: f32 = ridge(dir.y-0.322-0.45*dir.x,0.117)*ridge(dir.x-0.351,0.43);
    var high: vec3f = vec3f(0.042,0.073,0.071);
    var sage: vec3f = vec3f(0.621,0.877,0.679);
    var sky: vec3f = mix(vec3f(0.339,0.463,0.377),high,smoothstep(-0.066,0.587,dir.y));
    sky += sage*charge*(0.713*halo+0.383*vein);
    var color: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var q0: vec2f = dir*vec2f(3.613,5.39)+vec2f(3.141,0.292)+0.169*wind;
    var shear: vec4f = fieldAt(q0*0.573+vec2f(2.513,0.411));
    q0 += (shear.xy-vec2f(0.49))*0.59;
    var bank: vec4f = fieldAt(q0);
    var billow: vec4f = fieldAt(q0*2.391+0.297*bank.zx+0.171*wind.yx);
    var lint: vec4f = fieldAt(q0*6.379+0.473*billow.xy);
    var depth0: f32 = 0.714*bank.x+0.413*billow.y+0.211*lint.x;
    var wall: f32 = 0.518+0.179*halo+0.064*vein+0.957*max(0.0,0.393-dir.y);
    var offset: f32 = fract(52.982*fract(dot(pixel,vec2f(0.06711056,0.00583715))));
    var fromLight: vec2f = normalize(source-dir+vec2f(0.0001));
    for (var k: i32 = 0; k<10; k++) {
        var d: f32 = (f32(k)+offset)/10.0;
        var q: vec2f = q0*(1.0+0.042*d)+vec2f(0.41,-0.117)*d;
        var scud: vec4f = fieldAt(q+vec2f(0.53*d,0.211));
        var curl: vec2f = (scud.zy-vec2f(0.47))*0.183;
        var detail: vec4f = fieldAt(q*2.61+curl+vec2f(0.31*d,0.33)+wind.yx*0.271);
        var vapor: f32 = 0.653*depth0+0.393*scud.x+0.319*detail.y+0.101*scud.z;
        var limit: f32 = wall+0.31-0.241*d;
        var density: f32 = smoothstep(limit-0.121,limit+0.089,vapor);
        density *= smoothstep(-0.02,0.241,dir.y);
        if (density<0.001) { continue; }
        var top: vec4f = fieldAt(q+fromLight*0.117+vec2f(0.53*d,0.211));
        var edge: f32 = sat((limit-vapor)*4.77+0.61);
        var penumbra: f32 = exp(-5.971*max(0.0,top.x+0.21*top.y-limit+0.201));
        var rim: f32 = sat(0.731+1.211*(scud.x-top.x))*penumbra;
        var contrast: f32 = 0.411*rim+0.357*d+0.211*detail.x+0.33*edge;
        var base: vec3f = mix(vec3f(0.007,0.014,0.017),vec3f(0.153,0.214,0.169),sat(contrast));
        var scatter: vec3f = sage*(0.23+0.871*rim)*(0.781*halo+0.367*vein+0.076*surge.y)*charge;
        var depth: f32 = 1.0-exp(-0.8556*density);
        color += (base+scatter*(0.18+0.463*d*d+0.159*edge))*(through*depth);
        through *= 1.0-depth;
        if (through<0.002) { break; }
    }
    sky = color+sky*through;
    var stripe: f32 = dir.x-0.43*dir.y;
    var fall: f32 = fract(uniforms.time);
    var rain: vec2f = vec2f(stripe*9.4,dir.y*1.471);
    var sheet: f32 = mix(fieldAt(rain+vec2f(0.0,fall)).x,fieldAt(rain+vec2f(0.0,fall-1.0)).x,smoothstep(0.0,1.0,fall));
    var mist: f32 = smoothstep(0.237,0.794,sheet)*(1.0-smoothstep(-0.173,0.237,dir.y));
    sky = mix(sky,vec3f(0.167,0.217,0.191),mist*0.47);
    var opening: f32 = 1.0-smoothstep(0.053,0.381,dir.y+0.11*(billow.x-0.5)+0.19*(bank.y-0.45));
    var air: vec3f = vec3f(0.254,0.37,0.319)*(0.70+0.471*sheet);
    sky += air*(0.093+0.84*opening+0.141*billow.z);
    sky += sage*charge*0.113*vein*(0.433+0.611*lint.x);
    return vec4f(sky,through);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
