// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    stroll: f32,
    altitude: f32,
    lanterns: f32,
    cobalt: f32,
    wetness: f32,
    twilight: f32,
    foliage: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var limeSampler: sampler;
@group(0) @binding(2) var limeTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn hash21(p: vec2i) -> f32 {
    var a: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    a = (a^(a>>16u))*2246822519u;
    a = (a^(a>>13u))*3266489917u;
    return f32(a^(a>>16u))*2.32830643654e-10;
}

fn chalk(st: vec2f) -> vec4f {
    let q = fract(st)*768.0-vec2f(0.5);
    let cell = vec2i(floor(q));
    let i = select(cell,vec2i(767),cell<vec2i(0));
    let j = select(cell+vec2i(1),vec2i(0),cell>=vec2i(767));
    let f = fract(q);
    let a = mix(textureLoad(limeTex,i,0),textureLoad(limeTex,vec2i(j.x,i.y),0),f.x);
    let b = mix(textureLoad(limeTex,vec2i(i.x,j.y),0),textureLoad(limeTex,j,0),f.x);
    return mix(a,b,f.y);
}

fn cyclic(k: f32) -> f32 { return k-6.0*floor(k/6.0); }
fn center(z: f32) -> f32 {
    var u: f32 = z*TAU/24.0;
    return -1.689*sin(u+1.37)+0.181*cos(2.0*u+0.311);
}
// Ground drops continuously. Building floors, thresholds and window lintels stay level.
fn grade(z: f32) -> f32 { return -0.083*z; }
fn camera() -> vec3f {
    var z: f32 = 24.0*fract(uniforms.travel)-1.12;
    var t: f32 = fract(uniforms.time)*TAU;
    return vec3f(center(z)+0.69*(uniforms.stroll-0.5)+0.043*sin(t),grade(z)+1.46+0.62*(uniforms.altitude-0.5)+0.021*sin(t*4.0),z);
}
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

fn direction(uv: vec2f, eye: vec3f) -> vec3f {
    var q: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.32,uniforms.resolution.y);
    var f: vec3f = normalize(vec3f((center(eye.z+6.93)-eye.x)*0.133,0.031+0.011*sin(fract(uniforms.time)*TAU),1.0));
    var r: vec3f = normalize(vec3f(f.z,0.0,-f.x));
    var ray: vec3f = 0.84*f+r*q.x+cross(f,r)*q.y;
    return normalize(vec3f(ray.xy,max(0.07,ray.z)));
}
fn sideFor(k: f32) -> f32 { return -1.0+2.0*(k-2.0*floor(k*0.5)); }
fn endX(k: f32, side: f32) -> f32 {
    var i: f32 = cyclic(k);
    return center(4.0*i)+side*(1.497+0.431*hash21(vec2i(vec2f(i+1.0,side))));
}
// Each block has a slightly different setback and an oblique local frame.
fn blockAt(k: f32, side: f32) -> vec4f {
    var start: f32 = endX(k,side);
    var stop: f32 = endX(k+1.0,side);
    var h: f32 = hash21(vec2i(vec2f(cyclic(k)+3.0,side+4.0)));
    return vec4f(0.5*(start+stop)+side*0.31*(h-0.5),(stop-start)*0.25,4.0*k+2.0,4.47+2.71*h);
}
fn localPoint(p: vec3f, slab: vec4f, side: f32) -> vec3f {
    var w: f32 = p.z-slab.z;
    return vec3f(side*(slab.x+slab.y*w-p.x),p.y-grade(slab.z),w);
}
fn localDir(ray: vec3f, slab: vec4f, side: f32) -> vec3f {
    return vec3f(side*(slab.y*ray.z-ray.x),ray.y,ray.z);
}
fn doorZ(i: f32, side: f32) -> f32 {
    return (0.159+0.351*hash21(vec2i(vec2f(i+5.0,side))))*side*sideFor(i);
}
fn starAt(k: f32) -> vec3f {
    var i: f32 = cyclic(k);
    var side: f32 = sideFor(i);
    var z: f32 = 4.0*k+3.29;
    var dx: f32 = side*(0.241+0.239*hash21(vec2i(vec2f(i,18.0))));
    var swing: f32 = 0.023*sin(fract(uniforms.time)*TAU+i*1.51);
    return vec3f(center(z)+dx+swing,grade(z)+3.22+0.19*sin(i*1.9),z);
}
fn lightGold() -> vec3f { return vec3f(1.0,0.548,0.189)*(0.217+uniforms.lanterns*1.29); }
fn skylight() -> vec3f { return vec3f(0.257,0.371,0.659)*(0.37+0.89*uniforms.twilight); }


fn bounce(p: vec3f, n: vec3f) -> vec3f {
    var c: vec3f = skylight()*(0.36+0.53*sat(n.y+0.27)+0.51*smoothstep(1.93,5.2,p.y-grade(p.z)));
    var k0: f32 = floor((p.z-1.29)*0.25);
    for (var j: i32 = -1;j<=1;j++) {
        var k: f32 = k0+f32(j);
        var v: vec3f = starAt(k)-p;
        var power: f32 = (1.0-smoothstep(3.62,5.91,abs(v.z)))/(0.36+dot(v,v));
        var l: vec3f = normalize(v);
        var polar: vec2f = vec2f(l.z,l.y);
        var radius: f32 = length(polar);
        var petals: f32 = cos(8.0*atan2(polar.y,polar.x+0.00001)+0.411*cyclic(k));
        var rib: f32 = sin(radius*31.7+petals*2.1);
        var bias: f32 = (0.5+0.5*petals)*rib;
        var gobo: f32 = 0.259+0.74*smoothstep(-0.391,0.67,bias);
        var flick: f32 = 0.94+0.06*sin(fract(uniforms.time)*2.0*TAU+cyclic(k)*2.1);
        c += lightGold()*(2.93*flick*gobo*power*(0.14+0.86*sat(dot(n,l))));
    }
    return c;
}
fn sky(ray: vec3f) -> vec3f {
    var uv: vec2f = ray.xz/(0.24+max(ray.y,0.0)*0.86);
    var t: f32 = TAU*fract(uniforms.time);
    var a: vec4f = chalk(uv*0.127+vec2f(sin(t),cos(t))*0.061);
    var b: vec4f = chalk(uv*0.411+vec2f(0.21*a.x));
    var m: f32 = smoothstep(0.31,0.741,0.73*a.x+0.27*b.x);
    return skylight()*mix(vec3f(0.177,0.341,0.769),vec3f(0.73,0.87,1.11),m);
}
fn arch(p: vec2f) -> f32 {
    var a: vec2f = vec2f(abs(p.x),p.y-1.817);
    var z: f32 = length(vec2f(a.x+0.069,max(a.y,0.0)))-0.667;
    return z+0.043*(1.0-smoothstep(-0.262,-0.011,a.y));
}
fn rect(p: vec2f, size: vec2f) -> f32 {
    var d: vec2f = abs(p)-size;
    return max(d.x,d.y);
}
fn cell(x: f32) -> f32 { return abs(fract(x+0.5)-0.5); }
fn outward(n: vec3f, side: f32, slope: f32) -> vec3f {
    return normalize(vec3f(-side*n.x,n.y,n.z+slope*side*n.x));
}
fn plaster(q: vec3f, a: vec4f, b: vec4f, seed: f32) -> vec3f {
    var band: f32 = 1.49+(a.x-0.5)*0.57+(a.w-0.5)*0.061+seed*0.35;
    var dado: f32 = 1.0-smoothstep(band-0.047,band+0.031,q.y);
    var weather: f32 = a.x*0.79+a.y*0.111+b.x*0.109+0.021*b.z;
    var peel: f32 = smoothstep(0.651,0.673,weather);
    var lip: f32 = smoothstep(0.637,0.65,weather)*(1.0-peel);
    var damp: f32 = (1.0-smoothstep(0.0,0.561,q.y+q.z*0.083-0.191*a.x));
    var indigo: vec3f = vec3f(0.131,0.211,0.309);
    var powder: vec3f = vec3f(0.227,0.307,0.411);
    var chalky: vec3f = vec3f(0.423,0.439,0.479);
    var upper: f32 = smoothstep(0.813,4.371,q.y)*(0.251+0.431*a.x)+0.321*seed;
    var wall: vec3f = mix(mix(powder,chalky,upper),indigo,dado*(0.91+0.09*a.w));
    wall = mix(vec3f(dot(wall,vec3f(0.29,0.57,0.14))),wall,0.21+uniforms.cobalt*1.041);
    wall = mix(wall,vec3f(0.301,0.231,0.163),0.913*peel);
    wall *= (0.471+0.371*a.y+0.251*b.y+0.381*a.z+0.117*a.w)*(1.0-lip*0.47);
    return wall*(1.0-0.631*damp);
}


