// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stockTex: texture_2d<f32>;
@group(0) @binding(2) var gridTex: texture_2d<f32>;
@group(0) @binding(3) var listTex: texture_2d<f32>;
@group(0) @binding(4) var patinaTex: texture_2d<f32>;
@group(0) @binding(5) var shadowTex: texture_2d<f32>;

fn stockCell(lane: i32, row: i32) -> vec2i {
    return vec2i(lane+4*(row/1152),row%1152);
}
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}
fn walkEye() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    return vec3f((uniforms.sway-0.5)*1.25+0.10*sin(t),1.617+(uniforms.altitude-0.5)*0.65+0.025*sin(t*2.0),fract(uniforms.travel)*PERIOD_Z+0.912);
}
fn shadows(p: vec3f, h: f32) -> vec3f {
    var offset: f32 = 0.0;
    if (p.x>=0.0) { offset = 128.0; }
    var q: vec2f = vec2f(p.z*32.0-0.5,clamp(h*32.0-0.5,0.0,126.99)+offset);
    var lo: vec2i = vec2i(floor(q));
    lo.x = (lo.x+3072)%768;
    var hi: vec2i = vec2i((lo.x+1)%768,lo.y+1);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(shadowTex,lo,0),textureLoad(shadowTex,vec2i(hi.x,lo.y),0),f.x),
               mix(textureLoad(shadowTex,vec2i(lo.x,hi.y),0),textureLoad(shadowTex,hi,0),f.x),f.y).xyz;
}
// The two offset circles give the intrados a pointed crown.
// Intersect their upper halves only after crossing the facade.
fn archAt(p: vec3f) -> vec2f { return vec2f(wrapMod(p.z,4.0)-2.0,p.y-2.398); }
fn underArch(q: vec2f) -> bool { return sq(abs(q.x)+0.354)+sq(max(q.y,0.0))<sq(1.711); }
fn indoors(p: vec3f) -> bool {
    if (p.y<=0.0 || p.y>=5.38) { return false; }
    return abs(p.x)<2.64 || (abs(p.x)<4.32 && underArch(archAt(p)));
}
// A cutaway can expose the shop before the aisle. Start at the
// outer slab, clipped to the arch peak. While inside that slab,
// the next bay centre is always open, even at grazing incidence.
fn shopEntry(eye: vec3f, rd: vec3f, inv: vec2f, stopT: f32) -> f32 {
    var crown = 2.398+sqrt(sq(1.711)-sq(0.354));
    var a = (vec2f(-4.32,0.0)-eye.xy)*inv;
    var b = (vec2f(4.32,crown)-eye.xy)*inv;
    var lo = min(a,b);
    var hi = max(a,b);
    var baseT = max(0.0,max(lo.x,lo.y));
    var ceilingT = min(stopT,min(hi.x,hi.y))-baseT;
    if (ceilingT<=0.0) { return stopT; }
    var q = archAt(eye+rd*baseT);
    var v = rd.zy;
    var speed2 = max(dot(v,v),0.0000000001);
    var along = 2.0*step(0.0,v.x)-1.0;
    var invZ = along/max(abs(v.x),0.0000001);
    for (var bay = 0; bay<2; bay++) {
        var origin = q-vec2f(4.0*along*f32(bay),0.0);
        var start = max(0.0,(-1.357*along-origin.x)*invZ);
        var endT = min(ceilingT,(1.357*along-origin.x)*invZ);
        if (start>=endT) { continue; }
        // Above the spring line the opening is the intersection of two disks.
        if (origin.y+start*v.y>0.0) {
            for (var i = 0; i<2; i++) {
                var local = origin+vec2f(0.354-0.708*f32(i),0.0);
                var mid = -dot(v,local)/speed2;
                var foot = local+v*mid;
                var h = sq(1.711)-dot(foot,foot);
                if (h<=0.0) { endT = -1.0; break; }
                var reach = sqrt(h/speed2);
                start = max(start,mid-reach);
                endT = min(endT,mid+reach);
            }
        }
        if (start<endT) { return baseT+start; }
    }
    return stopT;
}
fn intrados(q: vec2f, rd: vec3f) -> vec4f {
    var along: f32 = 1.0;
    if (rd.z<0.0) { along = -1.0; }
    var d: f32 = (1.357-along*q.x)/max(abs(rd.z),0.0000001);
    var normal: vec3f = vec3f(0.0,0.0,-along);
    if (q.y+d*rd.y>0.0) {
        var v: vec2f = rd.zy;
        var scale: f32 = max(0.0000000001,dot(v,v));
        var best: f32 = 99.0;
        for (var i: i32 = 0; i<2; i++) {
            var local: vec2f = q+vec2f(0.354-0.708*f32(i),0.0);
            var mid: f32 = -dot(v,local)/scale;
            var foot: vec2f = local+v*mid;
            var h: f32 = sq(1.711)-dot(foot,foot);
            if (h<=0.0) { continue; }
            var farT: f32 = mid+sqrt(h/scale);
            var hit: vec2f = local+v*farT;
            if (farT<best && hit.y>=0.0) {
                best = farT;
                normal = -normalize(vec3f(0.0,hit.y,hit.x));
            }
        }
        d = best;
    }
    return vec4f(normal,d);
}
fn vault(eye: vec3f, rd: vec3f, limit: f32) -> vec4f {
    var signX = sign(rd.x);
    var vx = max(abs(rd.x),0.000001);
    var t = (2.64-signX*eye.x)/vx;
    var deep = 1.68/vx;
    var front = vec3f(-signX,0.0,0.0);
    // An eye in an alcove sees its sides, whether it looks out or in.
    var way = (-signX*eye.x-2.64)/vx;
    if (way>0.0) {
        var side = intrados(archAt(eye),rd);
        if (side.w<way) { return vec4f(side.xyz,min(side.w,limit)); }
    }
    if (t<0.0) { deep += t; t = 0.0; }
    if (t>limit) { return vec4f(0.0,0.0,0.0,limit); }
    var q = archAt(eye+rd*t);
    if (!underArch(q)) { return vec4f(front,t); }
    var hit = intrados(q,rd);
    if (hit.w>deep) { hit = vec4f(front,deep); }
    return vec4f(hit.xyz,min(hit.w+t,limit));
}
fn woodBlock(q: vec3f, rd: vec3f, r: vec3f) -> vec4f {
    var inv: vec3f = (2.0*step(vec3f(0.0),rd)-vec3f(1.0))/max(abs(rd),vec3f(0.000001));
    var halfT: vec3f = abs(inv)*r;
    var tm: vec3f = -q*inv;
    var a: vec3f = tm-halfT;
    var b: vec3f = tm+halfT;
    var enter: f32 = max(a.x,max(a.y,a.z));
    if (enter>min(b.x,min(b.y,b.z)) || enter<0.0) { return vec4f(0.0,0.0,0.0,91.0); }
    return vec4f(-sign(inv)*step(vec3f(enter),a),enter);
}
fn oval(q: vec3f, v: vec3f, r: vec3f) -> vec4f {
    var u: vec3f = q/r;
    var d: vec3f = v/r;
    var k: f32 = dot(d,d);
    var t: f32 = -dot(u,d)/k;
    var n: vec3f = u+t*d;
    var gap: f32 = 1.0-dot(n,n);
    if (gap<=0.0 || t<=0.0) { return vec4f(0.0,0.0,0.0,91.0); }
    var h: f32 = sqrt(gap/k);
    return vec4f(normalize((n-d*h)/r),t-h);
}
// The teapot body, collar, cap, foot and spout are independent turned volumes.
fn vessel(q: vec3f, v: vec3f, r: vec3f, seed: f32) -> vec4f {
    var s: f32 = 0.839+0.126*seed;
    var body: f32 = 0.469+0.203*seed;
    var hit: vec4f = oval(q-vec3f(0.0,(body-0.94)*r.y,0.0),v,r*vec3f(s,body,s));
    var neck: vec4f = oval(q-vec3f(0.0,0.47*r.y,0.0),v,r*vec3f(0.327,0.589,0.327));
    var cap: vec4f = oval(q-vec3f(0.0,0.829*r.y,0.0),v,r*vec3f(0.467,0.097,0.467));
    var foot: vec4f = oval(q+vec3f(0.0,0.889*r.y,0.0),v,r*vec3f(0.659,0.114,0.659));
    if (neck.w<hit.w) { hit = neck; }
    if (cap.w<hit.w) { hit = cap; }
    if (foot.w<hit.w) { hit = foot; }
    if (seed>0.339) {
        var sgn: f32 = 1.0;
        if (seed>0.72) { sgn = -1.0; }
        var a: vec3f = q-vec3f(0.0,0.143*r.y,1.018*r.z*sgn);
        a.z -= 0.76*sgn*a.y;
        var d: vec3f = v-vec3f(0.0,0.0,0.76*sgn*v.y);
        var spout: vec4f = oval(a,d,vec3f(0.121*r.x,min(0.621*r.y,0.811*r.z),0.217*r.z));
        if (spout.w<hit.w) {
            spout.y -= 0.76*sgn*spout.z;
            hit = vec4f(normalize(spout.xyz),spout.w);
        }
        var u: vec3f = q/r;
        var w: vec3f = v/r;
        var delta: vec3f = vec3f(0.0,-0.057,0.861*sgn);
        var hoop: vec4f = oval(u+delta,w,vec3f(0.091,0.409,0.41));
        if (hoop.w<hit.w && length((u+delta+w*hoop.w).yz)>0.31) {
            hit = vec4f(normalize(hoop.xyz/r),hoop.w);
        }
    }
    return hit;
}
// Intersect the triangular faces of each point as an octagonal star lantern.
fn astral(q: vec3f, rd: vec3f, size: f32) -> vec4f {
    var hit: vec4f = vec4f(0.0,0.0,0.0,91.0);
    var az: vec2f = vec2f(1.0,0.0);
    for (var k: i32 = 0; k<4; k++) {
        var p: vec2f = vec2f(dot(q.xy,az),dot(q.xy,vec2f(-az.y,az.x)));
        var v: vec2f = vec2f(dot(rd.xy,az),dot(rd.xy,vec2f(-az.y,az.x)));
        var local: vec3f = vec3f(p,q.z);
        var dir: vec3f = vec3f(v,rd.z);
        var lo: f32 = 0.0;
        var hi: f32 = hit.w;
        var n: vec3f = vec3f(0.0);
        for (var j: i32 = 0; j<4; j++) {
            var face: vec3f = vec3f(1.0-2.0*f32(j%2),4.11-8.22*f32(j/2),0.0);
            var cut: f32 = dot(face,dir);
            var t: f32 = (size-dot(face,local))/max(abs(cut),0.000001);
            if (cut<0.0 && -t>lo) { lo = -t; n = face; }
            if (cut>=0.0) { hi = min(hi,t); }
            face = vec3f(face.x,0.0,2.4249*sign(face.y));
            cut = dot(face,dir);
            t = (size-dot(face,local))/max(abs(cut),0.000001);
            if (cut<0.0 && -t>lo) { lo = -t; n = face; }
            if (cut>=0.0) { hi = min(hi,t); }
        }
        if (lo>0.0 && lo<hi) {
            hit = vec4f(normalize(vec3f(n.x*az+n.y*vec2f(-az.y,az.x),n.z)),lo);
        }
        az = (az+vec2f(-az.y,az.x))*0.70710678;
    }
    return hit;
}
fn lampHull(q: vec3f, v: vec3f, r: vec3f, kind: i32) -> vec4f {
    if (kind==7) { return astral(q,v,r.x); }
    var hit: vec4f = oval(q,v,r);
    if (kind==6) {
        var k: f32 = 0.0;
        var hi: f32 = 99.0;
        var n: vec3f = vec3f(0.0);
        var axis: vec2f = vec2f(1.0,0.0);
        for (var i: i32 = 0; i<3; i++) {
            var proj: f32 = dot(axis,v.xz);
            var mid: f32 = -dot(axis,q.xz)*sign(proj);
            var low: f32 = (mid-0.842*r.x)/max(abs(proj),0.000001);
            if (low>k) { k = low; n = -sign(proj)*vec3f(axis.x,0.0,axis.y); }
            hi = min(hi,(mid+0.842*r.x)/max(abs(proj),0.000001));
            axis = 0.5*axis+0.8660254*vec2f(-axis.y,axis.x);
        }
        var top: f32 = 0.631*r.y;
        var tNear: f32 = (-sign(v.y)*q.y-top)/max(abs(v.y),0.000001);
        var tFar: f32 = (-sign(v.y)*q.y+top)/max(abs(v.y),0.000001);
        if (tNear>k) { k = tNear; n = vec3f(0.0,-sign(v.y),0.0); }
        hi = min(hi,tFar);
        if (abs(q.y+v.y*hit.w)<top) { hit.w = 91.0; }
        if (k<hi && k<hit.w) { hit = vec4f(n,k); }
    }
    for (var j: i32 = 0; j<2; j++) {
        var y: f32 = 1.0-2.0*f32(j);
        var tip: vec4f = oval(q-vec3f(0.0,1.061*r.y*y,0.0),v,r*vec3f(0.257,0.299,0.257));
        if (tip.w<hit.w) { hit = tip; }
    }
    return hit;
}
// Ring-moulding at the spring line and foot, with cedar rails spanning the stalls.
fn trim(eye: vec3f, rd: vec3f, limit: f32, sx: f32) -> vec4f {
    var hit: vec4f = vec4f(0.0,0.0,0.0,limit);
    var t: f32 = (2.491*sx-eye.x)*sign(rd.x)/max(abs(rd.x),0.000001);
    if (t<limit) {
        var p: vec3f = eye+rd*t;
        var bay: f32 = 4.0*floor(p.z/4.0+0.5);
        var footing: vec4f = woodBlock(eye-vec3f(sx*2.629,0.137,bay),rd,vec3f(0.133,0.137,0.722));
        if (footing.w<hit.w) { hit = footing; }
        var bead: vec4f = woodBlock(eye-vec3f(sx*2.627,0.302,bay),rd,vec3f(0.118,0.043,0.69));
        if (bead.w<hit.w) { hit = bead; }
        var lip: vec4f = woodBlock(eye-vec3f(sx*2.631,2.429,bay),rd,vec3f(0.131,0.051,0.703));
        if (lip.w<hit.w) { hit = lip; }
        var band: vec4f = woodBlock(eye-vec3f(sx*2.627,2.357,bay),rd,vec3f(0.089,0.031,0.684));
        if (band.w<hit.w) { hit = band; }
    }
    return hit;
}
fn rafters(eye: vec3f, rd: vec3f, limit: f32) -> vec4f {
    var hit: vec4f = vec4f(0.0,0.0,0.0,limit);
    if (rd.y<=0.001) { return hit; }
    var baseT: f32 = (5.103-eye.y)/rd.y;
    if (baseT>=limit) { return hit; }
    var p: vec3f = eye+baseT*rd;
    var along: f32 = 1.0;
    if (rd.z<0.0) { along = -1.0; }
    var index: f32 = floor(0.75*along*p.z+0.09);
    var z: f32 = (index+1.0)/0.75;
    if (along*p.z<=(index+0.09)/0.75) { z = index/0.75; }
    z *= along;
    var beam: vec4f = woodBlock(eye-vec3f(0.0,5.231,z),rd,vec3f(2.679,0.127,0.111));
    if (beam.w<hit.w) { hit = beam; }
    for (var i: i32 = 0; i<2; i++) {
        var rail: vec4f = woodBlock(eye-vec3f(0.861-1.722*f32(i),5.29,eye.z+along*21.0),rd,vec3f(0.073,0.079,22.0));
        if (rail.w<hit.w) { hit = rail; }
    }
    return hit;
}

