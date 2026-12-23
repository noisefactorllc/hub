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
    gust: f32,
    furl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var solarTex: texture_2d<f32>;
@group(0) @binding(3) var landTex: texture_2d<f32>;
@group(0) @binding(4) var sieveTex: texture_2d<f32>;
@group(0) @binding(5) var alpsTex: texture_2d<f32>;
@group(0) @binding(6) var foldTex: texture_2d<f32>;
@group(0) @binding(7) var harvestTex: texture_2d<f32>;
@group(0) @binding(8) var strawTex: texture_2d<f32>;

@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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

const TAU: f32 = 6.28318530718;
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sun() -> vec3f { return normalize(vec3f(0.136,0.135,1.0)); }

// Rise from behind the nearest inflorescence into the passing gust.
fn camera() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var lean: f32 = 0.42*(uniforms.travel-0.5);
    return vec3f(lean,1.69+0.48*(uniforms.altitude-0.5)+0.156*sin(t),0.49*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}


fn filmPoint(p: vec3f) -> vec3f {
    if (!moved) { return p; }
    var q: vec3f = p.x*viewMatrix[0].xyz+p.y*viewMatrix[1].xyz-p.z*viewMatrix[2].xyz;
    return vec3f(q.xy/rigFov(),-q.z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var phase: f32 = TAU*fract(uniforms.time);
    var portrait: f32 = 1.0-smoothstep(0.65,1.4,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.018*uniforms.gust*cos(phase));
    var pitch: f32 = 0.142+0.047*sin(phase)+0.128*(uniforms.altitude-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.983),pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.086*(0.5-uniforms.travel)-0.245*portrait);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn cameraBin(slope: vec2f) -> vec2f {
    return clamp(vec2f(0.5,0.61)+vec2f(0.34,0.691)*slope,vec2f(0.0),vec2f(0.99999));
}
fn solarBin(xy: vec2f) -> vec2f {
    return clamp(vec2f(0.5,0.54296875)+xy*vec2f(0.0625,0.125),vec2f(0.0),vec2f(0.99999));
}
// Asymmetric costal margin and scalloped trailing edge. The same
// membrane and contour are used for the camera and solar visibility.
fn wingSD(st: vec2f, seed: f32) -> f32 {
    var u: f32 = sat(0.5+0.5*st.y);
    var envelope: f32 = pow(sat(4.0*u*(1.0-u)),0.633)*(0.594+0.421*u);
    var scallop: f32 = 0.046*sin(u*23.0+TAU*seed)*smoothstep(0.24,0.85,u);
    var arch: f32 = mix(0.821+scallop,0.957+0.04*cos(seed*19.0),smoothstep(-0.23,0.18,st.x));
    var shift: f32 = 0.094*sin(TAU*0.5*u)-0.039*sin(TAU*u);
    return max(abs(st.x-shift)-envelope*arch,abs(st.y)-1.0);
}

fn membrane(eye: vec3f, ray: vec3f, center: vec3f, across: vec4f, axis: vec4f, up: vec4f, seed: f32) -> vec3f {
    var mid: f32 = dot(center-eye,ray);
    var offset: vec3f = eye-center+mid*ray;
    var uv: vec2f = vec2f(dot(offset,across.xyz)/across.w,dot(offset,axis.xyz)/axis.w);
    var dv: vec2f = vec2f(dot(ray,across.xyz)/across.w,dot(ray,axis.xyz)/axis.w);
    var camber: f32 = up.w;
    var curl: f32 = 0.32*camber;
    var a: f32 = camber*sq(dv.y)+curl*sq(dv.x);
    var b: f32 = dot(ray,up.xyz)+2.0*(camber*uv.y*dv.y+curl*uv.x*dv.x);
    var c: f32 = dot(offset,up.xyz)+camber*(sq(uv.y)-1.0)+curl*sq(uv.x);
    var det: f32 = b*b-4.0*a*c;
    if (det <= 0.0) { return vec3f(180.0,0.0,0.0); }
    var q: f32 = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(det));
    var r0: f32 = c/q;
    var r1: f32 = q/max(0.0000000001,a);
    for (var j: i32 = 0; j < 2; j++) {
        var k: f32 = min(r0,r1);
        if (j > 0) { k = max(r0,r1); }
        var st: vec2f = uv+k*dv;
        if (mid+k > 0.0 && abs(st.x) <= 1.0 && abs(st.y) < 1.0 && wingSD(st,seed) <= 0.0) {
            return vec3f(mid+k,st);
        }
    }
    return vec3f(180.0,0.0,0.0);
}
// The closest approach to each section gives the radius and normal
// of a tapering stalk. Overlapping spherical ends keep the joints closed.
fn stalk(eye: vec3f, ray: vec3f, foot: vec3f, bow: vec4f, tip: vec4f) -> vec3f {
    var best: vec3f = vec3f(180.0);
    var last: vec3f = foot;
    for (var j: i32 = 1; j <= 6; j++) {
        var v: f32 = f32(j)/6.0;
        var end: vec3f = mix(mix(foot,bow.xyz,v),mix(bow.xyz,tip.xyz,v),v);
        var d: vec3f = end-last;
        var p: vec3f = last-eye;
        var a: vec3f = p-ray*dot(p,ray);
        var b: vec3f = d-ray*dot(ray,d);
        var t: f32 = sat(-dot(a,b)/max(0.000000001,dot(b,b)));
        var u: f32 = v-(1.0-t)/6.0;
        var radius: f32 = mix(bow.w,tip.w,u);
        var o: vec3f = a+t*b;
        var f: f32 = sq(radius)-dot(o,o);
        if (f >= 0.0) {
            var dist: f32 = dot(p+d*t,ray)-sqrt(f);
            if (dist > 0.0 && dist < best.x) { best = vec3f(dist,u,sqrt(f)/radius); }
        }
        last = end;
    }
    return best;
}