fn cedar(u: vec2f, a: vec4f, seed: f32) -> vec3f {
    var plank: f32 = floor((u.x+0.59)*10.0);
    var gap: f32 = cell((u.x+0.59)*10.0);
    var v: vec2f = vec2f(u.x, u.y-0.141);
    var joint: vec2f = vec2f(abs(v.x)-0.259,fract(v.y/0.61)*0.61-0.305);
    var coff: f32 = rect(joint,vec2f(0.171,0.207));
    var bevel: f32 = bell((coff+0.017)*83.0)-0.731*bell((coff-0.015)*133.0);
    var pin: f32 = length(vec2f(cell((v.x+0.019)/0.117)*0.117,abs(joint.y)-0.261));
    var iron: f32 = 1.0-smoothstep(0.008,0.016,pin);
    var grain: f32 = chalk(vec2f(2.71*u.x+0.011*a.x,u.y*0.039)).w;
    var wood: vec3f = mix(vec3f(0.101,0.041,0.017),vec3f(0.307,0.128,0.039),hash21(vec2i(vec2f(plank,19.0*seed))));
    wood *= (0.41+0.57*grain+0.31*a.z+0.137*a.x)*(0.31+0.691*smoothstep(0.0,0.063,gap));
    wood *= (1.0+bevel*0.71)*(1.0-0.371*bell(u.x*191.0));
    var rivet: f32 = bell((pin-0.007)*267.0);
    var outColor: vec3f = mix(wood,vec3f(0.023,0.017,0.011)+vec3f(0.29,0.191,0.079)*rivet,iron);
    if (u.y>1.841) {
        var bars: f32 = min(cell((u.x+u.y)*9.31),cell((u.x-u.y)*9.31));
        outColor = vec3f(0.009,0.0071,0.005)*(0.73+4.31*bell(bars*7.1));
    }
    return outColor;
}
// Slab crossings return the face axis as a signed index for bevel shading.
fn boxRay(o: vec3f, inv: vec3f, size: vec3f) -> vec3f {
    var s: vec3f = -o*inv;
    var d: vec3f = abs(inv)*size;
    var a: vec3f = s-d;
    var b: vec3f = s+d;
    var enter: f32 = max(a.x,max(a.y,a.z));
    var leave: f32 = min(b.x,min(b.y,b.z));
    var axis: f32 = -sign(inv.x);
    if (a.y>a.x) { axis = -2.0*sign(inv.y); }
    if (a.z>max(a.x,a.y)) { axis = -3.0*sign(inv.z); }
    return vec3f(enter,leave,axis);
}
fn faceNormal(face: f32) -> vec3f {
    var n: vec3f = vec3f(sign(face),0.0,0.0);
    if (abs(face)==2.0) { n = vec3f(0.0,sign(face),0.0); }
    if (abs(face)==3.0) { n = vec3f(0.0,0.0,sign(face)); }
    return n;
}
fn solid(hit: vec3f, o: vec3f, inv: vec3f, c: vec3f, size: vec3f, material: f32) -> vec3f {
    var t: vec3f = boxRay(o-c,inv,size);
    if (t.x>0.012 && t.x<t.y && t.x<hit.x) { return vec3f(t.x,material,t.z); }
    return hit;
}
fn windowCut(p: vec2f, u: f32) -> f32 {
    var v: vec2f = vec2f(abs(p.x)-1.09,p.y-u);
    return rect(v,vec2f(0.321,0.497));
}
fn aperture(p: vec2f, dz: f32, h: f32) -> f32 {
    var door: f32 = arch(vec2f(p.x-dz,p.y));
    var grille: f32 = windowCut(p,h);
    var low: f32 = rect(vec2f(p.x+sign(dz)*1.247,p.y-1.893),vec2f(0.267,0.381));
    return min(door,min(low,grille));
}


// A row of half-round tiles pitched toward the street. Intersect in
// the roof frame so the edge and its hollow underside both silhouette.
fn hood(hit: vec3f, o: vec3f, d: vec3f, inv: vec3f, c: vec3f, width: f32, overhang: f32) -> vec3f {
    var q: vec3f = o-c;
    var r: vec3f = vec3f(q.x,q.y+0.31*q.x,q.z);
    var v: vec3f = vec3f(d.x,d.y+0.31*d.x,d.z);
    var ri: vec3f = vec3f(inv.x,(2.0*step(0.0,v.y)-1.0)/max(0.000001,abs(v.y)),inv.z);
    var clip: vec3f = boxRay(r,ri,vec3f(overhang,0.074,width));
    if (clip.x>=clip.y || clip.y<=0.011 || clip.x>=hit.x) { return hit; }
    var m: vec3f = solid(hit,r,ri,vec3f(-0.039,-0.041,0.0),vec3f(overhang-0.04,0.019,width),6.0);
    var a: f32 = max(0.011,clip.x);
    for (var j: i32 = 0;j<23;j++) {
        if (a>min(m.x,clip.y)) { break; }
        var p: vec3f = r+a*v;
        var z: f32 = cell(p.z/0.137)*0.137;
        var e: f32 = abs(length(vec2f(z,p.y+0.013))-0.061)-0.009;
        e = max(e,-p.y-0.023);
        if (e<0.0011) { return vec3f(a,8.0,1.0); }
        a += 0.813*e;
    }
    return m;
}

