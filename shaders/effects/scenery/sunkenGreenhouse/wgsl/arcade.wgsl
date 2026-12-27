// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    foliage: f32,
    daylight: f32,
    steam: f32,
    ripple: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gardenTex: texture_2d<f32>;
@group(0) @binding(2) var lightTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(a: f32) -> f32 { return exp(-a*a); }
@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn palmView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var w: f32 = season();
    return vec3f(-1.417+0.846*(uniforms.travel-0.5)+0.137*sin(w*2.0),0.119+uniforms.altitude*0.199,-0.411+1.071*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.38);
    // Keep the drifting lens between the stone rails and below the vault.
    var run: f32 = max(0.0,abs(eye.z)-1.26);
    var travelLimit: f32 = mix(7.46,14.06,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),1.26)+run/(1.0+run/travelLimit));
    var reach: f32 = max(0.0,abs(eye.x)-2.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),2.0)+reach/(1.0+reach/0.58));
    var headroom: f32 = 3.551+sqrt(3.07*3.07-eye.x*eye.x)-1.12;
    var rise: f32 = max(0.0,eye.y-1.12);
    eye.y = max(0.077,min(1.12,eye.y)+rise/(1.0+rise/headroom));
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var mobile: f32 = 1.0-smoothstep(0.68,1.49,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.987-0.081*mobile),-0.212-0.047*(uniforms.altitude-0.5)-0.091*mobile);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.233-0.151*mobile-0.171*(uniforms.travel-0.5));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,max(0.013,xz.y)));
    if (!rigChanged()) { return localRay; }
    localRay = normalize(vec3f(xz.x,yz.x,xz.y));
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn sunDir() -> vec3f { return normalize(vec3f(-0.047+0.143*(uniforms.daylight-0.5),0.547,1.0)); }
fn bark(q: vec2f) -> vec4f {
    var pos: vec2f = fract(q/3.0)*512.0-vec2f(0.5);
    var i: vec2i = (vec2i(floor(pos))+vec2i(512))%vec2i(512);
    var j: vec2i = (i+vec2i(1))%vec2i(512);
    var a: vec4f = mix(textureLoad(gardenTex,i,0),textureLoad(gardenTex,vec2i(j.x,i.y),0),fract(pos.x));
    var b: vec4f = mix(textureLoad(gardenTex,vec2i(i.x,j.y),0),textureLoad(gardenTex,j,0),fract(pos.x));
    return mix(a,b,fract(pos.y));
}
fn grid(x: f32, w: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(max(0.0,w-aa),w+aa,abs(fract(x+0.5)-0.5));
}
fn smoothBand(d: f32, w: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(w-aa,w+aa,abs(d));
}
fn exitRoof(eye: vec3f, ray: vec3f) -> f32 {
    var o: vec2f = eye.xy-vec2f(0.0,3.551);
    var a: f32 = max(0.000001,dot(ray.xy,ray.xy));
    var b: f32 = dot(ray.xy,o);
    var disc: f32 = b*b-a*(dot(o,o)-3.281*3.281);
    if (disc<0.0) { return 10000.0; }
    var t: f32 = (sqrt(disc)-b)/a;
    if (t<=0.0 || eye.y+t*ray.y<3.551) { return 10000.0; }
    return t;
}
// Each iron hoop spans a bay. Copper purlins separate the panes.
// Direct and reflected views and the sun projection use the same cells.
// Integrate a narrow line across a pixel with a smooth filter.
// Subpixel strands lose opacity in proportion to their projected area.
fn filament(x: f32, radius: f32, width: f32) -> f32 {
    var d: f32 = abs(fract(x+0.5)-0.5);
    var halfSpan: f32 = clamp(width,0.0001,0.49);
    var front: f32 = smoothstep(-halfSpan,halfSpan,d+radius);
    var back: f32 = smoothstep(-halfSpan,halfSpan,d-radius);
    return front-back;
}

fn panes(p: vec3f, extent: vec2f) -> vec4f {
    var a: f32 = atan2(p.x,max(0.0001,p.y-3.551));
    var cell: vec2f = vec2f((p.z-1.611)*(7.0/3.71),a*5.729578+9.0);
    var aa: f32 = max(extent.x,extent.y);
    var major: f32 = filament(cell.x/7.0,0.025,extent.x/3.71);
    var rim: f32 = max(major,filament(cell.y/3.0,0.023,extent.y*0.5821));
    var rail: f32 = filament(cell.x,0.023,extent.x*1.887);
    var hoop: f32 = filament(cell.y,0.023,extent.y*1.7463);
    var sash: f32 = max(rim,max(rail,hoop));
    var key: f32 = hashCell(vec2i(floor(cell)));
    var keep: f32 = smoothstep(0.401,0.412,key);
    var chip: f32 = fract(cell.x)+fract(cell.y)*0.71;
    if (key>0.17 && key<0.34) { keep = smoothstep(1.09-aa,1.09+aa,chip); }
    var bead: f32 = filament(abs(fract(cell.x/7.0+0.5)-0.5)*2.0-0.037,0.004,0.5391*extent.x)*major;
    return vec4f(sash,rim,keep,bead);
}
// Rounded end of the nave. The wall and dome meet with a common
// tangent at the spring line and a continuous meridian at each mullion.
fn exitApse(eye: vec3f, ray: vec3f) -> f32 {
    var o: vec3f = eye-vec3f(0.0,3.551,16.451);
    var b: f32 = dot(o,ray);
    var h: f32 = b*b+sq(3.281)-dot(o,o);
    var t: f32 = -b+sqrt(max(0.0,h));
    if (h>0.0 && o.y+t*ray.y>=0.0 && o.z+t*ray.z>=0.0) { return t; }
    var a: f32 = max(0.000001,dot(ray.xz,ray.xz));
    b = dot(o.xz,ray.xz);
    h = b*b+a*(sq(3.281)-dot(o.xz,o.xz));
    return (sqrt(max(0.0,h))-b)/a;
}
fn lantern(p: vec3f, aa: f32) -> vec4f {
    var dp: vec3f = p-vec3f(0.0,3.551,16.451);
    var az: f32 = atan2(dp.x,max(0.0001,dp.z));
    var r: f32 = length(dp.xz);
    var bay: f32 = az*2.228169;
    var rib: f32 = grid(bay+0.5,0.059,aa);
    var web: f32 = grid((bay+0.5)*5.0,0.053,aa*3.397);
    var sill: f32 = smoothBand(dp.y,0.123,aa);
    if (dp.y>0.0) {
        var theta: f32 = atan2(dp.y,r);
        var hoop: f32 = max(grid(theta*5.72958,0.069,1.7*aa),smoothBand(r-0.617,0.117,aa));
        var crown: f32 = 1.0-smoothstep(0.491,0.531,r);
        var heavy: f32 = max(max(crown,rib),sill);
        var frame: f32 = max(heavy,max(hoop,web*0.81));
        return vec4f(frame,heavy,0.071,hoop*0.611);
    }
    var x: f32 = 1.471*(fract(bay+0.5)-0.5);
    var arc: f32 = length(vec2f(x,max(0.0,dp.y+0.947)))-0.597;
    var ring: f32 = 1.0-smoothstep(-0.031,0.043,-arc);
    var edge: f32 = max(sill,max(ring,1.0-smoothstep(0.43,0.53,p.y)));
    var thin: f32 = max(web,grid(p.y*2.239,0.039,aa*1.79));
    var gild: f32 = max(smoothBand(arc-0.039,0.017,aa),sill);
    return vec4f(max(edge,thin),edge,0.37,gild);
}
fn sunAt(q: vec2f) -> vec2f {
    var pos: vec2f = clamp((q+vec2f(6.0,14.0))*vec2f(32.0,22.0)-vec2f(0.5),vec2f(0.0,-308.0*palmView()),vec2f(382.999,900.999));
    var i: vec2i = vec2i(floor(pos))+vec2i(0,308);
    var a: vec2f = mix(textureLoad(lightTex,i,0).xy,textureLoad(lightTex,i+vec2i(1,0),0).xy,fract(pos.x));
    var b: vec2f = mix(textureLoad(lightTex,i+vec2i(0,1),0).xy,textureLoad(lightTex,i+vec2i(1),0).xy,fract(pos.x));
    return mix(a,b,fract(pos.y));
}
fn shadow(p: vec3f) -> f32 {
    var dir: vec3f = sunDir();
    return sunAt(p.xz-dir.xz*(p.y/dir.y)).x;
}
fn bronze(p: vec3f, n: vec3f, ray: vec3f, q: vec2f, goldMask: f32) -> vec3f {
    var m: vec4f = bark(q * 0.85);
    var s: vec4f = bark(q * 3.4);
    // Smooth natural oxidized verdigris-turquoise patina clinging in crevices, burnished dark bronze on ridges
    var patinaMix: f32 = smoothstep(0.32, 0.68, m.x * 0.68 + s.y * 0.32);
    var agedBronze: vec3f = vec3f(0.085, 0.068, 0.044);
    var verdigris: vec3f = vec3f(0.097, 0.331, 0.251);
    var antiqueGold: vec3f = vec3f(0.92, 0.62, 0.18);

    var albedo: vec3f = mix(agedBronze, verdigris, patinaMix);
    albedo = mix(albedo, antiqueGold, sat(goldMask) * (0.62 + 0.38 * m.y));

    // Plush sunlit emerald moss hugging the damp flooded lower pedestals & balustrade ledges
    var mossMask: f32 = smoothstep(0.06, 0.26, s.z + 0.24 * (0.58 - p.y)) * (1.0 - smoothstep(0.55, 1.45, p.y));
    albedo = mix(albedo, vec3f(0.085, 0.215, 0.025) * (0.65 + 0.70 * m.y), mossMask * 0.86);

    var l: f32 = shadow(p);
    var sun: vec3f = sunDir();
    var h: vec3f = normalize(sun - ray + vec3f(0.0,0.0001,0.0));
    var ndl: f32 = sat(dot(n, sun));
    var spec: f32 = pow(sat(dot(n, h)), mix(26.0, 64.0, sat(goldMask))) * (0.18 + 0.55 * goldMask);
    var fres: f32 = pow(1.0 - sat(dot(n, -ray)), 3.2);

    var skyFill: vec3f = vec3f(0.283, 0.317, 0.279) * (0.45 + 0.55 * sat(n.y * 0.5 + 0.5));
    var waterBounce: vec3f = vec3f(0.08, 0.24, 0.12) * exp(-max(0.0, p.y) * 0.9) * sat(-n.y * 0.5 + 0.5);
    var sunLit: vec3f = vec3f(1.65, 1.38, 0.82) * ndl * l;
    var lip: f32 = pow(sat(dot(n,normalize(vec3f(0.47,0.071,0.671)))),9.0);
    var streak: f32 = sat(0.71*m.y+0.93*s.x-0.231);
    var col: vec3f = albedo * (skyFill + waterBounce + sunLit);
    col *= 0.431+0.771*streak+0.713*s.y;
    col += vec3f(1.71,1.037,0.47)*(0.029+goldMask*0.473)*lip*sq(streak);
    col += vec3f(1.45, 1.15, 0.62) * (spec * (0.35 + 0.85 * l) + fres * (0.029 + 0.17 * goldMask));
    return col;
}

