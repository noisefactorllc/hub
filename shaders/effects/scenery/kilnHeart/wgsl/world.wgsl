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
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ironSampler: sampler;
@group(0) @binding(2) var poseTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var binsTex: texture_2d<f32>;
@group(0) @binding(6) var feedTex: texture_2d<f32>;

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

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
}

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn shotEye() -> vec3f {
    return vec3f(2.717*(uniforms.travel-0.5),2.719+0.93*(uniforms.altitude-0.5),2.19*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    var shift: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.7);
    var span: vec3f = vec3f(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    var scaled: vec3f = shift/span;
    return origin+shift/sqrt(vec3f(1.0)+scaled*scaled);
}
fn sun() -> vec3f { return vec3f(-0.213,1.0,0.171); }
fn projectSun(p: vec3f) -> vec2f {
    return (p.xz-p.y*sun().xz-vec2f(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
fn wheelR(k: f32) -> f32 { return 1.817+1.907*k; }
fn wheelA(k: f32) -> f32 {
    return (uniforms.incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
fn spin(k: f32) -> f32 {
    var t: f32 = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
fn gauge(k: f32) -> f32 { return 0.193+0.061*k; }
fn wheel(k: f32) -> vec3f {
    return vec3f(0.0,5.371+1.373*k+0.719*(uniforms.lift-0.5),14.31);
}
fn axial(k: f32) -> vec3f {
    var a: f32 = wheelA(k);
    return vec3f(0.0,cos(a),sin(a));
}
fn radiusAxis(k: f32, theta: f32) -> vec3f {
    var a: f32 = wheelA(k);
    return vec3f(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = shotEye();
    var t: f32 = turnTime();
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var narrow: f32 = 1.0-smoothstep(0.69,1.41,aspect);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.191);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.019*sin(t*2.0));
    var pitch: f32 = 0.233+0.021*eye.z-0.047*(eye.y-2.719)+0.013*cos(t);
    var yz: vec2f = turn(vec2f(film.y,1.141-0.311*narrow),-pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.069*eye.x-0.013*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn ironAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    return textureSampleLevel(landTex,ironSampler,(q+vec2f(0.5))/768.0,0.0);
}
fn transmission(p: vec3f) -> f32 {
    var uv: vec2f = projectSun(p);
    var q: vec2f = clamp((uv+vec2f(1.0))*192.0-vec2f(0.5),vec2f(0.0),vec2f(382.999));
    var base: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.087),vec4f(0.137),vec4f(p.y)-z+vec4f(0.13));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    return mix(light,1.0,smoothstep(0.89,0.999,max(abs(uv.x),abs(uv.y))));
}
// A shared set of masks projects exact oriented components into
// perspective tiles and the overhead transmission atlas.
fn trace(eye: vec3f, ray: vec3f, limit: f32, tileUV: vec2f, viewId: i32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var tile: vec2i = clamp(vec2i((tileUV+vec2f(1.0))*vec2f(32.0,24.0)),vec2i(0),vec2i(63,47));
    for (var g: i32 = 0; g<14; g++) {
        var words: vec4f = textureLoad(binsTex,tile+vec2i(64*g,48*viewId),0);
        if (dot(words,vec4f(1.0))==0.0) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 80*g+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var rel: vec3f = eye-origin.xyz;
                var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                var extent: vec3f = vec3f(u.w,v.w,w.w);
                var inv: vec3f = inverseRay(d);
                var c0: vec3f = (-extent-o)*inv;
                var c1: vec3f = (extent-o)*inv;
                var lo: vec3f = min(c0,c1);
                var hi: vec3f = max(c0,c1);
                var nearT: f32 = max(lo.x,max(lo.y,lo.z));
                var farT: f32 = min(hi.x,min(hi.y,hi.z));
                if (nearT>=min(best.x,farT) || farT<0.0) { continue; }
                if (origin.w>=20.0) {
                    var a: f32 = dot(d.xz,d.xz);
                    if (a>0.000000001) {
                        var middle: f32 = -dot(o.xz,d.xz)/a;
                        var r: vec2f = o.xz+d.xz*middle;
                        var h: f32 = sq(extent.x)-dot(r,r);
                        if (h<=0.0) { continue; }
                        var span: f32 = sqrt(h/a);
                        nearT = max(nearT,middle-span);
                        farT = min(farT,middle+span);
                    } else if (dot(o.xz,o.xz)>sq(extent.x)) { continue; }
                }
                if (nearT>0.0 && nearT<min(best.x,farT)) {
                    best = vec3f(nearT,f32(i),farT-nearT);
                }
            }
        }
    }
    return best;
}
// Intersect an annular cylinder, retaining both intervals across the bore.
fn sleeve(o: vec3f, d: vec3f, ring: f32, bore: f32, h: f32) -> f32 {
    var slab: vec2f = (vec2f(-h,h)-vec2f(o.y))*reciprocal(d.y);
    var lo: f32 = min(slab.x,slab.y);
    var hi: f32 = max(slab.x,slab.y);
    var a: f32 = dot(d.xz,d.xz);
    if (a<0.000000001) {
        var r: f32 = length(o.xz);
        if (r<ring && r>=bore && lo>0.0) { return lo; }
        return 131.0;
    }
    var mid: f32 = -dot(d.xz,o.xz)/a;
    var c: vec2f = o.xz+d.xz*mid;
    var dist: f32 = dot(c,c);
    var disc: f32 = ring*ring-dist;
    if (disc<=0.0) { return 131.0; }
    var delta: f32 = sqrt(disc/a);
    lo = max(lo,mid-delta);
    hi = min(hi,mid+delta);
    var inside: f32 = bore*bore-dist;
    if (inside>0.0) {
        var core: f32 = sqrt(inside/a);
        if (lo>=mid-core && lo<mid+core) { lo = mid+core; }
    }
    if (lo<hi && lo>0.0) { return lo; }
    return 131.0;
}
fn machine(eye: vec3f, ray: vec3f, raw: vec3f) -> vec3f {
    var hit: vec3f = raw;
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = f32(i);
        var rel: vec3f = eye-wheel(k);
        var a: f32 = -wheelA(k);
        var o: vec3f = vec3f(rel.x,turn(rel.yz,a));
        var d: vec3f = vec3f(ray.x,turn(ray.yz,a));
        var r: f32 = wheelR(k);
        var distanceT: f32 = sleeve(o,d,r+0.017,r-0.311-0.081*k,gauge(k));
        if (distanceT<hit.x) { hit = vec3f(distanceT,1120.0+k,0.0); }
    }
    var local: vec3f = eye-vec3f(0.0,1.011,14.31);
    var apron: f32 = sleeve(local,ray,3.931,3.679,1.107);
    if (apron<hit.x) { hit = vec3f(apron,1123.0,0.0); }
    var lip: f32 = sleeve(local-vec3f(0.0,0.991,0.0),ray,4.047,3.661,0.11);
    if (lip<hit.x) { hit = vec3f(lip,1124.0,0.0); }
    var steel: f32 = sleeve(local-vec3f(0.0,1.059,0.0),ray,3.701,0.0,0.037);
    if (steel<hit.x) { hit = vec3f(steel,1125.0,0.0); }
    return hit;
}
// Polished ridges, scale, and reflected glow from the bath and the
// overhead belt. The roughness varies within the same casting.
fn foundry(p: vec3f, ray: vec3f, n: vec3f, sheet: vec2f, rough: f32, sunlit: f32) -> vec3f {
    var m: vec4f = ironAt(sheet*0.891);
    var f: vec4f = ironAt(sheet*2.371);
    var rust: f32 = smoothstep(0.317,0.71,0.5*m.x+0.37*f.x+0.31*m.y);
    var gunmetal: vec3f = mix(vec3f(0.037,0.047,0.053),vec3f(0.091,0.063,0.047),rust*rough);
    gunmetal *= (0.39+0.79*m.y+0.431*f.z)*(1.0-0.371*rough*f.w);
    var furnace: vec3f = vec3f(0.0,2.13,14.31)-p;
    var atten: f32 = 1.0/(1.0+0.037*dot(furnace,furnace));
    var dir: vec3f = normalize(furnace);
    var g: vec3f = normalize(n+0.179*rough*(m.xyz-vec3f(0.5)));
    var r: vec3f = reflect(ray,g);
    var fres: f32 = pow(sat(1.0+dot(ray,g)),3.2);
    var spec: f32 = pow(sat(dot(r,dir)),23.0);
    var underLit: f32 = sat(dot(g,dir)*0.711+0.29);
    var coolTop: f32 = sat(g.y*0.57+0.43);
    var c: vec3f = gunmetal*(vec3f(0.47,0.579,0.71)*coolTop*(0.61+0.91*sunlit)+vec3f(3.731,1.131,0.231)*underLit*atten);
    c += vec3f(1.31,0.53,0.137)*spec*atten*(0.43+0.6*f.z);
    c += vec3f(0.231,0.273,0.331)*fres*coolTop*(0.271+0.73*m.y);
    var along: f32 = max(0.0,dot(furnace.xz,r.xz)/max(dot(r.xz,r.xz),0.0001));
    var miss: f32 = length(furnace.xz-r.xz*along);
    var rise: f32 = p.y+along*r.y;
    var belt: f32 = (1.0-smoothstep(4.31,6.81,miss))*bell(0.531*(rise-7.771));
    c += vec3f(0.217,0.091,0.019)*belt*(0.311+0.917*sq(f.y));
    var rim: f32 = pow(sat(dot(r,normalize(sun()))),71.0);
    c += vec3f(1.21,1.31,1.417)*rim*sunlit;
    return c;
}
fn melt(x: f32) -> vec3f {
    var red: vec3f = vec3f(2.711,0.231,0.005);
    var gold: vec3f = vec3f(7.31,2.09,0.179);
    var hot: vec3f = vec3f(13.51,9.211,3.419);
    return mix(mix(red,gold,smoothstep(0.193,0.691,x)),hot,smoothstep(0.69,0.97,x));
}
fn steelwork(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
    var u: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
    var v: vec4f = textureLoad(poseTex, vec2i(2, i), 0);
    var w: vec4f = textureLoad(poseTex, vec2i(3, i), 0);
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = vec3f(u.w, v.w, w.w);
    var st: vec3f = q / size;
    var key: f32 = origin.w;

    var edge: vec3f = size - abs(q);
    var normal: vec3f = u.xyz * mix(-1.0, 1.0, step(0.0, q.x));
    if (edge.y < edge.x) { normal = v.xyz * mix(-1.0, 1.0, step(0.0, q.y)); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * mix(-1.0, 1.0, step(0.0, q.z)); }

    var bevel: f32 = min(max(edge.x,edge.y),min(max(edge.y,edge.z),max(edge.z,edge.x)));
    var sheet: vec2f = vec2f(q.x+q.z,q.y);
    if (edge.y<min(edge.x,edge.z)) { sheet = q.xz; }
    if (key>=20.0) {
        var radius: f32 = length(q.xz);
        var radial: f32 = size.x-radius;
        var angle: f32 = atan2(q.z,sideOf(q.x)*max(0.000001,abs(q.x)));
        if (i>=360 && i<520 && (i-360)%80>=6 && (i-360)%80<12) { angle -= t*sideOf(p.x); }
        bevel = max(edge.y,radial);
        if (radial<edge.y) {
            normal = normalize(q.x*u.xyz+q.z*w.xyz);
            sheet = vec2f(radius*cos(angle)+0.53*radius*sin(angle),q.y);
        } else {
            normal = v.xyz*sideOf(q.y);
            sheet = vec2f(cos(angle),sin(angle))*radius;
        }
    }
    var alloy: vec4f = ironAt(sheet*1.71);
    var lip: f32 = 1.0-smoothstep(0.0,0.013+0.011*alloy.x,bevel);
    var lit: vec3f = foundry(p,ray,normal,sheet,1.0,sunlit);
    var edgeLight: f32 = sat(0.31-0.57*normal.z-0.33*normal.y);
    lit += vec3f(0.261,0.207,0.159)*lip*edgeLight*(0.51+0.69*alloy.z);
    if (key<3.0) {
        var bevelLight: f32 = smoothstep(0.171,0.93,0.49-0.47*normal.x);
        var polish: f32 = pow(sat(1.0+dot(ray,normal)),3.0);
        var root: f32 = 1.0-smoothstep(-0.931,-0.719,st.y-0.07*alloy.y);
        var heat: f32 = sat(root*(0.571+0.431*alloy.x));
        var cut: f32 = 0.5+0.5*sin(q.y*137.11+alloy.x*7.711);
        var temper: f32 = smoothstep(0.043,0.111,abs(st.z))*sq(alloy.y);
        lit *= 0.83+0.711*bevelLight+0.19*cut;
        lit += vec3f(0.17,0.157,0.139)*temper*sat(-normal.z);
        lit += vec3f(0.219,0.211,0.201)*polish*sunlit;
        lit += vec3f(0.261,0.091,0.017)*sq(sat(0.57-0.53*st.y))*alloy.y;
        lit += melt(heat)*heat*(0.047+0.071*alloy.z);
        return lit;
    }
    if (key==6.0) {
        var light: vec3f = vec3f(11.771,4.71,1.091);
        if (p.y>9.71) { light = vec3f(3.71,4.51,5.111); }
        var housing: f32 = sat(-normal.x*sideOf(p.x)+0.93*sat(-normal.z)+0.29*normal.y);
        var windowUV: vec2f = st.yz;
        if (abs(normal.z)>0.53) { windowUV = st.xy; }
        var lens: f32 = 1.0-smoothstep(0.47,0.93,length(windowUV));
        return lit+light*housing*lens*(0.27+1.731*alloy.y);
    }
    if (key==7.0 || key==9.0) {
        lit += vec3f(0.511,0.18,0.009)*sat(0.53-0.21*normal.y-0.47*normal.z)*alloy.x;
    }
    if (key>=20.0) {
        var stripe: f32 = bell((abs(st.y)-0.81)*19.0);
        var joint: f32 = 0.59+0.41*smoothstep(0.67,0.971,abs(st.y));
        lit *= joint;
        lit += vec3f(0.231,0.131,0.071)*stripe*alloy.y;
        if (key==24.0) { lit += vec3f(0.131,0.117,0.103)*alloy.y; }
        var spout: vec3f = vec3f(sideOf(p.x)*4.171,3.451,9.91)-p;
        var spill: f32 = 1.0/(0.131+dot(spout,spout)*2.17);
        lit += vec3f(0.561,0.117,0.009)*spill*sat(0.091+dot(normal,normalize(spout+vec3f(0.00001))))*alloy.y;
        var scratch: f32 = smoothstep(0.661,0.887,alloy.y+0.171*alloy.z);
        lit += vec3f(0.31,0.137,0.051)*scratch*sq(sat(normal.x*-sideOf(p.x)+0.11));
    }
    if (key==5.0 || key==8.0) {
        var grid: vec2f = fract(0.811*sheet)-vec2f(0.5);
        var seam: f32 = max(abs(grid.x),abs(grid.y));
        var rivet: f32 = bell((length(abs(grid)-vec2f(0.411))-0.027)*91.0);
        lit *= 1.0-0.59*smoothstep(0.461,0.491,seam);
        lit += vec3f(0.09,0.073,0.059)*rivet*alloy.z;
    }
    if (i>=240 && i<360) {
        var bearing: f32 = length(st.xz);
        var edgeBand: f32 = bell(17.31*(bearing-0.79));
        if (key==22.0) {
            lit *= 0.511+0.51*bearing;
            lit += vec3f(0.171,0.139,0.097)*edgeBand;
            lit += vec3f(0.311,0.197,0.093)*(1.0-smoothstep(0.231,0.317,bearing))*alloy.x;
        }
        var heat: f32 = smoothstep(0.411,0.97,alloy.x+0.31*alloy.y);
        lit += vec3f(0.291,0.091,0.019)*lip*heat;
        lit *= 0.57+0.731*alloy.x;
    }
    var lamp: vec3f = vec3f(4.921*sideOf(p.x),2.671,7.291)-p;
    var glare: f32 = sat(dot(normalize(lamp+vec3f(0.00001)),normal));
    lit += vec3f(0.137,0.047,0.009)*glare*alloy.y/(0.091+dot(lamp,lamp));
    var spill: f32 = bell((abs(p.x)-5.47)*1.071)*bell((p.y-2.997)*0.911)*bell((p.z-9.41)*0.71);
    lit += vec3f(0.231,0.079,0.017)*sq(alloy.y)*spill*sat(-normal.z+0.317);
    return lit;
}
fn moltenRing(p: vec3f, ray: vec3f, k: f32, sunlit: f32) -> vec3f {
    var q: vec3f = p-wheel(k);
    var axis: vec3f = axial(k);
    var h: f32 = dot(axis,q);
    var radial: vec3f = q-axis*h;
    var radius: f32 = length(radial);
    var unit: vec3f = radial/radius;
    var r: f32 = wheelR(k);
    var outside: f32 = r+0.017-radius;
    var inside: f32 = radius-r+0.311+0.081*k;
    var n: vec3f = sideOf(h)*axis;
    var rim: f32 = min(outside,inside);
    if (rim<gauge(k)-abs(h)) { n = sideOf(outside-inside)*unit; }
    var ring: vec2f = turn(vec2f(q.x,dot(q,radiusAxis(k,1.57079633))),-spin(k));
    var fire: vec4f = ironAt(ring*0.971+vec2f(h));
    var grit: vec4f = ironAt(ring*2.131+vec2f(0.117*cos(turnTime()),0.137*sin(turnTime())));
    var bottom: f32 = (1.0-smoothstep(0.01,0.13,h+gauge(k)-0.047*fire.y));
    var alloy: f32 = sat(0.19*fire.z+0.77*fire.x+0.51*grit.y+0.39*grit.w-0.42);
    var heat: f32 = bottom*(0.171+0.829*alloy)+0.09*bell(9.0*(inside-0.09));
    var c: vec3f = foundry(p,ray,n,ring,0.79,sunlit);
    c += melt(alloy)*heat*(0.17+1.31*fire.y+0.29*grit.z);
    var channel: f32 = bell(47.1*(inside-0.131));
    c += melt(grit.y)*channel*bottom*sq(fire.y);
    c += vec3f(1.31,0.231,0.007)*bell(71.0*(inside-0.037))*sat(0.17-h);
    return c;
}
fn bath(p: vec3f, ray: vec3f, id: i32, t: f32, sunlit: f32) -> vec3f {
    var rel: vec2f = p.xz-vec2f(0.0,14.31);
    var r: f32 = length(rel);
    var angle: f32 = atan2(rel.y,sideOf(rel.x)*max(abs(rel.x),0.00001));
    var metal: vec4f = ironAt(p.xz+vec2f(0.093*cos(t),0.091*sin(t)));
    if (id==1125) {
        var flow: vec4f = ironAt(turn(rel,t)*0.61+0.19*(metal.yx-vec2f(0.5)));
        var boil: f32 = sat(0.431*flow.x+0.479*flow.y+0.19*metal.z+0.437*flow.w);
        return melt(boil)*(0.57+1.17*flow.x+0.411*metal.z);
    }
    if (id==1123 || id==1124) {
        var radial: vec3f = normalize(vec3f(rel.x,0.0,rel.y));
        var n: vec3f = radial;
        if (r<3.711) { n = -n; }
        if (p.y>2.109 && r<4.046) { n = vec3f(0.0,1.0,0.0); }
        var uv: vec2f = vec2f(p.x+0.311*p.z,p.y);
        var c: vec3f = foundry(p,ray,n,uv,0.91,sunlit);
        var scale: vec4f = ironAt(uv*0.971);
        var runoff: vec4f = ironAt(uv*vec2f(1.311,0.39)+vec2f(0.0,9.0*fract(uniforms.time)));
        var crest: f32 = bell(19.7*(p.y-2.11));
        var seam: f32 = bell(13.31*sin(angle*13.0));
        c *= (0.71+0.471*scale.z)*(1.0-0.73*seam);
        c += vec3f(0.21,0.047,0.013)*scale.x*(0.37+0.91*crest);
        var spill: f32 = smoothstep(0.59,0.913,0.911*runoff.x+0.31*runoff.y+0.19*runoff.w);
        var width: f32 = 0.231+0.19*scale.x;
        var flow: f32 = bell((p.x-0.279-0.117*sin(3.91*p.y+3.0*t))/width)*step(p.z,14.31);
        var edge: f32 = (0.11+0.57*spill)*crest+(0.051+0.619*spill)*flow;
        var crust: f32 = 0.29+1.49*sq(scale.x);
        edge += bell(63.71*(p.y-1.539))*sq(scale.y)*0.057;
        c *= crust;
        c += vec3f(0.219,0.101,0.047)*sq(radial.x)*scale.z;
        var patina: vec4f = ironAt(uv*2.731);
        var stud: f32 = length(vec2f(0.53*sin(angle*23.0),p.y-1.891));
        c += vec3f(0.211,0.137,0.071)*bell((stud-0.031)*171.0)*scale.x;
        var molten: f32 = bell(0.91*(abs(p.x)-3.517))*sq(scale.y);
        c += vec3f(0.831,0.231,0.037)*molten*sq(patina.z);
        var oxidation: f32 = smoothstep(0.341,0.731,0.771*scale.x+0.231*patina.z+0.131*patina.y);
        var mottled: f32 = 0.19+0.391*patina.z+1.131*oxidation;
        c *= mottled;
        c += vec3f(0.071,0.053,0.047)*patina.w*oxidation;
        c += vec3f(0.417,0.079,0.011)*sq(scale.y)*sq(radial.x)*sq(patina.z);
        c += vec3f(0.531,0.097,0.007)*sq(spill)*sat(2.2-p.y)*sq(oxidation);
        return c+melt(runoff.y+0.19*metal.z)*edge;
    }
    var slag: f32 = metal.x;
    var groove: f32 = abs(slag-0.49);
    var floorC: vec3f = vec3f(0.021,0.031,0.037)*(0.41+0.871*metal.y);
    var grid: vec2f = abs(fract(p.xz*0.45)-vec2f(0.5));
    floorC *= 0.43+0.57*smoothstep(0.01,0.04,min(grid.x,grid.y));
    var wet: f32 = exp(-0.431*max(0.0,r-3.91));
    var river: f32 = exp(-57.0*groove)*sq(metal.y);
    var light: f32 = bell(0.79*(r-5.711));
    return floorC+vec3f(0.411,0.071,0.017)*wet*metal.z+melt(slag)*(0.611+1.27*metal.w+river)*(river*wet+light);
}
fn pours(eye: vec3f, ray: vec3f, under: vec3f, depth: f32, t: f32) -> vec3f {
    var sum: vec3f = under;
    var inv: f32 = 1.0/max(dot(ray.xz,ray.xz),0.001);
    for (var i: i32 = 0; i<21; i++) {
        var source: vec4f = textureLoad(feedTex,vec2i(0,i),0);
        var xz: vec2f = source.xz-eye.xz;
        var d: f32 = dot(xz,ray.xz)*inv;
        var y: f32 = eye.y+d*ray.y;
        if (d>depth+1.71 || y>source.y+0.631 || y< -0.71) { continue; }
        var off: vec2f = xz-d*ray.xz;
        var view: f32 = dot(off,off);
        if (view>2.21) { continue; }
        var jet: vec4f = textureLoad(feedTex,vec2i(1,i),0);
        var fall: f32 = max(0.0,source.y-y);
        var aim: vec2f = xz+jet.xy*sqrt(fall);
        d = dot(aim,ray.xz)*inv;
        if (d<=0.0 || d>depth+0.491) { continue; }
        y = eye.y+d*ray.y;
        if (y>source.y+0.119 || y<jet.z-0.191) { continue; }
        var k: f32 = f32(i);
        var phase: f32 = 11.71*sqrt(0.051+max(0.0,source.y-y))-13.0*t+3.71*k;
        var wobble: f32 = 0.009*sin(phase)+0.005*cos(phase*2.0+3.711*k);
        if (dot(ray.xz,ray.xz)<0.00000001) { continue; }
        var across: vec2f = normalize(vec2f(ray.z,-ray.x));
        var u: f32 = dot(across,aim-d*ray.xz)+wobble*smoothstep(0.01,0.411,fall);
        var mask: f32 = smoothstep(-0.117,0.017,depth-d)*smoothstep(-0.11,0.01,source.y-y);
        mask *= smoothstep(-0.137,0.071,y-jet.z);
        var scale: f32 = source.w*(1.0+0.171*sin(phase*3.0))*inverseSqrt(1.0+0.37*fall);
        var fold: vec4f = ironAt(vec2f(3.71*u+0.073*sin(phase),0.57*y+9.0*fract(uniforms.time)+k));
        var strand: f32 = abs(u)/scale+0.917*(fold.x-0.51);
        var core: f32 = 1.0-smoothstep(0.531,1.391,strand);
        var halo: f32 = 0.079*bell(0.41*strand)+0.031*bell(9.1*u);
        var ripple: f32 = sat(0.411*fold.x+0.771*fold.y+0.39*fold.w);
        var feed: f32 = 0.531+0.27*fold.x;
        if (i<15) { feed *= 0.51+0.49*sq(sat(0.5+0.5*sin(4.0*t+k*3.71))); }
        if (i>=17) {
            var spill: f32 = smoothstep(0.371,0.739,fold.y+0.231*fold.x+0.17*cos(k+3.0*t));
            feed *= 0.11+0.731*spill;
        }
        if (i==1) {
            var sideA: f32 = 0.171+0.079*fold.x+0.037*cos(2.71*y-7.0*t);
            var sideB: f32 = 0.217+0.061*fold.y+0.017*cos(4.71*y-11.0*t);
            var breakUp: f32 = smoothstep(0.39,0.83,fold.x+0.33*fold.y);
            var splash: f32 = bell(39.71*(u-sideA))+bell(27.11*(u+sideB));
            core += smoothstep(0.0,1.17,fall)*splash*breakUp;
            feed = 0.97+0.311*breakUp;
        }
        if (i==2 || i==3 || i==11 || i==14 || i==6 || i==9) { feed += 0.419; }
        if (i==0 || i==5 || i==10) { feed *= 0.031*sq(fold.w); }
        sum += melt(ripple*0.91)*(core+halo)*mask*feed*(0.47+1.13*fold.z);
    }
    return sum;
}
fn hallVisibility(eye: vec3f) -> f32 {
    var axis: vec3f = viewMatrix[2].xyz-vec3f(0.0,0.0,1.0);
    var angle: f32 = length(axis)+0.41*length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.005,0.447,angle+0.177*length(eye-shotEye())+0.67*abs(rigFov()-1.0));
}

fn vaultRoofY(ax: f32) -> f32 {
    if (ax <= 5.4) {
        return 21.70 + (5.4 - ax) * 0.38888889;
    }
    return 16.40 + (12.0 - ax) * 0.45454545;
}

fn vaultBox(eye: vec3f, ray: vec3f, bmin: vec3f, bmax: vec3f, bestT: f32) -> vec4f {
    let inv = inverseRay(ray);
    let t0 = (bmin - eye) * inv;
    let t1 = (bmax - eye) * inv;
    let lo = min(t0, t1);
    let hi = max(t0, t1);
    let tNear = max(lo.x, max(lo.y, lo.z));
    let tFar = min(hi.x, min(hi.y, hi.z));
    if (tNear >= tFar || tNear <= 0.001 || tNear >= bestT) {
        return vec4f(-1.0, 0.0, 0.0, 0.0);
    }
    var n: vec3f = vec3f(-sideOf(ray.x), 0.0, 0.0);
    if (lo.y >= lo.x && lo.y >= lo.z) {
        n = vec3f(0.0, -sideOf(ray.y), 0.0);
    } else if (lo.z > lo.x && lo.z > lo.y) {
        n = vec3f(0.0, 0.0, -sideOf(ray.z));
    }
    return vec4f(tNear, n);
}

fn vaultSlope(eye: vec3f, ray: vec3f, xMin: f32, xMax: f32, zMin: f32, zMax: f32, sX: f32, c0: f32, c1: f32, bestT: f32) -> vec4f {
    let invX = reciprocal(ray.x);
    let invZ = reciprocal(ray.z);
    let ds = sX * ray.x + ray.y;
    let invS = reciprocal(ds);
    let so = sX * eye.x + eye.y;

    let tx0 = (xMin - eye.x) * invX;
    let tx1 = (xMax - eye.x) * invX;
    let loX = min(tx0, tx1);
    let hiX = max(tx0, tx1);

    let tz0 = (zMin - eye.z) * invZ;
    let tz1 = (zMax - eye.z) * invZ;
    let loZ = min(tz0, tz1);
    let hiZ = max(tz0, tz1);

    let ts0 = (c0 - so) * invS;
    let ts1 = (c1 - so) * invS;
    let loS = min(ts0, ts1);
    let hiS = max(ts0, ts1);

    let tNear = max(loS, max(loX, loZ));
    let tFar = min(hiS, min(hiX, hiZ));
    if (tNear >= tFar || tNear <= 0.001 || tNear >= bestT) {
        return vec4f(-1.0, 0.0, 0.0, 0.0);
    }
    var n: vec3f = normalize(vec3f(sX, 1.0, 0.0)) * (-sideOf(ds));
    if (loX > loS && loX >= loZ) {
        n = vec3f(-sideOf(ray.x), 0.0, 0.0);
    } else if (loZ > loS && loZ > loX) {
        n = vec3f(0.0, 0.0, -sideOf(ray.z));
    }
    return vec4f(tNear, n);
}

fn vaultSkyColor(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let elev = ray.y;
    let sunDir = normalize(sun());
    let sunAlign = sat(dot(ray, sunDir));

    // Seam-free isotropic dome sky: smoky steel-mill overcast with cool daylight cloud breaks.
    let dome = ray.xz / (max(elev, 0.0) + 0.42);
    let domeRot = vec2f(0.8 * dome.x - 0.6 * dome.y, 0.6 * dome.x + 0.8 * dome.y);
    let c1 = noise2(dome * 1.12 + vec2f(0.14 * cos(t), 0.11 * sin(t)));
    let c2 = noise2(domeRot * 2.48 + vec2f(-0.10 * sin(t), 0.12 * cos(t)));
    let c3 = ironAt(domeRot * 0.78 + vec2f(0.08 * sin(t), -0.07 * cos(t))).x;
    let c4 = noise2(dome * 4.95 - vec2f(0.09 * cos(t), 0.08 * sin(t)));
    let clouds = sat(0.42 * c1 + 0.28 * c2 + 0.18 * c3 + 0.12 * c4);
    let breakSoft = smoothstep(0.26, 0.74, clouds);
    let breakRim = smoothstep(0.50, 0.84, clouds);

    let skyHoriz = vec3f(0.115, 0.145, 0.185);
    let skyZen = vec3f(0.048, 0.078, 0.125);
    var col: vec3f = mix(skyHoriz, skyZen, smoothstep(0.02, 0.78, elev));

    let smokeDark = vec3f(0.032, 0.042, 0.056);
    let cloudMid = vec3f(0.24, 0.31, 0.40);
    let cloudBright = vec3f(0.56, 0.65, 0.76);
    var cloudCol: vec3f = mix(smokeDark, cloudMid, breakSoft);
    cloudCol = mix(cloudCol, cloudBright, breakRim * (0.42 + 0.58 * sunAlign));
    col = mix(col, cloudCol, (0.42 + 0.54 * breakSoft) * smoothstep(-0.08, 0.28, elev));

    // Overcast daylight sun-break aligned with the foundry skylight shaft direction.
    let sunGlow = sq(sunAlign);
    col += vec3f(0.42, 0.43, 0.44) * sunGlow * (0.28 + 0.72 * breakRim) * smoothstep(-0.02, 0.42, elev);
    col += vec3f(0.32, 0.33, 0.34) * sq(sunGlow) * smoothstep(0.18, 0.72, elev);

    // Distant 360-degree industrial skyline & rising smelter haze on seam-free S^1 dirXZ.
    let horizLen = sqrt(max(0.0001, dot(ray.xz, ray.xz)));
    let dirXZ = ray.xz / horizLen;
    let band = exp(-sq((elev - 0.03) * 4.8));
    let smogPlume = noise2(dirXZ * 3.8 + vec2f(0.18 * cos(t), 0.18 * sin(t)));
    col += vec3f(0.26, 0.072, 0.014) * (0.42 + 0.58 * sq(smogPlume)) * band;

    let roofMask = smoothstep(-0.18, -0.02, elev) * (1.0 - smoothstep(0.16, 0.34, elev));
    if (roofMask > 0.001) {
        let millA = noise2(dirXZ * 4.6 + vec2f(2.3, -1.7) + eye.xz * 0.004);
        let millB = noise2(dirXZ * 14.0 + vec2f(-5.1, 3.9));
        let ridge = 0.042 + 0.068 * smoothstep(0.28, 0.82, millA) + 0.024 * smoothstep(0.58, 0.86, millB);
        let sil = 1.0 - smoothstep(-0.004, 0.004, elev - ridge);
        let millCol = vec3f(0.030, 0.036, 0.044) + vec3f(0.095, 0.030, 0.008) * sq(smogPlume);
        col = mix(col, millCol, sil * roofMask * 0.88);
    }

    // Nadir-safe dark foundry slag yard below the horizon.
    let groundMask = 1.0 - smoothstep(-0.12, 0.02, elev);
    if (groundMask > 0.001) {
        let dist = clamp(max(eye.y + 2.0, 2.5) / max(0.06, -elev + 0.04), 4.0, 96.0);
        let gPos = eye.xz + ray.xz * dist;
        let gTex = ironAt(gPos * 0.22);
        var yard: vec3f = vec3f(0.024, 0.030, 0.036) * (0.55 + 0.75 * gTex.y);
        yard += vec3f(0.085, 0.026, 0.007) * smoothstep(0.45, 0.88, gTex.x) * exp(-dist * 0.025);
        col = mix(col, yard, groundMask);
    }
    return col;
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var smog: f32 = fbm(4.8 * ray.xy + vec2f(0.32 * cos(t), 0.32 * sin(t)));
    var highSteam: f32 = fbm(ray.xy * vec2f(8.5, 3.6) + vec2f(0.0, -0.45 * sin(t)));
    // Dark smoky steel-foundry vault with warm molten furnace underglow & cool grey steam columns.
    var vault: vec3f = vec3f(0.022, 0.026, 0.032) + vec3f(0.11, 0.125, 0.145) * smoothstep(0.32, 0.78, highSteam) * smoothstep(-0.1, 0.55, ray.y);
    var coreLift: f32 = exp(-sq(ray.x * 2.2)) * exp(-2.2 * abs(ray.y - 0.08));
    vault += vec3f(0.279, 0.073, 0.009) * (0.45 + 0.55 * sq(smog)) * coreLift;
    if (hallVisibility(eye)<1.0) {
        return mix(vault,vaultSkyColor(eye,ray,t),hallVisibility(eye));
    }
    let show = hallVisibility(eye);
    if (show <= 0.0001) {
        return mix(vault,vaultSkyColor(eye,ray,t),hallVisibility(eye));
    }
    return mix(vault, vaultSkyColor(eye, ray, t), show);
}

fn vaultSteel(p: vec3f, ray: vec3f, n: vec3f, mat: i32, t: f32) -> vec3f {
    var sheet: vec2f = vec2f(p.x + p.z, p.y);
    if (abs(n.y) > 0.55) {
        sheet = p.xz;
    }
    let m = ironAt(sheet * 0.891);
    let f = ironAt(sheet * 2.371);
    let rust = smoothstep(0.317, 0.71, 0.5 * m.x + 0.37 * f.x + 0.31 * m.y);
    let rough = select(0.92, 0.78, mat == 3);
    var base: vec3f = mix(vec3f(0.038, 0.048, 0.056), vec3f(0.096, 0.064, 0.046), rust * rough);
    base *= (0.44 + 0.74 * m.y + 0.38 * f.z) * (1.0 - 0.32 * rough * f.w);

    if (mat == 1) {
        // Corrugated steel roof deck, eave frieze & gable panels with standing-seam ribs.
        let ribCoord = select(p.z * 9.5, p.x * 11.5, abs(n.z) > 0.7);
        let seam = 0.5 + 0.5 * sin(ribCoord);
        let ribShade = 0.72 + 0.42 * smoothstep(0.18, 0.85, seam);
        base *= ribShade;
        let ridgeLine = smoothstep(0.92, 0.995, seam);
        base += vec3f(0.014, 0.016, 0.019) * ridgeLine;
    } else if (mat == 2) {
        // Riveted heavy structural steel trusses, girders & columns.
        let plate = abs(fract(sheet * 0.62) - vec2f(0.5));
        let plateEdge = smoothstep(0.455, 0.492, max(plate.x, plate.y));
        base *= 1.0 - 0.44 * plateEdge;
        let rivet = bell((length(plate - vec2f(0.415)) - 0.025) * 68.0);
        base += vec3f(0.038, 0.032, 0.026) * rivet * m.z;
    } else if (mat == 3) {
        // Overhead traveling bridge crane: weathered iron-oxide industrial crane steel.
        base = mix(base, vec3f(0.128, 0.068, 0.032) * (0.58 + 0.62 * m.y), 0.44);
        let plate = abs(fract(sheet * 0.75) - vec2f(0.5));
        let seam = smoothstep(0.45, 0.49, max(plate.x, plate.y));
        base *= 1.0 - 0.46 * seam;
        let flange = smoothstep(0.42, 0.485, abs(fract(p.y * 1.08) - 0.5));
        base += vec3f(0.048, 0.036, 0.022) * flange;
    }

    let g = normalize(n + 0.14 * rough * (m.xyz - vec3f(0.5)));
    let r = reflect(ray, g);
    let fres = sq(sq(sat(1.0 + dot(ray, g))));

    // Warm molten bath & suspended gear-wheel furnace underglow.
    let toBath = vec3f(0.0, 2.2, 14.31) - p;
    let attenBath = 1.0 / (1.0 + 0.0075 * dot(toBath, toBath));
    let dirBath = normalize(toBath);
    let litBath = sat(dot(g, dirBath) * 0.68 + 0.32);
    let specBath = sq(sq(sq(sat(dot(r, dirBath)))));

    let toRings = vec3f(0.0, 7.6, 14.31) - p;
    let attenRings = 1.0 / (1.0 + 0.0105 * dot(toRings, toRings));
    let dirRings = normalize(toRings);
    let litRings = sat(dot(g, dirRings) * 0.64 + 0.36);
    let specRings = sq(sq(sq(sat(dot(r, dirRings)))));

    // Cool overcast daylight from the central skylight monitor & exterior roof top.
    let skyProx = exp(-sq(p.x * 0.145)) * smoothstep(14.3, 20.6, p.y);
    let topFace = sat(g.y * 0.56 + 0.44);
    let sideCool = sat(0.32 + 0.45 * skyProx + 0.65 * topFace);
    let sunRim = sq(sq(sq(sat(dot(r, normalize(sun()))))));

    // Local cool fill near the even-bay high-bay ceiling flood lamps.
    let bayWave = 0.5 + 0.5 * cos((p.z - 5.71) * 0.948835);
    let lampNear = exp(-sq((abs(p.x) - 5.15) * 0.65)) * exp(-sq((p.y - 18.95) * 0.55)) * sq(bayWave);

    let warmLight = vec3f(3.10, 0.94, 0.16) * litBath * attenBath + vec3f(1.75, 0.56, 0.10) * litRings * attenRings;
    let coolLight = vec3f(0.42, 0.54, 0.68) * sideCool * (0.64 + 0.82 * skyProx) + vec3f(0.58, 0.70, 0.86) * lampNear;

    var col: vec3f = base * (coolLight + warmLight);
    col += vec3f(1.18, 0.46, 0.11) * (specBath * attenBath + 0.65 * specRings * attenRings) * (0.45 + 0.55 * f.z);
    col += vec3f(0.24, 0.30, 0.38) * fres * (0.35 + 0.75 * topFace + 0.45 * skyProx) * (0.35 + 0.65 * m.y);
    col += vec3f(0.64, 0.70, 0.78) * sunRim * (0.25 + 0.75 * topFace) * (0.35 + 0.65 * skyProx);

    if (mat == 4) {
        // Cool industrial high-bay ceiling flood fixture.
        let face = sat(-n.y * 0.75 + 0.55 * (-n.x * sideOf(p.x)) + 0.22);
        col += vec3f(3.15, 3.85, 4.45) * face * (0.55 + 0.45 * m.y);
    } else if (mat == 5) {
        // Overhead crane amber warning beacon (exact 2-cycle periodic pulse).
        let pulse = 0.78 + 0.22 * sin(2.0 * t);
        col += vec3f(5.2, 1.82, 0.30) * pulse * (0.72 + 0.28 * m.y);
    }
    return col;
}

fn vaultGlass(p: vec3f, ray: vec3f, n: vec3f, kind: i32, t: f32, behind: vec3f) -> vec3f {
    var gUV: vec2f = p.xy;
    if (kind == 1) {
        gUV = p.xz;
    } else if (kind == 2) {
        gUV = p.zy;
    }
    let grime = ironAt(gUV * 0.48 + vec2f(1.7, -2.3));
    let fine = ironAt(gUV * 1.95);
    let soot = smoothstep(0.28, 0.84, 0.55 * grime.x + 0.45 * fine.y);

    // Subtle frosted industrial glass specular + furnace bounce on inner face.
    let toBath = vec3f(0.0, 2.2, 14.31) - p;
    let atten = 1.0 / (1.0 + 0.008 * dot(toBath, toBath));
    let dirBath = normalize(toBath);
    let refl = reflect(ray, n);
    let fres = sq(sq(sat(1.0 + dot(ray, n))));
    let inner = step(0.0, -n.y * 0.6 + dot(n, dirBath));
    let specWarm = sq(sq(sat(dot(refl, dirBath)))) * atten;
    let specCool = sq(sq(sat(dot(refl, normalize(sun())))));

    var glaze: vec3f = vec3f(0.11, 0.145, 0.185) * (0.55 + 0.65 * soot);
    glaze += vec3f(0.82, 0.28, 0.055) * atten * (0.34 + 0.66 * soot) * (0.45 + 0.55 * inner);
    glaze += vec3f(1.05, 0.42, 0.09) * specWarm;
    glaze += vec3f(0.46, 0.55, 0.66) * (fres * 0.55 + specCool * 0.48);

    var alpha: f32 = 0.14 + 0.14 * soot + 0.16 * fres;
    if (kind == 1) {
        // Ribbed overhead skylight glazing: translucent from below and above.
        let rib = 0.5 + 0.5 * sin(p.z * 16.5);
        glaze *= 0.86 + 0.26 * rib;
        alpha = clamp(alpha + 0.04 * rib, 0.12, 0.36);
    } else if (kind == 2) {
        // Clerestory sidewall louvered vent glazing + intermediate steel sash mullion.
        let louver = smoothstep(0.32, 0.72, sin(p.y * 26.0));
        let midPost = 1.0 - smoothstep(-0.996, -0.980, cos((p.z - 5.71) * 1.89767));
        let barMask = sat(midPost + 0.62 * louver);
        let barCol = vaultSteel(p, ray, n, 2, t);
        let paneCol = mix(behind, glaze, clamp(alpha + 0.06, 0.16, 0.38));
        return mix(paneCol, barCol, barMask * 0.86);
    } else {
        // High gable clerestory glazing.
        let rib = 0.5 + 0.5 * sin(p.x * 15.0);
        glaze *= 0.88 + 0.24 * rib;
        alpha = clamp(alpha + 0.08, 0.18, 0.42);
    }
    return mix(behind, glaze, alpha);
}

fn vaultSmoke(eye: vec3f, ray: vec3f, t0: f32, t1: f32, t: f32, col: vec3f) -> vec3f {
    let span = t1 - t0;
    if (span <= 0.05) {
        return col;
    }
    let dt = span / 6.0;
    var tr: f32 = 1.0;
    var air: vec3f = vec3f(0.0);
    let veilScale = 0.42 + 0.58 * uniforms.veil;

    for (var i: i32 = 0; i < 6; i++) {
        let dist = t0 + (f32(i) + 0.5) * dt;
        let p = eye + ray * dist;
        let roofTop = vaultRoofY(abs(p.x));
        if (p.y < 14.6 || p.y > roofTop || abs(p.x) > 12.0 || p.z < -16.0 || p.z > 34.0) {
            continue;
        }
        let swirl = vec2f(0.45 * cos(t), 0.45 * sin(t));
        let uvA = p.xz * 0.135 + vec2f(0.065 * p.y, -0.055 * p.y) + swirl;
        let uvB = vec2f(p.x * 0.23 - p.z * 0.16, p.y * 0.24 + p.z * 0.14) - swirl * 0.72;
        let n1 = noise2(uvA);
        let n2 = ironAt(uvB).x;
        let wisp = smoothstep(0.32, 0.82, 0.62 * n1 + 0.38 * n2);

        let rel = p.xz - vec2f(0.0, 14.31);
        let r2 = dot(rel, rel);
        let corePlume = exp(-r2 * 0.011) * smoothstep(14.5, 16.4, p.y);
        let highDrift = smoothstep(16.6, 22.8, p.y) * exp(-sq(p.x * 0.12));

        let sigma = (0.0045 + 0.022 * wisp * (0.45 + 0.95 * corePlume + 0.45 * highDrift)) * veilScale;
        let a = 1.0 - exp(-dt * sigma);

        let warmSmoke = vec3f(0.92, 0.27, 0.042) * (0.35 + 0.85 * corePlume) * (0.55 + 0.45 * n2);
        let coolSmoke = vec3f(0.19, 0.24, 0.30) * (0.42 + 0.78 * highDrift) * (0.50 + 0.50 * n1);
        let fog = mix(coolSmoke, warmSmoke, sat(0.18 + 0.74 * corePlume));

        air += tr * a * fog;
        tr *= 1.0 - a;
    }
    return col * tr + air;
}

fn upperVault(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    if (!rigChanged()) {
        return prior;
    }

    // Fast outer vault AABB rejection for rays that never enter y >= 14.6.
    let vInv = inverseRay(ray);
    let vt0 = (vec3f(-12.26, 14.60, -16.26) - eye) * vInv;
    let vt1 = (vec3f(12.26, 24.04, 34.26) - eye) * vInv;
    let vLo = min(vt0, vt1);
    let vHi = max(vt0, vt1);
    let vEnter = max(vLo.x, max(vLo.y, vLo.z));
    let vExit = min(vHi.x, min(vHi.y, vHi.z));
    if (vEnter >= vExit || vExit <= 0.001 || vEnter >= prior.w) {
        return prior;
    }

    let t = turnTime();
    var bestT: f32 = prior.w;
    var bestPos: vec3f = vec3f(0.0);
    var bestNorm: vec3f = vec3f(0.0, -1.0, 0.0);
    var bestMat: i32 = 0;

    // Up to two depth-sorted translucent glazing hits (skylight, clerestory, gable window).
    var g1T: f32 = -1.0;
    var g1Pos: vec3f = vec3f(0.0);
    var g1Norm: vec3f = vec3f(0.0, -1.0, 0.0);
    var g1Kind: i32 = 0;

    var g2T: f32 = -1.0;
    var g2Pos: vec3f = vec3f(0.0);
    var g2Norm: vec3f = vec3f(0.0, -1.0, 0.0);
    var g2Kind: i32 = 0;

    // 1. Sloped outer corrugated steel roof decks (y = 16.40 at |x| = 12.0 up to 19.40 at |x| = 5.4).
    let sideC0 = 21.8545454;
    let sideC1 = 22.0345454;
    var h: vec4f = vaultSlope(eye, ray, 5.40, 12.22, -16.22, 34.22, 0.45454545, sideC0, sideC1, bestT);
    if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 1; }
    h = vaultSlope(eye, ray, -12.22, -5.40, -16.22, 34.22, -0.45454545, sideC0, sideC1, bestT);
    if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 1; }

    // 2. Upper eave frieze walls & longitudinal structural girders (crane runways, clerestory sills, purlins, ridge).
    for (var s: i32 = 0; s < 2; s++) {
        let sx = select(1.0, -1.0, s == 0);
        // Upper eave wall band sealing seamlessly onto outer walls at x = +/-12.0, y = 14.60..16.48.
        let wx0 = select(11.74, -12.08, sx < 0.0);
        let wx1 = select(12.08, -11.74, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(wx0, 14.60, -16.08), vec3f(wx1, 16.48, 34.08), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 1; }

        // Crane runway box girder supporting the overhead traveling bridge cranes.
        let rx0 = select(10.42, -11.26, sx < 0.0);
        let rx1 = select(11.26, -10.42, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(rx0, 14.66, -15.96), vec3f(rx1, 15.46, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Clerestory sill curb, middle transom & top eave header along x = +/-5.40.
        let cx0 = select(5.20, -5.60, sx < 0.0);
        let cx1 = select(5.60, -5.20, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(cx0, 19.20, -16.02), vec3f(cx1, 19.62, 34.02), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(cx0, 21.40, -16.02), vec3f(cx1, 21.78, 34.02), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        let tx0 = select(5.28, -5.52, sx < 0.0);
        let tx1 = select(5.52, -5.28, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(tx0, 20.52, -15.96), vec3f(tx1, 20.66, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Mid-slope side roof longitudinal purlins.
        let p1x0 = select(7.42, -7.78, sx < 0.0);
        let p1x1 = select(7.78, -7.42, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(p1x0, 18.02, -15.96), vec3f(p1x1, 18.38, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        let p2x0 = select(9.52, -9.88, sx < 0.0);
        let p2x1 = select(9.88, -9.52, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(p2x0, 17.06, -15.96), vec3f(p2x1, 17.42, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Monitor skylight longitudinal purlin bars (framed both beneath and above glass).
        let sp1x0 = select(1.78, -1.94, sx < 0.0);
        let sp1x1 = select(1.94, -1.78, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(sp1x0, 22.84, -15.96), vec3f(sp1x1, 23.22, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        let sp2x0 = select(3.40, -3.56, sx < 0.0);
        let sp2x1 = select(3.56, -3.40, sx < 0.0);
        h = vaultBox(eye, ray, vec3f(sp2x0, 22.22, -15.96), vec3f(sp2x1, 22.60, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
    }

    // Central monitor ridge spine girder.
    h = vaultBox(eye, ray, vec3f(-0.42, 23.26, -16.16), vec3f(0.42, 23.98, 34.16), bestT);
    if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

    // 3. Two heavy overhead traveling bridge cranes centered cleanly in bay midpoints (fore z = 0.74, aft z = 23.92).
    for (var c: i32 = 0; c < 2; c++) {
        let cz = select(23.92, 0.74, c == 0);
        let tx = select(2.15, -1.65, c == 0);

        // Twin box bridge girders spanning x = [-10.85, +10.85], clearing side roof and trusses cleanly.
        h = vaultBox(eye, ray, vec3f(-10.85, 15.46, cz - 0.74), vec3f(10.85, 16.36, cz - 0.30), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }
        h = vaultBox(eye, ray, vec3f(-10.85, 15.46, cz + 0.30), vec3f(10.85, 16.36, cz + 0.74), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }

        // Crane end-truck wheel carriages riding on runway girders.
        h = vaultBox(eye, ray, vec3f(-11.26, 15.46, cz - 1.06), vec3f(-10.40, 16.20, cz + 1.06), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }
        h = vaultBox(eye, ray, vec3f(10.40, 15.46, cz - 1.06), vec3f(11.26, 16.20, cz + 1.06), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }

        // Central hoist trolley housing, drum & underside sheave head (all y >= 14.72).
        h = vaultBox(eye, ray, vec3f(tx - 0.96, 16.36, cz - 0.78), vec3f(tx + 0.96, 17.24, cz + 0.78), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }
        h = vaultBox(eye, ray, vec3f(tx - 0.34, 14.72, cz - 0.24), vec3f(tx + 0.34, 15.46, cz + 0.24), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(tx - 0.14, 15.20, cz - 0.44), vec3f(tx + 0.14, 15.46, cz - 0.28), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 5; }
    }

    // 4. Transverse riveted roof truss bays (k = -6..+8, z_k = 5.71 + k * 3.311, aligned to hall piers).
    let zEnter = eye.z + ray.z * max(0.0, vEnter);
    let zExit = eye.z + ray.z * min(bestT, vExit);
    let kDir = select(-1, 1, ray.z >= 0.0);
    var kStart: i32 = i32(floor((zEnter - 5.71) / 3.311 + 0.5));
    var kEnd: i32 = i32(floor((zExit - 5.71) / 3.311 + 0.5));
    if (kDir > 0) {
        kStart = max(-6, kStart - 1);
        kEnd = min(8, kEnd + 1);
    } else {
        kStart = min(8, kStart + 1);
        kEnd = max(-6, kEnd - 1);
    }

    let monC0 = 23.80;
    for (var stepIdx: i32 = 0; stepIdx < 16; stepIdx++) {
        let k = kStart + stepIdx * kDir;
        if ((kDir > 0 && k > kEnd) || (kDir < 0 && k < kEnd)) {
            break;
        }
        let zk = 5.71 + f32(k) * 3.311;
        // Quick slab rejection against the bay z-band [zk - 0.22, zk + 0.22].
        let bz0 = (zk - 0.22 - eye.z) * vInv.z;
        let bz1 = (zk + 0.22 - eye.z) * vInv.z;
        let bNear = min(bz0, bz1);
        let bFar = max(bz0, bz1);
        if (bFar <= 0.001 || bNear >= bestT) {
            continue;
        }

        // Wall-pilaster brackets carrying crane runway girders and side roof trusses.
        h = vaultBox(eye, ray, vec3f(-11.76, 14.60, zk - 0.18), vec3f(-11.24, 16.46, zk + 0.18), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(11.24, 14.60, zk - 0.18), vec3f(11.76, 16.46, zk + 0.18), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // High-clearance side-aisle truss tie-chords & monitor tie-chord (clear above bridge cranes).
        h = vaultBox(eye, ray, vec3f(-11.74, 16.52, zk - 0.16), vec3f(-5.40, 16.86, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(5.40, 16.52, zk - 0.16), vec3f(11.74, 16.86, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(-5.40, 19.16, zk - 0.15), vec3f(5.40, 19.56, zk + 0.15), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Monitor curb columns & truss king/queen posts.
        h = vaultBox(eye, ray, vec3f(-5.58, 16.52, zk - 0.16), vec3f(-5.22, 21.74, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(5.22, 16.52, zk - 0.16), vec3f(5.58, 21.74, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(-0.14, 19.56, zk - 0.13), vec3f(0.14, 23.36, zk + 0.13), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(-2.86, 19.56, zk - 0.12), vec3f(-2.60, 22.68, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(2.60, 19.56, zk - 0.12), vec3f(2.86, 22.68, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(-8.74, 16.86, zk - 0.12), vec3f(-8.44, 17.90, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3f(8.44, 16.86, zk - 0.12), vec3f(8.74, 17.90, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Sloped truss rafters beneath outer side roof & framing the monitor skylight roof.
        h = vaultSlope(eye, ray, 5.40, 11.90, zk - 0.15, zk + 0.15, 0.45454545, sideC0 - 0.34, sideC0, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultSlope(eye, ray, -11.90, -5.40, zk - 0.15, zk + 0.15, -0.45454545, sideC0 - 0.34, sideC0, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultSlope(eye, ray, 0.36, 5.40, zk - 0.15, zk + 0.15, 0.38888889, monC0 - 0.30, monC0 + 0.16, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultSlope(eye, ray, -5.40, -0.36, zk - 0.15, zk + 0.15, -0.38888889, monC0 - 0.30, monC0 + 0.16, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Even-bay high-bay industrial ceiling flood lamps tucked inside the monitor curb.
        if (((k + 6) % 2) == 0) {
            h = vaultBox(eye, ray, vec3f(-5.24, 18.80, zk - 0.18), vec3f(-4.96, 19.14, zk + 0.18), bestT);
            if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 4; }
            h = vaultBox(eye, ray, vec3f(4.96, 18.80, zk - 0.18), vec3f(5.24, 19.14, zk + 0.18), bestT);
            if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 4; }
        }
    }

    // 5. Gable end walls at z = -16.0 and z = +34.0 (y >= 14.60 up to roofline, with clerestory gable windows).
    for (var e: i32 = 0; e < 2; e++) {
        let gz0 = select(33.96, -16.24, e == 0);
        let gz1 = select(34.24, -15.96, e == 0);
        h = vaultBox(eye, ray, vec3f(-12.06, 14.60, gz0), vec3f(12.06, 24.00, gz1), bestT);
        if (h.x > 0.0) {
            let gp = eye + ray * h.x;
            let ax = abs(gp.x);
            if (gp.y <= vaultRoofY(ax) + 0.16) {
                let inUpperWin = (ax > 0.52 && ax < 4.78 && gp.y > 19.66 && gp.y < 21.34);
                let onMullion = (abs(ax - 1.94) <= 0.075 || abs(ax - 3.36) <= 0.075 || abs(gp.y - 20.50) <= 0.065);
                if (inUpperWin && !onMullion) {
                    if (g1T < 0.0) { g1T = h.x; g1Pos = gp; g1Norm = h.yzw; g1Kind = 3; }
                    else if (g2T < 0.0) { g2T = h.x; g2Pos = gp; g2Norm = h.yzw; g2Kind = 3; }
                } else {
                    let isFrame = (ax < 0.34 || abs(ax - 5.40) < 0.24 || abs(ax - 8.60) < 0.18 || ax > 11.65 || gp.y < 14.92 || abs(gp.y - 16.58) < 0.20 || abs(gp.y - 19.36) < 0.20 || inUpperWin);
                    bestT = h.x; bestNorm = h.yzw; bestPos = gp; bestMat = select(1, 2, isFrame);
                }
            }
        }
    }

    // 6. Monitor pitched skylight roof (solid eave fascia & end bays; translucent ribbed skylight glazing over hall).
    for (var s: i32 = 0; s < 2; s++) {
        let sX = select(0.38888889, -0.38888889, s == 0);
        let x0 = select(0.0, -5.58, s == 0);
        let x1 = select(5.58, 0.0, s == 0);
        h = vaultSlope(eye, ray, x0, x1, -16.20, 34.20, sX, monC0, monC0 + 0.14, bestT);
        if (h.x > 0.0) {
            let sp = eye + ray * h.x;
            let ax = abs(sp.x);
            let solidRoof = (ax <= 0.44 || ax >= 4.92 || sp.z <= -13.60 || sp.z >= 31.60);
            if (solidRoof) {
                bestT = h.x; bestNorm = h.yzw; bestPos = sp; bestMat = 1;
            } else {
                if (g1T < 0.0) { g1T = h.x; g1Pos = sp; g1Norm = h.yzw; g1Kind = 1; }
                else if (g2T < 0.0) { g2T = h.x; g2Pos = sp; g2Norm = h.yzw; g2Kind = 1; }
            }
        }
    }

    // 7. Clerestory monitor sidewall louvered glazing (x = +/-5.40, y in [19.62, 21.40]).
    for (var s: i32 = 0; s < 2; s++) {
        let lx0 = select(5.38, -5.42, s == 0);
        let lx1 = select(5.42, -5.38, s == 0);
        h = vaultBox(eye, ray, vec3f(lx0, 19.62, -15.96), vec3f(lx1, 21.40, 33.96), bestT);
        if (h.x > 0.0) {
            let lp = eye + ray * h.x;
            if (lp.z <= -13.80 || lp.z >= 31.80) {
                bestT = h.x; bestNorm = h.yzw; bestPos = lp; bestMat = 1;
            } else {
                if (g1T < 0.0) { g1T = h.x; g1Pos = lp; g1Norm = h.yzw; g1Kind = 2; }
                else if (g2T < 0.0) { g2T = h.x; g2Pos = lp; g2Norm = h.yzw; g2Kind = 2; }
            }
        }
    }

    var col: vec3f = prior.rgb;
    if (bestMat > 0) {
        col = vaultSteel(bestPos, ray, bestNorm, bestMat, t);
    }

    // Depth-sorted translucent skylight / clerestory / gable glazing compositing (farther pane first).
    let has1 = (g1T > 0.0 && g1T < bestT);
    let has2 = (g2T > 0.0 && g2T < bestT);
    if (has1 && has2) {
        if (g1T >= g2T) {
            col = vaultGlass(g1Pos, ray, g1Norm, g1Kind, t, col);
            col = vaultGlass(g2Pos, ray, g2Norm, g2Kind, t, col);
        } else {
            col = vaultGlass(g2Pos, ray, g2Norm, g2Kind, t, col);
            col = vaultGlass(g1Pos, ray, g1Norm, g1Kind, t, col);
        }
    } else if (has1) {
        col = vaultGlass(g1Pos, ray, g1Norm, g1Kind, t, col);
    } else if (has2) {
        col = vaultGlass(g2Pos, ray, g2Norm, g2Kind, t, col);
    }

    // Volumetric furnace smoke & skylight mist drifting beneath the upper vault trusses.
    let s0 = max(0.0, vEnter);
    let s1 = min(bestT, vExit);
    col = vaultSmoke(eye, ray, s0, s1, t, col);

    return vec4f(col, bestT);
}

// Long troughs connect the casting stations to the bath. Return a signed
// distance to their union with the transverse drains under the feeders.
fn troughDistance(q: vec2f) -> f32 {
    var x: f32 = abs(q.x);
    var along: f32 = max(abs(x-3.7)-0.323,abs(q.y+1.13)-10.96);
    var across: f32 = max(abs(abs(q.y+8.5)-3.0)-0.261,x-8.68);
    var outer: f32 = max(abs(x-7.31)-0.219,abs(q.y+8.5)-3.19);
    return min(min(along,across),outer);
}

fn crossBars(q: vec2f) -> vec2f {
    return vec2f(q.x+q.y,q.x-q.y)*0.70710678;
}

fn castingFloor(p: vec3f, ray: vec3f, original: vec3f) -> vec3f {
    if (!rigChanged()) { return original; }
    var eye: vec3f = camera();
    var q: vec2f = p.xz;
    var radius: f32 = length(q-vec2f(0.0,14.31));
    var detail: f32 = hallVisibility(eye)*smoothstep(6.71,8.67,radius);
    if (detail<=0.0) { return original; }

    var footprint: f32 = length(p-eye)*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.191);
    var aa: f32 = clamp(footprint*0.57/sqrt(max(-ray.y,0.011)),0.0004,0.119);
    var fine: f32 = 1.0-smoothstep(0.021,0.087,aa);
    var x: f32 = abs(p.x);
    var cut: f32 = troughDistance(q);
    var heat: f32 = exp(-1.97*max(0.0,cut));
    var apron: f32 = 1.0-smoothstep(-4.31,2.93,p.z);
    var grit: vec4f = ironAt(q*0.731+vec2f(2.17,1.61));
    var oxide: vec4f = ironAt(q*0.193+vec2f(3.47,2.59));

    // Staggered firebrick between the tie strips, ash and vitrified slag
    // outside them. A chipped bevel catches the light at each mortar joint.
    var size: vec2f = vec2f(0.614,0.319);
    var course: vec2f = q/size;
    course += vec2f(0.5*floor(course.y),0.0);
    var edge: vec2f = (vec2f(0.5)-abs(fract(course)-vec2f(0.5)))*size;
    var brick: f32 = noise2(floor(course));
    var lip: f32 = min(edge.x,edge.y)-0.014*grit.w-0.013*sq(grit.x);
    var face: f32 = smoothstep(0.004-aa,0.011+aa,lip);
    var bevel: f32 = face*(1.0-smoothstep(0.012,0.029+aa,lip))*fine;
    var path: f32 = 1.0-smoothstep(2.344-aa,2.344+aa,x);
    var fleck: f32 = mix(0.5,grit.z,fine);
    var ash: f32 = (0.417+0.83*oxide.y)*(0.479+0.47*grit.y+0.411*fleck);
    var clay: vec3f = mix(vec3f(0.067,0.056,0.044),vec3f(0.247,0.107,0.043),brick);
    var road: vec3f = original*(0.54+0.39*face)+ash*(clay*(0.21+0.79*face)+vec3f(0.156,0.083,0.041)*bevel);
    var c: vec3f = mix(original+vec3f(0.049,0.038,0.031)*ash,road,path);
    var rail: f32 = abs(x-2.344);
    var pin: f32 = length(vec2f(rail,(fract(q.y/0.383)-0.5)*0.383));
    var stud: f32 = 1.0-smoothstep(0.021-aa,0.031+aa,pin);
    var glint: f32 = (bell(133.0*(rail-0.072))+bell(191.0*(pin-0.023)))*fine;
    var strip: vec3f = vec3f(0.089,0.078,0.071)*ash*(0.87+0.91*stud+3.71*glint);
    c = mix(c,strip,1.0-smoothstep(0.081-aa,0.087+aa,rail));
    var crust: f32 = smoothstep(0.51,0.79,oxide.x+0.23*grit.x-0.19*path);
    c *= 1.0-crust*(0.31+0.41*grit.w);
    c += vec3f(0.319,0.053,0.007)*heat*ash*(0.33+0.67*apron);
    c += vec3f(2.91,0.431,0.031)*heat*crust*sq(grit.w)*sq(fleck);

    // Quench pools reflect the hot mouth and the feeder pairs. Use a
    // perturbed world normal so the highlights travel with the eye.
    var pool: f32 = smoothstep(0.51,0.66,oxide.y+0.17*grit.x-0.09*crust);
    var n: vec3f = normalize(vec3f(0.16*(grit.x-0.5),1.0,0.19*(grit.y-0.5)));
    var bounce: vec3f = reflect(ray,n);
    var light: f32 = pow(sat(dot(bounce,normalize(vec3f(0.0,2.13,14.31)-p))),29.0);
    for (var i: i32 = 0; i<2; i++) {
        var left: vec3f = vec3f(-3.7,1.71,-5.5-6.0*f32(i));
        var right: vec3f = vec3f(3.7,1.71,left.z);
        light += pow(sat(dot(bounce,normalize(left-p))),57.0);
        light += pow(sat(dot(bounce,normalize(right-p))),57.0);
    }
    c += vec3f(1.31,0.327,0.047)*light*(0.073+pool*(0.33+0.71*fleck));

    if (cut<0.108+aa) {
        // Intersect the top and bottom of both diagonal webs. Offset the
        // exposed liquid by its depth, stopping at the inner trough walls.
        var slope: vec2f = ray.xz/max(-ray.y,0.011);
        var bars: vec2f = crossBars(q+0.013*slope);
        var web: vec2f = abs(fract(bars/0.197+vec2f(0.5))-vec2f(0.5))*0.197;
        var gap: vec2f = web-0.013*abs(crossBars(slope));
        var clear: f32 = min(gap.x,gap.y);
        var opening: f32 = smoothstep(0.013-aa,0.021+aa,clear);
        var lipLight: f32 = bell(157.0*(min(web.x,web.y)-0.013))*fine;
        var deep: vec2f = q+0.103*slope;
        var wall: f32 = smoothstep(-0.057-aa,0.012+aa,troughDistance(deep));
        var phase: f32 = turnTime();
        var drift: vec2f = vec2f(0.053*sin(phase+deep.y),9.0*fract(uniforms.time));
        var flow: vec4f = ironAt(deep*vec2f(0.711,0.279)+drift);
        var pour: f32 = length(vec2f(x-3.7,abs(p.z+8.5)-3.0));
        var impact: f32 = bell(1.711*pour)*(0.811+0.139*sin(3.0*phase+9.17*pour));
        var alloy: f32 = sat(0.51*flow.x+0.33*flow.y+0.21*flow.w+0.343*impact);
        var lava: f32 = (0.119+0.451*apron+0.721*impact)*(0.137+0.93*smoothstep(0.27,0.63,alloy));
        var channel: vec3f = mix(melt(alloy)*lava,vec3f(0.63,0.091,0.013)*ash,wall);
        var lattice: vec3f = vec3f(0.107,0.061,0.039)*ash+vec3f(0.421,0.119,0.017)*(lipLight+0.61*impact);
        var rim: vec3f = vec3f(0.117,0.089,0.061)*ash+vec3f(0.413,0.123,0.031)*fine*bell(161.0*(cut-0.063));
        var drain: vec3f = mix(mix(lattice,channel,opening),rim,smoothstep(-0.027-aa,-0.007+aa,cut));
        c = mix(c,drain,1.0-smoothstep(0.077-aa,0.108+aa,cut));
    }
    return mix(original,c,detail);
}

// Local x runs along a bay and z measures the relief into the hall.
struct HallPart {
    n: vec3f,
    t: f32,
    kind: f32,
    edge: f32,
}

fn hallBox(best: HallPart, o: vec3f, d: vec3f, inv: vec3f, r: vec3f, kind: f32) -> HallPart {
    var a: vec3f = (-r-o)*inv;
    var b: vec3f = (r-o)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    var t: f32 = max(lo.x,max(lo.y,lo.z));
    if (t<=0.0001 || t>=min(best.t,min(hi.x,min(hi.y,hi.z)))) { return best; }
    var n: vec3f = vec3f(-sideOf(inv.x),0.0,0.0);
    if (lo.y>lo.x) { n = vec3f(0.0,-sideOf(inv.y),0.0); }
    if (lo.z>max(lo.x,lo.y)) { n = vec3f(0.0,0.0,-sideOf(inv.z)); }
    var e: vec3f = r-abs(o+t*d);
    var edge: f32 = min(max(e.x,e.y),min(max(e.y,e.z),max(e.x,e.z)));
    return HallPart(n,t,kind,edge);
}

// The same hollow-cylinder intersection as the pouring rings, turned to
// the pipe or hatch axis. Keep the bore and the lip as separate surfaces.
fn hallSleeve(best: HallPart, o: vec3f, d: vec3f, r: f32, bore: f32, h: f32, axis: i32, kind: f32) -> HallPart {
    var p: vec3f = o;
    var v: vec3f = d;
    if (axis==0) { p = o.yxz; v = d.yxz; }
    if (axis==2) { p = o.xzy; v = d.xzy; }
    var t: f32 = sleeve(p,v,r,bore,h);
    if (t<=0.0001 || t>=best.t) { return best; }
    var q: vec3f = p+t*v;
    var radial: f32 = length(q.xz);
    var wall: f32 = r-radial;
    if (bore>0.0) { wall = min(wall,radial-bore); }
    var cap: f32 = h-abs(q.y);
    var n: vec3f = vec3f(0.0,sideOf(q.y),0.0);
    if (wall<cap) {
        n = vec3f(q.x,0.0,q.z)/max(0.00001,radial);
        if (bore>0.0 && radial-bore<r-radial) { n = -n; }
    }
    if (axis==0) { n = n.yxz; }
    if (axis==2) { n = n.xzy; }
    return HallPart(n,t,kind,max(wall,cap));
}

fn hallBrace(best: HallPart, o: vec3f, d: vec3f, r: vec3f, a: vec2f, kind: f32) -> HallPart {
    var b: vec2f = vec2f(-a.y,a.x);
    var q: vec3f = vec3f(dot(o.xy,a),dot(o.xy,b),o.z);
    var v: vec3f = vec3f(dot(d.xy,a),dot(d.xy,b),d.z);
    var bar: HallPart = hallBox(best,q,v,inverseRay(v),r,kind);
    if (bar.t>=best.t) { return best; }
    bar.n = vec3f(a*bar.n.x+b*bar.n.y,bar.n.z);
    return bar;
}

fn hallDoor(prior: HallPart, o: vec3f, d: vec3f, inv: vec3f) -> HallPart {
    var p: vec3f = o-vec3f(0.0,3.107,0.0);
    var best: HallPart = hallSleeve(prior,p-vec3f(0.0,0.0,0.463),d,2.103,1.713,0.473,2,8.0);
    best = hallSleeve(best,p-vec3f(0.0,0.0,1.027),d,2.201,1.779,0.109,2,8.0);
    best = hallSleeve(best,p-vec3f(0.0,0.0,0.789),d,1.741,1.517,0.081,2,3.0);
    best = hallSleeve(best,p-vec3f(0.0,0.0,0.117),d,1.719,0.0,0.119,2,5.0);
    best = hallSleeve(best,p-vec3f(0.0,0.0,1.037),d,0.507,0.0,0.267,2,8.0);
    best = hallSleeve(best,p-vec3f(0.0,0.0,1.314),d,0.363,0.0,0.071,2,3.0);
    var spoke: vec2f = vec2f(1.0,0.0);
    for (var i: i32 = 0; i<4; i++) {
        best = hallBrace(best,p-vec3f(0.0,0.0,0.917),d,vec3f(1.811,0.079,0.091),spoke,2.0);
        spoke = vec2f(spoke.x-spoke.y,spoke.x+spoke.y)*0.70710678118;
    }
    best = hallBox(best,p-vec3f(0.0,-2.571,0.471),d,inv,vec3f(1.973,0.537,0.473),2.0);
    return best;
}

fn hallStoke(prior: HallPart, o: vec3f, d: vec3f, inv: vec3f, seed: f32) -> HallPart {
    var p: vec3f = o-vec3f(0.0,2.817,0.0);
    var best: HallPart = hallBox(prior,p-vec3f(0.0,-1.707,0.433),d,inv,vec3f(1.697,0.217,0.439),2.0);
    best = hallBox(best,p-vec3f(0.0,1.709,0.317),d,inv,vec3f(1.641,0.181,0.321),3.0);
    for (var i: i32 = 0; i<2; i++) {
        var s: f32 = f32(i)*2.0-1.0;
        best = hallBox(best,p-vec3f(1.399*s,0.0,0.311),d,inv,vec3f(0.151,1.591,0.321),2.0);
        var a: vec2f = vec2f(0.70710678118,-0.70710678118*s);
        best = hallBrace(best,p-vec3f(1.097*s,1.279,0.309),d,vec3f(0.491,0.231,0.309),a,3.0);
    }
    best = hallBox(best,p-vec3f(0.0,0.0,0.037),d,inv,vec3f(1.311,1.573,0.047),5.0);
    if (seed<0.39) {
        best = hallBox(best,p-vec3f(0.0,0.293,0.211),d,inv,vec3f(1.281,1.291,0.111),6.0);
    }
    for (var i: i32 = 0; i<5; i++) {
        var s: f32 = (f32(i)-2.0)*0.447;
        best = hallBox(best,p-vec3f(s,0.0,0.391),d,inv,vec3f(0.053,1.571,0.071),2.0);
    }
    best = hallBox(best,p-vec3f(0.0,-0.709,0.471),d,inv,vec3f(1.391,0.083,0.059),3.0);
    return best;
}

fn hallBay(prior: HallPart, o: vec3f, d: vec3f, inv: vec3f, halfBay: f32, rangeY: vec2f, seed: f32, door: bool) -> HallPart {
    var best: HallPart = prior;
    // The two halves of each flanged column meet on the bay boundary.
    for (var i: i32 = 0; i<2; i++) {
        var s: f32 = 2.0*f32(i)-1.0;
        var post: vec3f = vec3f(o.x*s-halfBay,o.yz);
        var v: vec3f = vec3f(d.x*s,d.yz);
        var reciprocalV: vec3f = vec3f(inv.x*s,inv.yz);
        var pier: HallPart = hallBox(best,post-vec3f(-0.139,7.391,0.521),v,reciprocalV,vec3f(0.139,7.391,0.53),2.0);
        pier = hallBox(pier,post-vec3f(-0.253,7.391,1.073),v,reciprocalV,vec3f(0.253,7.391,0.079),3.0);
        if (rangeY.x<1.3) {
            pier = hallBox(pier,post-vec3f(-0.337,0.491,0.663),v,reciprocalV,vec3f(0.337,0.491,0.671),2.0);
            pier = hallBox(pier,post-vec3f(-0.371,1.03,0.691),v,reciprocalV,vec3f(0.371,0.109,0.699),3.0);
        }
        if (rangeY.y>4.87 && rangeY.x<7.12) {
            var a: vec2f = vec2f(0.86193422,0.50702013);
            var b: vec2f = vec2f(-a.y,a.x);
            var foot: vec2f = post.yz-vec2f(5.981,1.441);
            var braceO: vec3f = vec3f(post.x+0.217,dot(foot,a),dot(foot,b));
            var braceD: vec3f = vec3f(v.x,dot(v.yz,a),dot(v.yz,b));
            var support: HallPart = hallBox(pier,braceO,braceD,inverseRay(braceD),vec3f(0.117,1.041,0.101),2.0);
            if (support.t<pier.t) {
                pier = support;
                pier.n = vec3f(support.n.x,a*support.n.y+b*support.n.z);
            }
        }
        if (pier.t<best.t) {
            best = pier;
            best.n.x *= s;
        }
    }

    if (rangeY.x<5.971) {
        if (door) { best = hallDoor(best,o,d,inv); }
        else {
            best = hallStoke(best,o,d,inv,seed);
            var returnLine: vec3f = o-vec3f(-1.799,2.971,0.691);
            best = hallSleeve(best,returnLine,d,0.107,0.0,2.971,1,10.0);
            best = hallSleeve(best,returnLine+vec3f(0.0,1.41,0.0),d,0.157,0.0,0.069,1,3.0);
        }
    }
    if (rangeY.x<8.87 && rangeY.y>5.38) {
        // Live steam and return lines run behind the service walk.
        var feed: vec3f = o-vec3f(0.0,5.831,0.691);
        best = hallSleeve(best,feed,d,0.261,0.0,halfBay,0,10.0);
        best = hallSleeve(best,feed-vec3f(0.927,0.0,0.0),d,0.347,0.0,0.091,0,3.0);
        best = hallSleeve(best,feed-vec3f(0.0,0.523,0.0),d,0.119,0.0,halfBay,0,10.0);
        best = hallBox(best,o-vec3f(0.0,6.969,1.011),d,inv,vec3f(halfBay,0.141,1.027),2.0);
        best = hallBox(best,o-vec3f(0.0,6.749,1.917),d,inv,vec3f(halfBay,0.097,0.119),3.0);
        for (var i: i32 = 0; i<2; i++) {
            var k: f32 = f32(i);
            best = hallBox(best,o-vec3f(0.0,7.66+0.591*k,1.951),d,inv,vec3f(halfBay,0.039,0.037),3.0);
        }
        for (var i: i32 = 0; i<3; i++) {
            var x: f32 = 1.941*(f32(i)-1.0);
            best = hallBox(best,o-vec3f(x,7.674,1.931),d,inv,vec3f(0.043,0.619,0.051),2.0);
        }
        if (seed>0.48 || door) {
            best = hallBox(best,o-vec3f(1.941,8.397,1.931),d,inv,vec3f(0.097,0.129,0.097),7.0);
            best = hallBox(best,o-vec3f(1.941,8.551,1.931),d,inv,vec3f(0.143,0.041,0.141),2.0);
        }
    }
    if (rangeY.y>8.913) {
        var pane: vec3f = o-vec3f(0.0,11.029,0.0);
        best = hallBox(best,pane-vec3f(0.0,0.0,0.041),d,inv,vec3f(1.873,1.693,0.061),4.0);
        for (var i: i32 = 0; i<3; i++) {
            var level: f32 = (f32(i)-1.0)*1.693;
            best = hallBox(best,pane-vec3f(0.0,level,0.241),d,inv,vec3f(2.107,0.091,0.253),2.0);
        }
        for (var i: i32 = 0; i<5; i++) {
            var stud: f32 = (f32(i)-2.0)*0.937;
            best = hallBox(best,pane-vec3f(stud,0.0,0.199),d,inv,vec3f(0.063,1.73,0.207),2.0);
        }
        best = hallBox(best,o-vec3f(0.0,13.741,0.579),d,inv,vec3f(halfBay,0.217,0.597),2.0);
        for (var i: i32 = 0; i<2; i++) {
            var s: f32 = f32(i)*2.0-1.0;
            var strut: vec3f = o-vec3f(1.311*s,12.65,0.933);
            best = hallBrace(best,strut,d,vec3f(1.357,0.119,0.171),vec2f(0.70710678,-0.70710678*s),3.0);
        }
    }
    return best;
}

fn hallSurface(p: vec3f, ray: vec3f, part: HallPart, q: vec3f, n: vec3f, seed: f32, door: bool) -> vec3f {
    var uv: vec2f = q.xy;
    if (abs(part.n.x)>0.71) { uv = q.zy; }
    if (abs(part.n.y)>0.71) { uv = q.xz; }
    var scale: vec4f = ironAt(uv*1.143+vec2f(seed,3.17*seed));
    var grit: vec4f = ironAt(uv*3.119);
    var kind: f32 = part.kind;
    var t: f32 = turnTime();
    var pulse: f32 = 0.931+0.071*sin(11.0*t+seed*17.0)+0.031*sin(7.0*t+2.1*q.x);
    var pixel: f32 = part.t*rigFov()/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.191));
    var detail: f32 = 1.0-smoothstep(0.031,0.199,pixel);
    if (kind==5.0) {
        var fire: vec2f = q.xy-vec2f(0.0,2.817);
        if (door) { fire.y -= 0.29; }
        var flow: vec4f = ironAt(vec2f(0.871*fire.x+seed,0.713*fire.y-9.0*fract(uniforms.time)));
        var burn: f32 = 0.47+0.53*flow.x+0.31*flow.z+0.217*scale.w;
        var breeze: f32 = sin(3.1*fire.x+2.0*t+1.19*fire.y);
        var hot: f32 = sat(burn-0.37-0.271*fire.y+0.187*breeze-0.143*sq(fire.x));
        if (door) {
            var ring: f32 = length(fire);
            hot = sat(hot*0.59+0.491*bell((ring-1.191)*4.971)+0.071*breeze);
        }
        var coal: f32 = sq(grit.y)*smoothstep(0.411,0.931,scale.x+flow.w);
        return melt(hot)*(0.101+0.71*sq(hot)+0.31*coal)*pulse;
    }
    if (kind==4.0) {
        var unit: vec2f = vec2f(q.x/0.937,(q.y-11.029)/0.8465);
        var pane: f32 = hashCell(vec2i(floor(unit)+vec2f(17.0,37.0+floor(87.0*seed))));
        var bar: f32 = abs(fract(unit.y)-0.5);
        var seam: f32 = 1.0-detail*smoothstep(0.439,0.493,bar)*0.83;
        var streak: f32 = ironAt(uv*vec2f(3.31,0.317)).x;
        var glass: vec3f = mix(vec3f(0.039,0.059,0.093),vec3f(0.47,0.59,0.71),sq(pane));
        if (seed>0.61) { glass = vec3f(0.279,0.119,0.043)*(0.69+pane); }
        return glass*seam*(0.31+0.73*sq(streak)+0.31*scale.z)+vec3f(0.031,0.017,0.009)*grit.x;
    }
    if (kind==7.0) {
        return vec3f(7.71,2.619,0.419)*pulse*(0.49+0.79*scale.x);
    }

    var portal: vec3f = vec3f(0.0,2.631,0.047)-q;
    var opening: f32 = 1.0;
    if (!door && seed<0.39) { opening = 0.271; portal.y -= 1.07; }
    var distance2: f32 = dot(portal,portal);
    var spread: f32 = pulse*opening/(0.631+0.133*distance2);
    var wash: f32 = sat(0.39+dot(part.n,portal)*inverseSqrt(0.001+distance2));
    var pool: f32 = bell(0.111*(p.z-14.31))*bell(0.231*(q.y-3.71));
    if (kind==1.0) {
        var cell: vec2f = q.xy*vec2f(1.731,3.79);
        cell.x += 0.5*floor(cell.y);
        var seedBrick: f32 = hashCell(vec2i(floor(cell)+vec2f(19.0,97.0)));
        var joint: vec2f = abs(fract(cell)-vec2f(0.5));
        var grout: f32 = smoothstep(0.391,0.501,max(joint.x,joint.y)+0.071*(grit.y-0.5));
        var clay: vec3f = mix(vec3f(0.041,0.027,0.023),vec3f(0.177,0.061,0.029),seedBrick);
        var soot: vec3f = mix(clay,vec3f(0.027,0.029,0.031),smoothstep(0.37,0.83,scale.x));
        soot *= (0.51+0.73*grit.y)*(1.0-0.81*grout);
        var light: f32 = (0.33+0.77*scale.y)*(0.53+0.471*grit.z);
        var age: f32 = smoothstep(0.0,0.931,q.y)*(1.0-0.69*smoothstep(12.61,14.71,q.y));
        return soot*(vec3f(0.61,0.719,0.791)+vec3f(1.31,0.611,0.29)*(pool+spread))*light*age;
    }

    var daylight: f32 = transmission(p)*smoothstep(2.13,11.7,p.y);
    var c: vec3f = foundry(p,ray,n,uv,0.913,daylight);
    var rim: f32 = 1.0-smoothstep(0.003,0.031+0.019*pixel,part.edge);
    var plates: vec2f = abs(fract(uv*vec2f(0.917,0.733))-vec2f(0.5));
    var seam: f32 = smoothstep(0.479,0.497,max(plates.x,plates.y));
    var pin: f32 = bell((length(plates-vec2f(0.421))-0.031)*73.0);
    var lining: f32 = 0.47*rim+0.29*pin*detail;
    if (kind==6.0) {
        var slat: f32 = fract(q.y*5.7);
        c *= 0.571+0.891*slat;
        lining += 0.071*bell(19.0*(slat-0.93));
    }
    if (kind==8.0 && part.n.z>0.73) {
        var radial: vec2f = q.xy-vec2f(0.0,3.107);
        var r: f32 = length(radial);
        var a: vec2f = radial/max(r,0.00001);
        // Double-angle steps place rivets on the flange without an azimuth seam.
        for (var i: i32 = 0; i<4; i++) { a = vec2f(a.x*a.x-a.y*a.y,2.0*a.x*a.y); }
        var studs: f32 = bell(13.0*(r-1.987))*bell(1.71*(a.x-1.0));
        lining += 0.311*studs+0.077*bell(47.0*(r-1.817));
    }
    if (kind==3.0 || kind==10.0) {
        c *= vec3f(1.39,0.89,0.63);
        var highlight: f32 = sat(0.37+0.63*dot(part.n,normalize(vec3f(0.0,0.913,0.31))));
        c += vec3f(0.21,0.091,0.041)*sq(highlight)*scale.x;
        lining += 0.037;
    }
    c *= 1.0-0.47*seam*detail;
    c += vec3f(0.41,0.311,0.219)*lining*(0.311+0.937*scale.z);
    var reflected: vec3f = reflect(ray,n);
    var stripe: f32 = bell(5.7*reflected.y+0.31);
    var sparks: f32 = smoothstep(0.531,0.891,0.971*scale.y+0.371*grit.z);
    var warm: vec3f = vec3f(1.0,0.237,0.031);
    c += warm*spread*(0.069+0.31*wash+0.21*stripe)*(0.23+0.911*sq(grit.x)+0.33*sparks);
    c += warm*pool*(0.119+0.271*sparks)*sq(scale.x);
    return c;
}

fn hall(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    if (!rigChanged()) { return prior; }
    var best: HallPart = HallPart(vec3f(0.0),prior.w,0.0,0.0);
    var q: vec3f = vec3f(0.0);
    var n: vec3f = vec3f(0.0);
    var choice: f32 = 0.0;
    var hatch: bool = false;

    // From the clear floor a ray approaches one side and one end wall.
    for (var bank: i32 = 0; bank<2; bank++) {
        var side: f32 = sideOf(ray.x);
        var o: vec3f = vec3f(eye.z-9.0,eye.y,12.0-eye.x*side);
        var d: vec3f = vec3f(ray.z,ray.y,-abs(ray.x));
        var extent: f32 = 25.0;
        var pitch: f32 = 5.0;
        if (bank==1) {
            side = sideOf(ray.z);
            o = vec3f(eye.x,eye.y,25.0-(eye.z-9.0)*side);
            d = vec3f(ray.x,ray.y,-abs(ray.z));
            extent = 12.0;
            pitch = 4.8;
        }
        if (d.z > -0.000001) { continue; }
        var inv: vec3f = inverseRay(d);
        var front: f32 = max(0.0,(2.143-o.z)*inv.z);
        var back: f32 = -o.z*inv.z;
        if (front>=best.t || back<=0.0) { continue; }
        var before: f32 = best.t;
        var atWall: vec2f = o.xy+back*d.xy;
        if (back<best.t && abs(atWall.x)<=extent && atWall.y>=0.0 && atWall.y<=14.8) {
            best = HallPart(vec3f(0.0,0.0,1.0),back,1.0,0.0);
        }

        var boundsY: vec2f = (vec2f(0.0,14.8)-vec2f(o.y))*inv.y;
        var entry: f32 = max(front,min(boundsY.x,boundsY.y));
        var exitT: f32 = min(min(back,best.t),max(boundsY.x,boundsY.y));
        var first: f32 = o.x+d.x*entry;
        var last: f32 = o.x+d.x*exitT;
        var low: i32 = i32(clamp(floor((min(first,last)+extent)/pitch),0.0,9.0));
        var high: i32 = i32(clamp(floor((max(first,last)+extent)/pitch),0.0,9.0));
        if (bank==1) { high = min(high,4); }
        for (var i: i32 = low; i<=high; i++) {
            var center: f32 = (f32(i)+0.5)*pitch-extent;
            var local: vec3f = o-vec3f(center,0.0,0.0);
            var ends: vec2f = (vec2f(-0.5,0.5)*pitch-vec2f(local.x))*inv.x;
            var a: f32 = max(entry,min(ends.x,ends.y));
            var b: f32 = min(min(exitT,best.t),max(ends.x,ends.y));
            if (a>=b) { continue; }
            var y0: f32 = o.y+a*d.y;
            var y1: f32 = o.y+b*d.y;
            var heights: vec2f = vec2f(min(y0,y1),max(y0,y1));
            var seed: f32 = hashCell(vec2i(vec2f(11.0+f32(i),179.0+side+11.0*f32(bank))));
            var door: bool = bank==1 && i==2 && side<0.0;
            var bay: HallPart = hallBay(best,local,d,inv,0.5*pitch,heights,seed,door);
            if (bay.t<best.t) {
                best = bay;
                choice = seed;
                hatch = door;
                q = local+d*bay.t;
            }
        }
        if (best.t<before) {
            if (best.kind==1.0) {
                var center: f32 = (floor((atWall.x+extent)/pitch)+0.5)*pitch-extent;
                q = vec3f(atWall.x-center,atWall.y,0.0);
                choice = 0.53;
                hatch = false;
            }
            n = vec3f(-side*best.n.z,best.n.y,best.n.x);
            if (bank==1) { n = vec3f(best.n.xy,-side*best.n.z); }
        }
    }
    if (best.t>=prior.w) { return prior; }
    var color: vec3f = hallSurface(eye+ray*best.t,ray,best,q,n,choice,hatch);
    return vec4f(color,best.t);
}

// The return aisle passes the annealing presses and open casting pots.
// Store the distance, surface family, radius and height relative to the cap.
fn pressHit(prior: vec4f, o: vec3f, d: vec3f, radius: f32, inner: f32, center: f32, h: f32, kind: f32) -> vec4f {
    var local: vec3f = o-vec3f(0.0,center,0.0);
    var depth: f32 = sleeve(local,d,radius,inner,h);
    if (depth>=prior.x) { return prior; }
    var p: vec3f = local+d*depth;
    var signY: f32 = 0.0;
    if (abs(abs(p.y)-h)<0.00017) { signY = sideOf(p.y); }
    var face: f32 = radius;
    if (inner>0.0 && length(p.xz)<0.5*(radius+inner)) { face = -inner; }
    return vec4f(depth,kind,face,signY);
}

fn pouringPress(eye: vec3f, ray: vec3f, prior: vec4f, side: f32, station: f32) -> vec4f {
    var lane: f32 = 3.7*side;
    var z: f32 = -5.5-6.0*station;
    var t: f32 = turnTime();
    var pulse: f32 = 0.5+0.5*cos(2.0*t+1.571*station+1.213*side);
    var reach: f32 = 2.13+0.71*station+0.41*side;
    var axis: vec3f = vec3f(lane,0.0,z);
    var o: vec3f = eye-axis;
    if (o.z*ray.z>=0.0 && abs(o.z)>1.47) { return prior; }
    var inv: vec3f = inverseRay(ray);
    var q: vec3f = (vec3f(1.37*side,7.17,0.0)-o)*inv;
    var size: vec3f = vec3f(2.69,7.19,1.47)*abs(inv);
    var lo: vec3f = q-size;
    var hi: vec3f = q+size;
    if (max(lo.x,max(lo.y,lo.z))>min(prior.w,min(hi.x,min(hi.y,hi.z)))) { return prior; }
    var hit: vec4f = vec4f(prior.w,0.0,0.0,0.0);
    hit = pressHit(hit,o,ray,1.197,0.0,0.203,0.203,1.0);
    hit = pressHit(hit,o,ray,0.927,0.768,0.793,0.401,2.0);
    hit = pressHit(hit,o,ray,0.999,0.756,1.153,0.068,1.0);
    hit = pressHit(hit,o,ray,0.773,0.0,1.049,0.06,3.0);
    var nozzle: f32 = reach+1.45+0.57*pulse;
    // Conserve flux as gravity accelerates the falling strand of metal.
    var wave: f32 = 0.089+0.029*pulse;
    var across: f32 = dot(ray.xz,ray.xz);
    var nearD: f32 = clamp(-dot(o.xz,ray.xz)/max(0.000001,across),0.0,prior.w);
    var fall: f32 = max(0.0,nozzle-o.y-ray.y*nearD);
    var transit: f32 = sqrt(1.0+4.9*fall)-1.0;
    var phase: f32 = 5.0*t-8.1*transit+station+side;
    var radius: f32 = wave*(1.0+0.119*sin(phase))/sqrt(1.0+transit);
    var stream: vec3f = o+vec3f(sin(phase),0.0,cos(phase))*min(0.017,0.011*fall);
    hit = pressHit(hit,stream,ray,radius,0.0,(nozzle+1.081)*0.5,(nozzle-1.081)*0.5,4.0);
    hit = pressHit(hit,o,ray,0.223,0.0,nozzle+0.227,0.231,2.0);
    hit = pressHit(hit,o,ray,0.41,0.0,nozzle+0.501,0.091,1.0);
    hit = pressHit(hit,o,ray,0.759,0.0,nozzle+1.217,0.631,2.0);
    hit = pressHit(hit,o,ray,0.833,0.0,nozzle+1.691,0.131,1.0);
    hit = pressHit(hit,o,ray,0.463,0.0,nozzle+2.197,0.411,5.0);
    hit = pressHit(hit,o,ray,0.219,0.0,nozzle+5.197,2.74,1.0);
    hit = pressHit(hit,o,ray,0.641,0.0,12.07,2.717,2.0);
    hit = pressHit(hit,o,ray,0.733,0.0,9.36,0.147,1.0);
    var piston: vec3f = o-vec3f(2.23*side,0.0,0.0);
    var back: vec4f = pressHit(hit,piston,ray,1.301,0.0,3.031,3.031,2.0);
    back = pressHit(back,piston,ray,1.433,0.0,0.17,0.17,1.0);
    back = pressHit(back,piston,ray,1.361,0.0,2.13,0.113,1.0);
    back = pressHit(back,piston,ray,1.381,0.0,5.85,0.19,1.0);
    back = pressHit(back,piston,ray,1.19,0.0,6.31,0.279,5.0);
    back = pressHit(back,piston,ray,0.61,0.0,10.61,4.16,1.0);
    var p: vec3f = o+ray*hit.x;
    if (back.x<hit.x) {
        hit = back;
        p = piston+ray*hit.x;
    }
    if (hit.x>=prior.w) { return prior; }
    if (hit.y==4.0) { p = stream+ray*hit.x; }
    var n: vec3f = vec3f(0.0,hit.w,0.0);
    if (hit.w==0.0) { n = normalize(vec3f(p.x,0.0,p.z))*sideOf(hit.z); }
    var angle: f32 = atan2(p.z,sideOf(p.x)*max(0.000001,abs(p.x)));
    var st: vec2f = vec2f(abs(hit.z)*angle,p.y);
    if (hit.w!=0.0) { st = p.xz; }
    var flakes: vec4f = ironAt(st*2.251+vec2f(1.51*side,station*1.137));
    var color: vec3f = foundry(eye+ray*hit.x,ray,n,st,0.791,0.681);
    var rim: f32 = sq(sat(1.0+dot(ray,n)));
    var rings: f32 = smoothstep(0.79,0.931,cos(p.y*26.71));
    var grooves: f32 = smoothstep(0.817,0.96,cos(31.0*angle));
    var jet: vec3f = axis+vec3f(0.0,clamp(p.y,1.09,nozzle),0.0)-eye-ray*hit.x;
    var warmth: f32 = (0.391+0.719*pulse)*sat(0.31+dot(normalize(jet),n))/(0.71+dot(jet,jet));
    var skin: f32 = smoothstep(0.231,0.741,flakes.x+0.31*flakes.w);
    color += vec3f(1.531,0.39,0.03)*warmth*(0.29+flakes.y+0.611*rim);
    if (hit.y==2.0) {
        var studs: f32 = smoothstep(0.811,0.971,cos(17.0*angle))*rings;
        color *= 0.37+0.71*skin+0.11*grooves;
        color += vec3f(0.13,0.169,0.23)*studs*(0.71+0.31*rim);
        color += vec3f(0.47,0.093,0.011)*grooves*(0.191+skin)*sq(sat(n.y+0.53));
    }
    if (hit.y==3.0) {
        var flow: f32 = sin(5.0*t-length(p.xz)*27.1+2.711*flakes.y);
        color = melt(sat(0.71+0.11*flow-0.33*skin+0.211*pulse));
    }
    if (hit.y==4.0) {
        var streak: vec4f = ironAt(vec2f(0.27*angle,1.91*p.y+fract(uniforms.time)*9.0));
        var heat: f32 = sat(0.29+0.337*streak.x+0.149*streak.z-0.331*rim+0.079*cos(phase));
        color = melt(heat)*(0.379+0.319*streak.y+0.47*heat);
    }
    if (hit.y==5.0) {
        color += vec3f(1.77,0.211,0.027)*(0.41+flakes.z)*(1.0-rings)*smoothstep(-0.6,0.7,cos(23.0*angle-2.0*t));
    }
    if (hit.y==1.0) { color += vec3f(0.133,0.149,0.163)*(0.23+skin)*rim; }
    return vec4f(color,hit.x);
}

fn pressLine(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    if (!rigChanged() || (ray.z>=0.0 && eye.z> -3.9)) { return prior; }
    var hit: vec4f = prior;
    for (var i: i32 = 0; i<2; i++) {
        var side: f32 = 1.0;
        if (ray.x<0.0) { side = -1.0; }
        hit = pouringPress(eye,ray,hit,side,f32(i));
    }
    return hit;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = turnTime();
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var tile: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.000001,abs(ray.z))));
    var hit: vec3f = trace(eye,ray,mix(37.0,61.0,hallVisibility(eye)),tile,0);
    hit = machine(eye,ray,hit);
    if (ray.y< -0.001) {
        var d: f32 = -eye.y/ray.y;
        if (d>0.0 && d<hit.x) { hit = vec3f(d,1126.0,0.0); }
    }
    var p: vec3f = eye+ray*hit.x;
    var vis: f32 = transmission(p);
    var c: vec3f = vec3f(0.0);
    if (hit.y<0.0) {
        c = horizon(eye,ray,t);
    } else if (hit.y<1120.0) {
        c = steelwork(p,ray,hit,t,vis);
    } else if (hit.y<1123.0) {
        c = moltenRing(p,ray,hit.y-1120.0,vis);
    } else {
        c = bath(p,ray,i32(hit.y),t,vis);
        if (hit.y==1126.0) { c = castingFloor(p,ray,c); }
    }
    var view: f32 = hallVisibility(eye);
    var scene: vec4f = vec4f(c,hit.x);
    if (view>0.0) {
        scene = hall(eye,ray,scene);
        scene = upperVault(eye,ray,scene);
        scene = pressLine(eye,ray,scene);
        scene = mix(vec4f(c,hit.x),scene,view);
    }
    return vec4f(pours(eye,ray,scene.rgb,scene.w,t),scene.w);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