fn lattice(hit: vec3f, o: vec3f, d: vec3f, inv: vec3f, pivot: vec2f, size: vec2f) -> vec3f {
    var u: vec3f = o-vec3f(0.037,pivot.y,pivot.x);
    var b: vec3f = boxRay(u,inv,vec3f(0.041,size.y+0.033,size.x+0.019));
    var cap: f32 = min(b.y,hit.x);
    if (b.x>=cap || b.x<0.01) { return hit; }
    var t: f32 = b.x;
    for (var j: i32 = 0;j<19;j++) {
        if (t>cap) { break; }
        var p: vec3f = u+t*d;
        var bar: f32 = cell(p.z*11.27)/11.27;
        var brace: f32 = cell((p.y-0.031)*3.51)/3.51;
        var v: f32 = length(vec2f(p.x,bar))-0.009;
        var w: f32 = length(vec2f(p.x-0.015,brace))-0.012;
        var edge: vec2f = abs(abs(p.zy)-size);
        var frame: f32 = max(abs(p.x),min(edge.x,edge.y))-0.017;
        var rhomb: f32 = abs(abs(p.y)+abs(p.z)*0.71-0.261);
        var scroll: f32 = length(vec2f(p.x-0.011,rhomb*0.77))-0.009;
        var dist: f32 = min(min(frame,scroll),min(v,w));
        if (dist<0.00071) { return vec3f(t,9.0,1.0); }
        t += dist*0.67;
    }
    return hit;
}
fn basketIron(hit: vec3f, o: vec3f, d: vec3f, inv: vec3f, dz: f32) -> vec3f {
    var p: vec3f = o-vec3f(0.236,1.612,-sign(dz)*1.247);
    var test: vec3f = boxRay(p-vec3f(0.0,-0.15,0.0),inv,vec3f(0.431,0.417,0.211));
    var t: f32 = max(test.x,0.013);
    for (var j: i32 = 0;j<24;j++) {
        if (t>=min(test.y,hit.x)) { break; }
        var r: vec3f = p+t*d;
        var hoop: f32 = length(vec2f(length(r.xz)-0.119,r.y+0.189))-0.013;
        var strut: f32 = length(vec2f(r.y+0.433,max(abs(r.z)-0.131,0.0)));
        var arm: f32 = max(max(strut-0.021,r.x-0.139),-r.x-0.273);
        var brace: f32 = max(abs(length(vec2f(r.x+0.21,r.y+0.247))-0.179)-0.011,abs(abs(r.z)-0.069)-0.013);
        var back: f32 = max(abs(r.x+0.222)-0.023,max(abs(r.z)-0.099,abs(r.y+0.257)-0.237));
        var a: f32 = min(arm,min(back,min(hoop,brace)));
        if (a<0.0011) { return vec3f(t,9.0,1.0); }
        t += a*0.671;
    }
    return hit;
}

fn shelter(o: vec3f, d: vec3f, inv: vec3f, hit0: vec3f, dz: f32, h: f32, roof: f32, basket: f32) -> vec3f {
    var hit: vec3f = hit0;
    // Cast through the portal and shutter recesses. A crossing on an interior
    // jamb is found between the outer face and the back of the reveal.
    var face: vec3f = boxRay(o-vec3f(-0.729,roof*0.5-0.211,0.0),inv,vec3f(0.729,roof*0.5+0.211,2.0));
    var trim: vec3f = boxRay(o-vec3f(0.069,1.253,dz),inv,vec3f(0.071,1.389,0.803));
    var front: f32 = face.x;
    var axis: f32 = face.z;
    if (trim.x<front && trim.x<trim.y && trim.x>0.0) {
        front = trim.x;
        axis = trim.z;
    }
    if (front>0.0 && front<hit.x && (front<face.y || front==trim.x)) {
        var p: vec3f = o+d*front;
        var cut: f32 = aperture(p.zy,dz,h);
        // Doors and windows open to the lane, not through the back wall.
        if (p.x<-0.24) { cut = 1.0; }
        if (cut>=0.0) {
            hit = vec3f(front,1.0,axis);
        } else if (d.x < -0.00001) {
            var depth: f32 = -0.163;
            var mat: f32 = 3.0;
            if (arch(vec2f(p.z-dz,p.y))<0.0) {
                depth = -0.229;
                mat = 2.0;
            }
            var end: f32 = (depth-o.x)*inv.x;
            var r: vec3f = o+d*end;
            if (aperture(r.zy,dz,h)<0.0 && abs(p.z-r.z)<1.19) {
                if (end<hit.x) { hit = vec3f(end,mat,1.0); }
            } else {
                var a: f32 = front;
                var b: f32 = end;
                for (var j: i32 = 0;j<9;j++) {
                    var mid: f32 = 0.5*(a+b);
                    if (aperture(o.zy+mid*d.zy,dz,h)<0.0) { a=mid; }
                    else { b=mid; }
                }
                if (b<hit.x) { hit = vec3f(b,4.0,axis); }
            }
        }
    }
    hit = solid(hit,o,inv,vec3f(0.023,-0.019+grade(dz),dz),vec3f(0.271,0.119,0.711),5.0);
    if (basket>0.0) { hit = hood(hit,o,d,inv,vec3f(0.241,2.734,dz),0.891,0.243); }
    hit = solid(hit,o,inv,vec3f(0.117,2.641,dz),vec3f(0.159,0.078,0.843),7.0);
    for (var j: i32 = -1;j<=1;j+=2) {
        var s: f32 = f32(j);
        hit = solid(hit,o,inv,vec3f(0.144,1.747,dz+s*0.705),vec3f(0.037,0.049,0.141),7.0);
        hit = solid(hit,o,inv,vec3f(0.127,2.491,dz+s*0.711),vec3f(0.163,0.097,0.059),7.0);
        hit = solid(hit,o,inv,vec3f(0.091,2.347,dz+s*0.711),vec3f(0.111,0.069,0.049),7.0);
        hit = lattice(hit,o,d,inv,vec2f(s*1.09,h),vec2f(0.321,0.497));
        hit = solid(hit,o,inv,vec3f(0.071,h-0.541,s*1.09),vec3f(0.119,0.051,0.41),7.0);
        hit = hood(hit,o,d,inv,vec3f(0.171,h+0.593,s*1.09),0.479,0.189);
    }
    hit = solid(hit,o,inv,vec3f(0.08,1.458,-sign(dz)*1.247),vec3f(0.151,0.061,0.367),7.0);
    hit = solid(hit,o,inv,vec3f(0.051,roof-0.071,0.0),vec3f(0.097,0.071,2.0),7.0);
    hit = lattice(hit,o,d,inv,vec2f(-sign(dz)*1.247,1.893),vec2f(0.267,0.381));
    if (basket>0.0) { hit=basketIron(hit,o,d,inv,dz); }
    return hit;
}