// A distant crown, a curtain of smaller trees and a foreground of
// drooping leaf sprays occupy different radii outside the ironwork.
fn wild(eye: vec3f, ray: vec3f, side: f32, region: f32) -> vec4f {
    var back: f32 = sat(dot(ray,sunDir()));
    var sky: vec3f = vec3f(0.713,0.923,0.991)+vec3f(1.331,1.079,0.519)*pow(back,7.0);
    sky += vec3f(9.1,6.1,2.21)*pow(back,737.0);
    var d: f32 = 38.0;
    var c: vec3f = sky;
    if (region==0.0) {
        c = mix(vec3f(0.331,0.441,0.071),vec3f(1.591,1.239,0.519),sat(0.519*back+ray.y));
    }
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = f32(i);
        var dist: f32 = (10.1-2.19*k-eye.x*side)/max(0.0001,abs(ray.x));
        if (region==1.0) { dist = (13.9-3.01*k-eye.y)/max(0.0001,ray.y); }
        if (region==2.0) { dist = (37.91-5.13*k-eye.z)/max(0.0001,ray.z); }
        var p: vec3f = eye+ray*dist;
        var st: vec2f = vec2f(p.z+side*0.31*p.x,p.y+0.031*p.z);
        if (region==1.0) { st = p.xz; }
        if (region==2.0) { st = p.xy; }
        var m: vec4f = bark(st*(0.109+0.081*k)+vec2f(0.571*k,0.231*side));
        var crown: vec4f = bark(st*(0.793+0.229*k)+0.39*m.xy);
        var branch: f32 = -1.0;
        var fall: f32 = 0.227-0.121*k-0.019*max(p.y-2.0,0.0);
        if (region==1.0) { fall = -0.119-0.033*k-0.271*pow(back,59.0); }
        if (region==2.0) { fall = 0.697-0.179*k-0.147*p.y; }
        var v: f32 = fall+m.z+0.671*crown.z+0.27*(uniforms.foliage-0.5);
        if (region==0.0) { v -= 0.23*bell(2.81*(p.y-0.631)); }
        if (region==0.0) {
            var axis: f32 = st.x*(0.413+0.063*k)+0.053*st.y+0.103*sin(st.y*0.817+k)+k*0.437;
            var trunk: f32 = 0.057+0.037*m.y-abs(fract(axis)-0.5);
            var fork: f32 = abs(fract(axis+0.193*sin(st.y*1.303))-0.5);
            branch = max(trunk,0.031-fork-0.221*max(0.0,0.3-st.y));
            v += 0.071*sin(st.y+2.7*st.x)+0.117*crown.z;
        }
        var occ: f32 = smoothstep(-0.041,0.041,max(v,branch*4.7));
        var fringe: f32 = 1.0-smoothstep(0.003,0.237,v);
        var leaf: vec3f = mix(vec3f(0.011,0.019,0.007),vec3f(0.661,0.919,0.041),sat(0.417*fringe+0.417*m.x+0.137*crown.w));
        leaf *= (0.139+0.799*crown.y)*(0.81+0.99*back*back)*(1.0-0.167*k);
        leaf *= 1.0-0.819*smoothstep(-0.017,0.043,branch);
        if (region==0.0) {
            var key: f32 = smoothstep(0.13,0.47,m.x+0.23*sin(1.27*st.x));
            leaf *= 0.159+0.241*k+0.871*key*crown.x;
            leaf += vec3f(0.597,0.539,0.071)*key*(0.063+0.171*fringe);
            var edge: f32 = bell(29.0*branch)*sat(0.71+1.37*m.z)*sat(0.5+1.3*crown.z);
            var barkLight: vec3f = vec3f(0.039,0.027,0.011)+vec3f(0.087,0.053,0.021)*crown.w;
            var flank: f32 = smoothstep(0.43,0.533,fract(0.413*st.x+0.053*st.y+0.103*sin(0.817*st.y+k)+k*(0.063*st.x+0.437)));
            leaf = mix(leaf,barkLight+vec3f(0.873,0.611,0.091)*edge*flank,smoothstep(-0.017,0.023,branch));
        }
        c = mix(c,leaf,occ);
        if (occ>0.51) { d = min(d,dist); }
    }
    return vec4f(c,d);
}

