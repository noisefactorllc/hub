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
    breath: f32,
    curl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landSampler: sampler;
@group(0) @binding(5) var landTex: texture_2d<f32>;
@group(0) @binding(6) var strataSampler: sampler;
@group(0) @binding(7) var strataTex: texture_2d<f32>;
@group(0) @binding(8) var bankTex: texture_2d<f32>;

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

fn spine(z: f32) -> f32 {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
fn scaleAt(z: f32) -> f32 {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
fn crest(z: f32) -> f32 {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}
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

fn authoredEye() -> vec3f {
    return vec3f(spine(6.3*uniforms.approach-0.27)+0.113+0.591*(uniforms.travel-0.5),1.419+0.699*uniforms.altitude+crest(6.3*uniforms.approach-0.27),6.3*uniforms.approach-0.27);
}

fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var pos: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the eye clear of the raised joints when flying low along the
    // path. Outside the spine the camera can descend into the cloud deck.
    var s: f32 = scaleAt(pos.z);
    var height: f32 = crest(pos.z);
    var track: f32 = 1.0-smoothstep(1.61,2.76,abs(pos.x-spine(pos.z))/s);
    track *= smoothstep(-8.1,-6.7,pos.z)*(1.0-smoothstep(23.81,25.2,pos.z));
    var clearance: f32 = max(0.0,height+1.03*s-pos.y);
    pos.y += track*clearance*clearance/(0.36*s+clearance);
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.013*cos(phase));
    var yz: vec2f = turn(vec2f(film.y,0.749),0.211+0.021*sin(phase));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(0.029*cos(0.417*(6.3*uniforms.approach+2.47))+0.417));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


// Follow the connected shell outwards. A shared joint or a crossing rib
// can cover the exit of the current sweep, including its signed end cap.
fn shellExit(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var hit: vec3f = vec3f(0.0,-1.0,-1.0);
    for (var passIndex: i32 = 0; passIndex < 28; passIndex++) {
        var prior: f32 = hit.x;
        var probe: vec3f = eye+prior*ray;
        for (var g: i32 = 0; g < 28; g++) {
            var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
            var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
            if (any(probe<lo.xyz) || any(probe>hi.xyz)) { continue; }
            for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
                var a: vec4f = textureLoad(poseTex,vec2i(0,i),0);
                var b: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var basis: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var len: f32 = abs(basis.w);
                var k: f32 = (a.w-b.w)/len;
                var ortho: f32 = 1.0-k*k;
                var o: vec3f = probe-a.xyz;
                var axial: f32 = dot(o,basis.xyz);
                var f: f32 = clamp((axial-k*a.w)/ortho,0.0,len);
                var radial: vec3f = o-f*basis.xyz;
                if (dot(radial,radial)>sq(a.w-k*f+0.000002)) { continue; }
                var proj: f32 = dot(ray,basis.xyz);
                var rel: f32 = dot(o,ray);
                var rem: f32 = dot(o,o);
                var qa: f32 = ortho-proj*proj;
                var qb: f32 = ortho*rel+proj*(k*a.w-axial);
                var qc: f32 = ortho*rem-axial*axial+2.0*k*a.w*axial-a.w*a.w;
                var disc: f32 = qb*qb-qa*qc;
                var farT: f32 = 0.0;
                if (disc>0.0 && (qb>0.0 || qa>0.0)) {
                    var at: f32 = 0.0;
                    if (qb>0.0) { at = -qc/(qb+sqrt(disc)); }
                    else { at = (-qb+sqrt(disc))/qa; }
                    var h: f32 = axial+at*proj;
                    if (h>=k*a.w && h<=len+k*b.w) { farT = at; }
                }
                var r: f32 = rel*rel-rem+a.w*a.w;
                if (r>0.0) { farT = max(farT,-rel+sqrt(r)); }
                var tail: vec3f = probe-b.xyz;
                var u: f32 = dot(tail,ray);
                var v: f32 = u*u-dot(tail,tail)+b.w*b.w;
                if (v>0.0) { farT = max(farT,-u+sqrt(v)); }
                if (prior+farT>hit.x) { hit = vec3f(prior+farT,f32(i),-1.0); }
            }
        }
        if (hit.x>=limit) { return vec3f(limit,-1.0,0.0); }
        if (hit.x<=prior+0.000002) { break; }
    }
    if (hit.y<0.0) { return vec3f(limit,-1.0,0.0); }
    return hit;
}
fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(1e-8));
    // Move the origin to each cluster's entry plane to keep the small
    // tip radii significant in the quadratic discriminants.
    var change: f32 = length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0))+abs(rigFov()-1.0);
    change += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var recenter: f32 = smoothstep(0.0,0.031,change);
    for (var g: i32 = 0; g < 28; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        var advance: f32 = start*max(recenter,smoothstep(6.0,9.0,start));
        var localEye: vec3f = eye+ray*advance;
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {

            // A swept sphere with linearly changing radius. Intersect the
            // tangent cone between its end caps and both spherical joints.
            var startP: vec4f = textureLoad(poseTex,vec2i(0,i),0);
            var endP: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var basis: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var o: vec3f = localEye-startP.xyz;
            var len: f32 = abs(basis.w);
            var k: f32 = (startP.w-endP.w)/len;
            var axial: f32 = dot(o,basis.xyz);
            var proj: f32 = dot(ray,basis.xyz);
            var rel: f32 = dot(o,ray);
            var rem: f32 = dot(o,o);
            var ortho: f32 = 1.0-k*k;
            if (start==0.0) {
                var f: f32 = clamp((axial-k*startP.w)/ortho,0.0,len);
                var radial: vec3f = o-f*basis.xyz;
                if (dot(radial,radial)<sq(startP.w-k*f)) {
                    return shellExit(eye,ray,limit);
                }
            }
            var a: f32 = ortho-proj*proj;
            var b: f32 = ortho*rel+proj*(k*startP.w-axial);
            var c: f32 = ortho*rem-axial*axial+2.0*k*startP.w*axial-startP.w*startP.w;
            var disc: f32 = b*b-a*c;
            if (disc>0.0 && (abs(a)>0.0000001 || b<0.0)) {
                var at: f32 = 0.0;
                if (abs(a)<0.00001 && b<0.0) { at = c/(-b+sqrt(disc)); }
                else { at = (-b-sqrt(disc))/a; }
                var h: f32 = axial+at*proj;
                at += advance;
                if (h>=k*startP.w && h<=len+k*endP.w && at>0.0 && at<best.x) {
                    best = vec3f(at,f32(i),sqrt(disc));
                }
            }
            var r: f32 = rel*rel-rem+startP.w*startP.w;
            if (r>0.0) {
                var t: f32 = advance+(-rel-sqrt(r));
                if (t>0.0 && t<best.x) { best = vec3f(t,f32(i),sqrt(r)); }
            }
            // Assign shared joints to the next segment's initial sphere.
            // Preserve an enlarged cap when the taper had to be limited.
            var tail: vec3f = localEye-endP.xyz;
            var u: f32 = dot(tail,ray);
            var v: f32 = u*u-dot(tail,tail)+endP.w*endP.w;
            if (v>0.0 && basis.w>0.0) {
                var t: f32 = advance+(-u-sqrt(v));
                if (t>0.0 && t<best.x) { best = vec3f(t,f32(i),sqrt(v)); }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(1.213,0.396,1.0)); }
fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.091+vec2f(457.5,170.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.139));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}