fn masonry(p: vec3f, q: vec3f, slab: vec4f, side: f32, dz: f32, h: f32, hit: vec3f, seed: f32) -> vec3f {
    var mat: f32 = hit.y;
    var n: vec3f = faceNormal(hit.z);
    var u: vec2f = vec2f(q.z-dz,q.y);
    var portal: f32 = arch(u);
    if (mat==4.0) {
        var a: vec2f = q.zy;
        var m: f32 = aperture(a,dz,h);
        n = normalize(vec3f(0.00003,m-aperture(a+vec2f(0.0,0.009),dz,h),m-aperture(a+vec2f(0.009,0.0),dz,h)));
    }
    var uv: vec2f = vec2f(q.z+seed*7.1+q.x,q.y+0.331*q.x);
    if (n.y>0.5 && q.y>slab.w-0.5) { uv = vec2f(q.z+seed*7.1,q.x); }
    var a: vec4f = chalk(uv*0.233);
    var b: vec4f = chalk(uv*1.47);
    var base: vec3f = plaster(q,a,b,seed);
    var occl: f32 = 0.71+0.29*smoothstep(0.011,0.331,q.y+q.z*0.083);
    var drip: f32 = sat((a.w*0.39+a.x)*0.91);
    var margin: f32 = rect(vec2f(u.x,q.y-1.192),vec2f(0.809,1.443));
    var wet: f32 = bell((q.y-0.317)*3.0)*uniforms.wetness;
    var wear: f32 = sat(0.5+0.781*(a.y-0.5)+0.371*(b.x-0.5));
    if (mat==1.0 || mat==7.0) {
        var rim: f32 = bell((portal-0.063)*97.0)+bell((abs(u.x)-0.739)*111.0);
        if (q.x>0.1 && margin<0.013) {
            base *= 0.771+0.33*wear+0.37*rim;
            base *= 1.0-0.617*bell((portal-0.081)*147.0);
        } else {
            occl *= 1.0-0.417*bell(max(0.0,margin)*11.7);
        }
        var beneath: f32 = max(0.0,2.63-q.y);
        if (q.y<2.64 && abs(u.x)<0.92) { occl *= 1.0-0.77*bell(beneath*6.31); }
        var nearWin: f32 = windowCut(q.zy,h);
        if (q.x<-0.24) { nearWin = 1.0; }
        occl *= 0.49+0.51*smoothstep(0.0,0.177,nearWin);
        var pipe: f32 = abs(q.z+1.771+0.063*smoothstep(2.27,2.51,q.y)+0.004*a.x);
        var conduit: f32 = abs(q.y-3.081+0.097*sq(q.z*0.5)+0.013*sin(7.17*q.z));
        var line: f32 = min(pipe,conduit*2.19);
        var aa: f32 = 0.001*hit.x;
        var dark: f32 = 1.0-smoothstep(0.008,0.016+aa,line);
        var patina: f32 = smoothstep(0.067,0.121,abs(cell(q.y*1.41)));
        base = mix(base,vec3f(0.029,0.017,0.013)*(0.83+0.71*bell((pipe-0.011)*331.0)),dark*(0.671+0.329*patina));
        base *= 1.0-0.521*bell((line-0.021)*47.0);
        var plaque: f32 = rect(vec2f(q.z+sign(dz)*1.117,q.y-0.811),vec2f(0.281,0.177));
        if (plaque<0.0) {
            base = mix(base,vec3f(0.021,0.081,0.111)*(0.511+0.71*wear),0.617);
            base *= 1.0+0.31*bell((plaque+0.021)*133.0)-0.39*bell(plaque*137.0);
        }
    }
    if (mat==2.0) {
        base = cedar(u,a,seed);
        occl *= (0.21+0.79*smoothstep(0.0,0.279,-portal))*(1.0-0.411*smoothstep(1.49,2.19,u.y));
        var ring: vec2f = vec2f(abs(u.x)-0.211,u.y-1.127);
        var r: f32 = abs(length(ring)-0.076);
        base = mix(base,vec3f(0.433,0.217,0.093)*(0.571+0.531*sign(ring.y)),1.0-smoothstep(0.009,0.014,r));
        base *= 1.0-0.59*bell((r-0.023)*93.0);
    }
    if (mat==3.0) {
        var slat: f32 = fract(q.y*12.1+0.03*b.x);
        var centerSeam: f32 = cell((q.z+1.09)*0.918);
        var shadow: f32 = 1.0-0.417*bell(cell((q.z-0.09)*11.27)*6.71);
        base = mix(vec3f(0.061,0.037,0.021),vec3f(0.027,0.057,0.101),seed);
        base *= shadow*(0.43+0.797*slat)*(0.31+0.69*smoothstep(0.0,0.021,centerSeam));
        occl *= 0.63+0.37*wear;
    }
    if (mat==9.0) {
        var shine: f32 = bell(cell(q.z*11.27-0.057)*13.071);
        return vec3f(0.013,0.009,0.006)*(0.57+0.671*a.y)+0.036*shine*bounce(p,vec3f(-side,0.0,0.0));
    }
    if (mat==4.0) { occl *= 0.27+0.58*smoothstep(-0.171,0.167,q.x); }
    if (mat==5.0) { base = vec3f(0.271,0.173,0.117)*(0.171+1.13*a.z+0.259*wear)*(0.31+0.69*smoothstep(0.01,0.043,cell(q.z*4.17))); }
    if (mat==6.0 || mat==8.0) {
        var hinge: f32 = dz;
        if (q.y>3.0) { hinge=sign(q.z)*1.09; }
        var v: f32 = fract((q.z-hinge)/0.137+0.5)-0.5;
        var crown: f32 = sqrt(max(0.0,1.0-4.0*sq(v)));
        base = mix(vec3f(0.117,0.053,0.031),vec3f(0.357,0.167,0.071),0.71*a.x+0.29*seed);
        base *= (0.31+0.67*crown)*(0.53+0.93*b.y);
        if (mat==8.0) {
            var front: f32 = 0.484;
            if (q.y>3.0) { front=0.36; }
            n = normalize(vec3f(0.29+0.71*step(front-0.002,q.x),crown,v*2.0));
        } else { occl*=0.59; }
    }
    if (mat==1.0 || mat==4.0 || mat==7.0) {
        var holes: f32 = smoothstep(0.63,0.713,0.54*b.x+0.46*b.z);
        var lip: f32 = max(0.0,0.039-abs(a.x*0.79+a.y*0.111+b.x*0.109+0.021*b.z-0.648));
        var crack: f32 = 0.71+0.29*smoothstep(0.0,0.017,abs(0.634*a.x+0.267*b.x+0.11*a.y-0.647));
        base *= (1.0-0.59*holes)*crack;
        n = normalize(n+lip*vec3f(0.57,27.3*(b.y-0.5),39.1*(a.y-0.5)));
        if (mat==1.0 && q.x<0.111) {
            var shadow: f32 = smoothstep(0.0,0.39,2.739-q.y)*(1.0-smoothstep(0.19,0.81,2.739-q.y));
            occl *= 1.0-0.319*shadow*(1.0-smoothstep(0.73,1.31,abs(u.x)));
        }
    }
    var bump: vec3f = vec3f(b.x-0.5,a.y+0.53*b.z-0.765,b.y+0.33*a.w-0.665);
    n = outward(normalize(n+(0.67-0.43*smoothstep(3.0,13.0,hit.x))*bump),side,slab.y);
    return base*occl*bounce(p,n)*(1.0-0.331*wet);
}