fn bud(eye: vec3f, ray: vec3f, origin: vec3f, u: vec4f, v: vec4f, w: vec4f) -> f32 {
    var rel: vec3f = eye-origin;
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var a: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
    var b: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
    var scale: f32 = 1.0/dot(b,b);
    var mid: f32 = -dot(a,b)*scale;
    var foot: vec3f = a+b*mid;
    var r2: f32 = 1.0-dot(foot,foot);
    if (r2 <= 0.0) { return 180.0; }
    return mid-sqrt(r2*scale);
}
// Keep the opaque surface and both front membranes separately.
var<private> plantIds: vec3f;
fn trace(eye: vec3f, ray: vec3f, limit: f32, bin: vec2f, layer: i32) -> vec4f {
    var best: vec3f = vec3f(limit);
    var ids: vec3f = vec3f(0.0);
    var cell: vec2i = clamp(vec2i(bin*512.0),vec2i(0),vec2i(511));
    var groups: i32 = 3;
    if (viewShift>0.0) { groups = 12; }
    for (var groupId: i32 = 0; groupId < groups; groupId++) {
        var sector: i32 = groupId/3;
        var y: i32 = layer*6+groupId%3+sector*12;
        var wide: vec4f = textureLoad(sieveTex,vec2i(cell.x,y),0);
        var high: vec4f = textureLoad(sieveTex,vec2i(cell.y,y+3),0);
        for (var ch: i32 = 0; ch < 4; ch++) {
            var bits: u32 = u32(wide[ch]) & u32(high[ch]);
            for (var k: i32 = 0; k < 24; k++) {
                if (bits == 0u) { break; }
                var next: u32 = bits & (bits-1u);
                var index: i32 = i32(bitcast<u32>(f32(next ^ bits)) >> 23u)-127;
                var i: i32 = sector*252+groupId%3*96+ch*24+index;
                bits = next;
                var p: vec4f = textureLoad(poseTex,vec2i(0,i),0);
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var key: f32 = f32(i+1);
                if (p.w < 1.0) {
                    var d: f32 = membrane(eye,ray,p.xyz,u,v,w,p.w).x;
                    if (d >= best.x || d >= best.z) { continue; }
                    if (d < best.y) {
                        best.z = best.y;
                        ids.z = ids.y;
                        best.y = d;
                        ids.y = key;
                    } else {
                        best.z = d;
                        ids.z = key;
                    }
                } else {
                    var d: f32 = 180.0;
                    if (p.w > 1.9) { d = stalk(eye,ray,p.xyz,u,v).x; }
                    else { d = bud(eye,ray,p.xyz,u,v,w); }
                    if (d > 0.0 && d < best.x) {
                        best.x = d;
                        ids.x = key;
                    }
                }
            }
        }
    }
    plantIds = ids;
    return vec4f(best,0.0);
}
fn sunTap(pos: vec2i, z: f32) -> f32 {
    var depths: vec3f = textureLoad(solarTex,pos,0).xyz;
    var penumbra: f32 = smoothstep(-0.09,0.034,z-depths.x);
    var wing: f32 = smoothstep(-0.068,0.01,z-depths.y);
    var farWing: f32 = smoothstep(-0.068,0.01,z-depths.z);
    return penumbra*(0.68+0.32*wing)*(0.71+0.29*farWing);
}

fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)*32.0+vec2f(255.5,138.5);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    if (border <= 0.01) { return 1.0; }
    var i: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var a: f32 = mix(sunTap(i,p.z),sunTap(i+vec2i(1,0),p.z),f.x);
    var b: f32 = mix(sunTap(i+vec2i(0,1),p.z),sunTap(i+vec2i(1,1),p.z),f.x);
    return mix(1.0,mix(a,b,f.y),smoothstep(0.0,19.0,border));
}
// Tile in ray slopes rather than the output aspect ratio. All off-axis
// slopes share the boundary buckets, including the portrait fringes.
fn droop(id: f32, seed: f32) -> f32 {
    if (id > 0.942) { return 0.836; }
    return 0.23+0.61*seed;
}

