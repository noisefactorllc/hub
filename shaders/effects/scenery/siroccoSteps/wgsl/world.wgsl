// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    sunlight: f32,
    ripples: f32,
    wind: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stoneTex: texture_2d<f32>;
@group(0) @binding(2) var wavesTex: texture_2d<f32>;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(5) var lightTex: texture_2d<f32>;
@group(0) @binding(6) var faceTex: texture_2d<f32>;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
var<private> moved: bool;
var<private> viewShift: f32;
var<private> baseEye: vec3f;
var<private> sunDirection: vec3f;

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

// 0 in the original shot, 1 after the first degrees of a turn.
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

fn camera() -> vec3f {
    var t: f32 = fract(uniforms.time)*6.28318531;
    return vec3f(4.517+0.637*(uniforms.travel-0.5)+0.081*cos(t*2.0),1.311+0.491*uniforms.altitude+0.055*cos(t*3.0),3.1+10.3*uniforms.approach+0.39*sin(t));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = fract(uniforms.time)*6.28318531;
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.33);
    film = turn(film,0.013*sin(t+1.1));
    var yz: vec2f = turn(vec2f(film.y,0.967),-0.071-0.049*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.232-0.057*(uniforms.travel-0.5));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = baseEye;
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.5);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The court is alike on both sides of its middle. A ray that turns back runs
// forward through the mirrored half.
fn faced(v: vec3f, back: f32) -> vec3f {
    return vec3f(v.xy,v.z*(1.0-2.0*back));
}

// Distance from the middle of the court.
fn along(z: f32) -> f32 {
    if (!moved) { return z; }
    return abs(z);
}

// A high eye sees farther over the desert.
fn sight(height: f32) -> f32 {
    if (!moved) { return 1.0; }
    return 1.0+0.05*max(0.0,height-16.0);
}

// How far an eye has left the court, upward or through walls and gates.
fn outside(eye: vec3f) -> f32 {
    if (!moved) { return 0.0; }
    return max(smoothstep(12.0,18.0,eye.y),max(smoothstep(9.8,11.5,abs(eye.x)),smoothstep(49.0,54.0,abs(eye.z))));
}

fn arch(p: vec2f, r: f32) -> f32 {
    var v: vec2f = vec2f(abs(p.x)+0.51*r,max(0.0,p.y));
    return length(v)-1.51*r;
}

fn stoneAt(uv: vec2f) -> vec4f {
    // Interpolate the periodic stone field explicitly for both texture backends.
    var texel: vec2f = fract(uv)*512.0-vec2f(0.5);
    var c: vec2i = vec2i(floor(texel));
    var f: vec2f = fract(texel);
    var p: vec2i = vec2i(fract((vec2f(c)+vec2f(0.5))/512.0)*512.0);
    var h: vec2i = vec2i(fract((vec2f(c)+vec2f(1.5))/512.0)*512.0);
    var a: vec4f = mix(textureLoad(stoneTex,p,0),textureLoad(stoneTex,vec2i(h.x,p.y),0),f.x);
    var b: vec4f = mix(textureLoad(stoneTex,vec2i(p.x,h.y),0),textureLoad(stoneTex,h,0),f.x);
    return mix(a,b,f.y);
}

fn triangle(a: f32) -> f32 { return abs(fract(a)-0.5); }
fn stepHeight(z: f32, bank: f32) -> f32 {
    return 0.189+3.84*bank+0.32*floor(24.0*triangle((z+4.4*bank)/8.8)+0.5);
}

// A pointed vault is the intersection of two round shoulders above
// parallel jambs. Exit the first shoulder or strike the recessed wall.
fn reveal(p: vec2f, v: vec2f, r: f32, depth: f32) -> f32 {
    var endT: f32 = min(depth,(r-p.x)/max(0.00001,v.x));
    if (p.y+endT*v.y<=0.0) { return endT; }
    var a: f32 = max(0.000001,dot(v,v));
    for (var i: i32 = 0; i<2; i++) {
        var s: vec2f = p+vec2f((f32(i)-0.5)*1.02*r,0.0);
        var b: f32 = dot(s,v);
        var c: f32 = dot(s,s)-sq(1.51*r);
        var disc: f32 = b*b-a*c;
        var hit: f32 = (sqrt(max(0.0,disc))-b)/a;
        if (hit>=0.0 && p.y+hit*v.y>=0.0) { endT = min(endT,hit); }
    }
    return max(0.0,endT);
}

// Ray distance, face, rounded edge, local cavity light.
// Walk the treads inside the short interval bounded by each gallery wall.
fn masonry(ro: vec3f, rd: vec3f, farT: f32) -> vec4f {
    var capT: f32 = min(farT,(48.0-ro.z)/rd.z);
    var side: f32 = (2.0*step(0.0,rd.x)-1.0);
    var dx: f32 = max(0.0001,abs(rd.x));
    var inv: vec3f = vec3f(1.0)/max(abs(rd),vec3f(0.0001));
    for (var k: i32 = 0; k < 3; k++) {
        var bank: f32 = f32(k);
        var width: f32 = mix(1.27,0.437,step(0.0,side));
        var inner: f32 = mix(5.91,8.407,step(0.0,side))+width*bank;
        var lo: f32 = (inner-side*ro.x)/dx;
        var hi: f32 = min(capT,lo+width/dx);
        if (lo >= capT) { break; }
        var ahead: bool = true;
        if (moved) {
            if (hi<=0.0) { continue; }
            ahead = lo>0.0;
            lo = max(0.0,lo);
        }
        var q: vec3f = ro+rd*lo;
        var base: f32 = 0.189+3.84*bank;
        if (q.y > base+3.86 && rd.y >= 0.0) { continue; }
        var start: f32 = lo;
        var stride: f32 = 8.8/24.0;
        var index: f32 = floor((q.z+4.4*bank)/stride+0.5);

        if (q.y < base+0.05 && k > 0 && ahead) {
            // Alcoves belonging to the tier just below this gallery.
            var center: f32 = (fract((q.z+4.4*bank)/8.8+0.5)-0.5)*8.8;
            var recess: f32 = arch(vec2f(center,q.y-base+1.44),0.74);
            if (recess < 0.0) {
                var inside: f32 = reveal(vec2f(center,q.y-base+1.44),rd.zy,0.74,0.93*inv.x);
                if (lo+inside >= capT) { break; }
                return vec4f(lo+inside,4.0,-recess,0.071+0.39*exp(-3.0*select(1.0,abs(rd.x),COURT!=0)*inside));
            }
            return vec4f(lo,1.0,min(abs(recess),abs(q.y-base)),0.71);
        }
        for (var i: i32 = 0; i < 134; i++) {
            if (start >= hi) { break; }
            var height: f32 = stepHeight(index*stride-4.4*bank,bank);
            var nextZ: f32 = (index+0.5)*stride-4.4*bank;
            var nextT: f32 = min(hi,(nextZ-ro.z)*inv.z);
            var y: f32 = ro.y+rd.y*start;
            if (y <= height) {
                var pos: vec3f = ro+rd*start;
                var edge: f32 = min(height-y,0.5*stride-abs(pos.z+4.4*bank-index*stride));
                var depth: f32 = abs(pos.x)-inner;
                var occlusion: f32 = 0.58+0.42*smoothstep(0.0,0.62,width-depth);
                if (i > 0) {
                    return vec4f(start,3.0,min(height-y,depth),occlusion);
                }
                var opening: f32 = 8.8*(fract((pos.z+4.4*bank)/8.8+0.5)-0.5);
                var arcade: f32 = arch(vec2f(opening,pos.y-base-1.41),0.96);
                if (arcade < 0.0 && pos.y < height-0.21) {
                    var recess: f32 = reveal(vec2f(opening,pos.y-base-1.41),rd.zy,0.96,1.13*inv.x);
                    if (start+recess>=capT) { break; }
                    return vec4f(start+recess,4.0,abs(arcade),0.05+0.45*exp(-3.7*select(1.0,abs(rd.x),COURT!=0)*recess));
                }
                return vec4f(start,1.0,min(min(height-y,abs(arcade)),edge+0.21),occlusion);
            }
            if (rd.y < -0.0001) {
                var topT: f32 = (ro.y-height)*inv.y;
                if (topT >= start && topT < nextT) {
                    var pos: vec3f = ro+rd*topT;
                    var zEdge: f32 = stride*0.5-abs(pos.z+4.4*bank-index*stride);
                    var depth: f32 = abs(pos.x)-inner;
                    var ao: f32 = smoothstep(0.0,0.32,width-depth);
                    return vec4f(topT,2.0,min(zEdge,depth),0.44+0.56*ao);
                }
            }
            index += 1.0;
            start = nextT;
        }
    }
    for (var j: i32 = 0; j < 3; j++) {
        var layer: f32 = f32(j);
        var dist: f32 = (9.72+layer*0.51-side*ro.x)/dx;
        if (dist >= capT) { break; }
        if (dist<=0.0 && moved) { continue; }
        var p: vec3f = ro+rd*dist;
        var z: f32 = along(p.z)/5.13+0.5;
        var x: f32 = (fract(z)-0.5)*5.13;
        var top: f32 = 15.37+0.81*step(0.61,fract(z*5.0))+2.97*hashCell(vec2i(vec2f(floor(z),side)));
        var arc: f32 = arch(vec2f(x,p.y-14.03),1.66-0.14*layer);
        if (p.y < top && (p.y < 11.63 || arc > 0.0)) {
            return vec4f(dist,5.0,min(abs(arc),top-p.y),1.0-0.17*layer);
        }
    }
    // A stepped reveal, a deep vaulted throat, and an opening to the dunes.
    for (var i: i32 = 0; i < 6; i++) {
        var j: f32 = f32(i);
        var z: f32 = 48.0+0.38*j+0.14*j*j;
        var d: f32 = (z-ro.z)*inv.z;
        if (d <= 0.0) { continue; }
        if (d >= farT) { break; }
        var p: vec3f = ro+rd*d;
        var outer: f32 = abs(p.x);
        var cap: f32 = 20.81+0.97*step(0.41+0.39*hashCell(vec2i(vec2f(floor(p.x*0.93),j+0.317))),fract(p.x*0.93))+0.53*noise2(p.xz)+0.42*hashCell(vec2i(vec2f(floor(p.x*0.93),j)));
        if (outer > 7.29) { cap -= 2.38; }
        if (outer > 10.51) { cap += 3.51; }
        var w: f32 = 4.64-0.281*min(3.0,j);
        var opening: f32 = arch(vec2f(p.x,p.y-9.36+0.38*min(j,3.0)),w);
        // From outside, the gates are as wide as the building.
        if (moved && outer>mix(70.0,13.4,viewShift)) { continue; }
        if (p.y < cap && opening > 0.0) { return vec4f(d,6.0,min(opening,cap-p.y),0.17+0.83*exp(-0.71*j)); }
    }
    return vec4f(farT,0.0,0.0,1.0);
}