fn potBase(i: f32, side: f32) -> vec2f {
    var dz: f32 = doorZ(i,side);
    return vec2f(0.391,dz+0.999*sign(dz));
}
fn jar(p: vec3f) -> vec3f {
    var r: f32 = length(p.xz);
    var rim: f32 = length(vec2f(r-0.181,p.y-0.499))-0.031;
    var body: f32 = r-(0.16+0.091*bell((p.y-0.229)*6.117));
    var foot: f32 = r-0.161;
    var h: f32 = min(max(body,max(-p.y,p.y-0.487)),max(foot,max(p.y-0.057,-p.y-0.051)));
    return vec3f(min(h,rim),body,rim);
}
fn fern(o: vec3f, d: vec3f, cap: f32, seed: f32) -> vec4f {
    var best: f32 = cap;
    var leaves: vec3f = vec3f(0.0);
    var t: f32 = TAU*fract(uniforms.time);
    for (var j: i32 = 0;j<22;j++) {
        var i: f32 = f32(j);
        var a: f32 = i*2.39996+seed*27.0+0.041*sin(t+17.0*seed+i);
        var root: vec2f = vec2f(cos(a),sin(a));
        var across: vec2f = vec2f(-root.y,root.x);
        var tilt: f32 = f32((281*j+i32(round(1000.0*seed))+1000)%1000)*0.001;
        var reach: f32 = (0.491-0.241*tilt)*(0.79+0.34*uniforms.foliage);
        var rise: f32 = (0.41+tilt*0.643)*(0.871+0.19*uniforms.foliage);
        var fall: f32 = 0.681-0.093*tilt+0.039*sin(2.0*t+i);
        // Intersect the curved frond along its radial axis, then clip the
        // leaflets across its spine. The two roots see both sides of an arch.
        var x: f32 = (dot(o.xz,root)-0.037)/reach;
        var v: f32 = dot(d.xz,root)/reach;
        var b: f32 = d.y+(2.0*x*fall-rise)*v;
        var c: f32 = o.y-0.483+(x*fall-rise)*x;
        var disc: f32 = b*b-4.0*fall*v*v*c;
        if (disc < 0.0) { continue; }
        var h: f32 = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
        for (var f: i32 = 0;f<2;f++) {
            var dist: f32 = h/max(0.00000001,fall*v*v);
            if (f==1) { dist=c/(h+0.0000001); }
            if (dist<=0.013 || dist>=best) { continue; }
            var u: f32 = x+v*dist;
            if (u<=0.0 || u>1.0) { continue; }
            var lateral: f32 = dot(o.xz+dist*d.xz,across);
            var w: f32 = abs(lateral);
            var spine: f32 = 1.0-smoothstep(0.001,0.0041,w);
            var teeth: f32 = cell(u*17.0-w*7.3);
            var pinna: f32 = 1.0-smoothstep(0.177,0.469,teeth);
            if (fract(7.1*seed)<0.19) { pinna=0.53+0.11*pinna; }
            var size: f32 = (0.021+0.041*uniforms.foliage)*sqrt(max(0.0,u*(1.0-u)))*2.0;
            if (w>size*(0.091+0.909*pinna)+0.0021) { continue; }
            best = dist;
            leaves = mix(vec3f(0.007,0.021,0.004),vec3f(0.081,0.147,0.031),sat(0.49*u+0.17*spine+0.31*tilt+0.15*root.y));
            leaves *= (0.39+0.77*pinna+0.373*spine)*(0.61+0.41*tilt);
        }
    }
    return vec4f(leaves,best);
}
fn garden(eye: vec3f, ray: vec3f, o: vec3f, d: vec3f, inv: vec3f, side: f32, slab: vec4f, k: f32, old: vec4f, high: f32) -> vec4f {
    var root: vec2f = potBase(cyclic(k),side);
    var c: vec3f = vec3f(root.x,grade(root.y),root.y);
    var scale: f32 = 1.0;
    if (high>0.0) {
        c = vec3f(0.236,1.198,-sign(doorZ(cyclic(k),side))*1.247);
        scale = 0.611;
    }
    var p: vec3f = (o-c)/scale;
    var clip: vec3f = boxRay(p-vec3f(0.0,0.47,0.0),inv,vec3f(0.61,0.531,0.61));
    if (clip.x>=clip.y || clip.y<0.0 || clip.x*scale>=old.w) { return old; }
    var result: vec4f = old;
    var lo: vec3f = boxRay(p-vec3f(0.0,0.233,0.0),inv,vec3f(0.259,0.299,0.259));
    var m: f32 = max(0.011,lo.x);
    for (var j: i32 = 0;j<24;j++) {
        if (m>=min(lo.y,result.w/scale)) { break; }
        var q: vec3f = p+m*d;
        var r: vec3f = jar(q);
        if (r.x<0.002) {
            var n: vec3f = normalize(vec3f(jar(q+vec3f(0.003,0.0,0.0)).x,jar(q+vec3f(0.0,0.003,0.0)).x,jar(q+vec3f(0.0,0.0,0.003)).x)-vec3f(r.x)+vec3f(0.000001));
            var a: vec4f = chalk(q.xy+q.zy*0.41);
            var stain: vec3f = vec3f(0.219,0.093,0.041)*(0.119+0.731*a.y+0.513*a.w+0.197*a.z);
            stain *= (0.39+0.61*smoothstep(0.07,0.249,q.y))*(1.0-0.619*bell((q.y-0.45)*83.0));
            result = vec4f(stain*bounce(eye+ray*m*scale,outward(n,side,slab.y)),m*scale);
            break;
        }
        m += r.x*0.531;
    }
    var leaf: vec4f = fern(p,d,result.w/scale,0.117*cyclic(k)+0.23*side);
    if (leaf.y>0.0) {
        var n: vec3f = normalize(vec3f(-0.41*side,0.731,-0.232));
        result = vec4f(leaf.rgb*bounce(eye+ray*leaf.w*scale,n),leaf.w*scale);
    }
    return result;
}