fn delta(x: f32) -> f32 { return abs(fract(x+0.5)-0.5); }
fn stucco(q: vec2f) -> vec4f {
    var tex: vec2f = fract(q)*512.0;
    var i: vec2i = vec2i(tex)%vec2i(512);
    var j: vec2i = (i+vec2i(1))%vec2i(512);
    var f: vec2f = fract(tex);
    return mix(mix(textureLoad(patinaTex,i,0),textureLoad(patinaTex,vec2i(j.x,i.y),0),f.x),
               mix(textureLoad(patinaTex,vec2i(i.x,j.y),0),textureLoad(patinaTex,j,0),f.x),f.y);
}
fn grill(p: vec2f, aa: f32) -> f32 {
    var beam: f32 = delta(p.y*0.75)-0.089;
    var pane: f32 = 0.829-abs(p.x);
    var crossed: f32 = min(delta((p.x+p.y)*3.0),delta((p.x-p.y)*3.0))-0.129;
    var edge: f32 = 1.0-smoothstep(0.813,0.879,abs(p.x));
    var glare: f32 = mix(smoothstep(-aa,aa,crossed),0.562,smoothstep(0.097,0.39,aa));
    var slat: f32 = (1.0-step(0.0,pane))*smoothstep(0.461,0.496,delta(p.y*7.5))*0.137;
    return (edge*glare+slat)*smoothstep(-0.39*aa,0.39*aa,beam);
}
fn sunlight(p: vec3f, width: f32) -> f32 {
    var q: vec2f = p.xz+vec2f(0.458,-0.231)*(5.38-p.y);
    var gap: f32 = 0.211+0.789*sq(sin(q.y*0.392699+0.31));
    return grill(q,width)*gap;
}
fn roof(p: vec3f, d: f32) -> vec3f {
    var q: vec2f = p.xz;
    var wood: f32 = stucco(vec2f(q.x*0.109,q.y*1.25)).a;
    var arch: f32 = smoothstep(0.036,0.053,delta(p.z*0.75));
    var fillet: f32 = 1.0-smoothstep(0.003,0.029,abs(abs(p.x)-0.917));
    var cedar: vec3f = vec3f(0.097,0.061,0.037)*(0.17+wood*wood)*(0.49+arch*0.91+fillet*1.41);
    var bright: f32 = grill(q,0.019+0.0031*d);
    return mix(cedar,vec3f(1.307,1.312,1.411)*(0.61+uniforms.sunbeams),bright);
}
fn stone(p: vec3f, normal: vec3f, ray: vec3f, dist: f32) -> vec3f {
    var x: f32 = abs(p.x);
    var bz: f32 = abs(wrapMod(p.z,4.0)-2.0);
    var height: f32 = max(0.0,p.y-2.398);
    var u: vec2f = vec2f(p.z*0.5,p.y*0.5);
    if (abs(normal.x)<0.5) { u = vec2f(x*0.5,p.y*0.5+0.25*bz); }
    var base: vec4f = stucco(u);
    u += 0.017*base.x*vec2f(ray.z,ray.y);
    var f: vec4f = stucco(u);
    var grad: vec2f = vec2f(stucco(u+vec2f(0.002,0.0)).x,stucco(u+vec2f(0.0,0.002)).x)-vec2f(f.x);
    var n: vec3f = normalize(normal+vec3f(grad.x,grad.y,grad.x)*3.08);
    var curve: f32 = length(vec2f(bz+0.354,height))-1.711;
    var cut: f32 = abs(curve-0.191);
    var mould: f32 = abs(abs(p.y-2.389)-0.057);
    var joint: f32 = abs(atan2(height,0.354+bz)*11.0);
    var ash: f32 = 1.0-smoothstep(0.009,0.034,cut);
    var sill: f32 = 1.0-smoothstep(0.002,0.021,mould);
    var grout: f32 = 0.0;
    if (height>0.016 && curve<0.19) { grout = 1.0-smoothstep(0.019,0.09,delta(joint)); }
    var broken: f32 = sat(f.y+0.39*ash+0.39*grout);
    var terra: vec3f = mix(vec3f(0.341,0.157,0.104),vec3f(0.669,0.386,0.281),f.a);
    terra = mix(terra,vec3f(0.329,0.217,0.162),broken);
    var whitewash: f32 = 0.36+0.67*f.b+0.81*f.a-0.64*f.x;
    terra *= whitewash*(1.0-0.441*broken-0.16*grout);
    terra *= (1.0-0.648*sill)*(0.489+0.511*smoothstep(0.0,0.49,p.y));
    if (x>4.31 || p.y<0.237) { terra *= vec3f(0.311,0.239,0.183)*(0.866+0.429*sin(81.0*p.y)); }
    var ambient: f32 = 1.0-0.88*smoothstep(2.63,3.928,x);
    var indirect: f32 = (0.197+0.483*sat(0.5-0.39*sign(p.x)*n.x+0.47*n.y))*ambient;
    var light: vec3f = vec3f(0.517,0.483,0.539)*indirect;
    var edge: f32 = sat((p.y-0.37)*0.612);
    var pool: f32 = exp(-1.4*sq(bz-0.97)-sq(p.y-2.183))*ambient;
    light += vec3f(0.591,0.269,0.094)*uniforms.lanterns*pool;
    light += vec3f(5.71,4.79,3.61)*sunlight(p,0.019+0.006*dist)*sat(dot(n,vec3f(0.419,0.871,-0.229)))*uniforms.sunbeams*edge;
    var dirt: f32 = 1.0-smoothstep(0.023,0.071,abs(curve-0.227));
    var fleck: f32 = hash21(vec2i(floor(fract(u)*641.0)));
    var mortar: f32 = 0.671+0.281*f.b+0.297*fleck;
    var wallAO: f32 = (0.61+0.39*smoothstep(0.0,0.267,abs(2.37-p.y)))*(1.0-0.39*dirt);
    var ao: vec3f = shadows(p,p.y);
    if (x<2.737) { wallAO *= ao.x; }
    if (x>2.627) { light += vec3f(0.591,0.321,0.079)*uniforms.lanterns*ao.z; }
    var chalk: f32 = 1.0-smoothstep(0.411,0.79,f.a+0.093*f.b);
    var groove: f32 = 1.0-smoothstep(0.0041,0.013,abs(f.a+0.013*f.b-0.519));
    var diff: f32 = 0.91+0.21*f.b-0.37*groove*chalk;
    var striation: vec3f = vec3f(3.79,2.82,1.97)*uniforms.sunbeams*max(0.0,-p.x-1.83);
    var q: vec2f = p.xz+vec2f(0.731,-0.231)*(5.38-p.y);
    var upper: f32 = smoothstep(1.01,2.19,p.y)*(1.0-smoothstep(3.491,3.76,p.y));
    light += striation*upper*grill(q,0.091)*smoothstep(0.091,0.476,delta(q.y*0.25));
    return terra*light*mortar*wallAO*diff;
}
// A tarnished metal lobe with broad skylight, small sources and dark shop reflections.
fn alloy(p: vec3f, n: vec3f, ray: vec3f, seed: f32, ridge: f32, grate: f32) -> vec3f {
    var u: vec2f = vec2f(p.x*0.89+p.z*1.25,p.y*1.161);
    var f: vec4f = stucco(u);
    var polish: f32 = sat(0.34+0.57*uniforms.brass-0.39*f.g-0.18*grate);
    var nor: vec3f = normalize(n+vec3f(f.r-0.298,f.b-0.5,f.a-0.5)*(0.089+0.16*(1.0-polish)));
    var r: vec3f = reflect(ray,nor);
    var hue: vec3f = mix(vec3f(0.731,0.342,0.086),vec3f(0.821,0.584,0.229),seed);
    var tint: vec3f = mix(hue,vec3f(0.221,0.147,0.091),sat(f.g*0.62+grate*0.67));
    var view: f32 = sat(-dot(nor,ray));
    var fres: f32 = sq(sq(1.0-view));
    var col: vec3f = tint*(0.027+0.291*sq(f.a)+0.051*ridge)*(0.271+0.69*sat(0.47+nor.y-0.31*sign(p.x)*nor.x));
    var up: f32 = sat(r.y);
    var strip: f32 = exp(-14.1*sq(r.x+0.307*sign(p.x)))*up;
    var refRoof: f32 = 0.473+0.527*sq(cos(23.11*r.z+0.785398*p.z));
    var lit: f32 = sat(dot(r,normalize(vec3f(-0.188,0.628,-0.76))));
    var lit2: f32 = sat(dot(r,normalize(vec3f(-sign(p.x)*0.81,0.47,0.311))));
    var bounce: f32 = pow(lit,59.0)+0.81*pow(lit2,111.0);
    var shine: f32 = (strip*refRoof+sq(up)*0.076)*0.71+2.8*bounce;
    shine += 0.201*fres*(0.52+0.48*sin(19.1*r.y))+0.057*ridge;
    var band: f32 = pow(sat(dot(r,normalize(vec3f(0.49,0.11,-0.794)))),249.0);
    shine += 2.1*band+0.671*pow(sat(1.0-abs(r.y-0.353)),29.0)*sq(cos(r.z*14.31));
    col += mix(tint,vec3f(1.0,0.926,0.751),fres*0.64)*shine*polish;
    if (abs(p.x)>2.0 && p.y<3.11) {
        var incandescent: f32 = shadows(p,p.y).z;
        col += vec3f(0.981,0.381,0.069)*incandescent*(0.093+0.961*pow(sat(r.y),6.11))*uniforms.lanterns;
    }
    var reflectedSun: f32 = sunlight(p,0.073)*sat(dot(nor,vec3f(0.417,0.873,-0.217)));
    return col*(0.36+0.73*uniforms.brass)*(0.537+0.431*uniforms.lanterns+0.39*f.b+1.69*uniforms.sunbeams*reflectedSun);
}