// The galleries under an eye that looks across them from above: only their
// treads and the risers along the court can be seen.
fn nearGallery(ro: vec3f, rd: vec3f, farT: f32) -> vec4f {
    var side: f32 = 1.0-2.0*step(0.0,rd.x);
    var dx: f32 = max(0.0001,abs(rd.x));
    var inv: vec3f = vec3f(1.0)/max(abs(rd),vec3f(0.0001));
    var capT: f32 = min(farT,(48.0-ro.z)/rd.z);
    for (var k: i32 = 2; k >= 0; k--) {
        var bank: f32 = f32(k);
        var width: f32 = mix(1.27,0.437,step(0.0,side));
        var inner: f32 = mix(5.91,8.407,step(0.0,side))+width*bank;
        var start: f32 = max(0.0,(side*ro.x-inner-width)/dx);
        var hi: f32 = min(capT,(side*ro.x-inner)/dx);
        if (start>=hi) { continue; }
        if (rd.y>=0.0 && ro.y>4.4+3.84*bank) { continue; }
        var stride: f32 = 8.8/24.0;
        if (rd.y< -0.0001) { start = max(start,(ro.y-4.2-3.84*bank)*inv.y); }
        var index: f32 = floor((ro.z+rd.z*start+4.4*bank)/stride+0.5);
        for (var i: i32 = 0; i < 134; i++) {
            if (start >= hi) { break; }
            var height: f32 = stepHeight(index*stride-4.4*bank,bank);
            var nextT: f32 = min(hi,((index+0.5)*stride-4.4*bank-ro.z)*inv.z);
            var y: f32 = ro.y+rd.y*start;
            var depth: f32 = side*(ro.x+rd.x*start)-inner;
            if (y <= height) { return vec4f(start,3.0,min(height-y,depth),0.58+0.42*smoothstep(0.0,0.62,width-depth)); }
            if (rd.y < -0.0001) {
                var topT: f32 = (ro.y-height)*inv.y;
                if (topT >= start && topT < nextT) {
                    var pos: vec3f = ro+rd*topT;
                    var zEdge: f32 = stride*0.5-abs(pos.z+4.4*bank-index*stride);
                    depth = abs(pos.x)-inner;
                    return vec4f(topT,2.0,min(zEdge,depth),0.44+0.56*smoothstep(0.0,0.32,width-depth));
                }
            }
            index += 1.0;
            start = nextT;
        }
    }
    return vec4f(farT,0.0,0.0,1.0);
}

// The building from outside: its walls, the walk behind the parapet, the
// roofs of the gates, and the gate that faces the eye.
fn shell(ro: vec3f, rd: vec3f, farT: f32) -> vec4f {
    var hit: vec4f = vec4f(farT,0.0,0.0,1.0);
    var inv: vec3f = (2.0*step(vec3f(0.0),rd)-vec3f(1.0))/max(abs(rd),vec3f(0.0000001));
    if (ro.z< -48.0) {
        for (var i: i32 = 5; i >= 0; i--) {
            var j: f32 = f32(i);
            var d: f32 = (-48.0-0.38*j-0.14*j*j-ro.z)*inv.z;
            if (d<=0.0 || d>=hit.x) { continue; }
            var p: vec3f = ro+rd*d;
            var cap: f32 = 20.81+0.97*step(0.41+0.39*hashCell(vec2i(vec2f(floor(p.x*0.93),j+0.317))),fract(p.x*0.93))+0.53*noise2(p.xz)+0.42*hashCell(vec2i(vec2f(floor(p.x*0.93),j)));
            if (abs(p.x)>7.29) { cap -= 2.38; }
            var opening: f32 = arch(vec2f(p.x,p.y-9.36+0.38*min(j,3.0)),4.64-0.281*min(3.0,j));
            if (p.y<cap && p.y>0.9 && opening>0.0 && abs(p.x)<13.4) { hit = vec4f(d,6.0,min(opening,cap-p.y),0.71); }
        }
    }
    for (var i: i32 = 0; i < 2; i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        if (side*rd.x>=0.0) { continue; }
        var d: f32 = (side*11.35-ro.x)*inv.x;
        var p: vec3f = ro+rd*d;
        var z: f32 = abs(p.z)/5.13+0.5;
        var top: f32 = 15.37+0.81*step(0.61,fract(z*5.0));
        if (d>0.0 && d<hit.x && abs(p.z)<48.4 && p.y<top && p.y>0.9) { hit = vec4f(d,5.0,min(0.6,top-p.y),0.93); }
        d = (side*13.4-ro.x)*inv.x;
        p = ro+rd*d;
        if (d>0.0 && d<hit.x && abs(abs(p.z)-50.9)<2.6 && p.y<18.6 && p.y>0.9) { hit = vec4f(d,5.0,min(0.6,18.6-p.y),0.93); }
    }
    if (rd.y<0.0) {
        var d: f32 = (14.9-ro.y)*inv.y;
        var p: vec3f = ro+rd*d;
        var walk: f32 = min(abs(p.x)-9.76,11.35-abs(p.x));
        if (d>0.0 && d<hit.x && walk>0.0 && abs(p.z)<48.4) { hit = vec4f(d,2.0,walk,0.44+0.56*smoothstep(0.0,0.3,walk)); }
        d = (18.6-ro.y)*inv.y;
        p = ro+rd*d;
        var roof: f32 = min(13.4-abs(p.x),2.6-abs(abs(p.z)-50.9));
        if (d>0.0 && d<hit.x && roof>0.0) { hit = vec4f(d,2.0,roof,0.93); }
    }
    return hit;
}