fn arabesque(q: vec2f, aa: f32) -> f32 {
    var r: f32 = length(q);
    var phase: f32 = atan2(q.y,q.x+0.00001);
    var v: f32 = sin(3.0*phase+0.473);
    var lace: f32 = min(abs(r-0.211),abs(r-0.172));
    var petal: f32 = abs(r-0.081-0.054*v*v);
    var tip: f32 = min(lace,min(petal,r-0.026));
    return 1.0-smoothstep(0.003,0.013+aa,tip);
}
// Trace the reveal through the entire depth of the arch. The opening
// is convex, so a ray through both lips reaches the palms beyond.
fn spandrel(q: vec2f) -> f32 {
    var x: f32 = 3.71*(fract((q.x-1.611)/3.71)-0.5);
    return length(vec2f(x,1.193*max(0.0,q.y-1.651)))-1.627;
}
fn sideBay(eye: vec3f, ray: vec3f, side: f32, t: f32) -> vec4f {
    var p: vec3f = eye+ray*t;
    var aa: f32 = min(0.047,0.0013*t);
    var q: vec2f = p.zy;
    var nearEdge: f32 = spandrel(q);
    var dt: f32 = 0.169/max(abs(ray.x),0.0001);
    var farEdge: f32 = spandrel(q+ray.zy*dt);
    var cell: i32 = i32(floor((q.x-1.611)/3.71));
    var through: bool = nearEdge<0.0 && farEdge<0.0 && i32(floor((q.x+dt*ray.z-1.611)/3.71))==cell;
    if (through && q.y>0.179) { return wild(eye,ray,side,0.0); }
    var x: f32 = 3.71*(fract((q.x-1.611)/3.71)-0.5);
    var m: vec2f = vec2f(abs(x)-1.321,q.y-3.238);
    var jewel: f32 = arabesque(m,aa);
    var sweep: f32 = abs(x);
    var petal: f32 = sin(19.0*nearEdge-3.3*sweep);
    var curled: f32 = nearEdge-0.271+0.071*cos(sweep*17.0+petal);
    var chain: f32 = arabesque(1.49*(m+vec2f(0.369,-0.057)),aa);
    var upper: f32 = max(smoothBand(q.y-3.371,0.027,aa),smoothBand(q.y-3.471,0.011,aa));
    var arch: f32 = max(smoothBand(curled,0.013,aa),smoothBand(curled-0.057,0.011,aa));
    jewel = max(jewel,max(chain,max(upper,arch)));
    jewel = max(jewel,0.83*grid(sweep*5.19-3.31*nearEdge+petal*0.47,0.077,aa*3.171)*smoothstep(0.117,0.257,nearEdge));
    var curl: f32 = length(m-vec2f(0.309,-0.183));
    var fillet: f32 = min(abs(nearEdge-0.057),abs(nearEdge-0.121));
    var relief: f32 = max(smoothBand(fillet,0.011,aa),max(jewel,smoothBand(curl-0.128,0.013,aa)));
    relief += 0.39*grid((q.y+0.033*cos(17.0*x))*12.0,0.087,aa*4.0);
    var n: vec3f = vec3f(-side,0.0,0.0);
    var d: f32 = t;
    if (nearEdge<0.0 && q.y>0.179) {
        var v: vec2f = vec2f(ray.z,ray.y*1.193);
        var o: vec2f = vec2f(x,1.193*(q.y-1.651));
        var a: f32 = dot(v,v);
        var b: f32 = dot(v,o);
        var r: f32 = (sqrt(max(0.0,b*b-a*(dot(o,o)-sq(1.627))))-b)/max(0.000001,a);
        var w: f32 = (1.627*step(0.0,v.x)*2.0-1.627-x)/(v.x+0.000001);
        if (o.y+w*v.y<0.0) { r = w; }
        d += clamp(r,0.0,dt);
        var v2: vec2f = o+v*r;
        n = -normalize(vec3f(0.001,max(0.0,v2.y)*1.193,v2.x));
        relief = 0.69*grid(r*abs(ray.x)*13.71,0.091,aa);
    }
    var c: vec3f = bronze(eye+ray*d,n,ray,q,sat(relief))*(0.41+0.513*relief);
    c += vec3f(0.817,0.383,0.067)*relief*(0.319+bark(q*2.113).y);
    return vec4f(c,d);
}
// Rounded western end of the nave at z = -9.519, tangent to the barrel vault
// and side arcade at radius 3.281.
fn palmExitWestApse(eye: vec3f, ray: vec3f) -> f32 {
    var o: vec3f = eye - vec3f(0.0, 3.551, -9.519);
    var b: f32 = dot(o, ray);
    var h: f32 = b * b + sq(3.281) - dot(o, o);
    var t: f32 = -b + sqrt(max(0.0, h));
    if (h > 0.0 && o.y + t * ray.y >= 0.0 && o.z + t * ray.z <= 0.0) { return t; }
    var a: f32 = max(0.000001, dot(ray.xz, ray.xz));
    b = dot(o.xz, ray.xz);
    h = b * b + a * (sq(3.281) - dot(o.xz, o.xz));
    return (sqrt(max(0.0, h)) - b) / a;
}

