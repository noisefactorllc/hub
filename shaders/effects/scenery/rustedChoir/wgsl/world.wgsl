// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    corrosion: f32,
    mistDepth: f32,
    wetness: f32,
    cutting: f32,
    sprayMist: f32,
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

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn yard() -> f32 { return 48.0*fract(uniforms.travel); }
fn saw(z: f32, scale: f32) -> f32 { return z-scale*floor(z/scale); }
fn center(z: f32, scale: f32) -> f32 { return z-scale*floor(z/scale+0.5); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn choirView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f((uniforms.approach-0.5)*0.831+0.037*sin(5.0*t),1.011+0.571*uniforms.altitude+0.013*sin(16.0*t),yard());
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    var outboard: f32 = max(0.0,abs(eye.x)-1.18);
    var flank: f32 = mix(1.34,3.67,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(1.18,abs(eye.x))+outboard/(1.0+outboard/flank));
    var railClearance: f32 = 0.39+0.36*smoothstep(0.75,1.72,abs(eye.x));
    eye.y = max(railClearance,eye.y);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var narrow: f32 = 1.0-smoothstep(0.51,1.76,uniforms.resolution.x/uniforms.resolution.y);
    var f: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    if (rigChanged()) { f *= rigFov(); }
    f = turn(f,0.0071*sin(7.0*t)+0.0061*sin(13.0*t));
    var yz: vec2f = turn(vec2f(f.y,0.939-0.271*narrow),-0.117-0.021*cos(2.0*t)-0.071*narrow);
    var xz: vec2f = turn(vec2f(f.x,yz.y),0.097*(uniforms.approach-0.5)+0.011*cos(3.0*t));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn rustNoise(p: vec2f, cells: f32) -> f32 {
    var q: vec2f = vec2f(p.x,p.y*cells/48.0);
    var f: vec2f = fract(q);
    f = f*f*(vec2f(3.0)-2.0*f);
    var a: vec2f = floor(q);
    var y: f32 = saw(a.y,cells);
    var z: f32 = saw(a.y+1.0,cells);
    return mix(mix(hashCell(vec2i(vec2f(a.x,y))),hashCell(vec2i(vec2f(a.x+1.0,y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,z))),hashCell(vec2i(vec2f(a.x+1.0,z))),f.x),f.y);
}
fn rustLayer(p: vec2f, cells: f32) -> f32 {
    return 0.51*rustNoise(p,cells)+0.271*rustNoise(vec2f(p.x*2.1,p.y),cells*2.0)
        +0.143*rustNoise(vec2f(p.x*4.31,p.y),cells*4.0)+0.073*rustNoise(vec2f(p.x*8.911,p.y),cells*8.0);
}
fn arcZ(t: f32) -> f32 { return 12.61+0.93*sin(2.0*t); }
fn arcY(t: f32) -> f32 { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }
fn arcPower(t: f32) -> f32 {
    return uniforms.cutting*(0.871+0.117*sin(22.0*t)+0.17*sin(51.0*t)+0.061*cos(7.0*t));
}

fn torch(p: vec3f, t: f32) -> vec3f {
    var r: vec3f = vec3f(p.x-5.571,p.y-arcY(t),center(p.z-arcZ(t),24.0));
    var d: f32 = dot(r,r);
    return (vec3f(3.87,0.891,0.111)*exp(-0.117*d)+vec3f(5.11,7.91,19.31)*exp(-2.717*d))*arcPower(t);
}
// Ragged edges expose successive primer, iron and scale layers.
// Sample the same periodic field above the chip to light its lip.
fn oxidize(p: vec3f, pigment: vec3f, wear: f32, dist: f32) -> vec3f {
    var q: vec2f = vec2f(p.y+0.23*p.x+0.16*sin(p.z*0.65449847),p.z+0.21*p.x);
    var sheet: f32 = rustLayer(vec2f(0.52*q.x,q.y),17.0);
    var tear: f32 = rustLayer(vec2f(1.51*q.x+0.47*sheet,q.y),63.0);
    var drip: f32 = rustLayer(vec2f(0.27*q.x+0.09*sheet,q.y),501.0);
    var scab: f32 = rustLayer(vec2f(6.4*q.x+0.43*tear,q.y),397.0);
    var relief: f32 = rustNoise(vec2f(6.4*q.x+0.25+0.43*tear,q.y),397.0)-scab;
    var grain: f32 = mix(rustNoise(vec2f(47.0*q.x,q.y),2832.0),0.47,smoothstep(4.0,24.0,dist));
    var fade: f32 = smoothstep(4.0,18.0,dist);
    var field: f32 = 0.39*sheet+0.21*tear+0.17*drip+0.16*mix(scab,0.51,fade)+0.07*grain+0.29*uniforms.corrosion+wear;
    var edge: f32 = field-0.779;
    var aa: f32 = 0.011+0.028*fade;
    var crust: f32 = smoothstep(-aa,aa,edge);
    var lift: f32 = bell((edge+0.009)/(aa*1.4));
    var scar: f32 = smoothstep(0.38,0.72,drip)*smoothstep(0.32,0.66,sheet);
    var paint: vec3f = pigment*(0.56+0.83*tear)*mix(vec3f(1.0),vec3f(0.33,0.16,0.08),scar);
    var oxide: vec3f = mix(vec3f(0.021,0.014,0.012),vec3f(0.681,0.161,0.031),sq(sat(1.41*mix(scab,0.53,0.79*fade)+0.27*grain-0.37*drip)));
    var c: vec3f = mix(paint,oxide,crust);
    c *= 1.0-0.64*bell((edge-0.024)/aa);
    c += vec3f(0.95,0.49,0.18)*lift*(1.0-0.73*fade)*sat(0.36+2.6*relief*(1.0-fade));
    return c*(0.27+grain*0.73+drip*0.68)*max(0.16,0.76+relief*(1.07+crust)*(1.0-0.83*fade));
}
fn steel(p: vec3f, norm: vec3f, color: vec3f, t: f32) -> vec3f {
    var diffuse: f32 = sat(dot(norm,normalize(vec3f(0.49,0.931,-0.173))));
    var light: vec3f = vec3f(0.197,0.231,0.261)+vec3f(1.41,1.391,1.23)*diffuse;
    var bounce: f32 = exp(-p.y*0.471);
    return color*(light+torch(p,t)+vec3f(0.291,0.199,0.139)*bounce)+vec3f(0.009,0.011,0.013)*diffuse;
}
fn hullX(y: f32, z: f32) -> f32 {
    var edge: f32 = abs(center(z+6.31,24.0));
    var bow: f32 = smoothstep(6.31,11.99,edge);
    var waterline: f32 = smoothstep(0.21,3.417,y);
    var prow: f32 = smoothstep(2.47,8.17,y);
    return -3.791-1.791*(1.0-waterline)-3.23*bow+(0.91+1.641*bow)*prow;
}
fn ribX(y: f32) -> f32 {
    return 5.967+1.717*sq(clamp((y-5.17)/4.617,-1.0,1.0));
}
fn freighters(site: vec3f, motion: f32) -> vec2f {
    // Close the outboard plating about each keel. Keep the open hold,
    // the deck structures and the flared bow on the far flank too.
    var p: vec3f = site;
    if (motion>0.0) {
        var extra: f32 = 107.0*(1.0-motion);
        if (p.x<0.0) { p.x = max(p.x,-19.41-extra-p.x); }
        else { p.x = min(p.x,24.11+extra-p.x); }
    }
    var y: f32 = p.y;
    var z: f32 = p.z;
    if (p.x < 0.0) {
        var d: f32 = max(p.x-hullX(y,z),max(0.271-y,y-10.91));
        var rear: f32 = abs(center(z+6.31,24.0));
        d = max(d,rear-11.131);
        var bitt: f32 = max(abs(p.x+4.341)-1.137,max(abs(y-9.417)-0.417,abs(center(z-4.791,24.0))-0.537));
        d = min(d,bitt);
        var cabin: f32 = max(p.x+5.971,max(abs(y-12.21)-1.331,rear-3.11));
        if (cabin < d) { return vec2f(cabin,4.0); }
        return vec2f(d,1.0);
    }
    var u: f32 = ribX(y)-p.x;
    var frame: f32 = abs(center(z,1.5));
    var ribs: f32 = max(u,frame-0.097);
    var deck: f32 = min(abs(y-1.441)-0.411,abs(y-8.87)-0.197);
    var rail: f32 = max(u-0.17,deck);
    var shell: f32 = min(max(u+0.13,y-1.611),min(rail,min(ribs,u+3.61)));
    var cut: f32 = max(abs(y-5.341)-3.741,abs(center(z-2.71,24.0))-2.441);
    var plating: f32 = max(u+0.061,cut);
    var d: f32 = max(min(shell,plating),max(0.271-y,y-9.031));
    var ladder: f32 = max(abs(p.x-5.691)-0.033,max(abs(center(p.z-8.7,24.0))-0.291,abs(p.y-4.511)-3.911));
    var stringer: f32 = abs(abs(center(p.z-8.7,24.0))-0.291)-0.027;
    var rung: f32 = abs(center(p.y,0.331))-0.021;
    ladder = max(ladder,min(stringer,rung));
    var cleat: f32 = max(abs(p.x-6.611)-0.971,max(abs(center(z-9.0,24.0))-0.047,abs(center(y-1.23,2.311))-0.051));
    ladder = min(ladder,max(cleat,abs(p.y-4.711)-3.73));
    var handrail: f32 = max(abs(p.x-6.911)-0.047,abs(p.y-9.51)-0.59);
    handrail = max(handrail,min(abs(center(p.y-9.17,0.447))-0.039,abs(center(z,1.5))-0.051));
    if (min(ladder,handrail) < d) { d = min(ladder,handrail); }
    var deckhouse: f32 = max(7.571-p.x,max(abs(y-10.13)-1.13,abs(center(z-5.31,12.0))-3.717));
    var wheelhouse: f32 = max(8.171-p.x,max(abs(y-12.013)-0.871,abs(center(z-4.171,24.0))-2.761));
    if (min(wheelhouse,deckhouse) < d) { return vec2f(min(wheelhouse,deckhouse),4.0); }
    if (max(y-8.511,1.841-y) < 0.0 && plating > shell) {
        if (frame > 0.117 && u < -2.31) { return vec2f(d,3.0); }
        return vec2f(d,2.0);
    }
    return vec2f(d,1.0);
}
fn hitShips(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    var motion: f32 = choirView();
    var d: f32 = 1.831/max(0.01,abs(ray.x));
    var end: f32 = min(108.0,limit);
    var safe: f32 = 0.718;
    if (motion>0.0) {
        // Intersect the lane and vertical limits in ray order. In
        // particular a mirrored ray starts beneath both freighters.
        var entry: f32 = 0.0;
        // Include the growing hit tolerance at the closest possible
        // flank so almost-parallel rays reach the first plate directly.
        if (eye.x>-2.8779 && eye.x<5.6369) {
            var gap: f32 = 5.6369-eye.x;
            if (ray.x<0.0) { gap = eye.x+2.8779; }
            entry = gap/(abs(ray.x)+0.000913);
        }
        if (eye.y>13.67) {
            if (ray.y>=0.0) { return vec2f(138.0,0.0); }
            entry = max(entry,(eye.y-13.67)/(-ray.y));
        }
        if (eye.y<0.15) {
            if (ray.y<=0.0) { return vec2f(138.0,0.0); }
            entry = max(entry,(0.15-eye.y)/ray.y);
        }
        d = mix(d,entry,motion);
        safe = mix(safe,0.985/max(1.0,abs(ray.x)+0.87*abs(ray.y)+0.86*abs(ray.z)),motion);
    }
    for (var i: i32 = 0; i < 128; i++) {
        if (d>end || (i>=91 && motion<=0.0)) { break; }
        var p: vec3f = eye+ray*d;
        if (p.y>14.07 && (ray.y>=0.0 || motion<=0.0)) { break; }
        if (motion>0.0 && p.y<0.15 && ray.y<=0.0) { break; }
        var hit: vec2f = freighters(p,motion);
        if (hit.x < 0.0031+d*0.000913) { return vec2f(d,hit.y); }
        var h: f32 = hit.x*safe;
        if (p.x>=0.0 && p.x<5.61 && (ray.x>0.0 || motion<=0.0)) {
            h = max(h,(5.61-p.x)/max(0.01,ray.x));
        }
        var stride: f32 = 0.011+d*0.001131;
        if (p.x<0.0) { stride = 0.079+d*0.0081; }
        stride = mix(stride,0.0061+d*0.00137,motion);
        d += max(stride,h);
    }
    return vec2f(138.0,0.0);
}
fn plate(p: vec3f, id: f32, dist: f32, t: f32) -> vec3f {
    var e: f32 = 0.0061+dist*0.001;
    var motion: f32 = choirView();
    var a: f32 = freighters(p,motion).x;
    var normal: vec3f = vec3f(freighters(p+vec3f(e,0.0,0.0),motion).x-a,freighters(p+vec3f(0.0,e,0.0),motion).x-a,freighters(p+vec3f(0.0,0.0,e),motion).x-a);
    var n: vec3f = normalize(normal+vec3f(0.000001));
    var z: f32 = p.z+0.71*(p.x+0.031)*smoothstep(0.81,0.97,abs(n.z));
    var ship: f32 = step(24.0,saw(p.z+18.31,48.0));
    var h: f32 = abs(center(p.y-0.617,1.31));
    var seam: f32 = abs(center(z+floor((p.y-0.617)/1.31)*1.0,4.0));
    var joint: f32 = min(h,seam);
    var rivet: f32 = length(vec2f(center(z,0.25),h-0.081));
    var paint: vec3f = vec3f(0.501,0.053,0.029);
    paint = mix(paint,vec3f(0.271,0.031,0.019),smoothstep(6.4,7.4,p.y));
    if (p.x < 0.0) {
        paint = mix(paint,vec3f(0.117,0.141,0.139),ship*0.27*smoothstep(1.71,3.417,p.y));
        var hawse: f32 = length(vec2f(center(p.z-3.611,24.0),p.y-5.431));
        var groove: f32 = abs(hawse-0.32);
        paint *= 0.047+0.953*smoothstep(0.21,0.32,hawse);
        paint += vec3f(0.371,0.211,0.13)*bell(31.7*groove);
    }
    if (id > 1.5) { paint = vec3f(0.051,0.063,0.061); }
    if (id > 3.5) { paint = vec3f(0.671,0.741,0.693); }
    var peel: f32 = rustNoise(vec2f(p.y*0.317,p.z),13.0);
    var damage: f32 = 0.17*bell(joint*6.471)-0.011+0.273*(peel-0.51);
    var albedo: vec3f = oxidize(vec3f(p.x,p.y,p.z+0.81*p.x*abs(n.z)),paint,damage,dist*(1.0+0.81*smoothstep(7.0,17.0,dist)));
    var rim: f32 = bell((joint-0.029)*83.13)+bell((rivet-0.021)*119.3);
    albedo *= 1.0-0.71*bell(joint*107.0)-0.61*bell(rivet*31.0);
    albedo += vec3f(0.117,0.091,0.049)*rim;
    if (id > 3.5) {
        var q: vec2f = abs(vec2f(center(z,1.0),center(p.y-10.26,1.871)));
        var lit: f32 = smoothstep(0.29,0.341,max(q.x,q.y));
        albedo *= 0.061+0.94*lit;
    }
    // Delamination spreads out from rivets and butt seams. A broken
    // edge picks up the sky while the gap beneath it stays nearly black.
    if (p.x<0.0 && dist<22.0) {
        var wet: f32 = rustLayer(vec2f(p.y*1.61,z),49.0);
        var flake: f32 = rustNoise(vec2f(p.y*14.371,z),487.0);
        var crease: f32 = wet+0.147*peel+0.173*bell(8.34*joint)+0.13*(flake-0.5)-0.734;
        var feather: f32 = 0.011+0.0021*dist;
        var weather: f32 = 1.0-smoothstep(11.0,22.0,dist);
        var iron: f32 = smoothstep(-feather,feather,crease);
        var oxide: vec3f = mix(vec3f(0.041,0.017,0.013),vec3f(0.349,0.107,0.034),sq(flake));
        albedo = mix(albedo,oxide,iron*weather*0.871);
        var crack: f32 = bell(crease/(feather+0.004));
        var lip: f32 = bell((crease+0.031)/(feather+0.003));
        albedo *= 1.0-0.811*crack*weather;
        albedo += vec3f(0.53,0.169,0.038)*lip*weather*flake;
    }
    // A weather deck is plated across the beam. Recessed hatch
    // covers and their dog bolts stay registered with the steelwork.
    var weatherDeck: f32 = motion*smoothstep(0.82,0.98,abs(n.y));
    if (weatherDeck>0.0) {
        var lane: f32 = abs(center(p.x+0.11,1.271));
        var butt: f32 = abs(center(p.z+floor((p.x+0.11)/1.271)*1.5,3.0));
        var cut: f32 = min(lane,butt);
        var pin: f32 = length(vec2f(lane-0.083,center(p.z,0.25)));
        var wash: f32 = rustNoise(vec2f(1.37*p.x,p.z),109.0);
        var base: vec3f = vec3f(0.167,0.073,0.033);
        if (id>3.5) { base = vec3f(0.273,0.257,0.201); }
        var paintDeck: vec3f = oxidize(vec3f(0.31*p.y,p.x,p.z),base,0.07+0.18*bell(cut*8.0),dist);
        var hatch: vec2f = abs(vec2f(center(p.x-0.27,3.81),center(p.z+1.11,6.0)))-vec2f(0.871,1.451);
        var lid: f32 = max(hatch.x,hatch.y);
        var stroke: f32 = 1.0/(0.017+0.001*dist);
        paintDeck *= (0.73+0.49*wash)*(1.0-0.81*bell(cut*stroke));
        paintDeck *= 0.63+0.37*smoothstep(-0.031,0.0,lid);
        paintDeck += vec3f(0.169,0.097,0.051)*(bell((lid-0.043)*stroke)+bell((pin-0.027)*stroke));
        paintDeck *= 1.0-0.81*bell(lid*stroke);
        albedo = mix(albedo,paintDeck,weatherDeck);
    }
    var c: vec3f = steel(p,n,albedo,t);
    if (id > 1.5 && id < 3.5) {
        var recess: f32 = min(p.x,24.11+107.0*(1.0-motion)-p.x)-ribX(p.y);
        c *= 0.049+0.81*exp(-3.47*max(0.0,recess));
        c += vec3f(0.047,0.033,0.029)*bell(recess*51.3);
        var rimEdge: f32 = bell((abs(center(p.z,1.5))-0.097)*37.1);
        c += vec3f(0.249,0.171,0.097)*rimEdge*bell(4.41*recess);
        var beam: f32 = abs(center(p.y-0.37,1.49));
        c += vec3f(1.43,0.47,0.079)*arcPower(t)*exp(-0.12*(sq(p.y-arcY(t))+sq(center(p.z-arcZ(t),24.0))))*(0.014+0.427*rimEdge)*bell(1.1*recess);
        c *= 0.47+0.53*smoothstep(0.0,0.121,beam);
        c += vec3f(0.021,0.037,0.041)*bell(21.61*(beam-0.121));
    }
    var lower: f32 = bell((p.y-2.91)*0.813);
    var leakage: f32 = rustNoise(vec2f(p.y*0.571,p.z),131.0);
    var wetEdge: f32 = pow(sat(dot(n,normalize(vec3f(0.933,-0.143,-0.34)))),18.0);
    c += vec3f(0.173,0.137,0.119)*wetEdge*leakage*lower;
    return c*(0.43+0.571*smoothstep(0.37,1.73,p.y));
}

fn skyAzimuth(xz: vec2f) -> f32 {
    if (abs(xz.x)<0.0000001) { return 1.570796327*(step(0.0,xz.y)-step(xz.y,0.0)); }
    return atan2(xz.y,xz.x);
}

fn skyRingNoise(u: f32, cells: f32) -> f32 {
    var x: f32 = u*cells;
    var i: f32 = floor(x);
    var f: f32 = fract(x);
    f = f*f*(3.0-2.0*f);
    var a: f32 = saw(i,cells);
    var b: f32 = saw(i+1.0,cells);
    return mix(hashCell(vec2i(vec2f(a,cells+17.0))),hashCell(vec2i(vec2f(b,cells+17.0))),f);
}

fn skyFbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.52;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn skyFbm5(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn segDist2(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    var pa: vec2f = p-a;
    var ba: vec2f = b-a;
    var h: f32 = clamp(dot(pa,ba)/max(0.000001,dot(ba,ba)),0.0,1.0);
    return length(pa-ba*h);
}

// 360-degree distant coastal headland, beached freighter hulks, and shipbreaking cranes.
// Returns vec3f(combinedSil, craneDetail, warmBeaconGlow).
fn coastalYard(ray: vec3f) -> vec3f {
    if (ray.y < -0.025 || ray.y > 0.30) { return vec3f(0.0); }
    var az: f32 = skyAzimuth(ray.xz);
    var u: f32 = fract(az*0.15915494309+0.5);
    var baseCut: f32 = smoothstep(-0.020,0.004,ray.y);
    // Low misty coastal headland and harbor seawall across the bay.
    var headland: f32 = 0.018+0.013*(0.5+0.5*sin(2.0*az+0.64))+0.010*(0.5+0.5*sin(5.0*az-1.18))
        +0.009*skyRingNoise(u,24.0)+0.005*skyRingNoise(u,48.0);
    var sil: f32 = (1.0-smoothstep(headland-0.005,headland+0.007,ray.y))*baseCut*0.78;
    // Far beached freighter hulks and stepped aft superstructures in 10 periodic slots.
    var sH: f32 = u*10.0;
    var idH: f32 = saw(floor(sH),10.0);
    var fH: f32 = fract(sH)-0.5;
    var h1: f32 = hashCell(vec2i(vec2f(idH,41.0)));
    var h2: f32 = hashCell(vec2i(vec2f(idH,73.0)));
    var h3: f32 = hashCell(vec2i(vec2f(idH,97.0)));
    if (h1 > 0.26 && ray.y < 0.14) {
        var offH: f32 = (h2-0.5)*0.12;
        var halfLen: f32 = 0.20+0.11*h3;
        var lx: f32 = fH-offH;
        var endFade: f32 = 1.0-smoothstep(halfLen-0.025,halfLen+0.012,abs(lx));
        var sheer: f32 = 0.008*sq(clamp(lx/max(0.05,halfLen),-1.0,1.0));
        var hullTop: f32 = 0.040+0.022*h2+sheer;
        var hullSil: f32 = endFade*(1.0-smoothstep(hullTop-0.003,hullTop+0.005,ray.y))*baseCut;
        var bSide: f32 = select(-1.0,1.0,h3 > 0.5);
        var bx: f32 = lx-bSide*(halfLen*0.44);
        var bridgeH: f32 = hullTop+0.022+0.015*h1;
        var bridgeSil: f32 = (1.0-smoothstep(0.052,0.068,abs(bx)))*(1.0-smoothstep(bridgeH-0.003,bridgeH+0.005,ray.y))*baseCut;
        var stackSil: f32 = (1.0-smoothstep(0.011,0.018,abs(bx+bSide*0.016)))*(1.0-smoothstep(bridgeH+0.014,bridgeH+0.020,ray.y))*baseCut;
        var depthWeight: f32 = 0.62+0.34*h1;
        sil = max(sil,max(hullSil,max(bridgeSil,stackSil))*depthWeight);
    }
    // Far shipbreaking portal luffing cranes and bridge gantries in 14 periodic slots.
    var crane: f32 = 0.0;
    var beacon: f32 = 0.0;
    var sC: f32 = u*14.0;
    var idC: f32 = saw(floor(sC),14.0);
    var fC: f32 = fract(sC)-0.5;
    var c1: f32 = hashCell(vec2i(vec2f(idC,19.0)));
    var c2: f32 = hashCell(vec2i(vec2f(idC,53.0)));
    var c3: f32 = hashCell(vec2i(vec2f(idC,89.0)));
    if (c1 > 0.32 && ray.y > -0.01) {
        var cx: f32 = (c2-0.5)*0.16;
        var dx: f32 = fC-cx;
        var cDepth: f32 = 0.58+0.40*c1;
        if (c3 > 0.44) {
            // Portal luffing dockyard crane with angled lattice jib and stay wire.
            var towerY: f32 = 0.090+0.044*c2;
            var tFrac: f32 = clamp(ray.y/max(0.01,towerY),0.0,1.0);
            var legSpan: f32 = 0.042-0.023*tFrac;
            var leg: f32 = (1.0-smoothstep(0.004,0.009,abs(abs(dx)-legSpan)))*(1.0-smoothstep(towerY-0.003,towerY+0.004,ray.y));
            var brace: f32 = (1.0-smoothstep(0.003,0.008,abs(dx)))*step(abs(dx),legSpan)*(1.0-smoothstep(towerY-0.003,towerY+0.004,ray.y))*0.55;
            var cab: f32 = (1.0-smoothstep(0.026,0.035,abs(dx)))*(1.0-smoothstep(0.011,0.016,abs(ray.y-towerY)));
            var dir: f32 = select(-1.0,1.0,c2 > 0.5);
            var pivot: vec2f = vec2f(0.0,towerY+0.004);
            var tip: vec2f = vec2f(dir*0.23,towerY+0.068+0.032*c1);
            var apex: vec2f = vec2f(0.0,towerY+0.032);
            var tail: vec2f = vec2f(-dir*0.085,towerY+0.008);
            var pLocal: vec2f = vec2f(dx,ray.y);
            var jib: f32 = 1.0-smoothstep(0.0032,0.0072,segDist2(pLocal,pivot,tip));
            var stay: f32 = 1.0-smoothstep(0.0016,0.0045,segDist2(pLocal,apex,tip));
            var counter: f32 = 1.0-smoothstep(0.0028,0.0065,segDist2(pLocal,apex,tail));
            var wire: f32 = (1.0-smoothstep(0.0014,0.0042,abs(dx-tip.x)))*smoothstep(0.03,0.05,ray.y)*(1.0-smoothstep(tip.y-0.004,tip.y+0.003,ray.y))*0.65;
            crane = max(max(leg,brace),max(cab,max(jib,max(stay,max(counter,wire)))))*baseCut*cDepth;
            var dTip: f32 = length((pLocal-tip)*vec2f(0.72,1.0));
            beacon = exp(-sq(dTip/0.014))*cDepth;
        } else {
            // Bridge shipbreaking gantry crane with twin splayed legs and horizontal girder.
            var beamY: f32 = 0.098+0.042*c2;
            var tFrac: f32 = clamp(ray.y/max(0.01,beamY),0.0,1.0);
            var legX: f32 = 0.098-0.018*tFrac;
            var legs: f32 = (1.0-smoothstep(0.006,0.012,abs(abs(dx)-legX)))*(1.0-smoothstep(beamY-0.004,beamY+0.005,ray.y));
            var girder: f32 = (1.0-smoothstep(0.165,0.185,abs(dx)))*(1.0-smoothstep(0.0065,0.0115,abs(ray.y-beamY)));
            var tx: f32 = dx-(c1-0.5)*0.12;
            var trolley: f32 = (1.0-smoothstep(0.022,0.030,abs(tx)))*(1.0-smoothstep(0.010,0.015,abs(ray.y-beamY-0.010)));
            var drop: f32 = (1.0-smoothstep(0.0016,0.0042,abs(tx)))*smoothstep(0.035,0.055,ray.y)*(1.0-smoothstep(beamY-0.003,beamY+0.003,ray.y))*0.58;
            crane = max(max(legs,girder),max(trolley,drop))*baseCut*cDepth;
            var dYard: f32 = length((vec2f(dx,ray.y)-vec2f(0.0,0.052))*vec2f(0.45,1.0));
            beacon = 0.65*exp(-sq(dYard/0.026))*cDepth;
        }
    }
    return vec3f(max(sil,crane),crane,beacon);
}

fn coastalFog(ray: vec3f) -> vec3f {
    var sunDir: vec3f = normalize(vec3f(0.49,0.62,-0.173));
    var sunDot: f32 = sat(dot(ray,sunDir));
    var skyLift: f32 = sat(1.62*ray.y);
    var coolFog: vec3f = vec3f(0.195,0.362,0.388);
    var litFog: vec3f = vec3f(0.355,0.538,0.506);
    var col: vec3f = mix(coolFog,litFog,0.32+0.68*sq(sunDot))*(0.78+0.96*skyLift);
    // Subtle warm sodium-ochre coastal scrapyard scatter low along the misty horizon.
    var horizWarm: f32 = exp(-sq((ray.y-0.022)/0.078))*(0.42+0.58*uniforms.mistDepth);
    col += vec3f(0.088,0.062,0.036)*horizWarm*(0.65+0.35*sunDot);
    // Soft fog-veiled far coastal silhouettes across open harbor flanks (zero bleed down narrow Z-corridor).
    var flankFade: f32 = smoothstep(0.18,0.54,abs(ray.x));
    if (flankFade > 0.001 && ray.y > -0.025 && ray.y < 0.28) {
        var distantYard: vec3f = coastalYard(ray);
        var veil: f32 = (0.44-0.18*uniforms.mistDepth)*flankFade;
        var silCol: vec3f = mix(vec3f(0.072,0.132,0.148),vec3f(0.105,0.168,0.176),0.4*sunDot);
        col = mix(col,silCol,distantYard.x*veil);
    }
    return col;
}

fn overcast(ray: vec3f, t: f32) -> vec3f {
    var p: vec2f = ray.xy/max(0.17,abs(ray.z));
    var wind: vec2f = vec2f(cos(t),sin(t));
    var warp: f32 = fbm(p*vec2f(2.71,4.37)+0.251*wind);
    var clouds: f32 = fbm(p*vec2f(4.731,9.31)+vec2f(warp*1.37)-0.16*wind);
    var sky: vec3f = mix(vec3f(0.191,0.421,0.439),vec3f(0.719,1.241,1.117),1.0-smoothstep(0.117,0.891,ray.y));
    var base: vec3f = sky*(0.371+0.519*clouds+0.847*warp);
    var motion: f32 = choirView();
    if (motion <= 0.0) { return base; }
    // Seam-free 360-degree Cartesian dome cloud projection (zero zenith pinch or ray.z=0 stripes).
    var dome: vec2f = ray.xz/(0.28+max(0.0,ray.y));
    var wind2: vec2f = vec2f(cos(2.0*t),sin(2.0*t));
    var domeWarp: f32 = skyFbm4(dome*0.86+0.19*wind);
    var cloudUV: vec2f = dome*1.92+vec2f(domeWarp*1.12,-domeWarp*0.88)-0.14*wind;
    var dMain: f32 = skyFbm5(cloudUV);
    var sunXZ: vec2f = normalize(vec2f(0.49,-0.173));
    var dSun: f32 = skyFbm4(cloudUV+sunXZ*0.24);
    var cloudLit: f32 = sat(0.5+2.35*(dMain-dSun));
    var scud: f32 = skyFbm4(dome*3.65+0.15*wind+0.07*wind2);
    var cloudFade: f32 = smoothstep(0.02,0.26,ray.y);
    var sunDir: vec3f = normalize(vec3f(0.49,0.62,-0.173));
    var sunDot: f32 = sat(dot(ray,sunDir));
    var zenithCol: vec3f = vec3f(0.145,0.325,0.352);
    var horizonCol: vec3f = vec3f(0.645,1.095,1.005);
    var domeSky: vec3f = mix(zenithCol,horizonCol,1.0-smoothstep(0.10,0.88,ray.y));
    var density: f32 = mix(0.62,0.36+0.54*dMain+0.58*domeWarp+0.18*scud,cloudFade);
    var bellyTint: vec3f = mix(vec3f(0.58,0.71,0.74),vec3f(1.16,1.18,1.08),cloudLit);
    var col: vec3f = domeSky*density*mix(vec3f(1.0),bellyTint,cloudFade*0.72);
    // Diffused silver-ochre overcast sun-break aligned with the ship hull key light.
    var sunBreak: f32 = pow(sunDot,4.0)*(0.38+0.62*cloudLit)*smoothstep(0.05,0.35,ray.y);
    col += vec3f(0.44,0.52,0.43)*sunBreak*(1.12-0.38*uniforms.mistDepth);
    // Distant coastal scrapyard sodium/rust horizon scatter.
    var yardGlow: f32 = exp(-sq((ray.y-0.055)/0.105))*(0.45+0.55*uniforms.mistDepth);
    col += vec3f(0.145,0.088,0.044)*yardGlow*(0.6+0.4*sunDot);
    // 360-degree far coastal headland, hulks, cranes, and foggy sodium warning beacons.
    if (ray.y > -0.025 && ray.y < 0.30) {
        var distantYard: vec3f = coastalYard(ray);
        var silMix: f32 = distantYard.x*(0.66-0.24*uniforms.mistDepth);
        var farSteel: vec3f = mix(vec3f(0.052,0.104,0.118),vec3f(0.118,0.196,0.206),0.38*uniforms.mistDepth+0.22*sunDot);
        col = mix(col,farSteel,silMix);
        var az: f32 = skyAzimuth(ray.xz);
        var pulse: f32 = 0.62+0.38*sin(2.0*t+3.0*az);
        col += vec3f(0.96,0.44,0.11)*distantYard.z*pulse*(0.38+0.62*uniforms.cutting)*(1.05-0.35*uniforms.mistDepth);
    }
    return mix(base,col,motion);
}

fn mist(ray: vec3f) -> vec3f {
    var base: vec3f = vec3f(0.247,0.437,0.431)*(0.811+sat(1.71*ray.y));
    var motion: f32 = choirView();
    if (motion <= 0.0) { return base; }
    return mix(base,coastalFog(ray),motion);
}

fn slab(e: vec3f, v: vec3f, r: vec3f) -> vec2f {
    var t: vec3f = -e*v;
    var b: vec3f = abs(v)*r;
    var a: vec3f = t-b;
    var h: vec3f = t+b;
    var nearD: f32 = max(a.x,max(a.y,a.z));
    var farD: f32 = min(h.x,min(h.y,h.z));
    if (nearD <= 0.0 || nearD > farD) { return vec2f(144.0); }
    return vec2f(nearD,farD);
}
// Clip a local steel assembly, retaining intervals that begin inside it.
fn ironSpan(origin: vec3f, invRay: vec3f, extent: vec3f) -> vec2f {
    var mid: vec3f = -origin*invRay;
    var halfRun: vec3f = abs(invRay)*extent;
    var lo: vec3f = mid-halfRun;
    var hi: vec3f = mid+halfRun;
    return vec2f(max(0.002,max(lo.x,max(lo.y,lo.z))),min(hi.x,min(hi.y,hi.z)));
}

// Rolled faces on the hoist, the block and its return hookArc.
fn craneRig(p: vec3f, h: f32, slide: f32, low: f32, spread: f32, fine: f32) -> f32 {
    var depth: f32 = abs(p.z);
    var foot: f32 = abs(p.x)+p.y*0.093;
    var run: f32 = p.x-slide;
    var lift: f32 = abs(run);
    var rope: f32 = max(min(lift,abs(lift-0.31))-fine,max(low-p.y,p.y-h));
    var block: f32 = max(max(lift-0.381,abs(p.y-low)-0.313),depth-0.217*spread);
    var hookArc: f32 = abs(length(vec2f(run,p.y-low+0.671))-0.237)-0.072;
    hookArc = max(hookArc,min(run,p.y-low+0.611));
    var neck: f32 = max(lift-0.061,abs(p.y-low+0.331)-0.241);
    var pulley: f32 = min(block,max(min(hookArc,neck),depth-0.064*spread));
    var truss: f32 = min(abs(foot-4.17-abs(center(p.y,2.47)))-0.079,abs(foot-4.217)-0.071);
    truss = min(truss,abs(center(p.y,1.235))-0.041);
    truss = max(truss,max(max(4.171-foot,foot-5.951),max(0.15-p.y,p.y-h)));
    var edge: f32 = abs(depth-0.413*spread);
    var bracing: f32 = max(truss*0.665,edge-0.051*spread);
    var strut: f32 = max(max(abs(foot-4.217)-0.063,depth-0.436*spread),abs(center(p.y,1.235))-0.043);
    bracing = min(bracing,max(strut,max(0.15-p.y,p.y-h)));
    var bars: f32 = min(abs(center(p.x,1.0)),abs(center(p.y-h-0.031,0.447)))-fine;
    bars = max(max(bars,abs(p.x)-7.31),max(h-p.y,p.y-h-1.413));
    bars = max(bars,abs(depth-0.861*spread)-fine*spread);
    var support: f32 = min(min(pulley,max(rope,depth-fine*spread)),min(bracing,bars));
    // Parabolic service leads. Bound their slope over the closest possible
    // interval so a crossing at the belly of either cable is not skipped.
    if (p.y>h-5.0 && p.x> -5.8 && p.x<slide+1.2) {
        var span: f32 = slide+4.61;
        var u: f32 = clamp((p.x+4.611)/span,0.0,1.0);
        var sag: f32 = 4.0*u*(1.0-u);
        var cable: f32 = min(abs(p.y-h+0.29+sag*2.713),abs(p.y-h+sag*3.737))-fine;
        var slope: f32 = 1.0+abs(1.0-2.0*u)*14.948/span;
        var divisor: f32 = slope+sqrt(slope*slope+59.792*abs(cable)/(span*span));
        var leads: f32 = max(2.0*cable/divisor,max(-p.x-4.611,p.x-slide));
        support = min(support,max(leads,depth-fine*spread));
    } else {
        support = min(support,max(max(h-3.93-p.y,-5.11-p.x),p.x-slide-0.53));
    }
    return support;
}

fn rigCrossing(q: vec3f, ray: vec3f, invRay: vec3f, limit: f32, h: f32, slide: f32, low: f32, spread: f32) -> vec2f {
    var span: vec2f = ironSpan(q-vec3f(0.0,0.5*h+0.71,0.0),invRay,vec3f(7.32,0.5*h+0.72,0.97*spread));
    var d: f32 = span.x;
    var stop: f32 = min(span.y,limit);
    if (d>=stop) { return vec2f(limit,0.0); }
    for (var j: i32 = 0; j<56; j++) {
        var p: vec3f = q+ray*d;
        var gap: f32 = craneRig(p,h,slide,low,spread,0.017+d*0.00067);
        if (gap<0.0011+d*0.000051) {
            var id: f32 = 4.0;
            if (abs(p.x)+0.093*p.y>4.15 && p.y<h) { id = 5.0; }
            return vec2f(d,id);
        }
        d += gap*0.92;
        if (d>=stop) { break; }
    }
    return vec2f(limit,0.0);
}

// Twin lattice faces on the mast and the tilted boom, joined by cross ties.
fn derrickSteel(p: vec3f, y: f32, spread: f32, fine: f32) -> f32 {
    var x: f32 = p.x;
    var u: f32 = p.y-y;
    var z: f32 = abs(p.z);
    var edge: f32 = abs(z-0.513*spread);
    var az: f32 = abs(x);
    var spine: f32 = abs(az-0.759)-0.071;
    var strut: f32 = abs(center(p.y-x*1.31,1.11))-0.113;
    var frame: f32 = max(az-0.831,min(spine,strut*0.605));
    var tower: f32 = max(frame,edge-0.072*spread);
    var crossbar: f32 = max(max(az-0.831,z-0.531*spread),abs(center(p.y,1.11))-0.047);
    var crossbrace: f32 = max(abs(az-0.766)-0.046,abs(center(p.y-p.z*1.11,1.11))*0.66-0.057);
    tower = min(tower,min(crossbar,max(z-0.55*spread,crossbrace)));
    tower = max(tower,max(u,-p.y));
    var track: f32 = abs(x+(u+2.31)*0.731);
    var rail: f32 = min(abs(track-0.57)-0.111,strut);
    var truss: f32 = max(track-0.717,rail);
    var boom: f32 = max(truss*0.604,abs(z-0.357*spread)-0.065*spread);
    var braceTie: f32 = max(max(track-0.671,z-0.384*spread),abs(center(u+2.31,1.11))-0.047);
    boom = max(min(boom,braceTie*0.8),max(-u-2.31,u-8.71));
    var cab: f32 = max(max(az-1.39,abs(u+2.71)-0.641),z-0.742*spread);
    var railings: f32 = max(max(az-1.39,max(-3.12-u,u)),min(abs(u+2.01),abs(center(x+0.41*p.y,1.53)))-0.041);
    cab = min(cab,max(railings*0.92,abs(z-0.651*spread)-0.037*spread));
    var mast: f32 = min(abs(az-0.37)-fine,max(az-0.37,abs(center(p.y+x*1.11,0.89))-fine));
    mast = max(max(mast*0.66,max(-u,u-3.11)),abs(z-0.213*spread)-fine*spread);
    var rope: f32 = max((abs(x+7.98*u/8.71)-fine)*0.73,max(-u,u-8.71));
    var stay: f32 = max((abs(u-3.11+x*0.703)-fine)*0.81,max(x,-7.97-x));
    var line: f32 = max(abs(x+7.97)-fine,max(-3.71-u,u-8.71));
    var cables: f32 = max(min(rope,min(stay,line)),z-fine*spread);
    var weight: f32 = max(max(abs(x+7.97)-0.41,abs(u-8.71)-0.241),z-0.43*spread);
    var r: f32 = length(vec2f(x+7.97,u+3.831));
    var pulley: f32 = max(min(r-0.181,abs(r-0.291)-0.039),z-0.118*spread);
    return min(min(tower,boom),min(min(cab,mast),min(cables,min(weight,pulley))));
}

fn derrickCrossing(eye: vec3f, ray: vec3f, invRay: vec3f, limit: f32, z: f32, spread: f32) -> f32 {
    var phase: f32 = saw(z,48.0);
    var side: f32 = 1.0-2.0*step(21.0,phase);
    var y: f32 = 12.11+0.161*phase;
    var org: vec3f = vec3f(eye.x*side-(5.17+0.079*phase),eye.y,eye.z-z);
    var orientation: vec3f = vec3f(side,1.0,1.0);
    var span: vec2f = ironSpan(org-vec3f(-3.7,0.5*y+4.5,0.0),invRay*orientation,vec3f(5.11,0.5*y+4.51,0.75*spread));
    var stop: f32 = min(span.y,limit);
    var d: f32 = span.x;
    if (d>=stop) { return limit; }
    var pen: f32 = max(0.00093,0.83*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.31));
    for (var j: i32 = 0; j<64; j++) {
        var p: vec3f = org+ray*orientation*d;
        var gap: f32 = derrickSteel(p,y,spread,clamp(d*pen,0.031,0.23));
        if (gap<0.0011+d*0.00007) { return d; }
        d += gap*0.92;
        if (d>=stop) { break; }
    }
    return limit;
}

fn craneHit(eye: vec3f, ray: vec3f, end: f32, t: f32, spread: f32) -> vec3f {
    var result: vec3f = vec3f(end,0.0,0.0);
    var oz: f32 = eye.z;
    var v: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    // Traverse the yard in ray order. Keep world z for the fixed rigging and
    // compare positive depth along that traversal for the early outs.
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var baseZ: f32 = 19.71+24.0*heading*floor(((oz-19.71)*heading+2.5)/24.0);
    for (var i: i32 = 0; i < 6; i++) {
        var z: f32 = baseZ+24.0*heading*f32(i);
        if ((z-oz)*heading < -2.51) { continue; }
        if ((z-oz)*heading-1.41 > abs(ray.z)*result.x) { break; }
        var flip: f32 = 1.0-2.0*step(24.0,saw(z,48.0));
        var height: f32 = 10.97+0.59*flip;
        var slide: f32 = 2.43*flip+1.13*sin(t);
        var low: f32 = height-3.91+0.431*sin(2.0*t);
        var q: vec3f = eye-vec3f(0.0,0.0,z);
        var d: f32 = slab(q-vec3f(0.0,height,0.0),v,vec3f(9.31,0.721,0.931)).x;
        if (d < result.x) { result = vec3f(d,1.0,height); }
        d = slab(q-vec3f(slide,height+0.317,0.0),v,vec3f(1.491,1.413,1.127)).x;
        if (d < result.x) { result = vec3f(d,2.0,height); }
        var side: f32 = (2.0*step(0.0,eye.x+ray.x*max(0.0,(z-oz)*heading)*abs(v.z))-1.0);
        for (var leg: i32 = 0; leg<2; leg++) {
            if (leg!=0) {
                if (spread<=0.0) { break; }
                side = -side;
            }
            var s: vec3f = vec3f(q.x-side*(5.731-0.093*q.y),q.y-0.5*height,q.z);
            var tilt: f32 = ray.x+side*0.093*ray.y;
            var u: vec3f = vec3f((2.0*step(0.0,tilt)-1.0)/max(0.000001,abs(tilt)),v.y,v.z);
            d = slab(s,u,vec3f(0.381,0.5*height,0.611)).x;
            if (d < result.x) { result = vec3f(d,3.0,height); }
        }
        if (spread>0.0) {
            var brace: vec2f = rigCrossing(q,ray,v,result.x,height,slide,low,spread);
            if (brace.y>0.0) { result = vec3f(brace,height); }
            continue;
        }
        d = (z-oz)*v.z;
        if (d <= 0.0 || d >= result.x) { continue; }
        var p: vec2f = eye.xy+ray.xy*d;
        var x: f32 = abs(p.x)+p.y*0.093;
        var aa: f32 = 0.017+d*0.00067;
        var lift: f32 = abs(p.x-slide);
        var line: f32 = abs(lift-0.31);
        if (p.y > low && p.y < height && min(line,lift) < aa) { result = vec3f(d,4.0,height); }
        var block: f32 = max(lift-0.381,abs(p.y-low)-0.313);
        var hook: f32 = abs(length(vec2f(lift,p.y-low+0.671))-0.237)-0.072;
        if (block < 0.0 || (hook < 0.0 && (p.x < slide || p.y < low-0.611)) || (lift < 0.061 && abs(p.y-low+0.331)<0.241)) { result = vec3f(d,4.0,height); }
        if (abs(p.x)<7.31 && p.y > height && p.y < height+1.413) {
            if (abs(center(p.x,1.0)) < aa || abs(center(p.y-height-0.031,0.447)) < aa) { result = vec3f(d,4.0,height); }
        }
        if (x > 4.171 && x < 5.951 && p.y > 0.15 && p.y < height) {
            var truss: f32 = abs(x-4.17-abs(center(p.y,2.47)));
            if (truss < 0.079 || abs(x-4.217) < 0.071 || abs(center(p.y,1.235)) < 0.041) { result = vec3f(d,5.0,height); }
        }
        var along: f32 = (p.x+4.611)/(slide+4.61);
        if (along > 0.0 && along < 1.0) {
            var depth: f32 = 4.0*along*(1.0-along);
            if (min(abs(p.y-height+0.29+depth*2.713),abs(p.y-height+depth*3.737)) < aa) { result = vec3f(d,4.0,height); }
        }
    }
    return result;
}
fn hoist(p: vec3f, id: f32, height: f32, dist: f32, t: f32) -> vec3f {
    var a: f32 = abs(center(p.z-19.71,24.0));
    var beam: f32 = abs(p.y-height);
    var color: vec3f = vec3f(1.031,0.231,0.023);
    if (id > 3.5 && id < 4.5) { color = vec3f(0.019,0.031,0.029); }
    var localZ: f32 = center(p.z-19.71,24.0);
    var runoff: f32 = rustNoise(vec2f(p.y*1.23+0.51*localZ,p.x+0.41*localZ),261.0);
    var albedo: vec3f = oxidize(vec3f(localZ,1.36*p.y+0.15*p.x,p.x+0.71*localZ),color,0.091,dist);
    albedo *= smoothstep(0.21,0.53,runoff)*0.69+0.21;
    var flank: f32 = abs(center(p.x+0.371,1.53));
    var bolt: f32 = length(vec2f(flank-0.075,abs(center(p.y,0.19))));
    albedo += vec3f(0.29,0.16,0.031)*bell(42.0*(bolt-0.025));
    var ridge: f32 = min(abs(beam-0.631),abs(center(p.x+0.371,1.53)));
    albedo *= 1.0-0.73*bell(ridge*21.71);
    if (id > 1.5 && id < 2.5 && p.y > height+0.341) {
        var glazing: f32 = abs(center(p.x,0.71));
        var lamp: f32 = 0.61+0.391*sin(p.x*5.71);
        if (glazing<0.291 && beam<1.31 && beam>0.511) {
            albedo = vec3f(0.013,0.061,0.079)*lamp;
            albedo += vec3f(0.217,0.081,0.011)*lamp*bell((beam-1.13)*13.31);
        }
        if (abs(beam-0.43)<0.071) { albedo *= 0.111; }
    }
    var brightness: f32 = 0.19+0.87*smoothstep(0.577,0.611,a);
    if (id < 1.5 && beam > 0.691) { brightness *= 0.31; }
    if (rigChanged()) {
        var spread: f32 = choirView();
        var corrugation: f32 = abs(center(localZ,0.311));
        var flange: f32 = bell((a-0.835)*33.0);
        var crossTie: f32 = bell(center(p.x+0.371,1.53)*18.0);
        if (id<1.5 && beam>0.691) {
            var bottom: f32 = 0.31+0.83*flange+0.47*crossTie+0.19*bell(corrugation*33.0);
            brightness = mix(brightness,bottom,spread);
        }
        if (id>1.5 && id<2.5 && beam>1.08 && p.y<height) {
            var boss: f32 = length(vec2f(center(p.x-2.43*(height-10.97)/0.59-1.13*sin(t),0.62),localZ));
            brightness += spread*(0.14+0.23*bell((boss-0.219)*48.0));
        }
    }
    return albedo*brightness+0.11*torch(p,t);
}
fn derricks(eye: vec3f, ray: vec3f, dist: f32, spread: f32) -> f32 {
    var closest: f32 = dist;
    var invRay: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    for (var i: i32 = 0; i < 9; i++) {
        if (spread<=0.0 && i==7) { break; }
        var f: f32 = f32(i);
        var z: f32 = 2.31+16.0*heading*(f+floor((eye.z-2.31)*heading/16.0));
        if (spread>0.0) {
            if ((z-eye.z)*heading< -0.76) { continue; }
            if ((z-eye.z)*heading-0.76>abs(ray.z)*closest) { break; }
            closest = derrickCrossing(eye,ray,invRay,closest,z,spread);
            continue;
        }
        var d: f32 = (z-eye.z)*heading/max(0.04,abs(ray.z));
        if (d <= 0.0 || d >= closest) { continue; }
        var p: vec2f = eye.xy+ray.xy*d;
        var phase: f32 = saw(z,48.0);
        var side: f32 = 1.0-2.0*step(21.0,phase);
        var y: f32 = 12.11+0.161*phase;
        var x: f32 = p.x*side-(5.17+0.079*phase);
        var tower: f32 = abs(x)-0.831;
        var track: f32 = abs(x+(p.y-y+2.31)*0.731);
        var strut: f32 = abs(center(p.y-x*1.31,1.11));
        var lift: f32 = y+8.71;
        var fine: f32 = max(0.031,d*max(0.00093,0.83/min(uniforms.resolution.y,uniforms.resolution.x*1.31)));
        var rig: f32 = abs(x+7.98*(p.y-y)/8.71);
        var upper: f32 = abs(center(x+0.41*p.y,1.53));
        if (p.y > y && p.y < lift && rig < fine) { closest = d; }
        if (p.y > y && p.y < y+3.11) {
            var mast: f32 = abs(x)-0.37;
            var brace: f32 = abs(center(p.y+x*1.11,0.89));
            if (abs(mast) < fine || (mast < 0.0 && brace < fine)) { closest = d; }
        }
        if (x < 0.0 && x > -7.97 && abs(p.y-y-3.11+x*0.703) < fine) { closest = d; }
        if (abs(x+7.97)<0.41 && abs(p.y-lift)<0.241) { closest = d; }
        if (p.y > y-3.12 && p.y < y && abs(x)<1.39 && min(abs(p.y-y+2.01),upper)<0.041) { closest = d; }
        var truss: bool = (abs(tower) < 0.141 || abs(track-0.57) < 0.111 || strut < 0.113);
        var pulley: f32 = length(vec2f(x+7.97,p.y-y+3.831));
        if (pulley < 0.181 || abs(pulley-0.291) < 0.039) { closest = d; }
        if ((tower < 0.0 && p.y <= y && truss) || (track < 0.717 && p.y > y-2.31 && p.y < lift && truss) ||
            (abs(x)<1.39 && abs(p.y-y+2.71)<0.641) || (abs(x+7.97)<fine && p.y > y-3.71 && p.y < lift)) { closest = d; }
    }
    return closest;
}

fn loopWire(p: vec3f) -> f32 {
    var plane: vec2f = turn(p.xz,0.391);
    var a: vec2f = vec2f(plane.x,max(abs(center(p.y,0.773))-0.111,0.0));
    var b: vec2f = vec2f(plane.y,max(abs(center(p.y-0.3865,0.773))-0.111,0.0));
    var link1: f32 = length(vec2f(length(a)-0.133,plane.y));
    var link2: f32 = length(vec2f(length(b)-0.133,plane.x));
    return min(link1,link2)-0.047;
}
fn anchorChain(eye: vec3f, ray: vec3f, field: vec4f, t: f32) -> vec4f {
    if (ray.x > -0.041) { return field; }
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var start: f32 = 4.791+24.0*heading*floor(((eye.z-4.791)*heading+0.241)/24.0);
    for (var j: i32 = 0; j < 4; j++) {
        var z: f32 = start+24.0*heading*f32(j);
        if ((z-eye.z)*heading > min(61.0,field.a*abs(ray.z)+0.37)) { break; }
        var org: vec3f = eye-vec3f(-3.491,0.0,z);
        var bounds: vec2f = slab(org-vec3f(0.0,4.97,0.0),(2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001)),vec3f(0.231,4.973,0.231));
        if (bounds.x >= field.a) { continue; }
        var d: f32 = bounds.x;
        for (var k: i32 = 0; k < 22; k++) {
            if (d > bounds.y || d > field.a) { break; }
            var p: vec3f = org+ray*d;
            var s: f32 = loopWire(p);
            if (s < 0.0021+0.00071*d) {
                var e: vec3f = vec3f(0.0041,0.0,0.0);
                var n: vec3f = normalize(vec3f(loopWire(p+e),loopWire(p+e.yxy),loopWire(p+e.yyx))-vec3f(s)+vec3f(0.000001));
                var rust: f32 = fbm(vec2f(p.y*17.31,p.x*23.31+p.z*18.0));
                var col: vec3f = mix(vec3f(0.027,0.031,0.039),vec3f(0.439,0.137,0.031),smoothstep(0.493,0.817,rust));
                col *= 0.31+sat(dot(n,normalize(vec3f(1.131,0.97,-0.31))));
                col += vec3f(0.49,0.71,0.681)*pow(sat(reflect(ray,n).y),7.0);
                var haze: f32 = smoothstep(18.0,49.0,d);
                return vec4f(mix(col,field.rgb,haze),d);
            }
            d += s*0.911;
        }
    }
    return field;
}