fn meadowTile(p: vec2f) -> vec2f {
    return clamp(vec2f(0.5,0.58)+vec2f(0.341,0.702)*p,vec2f(0.0),vec2f(0.99999));
}
// The leaning plane and the curve within it have separate slopes.
// Intersecting in the plant frame gives parallax in both axes.
fn bladeHit(eye: vec3f, ray: vec3f, i: i32, row: i32, limit: f32) -> vec4f {
    var base: vec4f = textureLoad(harvestTex,vec2i(i,3*row),0);
    var tilt: vec4f = textureLoad(harvestTex,vec2i(i,3*row+1),0);
    var n: vec3f = vec3f(-tilt.y,-tilt.z/base.w,tilt.x);
    var den: f32 = dot(ray,n);
    if (abs(den) < 0.00001) { return vec4f(180.0); }
    var d: f32 = dot(base.xyz-eye,n)/den;
    if (d <= 0.001 || d >= limit) { return vec4f(180.0); }
    var rel: vec3f = eye+d*ray-base.xyz;
    var level: f32 = rel.y/base.w;
    if (level < 0.0 || level > 1.0) { return vec4f(180.0); }
    var bend: vec4f = textureLoad(harvestTex,vec2i(i,3*row+2),0);
    var fall: f32 = droop(bend.z,bend.w);
    var h: f32 = 2.0*level/(1.0+fall+sqrt(max(0.0,sq(1.0+fall)-4.0*fall*level)));
    var x: f32 = dot(rel.xz,tilt.xy)-h*(bend.x+h*bend.y);
    if (abs(x) > tilt.w+0.0079) { return vec4f(180.0); }
    var foot: f32 = min(0.0079,0.59*d/(min(uniforms.resolution.y,1.24*uniforms.resolution.x)*max(abs(den),0.27)));
    foot = min(0.0079,foot+0.0031*(1.0-smoothstep(0.79,1.672,d)));
    var width: f32 = tilt.w*sqrt(max(0.0,1.0-h))*(0.785+0.176*sin(7.64*h+bend.w*8.0));
    if (bend.z > 0.942) {
        var plume: f32 = smoothstep(0.767,0.849,h)*(1.0-smoothstep(0.851,1.0,h));
        var comb: f32 = abs(fract(42.0*h-0.87*abs(x)/tilt.w+step(0.0,x)*0.443)-0.5);
        var barbs: f32 = (0.45+0.55*bell(3.87*comb))*(0.823+0.109*sin(h*119.0+bend.w));
        width = tilt.w*(0.047+0.112*(1.0-h)+0.837*plume*barbs);
    }
    var coverage: f32 = min(sat(width/foot),sat(0.5+(width-abs(x))/(2.0*foot)));
    if (coverage < 0.009) { return vec4f(180.0); }
    return vec4f(d,h,x/max(width,0.00001),coverage);
}
fn meadow(eye: vec3f, ray: vec3f, record: vec2f, bg: vec3f) -> vec3f {
    var id: i32 = i32(record.y);
    var i: i32 = id%384;
    var row: i32 = id/384;
    var hit: vec4f = bladeHit(eye,ray,i,row,180.0);
    if (hit.x >= 180.0) { return bg; }
    var base: vec4f = textureLoad(harvestTex,vec2i(i,3*row),0);
    var tilt: vec4f = textureLoad(harvestTex,vec2i(i,3*row+1),0);
    var bend: vec4f = textureLoad(harvestTex,vec2i(i,3*row+2),0);
    var h: f32 = hit.y;
    var u: f32 = hit.z;
    var x: f32 = clamp(u,-1.0,1.0);
    var oat: bool = bend.z > 0.942;
    var slope: f32 = (bend.x+2.0*h*bend.y)/(base.w*(1.0+droop(bend.z,bend.w)*(1.0-2.0*h)));
    var axis: vec3f = normalize(vec3f(tilt.x*slope,1.0,tilt.y*slope));
    var facing: vec3f = normalize(vec3f(tilt.y,tilt.z/base.w,-tilt.x));
    var flute: f32 = 0.59*x+0.114*sin(19.0*h*bend.w+17.0*x)+0.67*(bend.z-0.5);
    if (oat) { flute = x*1.29; }
    var normal: vec3f = normalize(facing+cross(facing,axis)*flute);
    var phase: f32 = sat(dot(sun(),ray));
    var grazing: f32 = sat(1.0-abs(dot(ray,normal)));
    var p: vec3f = eye+record.x*ray;
    var clear: f32 = transmission(p);
    var sunny: f32 = sq(h)*(0.183+0.941*clear);
    var gold: f32 = sat(0.108+bend.w*0.68+0.24*sin(p.z*1.83)-0.14*(1.0-h));
    var green: vec3f = mix(vec3f(0.008,0.014,0.003),vec3f(0.107,0.134,0.023),h);
    var straw: vec3f = mix(vec3f(0.082,0.043,0.009),vec3f(0.671,0.302,0.053),h);
    var tint: vec3f = mix(green,straw,gold);
    var fibre: f32 = 0.64+0.18*sin(27.0*x+1.05*cos(h*19.0))+0.16*bell(x*12.0);
    var rim: f32 = smoothstep(0.62,0.998,abs(u));
    var sheen: f32 = pow(sat(dot(reflect(ray,normal),sun())),18.0);
    var amber: vec3f = vec3f(1.62,0.839,0.232);
    var lit: vec3f = tint*fibre*(0.37+sunny*(0.47+1.19*sq(phase)));
    lit += amber*(0.058+sunny)*(0.19*grazing+0.31*sheen+0.093*rim*rim);
    if (oat) {
        var grain: f32 = smoothstep(0.685,0.789,h);
        var awn: f32 = 0.55+0.45*sin(42.0*TAU*h+2.7*x);
        lit = tint*(0.16+0.51*grain)+amber*sunny*(0.047+0.34*rim+0.15*grain*awn);
    }
    lit += amber*(0.063*sq(sunny)+0.23*rim)*pow(phase,23.0)*clear;
    var sundrop: f32 = noise2(vec2f(2.16*f32(96*row+i%96+2688*(i/96))+3.19*x+0.43*sin(31.0*h),73.0*h+1.36*x));
    var dew: f32 = smoothstep(0.771,0.936,sundrop);
    var glow: f32 = lit.r*0.51+clear*sq(h);
    var haze: f32 = pow(phase,7.0)*smoothstep(0.37,0.84,h);
    lit += vec3f(1.47,0.697,0.118)*haze*(0.396*glow+0.436*rim);
    lit *= 0.71+0.39*smoothstep(0.16,0.69,h);
    lit += vec3f(8.41,4.149,1.03)*dew*glow*(0.092+1.174*rim);
    var edgeLight: f32 = bell((x-0.842)*8.7);
    var arc: f32 = bell(3.31*(h-0.721));
    var flare: f32 = bell(5.12*(dot(axis,sun())+0.067));
    lit += vec3f(1.76,0.85,0.132)*edgeLight*arc*(0.153+1.35*flare+0.67*pow(phase,6.0))*clear;
    lit = mix(lit,vec3f(0.706,0.374,0.134),sat(0.014*record.x)*uniforms.veil);
    return mix(bg,lit,hit.w);
}
fn gwHash22(p: vec2i) -> vec2f {
    var hx: u32 = (u32(i32(p.x)) * 1597334677u) ^ (u32(i32(p.y)) * 3812015801u);
    var hy: u32 = (u32(i32(p.x)) * 2971215073u) ^ (u32(i32(p.y)) * 1911520717u);
    hx = (hx ^ (hx >> 16u)) * 2246822519u;
    hy = (hy ^ (hy >> 16u)) * 3266489917u;
    hx = (hx ^ (hx >> 13u)) * 3266489917u;
    hy = (hy ^ (hy >> 13u)) * 2246822519u;
    return vec2f(f32(hx ^ (hx >> 16u)), f32(hy ^ (hy >> 16u))) * 2.32830643654e-10;
}