// Layered 3D cylindrical western forest and palm garden beyond the western apse,
// evaluated from the apse surface so rays at any angle or distance stay bounded.
fn palmWestWild(eye: vec3f, ray: vec3f, tApse: f32) -> vec4f {
    var pApse: vec3f = eye + ray * tApse;
    var up: f32 = sat(ray.y);
    var sideSun: f32 = sat(0.5 + 0.5 * dot(ray, sunDir()));
    var skyCol: vec3f = mix(vec3f(0.46, 0.63, 0.44), vec3f(0.76, 0.94, 0.96), smoothstep(0.02, 0.56, up));
    skyCol += vec3f(0.74, 0.69, 0.34) * pow(sat(0.65 - abs(ray.y - 0.24)), 3.0) * (0.45 + 0.55 * uniforms.daylight);
    skyCol *= 0.72 + 0.38 * sideSun;

    var d: f32 = tApse + 24.0;
    var c: vec3f = skyCol;
    var oXZ: vec2f = pApse.xz - vec2f(0.0, -9.519);
    var a: f32 = max(0.000001, dot(ray.xz, ray.xz));
    var b: f32 = dot(oXZ, ray.xz);
    var oDot: f32 = dot(oXZ, oXZ);

    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var radius: f32 = 18.5 - 4.4 * k;
        var disc: f32 = max(0.0, b * b + a * (radius * radius - oDot));
        var stepD: f32 = (sqrt(disc) - b) / a;
        if (ray.y > 0.01) {
            var ceilD: f32 = (13.2 - 2.6 * k - pApse.y) / ray.y;
            if (ceilD > 0.0) { stepD = min(stepD, ceilD); }
        }
        var dist: f32 = tApse + stepD;
        var p: vec3f = pApse + ray * stepD;
        var az: f32 = atan2(p.x, max(0.0001, -(p.z + 9.519)));
        var canopyBlend: f32 = smoothstep(5.8, 9.2, p.y);
        var stCyl: vec2f = vec2f(az * radius, p.y);
        var st: vec2f = mix(stCyl, p.xz, canopyBlend);
        var m: vec4f = bark(st * (0.118 + 0.072 * k) + vec2f(0.63 * k + 1.9, 0.41 * k));
        var crown: vec4f = bark(st * (0.76 + 0.24 * k) + 0.38 * m.xy + vec2f(2.7, -1.3));

        // Tall moss-wrapped outer conservatory trunks tapering out cleanly before the upper canopy
        var axis: f32 = stCyl.x * (0.37 + 0.065 * k) + 0.048 * stCyl.y + 0.115 * sin(stCyl.y * 0.79 + k * 1.4) + k * 0.41;
        var trunk: f32 = 0.062 + 0.036 * m.y - abs(fract(axis) - 0.5);
        var fork: f32 = abs(fract(axis + 0.21 * sin(stCyl.y * 1.24 + 0.5)) - 0.5);
        var branchRaw: f32 = max(trunk, 0.034 - fork - 0.21 * max(0.0, 0.35 - stCyl.y));
        var trunkFade: f32 = 1.0 - smoothstep(4.6, 7.8, p.y);
        var branch: f32 = mix(-1.0, branchRaw, trunkFade);

        // Feathery palm-canopy curtain with dappled golden glade openings
        var fall: f32 = mix(0.31 - 0.13 * k - 0.085 * max(p.y - 1.5, 0.0), -0.09 - 0.035 * k, canopyBlend);
        var v: f32 = fall + m.z + 0.64 * crown.z + 0.28 * (uniforms.foliage - 0.5);
        v -= 0.26 * bell(1.65 * (p.y - 2.25)) * bell(1.15 * az) * (1.0 - canopyBlend);
        v += 0.068 * sin(st.y * 1.2 + 2.4 * st.x);

        var occ: f32 = smoothstep(-0.042, 0.042, max(v, branch * 4.6));
        var fringe: f32 = 1.0 - smoothstep(0.004, 0.24, v);
        var key: f32 = smoothstep(0.14, 0.49, m.x + 0.22 * sin(1.19 * st.x));
        var leaf: vec3f = mix(vec3f(0.014, 0.026, 0.010), vec3f(0.54, 0.79, 0.075), sat(0.42 * fringe + 0.40 * m.x + 0.16 * crown.w));
        leaf *= (0.19 + 0.78 * crown.y) * (0.76 + 0.44 * uniforms.daylight) * (1.0 - 0.15 * k);
        leaf += vec3f(0.56, 0.52, 0.11) * key * (0.07 + 0.19 * fringe) * uniforms.daylight;

        var edge: f32 = bell(27.0 * branch) * sat(0.68 + 1.32 * m.z) * sat(0.52 + 1.25 * crown.z);
        var barkLight: vec3f = vec3f(0.042, 0.031, 0.015) + vec3f(0.095, 0.062, 0.025) * crown.w;
        var flank: f32 = smoothstep(0.42, 0.54, fract(axis));
        leaf = mix(leaf, barkLight + vec3f(0.68, 0.51, 0.13) * edge * flank, smoothstep(-0.017, 0.023, branch));

        // Soft damp botanical mist drifting across the outer sunken garden
        var gardenMist: vec3f = mix(vec3f(0.26, 0.36, 0.22), vec3f(0.84, 0.88, 0.64), smoothstep(0.4, 3.8, p.y));
        var mistAmt: f32 = sat((0.26 - 0.06 * k) * (0.45 + 0.55 * uniforms.steam) * exp(-max(0.0, p.y) * 0.34));
        leaf = mix(leaf, gardenMist, mistAmt);

        c = mix(c, leaf, occ);
        if (occ > 0.51) { d = min(d, dist); }
    }
    return vec4f(c, d);
}

// Distinctive western Victorian conservatory apse: 5 grand arched bays,
// central sunburst fanlight doorway, filigree oculus crown, and broken glazing.
fn palmWestLantern(p: vec3f, aa: f32) -> vec4f {
    var dp: vec3f = p - vec3f(0.0, 3.551, -9.519);
    var az: f32 = atan2(dp.x, max(0.0001, -dp.z));
    var r: f32 = length(dp.xz);
    var bay: f32 = az * 1.5915494;
    var portalRib: f32 = 1.0 - smoothstep(0.045, 0.125 + aa, abs(dp.z));
    var rib: f32 = max(portalRib, grid(bay + 0.5, 0.062, aa));
    var web: f32 = grid((bay + 0.5) * 4.0, 0.046, aa * 2.75);
    var sill: f32 = smoothBand(dp.y, 0.132, aa);

    if (dp.y > 0.0) {
        var theta: f32 = atan2(dp.y, r);
        var hoop: f32 = max(grid(theta * 5.72958, 0.066, 1.7 * aa), smoothBand(r - 0.68, 0.115, aa));
        var oculusRing: f32 = smoothBand(r - 0.44, 0.042, aa);
        var crown: f32 = 1.0 - smoothstep(0.37, 0.42, r);
        var filigree: f32 = arabesque(dp.xz * 0.34, aa) * smoothstep(0.36, 0.46, r) * (1.0 - smoothstep(0.62, 0.72, r));
        var heavy: f32 = max(max(max(crown, rib), sill), oculusRing);
        var frame: f32 = max(heavy, max(hoop, max(web * 0.84, filigree * 0.92)));
        var gild: f32 = max(max(hoop * 0.58, sill), max(oculusRing, filigree * 0.95));

        var domeCell: vec2f = vec2f((bay + 0.5) * 4.0, theta * 5.72958);
        var key: f32 = hashCell(vec2i(floor(domeCell) + vec2f(37.0, 11.0)));
        var keep: f32 = smoothstep(0.38, 0.40, key);
        var chip: f32 = fract(domeCell.x) + fract(domeCell.y) * 0.78;
        if (key > 0.16 && key < 0.38) { keep = smoothstep(1.06 - aa, 1.06 + aa, chip); }
        return vec4f(frame, heavy, keep * 0.82, gild);
    }

    var localX: f32 = 2.06 * (fract(bay + 0.5) - 0.5);
    var isCenter: f32 = 1.0 - smoothstep(0.48, 0.50, abs(bay));
    var archCenterY: f32 = mix(-0.92, -0.96, isCenter);
    var archRad: f32 = mix(0.78, 0.84, isCenter);
    var archD: f32 = length(vec2f(localX, max(0.0, dp.y - archCenterY))) - archRad;
    var archBand: f32 = smoothBand(archD, 0.056, aa);
    var archFill: f32 = 1.0 - smoothstep(-0.025, 0.035, -archD);
    var innerBead: f32 = smoothBand(archD + 0.088, 0.017, aa);

    // Radiating Victorian sunburst fanlight in the central western conservatory transom
    var inFan: f32 = isCenter * smoothstep(archCenterY - 0.02, archCenterY + 0.04, dp.y) * (1.0 - smoothstep(-0.02, 0.02, archD));
    var fanAng: f32 = atan2(max(0.0, dp.y - archCenterY), localX + 0.00001);
    var fanSpokes: f32 = grid(fanAng * 3.1830989, 0.056, aa * 1.4) * inFan;
    var fanArc: f32 = max(smoothBand(archD + 0.35, 0.028, aa), smoothBand(dp.y - archCenterY, 0.042, aa)) * inFan;

    // Central double-door meeting stile and lock rail
    var doorBelow: f32 = isCenter * (1.0 - smoothstep(archCenterY - 0.02, archCenterY + 0.02, dp.y));
    var centerStile: f32 = smoothBand(localX, 0.048, aa) * doorBelow;
    var lockRail: f32 = smoothBand(p.y - 1.38, 0.052, aa) * doorBelow;

    // Ornate cast-bronze arabesque spandrel scrolls echoing the nave arcade
    var spCoord: vec2f = vec2f(abs(localX) - 0.72, dp.y + 0.24) * 0.96;
    var scroll: f32 = arabesque(spCoord, aa) * archFill * smoothstep(-0.88, -0.45, dp.y);

    var plinth: f32 = 1.0 - smoothstep(0.54, 0.62, p.y);
    var heavy: f32 = max(max(max(sill, rib), max(archBand, plinth)), max(centerStile, lockRail));
    var spandrelSolid: f32 = archFill * 0.86;
    var transoms: f32 = grid(p.y * 2.15, 0.036, aa * 1.75);
    var thin: f32 = max(max(web, transoms), max(fanSpokes, fanArc));
    var frame: f32 = max(max(heavy, spandrelSolid), max(thin, max(innerBead, scroll)));
    var gild: f32 = max(max(sill, innerBead), max(scroll * 0.95, max(fanArc * 0.85, lockRail * 0.85)));

    var drumCell: vec2f = vec2f((bay + 0.5) * 4.0, p.y * 2.15);
    var key: f32 = hashCell(vec2i(floor(drumCell) + vec2f(71.0, 23.0)));
    var keep: f32 = smoothstep(0.39, 0.41, key);
    var chip: f32 = fract(drumCell.x) + fract(drumCell.y) * 0.74;
    if (key > 0.17 && key < 0.39) { keep = smoothstep(1.07 - aa, 1.07 + aa, chip); }
    // Keep open shattered glass views out into the overgrown western garden
    keep *= (1.0 - plinth);
    return vec4f(frame, heavy, keep * 0.78, gild);
}

