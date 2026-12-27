// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    storm: f32,
    curl: f32,
    ferrous: f32,
    sway: f32,
    charge: f32,
    buoyancy: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;
@group(0) @binding(3) var rangeTex: texture_2d<f32>;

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
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn sweep() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(d: f32) -> f32 { return exp(-d*d); }

fn west() -> vec3f { return normalize(vec3f(0.279,0.039,1.0)); }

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
// The same spiralling tower field lights the dunes and every chrome lobe.
fn thunderhead(v: vec2f, h: f32, t: f32, low: vec3f) -> vec3f {
    var disk: vec2f = v/(0.26+1.69*h);
    var cell: vec2f = disk-vec2f(0.347,0.974);
    var r: f32 = length(cell);
    var q: vec2f = turn(cell,-1.61/(0.251+r)+0.161*cos(t));
    var wind: vec3f = vec3f(0.119*cos(t),0.079*sin(t),0.137*sin(t));
    var a: vec3f = vec3f(0.441*q.x,0.817*h,0.451*q.y)+wind;
    var n: vec2f = volumeAt(a);
    var m: vec2f = volumeAt(a*3.47+vec3f(0.097*n.x,0.217*n.x,0.241*n.x));
    var detail: vec2f = volumeAt(a*11.7+vec3f(0.14*m.x));
    var roll: f32 = n.x*0.49+m.x*0.36+0.15*detail.x;
    var fracture: f32 = exp(-sq((cell.x+0.657)*3.29)-sq((cell.y-0.057)*3.01));
    var pressure: f32 = smoothstep(0.06,0.31,h);
    var front: f32 = smoothstep(0.041,0.136,h+0.19*(roll-0.51));
    var tower: f32 = exp(-sq((r-0.483)*4.26));
    var pulse: f32 = 0.89+0.17*sin(3.0*t)+0.277*pow(0.5+0.5*cos(11.0*t),9.0);
    var optical: f32 = 0.0;
    var lit: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<7; j++) {
        var d: f32 = f32(j)/6.0;
        var p: vec3f = a+vec3f(q.x,1.31,q.y)*0.169*d;
        var puff: vec2f = volumeAt(2.14*p+vec3f(0.193*n.x,0.091*m.x,0.142*roll));
        var curlField: vec2f = volumeAt(6.61*p+vec3f(0.231*puff.x));
        var mass: f32 = 0.561*roll+0.281*puff.x+0.158*curlField.x;
        var dense: f32 = smoothstep(0.273,0.66,mass+0.117*uniforms.storm-0.184*fracture+0.21*d);
        var edge: f32 = sat(0.43+0.119*puff.y+0.098*m.y+0.046*curlField.y-0.44*d);
        var shine: f32 = (0.12+1.31*sq(edge))*exp(-2.3*max(0.0,mass-0.43));
        var haze: vec3f = vec3f(0.019,0.017,0.041)*(0.59+0.67*detail.x+0.44*mass);
        haze += vec3f(0.219,0.166,0.319)*shine*(0.371+1.79*tower+0.66*detail.x);
        haze += vec3f(0.793,0.549,1.37)*pulse*(0.221+shine)*(1.71*fracture+0.91*pow(tower,6.0)*sq(edge));
        var opacity: f32 = (1.0-optical)*dense;
        lit += opacity*haze;
        optical += opacity;
        if (optical>0.991) { break; }
    }
    var silver: vec3f = vec3f(2.31,1.93,3.41)*pulse*fracture*exp(-5.21*sq(roll));
    var sky: vec3f = lit+silver+(1.0-optical)*vec3f(0.169,0.117,0.28);
    sky *= 0.43+0.81*sq(detail.x)+0.093*sat(detail.y);
    var rip: f32 = volumeAt(vec3f(v.x*3.11,v.y*3.17+23.0*h,fract(uniforms.time))).x;
    var scud: f32 = smoothstep(0.311,0.633,rip+0.39*(roll-0.5));
    var sunsetCloud: vec3f = low*(0.26+0.511*scud);
    sky += sunsetCloud*(1.0-pressure)*(0.046+0.39*sq(1.0-roll));
    var sunbreak: f32 = exp(-5.73*sq(h-0.537)-6.31*sq(v.x+0.39)-4.21*sq(v.y+0.74));
    sky += vec3f(1.21,1.19,1.47)*sunbreak*sq(roll)*smoothstep(0.17,0.71,detail.x);
    return mix(sunsetCloud,sky,front);
}
// The panorama is sampled by the eye, sand and curved metallic surfaces.
// Pack extra rows around the horizon to resolve the afterglow in reflections.
fn draw(pixel: vec2f) -> vec4f {
    var w: f32 = (pixel.x/1728.0-0.5)*2.0;
    var theta: f32 = w*(1.183+1.95859265*abs(w));
    var q: f32 = 2.0*pixel.y/512.0-1.0;
    var h: f32 = q*(0.271+0.729*abs(q));
    var v: vec2f = vec2f(sin(theta),cos(theta));
    var plane: vec2f = v*sqrt(sat(1.0-h*h));
    if (h<= -0.193) {
        var grain: f32 = fbm(plane*17.1+vec2f(h*31.3,0.0));
        var soil: vec3f = vec3f(0.017,0.011,0.021)*(0.37+sq(grain));
        soil += vec3f(0.47,0.011,0.003)*bell((grain-0.71)*81.3)*sq(grain);
        return vec4f(soil,1.0);
    }
    var t: f32 = sweep();
    var dx: f32 = length(v-normalize(west().xz));
    var light: f32 = 0.51+1.117*uniforms.sunset;
    var amber: f32 = bell(dx*2.53)*bell((h-0.031)*7.71);
    var low: vec3f = vec3f(0.417,0.211,0.284)+vec3f(1.49,0.34,0.061)*uniforms.sunset*bell((h-0.075)*13.1)*smoothstep(0.1,0.91,-v.y)+light*vec3f(4.61,0.799,0.081)*amber;
    var disc: f32 = length(vec3f(plane.x,h,plane.y)-west());
    low += light*(vec3f(19.11,11.21,3.31)*bell(disc*83.31)+vec3f(4.11,2.11,0.571)*bell(disc*17.1));
    var color: vec3f = low;
    if (h>0.0) { color = thunderhead(plane,h,t,low); }
    if (h < 0.217) {
        var ranges: vec3f = textureLoad(rangeTex,vec2i(i32(pixel.x),0),0).xyz;
        for (var i: i32 = 0; i<3; i++) {
            var k: f32 = f32(i);
            var ridge: f32 = ranges[i];
            var depth: f32 = ridge-h;
            if (depth<0.0) { continue; }
            var dir: vec2f = vec2f(v.x*27.71,v.y*15.71+37.19*h);
            var g: f32 = fbm(dir+vec2f(k*11.71));
            var teeth: f32 = noise2(dir*3.71+vec2f(g));
            var flank: f32 = fbm(vec2f(v.x*137.31+131.31*h,11.9*h)+vec2f(3.17*g));
            var ice: f32 = sq(sat(1.0-depth*17.31))*sq(flank+0.19);
            ice += sq(sat(1.0-depth*11.37))*noise2(vec2f(v.x*211.0+111.0*h,g*1.73+7.0*h));
            var rock: vec3f = vec3f(0.033,0.021,0.073)+vec3f(0.117,0.091,0.207)*ice;
            var serration: f32 = pow(sat(flank),3.71)*ice;
            rock *= 0.39+0.711*teeth;
            rock += vec3f(0.21,0.17,0.291)*serration;
            var air: f32 = (0.29-0.097*k)*(1.0-0.491*ice);
            var dust: f32 = smoothstep(0.03,0.09,depth);
            var glow: vec3f = min(low*0.373+vec3f(0.0,0.017,0.114),vec3f(0.651,0.287,0.341));
            var peak: vec3f = mix(rock,glow,air+0.117*dust)+vec3f(0.119,0.083,0.131)*pow(sat(ice*0.97),4.21);
            color = mix(color,peak,smoothstep(0.0,0.0031,depth));
        }
        var base: f32 = fbm(plane*17.1+vec2f(h*31.3,0.0));
        var sand: vec3f = vec3f(0.017,0.011,0.021)*(0.37+sq(base));
        sand += vec3f(0.47,0.011,0.003)*bell((base-0.71)*81.3)*sq(base);
        if (h<0.039) {
            // A windblown succession of fine ridges below the mountain line.
            var scud: f32 = fbm(v*vec2f(11.4,37.71)+vec2f(2.71*h+0.31*cos(t),127.0*h));
            for (var i: i32 = 0; i<4; i++) {
                var k: f32 = f32(i);
                var slope: f32 = noise2(v*9.71+vec2f(3.791*k,1.711*k));
                var row: f32 = fbm(vec2f(v.x*91.7+v.y*163.3+1.33*k,h*49.17+17.11*k));
                var crest: f32 = 0.009*(row-0.49)+0.033*scud+0.043*(slope-0.71)+0.011*(noise2(v*57.31+vec2f(13.71*k))-0.5)-0.023*k;
                var gap: f32 = crest-h;
                var edge: f32 = smoothstep(0.0,0.004,gap);
                var ash: vec3f = vec3f(0.193,0.119,0.191)*(1.071-0.131*k);
                ash *= 0.23+0.43*scud+0.89*smoothstep(0.0,0.029,gap);
                ash += vec3f(0.59,0.451,0.631)*sq(scud)*bell(gap*211.0);
                var thread: f32 = noise2(vec2f(v.x*131.71+v.y*170.39+31.71*k,gap*623.11+1.77*row));
                var ridgeLine: f32 = bell((gap-0.007-0.017*row)*319.0);
                var trough: f32 = bell((gap-0.004-0.019*row)*183.0);
                ash *= 0.69+0.24*row+0.227*thread+0.15*scud-0.171*trough;
                ash += vec3f(0.371,0.331,0.43)*ridgeLine*sq(scud);
                ash += vec3f(0.93,0.147,0.037)*uniforms.charge*pow(sat(thread*row*1.39),9.0);
                color = mix(color,ash,edge);
            }
        }
        color = mix(color,sand,smoothstep(0.117,0.193,-h));
    }
    return vec4f(color,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