fn finishMetal(p: vec3f, normal: vec3f, ray: vec3f, local: vec3f, seed: f32, kind: i32, dist: f32) -> vec3f {
    var n: vec3f = normal;
    var engraving: f32 = 0.0;
    var ridge: f32 = 0.0;
    var occlusion: f32 = 1.0;
    if (kind==2) {
        var wood: f32 = stucco(vec2f(p.y*5.13,p.x*0.317+p.z*0.25)).a;
        var bead: f32 = sq(sin(119.0*p.y));
        return vec3f(0.091,0.041,0.017)*(0.18+0.811*wood+0.34*bead)*(0.283+0.571*sat(n.y+0.51));
    }
    if (kind==8) {
        return vec3f(0.031,0.019,0.014)*(0.497+0.914*sq(sin(123.0*p.y)));
    }
    if (kind==3 || kind==4) {
        var w: vec2f = local.zy;
        if (kind==4) { w = local.xy; }
        var r: f32 = length(w);
        var a: f32 = atan2(w.y,w.x+0.000001);
        var phi: f32 = a*12.0;
        var star: f32 = abs(sin(phi*0.5));
        var flower: f32 = r*8.36+0.63*star;
        var teeth: f32 = abs(sin(2.0*phi));
        var grooves: f32 = sin(56.0*r+1.341*cos(phi));
        var rim: f32 = smoothstep(0.818,0.863,r);
        ridge = 0.59*sq(sin(46.0*r+0.741*star));
        engraving = 1.0-smoothstep(0.016,0.149,delta(flower));
        engraving += 0.461*(1.0-rim)*smoothstep(0.471,0.876,teeth)+0.281*abs(grooves);
        if (r>0.788) { engraving = 0.49+0.461*sin(79.0*r+0.691*teeth); }
        var bend: vec3f = vec3f(0.0,w.y,w.x);
        if (kind==4) { bend = vec3f(w,0.0); }
        var convex: f32 = 0.438*r+0.411*sin(36.13*r)+0.118*grooves;
        var face: vec3f = vec3f(sign(normal.x),0.0,0.0);
        if (kind==4) { face = vec3f(0.0,0.0,sign(normal.z)); }
        n = normalize(mix(face-bend*convex,normal,smoothstep(0.811,0.98,r)));
        occlusion = (0.73+0.27*star)*(0.821+0.179*sat(0.5+local.y));
    } else if (kind==1) {
        var angle: f32 = atan2(local.z,local.x+0.000001);
        var h: f32 = local.y;
        ridge = smoothstep(0.71,0.89,cos(21.17*h));
        engraving = 1.0-smoothstep(0.039,0.261,delta(6.72*h+0.411*sin(13.0*angle)));
        n = normalize(normal+vec3f(0.0,0.097*sin(h*39.1),0.0));
        occlusion = 0.27+0.731*smoothstep(-1.0,-0.247,h);
    }
    var col: vec3f = alloy(p,n,ray,seed,ridge,sat(engraving))*occlusion;
    if (kind>=5) {
        var az: f32 = atan2(local.z,local.x+0.000001);
        var y: f32 = local.y;
        var h: f32 = abs(y);
        var lampLight: f32 = 0.212+1.011*uniforms.lanterns;
        var light: f32 = lampLight*(0.921+0.079*sin(2.0*TAU*fract(uniforms.time)+seed*TAU));
        var holes: f32 = 0.0;
        var limit: f32 = smoothstep(0.047,0.089,h)*(1.0-smoothstep(0.731,0.807,h));
        if (kind==5) {
            var weave: f32 = cos(16.0*az)*sin(21.16*y);
            var lace: f32 = abs(weave+0.33*cos(8.0*az-11.41*y));
            var openwork: f32 = smoothstep(0.717,0.919,lace);
            holes = mix(openwork,0.164,smoothstep(7.0,21.0,dist))*limit;
            col *= (0.391+0.43*limit+0.283*sq(sin(27.41*y)));
        }
        if (kind==6) {
            var bar: f32 = delta(az*0.95492966);
            var pane: f32 = smoothstep(0.013,0.091,0.614-h)*smoothstep(0.051,0.111,0.5-bar);
            var muntin: f32 = 1.0-smoothstep(0.061,0.126,abs(bar*3.0-abs(y)*1.31));
            holes = 0.739*pane*(1.0-0.79*muntin)*(0.42+0.58*sq(cos(y*3.27)));
            if (h>0.631 && h<0.891) { holes = 0.68*smoothstep(0.41,0.73,sin(39.0*az)); }
        }
        if (kind==7) {
            var a: f32 = atan2(local.y,local.x+0.000001);
            var radius: f32 = length(local.xy);
            var seam: f32 = smoothstep(0.094,0.183,abs(sin(4.0*a)));
            holes = seam*(0.21+0.386*sq(cos(21.0*radius)))*smoothstep(0.091,0.27,radius);
        }
        var brightness: f32 = sat(0.36-0.621*dot(normal,ray));
        col += vec3f(1.637,0.817,0.23)*light*(0.021*brightness+holes)*(0.337+0.67*brightness);
    }
    if (kind==5 || kind==6) {
        var border: f32 = abs(local.y);
        var band: f32 = exp(-sq((border-0.741)*34.0))+exp(-sq((border-0.081)*49.0));
        col += vec3f(0.363,0.199,0.041)*band*uniforms.brass;
        var lens: f32 = pow(sat(-dot(normal,ray)),9.0);
        col += vec3f(0.496,0.219,0.031)*lens*uniforms.lanterns;
    }
    return col;
}