// 2D cellular edge distance (F2 - F1) for authentic insect-wing stained-glass mullions.
// Returns vec2(edgeDist, cellSeed).
fn gwWingCellEdge(uv: vec2f) -> vec2f {
    var n: vec2f = floor(uv);
    var f: vec2f = fract(uv);
    var d1: f32 = 8.0;
    var d2: f32 = 8.0;
    var id: f32 = 0.0;
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var g: vec2f = vec2f(f32(i), f32(j));
            var o: vec2f = gwHash22(vec2i(n + g));
            var r: vec2f = g + (vec2f(0.14) + 0.72 * o) - f;
            var d: f32 = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
                id = o.x;
            } else if (d < d2) {
                d2 = d;
            }
        }
    }
    return vec2f(sqrt(d2) - sqrt(d1), id);
}

fn glaze(bg: vec3f, eye: vec3f, ray: vec3f, distanceT: f32, i: i32) -> vec3f {
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var across: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var axis: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var up: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var p: vec3f = eye+distanceT*ray;
    var delta: vec3f = p-origin.xyz;
    var st: vec2f = vec2f(dot(delta,across.xyz)/across.w,dot(delta,axis.xyz)/axis.w);
    var u: f32 = sat(st.y*0.5+0.5);
    var key: f32 = origin.w;
    var edge: f32 = -wingSD(st,key);
    var fanX: f32 = (st.x-0.143*sin(u*3.142)+0.119*sin(u*4.137)*st.x)/(0.164+0.931*sqrt(u));
    var mainRib: f32 = abs(fanX);
    var fan: f32 = abs(fract((2.62-0.276*u)*fanX+0.5+0.37*sin(u*4.7+fanX))-0.5);
    var cells: vec2f = vec2f(fanX*3.98,u*8.71)+key*vec2f(13.7,5.3);
    var net: vec2f = gwWingCellEdge(cells);
    var foot: f32 = min(0.143,distanceT/(across.w*min(uniforms.resolution.y,uniforms.resolution.x*1.24)));
    var primary: f32 = 1.0-smoothstep(0.013,0.024+foot,min(mainRib,0.43*fan));
    var rim: f32 = 1.0-smoothstep(0.018,0.035+foot,edge);
    var capillary: f32 = (1.0-smoothstep(0.018,0.066+foot,net.x))*0.817;
    var vein: f32 = max(rim,max(primary,capillary));
    var n: vec3f = up.xyz+2.0*up.w*(st.y*axis.xyz/axis.w+0.32*st.x*across.xyz/across.w);
    var textureV: f32 = noise2(st*vec2f(43.0,116.0));
    n = normalize(n+(0.067*(net.y-0.5)+0.049*vein+0.021*textureV)*across.xyz);
    var cosine: f32 = sat(abs(dot(ray,n)));
    var fresnel: f32 = pow(1.0-cosine,2.4);
    var phase: f32 = 5.41*cosine+2.9*u+0.46*net.y+key*11.0+5.43*fanX;
    var opal: vec3f = vec3f(0.55)+0.45*cos(vec3f(phase)+vec3f(0.0,2.094,4.188));
    var amber: vec3f = vec3f(1.27,0.623,0.192);
    var tint: vec3f = mix(vec3f(1.19,0.713,0.326),mix(vec3f(0.076,1.048,0.857),vec3f(1.21,0.213,0.748),opal.b),0.743*opal.g);
    var lit: f32 = transmission(p);
    var align: f32 = sat(dot(ray,sun()));
    var scattering: f32 = 0.346*sq(align)+1.38*pow(align,23.0);
    var transmitted: vec3f = bg*mix(vec3f(1.0),tint,0.61);
    var fleck: f32 = pow(sat((textureV+0.51*net.y)/1.47),10.0);
    var glow: vec3f = tint*(0.079+0.329*scattering)*(0.52+0.64*net.y+0.93*fleck)+0.381*opal*fresnel;
    var glass: vec3f = transmitted+glow*(0.39+0.61*lit);
    glass += vec3f(2.92,1.73,0.43)*scattering*fleck*(0.79+0.598*lit);
    var chitin: vec3f = mix(vec3f(0.113,0.031,0.004),amber,0.118*net.y*scattering*lit);
    var color: vec3f = mix(glass,chitin,vein*0.871);
    color += amber*(0.33*rim+0.27*primary+0.57*bell(6.9*u)+0.23*fleck)*scattering*lit;
    // Side-scatter along the thick costa and fine liquid beads on the ribs.
    var fine: f32 = noise2(st*vec2f(87.0,232.0)+vec2f(key*29.0));
    var lobe: f32 = bell(5.1*(fanX+0.269))*bell(3.1*(u-0.384));
    var flash: f32 = bell((fine-0.873)*12.0)*(0.56+1.09*capillary);
    var fire: f32 = 1.049*bell(7.86*u)+0.23*bell(8.8*(u-0.166))*bell(fanX*1.42);
    var flare: vec3f = vec3f(2.56,0.82,0.071)*(fire+0.211*lobe);
    color += (0.329+0.54*smoothstep(0.0,0.113,across.w))*(flare+vec3f(10.15,5.89,1.73)*flash*(0.183+1.27*lobe))*(0.43+0.57*lit)*(1.0-0.72*vein);
    return mix(bg,color,sat(0.49+edge/max(foot,0.0001)));
}