fn sampleSaddle(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(vec2f((p.x-spine(p.y))/0.014,p.y/0.027)+vec2f(159.5,64.5),vec2f(0.0),vec2f(318.999,1150.999));
    return textureSampleLevel(landTex,landSampler,(pixel+vec2f(0.5))/vec2f(320.0,1152.0),0.0).x;
}
fn floorAt(p: vec2f) -> f32 {
    var level: f32 = sampleSaddle(p);
    if (p.y< -0.7) {
        var z: f32 = -1.4-p.y;
        var folded: vec2f = vec2f(p.x-spine(p.y)+spine(z),z);
        var rear: f32 = sampleSaddle(folded)-crest(z)+crest(p.y);
        level = mix(level,rear,smoothstep(-0.7,0.19,z));
    }
    return level;
}

// Close the underside along the articulated spine. Each exposed
// vertebra narrows into its neighbour and carries a fluted keel.
fn baseField(p: vec3f) -> f32 {
    var z: f32 = p.z;
    var size: f32 = scaleAt(z);
    var x: f32 = abs(p.x-spine(z))/size;
    var fold: f32 = (z-2.51-0.107*sin((z-2.51)*1.138))/1.687;
    var plate: f32 = sq(1.0-abs(fract(fold+0.5)*2.0-1.0));
    var y: f32 = (p.y-crest(z))/size;
    var flute: f32 = 0.047*cos(13.0*x+3.11*z)+0.023*sin(21.71*z+5.1*x);
    var belly: f32 = 1.19-0.191*x*x+0.17*plate+flute;
    var root: f32 = 1.41+0.38*plate+0.083*cos(4.17*z)+0.31*y;
    var bound: f32 = max(-y-belly,x-root+1.87*(1.0-smoothstep(-4.41,-2.41,z)));
    return max(bound*size,max(z-24.38,-4.35-z));
}

fn ridgeField(p: vec3f) -> f32 {
    var gap: f32 = p.y-floorAt(p.xz);
    var lower: f32 = baseField(p);
    var r: f32 = max(0.0,0.081-abs(gap-lower));
    return max(gap,lower)+r*r/0.324;
}