fn paving(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var s: vec4f = chalk(p.xz*vec2f(0.271,0.25));
    var grit: vec4f = chalk(p.xz*vec2f(1.71,1.25));
    var row: f32 = 4.0*p.z+0.071*sin(p.x*4.31+p.z*TAU*0.125)+0.211*(s.x-0.5)+0.077*(s.y-0.5);
    var jitter: f32 = hash21(vec2i(vec2f(0.0,floor(fract(row/96.0)*96.0))));
    var uv: vec2f = vec2f((p.x-0.311*center(p.z))*2.291+0.71*jitter+0.097*s.y+0.097*s.x,row);
    var box: vec2f = fract(uv)-vec2f(0.5);
    var id: vec2f = vec2f(floor(uv.x),floor(fract(uv.y/96.0)*96.0));
    var shade: f32 = hash21(vec2i(id));
    var cellQ: vec2f = abs(box)-vec2f(0.317,0.319);
    var edge: f32 = length(max(cellQ,vec2f(0.0)))+min(0.0,max(cellQ.x,cellQ.y))-0.153+0.087*(grit.y-0.471)+0.021*(shade-0.5);
    var gap: f32 = smoothstep(-0.033,0.019,edge+0.047*(grit.z-0.5));
    var bevel: f32 = smoothstep(-0.189,-0.009,edge)*(1.0-gap);
    var stone: vec3f = mix(vec3f(0.061,0.051,0.043),vec3f(0.13,0.111,0.107),sat(shade*0.731+0.611*s.x-0.21));
    stone *= (0.291+0.479*s.y+0.793*grit.z)*(1.0-0.619*gap);
    var delta: vec2f = (0.031+0.31*bevel)*box+0.141*(grit.yz-vec2f(0.5))+0.049*(s.yx-vec2f(0.5));
    var n: vec3f = normalize(vec3f(delta.x,1.0,0.083+delta.y));
    var k: f32 = floor(p.z*0.25);
    var side: f32 = sign(p.x-center(p.z)+0.00001);
    var slab: vec4f = blockAt(k,side);
    var q: vec3f = localPoint(p,slab,side);
    var pot: f32 = length(q.xz-potBase(cyclic(k),side));
    var ao: f32 = (0.34+0.66*smoothstep(-0.01,0.491,q.x))*(1.0-0.81*bell(pot*3.6));
    var doorstep: f32 = rect(vec2f(q.x-0.071,q.z-doorZ(cyclic(k),side)),vec2f(0.25,0.711));
    ao *= 1.0-0.71*bell(max(0.0,doorstep)*12.1);
    var c: vec3f = stone*bounce(p,n)*ao;
    var channel: f32 = bell((p.x-center(p.z))*1.371);
    var wet: f32 = sat(uniforms.wetness*(0.319+1.131*channel)*(0.311+smoothstep(0.331,0.731,0.72*s.x+0.28*grit.x)))*(1.0-0.813*gap);
    var r: vec3f = normalize(reflect(ray,n));
    var band: f32 = 0.0;
    var flicker: f32 = 0.0;
    for (var j: i32 = -1;j<6;j++) {
        var v: vec3f = starAt(k+f32(j))-p;
        var l: f32 = dot(v,v);
        var h: vec3f = normalize(v);
        var err: f32 = 1.0-sat(dot(r,h));
        var stretch: f32 = bell((r.x-h.x)*(19.7+7.31*shade))*bell((r.y-h.y)*4.191);
        var visible: f32 = smoothstep(1.13,2.31,v.z)*(1.0-smoothstep(11.7,15.31,v.z));
        band += (1.37*stretch+0.117*bell((r.x-h.x)*13.7)*bell((r.y-h.y)*1.91))*visible;
        flicker += (exp(-err*181.0)+0.191*exp(-err*31.0))*(1.0-smoothstep(13.0,16.0,v.z))/(1.0+0.027*l);
    }
    var spec: f32 = 0.311+pow(sat(1.0+ray.y),3.0);
    var sheen: vec3f = lightGold()*(flicker*0.89+0.651*band)+skylight()*0.231*smoothstep(0.0,0.63,r.y);
    return (1.0-0.38*wet)*c+wet*ao*spec*sheen*(0.041+1.31*smoothstep(0.19,0.831,grit.z));
}

// Intersect the inclined faces in the lantern's own rotating frame.
fn fixture(eye: vec3f, ray: vec3f, k: f32, survey: f32, old: vec4f) -> vec4f {
    var c: vec3f = starAt(k);
    var oc: vec3f = eye-c;
    var result: vec4f = old;
    var dist: f32 = -oc.z/(max(0.00001,abs(ray.z))*(2.0*step(0.0,ray.z)-1.0));
    if (dist<=0.0 || dist>old.w+0.621) {
        if (survey<=0.0 || dot(oc,ray)>0.46 || dot(oc,ray)<-old.w-0.621) { return old; }
        dist = -1.0;
    }
    var i: f32 = cyclic(k);
    var t: f32 = TAU*fract(uniforms.time);
    var side: f32 = sideFor(i);
    var wh: vec2f = oc.xy+ray.xy*dist;
    var slab: vec4f = blockAt(k,side);
    var wall: f32 = (slab.x+slab.y*(c.z-slab.z)-c.x)*side;
    var span: f32 = wh.x*side;
    var aa: f32 = 0.00077*dist+0.001;
    if (dist>0.0 && dist < result.w && wh.y>0.15 && wh.y<1.311 && span<wall+0.051) {
        var bracket: f32 = 0.761;
        var cord: f32 = max(abs(wh.x)-0.0043,wh.y-bracket);
        var height: f32 = bracket+0.013*span+0.041*sq(span);
        var line: f32 = abs(wh.y-height)-0.011;
        var iron: f32 = max(line,max(span-wall,-span-0.097));
        var tendril: f32 = abs(length(vec2f(span-wall+0.217,wh.y-height+0.209))-0.211)-0.0081;
        var little: f32 = abs(length(vec2f(span-0.091,wh.y-height+0.093))-0.091)-0.0087;
        var mount: f32 = max(abs(span-wall+0.037)-0.027,abs(wh.y-height+0.281)-0.371);
        var cable: f32 = abs(wh.y-(bracket+0.107*span+0.081*span*span))-0.0061;
        if (span<0.0) { iron=min(iron,cable); }
        var scroll: f32 = min(min(iron,mount),min(cord,min(tendril,little)));
        var coverage: f32 = 1.0-smoothstep(-aa,aa,scroll);
        result = vec4f(mix(result.rgb,vec3f(0.011,0.008,0.007),coverage),mix(result.w,dist,step(0.49,coverage)));
    }
    var qb: f32 = dot(oc,ray);
    var d2: f32 = max(dot(oc,oc)-qb*qb,0.0);
    var vis: f32 = smoothstep(-0.361,0.0,old.w+qb);
    // A lantern behind the ray does not glow in front of it.
    if (survey>0.0) { vis *= mix(step(0.0,dist),smoothstep(-0.05,0.31,-qb),survey); }
    var halo: f32 = 0.049*exp(-d2*3.47)+0.021*exp(-d2*0.79);
    result = vec4f(result.rgb+lightGold()*vis*halo*(1.0-smoothstep(17.0,23.0,dist)),result.w);
    if (d2>0.2116) { return result; }
    var halfChord: f32 = sqrt(max(0.0,0.2116-d2));
    var lo: f32 = max(0.07,-qb-halfChord);
    var hi: f32 = min(old.w,-qb+halfChord);
    var rot: f32 = 0.281*sin(t+1.1*i)+i*1.11;
    var cr: f32 = cos(rot);
    var sr: f32 = sin(rot);
    for (var j: i32 = 0;j<28;j++) {
        if (lo>hi) { break; }
        var v: vec3f = (oc+lo*ray)*1.33;
        var q: vec3f = vec3f(v.x*cr-v.z*sr,v.y,v.x*sr+v.z*cr);
        var a: vec3f = abs(q);
        var mx: f32 = max(a.x,max(a.y,a.z));
        var mn: f32 = min(a.x,min(a.y,a.z));
        var md: f32 = a.x+a.y+a.z-mx-mn;
        var axis: f32 = mx*0.391+md*0.761+mn*0.761-0.161;
        var diag: f32 = (mx+md+mn)*0.319+(mx-mn)*1.293-0.187;
        var stepD: f32 = min(axis,diag);
        if (stepD<0.0031+0.00029*dist) {
            var r: f32 = length(q);
            var seam: f32 = min(abs(md-mn),min(abs(mx-md),1.15*mn))/max(0.021,r);
            var solder: f32 = 1.0-smoothstep(0.034,0.079,seam);
            var az: f32 = atan2(q.z,q.x+0.000001)*24.0;
            var punch: f32 = abs(sin(az+q.y*52.0)*cos(az-q.y*52.0));
            var hole: f32 = smoothstep(0.39,0.79,punch);
            var shine: f32 = exp(-r*5.1);
            var brass: vec3f = vec3f(0.077,0.039,0.013)+0.121*lightGold()*shine;
            var gold: vec3f = mix(lightGold()*1.43,vec3f(4.11,2.911,1.453)*uniforms.lanterns,sat(shine+hole));
            var pulse: f32 = 0.93+0.07*sin(t*2.0+i*2.1);
            var color: vec3f = mix(brass,gold*pulse,sat(0.213+0.731*hole+0.61*shine)*(1.0-0.94*solder));
            result = vec4f(color,lo);
            break;
        }
        lo += stepD*0.411;
    }
    return result;
}