// Which piece of the stock the search met. -1 is nothing, -2 the open roof, -3
// plaster and -4 the wood under the roof.
var<private> best: i32 = -1;
fn market(eye: vec3f, rd: vec3f, limit: f32, mirror: bool, anchor: f32, advance: f32) -> vec4f {
    var depth: f32 = limit;
    best = -1;
    var normal: vec3f = vec3f(0.0);
    if (rd.y>0.001) {
        var d: f32 = (5.38-eye.y)/rd.y;
        if (d<depth) { depth = d; best = -2; }
    }
    var wall: vec4f = vault(eye,rd,depth);
    if (wall.w<depth) { normal = wall.xyz; depth = wall.w; best = -3; }
    var plinth: vec4f = trim(eye,rd,depth,sign(rd.x));
    if (eye.x*sign(rd.x)<-2.496) {
        let jamb = trim(eye,rd,plinth.w,-sign(rd.x));
        if (jamb.w<plinth.w) { plinth = jamb; }
    }
    if (plinth.w<depth) { normal = plinth.xyz; depth = plinth.w; best = -3; }
    var beam: vec4f = rafters(eye,rd,depth);
    if (beam.w<depth) { normal = beam.xyz; depth = beam.w; best = -4; }
    var axial: f32 = max(abs(rd.z),0.0000001);
    var slope: vec2f = rd.xy/axial;
    var tile: vec2i = clamp(vec2i(floor(slope*24.0))+vec2i(32,20),vec2i(0),vec2i(63,39));
    var bound: i32 = 2;
    if (mirror) { tile.y += 40; bound = 3; }
    var section: i32 = 0;
    if (rd.z<0.0) { tile.y += 80; section = 2304; }
    var groups: u32 = u32(textureLoad(listTex,tile,0).x);
    for (var g: i32 = select(0,1,uniforms.resolution.x<0.0); g<24; g++) {
        if (groups==0u) { break; }
        var on: u32 = groups&1u;
        groups = groups>>1u;
        if (on==0u) { continue; }
        var reach: f32 = 0.0;
        if (rigChanged()) { reach = 0.25; }
        var front: f32 = 4.0*f32(g/2)-wrapMod(anchor-reach,4.0)-reach-0.43;
        if (rd.z<0.0) { front = 4.0*f32(g/2)+wrapMod(anchor+reach,4.0)-reach-4.43; }
        if (front>(depth+advance)*axial) { break; }
        var masks: vec4f = textureLoad(gridTex,tile+vec2i(64*g,0),0);
        for (var c: i32 = 0; c<4; c++) {
            var bits: u32 = u32(masks[c]);
            for (var k: i32 = select(0,1,uniforms.resolution.x<0.0); k<24; k++) {
                if (bits==0u) { break; }
                var low: u32 = bits&(0u-bits);
                var j: i32 = i32(bitcast<u32>(f32(low))>>23u)-127;
                bits = bits&(bits-1u);
                var index: i32 = section+g*96+c*24+j;
                var bounds: vec4f = textureLoad(stockTex,stockCell(bound,index),0);
                if (slope.x<bounds.x || slope.x>bounds.z || slope.y<bounds.y || slope.y>bounds.w) { continue; }
                var pos: vec4f = textureLoad(stockTex,stockCell(0,index),0);
                var scale: vec4f = textureLoad(stockTex,stockCell(1,index),0);
                var r: vec3f = scale.xyz;
                var q: vec3f = eye-pos.xyz;
                var kind: i32 = i32(pos.w);
                var hit: vec4f = vec4f(0.0,0.0,0.0,91.0);
                if (kind==2 || kind==8) { hit = woodBlock(q,rd,r); }
                else if (kind==1) { hit = vessel(q,rd,r,scale.w); }
                else if (kind==3) {
                    var tilt: f32 = 0.037;
                    if (pos.y<0.61) { tilt = 0.281; }
                    tilt *= sign(pos.x);
                    var skew: vec3f = vec3f(tilt,0.0,0.0);
                    hit = oval(q-skew*q.y,rd-skew*rd.y,r);
                    if (hit.w<depth) {
                        hit.y -= hit.x*tilt;
                        hit = vec4f(normalize(hit.xyz),hit.w);
                    }
                }
                else if (kind==4) { hit = oval(q,rd,r); }
                else { hit = lampHull(q,rd,r,kind); }
                if (hit.w>0.01 && hit.w<depth) { best = index; depth = hit.w; normal = hit.xyz; }
            }
        }
    }
    return vec4f(normal,depth);
}
// What the search met: the wood of the roof, the plaster, the open roof or the wares.
fn wares(eye: vec3f, rd: vec3f, found: vec4f) -> vec3f {
    var normal: vec3f = found.xyz;
    var depth: f32 = found.w;
    var p: vec3f = eye+rd*depth;
    var col: vec3f = vec3f(0.026,0.017,0.013);
    if (best==-4) {
        var grain: f32 = stucco(vec2f(p.x*0.46+p.z*0.25,p.y*7.14)).z;
        col = vec3f(0.176,0.087,0.046)*(0.151+0.89*grain)*(0.269+0.719*abs(normal.z));
        col += vec3f(0.113,0.079,0.037)*sq(1.0-sat(-dot(normal,rd)))*grain;
    }
    if (best==-3) { col = stone(p,normal,rd,depth); }
    if (best==-2) { col = roof(p,depth); }
    if (best>=0) {
        var pos: vec4f = textureLoad(stockTex,stockCell(0,best),0);
        var scale: vec4f = textureLoad(stockTex,stockCell(1,best),0);
        var local: vec3f = (p-pos.xyz)/scale.xyz;
        col = finishMetal(p,normal,rd,local,scale.w,i32(pos.w),depth);
    }
    return col;
}