fn palmWestShell(eye: vec3f, ray: vec3f) -> vec4f {
    var t: f32 = palmExitWestApse(eye, ray);
    var aa: f32 = min(0.079, t * 0.00113);
    var p: vec3f = eye + ray * t;
    var n: vec3f = -normalize(vec3f(p.x, max(0.0, p.y - 3.551), p.z + 9.519));
    var aperture: vec4f = palmWestLantern(p, aa);
    var st: vec2f = vec2f(atan2(p.x, max(0.0001, -(p.z + 9.519))) * 3.281, p.y);

    var sky: vec4f = palmWestWild(eye, ray, t);
    var m: vec4f = bark(st * 0.74 + vec2f(3.1, -1.7));

    var view: f32 = sat(-dot(ray, n));
    // Misty celadon-emerald aged Victorian glazing with subtle condensation and Fresnel reflection
    var glassTint: vec3f = sky.rgb * vec3f(0.43, 0.61, 0.44) + vec3f(0.145, 0.185, 0.135) * m.x;
    var pane: vec3f = mix(sky.rgb, glassTint, aperture.z * (0.48 + 0.38 * m.y));
    pane += vec3f(0.24, 0.27, 0.23) * aperture.z * sq(1.0 - view) * (0.58 + 0.9 * m.y);
    // Warm reflected golden sun bounce off intact upper western glass panes
    pane += vec3f(0.31, 0.28, 0.14) * aperture.z * smoothstep(1.2, 4.5, p.y) * (0.35 + 0.65 * uniforms.daylight) * sq(1.0 - view);

    var ribs: vec3f = bronze(p, n, ray, st, aperture.w) * (0.34 + 0.52 * aperture.y) + vec3f(0.54, 0.29, 0.078) * aperture.w;
    var shade: f32 = aperture.x;
    var c: vec3f = mix(pane, ribs, shade);

    // Overgrown climbing conservatory ivy hugging the damp plinth, bronze mullions, and shattered dome
    var ivy: vec4f = bark(st * 0.78 + vec2f(1.4, 2.8));
    var leafFine: vec4f = bark(st * 2.65 + ivy.xy * 0.45);
    var rootClimb: f32 = 0.88 + 0.44 * m.z + 0.79 * ivy.z - p.y;
    var ribVine: f32 = ivy.z + m.z * 0.46 + 0.42 * aperture.y - 0.54 + 0.22 * (uniforms.foliage - 0.5);
    // Cascading trailing vines hanging from the upper dome edge while leaving the central fanlight readable
    var drape: f32 = (p.y - 3.65) * 0.36 + ivy.z * 0.85 + leafFine.z * 0.32 - 0.48 - 0.26 * bell(0.72 * p.x) * bell(0.75 * (p.y - 2.35));
    var climb: f32 = max(rootClimb, max(ribVine, drape));
    var ivyMask: f32 = smoothstep(-0.048, 0.068, climb);
    var ivyLit: f32 = sat(0.28 + 0.72 * leafFine.y + 0.35 * smoothstep(1.5, 4.8, p.y));
    var ivyCol: vec3f = mix(vec3f(0.024, 0.056, 0.012), vec3f(0.22, 0.37, 0.032), ivyLit) * (0.72 + 0.48 * uniforms.daylight);
    ivyCol += vec3f(0.18, 0.24, 0.04) * sq(leafFine.w) * smoothstep(0.6, 4.2, p.y);
    c = mix(c, ivyCol, ivyMask);

    // Soft humid conservatory mist pooling near the flooded western threshold
    var mistGlow: vec3f = vec3f(0.24, 0.31, 0.19) * (0.55 + 0.45 * uniforms.daylight) * (0.4 + 0.6 * uniforms.steam);
    c += mistGlow * bell(0.42 * p.x) * exp(-max(0.0, p.y) * 0.85) * 0.38;

    return vec4f(c, mix(sky.a, t, smoothstep(0.037, 0.981, max(max(aperture.z, shade), ivyMask))));
}

fn palmShellAuthored(eye: vec3f, ray: vec3f) -> vec4f {
    var side: f32 = 2.0 * step(0.0, ray.x) - 1.0;
    var portal: f32 = (16.451 - eye.z) / max(0.00001, ray.z);
    var wallD: f32 = (3.183 - side * eye.x) / max(0.00001, abs(ray.x));
    var t: f32 = exitRoof(eye, ray);
    if (wallD <= portal && eye.y + wallD * ray.y <= 3.551 && wallD < t) { return sideBay(eye, ray, side, wallD); }
    var dome: bool = t > portal;
    if (dome) { t = exitApse(eye, ray); }
    var aa: f32 = min(0.079, t * 0.00113);
    var p: vec3f = eye + ray * t;
    var n: vec3f = -normalize(vec3f(p.x, p.y - 3.551, 0.0001));
    var region: f32 = 1.0;
    // The two tangent directions foreshorten independently.
    var incidence: f32 = max(0.079, abs(dot(n, ray)));
    var axis: vec2f = vec2f(ray.z, dot(vec2f(-n.y, n.x), ray.xy)) / incidence;
    var pixel: f32 = 1.071 * t / max(1.0, min(uniforms.resolution.y, uniforms.resolution.x * 1.29) * 0.86);
    var footprint: vec2f = min(vec2f(0.249), pixel * sqrt(vec2f(1.0) + axis * axis));
    var aperture: vec4f = panes(p, footprint);
    var st: vec2f = p.xz;
    if (dome) {
        region = 2.0;
        n = -normalize(vec3f(p.x, max(0.0, p.y - 3.551), p.z - 16.451));
        aperture = lantern(p, aa);
        var id: f32 = hashCell(vec2i(floor(vec2f(atan2(n.x, n.z + 0.00001) * 11.141, p.y * 2.239))));
        aperture.z *= step(0.41, id);
        st = p.xy;
    }
    var sky: vec4f = wild(eye, ray, 1.0, region);
    var m: vec4f = bark(st * 0.71);
    if (dome) {
        var edge: f32 = smoothstep(0.53, 2.347, p.y);
        var blot: f32 = smoothstep(-0.037, 0.169, m.z + 0.11 * (p.y - 1.91));
        var glade: vec3f = mix(vec3f(0.119, 0.219, 0.039), vec3f(2.39, 2.069, 0.879), edge * blot);
        sky = vec4f(mix(glade, sky.rgb, 0.31), t + 2.9);
    }
    var view: f32 = sat(-dot(ray, n));
    var back: f32 = sat(dot(ray, sunDir()));
    var pane: vec3f = mix(sky.rgb, sky.rgb * vec3f(0.413, 0.571, 0.393) + vec3f(0.157, 0.179, 0.117) * m.x, aperture.z * (0.51 + 0.39 * m.y));
    pane += vec3f(0.243, 0.247, 0.217) * aperture.z * sq(1.0 - view) * (0.61 + m.y);
    var ribs: vec3f = bronze(p, n, ray, st, aperture.w) * (0.31 + 0.47 * aperture.y) + vec3f(0.51, 0.271, 0.071) * aperture.w;
    var sun: f32 = pow(back, 379.0);
    var shade: f32 = aperture.x * (1.0 - 0.17 * sun);
    var c: vec3f = mix(pane, ribs, shade);
    if (dome) {
        var ivy: vec4f = bark(p.zy * 0.731 + p.xy * 0.713);
        var root: f32 = 0.971 + 0.431 * m.z + 0.83 * ivy.z - p.y;
        var climb: f32 = max(root, ivy.z + m.z * 0.47 + 0.351 * aperture.y - 0.427);
        c = mix(c, vec3f(0.173, 0.241, 0.011) * sq(ivy.y + 0.347 * ivy.w), smoothstep(-0.051, 0.071, climb));
        c += vec3f(0.579, 0.447, 0.133) * bell(0.53 * p.x) * bell(0.71 * (p.y - 1.331));
    }
    return vec4f(c, mix(sky.a, t, smoothstep(0.037, 0.981, max(aperture.z, shade))));
}