// The evening haze of the lane closes the horizon in every direction.
fn horizon(ray: vec3f) -> vec3f {
    return mix(skylight()*0.199,sky(ray),smoothstep(0.071,0.18,ray.y));
}

fn terraces(eye: vec3f, ray: vec3f, old: vec4f) -> vec4f {
    // Walk the roof lots in ray order. Each floor is level on the inclined lane.
    var inv: vec3f = (step(vec3f(0.0),ray)*2.0-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var lot: vec2f = floor(eye.xz/3.0);
    var inc: vec2f = sign(inv.xz);
    var nextT: vec2f = (3.0*(lot+0.5+0.5*inc)-eye.xz)*inv.xz;
    var t: f32 = 0.0;
    for (var j = 0;j<20;j++) {
        if (t>=old.w) { break; }
        var z: f32 = lot.y*3.0+1.5;
        var x: f32 = lot.x*3.0+1.5;
        var lane: f32 = center(z);
        var edge: f32 = abs(x-lane);
        if (edge>1.84) {
            var row: f32 = lot.y-8.0*floor(lot.y*0.125);
            var seed: f32 = hash21(vec2i(vec2f(lot.x,row)));
            var scale: f32 = fract(17.713*seed);
            var height: f32 = 2.41+2.97*seed;
            var halfX: f32 = min(1.44-0.36*scale,0.5*(edge-1.41));
            var shift: f32 = sign(x-lane)*max(0.0,2.85+halfX-edge);
            halfX = min(halfX,1.48-0.5*shift);
            var base: f32 = grade(z);
            var mid: vec3f = vec3f(x+sign(shift)*min(1.48-halfX,abs(shift)),base+0.5*height-0.2,z);
            var size: vec3f = vec3f(halfX,0.5*height+0.2,1.42-0.23*fract(6.71*seed));
            var b: vec3f = boxRay(eye-mid,inv,size);
            // One dark tone for an eye inside a house.
            if (j==0 && b.x<0.0 && b.y>0.0) { return vec4f(0.003,0.005,0.012,0.0); }
            var top: vec3f = vec3f(mid.x+(scale-0.5)*halfX,base+height+0.53,z-0.51);
            var ts: vec3f = vec3f(halfX*0.43,0.53,0.53);
            var crown: vec3f = boxRay(eye-top,inv,ts);
            if (seed>0.41 && crown.x>0.001 && crown.x<crown.y && (b.x<0.001 || b.x>=b.y || crown.x<b.x)) {
                b = crown;
                mid = top;
                size = ts;
            }
            if (b.x>0.001 && b.x<b.y && b.x<old.w) {
                var p: vec3f = eye+b.x*ray;
                var q: vec3f = p-mid;
                var n: vec3f = faceNormal(b.z);
                var course: f32 = size.y-q.y;
                var u: f32 = q.x+q.z;
                var aa: f32 = 0.005+0.0018*b.x;
                var st: vec2f = vec2f(u+seed*11.0,p.y-grade(z));
                if (n.y>0.5) { st = q.xz+vec2f(seed*11.0,0.0); }
                var stone: vec4f = chalk(st*0.211);
                var plasterTint: vec3f = mix(vec3f(0.19,0.31,0.61),vec3f(0.83,0.74,0.60),scale);
                var shade: vec3f = plasterTint*skylight()*(0.51+stone.x)*(0.52+0.39*n.y+0.14*n.x-0.12*n.z);
                if (n.y>0.5) {
                    var rim: f32 = min(size.x-abs(q.x),size.z-abs(q.z));
                    shade *= 0.66+0.64*smoothstep(0.04,0.14,rim);
                    shade *= 0.89+0.11*smoothstep(0.0,0.05,cell(2.0*q.z));
                } else {
                    var v: f32 = course-1.92*floor(course/1.92)-0.89;
                    var w: f32 = cell(u*1.04);
                    var opening: f32 = max(w-0.181,max(abs(v)-0.336,length(vec2f(w,min(0.0,v+0.19)))-0.181));
                    var mask: f32 = (1.0-smoothstep(-aa,aa,opening))*step(0.48,course);
                    var glow: f32 = step(0.66,fract(9.75*seed+floor(u*1.04+0.5)*0.397+floor(course/1.92)*0.22));
                    var bars: f32 = smoothstep(0.021,0.065,cell(w*12.0));
                    shade *= 0.68+0.32*smoothstep(0.081,0.15,abs(course-0.19));
                    shade = mix(shade,vec3f(0.008,0.011,0.023)+lightGold()*glow*(0.21+0.37*bars),mask);
                }
                return vec4f(shade,b.x);
            }
        }
        if (nextT.x<nextT.y) {
            t = nextT.x;
            nextT.x += 3.0*abs(inv.x);
            lot.x += inc.x;
        } else {
            t = nextT.y;
            nextT.y += 3.0*abs(inv.z);
            lot.y += inc.y;
        }
    }
    return old;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = direction(uv,eye);
    var sense: f32 = 1.0;
    var travelZ: f32 = ray.z;
    var entry: f32 = 0.0;
    var survey: f32 = 0.0;
    if (rigChanged()) {
        var q: vec2f = rigFov()*(uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.32,uniforms.resolution.y);
        var f: vec3f = normalize(vec3f((center(eye.z+6.93)-eye.x)*0.133,0.031+0.011*sin(fract(uniforms.time)*TAU),1.0));
        var r: vec3f = normalize(vec3f(f.z,0.0,-f.x));
        let up: vec3f = vec3f(0.0,1.0,0.0);
        let ahead: vec3f = cross(r,up);
        let film: vec3f = 0.84*f+r*q.x+cross(f,r)*q.y;
        ray = rigDirection(normalize(vec3f(film.xy,max(0.07,film.z))),r,up,ahead);
        eye = rigOrigin(eye,r,up,ahead,1.13);
        // Bring in the side lots and nearby fixtures as the shot opens up.
        survey = smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))
            +length(viewMatrix[1].xyz-up)+abs(rigFov()-1.0)
            +0.2*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0)));
        var distY: f32 = eye.y-grade(eye.z);
        var rate: f32 = ray.y+0.083*ray.z;
        if (distY<0.0) { return vec4f(0.003,0.005,0.012,0.01); }
        if (distY>7.85) {
            if (rate>=-0.0001) { return vec4f(horizon(ray),38.0); }
            entry = (7.85-distY)/rate;
            if (entry>87.0) { return vec4f(horizon(ray),38.0); }
            eye += ray*entry;
        }
        var offset: f32 = floor(eye.z/24.0)*24.0;
        eye -= vec3f(0.0,grade(offset),offset);
        if (ray.z<0.0) { sense = -1.0; }
        travelZ = sense*max(0.00001,abs(ray.z));
    }
    var slope: f32 = ray.y+0.083*ray.z;
    var floorD: f32 = (eye.y-grade(eye.z))/max(0.0001,-slope);
    var cap: f32 = min(floorD,38.0);
    var hit: vec4f = vec4f(cap,0.0,0.0,0.0);
    var chosen: f32 = 0.0;
    var k0: f32 = floor(eye.z*0.25);
    var gardenHit: vec4f = vec4f(0.0,0.0,0.0,cap);
    for (var j: i32 = 0;j<11;j++) {
        var k: f32 = k0+sense*f32(j);
        var t0: f32 = max(0.01,(4.0*k+2.0*(1.0-sense)-eye.z)/travelZ);
        if (t0>min(hit.x,gardenHit.w) || (eye.y+ray.y*t0-grade(k*4.0)>7.43 && slope>=0.0)) { break; }
        for (var u: i32 = 0;u<2;u++) {
            var side: f32 = 2.0*f32(u)-1.0;
            var slab: vec4f = blockAt(k,side);
            var o: vec3f = localPoint(eye,slab,side);
            if (j==0 && rigChanged() && o.x>-1.458 && o.x<-0.24 && o.y>0.0 && o.y<slab.w && abs(o.z)<2.0) {
                return vec4f(0.003,0.005,0.012,0.01);
            }
            var d: vec3f = localDir(ray,slab,side);
            var inv: vec3f = (step(vec3f(0.0),d)*2.0-vec3f(1.0))/max(abs(d),vec3f(0.0000001));
            var limits: vec3f = boxRay(o-vec3f(-0.231,slab.w*0.5-0.171,0.0),inv,vec3f(1.251,0.5*slab.w+0.34,2.079));
            if (limits.x>=limits.y || limits.y<0.0 || limits.x>=min(hit.x,gardenHit.w)) { continue; }
            var dz: f32 = doorZ(cyclic(k),side);
            var h: f32 = 3.471+(slab.w-4.47)*0.39;
            var m: vec3f = shelter(o,d,inv,hit.xyz,dz,h,slab.w,sideFor(k)*side);
            if (m.x<hit.x) {
                hit = vec4f(m,side);
                chosen = k;
            }
            gardenHit = garden(eye,ray,o,d,inv,side,slab,k,gardenHit,0.0);
            if (sideFor(k)==side) {
                gardenHit = garden(eye,ray,o,d,inv,side,slab,k,gardenHit,1.0);
            }
        }
    }
    var result: vec4f = vec4f(0.0,0.0,0.0,hit.x);
    var p: vec3f = eye+hit.x*ray;
    if (gardenHit.w<hit.x) {
        result = gardenHit;
    } else if (hit.y>0.0) {
        var slab: vec4f = blockAt(chosen,hit.w);
        var q: vec3f = localPoint(p,slab,hit.w);
        var seed: f32 = hash21(vec2i(vec2f(cyclic(chosen),hit.w)));
        var dz: f32 = doorZ(cyclic(chosen),hit.w);
        var h: f32 = 3.471+(slab.w-4.47)*0.39;
        result = vec4f(masonry(p,q,slab,hit.w,dz,h,hit.xyz,seed),hit.x);
    } else if (floorD<38.0) {
        result = vec4f(paving(p,ray,hit.x),hit.x);
    } else {
        result = vec4f(sky(ray),38.0);
    }
    if (rigChanged() && (abs(eye.x-center(eye.z))>1.0 || eye.y-grade(eye.z)>3.4 || result.w>2.1)) {
        result = mix(result,terraces(eye,ray,result),survey);
    }
    for (var j: i32 = 0;j<9;j++) {
        var k: f32 = k0+sense*f32(j);
        if ((4.0*k+3.29-eye.z)/travelZ > result.w+0.71) {
            if (survey<=0.0 || abs(ray.z)>0.86) { break; }
        }
        result = fixture(eye,ray,k,survey,result);
    }
    var fog: f32 = (1.0-exp(-0.021*max(result.w-3.7,0.0)))*0.641;
    var haze: vec3f = mix(skylight()*0.199,sky(ray),smoothstep(0.071,0.18,ray.y));
    var lit: vec3f = mix(result.rgb,haze,max(fog,smoothstep(28.0,37.0,result.w)));
    if (entry>0.0) {
        lit = mix(lit,haze,max(1.0-exp(-0.017*entry),smoothstep(34.0,85.0,entry)));
    }
    return vec4f(max(lit,vec3f(0.0)),result.w+entry);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
