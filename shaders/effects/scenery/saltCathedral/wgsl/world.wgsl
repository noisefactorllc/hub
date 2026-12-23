// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    uplight: f32,
    brine: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const BAY_Z: f32 = 5.0;
const PERIOD_Z: f32 = 15.0;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), f.x),
               mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0))), f.x), f.y);
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.5;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2f(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2f(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn camera(t: f32) -> vec3f {
    var bob: f32 = 0.025 * sin(2.0 * t);
    return vec3f(0.55 * (uniforms.travel - 0.5), 1.62 + 0.48 * (uniforms.altitude - 0.5) + bob, 1.8 * (uniforms.approach - 0.5));
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    var yz: vec2f = turn(vec2f(film.y, 0.741), -(0.061 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.06 * (uniforms.travel - 0.5));
    return normalize(vec3f(xz.x, yz.x, xz.y));
}

// The axes of the original shot. The program view turns about a level
// frame at its heading, the tilt stays in the film.
fn shot() -> mat3x3f {
    var a: f32 = -(0.061 - 0.03 * (uniforms.altitude - 0.5));
    var b: f32 = -0.06 * (uniforms.travel - 0.5);
    return mat3x3f(vec3f(cos(b),0.0,sin(b)),vec3f(-sin(a)*sin(b),cos(a),sin(a)*cos(b)),vec3f(-cos(a)*sin(b),-sin(a),cos(a)*cos(b)));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    if (rigChanged()) {
        var axes: mat3x3f = shot();
        eye = rigOrigin(eye,axes[0],vec3f(0.0,1.0,0.0),cross(axes[0],vec3f(0.0,1.0,0.0)),2.5);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    if (!rigChanged()) { return viewRay(uv,t); }
    var film: vec2f = rigFov() * (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    var axes: mat3x3f = shot();
    return rigDirection(normalize(axes[0]*film.x+axes[1]*film.y+axes[2]*0.741),axes[0],vec3f(0.0,1.0,0.0),cross(axes[0],vec3f(0.0,1.0,0.0)));
}

// Entry, material and local surface normal are computed on the same
// solids for both primary rays and brine reflections.
fn centered(x: f32, size: f32) -> f32 {
    return x-size*floor(x/size+0.5);
}
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn inverseSlope(x: f32) -> f32 {
    return (2.0*step(0.0,x)-1.0)/max(0.000001,abs(x));
}
fn slab(x: f32, v: f32, halfSize: f32) -> vec2f {
    var inv: f32 = inverseSlope(v);
    return vec2f(-x*inv)+vec2f(-1.0,1.0)*(abs(inv)*halfSize);
}
fn overlap(a: vec2f, b: vec2f) -> vec2f {
    return vec2f(max(a.x,b.x),min(a.y,b.y));
}
fn arch(q: vec2f, rise: f32, width: f32) -> f32 {
    var v: vec2f = vec2f((abs(q.x)+0.13*width)/(1.13*width),max(0.0,q.y)/rise);
    return (1.0-length(v))*min(rise,width);
}

// Traverse only the lateral slab occupied by an arcade. Small nested
// archivolts, fillets and recessed panels share the arch opening.
fn arcade(p: vec3f, scroll: f32) -> f32 {
    var x: f32 = abs(abs(p.x)-3.61);
    var z: f32 = abs(centered(p.z+scroll,BAY_Z));
    var y: f32 = p.y;
    var edge: f32 = max(x,z);
    var bevel: f32 = max(edge,(x+z)*0.7071-0.177);
    var shaft: f32 = max(bevel-0.493,y-3.54);
    var col: f32 = max(length(vec2f(x,z)-vec2f(0.451))-0.095,y-3.54);
    var inset: f32 = 0.043*(1.0-smoothstep(0.271,0.32,min(x,z)))*smoothstep(1.13,1.21,y)*(1.0-smoothstep(3.071,3.19,y));
    var pier: f32 = min(shaft+inset,col);
    var foot: f32 = min(max(edge-0.703,y-0.567),max(edge-0.581,y-0.937));
    foot = min(foot,max(edge-0.659,abs(y-0.914)-0.063));
    foot = min(foot,max(edge-0.573,abs(y-1.043)-0.023));
    var head: f32 = max(edge-0.63,abs(y-3.56)-0.103);
    head = min(head,max(edge-0.691,abs(y-3.665)-0.051));
    head = min(head,max(edge-0.557,abs(y-3.351)-0.041));
    var opening: f32 = arch(vec2f(2.5-z,y-3.57),2.11,2.019);
    var wall: f32 = max(x-0.451,max(3.555-y,opening));
    var ring: f32 = max(x-0.573,max(3.62-y,abs(opening+0.133)-0.087));
    ring = min(ring,max(x-0.531,max(3.63-y,abs(opening+0.299)-0.031)));
    return min(min(foot,head),min(pier,min(wall,ring)));
}
fn pierRow(eye: vec3f, ray: vec3f, limit: f32, scroll: f32, side: f32) -> f32 {
    var cut: vec2f = slab(eye.x-3.61*side,ray.x,0.72);
    var end: f32 = min(limit,cut.y);
    var d: f32 = max(0.001,cut.x);
    for (var j: i32 = 0; j < 163; j++) {
        if (d>=end) { break; }
        var dist: f32 = arcade(eye+ray*d,scroll);
        if (dist<0.0015+0.00013*d) { return d; }
        d += max(0.001,dist*0.89);
    }
    return limit;
}

fn pierTrace(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> f32 {
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    if (rigChanged()) {
        // From an aisle the near row stands before the far one.
        var near: f32 = pierRow(eye,ray,limit,scroll,-side);
        if (near<limit) { return near; }
    }
    return pierRow(eye,ray,limit,scroll,side);
}

// Groin vaults meet the side arcades at the same spring line.
fn ceiling(p: vec3f, scroll: f32) -> f32 {
    var x: f32 = abs(p.x);
    var z: f32 = abs(centered(p.z+scroll,BAY_Z));
    var nave: f32 = arch(vec2f(x,p.y-3.71),3.761,3.891);
    var aisle: f32 = arch(vec2f(x-5.13,p.y-3.53),2.59,2.11);
    var crossCut: f32 = min(arch(vec2f(2.5-z,p.y-3.57),2.45,2.097),x-1.34);
    var vault: f32 = max(nave,max(aisle,crossCut));
    var cut: f32 = max(z-0.194,vault-0.229);
    cut = min(cut,max(z-0.311,vault-0.093));
    var diag: f32 = abs(0.69*x+z-2.5)*0.81;
    cut = min(cut,max(max(diag-0.087,x-3.21),vault-0.137));
    return min(vault,cut);
}
fn roofTrace(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> f32 {
    var stop: f32 = limit;
    if (ray.y<0.013) {
        // A level or falling ray meets the vaults only from among them.
        if (!rigChanged() || eye.y<=3.98) { return limit; }
        if (ray.y<0.0) { stop = min(limit,(3.98-eye.y)/ray.y); }
    }
    var d: f32 = 0.0;
    if (ray.y>=0.013) { d = max(0.0,(3.35-eye.y)/ray.y); }
    for (var i: i32 = 0; i<130; i++) {
        if (d>=stop || (i>=72 && !rigChanged())) { break; }
        var p: vec3f = eye+ray*d;
        var h: f32 = ceiling(p,scroll);
        if (h<0.002+0.00011*d) { return d; }
        var rise: f32 = 0.0;
        if (ray.y>=0.013) { rise = (3.98-p.y)/ray.y; }
        d += max(h*0.97,rise);
    }
    return limit;
}

// Stagger the growing salt curtains on separate seams. Each taper has
// a rounded mineral collar, a faceted shaft and a narrow point.
fn frost(p: vec3f, scroll: f32) -> f32 {
    var q: vec2f = p.xz+vec2f(0.0,scroll);
    var id: vec2f = floor(q*4.0);
    var seed: f32 = hashCell(vec2i(vec2f(id.x,wrapMod(id.y,60.0))));
    var local: vec2f = fract(q*4.0)-vec2f(0.5);
    var z: f32 = abs(centered((id.y+0.5)*0.25-2.5,BAY_Z));
    var x: f32 = abs((id.x+0.5)*0.25);
    var patchiness: f32 = 0.49+0.53*cos(4.1*x+1.6*z)+0.31*sin(9.1*x-5.7*z);
    var bunch: f32 = sat(patchiness-0.45*z-0.071*x);
    if (seed<0.63 || bunch<0.087) { return 10.0; }
    var drop: f32 = 0.279+(0.211+1.41*bunch)*sq(seed);
    var tip: f32 = 7.47-0.29*x-0.081*x*x-drop;
    var h: f32 = sat((p.y-tip)/drop);
    var r: f32 = 0.004+(0.016+0.041*seed)*sq(h);
    var u: vec2f = abs(local*0.25+vec2f(0.037*seed-0.019,0.041*seed-0.021)*h);
    var rad: f32 = max(max(u.x,u.y),0.7071*(u.x+u.y));
    return max(tip-p.y,rad-r);
}
fn frostTrace(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> f32 {
    if (ray.y<=0.03 && !rigChanged()) { return limit; }
    var col: vec2f = slab(eye.x,ray.x,2.0);
    if (rigChanged()) { col = overlap(col,slab(eye.y-6.2305,ray.y,1.2695)); }
    var d: f32 = max(max(0.0,col.x),(4.961-eye.y)/max(0.03,ray.y));
    if (ray.y<=0.03) { d = max(0.0,col.x); }
    var end: f32 = min(limit,col.y);
    for (var i: i32 = 0; i<167; i++) {
        if (d>=end) { break; }
        var p: vec3f = eye+d*ray;
        var h: f32 = frost(p,scroll);
        if (h < 0.00091) { return d; }
        var cell: vec2f = p.xz+vec2f(0.0,scroll);
        var dir: vec2f = step(vec2f(0.0),ray.xz);
        var dist: vec2f = abs(dir-fract(4.0*cell))*0.25/max(abs(ray.xz),vec2f(0.000001));
        d += max(0.002,min(min(dist.x,dist.y)+0.0005,0.77*h));
    }
    return limit;
}
fn sanctuary(p: vec3f) -> f32 {
    var archD: f32 = arch(vec2f(p.x,p.y-2.7),3.32,2.68);
    var doorway: f32 = arch(vec2f(p.x,p.y-2.35),2.57,1.53);
    var altar: f32 = max(abs(p.z-37.43)-0.47,max(abs(p.x)-0.87,p.y-1.19));
    var table: f32 = max(abs(p.z-37.43)-0.61,max(abs(p.x)-0.97,abs(p.y-1.21)-0.097));
    var niche: f32 = max(36.2-p.z,archD);
    niche = min(niche,max(38.19-p.z,doorway));
    return min(min(niche,39.64-p.z),min(altar,table));
}
fn terrace(p: vec3f, scroll: f32) -> f32 {
    var x: f32 = abs(p.x);
    var shelf: f32 = max(2.071-x,p.y-0.23);
    shelf = min(shelf,max(2.379-x,p.y-0.373));
    shelf = min(shelf,max(2.67-x,p.y-0.531));
    var z: f32 = p.z+scroll;
    var lip: f32 = abs(centered(z-2.5+0.241*cos(1.411*p.x)+0.049*sin(7.3*p.x),5.0));
    var face: f32 = 0.239+0.009*sin(7.7*p.x+1.25663706*z)+0.011*cos(31.0*p.x);
    var weir: f32 = max(max(p.y-face,(lip-0.091-0.21*(face-p.y))*0.81),x-2.121);
    return min(shelf,weir);
}
fn floorTrace(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> f32 {
    if (ray.y>=-0.001 && eye.y>0.54) { return limit; }
    var d: f32 = 0.001;
    if (eye.y>0.54) { d = (eye.y-0.54)/(-ray.y); }
    for (var k: i32 = 0; k < 187; k++) {
        if (d>=limit) { break; }
        var p: vec3f = eye+ray*d;
        var h: f32 = terrace(p,scroll);
        if (h<0.0011) { return d; }
        if (ray.y>0.0 && p.y>0.54) { break; }
        var drop: f32 = max(0.0,(p.y-0.301)/max(0.001,-ray.y));
        var stepX: f32 = max(0.0,(2.071-abs(p.x))/max(abs(ray.x),0.001));
        d += max(h*0.74,min(drop,stepX));
    }
    return limit;
}
// Leave an apse toward the nave, from the doorway niche or the chancel.
fn apseLeave(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var end: f32 = limit;
    var a: f32 = 0.0;
    for (var k: i32 = 0; k<2; k++) {
        var base: f32 = 2.35;
        var width: f32 = 1.53;
        var rise: f32 = 2.57;
        var wall: f32 = 38.19;
        if (k==1) { base = 2.7; width = 2.68; rise = 3.32; wall = 36.2; }
        if (eye.z<=wall) { continue; }
        var b: f32 = (wall-eye.z)/ray.z;
        var start: vec2f = eye.xy-vec2f(0.0,base);
        if (arch(start+ray.xy*b,rise,width)>0.0) { a = b; continue; }
        for (var j: i32 = 0; j<13; j++) {
            var m: f32 = 0.5*(a+b);
            if (arch(start+ray.xy*m,rise,width)>0.0) { a = m; } else { b = m; }
        }
        return min(end,b);
    }
    return end;
}

fn sanctuaryHit(eyeIn: vec3f, rayIn: vec3f, limitIn: f32) -> f32 {
    var eye: vec3f = eyeIn;
    var ray: vec3f = rayIn;
    var limit: f32 = limitIn;
    if (rigChanged()) {
        // A second apse closes the nave behind the original shot.
        if (ray.z<0.0) { eye.z = -eye.z; ray.z = -ray.z; }
        ray.z = max(0.000001,ray.z);
        if (eye.z< -36.2) { limit = apseLeave(vec3f(eye.xy,-eye.z),vec3f(ray.xy,-ray.z),limit); }
    }
    var nearD: f32 = (36.2-eye.z)/ray.z;
    if (nearD>=limit && !rigChanged()) { return limit; }
    var midD: f32 = (38.19-eye.z)/ray.z;
    var farD: f32 = (39.64-eye.z)/ray.z;
    var end: f32 = min(limit,farD);
    for (var k: i32 = 0; k<2; k++) {
        var a: f32 = nearD;
        var b: f32 = min(midD,end);
        var base: f32 = 2.7;
        var width: f32 = 2.68;
        var rise: f32 = 3.32;
        if (k==1) { a = midD; b = end; base = 2.35; width = 1.53; rise = 2.57; }
        a = max(0.0,a);
        if (a>=end) { break; }
        if (b<=0.0) { continue; }
        var start: vec2f = eye.xy-vec2f(0.0,base);
        if (arch(start+ray.xy*b,rise,width)>0.0) { continue; }
        if (arch(start+ray.xy*a,rise,width)<=0.0) { end = a; break; }
        for (var j: i32 = 0; j<13; j++) {
            var m: f32 = 0.5*(a+b);
            if (arch(start+ray.xy*m,rise,width)>0.0) { a = m; } else { b = m; }
        }
        end = b;
    }
    var low: vec2f = overlap(slab(eye.x,ray.x,0.87),slab(eye.z-37.43,ray.z,0.47));
    low = overlap(low,slab(eye.y-0.49,ray.y,0.70));
    var top: vec2f = overlap(slab(eye.x,ray.x,0.97),slab(eye.z-37.43,ray.z,0.61));
    top = overlap(top,slab(eye.y-1.21,ray.y,0.097));
    if (low.y>=low.x && low.x>0.0) { end = min(end,low.x); }
    if (top.y>=top.x && top.x>0.0) { end = min(end,top.x); }
    if (rigChanged()) {
        // The altar of the apse at the back of the eye.
        low = overlap(slab(eye.x,ray.x,0.87),slab(eye.z+37.43,ray.z,0.47));
        low = overlap(low,slab(eye.y-0.49,ray.y,0.70));
        top = overlap(slab(eye.x,ray.x,0.97),slab(eye.z+37.43,ray.z,0.61));
        top = overlap(top,slab(eye.y-1.21,ray.y,0.097));
        if (low.y>=low.x && low.x>0.0) { end = min(end,low.x); }
        if (top.y>=top.x && top.x>0.0) { end = min(end,top.x); }
    }
    return end;
}
fn traceSalt(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> vec2f {
    var d: f32 = min(limit,(6.94-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(0.00001,abs(ray.x)));
    var mat: f32 = 1.0;
    var altar: f32 = sanctuaryHit(eye,ray,d);
    if (altar<d) { d = altar; mat = 6.0; }
    var pier: f32 = pierTrace(eye,ray,d,scroll);
    if (pier<d) { d = pier; mat = 4.0; }
    var vault: f32 = roofTrace(eye,ray,d,scroll);
    if (vault<d) { d = vault; mat = 5.0; }
    var stal: f32 = frostTrace(eye,ray,d,scroll);
    if (stal<d) { d = stal; mat = 3.0; }
    var stepD: f32 = floorTrace(eye,ray,d,scroll);
    if (stepD<d) { d = stepD; mat = 2.0; }
    return vec2f(d,mat);
}
// Open air in the hall: under the vaults, over brine and terraces, between
// walls, piers and altars. Negative inside the salt.
fn openAir(p: vec3f, scroll: f32) -> f32 {
    var air: f32 = min(6.94-abs(p.x),p.y-0.135);
    air = min(air,sanctuary(vec3f(p.xy,abs(p.z))));
    air = min(air,terrace(p,scroll));
    if (p.y>3.3) { air = min(air,ceiling(p,scroll)); }
    if (p.y>4.9) { air = min(air,frost(p,scroll)); }
    return min(air,arcade(p,scroll));
}

// Where a ray first stands in the open hall. A wall, a vault or the floor
// seen from behind is not drawn. -1 is never.
fn hallEntry(eye: vec3f, ray: vec3f, scroll: f32) -> f32 {
    var inv: vec3f = vec3f(inverseSlope(ray.x),inverseSlope(ray.y),inverseSlope(ray.z));
    var a: vec3f = (vec3f(-6.94,0.14,-39.64)-eye)*inv;
    var b: vec3f = (vec3f(6.94,7.5,39.64)-eye)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    var d: f32 = max(0.0,max(lo.x,max(lo.y,lo.z)));
    var end: f32 = min(hi.x,min(hi.y,hi.z));
    for (var i: i32 = 0; i<400; i++) {
        if (d>=end) { return -1.0; }
        var air: f32 = openAir(eye+ray*d,scroll);
        if (air>0.0041) { return d; }
        d += max(0.007,0.9*abs(air));
    }
    return -1.0;
}

fn relief(p: vec3f, scroll: f32, part: i32) -> f32 {
    if (part==2) { return terrace(p,scroll); }
    if (part==3) { return frost(p,scroll); }
    if (part==4) { return arcade(p,scroll); }
    if (part==5) { return ceiling(p,scroll); }
    if (part==6) { return sanctuary(vec3f(p.xy,abs(p.z))); }
    return 6.94-abs(p.x);
}
fn calcSaltNormal(p: vec3f, scroll: f32, part: i32) -> vec3f {
    var e: vec3f = vec3f(0.0021,0.0,0.0);
    var m: f32 = relief(p,scroll,part);
    var n: vec3f = vec3f(relief(p+e,scroll,part),relief(p+e.yxy,scroll,part),relief(p+e.yyx,scroll,part));
    return normalize(n-vec3f(m)+vec3f(0.000001));
}

fn fixture(bay: f32) -> vec3f {
    if (wrapMod(bay,3.0)==1.0) { return vec3f(0.42,0.871,1.28); }
    return vec3f(2.91,1.46,0.51);
}
fn evalCathedralLights(p: vec3f, n: vec3f, scroll: f32, t: f32) -> vec3f {
    var b0: f32 = floor((p.z+scroll)/BAY_Z+0.5);
    var sum: vec3f = vec3f(0.0);
    for (var j: i32 = -1; j<=1; j++) {
        var bay: f32 = b0+f32(j);
        var z: f32 = bay*BAY_Z-scroll;
        var light: vec3f = fixture(bay);
        var pulse: f32 = 0.97+0.03*sin(2.0*t+wrapMod(bay,3.0)*2.09);
        for (var i: i32 = 0; i<2; i++) {
            var x: f32 = (2.0*f32(i)-1.0)*2.72;
            var delta: vec3f = vec3f(x,0.65,z-0.78)-p;
            var d2: f32 = dot(delta,delta);
            var dir: vec3f = delta/max(0.01,sqrt(d2));
            var cone: f32 = 0.173+0.88*smoothstep(-0.13,0.841,-dir.y);
            var facing: f32 = 0.176+0.83*sat(dot(dir,n));
            sum += light*(cone*facing*pulse/(0.157+0.81*d2));
        }
    }
    var apse: f32 = 36.97;
    if (rigChanged() && p.z<0.0) { apse = -apse; }
    var altar: vec3f = vec3f(0.0,2.34,apse)-p;
    var warm: f32 = sat(dot(n,normalize(altar+vec3f(0.00001))));
    sum += vec3f(2.71,1.57,0.731)*(0.13+0.87*warm)/(1.0+0.091*dot(altar,altar));
    var y: f32 = 5.43-p.y;
    var z: f32 = centered(p.z+scroll-2.5,BAY_Z);
    var x: f32 = p.x+3.18;
    var slit: f32 = sq(x)+sq(z)+sq(y);
    var window: vec3f = normalize(vec3f(-x,y,-z)+vec3f(0.00001));
    var beam: f32 = 0.14+0.86*sat(dot(n,window));
    sum += vec3f(1.29,2.07,3.11)*beam/(0.19+0.77*slit);
    sum += vec3f(0.571,0.531,0.47)*bell(z*0.41)*smoothstep(3.61,6.83,p.y)*(0.13+sat(-n.y));
    sum += vec3f(0.103,0.14,0.193)*smoothstep(4.13,6.79,abs(p.x));
    return sum*(0.378+1.12*uniforms.uplight);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), f.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), f.x),
        f.y
    );
}

fn fbm3Z(pIn: vec2f, repY: f32) -> f32 {
    var p: vec2f = pIn;
    var v: f32 = 0.0;
    var a: f32 = 0.5;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(p, r);
        p = vec2f(p.x * 2.03 + 7.13, p.y * 2.0 + 0.37 * r);
        r *= 2.0;
        a *= 0.5;
    }
    return v / 0.875;
}

fn shadeHalite(p: vec3f, ray: vec3f, reach: f32, matId: i32, zScroll: f32, t: f32, isRefl: bool) -> vec3f {
    var n: vec3f = calcSaltNormal(p,zScroll,matId);
    var isApse: bool = (p.z > 36.15);
    if (rigChanged()) { isApse = abs(p.z)>36.15; }
    var pzLin: f32 = p.z+zScroll;
    if (isApse) { pzLin = abs(p.z); }
    var az: f32 = pzLin * (6.28318530718 / PERIOD_Z);

    var tw: vec3f = abs(n);
    tw = tw * tw;
    tw /= max(0.0001, tw.x + tw.y + tw.z);

    var chiseled: f32 = 0.0;
    var chipF: f32 = 0.0;
    var crystalFace: f32 = 0.0;
    var crystalGlint: f32 = 0.0;
    if (isRefl) {
        if (tw.x > 0.01) { chiseled += noise2Z(vec2f(p.y * 2.2, pzLin * 2.0), 30.0) * tw.x; }
        if (tw.y > 0.01) { chiseled += noise2Z(vec2f(p.x * 2.2, pzLin * 2.0), 30.0) * tw.y; }
        if (tw.z > 0.01) { chiseled += noise2Z(vec2f(p.x * 2.2, p.y * 2.2), 1024.0) * tw.z; }
        chipF = chiseled;
        crystalFace = chiseled;
        crystalGlint = chiseled;
    } else {
        if (tw.x > 0.01) {
            var chX: f32 = fbm3Z(vec2f(p.y * 2.2, pzLin * 2.0), 30.0);
            var cpX: f32 = fbm3Z(vec2f(p.y * 5.2 + chX * 0.9, pzLin * 5.0), 75.0);
            chiseled += chX * tw.x;
            chipF += cpX * tw.x;
            crystalFace += noise2Z(vec2f(p.y * 16.0 + cpX * 1.4, pzLin * 16.0), 240.0) * tw.x;
            crystalGlint += noise2Z(vec2f(p.y * 32.0, pzLin * 32.0), 480.0) * tw.x;
        }
        if (tw.y > 0.01) {
            var chY: f32 = fbm3Z(vec2f(p.x * 2.2, pzLin * 2.0), 30.0);
            var cpY: f32 = fbm3Z(vec2f(p.x * 5.2 + chY * 0.9, pzLin * 5.0), 75.0);
            chiseled += chY * tw.y;
            chipF += cpY * tw.y;
            crystalFace += noise2Z(vec2f(p.x * 16.0 + cpY * 1.4, pzLin * 16.0), 240.0) * tw.y;
            crystalGlint += noise2Z(vec2f(p.x * 32.0, pzLin * 32.0), 480.0) * tw.y;
        }
        if (tw.z > 0.01) {
            var chZ: f32 = fbm3Z(vec2f(p.x * 2.2, p.y * 2.2), 1024.0);
            var cpZ: f32 = fbm3Z(vec2f(p.x * 5.2 + chZ * 0.9, p.y * 5.2), 1024.0);
            chiseled += chZ * tw.z;
            chipF += cpZ * tw.z;
            crystalFace += noise2Z(vec2f(p.x * 16.0 + cpZ * 1.4, p.y * 16.0), 1024.0) * tw.z;
            crystalGlint += noise2Z(vec2f(p.x * 32.0, p.y * 32.0), 1024.0) * tw.z;
        }
    }

    var blur: f32 = smoothstep(2.3,14.51,reach*720.0/max(1.0,min(uniforms.resolution.y,1.24*uniforms.resolution.x)));
    crystalGlint = mix(crystalGlint,0.49,blur*0.91);
    crystalFace = mix(crystalFace,0.51,blur*0.69);
    var fold: f32 = p.y+0.139*sin(3.0*az+1.61*p.x)+0.217*sin(p.y*1.29+az+1.21*chiseled)+0.209*(chipF-0.51);
    var layer: f32 = 0.5+0.5*cos(fold*11.71+1.51*sin(fold*3.79));
    var band: f32 = 0.5+0.5*sin(fold*21.7+1.11*chiseled);
    var rose: f32 = smoothstep(0.43,0.81,layer*0.52+band*0.341+chipF*0.24);
    var thread: f32 = abs(sin(fold*19.7+1.61*chipF+0.36*crystalFace));
    var vein: f32 = 1.0-smoothstep(0.01,0.21,thread);
    var slate: f32 = smoothstep(0.17,0.79,chiseled+0.16*band-0.13*crystalFace);
    var base: vec3f = mix(vec3f(0.077,0.08,0.093),vec3f(0.473,0.469,0.433),slate);
    base = mix(base,vec3f(0.61,0.293,0.227)*(0.38+chipF),0.34*rose);
    base = mix(base,vec3f(0.941,0.911,0.871),vein*0.33);
    var seam: f32 = abs(sin(0.47*p.x+az*2.0+fold*3.17+chiseled*2.89));
    var hairline: f32 = bell((seam-0.117)*27.0)*(1.0-0.71*blur);
    var mica: f32 = noise2Z(vec2f(136.0*p.x+51.0*p.y,pzLin*121.0+89.0*p.y),1815.0);
    base *= (0.21+0.53*crystalFace+0.53*crystalGlint+0.21*chipF)*(0.48+0.81*chiseled);
    base *= (0.731+0.539*mix(mica,0.52,blur))*(1.0-0.63*hairline);
    base += vec3f(0.231,0.221,0.193)*bell((seam-0.181)*24.0)*chipF;
    var bump: vec3f = vec3f(chipF-0.5,crystalFace-0.5,crystalGlint-0.5);
    n = normalize(n+bump*(0.29+0.39*vein));
    if (isApse) {
        var archDist: f32 = abs(length(vec2f(p.x * 1.15, max(0.0, p.y - 2.25) * 0.85)) - 1.55);
        var archTrim: f32 = 1.0 - smoothstep(0.05, 0.24, archDist);
        var ribs: f32 = 1.0 - smoothstep(0.04, 0.14, abs(fract(p.x * 1.25 + 0.5) - 0.5));
        base = mix(base, vec3f(0.62, 0.52, 0.36), archTrim * 0.68);
        base *= (0.82 + 0.26 * ribs);
    }

    if ((matId == 2 && abs(p.x)<2.09) || matId == 3) {
        base = mix(vec3f(0.139,0.107,0.086),vec3f(0.914,0.871,0.759),sq(0.16+chipF));
    }

    var saltCrust: f32 = (1.0 - smoothstep(0.10, 0.46, p.y)) * smoothstep(0.30, 0.74, chipF);
    base = mix(base,vec3f(0.82,0.81,0.743),saltCrust*0.21);
    if (matId==2 || matId==3) {
        var mineral: f32 = noise2(vec2f(p.x*57.0+11.0*p.y,p.y*91.0+5.1*p.x));
        var drip: f32 = noise2(vec2f(p.x*79.0,p.y*6.01+sin(az)));
        var lip: f32 = smoothstep(0.181,0.231,p.y);
        base *= 0.06+0.73*drip+0.61*mineral+0.15*lip;
        if (matId==3) { base += vec3f(0.24,0.23,0.19)*sq(mineral); }
    }

    var z: f32 = centered(p.z+zScroll,BAY_Z);
    var shelfShade: f32 = 1.0;
    if (matId==4) {
        var x: f32 = abs(abs(p.x)-3.61);
        var channel: f32 = min(abs(z),x);
        var lip: f32 = min(abs(p.y-3.41),abs(p.y-0.831));
        var axis: f32 = min(abs(channel-0.32),abs(channel-0.409));
        shelfShade *= 1.0-0.513*bell(lip*14.1);
        shelfShade *= 1.0-0.39*bell((axis-0.009)*81.0)*smoothstep(1.11,1.26,p.y);
        var gilt: f32 = bell((p.y-3.663)*51.3)+bell((p.y-0.951)*71.1);
        base += vec3f(0.371,0.251,0.139)*gilt;
    }
    if (matId==2) {
        var x: f32 = abs(p.x);
        var seamD: f32 = min(abs(x-2.379),abs(x-2.67));
        shelfShade *= 1.0-0.61*bell(seamD*19.0)*sat(n.y);
        var edge: f32 = min(abs(p.y-0.231),abs(p.y-0.371));
        base += vec3f(0.17,0.161,0.13)*bell(97.0*edge)*(1.0-sat(n.y));
        var chisels: f32 = noise2Z(vec2f(29.0*p.x+13.0*p.y,pzLin*61.0+3.11*p.y),915.0);
        base *= mix(0.29+1.39*chisels,0.93,blur);
    }
    var lights: vec3f = evalCathedralLights(p, n, zScroll, t);
    var graze: f32 = pow(1.0 - sat(dot(n, -ray)), 2.6);
    var lowZone: f32 = 1.0 - smoothstep(0.15, 2.35, p.y);
    var rimCatch: f32 = (0.35 + 0.65 * smoothstep(0.48, 0.86, chipF)) * (0.35 + 0.65 * graze);
    var hotWash: vec3f = lights * (0.32 * graze + 0.58 * lowZone * rimCatch);

    var facetSpec: f32 = pow(sat(crystalFace), 9.0) * (0.28 + 0.72 * graze) * 0.42;
    var glintSpec: f32 = pow(sat(crystalGlint), 14.0) * smoothstep(0.50, 0.86, chipF) * 1.15;

    var brineProx: f32 = exp(-0.24 * max(0.0, p.y)) * (1.0 - smoothstep(1.8, 5.2, abs(p.x)));
    var brineBounce: vec3f = vec3f(0.07, 0.29, 0.27) * (0.45 + 0.65 * uniforms.brine) * brineProx * (0.45 + 0.55 * sat(-n.y));
    var amb: vec3f = vec3f(0.303, 0.331, 0.391) * (0.5 + 0.5 * sat(n.y * 0.5 + 0.5));

    var aisleAO: f32 = 0.51 + 0.49 * smoothstep(0.0, 2.8, 6.4 - abs(p.x));
    var lit: vec3f = base*(amb+brineBounce+lights)+hotWash+lights*(facetSpec+glintSpec);
    return lit*aisleAO*shelfShade;
}

// Analytic heights and slopes drive the surface, refracted floor,
// reflected arches and the focusing of light on the basin bed.
fn wave(p: vec2f, t: f32) -> vec3f {
    var a: vec2f = vec2f(3.27,2.93215314);
    var b: vec2f = vec2f(-2.19,6.70206433);
    var c: vec2f = vec2f(6.21,11.72861257);
    var u: f32 = dot(a,p)+2.0*t;
    var v: f32 = dot(b,p)-3.0*t;
    var w: f32 = dot(c,p)+4.0*t;
    var y: f32 = 0.0041*sin(u)+0.0021*sin(v)+0.00073*sin(w);
    var slope: vec2f = a*(0.0041*cos(u))+b*(0.0021*cos(v))+c*(0.00073*cos(w));
    return vec3f(y,slope)*(0.40+0.53*uniforms.brine);
}
fn waterTrace(eye: vec3f, ray: vec3f, t: f32, scroll: f32) -> f32 {
    if (ray.y>=-0.027) { return 120.0; }
    var d: f32 = (eye.y-0.14)/(-ray.y);
    var far: f32 = 79.0;
    if (d>far || abs(eye.x+ray.x*d)>2.21) { return 120.0; }
    for (var k: i32 = 0; k<4; k++) {
        var p: vec3f = eye+ray*d;
        var h: vec3f = wave(p.xz+vec2f(0.0,scroll),t);
        var den: f32 = max(0.021,dot(h.yz,ray.xz)-ray.y);
        d += (p.y-0.14-h.x)/den;
    }
    return d;
}
fn caustic(p: vec2f, t: f32) -> f32 {
    var k: vec2f = vec2f(8.19,5.02654825);
    var l: vec2f = vec2f(-4.37,11.72861257);
    var m: vec2f = vec2f(7.89,14.66076572);
    var a: f32 = 0.0063*sin(dot(k,p)+2.0*t);
    var b: f32 = 0.0037*sin(dot(l,p)-3.0*t);
    var c: f32 = 0.0018*sin(dot(m,p)+4.0*t);
    var bend: vec2f = a*k*k+b*l*l+c*m*m;
    var shear: f32 = a*k.x*k.y+b*l.x*l.y+c*m.x*m.y;
    var jacobian: f32 = (1.0-bend.x)*(1.0-bend.y)-shear*shear;
    return 0.117/sqrt(sq(jacobian)+0.009);
}
// 0 in the original shot, 1 after the first degrees of a turn.
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The original shot measures detail by the distance ahead. A turned view
// takes the distance from its own eye.
fn reachOf(eye: vec3f, p: vec3f) -> f32 {
    if (!rigChanged()) { return p.z; }
    return mix(p.z,max(abs(p.z-eye.z),0.7*length(p.xz-eye.xz))*rigFov(),leaving());
}

fn shadeBrine(eye: vec3f, p: vec3f, ray: vec3f, t: f32, scroll: f32) -> vec3f {
    var q: vec2f = p.xz+vec2f(0.0,scroll);
    var h: vec3f = wave(q,t);
    var grit: f32 = noise2Z(vec2f(q.x*14.0,q.y*21.0)+vec2f(0.36*cos(t),0.31*sin(t)),315.0);
    var fine: f32 = noise2Z(vec2f(q.x*29.0,q.y*39.0)+vec2f(0.27*sin(t),0.39*cos(t)),585.0);
    var n: vec3f = normalize(vec3f(-h.y+0.009*(grit-0.5),1.0,-h.z+0.014*(fine-0.5)));
    var refr: vec3f = refract(ray,n,0.751);
    var height: f32 = 0.171+0.49*(1.0-smoothstep(0.13,2.19,abs(p.x)));
    var bed: vec2f = q+refr.xz*(height/max(0.23,-refr.y));
    var salt: f32 = fbm3Z(bed*4.0,60.0);
    var shale: f32 = fbm3Z(bed*9.0+vec2f(0.83*salt),135.0);
    var lens: f32 = caustic(bed+vec2f(0.037*shale),t);
    var lamp: f32 = bell((abs(bed.x)-1.57)*2.69)*bell(centered(bed.y-0.53,5.0)*1.61);
    var fissure: f32 = smoothstep(0.0,0.091,abs(salt+0.27*shale-0.611));
    var sand: vec3f = mix(vec3f(0.011,0.087,0.091),vec3f(0.19,0.391,0.241),salt);
    sand *= (0.11+1.39*shale)*(0.23+0.73*fissure)*(0.27+1.19*lens);
    var bottom: vec3f = sand+vec3f(0.007,0.073,0.057)*height;
    bottom += vec3f(1.491,1.047,0.384)*lamp*(0.19+2.43*sq(shale)+1.19*lens);
    bottom *= 0.49+0.83*uniforms.brine;
    var bounce: vec3f = normalize(reflect(ray,n));
    var origin: vec3f = p+vec3f(0.0,0.0041,0.0);
    var hit: vec2f = traceSalt(origin,bounce,51.0,scroll);
    var mirrored: vec3f = origin+bounce*hit.x;
    var reflected: vec3f = shadeHalite(mirrored,bounce,reachOf(eye,mirrored),i32(hit.y),scroll,t,true);
    var haze: f32 = 1.0-exp(-max(0.0,hit.x-4.0)*(0.007+0.016*uniforms.mist));
    reflected = mix(reflected,vec3f(0.11,0.143,0.163),haze);
    var fresnel: f32 = 0.107+0.71*pow(1.0-sat(dot(n,-ray)),3.61);
    return mix(bottom,reflected,fresnel);
}

// Integrate a finite shaft through each clerestory. Intersect the
// light with the visible interval, including the nearest arcade.
fn dustLight(eye: vec3f, ray: vec3f, depth: f32, scroll: f32, t: f32) -> vec3f {
    if (uniforms.mist<0.001) { return vec3f(0.0); }
    var light: vec3f = vec3f(0.0);
    var slope: vec3f = vec3f(ray.x+0.761*ray.y,0.151*ray.y,ray.z+0.29*ray.y);
    var inv: f32 = 1.0/max(0.001,dot(slope,slope));
    var z0: f32 = floor((eye.z+scroll)/5.0)*5.0+2.5-scroll;
    var lean: f32 = 1.4;
    var sense: f32 = 1.0;
    var first: i32 = 0;
    if (rigChanged()) {
        // The shafts lean, so a ray across the nave meets those beside it.
        lean = mix(1.4,3.0,leaving());
        first = -1;
        if (ray.z<0.0) { sense = -1.0; }
    }
    for (var j: i32 = first; j<6; j++) {
        var z: f32 = z0+sense*f32(j)*5.0;
        if (sense*(z-eye.z)>depth*abs(ray.z)+lean) { break; }
        var start: vec3f = vec3f(eye.x+0.761*eye.y-1.214,0.151*(eye.y-4.37),eye.z-z+0.29*(eye.y-5.51));
        var mid: f32 = -dot(slope,start)*inv;
        var q: vec3f = start+mid*slope;
        var l2: f32 = dot(q,q);
        if (l2>=1.69) { continue; }
        var halfSpan: f32 = sqrt((1.69-l2)*inv);
        var a: f32 = max(0.0,mid-halfSpan);
        var b: f32 = min(depth,mid+halfSpan);
        if (a>=b) { continue; }
        var mass: f32 = 0.0;
        for (var k: i32 = 0; k<4; k++) {
            var d: f32 = mix(a,b,(f32(k)+0.5)*0.25);
            var local: vec3f = start+d*slope;
            var stripe: f32 = noise2(vec2f(11.3*local.x,4.1*local.z));
            var peak: f32 = exp(-1.7*dot(local,local)-1.91*sq(local.x));
            var grain: f32 = noise2(vec2f(local.x+0.191*sin(t),local.y*3.0+0.14*cos(t)+local.z));
            mass += peak*(0.23+1.19*stripe)*(0.371+grain);
        }
        if (j<0) { mass *= leaving(); }
        light += vec3f(0.311,0.451,0.61)*mass*(b-a)*uniforms.mist*0.21;
    }
    return light;
}
fn applyAtmosphere(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, zScroll: f32) -> vec3f {
    var d: f32 = max(0.0, min(depth, 40.0) - 4.0);
    var tau: f32 = d * (0.006 + 0.011 * uniforms.mist);
    var fogCol: vec3f = mix(vec3f(0.075, 0.10, 0.12), vec3f(0.32, 0.22, 0.12) * (0.45 + 0.55 * uniforms.uplight), 0.46);
    var outCol: vec3f = mix(col, fogCol, 1.0 - exp(-tau));

    if (ray.z > 0.15 || rigChanged()) {
        var uBoost: f32 = 0.33 + 0.79 * uniforms.uplight;
        var startBay: f32 = floor((eye.z + zScroll) / BAY_Z);
        var sense: f32 = 1.0;
        var first: i32 = 0;
        if (rigChanged()) {
            // Sconces and uniforms.mist stand on both sides of a turned view.
            first = -1;
            if (ray.z<0.0) { sense = -1.0; startBay += 1.0; }
        }
        for (var k: i32 = first; k < 5; k++) {
            var b: f32 = startBay + sense * f32(k);
            var lz: f32 = (b - 0.156) * BAY_Z - zScroll;
            var fresh: f32 = 1.0;
            if (rigChanged()) {
                if (abs(lz) > 35.5) { continue; }
                // The shot leaves out the sconce beside its eye.
                if (sense * (lz - eye.z) <= 0.5) { fresh = leaving(); }
            } else if (lz <= eye.z + 0.5 || lz > 35.5) { continue; }
            var bMod: f32 = wrapMod(b, 3.0);
            var lCol: vec3f = fixture(b);
            var pulse: f32 = 0.95 + 0.05 * sin(2.0 * t + bMod * 2.1);
            for (var s: i32 = 0; s < 2; s++) {
                var sx: f32 = (2.0*f32(s)-1.0)*2.72;
                var lPos: vec3f = vec3f(sx, 0.693, lz);
                var toL: vec3f = lPos - eye;
                var lDist: f32 = length(toL);
                if (lDist > depth + 0.35) { continue; }
                var lDir: vec3f = toL / max(0.01, lDist);
                var angDist: f32 = length(ray - lDir) * lDist;
                var vis: f32 = smoothstep(lDist - 0.5, lDist + 0.05, depth);
                var halo: f32 = exp(-angDist * 7.5) * 0.65 + exp(-angDist * 2.0) * 0.12;
                outCol += lCol * uBoost * pulse * halo * fresh * vis / (1.0 + 0.016 * lDist * lDist) * (0.45 + 0.65 * uniforms.mist);
            }
            var mt: f32 = sense * (lz + 2.5 - eye.z) / max(0.15, abs(ray.z));
            var sheet: bool = sense * (lz + 2.5 - eye.z) > 3.0;
            if (sheet && mt > 3.5 && mt < depth && abs(lz + 2.5) < 35.5) {
                var mp: vec2f = eye.xy + ray.xy * mt;
                var band: f32 = exp(-sq((mp.y - 2.05) * 1.4)) * (1.0 - smoothstep(2.6, 5.2, abs(mp.x)));
                var mTex: f32 = fbm4(vec2f(mp.x * 0.72 + 0.24 * cos(t), bMod * 3.1 + 0.24 * sin(t)));
                outCol += vec3f(0.46, 0.48, 0.50) * band * mTex * uniforms.mist * 0.13 * exp(-0.04 * mt) * smoothstep(0.15, 0.4, abs(ray.z));
            }
        }
    }
    return outCol+dustLight(eye,ray,depth,zScroll,t);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var zScroll: f32 = fract(uniforms.time) * PERIOD_Z;
    var eye: vec3f = station(t);
    var ray: vec3f = gaze(uv, t);
    var entry: f32 = 0.0;
    var far: f32 = 52.0;
    if (rigChanged()) {
        entry = hallEntry(eye,ray,zScroll);
        if (entry<0.0) { return vec4f(0.010,0.009,0.009,0.0); }
        eye += ray*entry;
        far = 81.0;
    }

    var brineT: f32 = waterTrace(eye,ray,t,zScroll);
    var hit: vec2f = traceSalt(eye,ray,min(brineT+0.05,far),zScroll);
    var caveT: f32 = hit.x;
    var matId: i32 = i32(hit.y);
    var depth: f32 = caveT;
    var col: vec3f = vec3f(0.0);
    var wet: bool = brineT < caveT;
    if (wet) {
        depth = brineT;
        col = shadeBrine(eye, eye + ray * brineT, ray, t, zScroll);
    } else {
        var p: vec3f = eye + ray * caveT;
        col = shadeHalite(p, ray, reachOf(eye, p), matId, zScroll, t, false);
    }

    col = applyAtmosphere(eye, ray, col, depth, t, zScroll);
    return vec4f(max(col, vec3f(0.0)), depth + entry);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