// The hawsers sit in uneven turns. Pack nearby windings into one
// distance query, and resolve individual twisted wires at the hit.
fn winding(v: vec3f) -> f32 {
    var p: vec2f = v.xz*vec2f(1.0,0.81);
    var h: f32 = v.y-0.07-0.089*p.y-0.164*p.x*p.y;
    var level: f32 = clamp(floor(h*8.0+0.5),0.0,3.0);
    var radius: f32 = length(p)+0.039*level*p.x+0.099*p.y*p.x+0.031*level;
    var coil: f32 = clamp(floor((radius-0.531)*8.0+0.5),0.0,2.0);
    return length(vec2f(radius-0.531-coil*0.125,h-level*0.125))-0.066;
}
fn tailWire(p: vec3f) -> f32 {
    var plane: vec2f = turn(p.xz,0.391);
    var y1: f32 = abs(abs(p.y)-0.3865);
    var y2: f32 = abs(p.y-0.773*clamp(floor(p.y/0.773+0.5),-1.0,1.0));
    var a: f32 = length(vec2f(plane.x,max(y2-0.111,0.0)))-0.133;
    var b: f32 = length(vec2f(plane.y,max(y1-0.111,0.0)))-0.133;
    return min(length(vec2f(a,plane.y)),length(vec2f(b,plane.x)))-0.047;
}
// A loose tail of the anchor chain folds back on the dock.
fn chainDistance(p: vec3f) -> f32 {
    var sag: f32 = abs(p.x)*0.11;
    var a: vec3f = vec3f(p.z+0.141*p.x,p.x,p.y-0.113-sag);
    var b: vec3f = vec3f(p.z-0.41-0.27*p.x,p.x+0.247,p.y-0.141+sag);
    var tail: f32 = min(tailWire(a),tailWire(b));
    var c: vec3f = vec3f(p.x*0.751-p.z*0.66,p.z*0.751+p.x*0.66,p.y-0.301+0.18*abs(p.x));
    return min(tail,tailWire(c));
}
fn bearing(y: f32, x: f32) -> f32 {
    if (abs(x)<0.0000001) { return 1.570796327*(step(0.0,y)-step(y,0.0)); }
    return atan2(y,x);
}
fn hawser(eye: vec3f, ray: vec3f, bg: vec4f, t: f32) -> vec4f {
    if (ray.y >= -0.023 || abs(ray.x)<0.08) { return bg; }
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var offset: f32 = mix(4.791,4.09,step(0.0,side));
    var spacing: f32 = 24.0;
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    var ao: f32 = 1.0;
    for (var i: i32 = 0; i < 3; i++) {
        var z: f32 = offset+spacing*heading*(f32(i)+floor(((eye.z-offset)*heading+1.3)/spacing));
        if ((z-eye.z)*heading > min(bg.a*abs(ray.z),21.0)+1.3) { break; }
        var x: f32 = mix(-3.491,2.77+0.27*sin(z*0.39269908),step(0.0,side));
        var origin: vec3f = eye-vec3f(x,0.0,z);
        var foot: vec3f = origin+bg.a*ray;
        var r: f32 = length(foot.xz*vec2f(1.0,0.81));
        ao = min(ao,1.0-0.87*bell(max(0.0,abs(r-0.61)-0.19)*5.7)*bell(foot.y*5.1));
        var span: vec2f = slab(origin-vec3f(0.0,0.271,0.0),inv,vec3f(1.24,0.451,1.31));
        var d: f32 = span.x;
        var stopD: f32 = min(bg.a,span.y);
        for (var j: i32 = 0; j < 32; j++) {
            if (d > stopD) { break; }
            var p: vec3f = origin+d*ray;
            var s: f32 = 0.0;
            if (side < 0.0) { s = chainDistance(p); } else { s = winding(p); }
            if (s < 0.001+0.0006*d) {
                var e: vec3f = vec3f(0.003,0.0,0.0);
                if (side < 0.0) {
                    var normal: vec3f = normalize(vec3f(chainDistance(p+e),chainDistance(p+e.yxy),chainDistance(p+e.yyx))-vec3f(s)+vec3f(0.000001));
                    var scale: f32 = fbm(p.xy*12.81+vec2f(7.1*p.z,17.1*p.z));
                    var iron: vec3f = mix(vec3f(0.023,0.033,0.039),vec3f(0.401,0.133,0.071),smoothstep(0.41,0.83,scale));
                    iron *= 0.21+sat(normal.y+normal.x*0.7);
                    iron += vec3f(0.49,0.69,0.741)*pow(sat(reflect(ray,normal).y),8.0);
                    return vec4f(mix(iron*smoothstep(0.0,0.39,p.y),mist(ray),smoothstep(6.0,23.0,d)),d);
                }
                var n: vec3f = normalize(vec3f(winding(p+e),winding(p+e.yxy),winding(p+e.yyx))-vec3f(s)+vec3f(0.000001));
                var v: vec3f = normalize(vec3f(-0.6561*p.z,0.0,p.x));
                var angle: f32 = bearing(p.z*0.81,p.x);
                var twist: f32 = angle*79.0+5.0*bearing(n.y,dot(n,vec3f(v.z,0.0,-v.x)));
                var wire: f32 = (1.0-smoothstep(5.0,14.0,d))*cos(twist);
                var w: vec3f = normalize(n+v*0.37*wire);
                var gleam: f32 = pow(sat(reflect(ray,w).y),6.0);
                var grit: f32 = noise2(vec2f(p.x-p.z,p.y+p.z)*135.0);
                var c: vec3f = vec3f(0.093,0.071,0.048)*(0.81+0.63*w.y+wire*0.39)*(0.31+grit);
                c += vec3f(0.481,0.611,0.641)*gleam*(0.31+grit);
                c += torch(eye+d*ray,t)*0.131*sat(w.x);
                return vec4f(mix(c*(0.29+0.71*smoothstep(0.0,0.31,p.y)),mist(ray),smoothstep(6.0,23.0,d)),d);
            }
            d += s*0.79;
        }
    }
    return vec4f(bg.rgb*ao,bg.a);
}
fn scrapMetal(eye: vec3f, ray: vec3f, background: vec4f, t: f32) -> vec4f {
    if (ray.y > 0.13 || abs(ray.x) < 0.046) { return background; }
    var result: vec4f = background;
    var begin: f32 = floor(eye.z/2.0);
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var contact: f32 = 1.0;
    var nearest: f32 = background.a;
    var side: f32 = (2.0*step(0.0,ray.x)-1.0);
    for (var i: i32 = 0; i < 20; i++) {
        var k: f32 = begin+heading*(f32(i)-1.0);
        var z: f32 = (k+0.51)*2.0;
        var reach: f32 = (z-eye.z)*heading;
        if (reach-1.91 > nearest*abs(ray.z)) { break; }
        var id: f32 = saw(k,24.0);
        var seed: f32 = hashCell(vec2i(vec2f(id,side)));
        var rand: f32 = hashCell(vec2i(vec2f(id,13.0*side)));
        var x: f32 = (2.117+2.49*seed)*side;
        var r: f32 = 0.043+0.191*rand;
        var pos: vec3f = vec3f(x,0.721*r,z);
        var d: f32 = reach/max(0.06,abs(ray.z));
        var delta: vec3f = eye+d*ray-pos;
        if (abs(delta.x) > 3.91 || abs(delta.y) > 1.47) { continue; }
        var angle: f32 = 2.611*(seed-0.51);
        var q: vec3f = eye-pos;
        var local: vec2f = turn(q.xz,angle);
        var dir: vec2f = turn(ray.xz,angle);
        var tilt: f32 = (0.411-rand)*0.39;
        var p: vec3f = vec3f(turn(vec2f(local.x,q.y),tilt),local.y);
        var v: vec3f = vec3f(turn(vec2f(dir.x,ray.y),tilt),dir.y);
        var inv: vec3f = (2.0*step(vec3f(0.0),v)-vec3f(1.0))/max(abs(v),vec3f(0.000001));
        var extent: f32 = 0.171+0.931*hashCell(vec2i(vec2f(id,7.0*side)));
        var localGround: vec3f = p+v*background.a;
        var ao: f32 = length(max(abs(localGround.xz)-vec2f(extent,r),vec2f(0.0)));
        var coverage: f32 = 1.0-smoothstep(28.0,34.0,reach);
        if (coverage <= 0.0) { break; }
        contact = min(contact,1.0-0.931*coverage*bell(4.611*ao)*bell(0.921*localGround.y));
        var best: f32 = nearest;
        var gain: f32 = 0.431;
        var edge: f32 = 0.0;
        if (seed < 0.71) {
            var sizes: vec3f = vec3f(extent,0.871*r,0.047);
            var web: f32 = slab(p,inv,sizes).x;
            var top: f32 = slab(p-vec3f(0.0,r,0.0),inv,vec3f(extent,0.023,r)).x;
            var bottom: f32 = slab(p+vec3f(0.0,r,0.0),inv,vec3f(extent,0.031,r)).x;
            best = min(top,min(web,bottom));
            if (best >= nearest) { continue; }
            var surf: vec3f = p+best*v;
            if (abs(surf.x)>extent-0.037) { gain = 1.241; }
            if (top <= min(web,bottom)) { gain = 1.617; }
            edge = 0.071*bell((abs(surf.z)-r)*41.7);
        } else {
            var a: f32 = dot(v.xy,v.xy);
            var b: f32 = dot(p.xy,v.xy);
            var c: f32 = dot(p.xy,p.xy)-r*r;
            var disc: f32 = b*b-a*c;
            if (disc < 0.0) { continue; }
            var shell: f32 = (-b-sqrt(disc))/max(a,0.000001);
            var cap: f32 = (-(2.0*step(0.0,v.z)-1.0)*extent-p.z)*inv.z;
            var pipe: f32 = max(shell,cap);
            if (pipe <= 0.0 || pipe >= best) { continue; }
            var surf: vec3f = p+pipe*v;
            if (abs(surf.z)>extent+0.001 || length(surf.xy)>r+0.001) { continue; }
            best = pipe;
            gain = 0.71+0.531*surf.y/r+0.281*sin(surf.z*51.7);
            if (pipe == cap) {
                gain = 0.041+1.171*smoothstep(0.831,0.961,length(surf.xy)/r);
            }
            edge = 0.071*bell((abs(surf.z)-extent)*41.7);
        }
        var h: vec3f = eye+ray*best;
        var tex: vec3f = p+best*v;
        var grain: f32 = noise2(tex.xy*87.31+vec2f(tex.z*63.19,tex.z*51.71));
        var scab: f32 = fbm(tex.xy*7.71+vec2f(6.731*tex.z,-4.31*tex.z));
        var color: vec3f = mix(vec3f(0.021,0.031,0.039),vec3f(0.491,0.13,0.027),sat((scab+seed-0.931)*1.37));
        color = color*gain*(0.331+grain)*(0.341+0.691*smoothstep(0.0,0.37,h.y));
        var fog: f32 = 1.0-exp(-sq(best/33.0));
        var nick: f32 = bell((scab-0.611)*33.71);
        var cOut: vec3f = mix(color+vec3f(edge*grain)+vec3f(0.211,0.091,0.031)*nick*grain+torch(h,t)*0.09,mist(ray),fog);
        nearest = best;
        // Fade visibility and the depth used by mist and reflections
        // before the next row of offcuts enters the sliding window.
        result = mix(background,vec4f(cOut,best),coverage);
    }
    if (result.a == background.a) { return vec4f(result.rgb*contact,result.a); }
    return result;
}