fn shell(eye: vec3f, ray: vec3f) -> vec4f {
    var motion: f32 = palmView();
    if (motion <= 0.0) { return palmShellAuthored(eye, ray); }
    var hitWest: bool = false;
    if (ray.z < -0.00001) {
        if (eye.z <= -9.519) {
            hitWest = true;
        } else {
            var side: f32 = 2.0 * step(0.0, ray.x) - 1.0;
            var rearPortal: f32 = (-9.519 - eye.z) / ray.z;
            var wallD: f32 = (3.183 - side * eye.x) / max(0.00001, abs(ray.x));
            var roofT: f32 = exitRoof(eye, ray);
            var hitSide: bool = wallD <= rearPortal && eye.y + wallD * ray.y <= 3.551 && wallD < roofT;
            if (!hitSide && roofT > rearPortal) { hitWest = true; }
        }
    } else if (eye.z < -9.519) {
        var toNave: f32 = (-9.519 - eye.z) / max(0.00001, ray.z);
        if (palmExitWestApse(eye, ray) < toNave) { hitWest = true; }
    }
    if (!hitWest) { return palmShellAuthored(eye, ray); }
    var westHit: vec4f = palmWestShell(eye, ray);
    if (motion >= 1.0) { return westHit; }
    return mix(palmShellAuthored(eye, ray), westHit, motion);
}

fn posts(hit: vec4f, eye: vec3f, ray: vec3f) -> vec4f {
    var side: f32 = (2.0*step(0.0,ray.x)-1.0);
    var depth: f32 = hit.w;
    var normal: vec3f = vec3f(0.0);
    var p: vec3f = vec3f(0.0);
    var gilt: f32 = 0.0;
    var ridge: f32 = 0.0;
    var carving: f32 = 0.0;
    var inv: f32 = 1.0/max(dot(ray.xz,ray.xz),0.00001);
    var motion: f32 = palmView();
    var firstBay: i32 = 0;
    if (motion>0.0) { firstBay = -3; }
    for (var k: i32 = firstBay; k < 5; k++) {
        var center: vec2f = vec2f(side*3.261,1.611+3.71*f32(k));
        if (center.y-0.57>eye.z+max(0.0,depth*ray.z)) { break; }
        if (center.y+0.57<eye.z+min(0.0,depth*ray.z)) { continue; }
        var o: vec2f = eye.xz-center;
        var b: f32 = dot(o,ray.xz)*inv;
        var delta: f32 = sq(b)-dot(o,o)*inv;
        if (motion>0.0) {
            var lateral: f32 = (o.x*ray.z-o.y*ray.x)*inv;
            delta = mix(delta,-lateral*lateral,motion);
        }
        if (delta+0.23*inv<0.0) { continue; }
        for (var j: i32 = 0; j < 11; j++) {
            var r: f32 = 0.279;
            var lo: f32 = 0.0;
            var hi: f32 = 3.911;
            var f: f32 = 0.0;
            if (j==1) { r = 0.431; hi = 0.529; }
            if (j==2) { r = 0.359; hi = 0.731; }
            if (j==3) { r = 0.421; hi = 0.807; lo = 0.701; f = 1.0; }
            if (j==4) { r = 0.313; hi = 0.859; }
            if (j==5) { r = 0.353; lo = 3.329; f = 1.0; }
            if (j==6) { r = 0.397; lo = 3.431; }
            if (j==7) { r = 0.443; lo = 0.437; hi = 0.51; f = 0.619; }
            if (j==8) { r = 0.433; lo = 0.694; hi = 0.741; f = 0.911; }
            if (j==9) { r = 0.411; lo = 0.793; hi = 0.837; f = 0.911; }
            if (j==10) { r = 0.463; lo = 0.119; hi = 0.271; }
            var h: f32 = delta+r*r*inv;
            if (h<=0.0) { continue; }
            var s: f32 = sqrt(h);
            var t: f32 = -b-s;
            var y: f32 = eye.y+ray.y*t;
            var cap: f32 = 0.0;
            if (y<lo || y>hi) {
                var edge: f32 = lo;
                if (ray.y<0.0) { edge = hi; }
                var dy: f32 = ray.y+0.000001;
                if (motion>0.0) {
                    if (abs(ray.y)<0.0000001) { continue; }
                    dy = ray.y;
                }
                var z: f32 = (edge-eye.y)/dy;
                if (z<t || z>s-b) { continue; }
                t = z;
                cap = -(2.0*step(0.0,ray.y)-1.0);
            }
            // One broken shaft retains its foot and cast capital.
            // Intersect the sloping cut through the cylinder itself.
            var fracture: bool = false;
            if (k==-2 && side<0.0 && j==0) {
                var split: vec3f = vec3f(-0.419,1.0,0.337);
                var plane: f32 = dot(vec3f(o.x,eye.y-1.679,o.y),split);
                var rate: f32 = dot(ray,split);
                if (plane+t*rate>0.0) {
                    if (rate>=-0.0000001) { continue; }
                    t = -plane/rate;
                    if (t>s-b || eye.y+ray.y*t<0.0) { continue; }
                    fracture = true;
                }
            }
            if (t<=0.0 || t>=depth) { continue; }
            p = eye+ray*t;
            var v: vec2f = (p.xz-center)/r;
            if (dot(v,v)<0.00000001) { v = vec2f(0.0001,0.0); }
            normal = vec3f(v.x,0.0,v.y);
            var phi: f32 = atan2(v.x,v.y);
            var phase: f32 = phi*27.0;
            ridge = 0.0;
            carving = 0.0;
            var blade: f32 = abs(fract(phi*4.774648+0.5)-0.5);
            if (j==0) {
                var f: f32 = sin(phase);
                ridge = 0.56+0.44*cos(phase);
                normal = normalize(normal+vec3f(v.y,0.0,-v.x)*f*(0.731+ridge));
                var reach: f32 = min(p.y-0.849,3.331-p.y);
                var tip: f32 = 0.021+0.077*sqrt(sat(1.0-4.0*blade*blade));
                var scroll: f32 = sin(97.0*reach+blade*17.19);
                carving = (0.69+0.31*scroll)*(1.0-smoothstep(tip-0.013,tip,reach));
                carving += smoothBand(reach-tip,0.007,0.004);
                carving *= 0.839+0.161*cos(61.0*blade);
                normal = normalize(normal+vec3f(0.0,0.719*cos(0.481*phase),0.0)*carving);
            } else {
                var u: f32 = (p.y-lo)/(hi-lo);
                carving = f*(0.29+0.57*sq(cos(phase+5.81*u)))+0.067*grid(p.y*19.1,0.067,0.033);
                if (j>=7) {
                    var rim: f32 = 1.0-2.0*u;
                    normal = normalize(normal+vec3f(0.0,-2.731*rim,0.0));
                    carving = f*(0.317+0.511*(1.0-rim*rim));
                }
                if (j==2 || j==6) {
                    var h0: f32 = u;
                    if (j==6) { h0 = 1.0-u; }
                    var flute: f32 = 0.5+0.5*cos(0.889*phase);
                    var mask: f32 = smoothstep(0.73,0.93,h0);
                    if (j==6) { mask = smoothstep(0.11,0.73,h0); }
                    carving += (0.271+0.31*flute)*mask;
                    normal = normalize(normal+vec3f(v.y,0.0,-v.x)*sin(0.889*phase)*mask*0.47);
                }
            }
            var lip: f32 = min(p.y-lo,hi-p.y);
            normal = normalize(normal+vec3f(0.0,(0.671-1.342*step((hi+lo)*0.5,p.y))*bell(lip*79.0),0.0));
            if (cap!=0.0) { normal = vec3f(0.0,cap,0.0); }
            if (k<0 && j==0) {
                var band: f32 = min(abs(p.y-1.063),abs(p.y-3.123));
                var plait: f32 = 0.045*sin(12.0*phi+3.0*p.y);
                var loopA: f32 = smoothBand(band-abs(plait),0.005,0.003);
                var bead: f32 = smoothBand(band-0.079,0.006,0.003);
                var leaf: f32 = abs(fract(phi*1.9098593+0.5)-0.5);
                var palm: f32 = length(vec2f(leaf,5.3*(band-0.151)));
                carving += 0.79*loopA+0.57*bead+0.49*smoothBand(palm-0.321,0.033,0.019);
                ridge += 0.311*loopA;
                if (fracture) {
                    normal = normalize(vec3f(-0.419,1.0,0.337));
                    carving = 0.11+0.59*smoothBand(length(v)-0.919,0.041,0.017);
                    ridge = 0.09+0.37*noise2(p.xz*47.0);
                }
            }
            depth = t;
            gilt = sat(max(0.84*carving,0.779*bell(183.0*(lip-0.013)))+0.27*f);
        }
    }
    if (depth==hit.a) { return hit; }
    var c: vec3f = bronze(p,normal,ray,vec2f(1.697*(p.z+p.x*0.61),0.771*p.y),gilt);
    c *= 0.817+0.79*ridge;
    c += vec3f(0.413,0.221,0.037)*gilt*(0.21+0.41*carving+0.61*noise2(p.zy*vec2f(151.0,77.0)));
    c += vec3f(0.071,0.181,0.061)*(1.0-smoothstep(0.11,0.551,p.y))*bark(p.zy*3.19).x;
    var moss: vec4f = bark(p.zy*vec2f(2.31,1.57)+p.xz*vec2f(1.71,0.577));
    var drip: f32 = smoothstep(-0.049,0.139,moss.z+(0.051-p.y*0.165));
    drip *= 1.0-0.931*smoothstep(0.19,0.51,gilt);
    c = mix(c,vec3f(0.197,0.237,0.019)*sq(moss.x+0.39*moss.w),drip*0.97);
    var scale: vec4f = bark(vec2f(3.91*p.z+1.47*p.x,2.193*p.y)+0.119*moss.xy);
    var pit: f32 = smoothstep(0.127,0.179,moss.z*0.69+scale.z*0.399);
    var scratch: f32 = smoothstep(0.57,0.93,scale.y+0.197*scale.w);
    var rim: f32 = pow(sat(0.917*normal.x-0.393*normal.z),7.91);
    c *= 0.817+0.41*scale.y+0.317*scale.z;
    c = mix(c,vec3f(0.219,0.063,0.021)*(ridge+0.27),pit*(1.0-drip)*(1.0-gilt)*0.817);
    c += vec3f(1.57,1.137,0.621)*(0.007+0.153*scratch)*(0.13+rim+0.853*gilt);
    c += vec3f(1.571,0.939,0.317)*pow(sat(0.731*normal.x-0.681*normal.z),39.7)*gilt;
    c *= (0.59+0.41*smoothstep(0.07,0.31,p.y));
    return vec4f(c,depth);
}