fn quay(ro: vec3f, rd: vec3f, farT: f32) -> vec4f {
    var closest: vec4f = vec4f(farT,0.0,0.0,1.0);
    if (rd.y > 0.081 && ro.y > 1.26) { return closest; }
    var distanceX: f32 = max(0.0001,abs(rd.x));
    for (var m: i32 = 0; m < 8; m++) {
        var j: i32 = m;
        var side: f32 = (2.0*step(0.0,rd.x)-1.0);
        var way: f32 = 1.0;
        if (m>3) {
            // An eye over a bank sees that bank as well.
            if (!moved || side*ro.x> -5.0) { break; }
            j = m-4;
            side = -side;
            way = -1.0;
        }
        var lateral: vec3f = vec3f(side*ro.x,ro.y,ro.z);
        var forward: vec3f = vec3f(way*distanceX,rd.y,rd.z);
        var inverseDir: vec3f = (2.0*step(vec3f(0.0),forward)-vec3f(1.0))/max(abs(forward),vec3f(0.0000001));
        var tier: f32 = f32(j);
        if (side>0.0 && j>0) { continue; }
        var baseX: f32 = 5.033+0.315*tier;
        var rise: f32 = 0.177+tier*0.227;
        var lo: f32 = max(0.0,(baseX-0.067-lateral.x)/distanceX);
        var hi: f32 = (baseX+1.06-lateral.x)/distanceX;
        if (way<0.0) {
            lo = max(0.0,(lateral.x-baseX-1.06)/distanceX);
            hi = (lateral.x-baseX+0.067)/distanceX;
        }
        if (rd.y < -0.001) { lo = max(lo,(ro.y-rise-0.043)/(-rd.y)); }
        if (lo > closest.x || ro.z+rd.z*lo > 48.0) { continue; }
        var span: f32 = 1.13+0.12*tier;
        var z0: f32 = floor((ro.z+rd.z*lo+0.29*tier)/span);
        if (moved && ro.z+rd.z*lo<0.0) { z0 = -1.0-floor((0.29*tier-ro.z-rd.z*lo)/span); }
        for (var i: i32 = 0; i < 46; i++) {
            var id: f32 = z0+f32(i);
            var z: f32 = (id+0.5)*span-0.29*tier;
            var beyond: f32 = z;
            if (id<0.0) {
                // Behind the middle the blocks lie mirrored.
                id = -1.0-id;
                beyond = (id+0.5)*span-0.29*tier;
                z = -beyond;
            }
            if (z>48.0 || z-0.5*span>ro.z+rd.z*min(closest.x,hi)) { break; }
            var r: f32 = hashCell(vec2i(vec2f(id,11.0*tier+side)));
            var chip: f32 = hashCell(vec2i(vec2f(id+7.0,5.0*tier)));
            var top: f32 = rise+0.069*(r-0.5);
            if (tier > 0.5 && triangle((beyond+3.46)/8.8) < 0.23) { continue; }
            var low: vec3f = vec3f(baseX-0.059*chip,-0.31,z-0.5*span+0.006);
            var width: f32 = 0.38;
            if (j == 0) { width = 1.06; }
            var high: vec3f = vec3f(baseX+width,top,z+0.5*span-0.002);
            var nearP: vec3f = min((low-lateral)*inverseDir,(high-lateral)*inverseDir);
            var farP: vec3f = max((low-lateral)*inverseDir,(high-lateral)*inverseDir);
            var d: f32 = max(nearP.x,max(nearP.y,nearP.z));
            var endT: f32 = min(farP.x,min(farP.y,farP.z));
            if (d < 0.0001 || d >= min(endT,closest.x)) { continue; }
            var pos: vec3f = lateral+d*forward;
            var wx: f32 = pos.x-low.x;
            var wy: f32 = top-pos.y;
            var wz: f32 = min(pos.z-low.z,high.z-pos.z);
            var rough: f32 = noise2((vec2f(pos.x,along(pos.z))+vec2f(pos.y))*19.53);
            var cut: f32 = 0.007+0.047*sq(rough)+0.018*chip;
            var erosion: f32 = max(0.0,cut-min(wx+wy,min(wz+wx,wz+wy)));
            var dt: f32 = erosion / max(0.32,distanceX-rd.y);
            if (d+dt >= endT) { continue; }
            var face: f32 = 7.0;
            var rim: f32 = min(wy,wz);
            if (nearP.y == d) { face = 8.0; rim = min(wx,wz); }
            if (nearP.z == d) { face = 9.0; rim = min(wx,wy); }
            closest = vec4f(d+dt,face,max(0.0,rim-cut*0.63),0.69+0.31*chip);
        }
    }
    return closest;
}

// Clip the tread against the worn arris and the broken end grain.
// A second facet bevels the lip nearest the water.
fn chamfer(clipT: vec2f, d: f32, rate: f32) -> vec2f {
    var span: vec2f = clipT;
    if (rate>0.000001) { span.x = max(span.x,-d/rate); }
    else if (rate< -0.000001) { span.y = min(span.y,-d/rate); }
    else if (d<0.0) { span.y = -1.0; }
    return span;
}

fn stairs(ro: vec3f, rd: vec3f, farT: f32) -> vec4f {
    var best: vec4f = vec4f(farT,0.0,0.0,1.0);
    if (rd.x<0.0001 && (!moved || ro.x<5.5)) { return best; }
    var inv: vec3f = (2.0*step(vec3f(0.0),rd)-vec3f(1.0))/max(abs(rd),vec3f(0.0000001));
    for (var i: i32 = 0; i<3; i++) {
        var rank: f32 = f32(i);
        var wall: f32 = 5.617+0.917*rank;
        var level: f32 = 0.567+0.381*rank;
        var start: f32 = (wall-0.041-ro.x)*inv.x;
        var over: f32 = (wall+1.021-ro.x)*inv.x;
        if (moved) {
            var swap: f32 = start;
            start = max(0.0,min(swap,over));
            over = max(swap,over);
            if (over<=0.0 || start>=best.x) { continue; }
        }
        if (start>=best.x || ro.z+start*rd.z>47.9) { break; }
        if (rd.y< -0.00001) { start = max(start,(level+0.051-ro.y)*inv.y); }
        else if (ro.y+start*rd.y>level+0.051) { continue; }
        var len: f32 = 1.793+0.181*rank;
        var offset: f32 = 0.831*rank;
        var k: f32 = floor((ro.z+rd.z*start+offset)/len);
        if (moved && ro.z+rd.z*start<0.0) { k = -1.0-floor((offset-ro.z-rd.z*start)/len); }
        for (var j: i32 = 0; j<29; j++) {
            var index: f32 = k+f32(j);
            var z: f32 = index*len-offset;
            if (index<0.0) {
                index = -1.0-index;
                z = offset-(index+1.0)*len;
            }
            if (z>47.89 || z>ro.z+rd.z*min(best.x,over)) { break; }
            var s: f32 = hashCell(vec2i(vec2f(index,rank+0.41)));
            var h: f32 = hashCell(vec2i(vec2f(rank,index+1.71)));
            var low: vec3f = vec3f(wall+0.081*(s-0.5),-0.19,z+0.007);
            var top: vec3f = vec3f(wall+1.021,level+0.097*(h-0.5),min(z+len-0.003,48.0));
            var a: vec3f = (low-ro)*inv;
            var b: vec3f = (top-ro)*inv;
            var first: vec3f = min(a,b);
            var last: vec3f = max(a,b);
            var nearT: f32 = max(first.x,max(first.y,first.z));
            var endT: f32 = min(last.x,min(last.y,last.z));
            if (nearT>=min(best.x,endT) || endT<=0.0) { continue; }
            var foot: vec3f = ro+rd*nearT;
            var beds: vec2f = vec2f(along(foot.z)+17.0*rank,0.21*foot.x+foot.y);
            var grit: f32 = noise2(18.1*beds);
            var damage: f32 = noise2(3.631*beds+vec2f(0.731*grit));
            var chip: f32 = 0.021+0.121*sq(sq(damage))+0.017*grit+0.019*s;
            var span: vec2f = vec2f(nearT,endT);
            span = chamfer(span,ro.x-low.x+top.y-ro.y-chip,rd.x-rd.y);
            span = chamfer(span,ro.x-low.x+0.41*(top.y-ro.y)-chip*0.673,rd.x-0.41*rd.y);
            span = chamfer(span,ro.x-low.x+ro.z-low.z-0.57*chip,rd.x+rd.z);
            span = chamfer(span,ro.x-low.x+top.z-ro.z-0.57*chip,rd.x-rd.z);
            span = chamfer(span,top.y-ro.y+ro.z-low.z-0.71*chip,rd.z-rd.y);
            span = chamfer(span,top.y-ro.y+top.z-ro.z-0.71*chip,-rd.z-rd.y);
            if (span.x<=0.0 || span.x>=min(best.x,span.y)) { continue; }
            var p: vec3f = ro+rd*span.x;
            var edge: f32 = min(p.z-low.z,top.z-p.z);
            var face: f32 = 7.0;
            var rim: f32 = min(top.y-p.y,edge);
            if (nearT==first.y) { face = 8.0; rim = min(p.x-low.x,edge); }
            if (nearT==first.z) { face = 9.0; rim = min(top.y-p.y,p.x-low.x); }
            if (span.x>nearT+0.00001) { face = 10.0; rim = 0.014*grit; }
            best = vec4f(span.x,face,max(0.0,rim-0.71*chip),0.617+0.39*h);
            break;
        }
    }
    return best;
}

fn trace(origin: vec3f, rd: vec3f, limit: f32) -> vec4f {
    if (origin.z > 54.0) { return vec4f(limit,0.0,0.0,1.0); }
    var ro: vec3f = origin;
    var farT: f32 = limit;
    var skip: f32 = 0.0;
    var cover: vec4f = vec4f(limit,0.0,0.0,1.0);
    if (moved && (origin.y>14.0 || abs(origin.x)>9.7 || origin.z< -48.0)) {
        // Outside, the building comes first. Then the ray enters the court.
        cover = shell(origin,rd,limit);
        if (origin.z< -47.99) { skip = (-47.99-origin.z)/rd.z; }
        if (skip>=cover.x) { return cover; }
        ro += rd*skip;
        farT = cover.x-skip;
    }
    var hit: vec4f = masonry(ro,rd,farT);
    if (moved && ro.x*rd.x< -5.9*abs(rd.x)) {
        var under: vec4f = nearGallery(ro,rd,hit.x);
        if (under.x < hit.x) { hit = under; }
    }
    var lip: vec4f = quay(ro,rd,hit.x);
    if (lip.x < hit.x) { hit = lip; }
    var stair: vec4f = stairs(ro,rd,hit.x);
    if (stair.x < hit.x) { hit = stair; }
    if (hit.y<0.5 || skip+hit.x>=cover.x) { return cover; }
    return vec4f(hit.x+skip,hit.yzw);
}