// The two random numbers of the tile at a place.
fn tileChip(p: vec3f, f: vec4f) -> vec2f {
    var xz: vec2f = p.xz+vec2f(0.0147*f.x,0.0123*f.y);
    var tile: vec2f = floor(vec2f(xz.x+xz.y,xz.y-xz.x)*6.5);
    tile = tile-vec2f(156.0)*floor(tile/156.0);
    return vec2f(hash21(vec2i(tile)),hash21(vec2i(tile+vec2f(11.0,39.0))));
}
// The ray that a tile of the floor throws back, bent by its patina and its own tilt.
fn tileBounce(rd: vec3f, p: vec3f) -> vec3f {
    var f: vec4f = stucco(p.xz);
    var chip: vec2f = tileChip(p,f);
    var lobe: vec2f = 0.0091*(chip-vec2f(0.5))+0.043*(f.zw-vec2f(0.5));
    return normalize(vec3f(rd.x+lobe.x,-rd.y+lobe.y,rd.z));
}
fn zellige(eye: vec3f, rd: vec3f, p: vec3f, bounce: vec3f, image: vec3f) -> vec3f {
    var f: vec4f = stucco(p.xz);
    var xz: vec2f = p.xz+vec2f(0.0147*f.x,0.0123*f.y);
    var q: vec2f = vec2f(xz.x+xz.y,xz.y-xz.x)*6.5;
    var chip: vec2f = tileChip(p,f);
    var a: f32 = chip.x;
    var b: f32 = chip.y;
    var edge: f32 = min(delta(q.x),delta(q.y));
    var grout: f32 = 1.0-smoothstep(0.009,0.071,edge);
    var ceramic: vec3f = mix(vec3f(0.081,0.174,0.163),vec3f(0.283,0.356,0.316),a);
    if (b>0.789) { ceramic = vec3f(0.296,0.234,0.153)*(0.639+0.361*a); }
    ceramic = mix(ceramic,vec3f(0.184,0.164,0.133),grout*0.746);
    var foot: f32 = abs(wrapMod(p.z,4.0)-2.0);
    var shadow: f32 = 1.0-smoothstep(1.361+0.211*foot,2.271,abs(p.x))*0.921;
    shadow *= shadows(p,abs(p.x)).y;
    var along: f32 = 1.0;
    if (rd.z<0.0) { along = -1.0; }
    var sunPatch: f32 = sunlight(p,0.031+0.0091*abs(p.z-eye.z))*uniforms.sunbeams;
    var light: vec3f = vec3f(0.683,0.594,0.515)*(0.71+0.53*f.a)+vec3f(11.91,9.87,7.61)*sunPatch;
    var color: vec3f = ceramic*light*shadow*(0.68+0.63*f.b-0.23*grout);
    var glint: f32 = 0.0;
    var dz: f32 = abs(p.z-eye.z);
    for (var k: i32 = 0; k<3; k++) {
        var z: f32 = 4.0*floor((p.z+min(along,0.0)*3.0)/4.0)+along*f32(k)*4.0+3.0;
        var d: vec3f = vec3f(0.0,3.54,z)-p;
        glint += pow(sat(dot(normalize(d),bounce)),74.0)*smoothstep(0.0,1.0,along*d.z)*(1.0-smoothstep(5.9,10.9,along*d.z));
    }
    var row: f32 = 4.0*floor((p.z+min(along,0.0)*2.21)/4.0);
    for (var j: i32 = 0; j<3; j++) {
        var z: f32 = row+along*4.0*f32(j)+2.21;
        var d: vec3f = vec3f(sign(p.x)*1.18,3.81,z)-p;
        glint += 0.91*pow(sat(dot(normalize(d),bounce)),131.0)*smoothstep(0.0,1.0,along*d.z)*(1.0-smoothstep(6.3,10.2,along*d.z));
    }
    var radiance: vec3f = image*(0.69+0.49*f.b)+vec3f(1.73,0.835,0.156)*glint*uniforms.lanterns;
    var fresnel: f32 = 0.209+0.593*sq(1.0+rd.y);
    return mix(color,radiance,fresnel*(0.13+0.86*uniforms.glaze)*(1.0-grout*0.86)*shadow*(1.0-smoothstep(11.3,29.0,dz)));
}
// The detailed stalls give way to a deep perspective arcade beyond them.
fn endArcade(eye: vec3f, rd: vec3f, sun: f32) -> vec3f {
    var wall: f32 = (2.64-eye.x*sign(rd.x))/max(0.0001,abs(rd.x));
    var ground: f32 = eye.y/max(-rd.y,0.0001);
    var ceiling: f32 = (5.38-eye.y)/max(rd.y,0.0001);
    var d: f32 = min(wall,min(ground,ceiling));
    var p: vec3f = eye+rd*min(128.0,d);
    var bay: f32 = abs(wrapMod(p.z,4.0)-2.0);
    var arch: f32 = length(vec2f(bay+0.354,max(0.0,p.y-2.398)))-1.711;
    var town: vec3f = vec3f(0.067,0.037,0.022)*(0.51+0.761*smoothstep(-0.23,0.061,arch));
    var lamp: f32 = exp(-sq((bay-1.09)*5.7)-sq((p.y-2.16)*6.91));
    town += vec3f(0.627,0.283,0.089)*lamp;
    if (d==ground) { town = vec3f(0.129,0.097,0.081)*(0.94+0.279*cos(3.14159*p.z)); }
    if (d==ceiling) { town = vec3f(0.193,0.153,0.106)*(1.0-0.76*smoothstep(0.31,1.21,abs(p.x))); }
    town = mix(town,vec3f(0.031,0.017,0.012),smoothstep(42.0,104.0,d));
    for (var j: i32 = 6; j>=0; j--) {
        var along: f32 = 1.0;
        if (rd.z<0.0) { along = -1.0; }
        var z: f32 = (floor(along*eye.z/8.0)+6.0+f32(j))*8.0*along;
        var t: f32 = (z-eye.z)*along/max(abs(rd.z),0.0000001);
        if (t>=d) { continue; }
        var uv: vec2f = eye.xy+rd.xy*t;
        var x: f32 = abs(uv.x);
        var radius: f32 = length(vec2f(x+0.429,max(uv.y-1.798,0.0)));
        var facade: vec3f = vec3f(0.116,0.061,0.033)*(0.39+0.51*smoothstep(2.11,2.36,radius));
        var lampD: f32 = length(vec2f(x-2.071,uv.y-2.07));
        facade += vec3f(1.31,0.639,0.206)*(0.217*exp(-4.1*lampD)+1.0-smoothstep(0.067,0.161,lampD));
        town = mix(town,facade,smoothstep(2.029,2.091,radius)*smoothstep(42.0,51.0,t)*(1.0-smoothstep(78.0,88.0,t)));
    }
    return town+sun*vec3f(0.99,1.07,1.19);
}
// Stratify within the slab of air crossed by light from the roof.
// Shadow frequencies beyond a step footprint converge on the open area.
fn shafts(eye: vec3f, rd: vec3f, col: vec3f, depth: f32, jitter: f32) -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var x0: f32 = eye.x+(5.38-eye.y)*0.458;
    var xSlope: f32 = rd.x-0.458*rd.y;
    var start: f32 = 0.0;
    var last: f32 = min(27.0,depth);
    if (abs(xSlope)>0.0001) {
        var t0: f32 = (-0.86-x0)/xSlope;
        var t1: f32 = (0.86-x0)/xSlope;
        start = max(0.0,min(t0,t1));
        last = min(last,max(t0,t1));
    }
    var energy: f32 = 0.0;
    if (last>start) {
        var ds: f32 = (last-start)/32.0;
        var aa: f32 = 0.023+0.061*ds;
        var blur: f32 = smoothstep(0.083,0.561,ds*abs(rd.z));
        for (var j: i32 = 0; j<32; j++) {
            var d: f32 = start+(f32(j)+jitter)*ds;
            var p: vec3f = eye+rd*d;
            var x: f32 = p.x+(5.38-p.y)*0.458;
            var z: f32 = p.z-(5.38-p.y)*0.231;
            var sheet: f32 = 0.41+0.59*sq(sin(2.513*p.y+2.35619449*z+t*2.0+sin(7.17*x-t)));
            var bay: f32 = sq(0.5+0.5*cos(0.78539816*z-1.31));
            var mask: f32 = mix(smoothstep(0.066,0.19,delta(0.75*z)),0.77,blur);
            var strips: f32 = 0.061+0.961*smoothstep(0.369-aa,0.369+aa,delta(x*3.11));
            var shaft: f32 = (0.067+0.933*bay)*mask*strips*(1.0-smoothstep(0.71,0.859,abs(x)));
            var limit: f32 = smoothstep(0.0,0.67,p.y)*(1.0-smoothstep(4.41,5.38,p.y));
            energy += shaft*sheet*ds*limit*(1.0-smoothstep(17.0,27.0,d));
        }
    }
    var fog: f32 = 1.0-exp(-depth*(0.0053+0.016*uniforms.incense));
    var haze: vec3f = mix(vec3f(0.143,0.113,0.119),vec3f(0.061,0.042,0.032),smoothstep(16.0,41.0,depth));
    var base: vec3f = mix(col,haze,fog);
    var dir: f32 = smoothstep(-0.719,-0.051,rd.x);
    var sun: f32 = energy*(0.08+0.371*uniforms.incense)*uniforms.sunbeams*(0.089+0.54*dir);
    base += vec3f(0.991,1.074,1.19)*sun;
    if (depth>32.0) { base = mix(base,endArcade(eye,rd,sun),smoothstep(32.0,42.0,depth)); }
    return base;
}
// World-space illuminated motes drift with the smoke. Coarser flecks
// are brighter in the nearest shafts, then disappear into the haze.
fn motes(eye: vec3f, rd: vec3f, depth: f32) -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var sum: f32 = 0.0;
    for (var j: i32 = 0; j<9; j++) {
        var along: f32 = 1.0;
        if (rd.z<0.0) { along = -1.0; }
        var k: f32 = floor(eye.z/1.5)+along*f32(j);
        var z: f32 = (k+0.5)*1.5;
        var d: f32 = (z-eye.z)*along/max(abs(rd.z),0.0000001);
        if (d>depth || d<=0.33) { continue; }
        var p: vec3f = eye+d*rd;
        var x: f32 = p.x+(5.38-p.y)*0.458;
        if (abs(x)>1.41) { continue; }
        var seed: f32 = wrapMod(k,16.0);
        var drift: vec2f = vec2f(0.391*sin(t+seed),0.291*cos(2.0*t-3.11*seed));
        var u: vec2f = 2.79*p.xy+drift+vec2f(seed*169.0);
        var i: vec2f = floor(u);
        var a: f32 = hash21(vec2i(i));
        var r: vec2f = fract(u)-vec2f(0.5)-(vec2f(a,hash21(vec2i(i+vec2f(13.0))))-vec2f(0.5))*0.751;
        r += vec2f(0.046*cos(t+21.0*a),0.096*sin(t*2.0+79.4*a));
        var glow: f32 = 1.0-smoothstep(0.391,1.41,abs(x));
        var radius: f32 = 0.0033+0.00179*d+0.012*sq(a);
        var fall: f32 = smoothstep(0.33,1.27,d)*(1.0-smoothstep(8.61,12.0,d))*smoothstep(0.0,0.17,depth-d);
        sum += exp(-dot(r,r)/sq(radius))*fall*glow*sq(a)*(0.51+0.49*cos(3.0*t+a*23.481));
    }
    return vec3f(1.91,1.641,1.137)*sum*uniforms.sunbeams*uniforms.incense;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = walkEye();
    var fwd: vec3f = normalize(vec3f(-0.75*eye.x,3.226+(uniforms.altitude-0.5)*0.25-eye.y,18.0));
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    // Build the view and its mirror from one point in the aisle.
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.8);
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    var plane: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var rd: vec3f = normalize(fwd*0.901+right*plane.x+up*plane.y);
    if (rigChanged()) {
        rd = rigDirection(normalize(fwd*0.901+rigFov()*(right*plane.x+up*plane.y)),right,up,fwd);
    }
    // The stock atlas projects from the camera. Move the start of
    // each visible segment independently, keeping those projections.
    let anchor: f32 = eye.z;
    var advance: f32 = 0.0;
    if (rigChanged() && !indoors(eye)) {
        let inv: vec2f = (2.0*step(vec2f(0.0),rd.xy)-vec2f(1.0))/max(abs(rd.xy),vec2f(0.0000001));
        let first: vec2f = (vec2f(-2.64,0.0)-eye.xy)*inv;
        let last: vec2f = (vec2f(2.64,5.38)-eye.xy)*inv;
        let nearT: vec2f = min(first,last);
        let farT: vec2f = max(first,last);
        advance = max(0.0,max(nearT.x,nearT.y));
        if (advance>=min(farT.x,farT.y)) { advance = 1.0e7; }
        advance = shopEntry(eye,rd,inv,advance)+0.0002;
        if (advance>=1.0e7 || !indoors(eye+rd*advance)) { return vec4f(0.010,0.005,0.002,1.0); }
        eye = eye+rd*advance;
    }
    var floorT: f32 = eye.y/max(-rd.y,0.0001);
    if (advance>0.0 && rd.y>=0.0) { floorT = 43.0; }
    // First the view, then from the floor what its tiles mirror. One call searches
    // both, and one shades what is seen last. Direct3D would write out a loop whose
    // length it knows.
    var start: vec3f = eye;
    var way: vec3f = rd;
    var found: vec4f = vec4f(0.0);
    var limit: f32 = min(floorT,42.0);
    var depth: f32 = 0.0;
    var tiled: bool = false;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1) {
            tiled = floorT<=depth;
            if (!tiled) { break; }
            start = vec3f(eye.x,-eye.y,eye.z);
            way = tileBounce(rd,eye+rd*floorT);
            limit = 34.0;
        }
        found = market(start,way,limit,i==1,anchor,advance);
        if (i==0) { depth = found.w; }
    }
    var color: vec3f = wares(start,way,found);
    if (tiled) { color = zellige(eye,rd,eye+rd*floorT,way,color); }
    return vec4f(motes(eye,rd,depth)+shafts(eye,rd,color,depth,hash21(vec2i(floor(uv*uniforms.resolution)))),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