fn ledgeTrace(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var first: f32 = 0.021;
    var last: f32 = min(limit,35.0);
    // Bound the sloping saddle before sampling its texture. Enter from
    // the far end as well as from the original forward direction.
    if (abs(ray.z)>0.00001) {
        var a: f32 = (-4.36-eye.z)/ray.z;
        var b: f32 = (24.39-eye.z)/ray.z;
        first = max(first,min(a,b));
        last = min(last,max(a,b));
    }
    if (abs(ray.y)>0.00001) {
        var a: f32 = (-2.82-eye.y)/ray.y;
        var b: f32 = (3.17-eye.y)/ray.y;
        first = max(first,min(a,b));
        last = min(last,max(a,b));
    }
    var d: f32 = first;
    var prev: f32 = d;
    for (var i: i32 = 0; i<87; i++) {
        if (d>last) { break; }
        var p: vec3f = eye+ray*d;
        var scale: f32 = scaleAt(p.z);
        var gap: f32 = abs(p.x-spine(p.z))-2.23*scale;
        if (gap>0.081) {
            prev = d;
            var slope: f32 = 0.36+1.38*smoothstep(7.1,11.0,p.z);
            d += gap/(0.001+abs(ray.x)+slope*abs(ray.z));
            continue;
        }
        var field: f32 = ridgeField(p);
        if (field<0.0) {
            for (var j: i32 = 0; j<9; j++) {
                var mid: f32 = 0.5*(prev+d);
                if (ridgeField(eye+mid*ray)>0.0) { prev = mid; } else { d = mid; }
            }
            return d;
        }
        prev = d;
        var bound: f32 = max(0.0,p.y-crest(p.z)-0.52*scale);
        d += max(0.005+0.0013*d,max(0.56*bound,min(0.51,field*0.31)));
    }
    return 180.0;
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (ray.y>0.163) { return 180.0; }
    var d: f32 = 0.35;
    var last: f32 = 0.0;
    for (var k: i32 = 0; k < 66; k++) {
        d = min(d,min(38.0,limit));
        var p: vec3f = eye+ray*d;
        if (p.z>28.0) { break; }
        var separation: f32 = abs(p.x-spine(p.z))-2.103;
        if (separation>0.5) {
            if (d>=limit || d>=38.0) { break; }
            last = d;
            d += separation/(abs(ray.x)+0.511*abs(ray.z)+0.001+1.291*smoothstep(6.0,13.0,p.z));
            continue;
        }
        var h: f32 = p.y-floorAt(p.xz);
        if (h < 0.0) {
            for (var i: i32 = 0; i < 7; i++) {
                var mid: f32 = (last+d)*0.5;
                var pos: vec3f = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= limit || d >= 38.0) { break; }
        last = d;
        d += max(0.013+d*0.009,min(0.52+d*0.037,h*0.39));
    }
    return 180.0;
}


fn mineral(p: vec2f) -> vec4f {
    var uv: vec2f = (abs(fract(p*0.5)*2.0-vec2f(1.0))*638.999+vec2f(0.5))/640.0;
    return textureSampleLevel(strataTex,strataSampler,uv,0.0);
}

fn cancellous(p: vec3f, rawN: vec3f, ray: vec3f, patchUV: vec2f, tangent: vec3f, weathering: f32, distance: f32, lit: f32) -> vec3f {
    var n: vec3f = rawN;
    var east: vec3f = normalize(tangent);
    var north: vec3f = cross(n,east);
    var stepUV: vec2f = vec2f(0.0029,0.0)*max(1.0,0.19*distance);
    var quality: f32 = 1.0-smoothstep(3.0,23.0,distance);
    var slope: vec2f = vec2f(dot(ray,east),dot(ray,north));
    var uv: vec2f = patchUV;
    // The compact crust gives way to a cellular core. Intersect the
    // visible wall before sampling its normal and aperture to the sky.
    var view: f32 = sat(-dot(ray,n));
    var delta: vec2f = slope*(0.049*quality/(0.47+0.53*view));
    var lumen: f32 = mineral(patchUV).z*weathering;
    var recess: f32 = 0.0;
    if (lumen>0.017 && quality>0.03) {
        var prev: f32 = lumen;
        for (var j: i32 = 1; j<=9; j++) {
            var level: f32 = f32(j)*0.111111111;
            var gap: f32 = mineral(patchUV+delta*level).z*weathering-level;
            if (gap<0.0) {
                recess = level-0.111111111*(-gap)/max(0.0001,prev-gap);
                break;
            }
            prev = gap;
            recess = level;
        }
        uv = patchUV+delta*recess;
    }
    var base: vec4f = mineral(uv);
    var micro: vec4f = mineral(uv*4.0);
    var fibers: vec4f = mineral(uv*vec2f(3.0,0.331));
    var density: f32 = sat(weathering*(0.57+base.x));
    var coarse: f32 = base.y+(0.371-0.86*density)*base.z;
    var du: vec4f = mineral(uv+stepUV);
    var dv: vec4f = mineral(uv+stepUV.yx);
    var ex: f32 = du.y+(0.371-0.86*density)*du.z-coarse;
    var ey: f32 = dv.y+(0.371-0.86*density)*dv.z-coarse;
    var fissure: f32 = smoothstep(0.62,0.81,micro.z+0.23*base.z);
    var knot: f32 = smoothstep(0.39,0.81,fibers.x+base.y*0.31);
    var rough: f32 = sat(0.19+0.273*base.x+0.173*micro.a+0.213*weathering+0.19*recess);
    n = normalize(n-(east*ex+north*ey)*(0.471+1.61*quality)+north*(micro.w-0.5)*0.173*quality+east*(fibers.y-0.449)*0.351*quality);
    var wear: f32 = sat(0.013+0.873*base.x+0.34*micro.y+0.32*knot);
    var ivory: vec3f = mix(vec3f(0.246,0.19,0.151),vec3f(0.957,0.897,0.803),wear);
    var ambient: f32 = sat(0.517+0.431*n.y);
    var direct: f32 = sat(dot(n,sun()))*lit;
    var rim: f32 = pow(sat(1.0-dot(n,-ray)),4.0);
    var occl: f32 = 1.0-sat(0.543*recess+0.351*lumen+0.193*fissure*density*quality);
    var lateralSun: vec2f = vec2f(dot(east,sun()),dot(north,sun()));
    var roof: f32 = mineral(uv+lateralSun*0.017).z*weathering;
    var recessShadow: f32 = smoothstep(0.031,0.471,recess-roof);
    direct *= 1.0-0.93*recessShadow;
    var up: f32 = sat(0.311-0.547*n.y);
    var diffuse: vec3f = vec3f(0.447,0.451,0.486)*(0.219+1.087*ambient);
    diffuse += vec3f(0.899,0.471,0.203)*up*(0.721+0.417*uniforms.veil)*sat(1.0-0.37*recess);
    diffuse += vec3f(4.59,3.17,1.91)*direct;
    // Mineral gloss follows the individual lamellae. Broad porous patches
    // scatter their glint across a wider angle than polished ivory.
    var alpha: f32 = max(0.084,rough*rough);
    var hv: vec3f = sun()-ray;
    var halfDir: vec3f = hv*inverseSqrt(max(0.0001,dot(hv,hv)));
    var nv: f32 = max(0.021,dot(n,-ray));
    var nl: f32 = sat(dot(n,sun()));
    var nh: f32 = sat(dot(n,halfDir));
    var vm: f32 = nv*sqrt(sq(nl)*(1.0-sq(alpha))+sq(alpha));
    var lm: f32 = nl*sqrt(sq(nv)*(1.0-sq(alpha))+sq(alpha));
    var d: f32 = sq(alpha)/max(0.00001,3.14159265*sq(1.0+sq(nh)*(sq(alpha)-1.0)));
    var fresnel: f32 = 0.038+0.962*pow(1.0-sat(dot(sun(),halfDir)),5.0);
    var glaze: f32 = nl*d*0.5*fresnel/max(0.005,vm+lm);
    var backlit: vec3f = vec3f(1.0,0.673,0.418)*(0.613*rim*(0.19+0.81*lit)+3.31*glaze*lit);
    var contact: f32 = mix(0.867,1.0,smoothstep(0.07,1.11,p.y-crest(p.z)));
    var poreTint: vec3f = mix(vec3f(1.0),vec3f(1.29,0.839,0.533),sat(1.1*recess));
    return (poreTint*ivory*diffuse*mix(0.793,1.253,micro.w)+backlit)*(0.227+0.773*occl)*contact;
}

// On a narrow tip even a small angle error travels across a pore.
// Reduce to the nearest octant before mapping the angle onto the enamel.
fn enamelAngle(axis: vec2f) -> f32 {
    var q: vec2f = abs(axis);
    var x: f32 = min(q.x,q.y)/max(0.0000001,max(q.x,q.y));
    var a: f32 = 0.0;
    if (x>0.41421356) {
        a = 0.785398163;
        x = (x-1.0)/(x+1.0);
    }
    var r: f32 = x*x;
    var terms: f32 = 0.076923077-r*0.066666667;
    terms = 0.090909091-r*terms;
    terms = 0.111111111-r*terms;
    terms = 0.142857143-r*terms;
    terms = 0.2-r*terms;
    terms = 0.333333333-r*terms;
    a += x*(1.0-r*terms);
    if (q.y>q.x) { a = 1.570796327-a; }
    if (axis.x<0.0) { a = 3.141592654-a; }
    if (axis.y<0.0) { a = -a; }
    return a;
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, lit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var a: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var basis: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var key: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var k: f32 = key.x;
    var f: f32 = clamp((dot(p-a.xyz,basis.xyz)-k*a.w)/(1.0-k*k),0.0,abs(basis.w));
    var n: vec3f = normalize(p-a.xyz-f*basis.xyz);
    // Wrap once over the transported radial frame. Arc length fixes
    // the position along the bone as its joints articulate.
    var lateral: vec3f = cross(vec3f(0.0,0.0,1.0),basis.xyz);
    if (dot(lateral,lateral)<0.00000001) { lateral = vec3f(1.0,0.0,0.0); }
    lateral = normalize(lateral);
    var field: vec3f = cross(basis.xyz,lateral);
    var circle: vec2f = vec2f(-dot(n,field),dot(n,lateral));
    if (dot(circle,circle)<0.00000001) { circle = vec2f(1.0,0.0); }
    var phi: f32 = enamelAngle(circle+vec2f(0.00001,0.0))*0.3183098862;
    var s: f32 = key.z+f+dot(n,basis.xyz)*0.219;
    var uv: vec2f = vec2f(phi+0.21*key.y,s*0.769+key.y*3.611);
    uv += vec2f(0.047,-0.037)*mineral(uv).x;
    var tangent: vec3f = cross(basis.xyz,n)+0.00001*lateral;
    if (dot(tangent,tangent)<0.00000001) { tangent = lateral; }
    var damage: f32 = 0.063+0.811*(1.0-smoothstep(0.0,2.491,s));
    damage += 0.191*smoothstep(0.53,0.78,mineral(uv).x);
    if (key.w>0.5) {
        damage = 0.197+0.311*key.y;
        uv = vec2f(p.z+0.319*p.y,p.x+0.547*p.y)*0.491;
    }
    damage = min(1.0,damage);
    var foot: f32 = 0.717+0.283*smoothstep(-0.17,0.203,p.y-floorAt(p.xz+n.xz*0.13));
    if (hit.z<0.0) { n = -n; }
    return foot*cancellous(p,n,ray,uv,tangent,damage,hit.x,lit);
}

fn ground(p: vec3f, ray: vec3f, d: f32, lit: f32) -> vec3f {
    var e: vec2f = vec2f(0.021+min(0.073,d*0.0043),0.0);
    var n: vec3f = normalize(vec3f(floorAt(p.xz-e)-floorAt(p.xz+e),2.0*e.x,floorAt(p.xz-e.yx)-floorAt(p.xz+e.yx)));
    var center: f32 = (p.x-spine(p.z))/scaleAt(p.z);
    var drift: f32 = 0.079*sin(1.97*p.z)+0.129*(mineral(p.xz*0.267).x-0.47);
    var dirt: f32 = 1.0-smoothstep(0.389,1.011,abs(center+drift));
    // Local horizons also shade the recesses between transverse ridges.
    var horizon: f32 = 0.0;
    for (var j: i32 = 0; j<5; j++) {
        var stepSize: f32 = 0.048*pow(2.0,f32(j));
        var testP: vec3f = p+stepSize*sun();
        horizon = max(horizon,(floorAt(testP.xz)-testP.y-0.007)/stepSize);
    }
    var visible: f32 = 1.0-smoothstep(0.021,0.191,horizon);
    var q: vec2f = vec2f(p.x-0.29*spine(p.z),p.z+0.18*p.y);
    var bone: vec3f = cancellous(p,n,ray,q*0.79,vec3f(n.y,-n.x,0.0),0.029+0.271*(1.0-dirt),d,lit*visible);
    var pebbles: f32 = mineral(p.xz*0.941).y;
    var off: vec2f = vec2f(0.21,0.0);
    var bowl: f32 = floorAt(p.xz+off)+floorAt(p.xz-off)+floorAt(p.xz+off.yx)+floorAt(p.xz-off.yx)-4.0*p.y;
    var cavities: f32 = smoothstep(0.0,0.391,bowl);
    var gravel: vec4f = mineral(q*2.317);
    var driftSand: f32 = mineral(q*0.381+vec2f(gravel.x*0.013)).x;
    var pigment: vec3f = mix(vec3f(0.291,0.19,0.103),vec3f(0.549,0.387,0.273),sat(pebbles+0.31*gravel.a));
    var warmSun: vec3f = vec3f(3.83,2.37,1.39)*lit*visible*sat(dot(n,sun()));
    var gravelLight: vec3f = vec3f(0.363,0.343,0.349)*(0.69+0.431*n.y)+warmSun;
    var track: vec3f = pigment*gravelLight*(0.379+0.871*gravel.a+0.317*driftSand);
    return (1.0-0.571*cavities*(1.0-0.769*dirt))*mix(bone,track,dirt*0.763);
}

// The column of porous bone below the walking surface catches
// reflected cloud light along the rims of the individual joints.
fn keelLight(p: vec3f, ray: vec3f, distance: f32, light: f32) -> vec3f {
    var h: f32 = 0.004+distance*0.00065;
    var e: vec2f = vec2f(h,0.0);
    var gradient: vec3f = vec3f(ridgeField(p+e.xyy)-ridgeField(p-e.xyy),ridgeField(p+e.yxy)-ridgeField(p-e.yxy),ridgeField(p+e.yyx)-ridgeField(p-e.yyx));
    var n: vec3f = gradient/max(0.00001,length(gradient));
    var axis: vec3f = vec3f(spine(p.z+0.1)-spine(p.z-0.1),0.0,0.2);
    var tangent: vec3f = axis-n*dot(n,axis);
    if (dot(tangent,tangent)<0.00001) { tangent = cross(n,vec3f(0.0,1.0,0.0)); }
    var x: f32 = p.x-spine(p.z);
    var y: f32 = p.y-crest(p.z);
    var uv: vec2f = vec2f(p.z+0.37*y,x+0.91*y+0.043*sin(5.9*p.z));
    var patina: f32 = mineral(uv*0.43).x;
    var bone: vec3f = cancellous(p,n,ray,uv*0.67,tangent,0.53+patina*0.27,distance,light);
    var bounce: f32 = 0.047+0.18*sat(-n.y);
    return bone+vec3f(1.0,0.61,0.34)*patina*bounce;
}

// The weathered cranium joins the spine at a fused atlas vertebra.
fn relicSmin(a: f32, b: f32, k: f32) -> f32 {
    let h: f32 = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

fn relicSmax(a: f32, b: f32, k: f32) -> f32 {
    let h: f32 = max(k - abs(a - b), 0.0) / k;
    return max(a, b) + h * h * k * 0.25;
}

fn relicCap(p: vec3f, a: vec3f, b: vec3f, ra: f32, rb: f32) -> f32 {
    let ba: vec3f = b - a;
    let t: f32 = sat(dot(p - a, ba) / max(0.00001, dot(ba, ba)));
    return length(p - a - ba * t) - mix(ra, rb, t);
}

fn relicEllipsoid(p: vec3f, r: vec3f) -> f32 {
    let pr: vec3f = p / r;
    let k0: f32 = length(pr);
    let k1: f32 = length(pr / r);
    return k0 * (k0 - 1.0) / max(0.0001, k1);
}

fn relicArcXY(p: vec3f, center: vec2f, radius: f32, aMid: f32, halfSpan: f32,
              z0: f32, z1: f32, zBend: f32, r0: f32, r1: f32, rCrown: f32) -> f32 {
    let rot: vec2f = turn(p.xy - center, -aMid);
    let a: f32 = clamp(enamelAngle(rot+vec2f(0.000001,0.0)), -halfSpan, halfSpan);
    let u: f32 = (a + halfSpan) / max(0.00001, 2.0 * halfSpan);
    let arcPt: vec2f = vec2f(cos(a), sin(a)) * radius;
    let dxy: vec2f = rot - arcPt;
    let arch: f32 = 4.0 * u * (1.0 - u);
    let dz: f32 = p.z - (mix(z0, z1, u) + zBend * arch);
    let r: f32 = mix(r0, r1, u) + rCrown * arch;
    return sqrt(dot(dxy, dxy) + dz * dz) - r;
}

fn relicLocal(p: vec3f) -> vec3f {
    return vec3f(p.x - spine(p.z), p.y - crest(p.z), p.z + 3.8);
}

fn relicField(p: vec3f) -> f32 {
    let q: vec3f = relicLocal(p);
    let ax: f32 = abs(q.x);
    let qSym: vec3f = vec3f(ax, q.y, q.z);

    // Elevated vaulted braincase, continuous basioccipital keel, and sagittal fin.
    let domePost: f32 = relicEllipsoid(q - vec3f(0.0, 1.14, 0.18), vec3f(1.78, 1.50, 1.66));
    let domeAnt: f32 = relicEllipsoid(q - vec3f(0.0, 0.94, -0.90), vec3f(1.34, 1.12, 1.32));
    var cranium: f32 = relicSmin(domePost, domeAnt, 0.56);

    let keel: f32 = relicEllipsoid(q - vec3f(0.0, -0.24, 0.18), vec3f(1.42, 1.04, 1.98));
    let spineNeck: f32 = relicCap(q, vec3f(0.0, -0.44, 0.45), vec3f(0.0, -0.46, 2.48), 1.24, 1.04);
    let flankWeld: f32 = relicCap(qSym, vec3f(1.16, -0.46, 1.24), vec3f(1.26, -0.32, 2.44), 0.56, 0.46);
    cranium = relicSmin(cranium, keel, 0.40);
    cranium = relicSmin(cranium, spineNeck, 0.36);
    cranium = relicSmin(cranium, flankWeld, 0.30);

    let sagArc: f32 = relicArcXY(vec3f(q.z, q.y, q.x), vec2f(-0.06, 0.80), 1.92, 1.54, 0.94,
                                 0.0, 0.0, 0.0, 0.14, 0.19, 0.04);
    var sagBlade: f32 = max(sagArc, ax - (0.14 + 0.22 * (1.0 - smoothstep(1.78, 2.74, q.y))));
    let notch: f32 = (q.z - 0.42) / 0.20;
    sagBlade += 0.050 * exp(-notch * notch) * smoothstep(2.05, 2.60, q.y);
    cranium = relicSmin(cranium, sagBlade, 0.24);

    // Grounded atlas neural arch plunging deep into the vertebral keel, plus wings.
    let aArc: f32 = relicArcXY(q, vec2f(0.0, 0.48), 1.38, 1.5707963, 2.08,
                               2.02, 2.02, -0.26, 0.44, 0.44, -0.21);
    let aSpine: f32 = relicCap(q, vec3f(0.0, 1.76, 1.76), vec3f(0.0, 2.16, 1.52), 0.20, 0.085);
    let condyle: f32 = relicCap(qSym, vec3f(1.22, -0.72, 2.26), vec3f(1.38, 0.48, 1.92), 0.48, 0.36);
    var atlas: f32 = relicSmin(relicSmin(aArc, aSpine, 0.15), condyle, 0.24);

    let wingMain: f32 = relicCap(qSym, vec3f(1.32, 0.28, 1.90), vec3f(2.52, 0.72, 1.22), 0.36, 0.11);
    let wingRib: f32 = relicCap(qSym, vec3f(1.22, -0.44, 1.72), vec3f(2.08, 0.40, 1.38), 0.34, 0.14);
    let wing: f32 = relicSmin(wingMain, wingRib, 0.18);
    atlas = relicSmin(atlas, wing, 0.22);
    let wingHole: f32 = relicCap(qSym, vec3f(1.66, 0.34, 2.22), vec3f(1.80, 0.42, 1.04), 0.16, 0.16);
    atlas = relicSmax(atlas, -wingHole, 0.06);

    // Zygomatic cheekbone arches and overhanging supraorbital brow ridges.
    let zygoA: f32 = relicCap(qSym, vec3f(1.04, 0.18, -1.72), vec3f(1.94, 0.32, -0.58), 0.21, 0.20);
    let zygoB: f32 = relicCap(qSym, vec3f(1.94, 0.32, -0.58), vec3f(1.68, 0.60, 0.62), 0.20, 0.24);
    let jugal: f32 = relicCap(qSym, vec3f(1.88, 0.34, -0.45), vec3f(2.46, 0.56, 0.24), 0.17, 0.06);
    let browA: f32 = relicCap(qSym, vec3f(0.80, 1.52, -1.48), vec3f(1.58, 1.52, -0.60), 0.20, 0.24);
    let browB: f32 = relicCap(qSym, vec3f(1.58, 1.52, -0.60), vec3f(1.56, 1.36, 0.26), 0.24, 0.27);
    let browSpur: f32 = relicCap(qSym, vec3f(1.32, 1.48, -0.78), vec3f(1.78, 2.08, -0.32), 0.19, 0.065);
    var arches: f32 = relicSmin(relicSmin(zygoA, zygoB, 0.15), jugal, 0.14);
    arches = relicSmin(arches, relicSmin(relicSmin(browA, browB, 0.15), browSpur, 0.14), 0.18);

    // Tapered weathered rostrum and palatal prow toward z = -6.8.
    let rostrumTop: f32 = relicCap(q, vec3f(0.0, 1.12, -1.12), vec3f(0.0, 0.52, -2.96), 0.66, 0.18);
    let maxilla: f32 = relicCap(qSym, vec3f(0.92, 0.40, -1.32), vec3f(0.26, 0.30, -2.88), 0.38, 0.15);
    let jawKeel: f32 = relicCap(q, vec3f(0.0, -0.22, -1.16), vec3f(0.0, -0.28, -2.58), 0.58, 0.20);
    let rostrum: f32 = relicSmin(relicSmin(rostrumTop, maxilla, 0.22), jawKeel, 0.24);

    // Soaring cranial horns: intact port sickle, storm-sheared starboard crest.
    var hornL: f32 = relicArcXY(q, vec2f(-1.06, 2.24), 1.30, 3.10, 1.26,
                                0.02, 0.20, 0.10, 0.045, 0.31, 0.03);
    let hornLRoot: f32 = relicCap(q, vec3f(-1.36, 1.22, 0.18), vec3f(-2.14, 1.66, 0.38), 0.42, 0.27);
    hornL = relicSmin(hornL, hornLRoot, 0.16);

    var hornR: f32 = relicArcXY(q, vec2f(1.06, 2.24), 1.28, -0.14, 1.04,
                                0.20, 0.26, 0.08, 0.33, 0.17, 0.03);
    let hornRRoot: f32 = relicCap(q, vec3f(1.36, 1.22, 0.18), vec3f(2.12, 1.64, 0.36), 0.42, 0.27);
    hornR = relicSmin(hornR, hornRRoot, 0.16);
    let shearPlane: f32 = dot(q - vec3f(2.02, 2.58, 0.26), vec3f(-0.48, 0.83, 0.28));
    hornR = relicSmax(hornR, shearPlane, 0.04);

    let horns: f32 = min(hornL, hornR);

    var body: f32 = relicSmin(cranium, rostrum, 0.28);
    body = relicSmin(body, atlas, 0.26);
    body = relicSmin(body, arches, 0.20);

    // Vaulted foramen magnum, deepened hollow sanctum, pierced orbits and fenestrae.
    var portal: f32 = relicCap(vec3f(q.x, (q.y - 0.76) * 0.85, q.z),
                               vec3f(0.0, 0.0, 2.75), vec3f(0.0, 0.06, -0.25), 0.86, 0.68);
    portal = relicSmax(portal, -(q.y + 0.02), 0.10);
    var sanctum: f32 = relicEllipsoid(q - vec3f(0.0, 0.92, 0.08), vec3f(1.18, 0.86, 1.16));
    sanctum = relicSmax(sanctum, -(q.y + 0.04), 0.12);
    let hollow: f32 = relicSmin(portal, sanctum, 0.16);

    let orbit: f32 = relicCap(vec3f(ax, q.y, (q.z + 0.96) * 0.84),
                              vec3f(0.42, 0.86, 0.0), vec3f(2.25, 0.90, -0.08), 0.48, 0.58);
    let temporal: f32 = relicCap(qSym, vec3f(0.48, 0.94, 0.16), vec3f(2.25, 0.98, 0.06), 0.38, 0.46);
    let neckCleft: f32 = relicCap(qSym, vec3f(0.96, 1.06, 1.44), vec3f(1.94, 1.28, 1.50), 0.22, 0.28);
    let naris: f32 = relicCap(qSym, vec3f(0.26, 0.68, -2.06), vec3f(0.78, 0.76, -2.50), 0.15, 0.21);
    let jawCleft: f32 = relicCap(qSym, vec3f(0.34, 0.04, -1.78), vec3f(1.20, 0.06, -2.64), 0.18, 0.24);

    body = relicSmax(body, -hollow, 0.12);
    body = relicSmax(body, -orbit, 0.10);
    body = relicSmax(body, -temporal, 0.10);
    body = relicSmax(body, -neckCleft, 0.08);
    body = relicSmax(body, -naris, 0.06);
    body = relicSmax(body, -jawCleft, 0.08);

    let d: f32 = relicSmin(body, horns, 0.22);

    // Bounded cranial sutures, occipital & atlas fluting, horn grooves, and alveoli.
    let vaultMask: f32 = smoothstep(0.55, 1.35, q.y)
                       * smoothstep(-2.20, -0.80, q.z)
                       * (1.0 - smoothstep(0.60, 1.60, q.z));
    let flute: f32 = 0.018 * sin(q.x * 6.2) * cos(q.z * 3.6) * vaultMask;
    let sCoronal: f32 = 0.016 * (1.0 - smoothstep(0.0, 0.055, abs(q.z + 0.34 + 0.08 * sin(q.x * 5.1)))) * vaultMask;
    let sLambdoid: f32 = 0.016 * (1.0 - smoothstep(0.0, 0.055, abs(q.z - 0.76 - 0.07 * cos(q.x * 4.3)))) * vaultMask;
    let atlasMask: f32 = smoothstep(1.20, 1.62, q.z)
                       * (1.0 - smoothstep(2.22, 2.55, q.z))
                       * smoothstep(-0.30, 0.25, q.y);
    let atlasFlute: f32 = (0.022 * sin(q.x * 7.8 + q.y * 5.4) + 0.015 * cos(q.z * 11.0)) * atlasMask;
    let hornMask: f32 = smoothstep(1.45, 2.15, q.y) * smoothstep(1.10, 1.75, ax);
    let striation: f32 = 0.014 * sin(q.y * 12.0 + q.z * 7.5) * hornMask;
    let rimMask: f32 = (1.0 - smoothstep(-1.75, -1.25, q.z))
                     * smoothstep(-0.15, 0.12, q.y)
                     * (1.0 - smoothstep(0.22, 0.48, q.y));
    let alveoli: f32 = 0.016 * sin(q.z * 13.5) * rimMask;

    return d + flute + sCoronal + sLambdoid + atlasFlute + striation + alveoli;
}

fn relicNormal(p: vec3f, d: f32) -> vec3f {
    let h: f32 = 0.0038 + d * 0.00065;
    let k: vec2f = vec2f(1.0, -1.0);
    let g: vec3f = k.xyy * relicField(p + k.xyy * h)
                 + k.yyx * relicField(p + k.yyx * h)
                 + k.yxy * relicField(p + k.yxy * h)
                 + k.xxx * relicField(p + k.xxx * h);
    return g / max(0.00001, length(g));
}

fn relicShadow(p: vec3f, lightDir: vec3f) -> f32 {
    var sh: f32 = 1.0;
    var t: f32 = 0.08;
    for (var i: i32 = 0; i < 14; i++) {
        let sd: f32 = relicField(p + lightDir * t);
        sh = min(sh, sat(4.8 * sd / t));
        if (sh < 0.02 || t > 4.4) { break; }
        t += max(0.055, sd * 0.68);
    }
    return sh;
}

fn relicHit(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    let lo: vec3f = vec3f(-4.55, -2.30, -7.05);
    let hi: vec3f = vec3f(2.85, 3.65, -1.00);
    let safeRay: vec3f = vec3f(
        select(0.0000001, ray.x, abs(ray.x) > 0.0000001),
        select(0.0000001, ray.y, abs(ray.y) > 0.0000001),
        select(0.0000001, ray.z, abs(ray.z) > 0.0000001)
    );
    let inv: vec3f = vec3f(1.0) / safeRay;
    let t0: vec3f = (lo - eye) * inv;
    let t1: vec3f = (hi - eye) * inv;
    let entry: vec3f = min(t0, t1);
    let exitT: vec3f = max(t0, t1);
    let tStart: f32 = max(0.02, max(entry.x, max(entry.y, entry.z)));
    let tEnd: f32 = min(limit, min(exitT.x, min(exitT.y, exitT.z)));
    if (tStart >= tEnd) { return vec3f(180.0, 0.0, 0.0); }

    var d: f32 = tStart;
    var signDistance: f32 = 1.0;
    if (tStart<0.021 && relicField(eye)<0.0) { signDistance = -1.0; }
    var prev: f32 = d;
    for (var i: i32 = 0; i < 72; i++) {
        if (d > tEnd) { break; }
        let dist: f32 = signDistance*relicField(eye + ray * d);
        if (dist < 0.002 + 0.0005 * d) {
            if (dist < 0.0) {
                var a: f32 = prev;
                var b: f32 = d;
                for (var j: i32 = 0; j < 6; j++) {
                    let m: f32 = 0.5 * (a + b);
                    if (signDistance*relicField(eye + ray * m) > 0.0) { a = m; } else { b = m; }
                }
                d = b;
            }
            let hp: vec3f = relicLocal(eye + ray * d);
            let part: f32 = smoothstep(1.35, 2.05, hp.y) * smoothstep(1.10, 1.65, abs(hp.x));
            return vec3f(d, part, 0.0);
        }
        prev = d;
        d += max(0.005 + 0.0012 * d, dist * 0.65);
    }
    return vec3f(180.0, 0.0, 0.0);
}

fn relicLight(p: vec3f, ray: vec3f, hit: vec3f, lit: f32) -> vec3f {
    let n: vec3f = relicNormal(p, hit.x);
    let q: vec3f = relicLocal(p);
    let ax: f32 = abs(q.x);

    // Align trabecular fiber tangent along the spine or upward along the horns.
    let spineAxis: vec3f = vec3f(spine(p.z + 0.1) - spine(p.z - 0.1), 0.0, 0.2);
    let sideSign: f32 = select(1.0, -1.0, q.x < 0.0);
    let hornAxis: vec3f = vec3f(-0.34 * sideSign, 0.92, -0.16);
    let flow: vec3f = mix(spineAxis / max(0.00001, length(spineAxis)), hornAxis, hit.y);
    var tangent: vec3f = flow - n * dot(n, flow);
    if (dot(tangent, tangent) < 0.0001) { tangent = cross(n, vec3f(0.0, 1.0, 0.0)); }
    if (dot(tangent, tangent) < 0.0001) { tangent = vec3f(1.0, 0.0, 0.0); }

    // Continuous 3D surface UV matching Cloud Ossuary's mineral strata scale.
    let sideUV: vec2f = vec2f(q.z + 0.36 * q.y, q.x + 0.52 * q.y) * 0.58;
    let frontUV: vec2f = vec2f(q.x * 0.66, q.y * 0.70 + q.z * 0.28);
    var uv: vec2f = mix(sideUV, frontUV, n.z * n.z * 0.55);
    uv += vec2f(0.039, -0.031) * mineral(uv).x;

    // Porous cancellous roots, arch haunches, and fractured horn tip vs polished ivory crown.
    let lowRoot: f32 = 1.0 - smoothstep(-0.20, 1.15, q.y);
    let atlasWear: f32 = smoothstep(1.25, 1.75, q.z) * (1.0 - smoothstep(1.30, 2.02, q.y));
    let hornBase: f32 = smoothstep(0.95, 1.46, q.y) * (1.0 - smoothstep(1.70, 2.34, q.y))
                      * smoothstep(1.12, 1.68, ax);
    let fracture: f32 = smoothstep(1.55, 2.02, q.x) * smoothstep(2.12, 2.52, q.y);
    let sutureLine: f32 = 1.0 - smoothstep(0.0, 0.065,
        min(abs(q.z + 0.34 + 0.08 * sin(q.x * 5.1)), abs(q.z - 0.76 - 0.07 * cos(q.x * 4.3))));
    let crownPolish: f32 = smoothstep(1.65, 2.65, q.y) * (1.0 - fracture);
    var weathering: f32 = 0.26 + 0.52 * lowRoot + 0.28 * atlasWear + 0.42 * hornBase + 0.66 * fracture
                        + 0.22 * sutureLine * smoothstep(0.65, 1.35, q.y)
                        - 0.16 * crownPolish
                        + 0.24 * smoothstep(0.42, 0.74, mineral(uv * 1.10).x);
    weathering = clamp(weathering, 0.10, 0.96);

    // Local ambient occlusion for deep foramen, orbits, and fenestrae.
    var ao: f32 = 1.0;
    ao -= max(0.0, (0.14 - relicField(p + n * 0.14)) / 0.14) * 0.24;
    ao -= max(0.0, (0.36 - relicField(p + n * 0.36)) / 0.36) * 0.26;
    ao -= max(0.0, (0.76 - relicField(p + n * 0.76)) / 0.76) * 0.22;
    ao = clamp(ao, 0.30, 1.0);

    var sunVis: f32 = lit;
    sunVis *= relicShadow(p, sun());

    let bone: vec3f = cancellous(p, n, ray, uv, tangent, weathering, hit.x, sunVis);
    let patina: f32 = mineral(uv * 0.43).x;
    let cloudLift: f32 = (0.04 + 0.13 * sat(-n.y)) * (0.45 + 0.55 * ao) * (0.72 + 0.38 * uniforms.veil);
    let warmBounce: vec3f = vec3f(1.0, 0.62, 0.35) * (0.45 + 0.55 * patina) * cloudLift;
    return bone * (0.36 + 0.64 * ao) + warmBounce;
}

fn background(uv: vec2f) -> vec4f {
    var dim: vec2i = vec2i(textureDimensions(bankTex,0));
    var q: vec2f = clamp(vec2f(dim)*uv-vec2f(0.5),vec2f(0.0),vec2f(dim)-vec2f(1.001));
    var f: vec2f = fract(q);
    var i: vec2i = vec2i(q);
    return mix(mix(textureLoad(bankTex,i,0),textureLoad(bankTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(bankTex,i+vec2i(0,1),0),textureLoad(bankTex,i+vec2i(1,1),0),f.x),f.y);
}

fn surfaceLight(eye: vec3f, ray: vec3f, hit: vec3f, relic: vec3f, cap: f32, depth: f32, underside: bool, bg: vec3f, cloudDepth: f32, glare: f32) -> vec4f {
    var p: vec3f = eye+ray*depth;
    if (depth>=179.0 || p.y< -4.5) { return vec4f(bg,cloudDepth); }
    var color: vec3f = vec3f(0.0);
    var lit: f32 = transmission(p);
    if (depth<cap) {
        color = ground(p,ray,depth,lit);
        if (underside) {
            var side: f32 = smoothstep(-0.14,0.0,baseField(p));
            if (side>0.0) { color = mix(color,keelLight(p,ray,depth,lit),side); }
        }
    } else if (relic.x<hit.x) {
        color = relicLight(p,ray,relic,lit);
    } else {
        color = objectLight(p,ray,hit,lit);
    }
    var air: f32 = 1.0-exp(-0.013*depth*(0.48+uniforms.veil));
    var edge: f32 = max(smoothstep(23.0,32.0,depth),1.0-smoothstep(-4.21,-1.01,p.y));
    var mist: vec3f = vec3f(0.621,0.479,0.411)*(0.471+0.611*exp(-4.17*glare));
    color = mix(color,mist,air);
    return vec4f(mix(color,bg,edge),depth);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var cloud: vec4f = background(uv);
    // Hold the sun disc on the authored optical axis during turns.
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var yz: vec2f = turn(vec2f(0.0,0.749),0.211+0.021*sin(phase));
    var xz: vec2f = turn(vec2f(0.0,yz.y),-(0.029*cos(0.417*(6.3*uniforms.approach+2.47))+0.417));
    var front: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    var glare: f32 = 0.679*length(ray/max(dot(ray,front),0.00001)-sun()/max(dot(sun(),front),0.13));
    var bg: vec3f = cloud.rgb+vec3f(2.37,1.88,1.61)*(1.0-smoothstep(0.016,0.021,glare));
    var hit: vec3f = trace(eye,ray,180.0);
    var relic: vec3f = relicHit(eye,ray,hit.x);
    var cap: f32 = min(hit.x,relic.x);
    var reveal: f32 = 0.0;
    if (rigChanged()) {
        var bend: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        reveal = smoothstep(0.0,0.69,max(length(eye-authoredEye()),max(bend,abs(rigFov()-1.0))));
    }
    var landT: f32 = 180.0;
    if (reveal<1.0) {
        landT = terrain(eye,ray,cap);
        var ledge: vec3f = eye+ray*landT;
        if (ledge.y<crest(ledge.z)-0.327*scaleAt(ledge.z) || ledge.z>23.87) { landT = 180.0; }
    }
    var extended: f32 = 180.0;
    if (reveal>0.0) { extended = ledgeTrace(eye,ray,cap); }
    // Preserve the authored height field along its camera path. Blend
    // to the closed underside with the actual depth of each hit.
    if (reveal>=1.0) {
        return surfaceLight(eye,ray,hit,relic,cap,min(extended,cap),true,bg,cloud.w,glare);
    }
    var original: vec4f = surfaceLight(eye,ray,hit,relic,cap,min(landT,cap),false,bg,cloud.w,glare);
    if (reveal<=0.0 || (extended>=cap && landT>=cap)) { return original; }
    var closed: vec4f = surfaceLight(eye,ray,hit,relic,cap,min(extended,cap),true,bg,cloud.w,glare);
    return mix(original,closed,reveal);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