fn filigree(q: vec2f) -> f32 {
    var p: vec2f = abs(fract(q)-vec2f(0.5));
    var star: f32 = min(abs(max(p.x,p.y)-0.34),abs((p.x+p.y)*0.7071-0.34));
    var dotwork: f32 = abs(length(p)-0.186);
    return 1.0-smoothstep(0.006,0.061,min(star,dotwork));
}

fn chiseledStepwellStone(p: vec3f, n: vec3f, cut: vec4f, grain: vec4f, pointing: f32, carving: f32, lip: f32, wet: f32, lit: f32, occlusion: f32, ao: f32, broad: f32, warm: vec3f, inside: f32) -> vec3f {
    var honeyGold: vec3f = vec3f(1.16, 0.72, 0.30);
    var burntSienna: vec3f = vec3f(0.46, 0.19, 0.065);
    var stone: vec3f = mix(burntSienna, honeyGold, sat(0.24 + 0.68 * cut.x + 0.14 * broad));
    stone *= (0.42 + 0.52 * cut.g + 0.44 * grain.g) * (0.26 + 0.74 * pointing);
    stone *= (1.0 - 0.68 * carving + 0.64 * lip) * (1.0 - 0.46 * wet);
    var share: f32 = 0.26 + 0.34 * broad;
    var coolShadowAmb: vec3f = mix(vec3f(0.11, 0.14, 0.21), mix(vec3f(0.52, 0.29, 0.13), vec3f(0.0), inside), share) + warm;
    var emeraldWaterBounce: vec3f = vec3f(0.04, 0.26, 0.22) * exp(-0.55 * max(0.0, p.y)) * (0.65 + 0.35 * sat(-n.y + 0.4));
    var directSun: vec3f = vec3f(5.85, 2.95, 0.92) * lit * occlusion * ao;
    var shadowAO: f32 = 0.12 + 0.88 * smoothstep(0.0, 1.12, ao);
    var col: vec3f = stone * ((coolShadowAmb + emeraldWaterBounce) * shadowAO + directSun);
    if (COURT==0) { col += vec3f(1.15, 0.74, 0.30) * (0.22 + 0.65 * wet) * sq(grain.z) * ao * (0.4 + 0.6 * lit); }
    return col;
}
fn backlitSilkBanner(id: f32, u: f32, v: f32, fold: f32, thread: f32, side: f32) -> vec3f {
    var deepCrimson: vec3f = vec3f(0.311, 0.001, 0.0031);
    var saffronSilk: vec3f = vec3f(0.631, 0.009, 0.002);
    var dye: vec3f = mix(deepCrimson, saffronSilk, smoothstep(0.25, 0.88, id));
    var clothFold: f32 = sat(0.45 + 0.55 * cos(fold) + 0.22 * cos(2.8 * fold));
    var weave: f32 = 0.72 + 0.38 * noise2(vec2f(52.0 * u, 144.0 * v));
    var sunSide: f32 = 0.36 + 0.84 * step(side, 0.0);
    var col: vec3f = dye * (0.16 + 1.65 * sq(clothFold)) * weave * sunSide;
    col += vec3f(0.613, 0.037, 0.002) * pow(1.0 - clothFold, 1.8) * sunSide * 0.42;
    col += vec3f(0.79, 0.213, 0.019) * sq(thread) * sq(v) * sunSide * 0.68;
    return col;
}

// Quartz sand and iron run through the riser and tread continuously.
fn coping(p: vec3f, rd: vec3f, face: f32, rim: f32, exposed: f32, dist: f32, warm: vec3f) -> vec3f {
    var q: vec2f = vec2f(0.97*p.z+0.31*p.y-0.17*p.x,0.91*p.x+0.97*p.y+0.379*p.z);
    var along: f32 = dot(p,vec3f(0.137,0.73,0.113));
    var block: vec4f = stoneAt(0.157*q+vec2f(0.43*exposed));
    var grit: vec4f = stoneAt(0.37*q+vec2f(0.031*block.g));
    var facing: f32 = abs(rd.x);
    if (face==8.0) { facing = abs(rd.y); }
    var cone: f32 = dist/(max(0.069,facing)*select(min(uniforms.resolution.y,uniforms.resolution.x*1.33),120.0,COURT!=0));
    var keep: f32 = 1.0-smoothstep(0.0057,0.041,cone);
    grit = mix(vec4f(0.511,0.517,0.5,0.051),grit,0.231+0.769*keep);
    block = mix(vec4f(0.511,0.517,0.5,0.051),block,0.571+0.429*keep);
    var pore: f32 = smoothstep(0.27,0.451,grit.g-0.073*block.a+0.053*block.z);
    var broken: f32 = 1.0-0.31*grit.a-0.51*block.a;
    var beds: f32 = noise2(vec2f(1.43*p.z,along*51.0+0.93*block.y));
    var damage: f32 = sat(0.79*block.x+0.47*block.g+0.117*beds-0.31);
    var stone: vec3f = mix(vec3f(0.233,0.078,0.031),vec3f(0.931,0.49,0.197),damage);
    var wet: f32 = 1.0-smoothstep(0.147,0.331,p.y+0.12*(block.x-0.5));
    var upward: f32 = 0.0;
    if (face==8.0) { upward = 1.0; }
    if (face==10.0) { upward = 0.417; }
    var n: f32 = sat(upward+0.43*(block.z-0.5)+0.431*(grit.y-0.5));
    var slope: f32 = 0.279+1.179*n;
    var shade: f32 = smoothstep(0.0,0.237,fract((p.y-0.133)/0.381));
    var ao: f32 = mix(0.31+0.69*shade,1.0,upward);
    var lip: f32 = exp(-16.71*rim);
    var grain: f32 = 0.811+0.317*grit.z;
    var col: vec3f = stone*(0.49+0.63*pore)*(0.471+0.81*block.g)*grain*broken;
    col *= ao*exposed*(warm+vec3f(0.719*slope+0.117*lip))*(1.0-0.47*wet);
    var toe: f32 = step(0.11,p.y)*step(p.y,0.23);
    var glint: f32 = pow(sat(grit.y+0.21*block.z),7.0)*smoothstep(0.117,0.491,grit.x);
    if (COURT==0) {
        col += vec3f(1.731,0.981,0.431)*glint*(0.217*lip+0.471*wet+0.317*n);
        col += vec3f(0.051,0.083,0.091)*wet*sq(1.0-abs(rd.y))*(0.35+0.53*glint+0.11*toe);
    }
    var weathering: f32 = noise2(q*1.19+vec2f(0.37*block.y));
    var cutEdge: f32 = smoothstep(0.019,0.137,abs(weathering-0.51+0.097*grit.g));
    col *= 0.651+0.237*cutEdge+0.217*weathering;
    col += vec3f(0.971,0.531,0.231)*slope*lip*sq(0.17+block.x);
    return col;
}

// The guide stands still in the court. It looks along the water from behind the
// middle, above the galleries, and shows both banks.
const COURT_EYE: vec3f = vec3f(0.0,16.5,-9.5);
// The right half of the light is for faces that are too narrow for the guide.
// There all stone of the banks receives light as a riser does, and all stone of
// the quay as the side of a step does.
var<private> narrow: bool = false;
var<private> receiver: vec2i = vec2i(-1);
fn nm_gi_size() -> vec2i { return vec2i(textureDimensions(faceTex,0)); }
fn nm_gi_texel(p: vec2i) -> vec4f {
    var q: vec2i = p;
    if (narrow) { q.x += vec2i(textureDimensions(lightTex,0)).x-vec2i(textureDimensions(faceTex,0)).x; }
    return textureLoad(lightTex,q,0);
}
fn nm_gi_normal(p: vec2i) -> vec3f {
    let face: vec4f = textureLoad(faceTex,p,0);
    if (narrow && (receiver.x<0 || (p.x==receiver.x && p.y==receiver.y))) {
        if (face.w>0.5) { return vec3f(select(-1.0,1.0,2*p.x<nm_gi_size().x),0.0,0.0); }
        return vec3f(0.0,0.0,-1.0);
    }
    return face.xyz;
}
fn nm_gi_parallel() -> bool { return false; }
fn nm_gi_forward() -> vec3f { return vec3f(0.0,-0.358368,0.93358); }
fn nm_gi_right() -> vec3f { return vec3f(1.25,0.0,0.0); }
fn nm_gi_up() -> vec3f { return vec3f(0.0,1.026938,0.394205); }
#include "shared/gi.wgsl"

// The direction of a face in the half ahead.
fn facing(side: f32, m: f32) -> vec3f {
    if (m==2.0 || m==8.0) { return vec3f(0.0,1.0,0.0); }
    if (m==3.0 || m==6.0 || m==9.0) { return vec3f(0.0,0.0,-1.0); }
    if (m==10.0) { return vec3f(-0.7071068*side,0.7071068,0.0); }
    return vec3f(-side,0.0,0.0);
}