// Planar reflection from below the wet gravel. The same ship, crane,
// arc and sky are visible in the shallow pools, even off screen.
fn outlook(eye: vec3f, ray: vec3f, t: f32) -> vec4f {
    var hull: vec2f = hitShips(eye,ray,114.0);
    // Blend in the depth of the rigging only once its near and far
    // intersections can be distinguished at the back of the yard.
    var motion: f32 = choirView();
    var weight: f32 = smoothstep(0.015,0.19,motion);
    var layer: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i < 2; i++) {
        var spread: f32 = 0.0;
        if (i>0 || weight>=1.0) { spread = motion; }
        var hit: vec3f = craneHit(eye,ray,hull.x,t,spread);
        var tower: f32 = derricks(eye,ray,hit.x,spread);
        var p: vec3f = eye+hit.x*ray;
        var c: vec3f = vec3f(0.0);
        var d: f32 = hit.x;
        if (tower < d) {
            c = vec3f(0.019,0.037,0.049);
            d = tower;
        } else if (hit.y > 0.0) { c = hoist(p,hit.y,hit.z,d,t); }
        else if (hull.y > 0.0) { c = plate(p,hull.y,d,t); }
        else { c = mist(ray); }
        var haze: f32 = 1.0-exp(-0.00049*d*d*(0.231+uniforms.mistDepth));
        c = mix(c,mist(ray),haze);
        if (d > 67.0) {
            var backdrop: vec3f = mix(mist(ray),overcast(ray,t),smoothstep(0.031,0.37,ray.y));
            c = mix(c,backdrop,smoothstep(67.0,91.0,d));
        }
        var sampleHit: vec4f = vec4f(c,d);
        if (i>0) { layer = mix(layer,sampleHit,weight); }
        else { layer = sampleHit; }
        if (weight<=0.0 || weight>=1.0) { break; }
    }
    return anchorChain(eye,ray,layer,t);
}
fn track(eye: vec3f, ray: vec3f, ground: f32, pool: vec3f, t: f32) -> vec4f {
    var p: vec3f = eye+ray*ground;
    var ax: f32 = abs(p.x);
    var d: f32 = ground;
    var grit: f32 = rustNoise(vec2f(21.01*p.x,p.z),1197.0);
    var grit2: f32 = rustNoise(vec2f(41.071*p.x,p.z),2016.0);
    var gravel: f32 = rustLayer(vec2f(p.x*1.831,p.z),149.0);
    var oily: f32 = rustLayer(vec2f(p.x*0.73,p.z),21.0);
    var hollow: f32 = smoothstep(0.84,1.77,ax);
    var basin: f32 = 0.37*gravel+0.59*oily+0.098*grit+0.091*hollow+0.45*(uniforms.wetness-0.79);
    var water: f32 = smoothstep(0.523,0.559,basin);
    var c: vec3f = vec3f(0.113,0.093,0.071)*sq(grit2*gravel+0.18);
    var facets: f32 = smoothstep(0.61,0.93,grit)*sq(grit2);
    c += (vec3f(0.33,0.41,0.421)+pool)*facets;
    var meniscus: f32 = bell((basin-0.526)*81.0);
    var oil: vec3f = vec3f(0.5)+0.5*cos(vec3f(0.0,2.09,4.18)+vec3f(oily*65.1+gravel*7.1));
    var slick: f32 = smoothstep(0.64,0.81,oily)*smoothstep(0.61,0.77,basin);
    c = mix(c,vec3f(0.006,0.009,0.013)+oil*0.137*slick,0.91*water);
    var fresnel: f32 = 0.419+0.91*pow(1.0-abs(ray.y),3.0);
    var sleeperBed: f32 = smoothstep(0.371,0.871,ax);
    var broken: f32 = mix(0.19+0.511*grit*grit2,1.0,sleeperBed);
    c += pool*(0.027+water*fresnel+0.43*meniscus+0.37*sq(grit2)*sq(gravel))*broken;
    var top: f32 = (0.119-eye.y)/ray.y;
    var q: vec3f = eye+top*ray;
    var width: f32 = 1.061+0.071*grit;
    if (abs(q.x)<width) {
        var shift: f32 = center(q.z,0.6)*(2.0*step(0.0,ray.z)-1.0);
        var front: f32 = top+(-0.171-shift)/max(0.000001,abs(ray.z));
        var tie: f32 = top;
        if (shift < -0.171) { tie = front; }
        if (shift > 0.171) { tie += (0.429-shift)/max(0.000001,abs(ray.z)); }
        if (tie < ground) {
            var h: vec3f = eye+ray*tie;
            var edge: f32 = abs(center(h.z,0.6));
            var old: f32 = rustNoise(vec2f(h.x*5.0,h.z),1367.0);
            var notch: f32 = abs(abs(h.x)-0.683);
            c = vec3f(0.081,0.063,0.051)*(0.39+old);
            var cut: f32 = rustNoise(vec2f(0.61*h.x,h.z),2931.0);
            c *= (0.41+0.91*cut)*smoothstep(0.0,0.031,0.177-edge);
            c += pool*(0.043+0.577*sq(cut)*sq(old))*uniforms.wetness;
            c *= 0.73+0.47*grit2;
            if (notch < 0.161) {
                c = vec3f(0.031,0.029,0.031)*(0.31+old)+pool*0.11;
                var bolt: f32 = length(vec2f(notch-0.117,edge));
                c += vec3f(0.281,0.311,0.331)*bell((bolt-0.027)*93.0);
            }
            c *= 0.191+0.81*smoothstep(0.091,0.119,h.y);
            d = tie;
        }
    }
    var motion: f32 = choirView();
    if (ax < 1.61 || motion>0.0) {
        var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
        var rel: vec3f = vec3f((abs(p.x)-0.681)-ground*abs(ray.x),eye.y-0.181,0.0);
        rel.x = (2.0*step(0.0,p.x)-1.0)*eye.x-0.681;
        var inv2: vec3f = vec3f(inv.x*(2.0*step(0.0,p.x)-1.0),inv.y,inv.z);
        var web: f32 = slab(rel,inv2,vec3f(0.017,0.109,171.0)).x;
        var cap: f32 = slab(rel-vec3f(0.0,0.097,0.0),inv2,vec3f(0.053,0.037,171.0)).x;
        var rail: f32 = min(web,cap);
        // On a lateral crossing either rail can be nearer than the ballast.
        if (motion>0.0) {
            rel.x = -rel.x-1.362;
            inv2.x = -inv2.x;
            var otherWeb: f32 = slab(rel,inv2,vec3f(0.017,0.109,171.0)).x;
            var otherCap: f32 = slab(rel-vec3f(0.0,0.097,0.0),inv2,vec3f(0.053,0.037,171.0)).x;
            rail = min(rail,min(otherWeb,otherCap));
        }
        if (rail < d && rail<144.0) {
            var h: vec3f = eye+ray*rail;
            var edge: f32 = abs(abs(h.x)-0.681);
            if (motion>0.0) {
                grit = mix(grit,rustNoise(vec2f(21.01*h.x,h.z),1197.0),motion);
                grit2 = mix(grit2,rustNoise(vec2f(41.071*h.x,h.z),2016.0),motion);
            }
            var dark: f32 = rustNoise(vec2f(h.y*19.73,h.z),75.0);
            c = vec3f(0.093,0.031,0.011)*(0.31+grit+dark);
            var glint: f32 = smoothstep(0.279,0.316,h.y);
            c += vec3f(0.373,0.621,0.691)*glint*(0.391+0.23*grit2);
            c += vec3f(1.617,1.891,1.791)*bell((edge-0.043)*231.71)*glint;
            c += vec3f(0.237,0.331,0.331)*bell((h.y-0.25)*137.7);
            d = rail;
        }
    }
    var fog: f32 = 1.0-exp(-0.00071*d*d*(uniforms.mistDepth+0.11));
    fog = max(fog,smoothstep(66.0,93.0,d));
    return vec4f(mix(c,mist(ray),fog),d);
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = clockPhase();
    if (ray.y < -0.008) {
        var d: f32 = -eye.y/ray.y;
        var p: vec3f = eye+d*ray;
        if (abs(p.x) > 2.71) {
            var occluder: vec4f = outlook(eye,ray,t);
            if (occluder.a < d) { return scrapMetal(eye,ray,occluder,t); }
        }
        var mirror: vec3f = vec3f(eye.x,-eye.y,eye.z);
        var reflected: vec3f = vec3f(ray.x,-ray.y,ray.z);
        var rough: f32 = rustNoise(vec2f(31.411*p.x,p.z),711.0);
        var chop: f32 = rustNoise(vec2f(5.411*p.x,p.z),121.0);
        reflected = normalize(reflected+vec3f(0.0031*(rough-0.5),0.005*(chop-0.5),0.0));
        if (choirView()>0.0) {
            var ripple: f32 = rustNoise(vec2f(p.x*23.7+0.35*sin(t),p.z+0.099*cos(t)),446.0);
            var lateral: f32 = rustNoise(vec2f(p.x*3.6+0.07*cos(t*2.0),p.z),73.0);
            reflected = normalize(reflected+vec3f(0.008*(ripple-0.5),0.007*(lateral-0.5),0.0)*choirView()*uniforms.wetness);
        }
        var pool: vec4f = outlook(mirror,reflected,t);
        var wet: vec4f = track(eye,ray,d,pool.rgb,t);
        return hawser(eye,ray,scrapMetal(eye,ray,anchorChain(eye,ray,wet,t),t),t);
    }
    return scrapMetal(eye,ray,outlook(eye,ray,t),t);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