fn balustrade(hit: vec4f, eye: vec3f, ray: vec3f) -> vec4f {
    if (abs(ray.x)<0.00001) { return hit; }
    var side: f32 = (2.0*step(0.0,ray.x)-1.0);
    var t: f32 = (side*3.231-eye.x)/ray.x;
    var y: f32 = eye.y+t*ray.y;
    if (t<=0.0 || t-0.34/abs(ray.x)>=hit.w || y>1.13+0.34*abs(ray.y/ray.x)) { return hit; }
    var depth: f32 = hit.w;
    var normal: vec3f = vec3f(0.0);
    var motion: f32 = palmView();
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var fractureZ: f32 = -4.113;
    if (side>0.0) { fractureZ = -7.399; }
    if (motion>0.0 && eye.y<0.0 && ray.y<=0.0) { return hit; }
    for (var j: i32 = 0; j < 3; j++) {
        var lo: f32 = -0.371;
        var hi: f32 = 0.241;
        var w: f32 = 0.251;
        if (j==1) { lo = 0.169; hi = 0.319; w = 0.219; }
        if (j==2) { lo = 0.817; hi = 0.939; w = 0.179; }
        var nearX: f32 = t-w/abs(ray.x);
        var dy: f32 = ray.y+0.000001;
        if (motion>0.0) {
            lo = max(0.0,lo);
            dy = (2.0*step(0.0,ray.y)-1.0)*max(0.0000001,abs(ray.y));
        }
        var nearY: f32 = (lo-eye.y)/dy;
        var farY: f32 = (hi-eye.y)/dy;
        var d: f32 = max(nearX,min(nearY,farY));
        if (d>=depth || d>=min(t+w/abs(ray.x),max(nearY,farY))) { continue; }
        var bay: f32 = abs(fract((eye.z+d*ray.z-1.611)/3.71+0.5)-0.5)*3.71;
        var joint: f32 = 0.371;
        if (j==2) { joint = 0.197; }
        var endFace: bool = false;
        if (motion>0.0) {
            // Traverse in signed bay order. A gap may expose the
            // fractured end face of the handrail behind the opening.
            var alongZ: f32 = eye.z+d*ray.z;
            var localZ: f32 = 3.71*(fract((alongZ-1.611)/3.71+0.5)-0.5);
            var opening: f32 = joint-abs(localZ);
            var advance: f32 = joint-heading*localZ;
            if (j==2 && abs(alongZ-fractureZ)<0.681) {
                opening = 1.0;
                advance = 0.681-heading*(alongZ-fractureZ);
            }
            if (opening>0.0) {
                if (abs(ray.z)<0.0000001) { continue; }
                d += advance/abs(ray.z);
                endFace = true;
            }
            var zHit: f32 = eye.z+d*ray.z;
            if (zHit< -9.519+joint || zHit>16.451-joint) { continue; }
        } else if (bay<joint) {
            var along: f32 = joint+1.855-3.71*fract((eye.z+d*ray.z-1.611)/3.71+0.5);
            d += along/max(ray.z,0.0001);
        }
        if (d>0.0 && d<depth && d<min(t+w/abs(ray.x),max(nearY,farY))) {
            depth = d;
            normal = vec3f(-side,0.0,0.0);
            if (d>nearX) { normal = vec3f(0.0,-(2.0*step(0.0,ray.y)-1.0),0.0); }
            if (endFace) { normal = vec3f(0.0,0.0,-heading); }
        }
    }
    var skew: f32 = 0.087*abs(ray.y/ray.x)*motion;
    if (y>0.17-skew && y<1.07+skew) {
        var z: f32 = eye.z+t*ray.z;
        var row: f32 = floor((z-1.611)/0.371+0.5);
        var r: f32 = 0.033+0.049*bell(9.17*(y-0.431))+0.027*bell(27.0*(y-0.751));
        var inv: f32 = 1.0/max(dot(ray.xz,ray.xz),0.00001);
        var radius: i32 = 2;
        if (motion>0.0) {
            radius = min(18,max(2,i32(ceil(0.087*abs(ray.z/ray.x)/0.371+0.5))));
        }
        for (var j: i32 = -radius; j <= radius; j++) {
            if (abs(fract((row+f32(j))*0.1+0.5)-0.5)<0.121) { continue; }
            var postZ: f32 = 1.611+(row+f32(j))*0.371;
            if (motion>0.0 && (postZ< -9.519 || postZ>16.451)) { continue; }
            var v: vec2f = eye.xz-vec2f(3.231*side,postZ);
            var b: f32 = dot(v,ray.xz)*inv;
            var h: f32 = b*b-inv*(dot(v,v)-r*r);
            var capHeight: f32 = 0.82;
            if (motion>0.0) {
                var midY: f32 = eye.y-b*ray.y;
                var profile: f32 = 0.033+0.049*bell(9.17*(midY-0.431))+0.027*bell(27.0*(midY-0.751));
                var lateral: f32 = (v.x*ray.z-v.y*ray.x)*inv;
                h = mix(h,profile*profile*inv-lateral*lateral,motion);
                if (abs(postZ-fractureZ)<0.681) {
                    capHeight = 0.371+0.183*fract(postZ*1.617);
                }
            }
            if (h>0.0) {
                var d: f32 = -b-sqrt(h);
                var sy: f32 = eye.y+d*ray.y;
                var stump: bool = false;
                if (capHeight<0.82 && sy>capHeight && ray.y< -0.0000001) {
                    var faceD: f32 = (capHeight-eye.y)/ray.y;
                    if (faceD<=-b+sqrt(h)) {
                        d = faceD;
                        sy = capHeight;
                        stump = true;
                    }
                }
                if (d>0.0 && d<depth && sy>=0.31 && (sy<capHeight || stump)) {
                    depth = d;
                    var m: vec2f = (v+d*ray.xz)/r;
                    normal = normalize(vec3f(m.x,0.59*sin(19.0*(sy-0.431)),m.y));
                    if (stump) { normal = vec3f(0.0,1.0,0.0); }
                }
            }
        }
    }
    if (depth==hit.w) { return hit; }
    var p: vec3f = eye+ray*depth;
    if (p.z>16.451) { return hit; }
    var q: vec4f = bark(vec2f(p.z*2.17+p.x*1.31,p.y*2.17+p.x*0.17));
    var l: f32 = (0.359+0.817*sat(normal.y)+1.013*sat(normal.z)+shadow(p)*(0.431+1.179*sat(dot(normal,sunDir()))))*(0.47+q.y);
    var c: vec3f = mix(vec3f(0.39,0.289,0.171),vec3f(0.311,0.349,0.071),smoothstep(-0.171,0.081,q.z-0.13*p.y))*l;
    var glaze: f32 = smoothstep(0.173,0.43,q.y+0.233*q.z);
    var collar: f32 = bell(97.0*(p.y-0.741))+bell(127.0*(p.y-0.387));
    c += vec3f(0.739,0.443,0.091)*glaze*(0.091+0.93*collar+0.83*pow(sat(normal.z),5.0));
    c += vec3f(0.139,0.181,0.037)*sq(q.y)*smoothstep(0.897,0.929,p.y);
    var fine: f32 = bark(p.zy*6.81+vec2f(1.93*p.x,0.31)).z;
    c *= 0.731+0.477*q.w+1.273*fine;
    var face: f32 = 1.0-smoothstep(0.319,0.327,p.y);
    var rows: f32 = p.y*6.97+0.037*fine;
    var joint: f32 = max(grid(rows,0.033,0.027),grid(p.z*1.621+0.417*floor(rows)+0.021*q.y,0.011,0.013));
    var algae: f32 = smoothstep(-0.019,0.087,q.z+0.231*fine+0.041*sin(39.71*p.y));
    var roots: f32 = smoothBand(sin(6.33*p.z+0.63*p.y+q.z+0.17*fine)+1.337*p.y-0.619,0.057,0.039);
    c *= 1.0-0.791*joint*face;
    c = mix(c,vec3f(0.123,0.157,0.019)*(0.739+q.w+fine)*l,algae*(0.317+0.611*face));
    c = mix(c,vec3f(0.073,0.033,0.009)*l,roots*face);
    if (p.z< -2.099) {
        var scar: f32 = 1.0-smoothstep(0.011,0.091,abs(abs(p.z-fractureZ)-0.681));
        var loopZ: f32 = fract((p.z-1.611)/0.371)-0.5;
        var curl: f32 = smoothBand(length(vec2f(loopZ*0.371,p.y-0.879))-0.041,0.005,0.003);
        c += vec3f(0.39,0.241,0.071)*curl*(0.31+glaze);
        c *= 1.0-0.71*scar*smoothstep(0.791,0.86,p.y)*(0.51+0.43*q.y);
    }
    c *= smoothstep(0.009,0.171,p.y)*(0.571+0.417*smoothstep(0.003,0.061,abs(p.y-0.817)));
    return vec4f(c,depth);
}