// Light that the stone of the court sends to a place, over all of its faces.
fn courtLight(p: vec3f, rd: vec3f, m: f32) -> vec3f {
    var place: vec3f = p;
    if (m==3.0) {
        // A riser that looks away from the middle lies in no view of the guide.
        // Each flight has its mirror image on the other side of a landing.
        if (rd.z<0.0) { place.z = abs(8.8*floor(p.z/4.4+0.5)-p.z); }
        // The guide shows too little in front of the nearest flights. The same
        // flights stand again behind them.
        if (place.z<8.8) { place.z += 8.8; }
    }
    // Behind the quay the guide shows the foot of the wall too narrow.
    if (m==1.0 && p.x>0.0) { place.y = max(place.y,2.4); }
    place -= COURT_EYE;
    let depth: f32 = dot(place,nm_gi_forward());
    let uv: vec2f = vec2f(place.x/1.25,dot(place,nm_gi_up())/1.21)/depth*0.5+vec2f(0.5);
    narrow = m==3.0 || m==7.0;
    // The gather finds less of the light that comes along the court.
    var gain: f32 = select(1.64,2.87,m==3.0);
    // High up the shaded wall less light arrives than the guide finds.
    if (p.x>5.0 && m!=3.0 && m!=6.0) { gain *= mix(1.0,0.72,smoothstep(7.0,13.0,p.y)); }
    // The ends of the quay are too narrow as well. They take the light of its top.
    return gain*nm_gi_upsample(uv,depth,facing(2.0*step(0.0,p.x)-1.0,select(m,8.0,m==9.0)));
}

fn carved(p: vec3f, rd: vec3f, hit: vec4f, t: f32) -> vec3f {
    var m: f32 = hit.y;
    var outer: bool = moved && abs(p.x)>11.0;
    // Around the court the painted light stays.
    var inside: f32 = 1.0;
    if ((outer && m!=6.0) || (m==2.0 && p.y>13.0) || (m==6.0 && rd.z<0.0)) { inside = 0.0; }
    var warm: vec3f = vec3f(0.0);
    if (COURT==0 && inside>0.5 && m!=4.0) { warm = courtLight(p,rd,m); }
    if (m>6.0) { return coping(p,rd,m,hit.z,hit.w,hit.x,warm); }
    if (m==4.0) {
        var rock: vec4f = stoneAt(vec2f(p.z+p.x*0.71,p.y-p.x*0.37)*0.251);
        var shade: f32 = smoothstep(0.0,0.69,hit.z);
        var edge: f32 = exp(-11.0*hit.z);
        var daylight: f32 = 0.191+0.83*hit.w+0.49*rock.y-0.137*rock.w;
        return mix(vec3f(0.173,0.053,0.009),vec3f(0.057,0.017,0.011),shade)*daylight*(0.611+0.17*edge);
    }
    var n: vec3f = vec3f(-(2.0*step(0.0,p.x)-1.0),0.0,0.0);
    var q: vec2f = p.zy;
    if (m == 2.0) { q = p.xz; n = vec3f(0.0,1.0,0.0); }
    if (m == 3.0 || m == 6.0) { q = p.xy; n = vec3f(0.0,0.0,-1.0); }
    if (outer && m==5.0) { n = -n; }

    var bank: f32 = floor((abs(p.x)-5.87)/1.27);
    if (p.x>0.0) { bank = floor((p.x-8.377)/0.437); }
    var side: f32 = (2.0*step(0.0,p.x)-1.0);
    var footprint: f32 = hit.x/(max(0.16,abs(dot(n,rd)))*select(uniforms.resolution.y,120.0,COURT!=0));
    var brick: vec2f = q*vec2f(1.61,3.125);
    brick.x += 0.47*floor(brick.y)+0.11*bank;
    var cell: vec2f = floor(brick);
    var id: f32 = hashCell(vec2i(cell));
    var cut: vec4f = stoneAt(0.116*q+vec2f(0.64*id));
    var fade: f32 = smoothstep(0.004,0.059,footprint);
    var grainTap: vec4f = stoneAt(0.37*q+vec2f(cut.g*0.009));
    grainTap = mix(grainTap,vec4f(0.51,0.51,0.50,0.031),0.71*fade);
    cut = mix(cut,vec4f(0.49,0.51,0.50,0.031),0.54*smoothstep(0.016,0.15,footprint));
    var bevel: vec2f = (vec2f(0.5)-abs(fract(brick)-vec2f(0.5)))*vec2f(0.621,0.32);
    var crack: f32 = min(bevel.x,bevel.y)+0.029*(cut.g-0.5);
    var edge: f32 = min(crack,hit.z+0.046*(grainTap.x-0.61));
    var blur: f32 = min(0.041,footprint*0.57);
    var pointing: f32 = smoothstep(-0.004-blur,0.018+blur,edge);
    pointing = mix(pointing,0.91,0.44*fade);
    var wet: f32 = 1.0-smoothstep(0.19,0.58,p.y-0.11*cut.g);
    var chipped: f32 = 1.0-smoothstep(0.007,0.036,hit.z+0.041*(grainTap.y-0.49));
    var broad: f32 = stoneAt(q*0.032).x;
    var carving: f32 = 0.0;
    var lip: f32 = 0.0;
    var ao: f32 = hit.w;
    if (m == 6.0) {
        var ring: f32 = arch(vec2f(p.x,p.y-9.36),4.64);
        var border: f32 = min(6.86-abs(p.x),19.99-p.y);
        var channel: f32 = min(ring,border);
        var cellUV: vec2f = vec2f(1.071*q.x,0.891*q.y)+vec2f(0.5,0.13);
        var frame: vec2f = abs(fract(cellUV)-vec2f(0.5));
        var groove: f32 = max(frame.x,frame.y)+0.071*(cut.y-0.5);
        var rosette: f32 = filigree(cellUV);
        var panel: f32 = smoothstep(0.19,0.39,channel);
        carving = panel*(0.67*rosette+0.237*smoothstep(0.33,0.49,groove));
        lip = 0.737*exp(-33.0*abs(groove-0.417))*panel+0.913*exp(-19.0*abs(channel-0.14));
        if (border < -0.09) { lip = 0.0; carving = 0.0; }
    }
    if (m == 1.0 || m == 5.0) {
        var rise: f32 = p.y-0.189-3.84*bank;
        var band: f32 = abs(fract((p.y-0.16)/3.84+0.5)-0.5);
        var arc: f32 = arch(vec2f(8.8*(fract((p.z+4.4*bank)/8.8+0.5)-0.5),rise-1.41),0.96);
        if (m == 5.0) { arc = arch(vec2f(5.13*(fract(p.z/5.13+0.5)-0.5),p.y-14.03),1.66); }
        lip = 0.86*exp(-54.0*abs(band-0.061))+exp(-24.0*abs(arc-0.079));
        var belt: f32 = max(1.0-smoothstep(0.035,0.069,band),1.0-smoothstep(0.27,0.34,abs(arc)));
        carving = belt*filigree(q*3.15);
    }
    var warmth: f32 = 0.19+0.71*cut.x+0.13*id;
    var limestone: vec3f = mix(vec3f(0.41,0.18,0.061),vec3f(1.01,0.67,0.34),warmth);
    limestone *= (0.37+0.56*cut.g+0.47*grainTap.g+0.31*id)*(0.36+0.64*pointing);
    limestone *= (1.0-0.44*cut.a)*(1.0-0.23*grainTap.a)*(1.0-0.62*carving+0.51*lip);
    limestone *= 1.0-0.48*wet;
    var pore: f32 = smoothstep(0.22,0.43,grainTap.g+0.12*cut.b);
    limestone *= 0.27+0.73*pore;
    var light: vec3f = normalize(vec3f(0.793,0.601,0.771));
    var scatter: f32 = 0.42*(cut.y-0.5)+0.31*(grainTap.z-0.5);
    var normal: vec3f = normalize(n+vec3f(scatter,0.49*chipped+0.47*(grainTap.g-0.47),-0.47*(cut.b-0.5)));
    var lit: f32 = sat(dot(normal,light));
    var occlusion: f32 = 1.0;
    if (p.x < -5.0 && p.z < 47.0) {
        var d: f32 = (9.72-p.x)/light.x;
        var projected: vec3f = p+light*d;
        var opening: f32 = arch(vec2f(5.13*(fract(projected.z/5.13+0.5)-0.5),projected.y-14.03),1.72);
        occlusion = max(smoothstep(17.21,17.86,projected.y),1.0-smoothstep(-0.035,0.28,opening));
        occlusion *= 1.0-smoothstep(43.0,51.0,projected.z);
        occlusion = 0.057+1.19*occlusion;
    }
    if (p.x > 0.0 && p.z < 47.0) {
        occlusion = 0.08+0.79*smoothstep(10.9,14.8,p.y);
    }
    if (m == 6.0) { lit = 0.034+0.11*chipped+0.057*lip; }
    if (outer || (moved && p.y>13.0 && m==2.0)) { occlusion = 1.0; }
    var ambient: vec3f = mix(vec3f(0.122,0.174,0.247),vec3f(0.71,0.41,0.186)*(1.0-inside),0.18+0.29*broad)+warm;
    ambient += vec3f(0.021,0.13,0.116)*exp(-0.63*p.y)*(0.56+select(0.44,0.0,COURT!=0)*sin(p.z*6.11+3.0*t));
    var tread: f32 = 0.0;
    if (m == 1.0 && bank >= 0.0) {
        var head: f32 = stepHeight(p.z,bank)-p.y;
        tread = 1.0-smoothstep(0.41,0.47,head);
        var gap: f32 = abs(0.49-head);
        limestone *= 0.43+0.57*smoothstep(0.013,0.064,gap);
        limestone *= 0.77+0.27*tread;
        occlusion *= 0.081+0.91*smoothstep(0.37,1.39,head)+0.84*tread;
    }
    if (m == 2.0) {
        occlusion = mix(mix(0.47,0.87,step(p.x,0.0)),occlusion,step(13.0,p.y)*viewShift);
        limestone += vec3f(0.074,0.017,0.004)*wet;
    }
    if (m == 6.0) {
        var radius: f32 = arch(vec2f(p.x,p.y-9.36),4.64);
        var frame: f32 = min(6.86-abs(p.x),19.99-p.y);
        var ring: f32 = min(radius,frame);
        var edgeLight: f32 = exp(-sq((ring-0.31)*15.0));
        limestone *= (0.731+0.69*id)*(0.619+0.711*cut.g);
        limestone *= 1.0-0.851*carving+0.71*lip;
        limestone += vec3f(1.17,0.617,0.171)*edgeLight;
    }
    if (m == 1.0 && p.x > 0.0) {
        var inlay: f32 = abs(fract((p.y+0.14)/3.84)-0.5);
        var motif: f32 = filigree(q*2.91);
        var band: f32 = 1.0-smoothstep(0.051,0.064,inlay);
        var strip: f32 = 1.0-smoothstep(0.002,0.006,abs(inlay-0.073));
        limestone *= 1.0-0.54*band*motif+0.98*strip;
        limestone += vec3f(0.03,0.021,0.017)*strip;
    }
    var shadow: f32 = 0.116+0.884*smoothstep(0.0,1.16,ao);
    var color: vec3f = limestone*(ambient*shadow+vec3f(5.49,2.63,0.83)*lit*occlusion*ao);
    if (COURT==0) { color += vec3f(0.91,0.57,0.21)*(0.18+wet)*sq(chipped)*sq(grainTap.z)*ao; }
    color *= (0.73+0.41*grainTap.z)*(0.71+0.61*broad);
    var pores: vec3f = chiseledStepwellStone(p,normal,cut,grainTap,pointing,carving,lip,wet,lit,occlusion,ao,broad,warm,inside);
    var mass: f32 = smoothstep(0.0,0.16,hit.z+0.031*(grainTap.b-0.5));
    var grain: f32 = (cut.b-0.5)+0.57*(grainTap.z-0.5);
    var pit: f32 = sq(cut.a)+0.61*grainTap.a;
    var guide: f32 = 0.81+0.41*id-0.37*pit;
    color = mix(color,pores*guide,0.41*(1.0));
    var crumb: f32 = 1.0-smoothstep(0.017,0.081,hit.z+0.057*(grainTap.y-0.61));
    var wall: f32 = step(m,5.1);
    if (m==6.0) {
        var frame: f32 = arch(vec2f(p.x,p.y-9.36),4.64);
        var miter: f32 = smoothstep(0.031,0.417,abs(frame))*smoothstep(0.0,0.83,lip);
        color *= 0.57+0.63*pointing+0.271*carving;
        color += vec3f(0.371,0.191,0.053)*miter*cut.y*ao;
    }
    var tip: f32 = smoothstep(0.267,0.631,n.y+chipped*0.913);
    color += vec3f(0.871,0.39,0.097)*wall*tip*ao*mix(0.37,1.0,step(p.x,0.0))*(0.223+0.619*crumb+0.37*grain);
    color *= (0.69+0.43*mass)*(0.861+0.54*grain*(1.0-0.59*fade));
    return max(vec3f(0.00001),color);
}