fn achene(eye: vec3f, ray: vec3f, dist: f32, i: i32) -> vec3f {
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var p: vec3f = eye+dist*ray;
    var lit: f32 = transmission(p);
    var amber: vec3f = vec3f(1.61,0.832,0.188);
    if (origin.w > 1.9) {
        var stem: vec3f = stalk(eye,ray,origin.xyz,u,v);
        var rib: f32 = 0.51+0.294*cos(stem.z*21.0+stem.y*3.0);
        return mix(vec3f(0.043,0.036,0.007),vec3f(0.389,0.206,0.019),rib*stem.y)+amber*sq(1.0-stem.z)*lit;
    }
    var d: vec3f = p-origin.xyz;
    var st: vec3f = vec3f(dot(d,u.xyz),dot(d,v.xyz),dot(d,w.xyz))/vec3f(u.w,v.w,w.w);
    var n: vec3f = normalize(st.x*u.xyz/u.w+st.y*v.xyz/v.w+st.z*w.xyz/w.w);
    var rim: f32 = sq(sat(1.0-abs(dot(ray,n))));
    var pollen: f32 = noise2(vec2f(31.0*st.y,17.0*atan2(st.z,st.x+0.00001)));
    var budColor: vec3f = mix(vec3f(0.143,0.039,0.005),vec3f(0.436,0.156,0.021),sq(pollen));
    return budColor*(0.47+0.65*lit)+amber*(rim+0.33*pow(pollen,7.0))*(0.28+0.72*lit);
}
fn soilPoint(p: vec2f) -> vec2f {
    var halfSize: vec2f = vec2f(26.0,20.5);
    var home: vec2f = vec2f(0.0,14.5);
    var u: vec2f = (p-home)/halfSize;
    return home+halfSize*(1.0-4.0*abs(fract((u+1.0)*0.25)-0.5));
}
fn floorAt(p: vec2f) -> f32 {
    var site: vec2f = p;
    if (moved) { site = soilPoint(p); }
    var pixel: vec2f = clamp(site/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (!moved && ray.y > 0.03) { return 180.0; }
    var horizon: f32 = 13.54;
    if (moved) {
        horizon = mix(horizon,horizon/max(length(ray.xz),0.0001),viewShift);
        if (min(eye.y,eye.y+ray.y*min(horizon,limit))>1.04) { return 180.0; }
    }
    // Over the near field the two noise bands cannot exceed 0.18
    // and the rolling term vanishes entirely until z = 3.
    var end: vec3f = eye+ray*min(13.54,limit);
    var crest: f32 = 0.18+0.024*max(eye.x,end.x)-0.043*eye.z;
    if (!moved && end.z <= 3.0 && min(end.y,eye.y) > crest) { return 180.0; }
    if (!moved && min(end.y,eye.y) > crest+0.66) { return 180.0; }
    var d: f32 = 0.35;
    var last: f32 = 0.0;
    for (var k: i32 = 0; k < 60; k++) {
        d = min(d,min(horizon,limit));
        var p: vec3f = eye+ray*d;
        var h: f32 = p.y-floorAt(p.xz);
        if (h < 0.0) {
            for (var i: i32 = 0; i < 7; i++) {
                var mid: f32 = (last+d)*0.5;
                var pos: vec3f = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= limit || d >= horizon) { break; }
        last = d;
        d += max(0.039+d*0.011,h*0.691);
    }
    return 180.0;
}

fn ground(p: vec3f, ray: vec3f, t: f32, sunlit: f32) -> vec3f {
    var d: vec2f = vec2f(0.081, 0.0);
    var norm: vec3f = normalize(vec3f(floorAt(p.xz - d) - floorAt(p.xz + d), 0.162, floorAt(p.xz - d.yx) - floorAt(p.xz + d.yx)));
    var fine: f32 = fbm(p.xz * 13.9);
    var field: f32 = fbm(p.xz * 1.86);
    var light: f32 = max(0.0, dot(norm, sun())) * sunlit;
    var glare: f32 = pow(max(0.0, dot(reflect(ray, norm), sun())), 14.0);
    var turf: vec3f = mix(vec3f(0.065, 0.105, 0.032), vec3f(0.48, 0.36, 0.085), smoothstep(0.26, 0.76, field));
    return turf * (0.38 + 1.35 * fine) * (0.28 + 1.18 * light) + vec3f(0.55, 0.40, 0.16) * glare * fine * sunlit;
}

// Logarithmic radial slices allocate comparable projected resolution
// to the close pasture and to the glaciated peaks behind it.
fn ridgeDistance(row: f32) -> f32 { return 13.0*exp2(row/47.0); }
fn compass(col: f32) -> vec2f {
    var a: f32 = (col-895.5)*(3.144/1792.0);
    return vec2f(sin(a),cos(a));
}
fn ridgeAt(i: i32, j: i32, f: f32) -> vec4f {
    var a: vec4f = textureLoad(alpsTex,vec2i(i,j),0);
    var b: vec4f = textureLoad(alpsTex,vec2i(i+1,j),0);
    return mix(a,b,f);
}
fn ridgeColumn(ray: vec3f) -> f32 {
    var bearing: f32 = atan2(ray.x,ray.z);
    var col: f32 = clamp(895.5+bearing*(1792.0/3.144),1.0,1789.99);
    if (moved) {
        var seam: f32 = 894.5*(3.144/1792.0);
        if (bearing< -seam) { bearing += 6.28318530718; }
        col = 895.5+bearing*(1792.0/3.144);
        if (bearing>seam) { col = 1790.0+(bearing-seam)*(1793.0/(6.28318530718-2.0*seam)); }
        col = clamp(col,1.0,3583.0);
    }
    return col;
}
fn ridge(ray: vec3f) -> vec4f {
    if (length(ray.xz)<0.000001) { return vec4f(-1.0); }
    var col: f32 = ridgeColumn(ray);
    var i: i32 = i32(col);
    var f: f32 = fract(col);
    var height: f32 = ray.y/length(ray.xz);
    if ((!moved && height > 0.43) || height>0.9) { return vec4f(-1.0); }
    for (var j: i32 = 0; j < 6; j++) {
        var a: vec4f = textureLoad(foldTex,vec2i(i,j),0);
        var b: vec4f = textureLoad(foldTex,vec2i(i+1,j),0);
        var bounds: vec4f = mix(a,b,f);
        for (var k: i32 = 0; k < 4; k++) {
            if (height > bounds[k]) { continue; }
            var line: i32 = j*32+k*8;
            var prev: vec4f = ridgeAt(i,line,f);
            for (var u: i32 = 1; u <= 8; u++) {
                var y: i32 = line+u;
                var next: vec4f = ridgeAt(i,y,f);
                if (next.x >= height) {
                    var w: f32 = sat((height-prev.x)/max(0.000001,next.x-prev.x));
                    return vec4f(col,f32(y-1)+w,mix(prev.zw,next.zw,w));
                }
                prev = next;
            }
        }
    }
    return vec4f(-1.0);
}

fn rangeLight(ray: vec3f, hit: vec4f) -> vec3f {
    var i: i32 = i32(hit.x);
    var j: i32 = clamp(i32(floor(hit.y)),0,191);
    var f: f32 = fract(hit.x);
    var g: f32 = fract(max(0.0,hit.y));
    var radial: f32 = ridgeDistance(hit.y);
    var d: f32 = ridgeDistance(f32(j+1))-ridgeDistance(f32(j));
    var along: f32 = (ridgeAt(i,j+1,f).y-ridgeAt(i,j,f).y)/d;
    var cross0: f32 = ridgeAt(i+1,j,f).y-ridgeAt(i-1,j,f).y;
    var cross1: f32 = ridgeAt(i+1,j+1,f).y-ridgeAt(i-1,j+1,f).y;
    var slope: f32 = mix(cross0,cross1,g)/(radial*(6.288/1792.0));
    var dir: vec2f = normalize(ray.xz);
    var grad: vec2f = -slope*vec2f(dir.y,-dir.x)-along*dir;
    var n: vec3f = normalize(vec3f(grad.x,1.0,grad.y));
    var p: vec3f = station()+ray*(radial/length(ray.xz));
    var nearSun: f32 = exp(-3.91*length(ray-sun()));
    var stoneUV: vec2f = vec2f(p.x+0.71*p.z,p.y+0.37*p.z);
    var rock: f32 = fbm(stoneUV*vec2f(0.92,0.32));
    var exposed: f32 = smoothstep(-0.153,0.074,dot(sun(),n));
    var snow: f32 = smoothstep(0.824,1.068,n.y*0.45+0.61*rock+0.21*hit.w+0.0121*p.y-0.108);
    var slate: vec3f = mix(vec3f(0.013,0.039,0.081),vec3f(0.064,0.093,0.119),rock);
    var ice: vec3f = mix(vec3f(0.221,0.303,0.439),vec3f(2.19,1.26,0.576),exposed);
    var peak: vec3f = mix(slate,ice,snow)*(0.56+0.79*rock);
    var turf: vec3f = mix(vec3f(0.033,0.063,0.023),vec3f(0.339,0.208,0.046),hit.w);
    var hill: vec3f = turf*(0.284+0.71*exposed)*(0.52+0.754*rock);
    hill += vec3f(1.07,0.556,0.143)*pow(sat(dot(n,sun())+0.37),2.81)*rock;
    var field: f32 = fbm(vec2f(0.181*p.x+0.17*p.z,0.429*p.z));
    var meadow: f32 = sat(0.416+2.64*dot(n,sun()))*smoothstep(0.18,0.788,field);
    hill += vec3f(0.572,0.284,0.041)*meadow*(0.659+0.543*hit.w);
    hill *= 0.51+0.83*field;
    var valley: vec3f = mix(hill,peak,hit.z);
    var air: vec3f = mix(vec3f(0.093,0.179,0.266),vec3f(1.23,0.517,0.081),nearSun);
    var haze: f32 = sat((0.071+0.0022*radial)*(0.63+uniforms.veil));
    return mix(valley,air,haze)+vec3f(1.6,0.736,0.17)*nearSun*nearSun*(0.28+0.42*uniforms.veil);
}
// Sheared cloud banks shade one another against the setting sun.
// Use the change of optical depth toward the sun for the silver edge.
fn billow(uv: vec2f) -> f32 {
    var roll: f32 = noise2(uv*vec2f(0.939,0.517));
    return fbm(uv+vec2f(0.51*roll,-0.673*roll));
}

fn sunset(ray: vec3f, t: f32) -> vec3f {
    var glare: f32 = length(ray-sun());
    var up: f32 = sat(ray.y);
    var zen: vec3f = vec3f(0.049,0.163,0.298);
    var dusk: vec3f = vec3f(0.298,0.293,0.368);
    var apricot: vec3f = vec3f(1.649,0.565,0.132);
    var sky: vec3f = mix(apricot,dusk,smoothstep(0.026,0.246,up));
    sky = mix(sky,zen,smoothstep(0.14,0.436,up));
    var uv: vec2f = ray.xz/max(0.051,ray.y+0.071);
    uv = uv*vec2f(1.63,2.24)+vec2f(0.31*sin(t)+37.17,0.14*cos(t)+18.89);
    var cloud: f32 = billow(uv);
    var underside: f32 = billow(uv*1.86-vec2f(0.29*cos(t),0.109*sin(t)));
    var vapour: f32 = cloud*0.71+underside*0.29;
    var mask: f32 = smoothstep(0.416,0.659,vapour)*smoothstep(0.053,0.241,up+0.083);
    var offset: vec2f = vec2f(sun().x-ray.x,1.03)*0.147;
    var porosity: f32 = billow(uv+offset);
    var occlusion: f32 = smoothstep(0.38,0.681,porosity+0.41*(cloud-0.45));
    var rose: vec3f = mix(vec3f(1.082,0.532,0.319),vec3f(0.157,0.193,0.257),occlusion);
    var edge: f32 = bell((vapour-0.513)*29.0)*sat(1.16-occlusion);
    rose += vec3f(3.41,1.627,0.418)*edge*(0.24+exp(-2.85*glare));
    sky = mix(sky,rose,mask);
    var rayAngle: f32 = atan2(ray.y-sun().y,ray.x-sun().x+0.000001);
    var beam: f32 = pow(0.5+0.5*cos(rayAngle*10.0),21.0)*exp(-14.0*glare);
    sky += vec3f(1.87,0.913,0.233)*(0.49*exp(-4.56*glare)+1.88*exp(-34.0*glare)+0.764*beam);
    sky += vec3f(12.0,8.6,5.74)*(1.0-smoothstep(0.011,0.015,glare));
    return sky;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var eye: vec3f = station();
    if (moved && eye.y<floorAt(eye.xz)) { return vec4f(0.009,0.005,0.002,0.0); }
    var ray: vec3f = viewRay(uv);
    var t: f32 = TAU*fract(uniforms.time);
    var size: vec2i = vec2i(textureDimensions(strawTex,0));
    var i: vec2i = clamp(vec2i(uv*vec2f(size)),vec2i(0),size-vec2i(1));
    var field: vec4f = textureLoad(strawTex,i,0);
    var limit: f32 = 179.0;
    var covered: bool = field.y >= 0.0 && field.z == field.x && field.w < 0.0;
    if (covered) { limit = field.x; }
    var localRay: vec3f = filmPoint(ray);
    var hit: vec4f = trace(eye,ray,limit,cameraBin(localRay.xy/max(0.000001,localRay.z)),0);
    var depth: f32 = terrain(eye,ray,hit.x);
    var c: vec3f = vec3f(0.0);
    if (depth < hit.x) {
        var p: vec3f = eye+ray*depth;
        c = ground(p,ray,t,transmission(p));
        var rr: f32 = depth*length(ray.xz);
        if (viewShift>0.0 && rr>4.5) {
            var col: f32 = ridgeColumn(ray);
            var edge: vec4f = ridgeAt(i32(col),0,fract(col));
            var nearRidge: vec4f = vec4f(col,47.0*log2(rr/13.0),edge.zw);
            c = mix(c,rangeLight(ray,nearRidge),viewShift*smoothstep(4.5,12.5,rr));
        }
    } else if (hit.x < limit) {
        depth = hit.x;
        c = achene(eye,ray,depth,i32(plantIds.x)-1);
    } else if (covered) {
        depth = 180.0;
    } else {
        var mountain: vec4f = ridge(ray);
        if (mountain.x > 0.0) {
            depth = ridgeDistance(mountain.y)/length(ray.xz);
            c = rangeLight(ray,mountain);
        } else {
            c = sunset(ray,t);
        }
    }
    var wing0: i32 = i32(plantIds.y)-1;
    var wing1: i32 = i32(plantIds.z)-1;
    // Merge two distance-sorted streams. Choose the farthest layer
    // still in front of the paint surface, then advance that stream.
    var d0: f32 = field.x;
    var d1: f32 = field.z;
    if (field.w < 0.0 || d1 >= depth) { d1 = -1.0; }
    if (field.y < 0.0 || d0 >= depth) { d0 = -1.0; }
    var a: f32 = hit.y;
    var b: f32 = hit.z;
    if (wing0 < 0 || a >= depth) { a = -1.0; }
    if (wing1 < 0 || b >= depth) { b = -1.0; }
    for (var j: i32 = 0; j < 4; j++) {
        var next: f32 = max(max(a,b),max(d0,d1));
        if (next < 0.0) { break; }
        if (next == a || next == b) {
            var index: i32 = wing0;
            if (next == b) { index = wing1; b = -1.0; }
            else { a = -1.0; }
            c = glaze(c,eye,ray,next,index);
        } else {
            var id: f32 = field.y;
            if (next == d1) { id = field.w; d1 = -1.0; }
            else { d0 = -1.0; }
            c = meadow(eye,ray,vec2f(next,id),c);
        }
        depth = next;
    }
    return vec4f(max(c,vec3f(0.0)),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
