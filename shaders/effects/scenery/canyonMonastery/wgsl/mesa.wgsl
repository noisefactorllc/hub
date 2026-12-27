// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    lamps: f32,
    sunlight: f32,
    haze: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn camera() -> vec3f {
    var t: f32 = tau();
    var z: f32 = 3.931*uniforms.approach-2.661;
    return vec3f(-1.691+0.601*(uniforms.travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*uniforms.altitude+0.056*sin(8.0*t),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.49,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.241);
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    var yz: vec2f = turn(vec2f(p.y,1.029-0.347*tall),0.011+0.061*(0.5-uniforms.altitude)+0.026*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.202-0.098*(uniforms.travel-0.5)-0.154*tall);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}


fn keyLight() -> vec3f { return normalize(vec3f(-1.131,0.417,1.0)); }
fn faceX(z: f32) -> f32 { return 3.917-0.307*z; }
fn lip(z: f32) -> f32 {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
fn meander(z: f32) -> f32 {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}
fn bench(z: f32) -> f32 {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}
// Sample the two walls in vertical sections. Terraces follow bedding
// planes, with channels along the joints and talus against the foot.
fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = 16.0*exp(pixel.x*0.00290)-21.0;
    var y: f32 = pixel.y*0.086667-20.0;
    var p: vec2f = vec2f(z,y);
    var beds: f32 = fbm(p*vec2f(0.061,0.117));
    var dip: f32 = y-0.037*z+1.19*beds;
    var strata: f32 = fbm(vec2f(z*0.113,dip*1.317));
    var fault: f32 = noise2(p*vec2f(0.271,0.031));
    var flute: f32 = noise2(vec2f(z*1.17+y*0.136+0.51*beds,y*0.109));
    var plate: f32 = 0.91*noise2(p*vec2f(0.063,0.026))+0.091*strata;
    var bedding: f32 = smoothstep(0.11,0.36,fract(0.213*dip+0.271*beds));
    var ledge: f32 = (1.0-smoothstep(0.69,0.997,fract(0.213*dip+0.271*beds)))*bedding;
    var cut: f32 = 1.07*ledge+0.971*strata+0.234*noise2(p*2.11);
    var block: f32 = 0.5-abs(fault-0.5);
    var cleft: f32 = 1.31*flute+4.63*block+0.241*fbm(p*1.31);
    var crest: f32 = 2.11+12.31*noise2(vec2f(z*0.043,3.1))+0.43*cut;
    var stepBack: f32 = 9.61*smoothstep(crest-1.21,crest+1.107,y)+29.3*smoothstep(crest+2.671,crest+4.61,y);
    var river: f32 = meander(z);
    var splay: f32 = 0.271*flute+0.641*cut+0.341*fault;
    var apron: f32 = exp(-max(0.0,y+13.03)*(0.263+0.169*splay));
    var west: f32 = -29.17-0.39*z+7.414*sin(0.179*z+0.17)+9.17*(plate-0.5);
    var terrace: f32 = smoothstep(0.0,0.096,fract(0.121*dip+0.071*flute));
    var blocks: f32 = smoothstep(0.316,0.467,fault+0.173*block);
    west += 3.791*blocks-1.36*terrace+(cut-1.07)*1.49+cleft-2.1-stepBack-max(0.0,y-crest-4.01)*4.0;
    west = mix(min(west,river-2.1),river-1.33-0.63*strata-0.47*fault,apron);
    west += 31.0*smoothstep(106.0,147.0,z)*(1.0-smoothstep(crest,crest+3.71,y));
    var right: f32 = faceX(z)+bench(z)+0.31;
    var top: f32 = 9.9+8.77*plate+2.11*cut-11.91*smoothstep(48.0,81.71,z);
    var recess: f32 = 0.681+0.737*noise2(vec2f(z*0.071,y*0.031));
    var ribs: f32 = (0.731*cut+0.81*cleft-2.63)*(0.73+0.571*uniforms.erosion);
    right -= ribs*recess+3.87*(fbm(p*vec2f(0.131,0.062))-0.431);
    right += 9.11*smoothstep(top-1.731,top+0.973,y)+61.0*smoothstep(top,top+4.0,y);
    right = mix(max(right,river+2.191),river+1.31+0.481*strata+0.53*fault,apron);
    if (z<6.291) { right = max(right,faceX(z)+1.113); }
    if (z>12.4 && z<35.41 && y> -8.71) { right = mix(right,max(right,faceX(z)+bench(z)-0.44-0.39*strata),smoothstep(-8.71,-3.71,y)); }
    if (z<12.4 && y< -0.159) { right = mix(right,min(right,faceX(z)+lip(z)+0.53+0.167*y-0.411*cut),smoothstep(0.159,0.71,-y)); }
    var debris: f32 = noise2(p*vec2f(1.731,0.971)+vec2f(2.071*flute,0.431*beds));
    var riprap: f32 = smoothstep(3.71,9.31,-y)*(1.0-smoothstep(10.91,12.99,-y));
    west += riprap*(1.181*blocks+2.391*debris+1.13*cut-2.211);
    right -= riprap*(1.091*ledge+2.911*debris+0.91*cleft-3.11);
    return vec4f(west,right,strata,cleft);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