// Stone is lit as in the front half.
fn lit(at: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var p: vec3f = at;
    var rd: vec3f = ray;
    if (moved && at.z<0.0) {
        p.z = -at.z;
        rd.z = -ray.z;
    }
    return carved(p,rd,hit,t);
}

fn sun() -> vec3f { return normalize(vec3f(-0.076,0.189+0.068*uniforms.sunlight,1.0)); }
// The skyline stands on a flat screen ahead. Past its ends it follows the
// bearing, and both halves meet straight abeam.
fn skyline(ray: vec3f) -> vec2f {
    var q: vec2f = ray.xy/ray.z;
    if (!moved) { return q; }
    var a: f32 = atan2(abs(ray.x),ray.z);
    if (a<=0.8203) { return q; }
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    return mix(q,vec2f(side*(1.0724+2.15*(a-0.8203)),1.4663*ray.y/max(0.0001,length(ray.xz))),viewShift);
}

// Sand around the building, in ridges across the wind.
fn sand(p: vec3f, dist: f32) -> vec3f {
    var swell: f32 = noise2(p.xz*0.061)+0.5*noise2(p.xz*0.147+vec2f(7.1,3.7));
    var ridge: f32 = p.z*1.9+3.1*swell+0.7*noise2(p.xz*0.61);
    var fine: f32 = 1.0-smoothstep(9.0,70.0,dist);
    var light: f32 = 0.53+0.37*(swell-0.75)+0.15*fine*sin(ridge)+0.13*(noise2(p.xz*7.3)-0.5)*fine;
    var col: vec3f = mix(vec3f(0.47,0.17,0.037),vec3f(1.97,0.89,0.24),sat(light));
    return mix(col,vec3f(3.21,1.61,0.51),1.0-exp(-0.0061*dist));
}

fn desert(eye: vec3f, ray: vec3f, t: f32, back: f32) -> vec3f {
    var r: f32 = length(ray-faced(sunDirection,back));
    var q: vec2f = skyline(ray);
    // Parallax goes to zero along the gallery's transverse axis.
    var planeZ: f32 = eye.z;
    if (moved) { planeZ *= smoothstep(0.0,0.16,ray.z); }
    var sky: vec3f = mix(vec3f(4.11,2.17,0.78),vec3f(0.97,0.53,0.27),smoothstep(0.13,0.81,q.y));
    sky += vec3f(1.81,1.14,0.76)*exp(-4.1*r);
    sky += vec3f(4.67,4.63,3.18)*exp(-73.0*max(0.0,r-0.017));
    if (q.y < 0.18) {
        for (var j: i32 = 0; j < 5; j++) {
            var k: f32 = f32(j);
            var x: f32 = eye.x+q.x*(186.0-27.0*k-planeZ);
            var y: f32 = 0.116-0.020*k+0.013*sin(x*0.19+4.74*k)+0.009*cos(0.43*x);
            if (q.y < y) {
                sky = mix(vec3f(3.33,1.54,0.41),vec3f(0.47,0.16,0.031),k*0.21);
                sky *= 0.71+0.41*sat(0.6+0.41*sin(x*0.19)+0.21*cos(0.43*x));
            }
        }
        for (var j: i32 = 0; j < 5; j++) {
            var k: f32 = f32(j);
            var seed: f32 = hashCell(vec2i(vec2f(k,8.32)));
            var x: f32 = -6.3+k*2.91+1.26*seed;
            var z: f32 = 62.0+k*1.01;
            if (z-planeZ<3.0 && moved) { continue; }
            var uv: vec2f = eye.xy+q*(z-planeZ)-vec2f(x,2.61);
            var h: f32 = 2.19+2.41*seed;
            var dx: f32 = uv.x+0.071*uv.y*uv.y/h;
            var leaf: f32 = 0.0;
            if (abs(dx) < 0.091 && uv.y < h && uv.y > -0.43) { leaf = 1.0; }
            var p: vec2f = vec2f(uv.x+0.071*h,uv.y-h);
            for (var i: i32 = 0; i < 11; i++) {
                var f: vec2f = turn(p,-f32(i)*0.36-0.19*k+0.056*sin(2.0*t+k+f32(i)));
                var y: f32 = f.y+0.53*f.x*f.x;
                if (f.x > 0.0 && f.x < 0.91+0.32*seed && abs(y) < 0.056+0.23*sin(f.x*2.5)*noise2(f*31.0)) { leaf = 1.0; }
            }
            sky = mix(sky,vec3f(0.45,0.18,0.053),leaf);
        }
    }
    if (q.y > 0.31) {
        for (var i: i32 = 0; i < 6; i++) {
            var fi: f32 = f32(i);
            var a: f32 = hashCell(vec2i(vec2f(61.0,fi)));
            var v: vec2f = q-vec2f(-0.41+0.034*fi+0.24*cos(t),0.423+0.047*a+0.038*sin(t+fi*0.43));
            v.x += 0.016*a;
            var chord: f32 = abs(v.x)/0.0061;
            if (chord < 1.0) {
                var wing: f32 = 0.0019*sin(chord*3.11)+0.0041*sin(7.0*t+fi*0.39)*chord;
                sky *= 0.001+0.999*smoothstep(0.00096,0.0024,abs(v.y-wing));
            }
        }
    }
    var open: f32 = outside(eye);
    if (open>0.0 && ray.y<0.0) {
        var dist: f32 = max(0.0,eye.y-0.9)/max(0.002,-ray.y);
        sky = mix(sky,sand(faced(eye+ray*dist,back),dist),open*smoothstep(0.0,0.061,-ray.y));
    }
    return sky;
}