// Each ripple moves through a whole number of wavelengths per loop.
// Use the analytic wave slopes so that the reflection stays attached.

fn swell(q: vec2f) -> vec2f {
    var t: f32 = season();
    var a: f32 = dot(q,vec2f(7.13,33.1))+t*4.0;
    var b: f32 = dot(q,vec2f(-16.41,41.47))-t*7.0;
    var c: f32 = dot(q,vec2f(3.41,13.191))+t*2.0;
    var e: f32 = dot(q,vec2f(-4.91,77.21))-t*11.0;
    var h: f32 = dot(q,vec2f(27.71,58.031))+t*9.0;
    var x: f32 = -0.27*cos(a)+0.359*cos(b)-0.231*cos(c)+0.067*cos(e)-0.191*cos(h);
    var z: f32 = -1.251*cos(a)-0.911*cos(b)-0.891*cos(c)-1.031*cos(e)-0.401*cos(h);
    return vec2f(x,z);
}
fn mirrorRay(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var wave: vec2f = swell(p.xz);
    var n: vec3f = normalize(vec3f(wave.x*uniforms.ripple,24.11+1.27*d,wave.y*uniforms.ripple));
    var r: vec3f = reflect(ray,n);
    r.y = max(0.0001,r.y);
    r.z = mix(max(0.013,r.z),r.z,palmView());
    r = normalize(r);
    var flatRay: vec3f = vec3f(ray.x,-ray.y,ray.z);
    var shift: f32 = length(r-flatRay)*d;
    return normalize(mix(flatRay,r,min(1.0,0.045/max(0.00001,shift))));
}
fn sight(eye: vec3f, ray: vec3f) -> vec4f {
    var hit: vec4f = shell(eye,ray);
    hit = posts(hit,eye,ray);
    hit = balustrade(hit,eye,ray);
    return hit;
}
// The depth sign records a water bounce. Evaluate the ornate bays only
// on the visible segment. A bank can occlude the nominal water crossing.
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var d: f32 = eye.y/max(0.000001,-ray.y);
    var p: vec3f = eye+ray*d;
    if (ray.y>=0.0 || p.z<= -8.91 || p.z>=15.71 || abs(p.x)>2.793) {
        var direct: vec4f = sight(eye,ray);
        if (ray.y>=0.0 || direct.a<d || p.z<= -12.8 || p.z>=19.732) { return direct; }
    }
    var r: vec3f = mirrorRay(p,ray,d);
    var reflected: vec4f = sight(p-d*r,r);
    return vec4f(reflected.rgb,-reflected.a);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
