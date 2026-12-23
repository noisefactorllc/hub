// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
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
fn sunSlope() -> vec2f { return vec2f(0.419,0.604); }
fn airSun() -> vec3f { return normalize(vec3f(sunSlope().x,1.0,sunSlope().y)); }
fn underwaterSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75019); }
fn camera() -> vec3f {
    var t: f32 = tau();
    return vec3f((uniforms.drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(uniforms.altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
// Stereographic chart for the roof and the entire wraparound wall.
// Continue the chart below the waterline to eliminate a longitude seam.
fn shellCoord(p: vec3f) -> vec3f {
    return (p-vec3f(0.0,1.391,1.401))/vec3f(11.91,5.861,12.171);
}
fn chart(q: vec3f) -> vec2f {
    return vec2f(0.5)+q.xz*(0.337/max(0.101,length(q)+q.y));
}
fn chartPoint(uv: vec2f) -> vec3f {
    var s: vec2f = (uv-vec2f(0.5))/0.337;
    var r: f32 = dot(s,s);
    return vec3f(0.0,1.391,1.401)+vec3f(11.91,5.861,12.171)*vec3f(2.0*s.x,1.0-r,2.0*s.y)/(1.0+r);
}
// Dissolution follows bedding planes. Broad buttresses accumulate
// vertical calcite curtains where water runs off the lip of each bench.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec3f = chartPoint(pixel/vec2f(768.0));
    var v: vec2f = p.xz;
    var q: vec2f = v+vec2f(0.28*p.y,0.16*p.y);
    var warp: f32 = noise2(v*0.611)+0.37*noise2(q*1.791);
    var r: f32 = length(v);
    var n: vec2f = v/max(0.491,r);
    var k: f32 = 0.79*noise2(4.71*n)+0.251*noise2(9.13*n+vec2f(p.y*0.371));
    var joint: f32 = abs(noise2(n*11.71+vec2f(warp*0.53,p.y*0.197))-0.51);
    var shear: f32 = smoothstep(0.01,0.13,joint);
    var wall: f32 = smoothstep(4.7,10.19,r);
    var y: f32 = p.y+0.37*warp+0.191*sin(2.871*k+v.x*0.64)+0.037*noise2(q*3.11);
    var sheet: f32 = y*0.673+0.771*k+0.287*noise2(q*0.29);
    var strata: f32 = smoothstep(0.39,0.721,noise2(vec2f(1.1+q.x*0.13+q.y*0.22,sheet*2.39)));
    var stepY: f32 = abs(fract(sheet)-0.5);
    var hollow: f32 = 1.0-smoothstep(0.061,0.157,stepY);
    var rib: f32 = fbm(16.1*n+vec2f(0.113*y))+0.31*noise2(63.1*n+vec2f(0.177*y));
    var column: f32 = smoothstep(0.49,0.93,rib)*smoothstep(0.36,0.67,k+0.091*warp);
    var flute: f32 = abs(noise2(n*97.17+vec2f(0.14*y+0.33*warp))-0.5);
    var folds: f32 = column*(0.591+0.517*flute)*smoothstep(-0.1,2.11,p.y);
    var block: f32 = fbm(q*1.29+vec2f(warp*0.29));
    var fracture: f32 = abs(noise2(q*1.47+vec2f(0.21*warp))-0.514);
    var rubble: f32 = (block-0.52)*0.741+0.071*noise2(q*8.93);
    var ceiling: f32 = smoothstep(3.61,5.301,p.y);
    var pendant: f32 = sq(smoothstep(0.52,0.93,noise2(1.94*v)+0.17*block));
    var tooth: f32 = smoothstep(0.41,0.83,noise2(v*0.91));
    var rough: f32 = 0.16+0.75*(warp-0.651)+rubble*1.219;
    rough += wall*(0.931*k-0.47+0.171*strata-0.119*hollow+1.217*folds-0.371*(1.0-shear));
    rough += ceiling*(0.231+0.757*tooth)*(0.181+0.961*pendant);
    rough -= (1.0-smoothstep(0.007,0.083,fracture))*0.121;
    // Seams enlarge toward the mouth. Calcite gathers below their rims.
    var cone: vec2f = (v-vec2f(0.391,3.271))*vec2f(0.893,0.899);
    var spill: f32 = bell((length(cone)-3.391)*1.47);
    var channels: f32 = smoothstep(0.31,0.83,noise2(vec2f(2.291*v.x,0.871*v.y)));
    rough += spill*ceiling*(0.181+0.471*channels)*(0.211+pendant);
    // Clusters of flowstone grow from the lip. Narrow flutes on the
    // projecting side change the silhouette as well as the shaded relief.
    if (spill*ceiling>0.001) {
        var toothUV: vec2f = vec2f(1.81*v.x+0.27*v.y,2.71*v.y)+vec2f(0.36*block,0.51*warp);
        var id: vec2f = floor(toothUV);
        var seed: f32 = hashCell(vec2i(id));
        var local: vec2f = fract(toothUV)-vec2f(0.5);
        local += vec2f(seed-0.5,hashCell(vec2i(id+vec2f(11.0)))-0.5)*0.174;
        var fluteY: f32 = 0.27*noise2(41.31*local+id)+0.13*noise2(7.91*local);
        var rill: f32 = 1.0-smoothstep(0.024,0.421,length(local)*1.07);
        var limestone: f32 = (0.37+0.51*seed)*rill*(0.73+fluteY);
        rough += spill*ceiling*(limestone-0.114);
        folds = max(folds,limestone*ceiling*spill);
    }
    var moss: f32 = sat((noise2(0.87*v+vec2f(1.713*y,0.13*warp))-0.49)*1.7+0.16*block+0.21*(uniforms.foliage-0.68));
    return vec4f(clamp(rough,-0.591,1.931),folds,0.19+0.51*block+0.23*shear+0.061*strata,moss);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