fn haze(eye: vec3f, ray: vec3f, d: f32, col: vec3f, t: f32, back: f32) -> vec3f {
    var pulse: f32 = fbm(vec2f(8.1*ray.x,17.4*ray.y)+vec2f(1.11*sin(t),0.67*cos(t)));
    var spray: f32 = exp(-7.4*abs(ray.y))*pulse;
    var flare: f32 = exp(-7.91*length(ray-faced(sunDirection,back)));
    var amount: f32 = (0.17+uniforms.veil)*(0.0017+0.031*spray*spray+0.0023*flare)*d;
    var warm: vec3f = vec3f(1.81,0.71,0.15)*(0.31+0.36*pulse+0.91*flare);
    var color: vec3f = mix(col,warm,1.0-exp(-amount));
    color += vec3f(1.17,0.47,0.11)*sq(flare)*smoothstep(0.3,16.0,d)*(0.11+0.31*uniforms.veil);
    // Project the sight line onto the left gallery. Intersect the
    // projected ray with sunlit openings before integrating dust.
    var fromEye: vec2f = vec2f(faced(eye,back).z+0.671*(eye.x+9.72),eye.y+0.903*(eye.x+9.72));
    var delta: vec2f = vec2f(faced(ray,back).z+0.671*ray.x,ray.y+0.903*ray.x);
    var slope: vec2f = delta*vec2f(0.843,0.593);
    var inv: f32 = 1.0/max(0.000001,dot(slope,slope));
    var shafts: f32 = 0.0;
    for (var j: i32 = 0; j<5; j++) {
        var k: f32 = f32(j);
        var center: vec2f = vec2f(5.13*(4.0+k),14.03);
        var offset: vec2f = (fromEye-center)*vec2f(0.843,0.593);
        var mid: f32 = -dot(offset,slope)*inv;
        var across: vec2f = offset+mid*slope;
        var radius: f32 = 0.513-dot(across,across);
        if (radius<=0.0) { continue; }
        var halfT: f32 = sqrt(inv*radius);
        var start: f32 = max(0.0,mid-halfT);
        var endT: f32 = min(d,mid+halfT);
        if (start>=endT) { continue; }
        var p: vec3f = faced(eye+0.5*(start+endT)*ray,back);
        var density: f32 = noise2(p.xz*0.49+p.y*vec2f(0.41,0.23)+vec2f(sin(t),cos(t)));
        var air: f32 = exp(-0.083*abs(p.x+3.71))*smoothstep(0.43,2.79,p.y);
        var top: f32 = 1.0-smoothstep(6.7,9.61,p.y);
        var gate: f32 = (1.0-smoothstep(0.13,0.841,ray.y))*smoothstep(0.0,2.31,d-endT+0.11);
        air *= top*gate;
        if (moved && abs(p.x)>9.7) { air = 0.0; }
        var light: f32 = sat(0.69+0.61*sin(k*1.731+0.571));
        shafts += (endT-start)*radius*light*air*(0.331+sq(density));
    }
    color += vec3f(1.93,0.83,0.219)*shafts*(0.23+uniforms.veil)*0.141;
    var mist: f32 = smoothstep(10.0,37.0,d)*(0.19+0.793*pulse);
    color += vec3f(1.32,0.57,0.133)*uniforms.veil*mist*exp(-sq((ray.y-0.019)*19.47));
    return color;
}

// Each cloth is parameterized by distance from its header and by drop.
// Follow the wind-displaced sheet along the eye ray before testing the hem.
fn linen(ro: vec3f, rd: vec3f, farT: f32, t: f32) -> vec4f {
    var result: vec4f = vec4f(0.0,0.0,0.0,farT);
    if (rd.y <= 0.0 && !moved) { return result; }
    for (var m: i32 = 0; m < 20; m++) {
        var i: i32 = m;
        var part: f32 = 1.0;
        if (m>9) {
            // The other half of the court has its own banners.
            if (!moved || ro.z> -17.0) { break; }
            i = m-10;
            part = -1.0;
        }
        var k: f32 = floor(f32(i)*0.5);
        var side: f32 = 1.0-4.0*fract(f32(i)*0.5);
        var z: f32 = 18.91+6.711*k+1.97*side;
        if (k>3.5 || (side>0.0 && k<1.5)) { continue; }
        var dist: f32 = (part*z-ro.z)/rd.z;
        if (dist < 0.0 || dist > result.w+1.06) { continue; }
        var id: f32 = hashCell(vec2i(vec2f(k,side)));
        var width: f32 = 2.019+1.611*id;
        var header: vec3f = ro+rd*dist;
        if (side*header.x < -1.0 || header.y < 1.0 || header.y > 18.0) { continue; }
        var end: f32 = 9.91-side*header.x;
        var bar: f32 = abs(header.y-13.97);
        if (end > -0.13 && end < width+0.42 && bar < 0.059 && dist < result.a) {
            result = vec4f(vec3f(0.117,0.043,0.004)*(0.41+1.91*step(0.0,header.y-13.97)),dist);
        }
        if (length(vec2f(end-width-0.41,bar)) < 0.122 && dist < result.a) {
            result = vec4f(0.41,0.17,0.013,dist);
        }
        var amp: f32 = uniforms.wind*(0.54+0.46*id);
        var u: f32 = 0.0;
        var v: f32 = 0.0;
        var fold: f32 = 0.0;
        for (var j: i32 = 0; j < 4; j++) {
            var p: vec3f = ro+rd*dist;
            v = (13.97-p.y)/(7.38+2.11*id);
            var stream: f32 = amp*(0.61*sin(6.41*v-2.0*t+id*8.0)+0.51*sin(8.14*v-t+k));
            u = (9.71-side*p.x-v*(1.91+1.141*stream))/width;
            fold = u*(5.31+4.71*id)+2.71*stream+1.19*sin(v*7.4+u*3.1+k-2.0*t)+0.41*cos(6.11*v+t+id);
            var wave: f32 = v*amp*(1.41+0.72*sin(6.14*v+u*0.81-t+k));
            dist = (part*(z+smoothstep(0.0,0.23,v)*(0.109*sin(fold)+0.026*sin(2.91*fold))+wave)-ro.z)/rd.z;
        }
        if (u < 0.0 || u > 1.0 || v < -0.006 || v > 1.13 || dist > result.w) { continue; }
        if (dist<=0.0 && moved) { continue; }
        var thread: f32 = noise2(vec2f(u*121.0,id));
        var hem: f32 = 0.599+0.151*u+0.113*sin(1.04*k+u*1.73)+0.051*thread+0.029*sin(21.0*u);
        if (v > hem || (thread < 0.071 && v > hem-0.083)) { continue; }
        var col: vec3f = backlitSilkBanner(id,u,v,fold,thread,side);
        var braid: f32 = 1.0-smoothstep(0.002,0.009,abs(min(u,1.0-u)-0.031));
        var tassel: f32 = smoothstep(0.49,0.73,v+0.08*thread);
        col *= 0.17+0.53*smoothstep(0.0,0.39,v);
        col += vec3f(0.51,0.159,0.019)*(0.071+0.81*thread)*(braid+0.57*tassel);
        if (v < 0.012) { col = vec3f(0.12,0.033,0.003); }
        result = vec4f(col,dist);
    }
    return result;
}

fn waterAt(uv: vec2f) -> vec4f {
    var texel: vec2f = fract(uv*0.125)*512.0-vec2f(0.5);
    var c: vec2i = vec2i(floor(texel));
    var f: vec2f = fract(texel);
    var p: vec2i = vec2i(fract((vec2f(c)+vec2f(0.5))/512.0)*512.0);
    var h: vec2i = vec2i(fract((vec2f(c)+vec2f(1.5))/512.0)*512.0);
    var a: vec4f = mix(textureLoad(wavesTex,p,0),textureLoad(wavesTex,vec2i(h.x,p.y),0),f.x);
    var b: vec4f = mix(textureLoad(wavesTex,vec2i(p.x,h.y),0),textureLoad(wavesTex,h,0),f.x);
    return mix(a,b,f.y);
}

// Track the displaced surface along the camera ray. Reduce the
// displacement at grazing angles where an entire wave fits a pixel.
fn waterDepth(ro: vec3f, rd: vec3f) -> f32 {
    if (rd.y>=-0.001) { return 110.0; }
    var dist: f32 = (0.01-ro.y)/rd.y;
    var power: f32 = smoothstep(0.083,0.247,-rd.y);
    if (power==0.0) { return dist; }
    for (var j: i32 = 0; j<4; j++) {
        var at: vec2f = ro.xz+rd.xz*dist;
        at.y = along(at.y);
        var wave: f32 = waterAt(at).x;
        dist = (0.01+power*wave-ro.y)/rd.y;
    }
    return dist;
}

fn emeraldPool(eye: vec3f, pos: vec3f, rd: vec3f, n: vec3f, lightRefl: vec3f, bounce: vec3f, a: f32, b: f32, back: f32) -> vec3f {
    var below: vec3f = refract(rd, n, 0.75);
    var bed: vec2f = pos.xz + below.xz * (1.75 / max(0.18, abs(below.y)));
    var silt: f32 = stoneAt(0.151*bed).g;
        var refracted: vec2f = bed+vec2f(0.157*a,0.131*b);
    var atBed: vec4f = waterAt(refracted);
    var origin: vec2f = refracted-0.607*atBed.yz;
    var folds: vec4f = waterAt(origin);
    var causticNet: f32 = 0.49*atBed.w+0.71*folds.w;
    var causticCore: f32 = sq(causticNet);
    var nearMask: f32 = 1.0-smoothstep(3.71,9.17,length(pos-eye));
    nearMask *= (1.0-smoothstep(3.21,5.1,abs(bed.x)))*(0.37+0.63*uniforms.sunlight);
    var emeraldBody: vec3f = mix(vec3f(0.001, 0.043, 0.051), vec3f(0.001, 0.211, 0.151), sat(0.28 + 1.45 * sq(silt)));
    var goldenCaustic: vec3f = vec3f(0.111, 2.71, 0.73) * causticNet + vec3f(0.79, 2.11, 0.27) * causticCore;
    var pool: vec3f = emeraldBody + goldenCaustic * (0.37 + 0.719 * silt) * nearMask;
    var fres: f32 = mix(0.021, 0.83, pow(1.0 - sat(-dot(rd, n)), 5.71));
    var water: vec3f = mix(pool, lightRefl, fres);
    var sunSpec: f32 = exp(-72.0 * length(bounce - faced(sunDirection,back)));
    var sunRibbon: f32 = exp(-sq((bounce.x + 0.06) * 14.0)) * exp(-abs(bounce.y - 0.16) * 9.0) * (1.0 - back) * mix(1.0,smoothstep(0.0,0.07,bounce.z),viewShift);
    return water + vec3f(5.4, 3.1, 0.92) * sunSpec + vec3f(1.45, 0.88, 0.32) * sunRibbon * 0.45;
}

fn basin(eye: vec3f, at: vec3f, rd: vec3f, t: f32, back: f32) -> vec3f {
    // Ripples and bed are read in the front half.
    var part: f32 = 1.0;
    if (moved && at.z<0.0) { part = -1.0; }
    var pos: vec3f = vec3f(at.xy,at.z*part);
    var flow: vec2f = vec2f(sin(t),cos(t));
    var x: vec2f = pos.xz*vec2f(3.91,9.71);
    var a: f32 = noise2(x+flow*1.29);
    var b: f32 = noise2(1.21*x-flow*2.4+vec2f(0.79*a));
    var wave: f32 = 0.16*sin(36.0*pos.z+3.1*a+4.0*t)+0.63*b+0.21*a;
    var slopes: vec2f = waterAt(pos.xz).yz;
    var gloss: f32 = 1.0-0.59*smoothstep(6.0,31.0,length(at-eye));
    var n: vec3f = normalize(vec3f(-slopes.x+0.039*(a-0.5)*uniforms.ripples,1.0,(-slopes.y+(wave-0.44)*0.141*uniforms.ripples)*part)*vec3f(gloss,1.0,gloss));
    var bounce: vec3f = reflect(rd,n);
    // The secondary ray chooses its own half of the gallery.
    var signedZ: f32 = mix(max(0.021,bounce.z),bounce.z,viewShift);
    var reverseRay: f32 = 1.0-step(0.0,signedZ);
    var reflectedBack: f32 = abs(back-reverseRay);
    bounce = normalize(vec3f(bounce.x,max(0.004,bounce.y),max(0.00001,abs(signedZ))));
    var ro: vec3f = faced(at,reverseRay)+vec3f(0.0,0.002,0.0);
    var h: vec4f = trace(ro,bounce,109.0);
    var light: vec3f = vec3f(0.0);
    if (h.y > 0.5) { light = lit(ro+bounce*h.x,bounce,h,t); }
    else { light = desert(ro,bounce,t,reflectedBack); }
    var reflectedCloth: vec4f = linen(ro,bounce,h.x,t);
    if (reflectedCloth.a < h.x) { light = reflectedCloth.rgb; h.x = reflectedCloth.a; }
    light = haze(ro,bounce,min(h.x,46.0),light,t,reflectedBack);
    var fold: vec3f = vec3f(1.0,1.0,part);
    return emeraldPool(eye*fold,pos,rd*fold,n*fold,light,bounce,a,b,reflectedBack);
}
// An eye in the stone, in the sand or under the water.
fn buried(eye: vec3f) -> bool {
    var x: f32 = abs(eye.x);
    var z: f32 = abs(eye.z);
    if (eye.y<0.0) { return true; }
    if (x>11.35 || z>53.4) { return eye.y<0.9; }
    if (z>48.0) { return eye.y<18.6 && arch(vec2f(eye.x,eye.y-8.22),3.8)>0.0; }
    if (x>9.72) { return eye.y<14.9; }
    var side: f32 = step(0.0,eye.x);
    var bank: f32 = floor((x-mix(5.91,8.407,side))/mix(1.27,0.437,side));
    if (bank>=0.0 && eye.y<stepHeight(z,min(2.0,bank))) { return true; }
    var rank: f32 = floor((eye.x-5.617)/0.917);
    if (rank>=0.0 && eye.y<0.567+0.381*min(2.0,rank)) { return true; }
    return x>5.033 && eye.y<0.177;
}

// The guide asks the same functions as the picture. COURT 1 is the light and the
// depth, COURT 2 the direction of each surface, with 1 in alpha on the quay.
fn courtGuide(uv: vec2f) -> vec4f {
    moved = true;
    viewShift = 1.0;
    let film: vec2f = uv*2.0-vec2f(1.0);
    let ray: vec3f = normalize(nm_gi_forward()+film.x*nm_gi_right()+film.y*nm_gi_up());
    var limit: f32 = 109.0;
    if (ray.y<0.0) { limit = min(limit,-COURT_EYE.y/ray.y); }
    let h: vec4f = trace(COURT_EYE,ray,limit);
    if (h.y<0.5) { return vec4f(0.0); }
    let p: vec3f = COURT_EYE+ray*h.x;
    if (COURT==2) { return vec4f(facing(2.0*step(0.0,p.x)-1.0,h.y),step(6.5,h.y)); }
    return vec4f(lit(p,ray,h,6.28318530718*fract(uniforms.time)),h.x*dot(ray,nm_gi_forward()));
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    baseEye = camera();
    sunDirection = sun();
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = station();
    var rd: vec3f = gaze(uv);
    var back: f32 = 0.0;
    var far: f32 = 109.0;
    if (moved) {
        // One dark tone in the stone, in the sand and under the water.
        if (buried(eye)) { return vec4f(0.011,0.006,0.004,0.0); }
        back = 1.0-step(0.0,rd.z);
        eye = faced(eye,back);
        rd = faced(rd,back);
        rd.z = max(0.00001,rd.z);
        far = 109.0*sight(eye.y);
    }
    var waterT: f32 = waterDepth(eye,rd);
    if (moved) {
        // Water lies in the court only.
        var at: vec3f = eye+rd*waterT;
        if (rd.y>=0.0 || abs(at.x)>9.7 || abs(at.z)>54.0) { waterT = 90000.0; }
        if (rd.y<0.0) {
            far = min(far,(eye.y+0.41)/(-rd.y));
            // Around the building lies sand.
            var g: f32 = max(0.0,eye.y-0.9)/(-rd.y);
            at = eye+rd*g;
            if (abs(at.x)>11.35 || abs(at.z)>53.4) {
                far = min(far,g);
                waterT = 90000.0;
            }
        }
    }
    var h: vec4f = trace(eye,rd,min(far,waterT));
    var p: vec3f = eye+rd*h.x;
    var color: vec3f = vec3f(0.0);
    if (h.y > 0.5) { color = lit(p,rd,h,t); }
    else if (waterT < 109.0*sight(eye.y) && p.z < 54.0) {
        // Resolve glints over the footprint of each water pixel. Sample each
        // reflected ray at its own intersection, without accumulating old frames.
        // Looking down, one ray resolves a pixel of the water.
        var taps: f32 = 3.0;
        var collapse: f32 = viewShift*smoothstep(0.38,0.46,-rd.y);
        if (collapse>=1.0) { taps = 1.0; }
        for (var i: i32 = 0; i < 3; i++) {
            if (f32(i)>=taps) { break; }
            var tap: vec2f = turn(vec2f(0.36,0.097),2.0943951*f32(i));
            tap *= 1.0-collapse;
            var ray: vec3f = gaze(uv+tap/uniforms.resolution);
            if (moved) {
                ray = faced(ray,back);
            }
            var d: f32 = waterDepth(eye,ray);
            color += basin(eye,eye+ray*d,ray,t,back)/taps;
        }
        if (p.z > 46.0) {
            var shore: f32 = smoothstep(46.0,54.0,p.z);
            color = mix(color,desert(eye,rd,t,back),shore);
            h.x = mix(h.x,109.0,shore);
        }
    }
    else { color = desert(eye,rd,t,back); }
    var cloth: vec4f = linen(eye,rd,h.x,t);
    if (cloth.a < h.x) { color = cloth.rgb; h.x = cloth.a; }
    color = haze(eye,rd,min(h.x,47.0),color,t,back);
    return vec4f(color,h.x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    if (COURT!=0) { return courtGuide(vec2f(uv.x,1.0-uv.y)); }
    return draw(vec2f(uv.x,1.0-uv.y));
}
