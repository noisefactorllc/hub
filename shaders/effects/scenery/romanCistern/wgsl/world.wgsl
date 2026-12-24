// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    uplights: f32,
    ripples: f32,
    mist: f32,
    patina: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    return vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(y0,y1)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn fbm4(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x + 0.60 * q.y, -0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

const BAY: f32 = 4.0;
const SPRING: f32 = 5.12;

fn localColumn(p: vec2f) -> vec2f {
    return vec2f(wrapMod(p.x,BAY),wrapMod(p.y+2.0,BAY))-vec2f(2.0);
}

fn bay(p: vec2f) -> vec2f {
    return vec2f(wrapMod(p.x+2.0,BAY),wrapMod(p.y,BAY))-vec2f(2.0);
}

fn sdBox(p: vec3f, b: vec3f) -> f32 {
    var q: vec3f = abs(p)-b;
    return length(max(q,vec3f(0.0)))+min(max(q.x,max(q.y,q.z)),0.0);
}

fn torus(p: vec2f, r: f32, y: f32, w: f32) -> f32 {
    return length(p-vec2f(r,y))-w;
}

fn bearing(p: vec2f) -> f32 {
    if (dot(p,p)<0.00000001) { return 0.0; }
    if (abs(p.x)<0.0000001) { return (2.0*step(0.0,p.y)-1.0)*0.25*TAU; }
    return atan2(p.y,p.x);
}

// Each tier rolls out from the bell and hooks down past its own lip.
// The lobes are cut into the blades, leaving the midrib standing.
fn acanthus(angle: f32, ry: f32, seed: f32) -> f32 {
    var u: f32 = wrapMod(angle*1.90985932+seed,1.0)-0.5;
    var v: f32 = sat(ry);
    var fold: f32 = 0.5+0.5*cos(v*17.0-abs(u)*8.0);
    var envelope: f32 = 1.0-smoothstep(0.18,0.48,abs(u)+0.11*fold);
    var spine: f32 = 0.36+0.64*exp(-sq(12.0*u));
    return (0.058+0.017*fold+spine*0.036)*envelope*sq(v)*smoothstep(0.0,0.16,ry)*(1.0-smoothstep(0.89,1.14,ry));
}

fn capital(q: vec3f, r: f32, a: f32) -> f32 {
    var level: f32 = q.y-4.32;
    var h: f32 = sat(level*1.79);
    var lip: f32 = acanthus(a,level*3.59,0.0)+acanthus(a,(level-0.17)*3.23,0.5);
    var bell: f32 = r-0.279-0.151*h*h-lip;
    var d: f32 = max(bell*0.41,max(-level,level-0.576));
    // Carved corner scrolls. Fold a pair of axes into the same mould.
    var corner: vec2f = abs(q.xz);
    var uv: vec2f = vec2f(min(corner.x,corner.y)-0.329,level-0.491);
    var curl: f32 = length(uv);
    var phase: f32 = curl*22.0-bearing(uv)/TAU;
    var incise: f32 = 0.012*smoothstep(0.13,0.37,abs(fract(phase)-0.5))*smoothstep(0.009,0.044,curl);
    var scroll: f32 = max(curl-0.113,abs(max(corner.x,corner.y)-0.337)-0.094+incise);
    d = min(d,scroll);
    var roll: f32 = torus(vec2f(r,level),0.287,0.01,0.032);
    var second: f32 = torus(vec2f(r,level),0.279,-0.043,0.014);
    d = min(d,min(roll,second));
    var abacus: f32 = sdBox(vec3f(q.x,level-0.604,q.z),vec3f(0.462,0.041,0.462))-0.011;
    var impost: f32 = sdBox(vec3f(q.x,level-0.741,q.z),vec3f(0.502,0.095,0.502))-0.013;
    var rail: f32 = sdBox(vec3f(q.x,level-0.839,q.z),vec3f(0.548,0.031,0.548))-0.009;
    return min(d,min(abacus,min(impost,rail)));
}

fn column(p: vec3f, wear: f32) -> f32 {
    var r: f32 = length(p.xz);
    var y: f32 = p.y;
    var h: vec2f = vec2f(r,y);
    var taper: f32 = 0.332-0.062*sat((y-0.38)*0.253);
    var a: f32 = bearing(p.xz);
    var flute: f32 = sat(0.5-0.5*cos(20.0*a));
    var cut: f32 = (0.007+0.017*wear)*smoothstep(0.06,0.99,flute);
    cut *= smoothstep(0.345,0.433,y)*(1.0-smoothstep(4.16,4.26,y));
    var d: f32 = max(r-taper+cut,max(0.223-y,y-4.35));
    if (y<0.96) {
        var plinth: f32 = sdBox(vec3f(p.x,y-0.013,p.z),vec3f(0.488,0.108,0.488))-0.011;
        var socle: f32 = sdBox(vec3f(p.x,y-0.165,p.z),vec3f(0.448,0.044,0.448))-0.009;
        var lower: f32 = torus(h,0.361,0.226,0.058);
        var upper: f32 = torus(h,0.338,0.325,0.027);
        d = min(d,min(min(plinth,socle),min(lower,upper)));
        d = min(d,max(r-0.353,abs(y-0.252)-0.054));
    } else { d = min(d,y-0.355); }
    if (y>3.63) { d = min(d,capital(p,r,a)); }
    else { d = min(d,4.24-y); }
    return d;
}

fn stoneVariation(center: vec2f) -> f32 {
    return hash21(vec2i(vec2f(floor(center.x*0.25),wrapMod(floor(center.y*0.25+0.25),6.0))));
}

// Traverse column cells in order. Narrow tall columns get a second
// cylindrical bound before the carved shaft and capital are evaluated.
fn columnTrace(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var delta: vec2f = 2.0*step(vec2f(0.0),ray.xz)-vec2f(1.0);
    var center: vec2f = floor((eye.xz+vec2f(0.0,2.0))*0.25)*4.0+vec2f(2.0,0.0);
    var boundary: vec2f = (center+2.0*delta-eye.xz)*inv.xz;
    for (var i: i32 = 0; i<27; i++) {
        var rel: vec3f = eye-vec3f(center.x,2.535,center.y);
        var a: vec3f = -rel*inv;
        var r: vec3f = vec3f(0.565,2.67,0.565)*abs(inv);
        var lo: vec3f = a-r;
        var hi: vec3f = a+r;
        var t: f32 = max(max(lo.x,lo.z),max(0.002,lo.y));
        var end: f32 = min(min(hi.x,hi.z),min(limit,hi.y));
        if (end>t) {
            var wear: f32 = smoothstep(0.15,0.79,stoneVariation(center));
            var local: vec3f = vec3f(eye.x-center.x,eye.y,eye.z-center.y);
            if (eye.y+ray.y*t>0.4 && eye.y+ray.y*end>0.4 && max(eye.y+ray.y*t,eye.y+ray.y*end)<4.23) {
                var u: f32 = dot(local.xz,ray.xz);
                var v: f32 = max(0.0000001,dot(ray.xz,ray.xz));
                var disc: f32 = u*u-v*(dot(local.xz,local.xz)-0.34*0.34);
                if (disc<0.0) { end = -1.0; }
                else { t = max(t,(-u-sqrt(disc))/v); }
            }
            for (var j: i32 = 0; j<192; j++) {
                if (t>end) { break; }
                var q: vec3f = local+ray*t;
                var d: f32 = column(q,wear);
                if (d<0.00065+0.000088*t) { return t; }
                t += max(d*0.63,0.00043);
            }
        }
        if (min(boundary.x,boundary.y)>=limit) { break; }
        if (boundary.x<boundary.y) {
            center.x += 4.0*delta.x;
            boundary.x += 4.0*abs(inv.x);
        } else {
            center.y += 4.0*delta.y;
            boundary.y += 4.0*abs(inv.z);
        }
    }
    return limit;
}

// Intersecting barrel vaults with a stepped brick band along each bay.
fn vault(p: vec3f) -> f32 {
    var uv: vec2f = abs(bay(p.xz));
    var h: f32 = max(0.0,p.y-SPRING);
    var cut: f32 = min(uv.x,uv.y);
    var radius: f32 = length(vec2f(cut,h));
    var arch: f32 = 2.0-radius;
    var run: f32 = 2.0-max(uv.x,uv.y);
    var fascia: f32 = max(1.798-radius,run-0.163);
    var trim: f32 = max(1.868-radius,run-0.207);
    var ridge: f32 = max(1.948-radius,abs(uv.x-uv.y)*0.7071-0.066);
    return max(min(min(arch,ridge),min(fascia,trim)),SPRING-p.y);
}

// Where a ray first stands in the open hall, between the two walls, over
// the water and under the vaults. A wall, vault or floor seen from behind
// is not drawn, nor the half columns of that wall, nor a column around the
// eye. -1 is never.
fn hallEntry(eye: vec3f, ray: vec3f) -> f32 {
    var side: f32 = 13.779;
    if (abs(eye.x)>side) { side = 13.44; }
    var inv: vec2f = (2.0*step(vec2f(0.0),ray.xy)-vec2f(1.0))/max(abs(ray.xy),vec2f(0.0000001));
    var a: vec2f = (vec2f(-side,0.006)-eye.xy)*inv;
    var b: vec2f = (vec2f(side,7.13)-eye.xy)*inv;
    var lo: vec2f = min(a,b);
    var hi: vec2f = max(a,b);
    var t: f32 = max(0.0,max(lo.x,lo.y));
    var end: f32 = min(hi.x,hi.y);
    // The first step tells whether the eye stands in a column. The column is asked
    // there and on the way out by one call.
    var within: bool = t==0.0;
    for (var i: i32 = 0; i<512; i++) {
        if (t>=end) { return -1.0; }
        var p: vec3f = eye+ray*t;
        var gap: f32 = vault(p);
        var open: bool = gap>0.0005;
        if (within && (open || i==0)) {
            var d: vec2f = localColumn(p.xz);
            var solid: f32 = column(vec3f(d.x,p.y,d.y),0.5);
            if (i==0) { within = solid<0.003; }
            if (open && within) { gap = solid; }
        }
        if (open && (!within || gap>0.003)) { return t; }
        t += max(0.006,0.9*abs(gap));
    }
    return -1.0;
}

// Within a bay each opening is the union of two perpendicular barrels.
// Project onto each bearing plane and discard the intervals inside the
// barrels. This also handles rays grazing several crowns in succession.
fn barrelIntervals(p: vec3f, ray: vec3f, r: f32) -> vec4f {
    var a: vec2f = ray.xz*ray.xz+vec2f(ray.y*ray.y);
    var b: vec2f = ray.xz*p.xz+vec2f(ray.y*p.y);
    var c: vec2f = p.xz*p.xz+vec2f(p.y*p.y-r*r);
    var det: vec2f = b*b-a*c;
    var mid: vec2f = -b/a;
    var w: vec2f = sqrt(max(det,vec2f(0.0)))/a;
    return vec4f(mid-w,mid+w);
}

fn outside(cut: vec4f, start: f32) -> f32 {
    var t: f32 = start;
    if (t>cut.x && t<cut.z) { t = cut.z; }
    if (t>cut.y && t<cut.w) { t = cut.w; }
    if (t>cut.x && t<cut.z) { t = cut.z; }
    return t;
}

fn transverse(cut: vec4f, origin: vec2f, rd: vec2f, width: f32, end: f32) -> f32 {
    var s: vec2f = step(vec2f(0.0),rd)*2.0-vec2f(1.0);
    var speed: vec2f = max(abs(rd),vec2f(0.0000001));
    var p: vec2f = s*origin;
    var a: vec2f = (vec2f(width)-p)/speed;
    var b: vec2f = (-vec2f(width)-p)/speed;
    var t: f32 = outside(cut,0.0);
    if (t<=max(b.x,b.y)) { return min(end,t); }
    return min(end,outside(cut,max(0.0,min(a.x,a.y))));
}

fn diagonalRib(cut: vec4f, p: f32, v: f32, end: f32) -> f32 {
    var inv: f32 = (2.0*step(0.0,v)-1.0)/max(0.0000001,abs(v));
    var center: f32 = -p*inv;
    var halfSpan: f32 = 0.09333899*abs(inv);
    var t: f32 = outside(cut,max(0.0,center-halfSpan));
    if (t<=center+halfSpan) { return min(t,end); }
    return end;
}

fn roofTrace(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var start: f32 = 0.0;
    var stop: f32 = limit;
    if (eye.y>SPRING) {
        // Between the capitals and the crown the vaults stand on every
        // side. A falling ray leaves them at the height of the spring.
        if (ray.y<0.0) { stop = min(limit,(SPRING-eye.y)/ray.y); }
    } else {
        if (ray.y<0.0001) { return limit; }
        start = (SPRING-eye.y)/ray.y;
    }
    if (start>=stop) { return limit; }
    var direction: vec2f = 2.0*step(vec2f(0.0),ray.xz)-vec2f(1.0);
    var inv: vec2f = direction/max(abs(ray.xz),vec2f(0.0000001));
    var center: vec2f = floor((eye.xz+ray.xz*start+vec2f(2.0,0.0))*0.25)*4.0+vec2f(0.0,2.0);
    var border: vec2f = (center+direction*2.0-eye.xz)*inv;
    for (var i: i32 = 0; i<25; i++) {
        var p: vec3f = eye+ray*start-vec3f(center.x,SPRING,center.y);
        var span: f32 = max(0.0,min(stop,min(border.x,border.y))-start);
        var t: f32 = outside(barrelIntervals(p,ray,2.0),0.0);
        var fascia: vec4f = barrelIntervals(p,ray,1.798);
        if (outside(fascia,0.0)<=span) {
            t = transverse(fascia,p.xz,ray.xz,1.837,t);
            t = transverse(barrelIntervals(p,ray,1.868),p.xz,ray.xz,1.793,t);
            var slab: vec4f = barrelIntervals(p,ray,1.948);
            t = diagonalRib(slab,p.x-p.z,ray.x-ray.z,t);
            t = diagonalRib(slab,p.x+p.z,ray.x+ray.z,t);
        }
        if (t<=span) { return min(start+t,limit); }
        start += span;
        if (start>=stop) { break; }
        if (border.x<border.y) {
            center.x += direction.x*4.0;
            border.x += abs(inv.x)*4.0;
        } else {
            center.y += direction.y*4.0;
            border.y += abs(inv.y)*4.0;
        }
    }
    return limit;
}

fn braceTrace(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (abs(ray.y)<0.0001) { return limit; }
    var mid: f32 = (4.992-eye.y)/ray.y;
    if (mid<0.0 || mid-0.019/abs(ray.y)>limit) { return limit; }
    var d: vec2f = localColumn(eye.xz+ray.xz*mid);
    var a: vec2f = ray.xz*ray.xz+vec2f(ray.y*ray.y);
    var b: vec2f = ray.xz*d;
    var det: vec2f = b*b-a*(d*d-vec2f(0.018*0.018));
    var t: f32 = limit;
    if (det.x>=0.0) { t = min(t,mid-(b.x+sqrt(det.x))/a.x); }
    if (det.y>=0.0) { t = min(t,mid-(b.y+sqrt(det.y))/a.y); }
    return t;
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    var hit: vec2f = vec2f(limit,0.0);
    var wall: f32 = (13.78-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(0.000001,abs(ray.x));
    if (wall<hit.x) { hit = vec2f(wall,3.0); }
    var roof: f32 = roofTrace(eye,ray,hit.x);
    if (roof<hit.x) { hit = vec2f(roof,2.0); }
    var iron: f32 = braceTrace(eye,ray,hit.x);
    if (iron<hit.x) { hit = vec2f(iron,4.0); }
    var stem: f32 = columnTrace(eye,ray,hit.x);
    if (stem<hit.x) { hit = vec2f(stem,1.0); }
    return hit;
}

fn vaultNormal(p: vec3f) -> vec3f {
    var e: vec3f = vec3f(0.002,0.0,0.0);
    var a: f32 = vault(p);
    return normalize(vec3f(vault(p+e.xyy),vault(p+e.yxy),vault(p+e.yyx))-vec3f(a-0.00000012));
}

// Proconnesian marble. Veins, losses on the arrises and granular inclusions
// share a world-stable chart across the torus and the fluted shaft.
fn marble(p: vec3f, ray: vec3f, distanceToEye: f32) -> vec3f {
    var d: vec2f = localColumn(p.xz);
    var q: vec3f = vec3f(d.x,p.y,d.y);
    var seed: f32 = stoneVariation(p.xz-d);
    var wear: f32 = smoothstep(0.15,0.79,seed);
    var size: f32 = min(0.010,0.0012+0.00023*distanceToEye);
    var carved: f32 = smoothstep(4.17,4.36,p.y)*(1.0-smoothstep(4.91,4.99,p.y));
    // The column is asked on both sides of each axis for its slope, then for the
    // contact of the light and once more under the carving, by one call. Direct3D
    // would write out a loop whose length it knows.
    var rise: vec3f = vec3f(0.0);
    var normal: vec3f = vec3f(0.0,1.0,0.0);
    var contact: f32 = 0.0;
    var overhang: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<8; i++) {
        if (i==7 && carved<=0.0) { break; }
        var at: vec3f = q;
        if (i==0) { at.x += size; }
        if (i==1) { at.x -= size; }
        if (i==2) { at.y += size; }
        if (i==3) { at.y -= size; }
        if (i==4) { at.z += size; }
        if (i==5) { at.z -= size; }
        if (i==6) { at = q+normal*0.068; }
        if (i==7) { at = q+vec3f(0.0,-0.086,0.0)+normal*0.051; }
        var gap: f32 = column(at,wear);
        if (i==0) { rise.x = gap; }
        if (i==1) { rise.x -= gap; }
        if (i==2) { rise.y = gap; }
        if (i==3) { rise.y -= gap; }
        if (i==4) { rise.z = gap; }
        if (i==5) {
            rise.z -= gap;
            normal = normalize(rise+vec3f(0.00000012));
        }
        if (i==6) { contact = sat(gap*16.0); }
        if (i==7) { overhang = sat(gap*19.5); }
    }
    var uv: vec2f = vec2f(q.x+0.57*q.z,q.y+0.69*q.z)+seed*vec2f(5.7,13.1);
    var v: f32 = fbm4(uv*vec2f(3.7,1.43));
    var grain: f32 = noise2(uv*38.0);
    var fine: f32 = noise2(uv*115.0);
    var stripe: f32 = abs(sin(7.4*uv.x+v*9.2+1.71*uv.y+grain*0.33));
    var stain: f32 = smoothstep(0.33,0.73,v+0.11*grain-0.08*fine);
    var stone: vec3f = mix(vec3f(0.43,0.39,0.34),vec3f(0.508,0.507,0.522),seed);
    stone *= 1.0-uniforms.patina*(0.48*stain+0.38*exp(-10.0*stripe));
    var erosion: f32 = smoothstep(0.28,0.72,grain*0.74+fine*0.26);
    var etch: f32 = smoothstep(0.03,0.41,v);
    var wet: f32 = 1.0-smoothstep(0.05,0.57,p.y);
    var crag: f32 = sat(0.27+0.66*seed+0.35*uniforms.patina);
    stone *= (0.96-0.67*wet)*(0.82+0.29*etch+crag*(0.53*(erosion-0.5)+0.56*(fine-0.5)));
    var chipped: vec3f = vec3f(grain-0.5,fine-0.5,erosion-0.5);
    var n: vec3f = normalize(normal+chipped*(0.27+0.391*crag)*(1.0-smoothstep(17.0,42.0,distanceToEye)));
    var up: f32 = 0.23+1.19*sat(uniforms.uplights);
    var fade: f32 = 1.0-0.81*smoothstep(2.5,13.5,abs(p.x));
    var lobe: f32 = 0.82+0.18*seed;
    var side: f32 = 1.0-2.0*step(0.0,p.x);
    var offset: vec3f = vec3f(side*0.291,0.171,-0.554)-q;
    var r2: f32 = dot(offset,offset);
    var light: vec3f = offset/max(0.002,sqrt(r2));
    var gate: f32 = smoothstep(-0.25,0.61,-light.y);
    var cosI: f32 = dot(n,light);
    var face: f32 = sat(0.22+0.78*dot(normal,normalize(vec3f(side*0.3,-0.04,-0.76))));
    var shadow: f32 = 0.21+0.79*contact;
    var a: f32 = bearing(q.xz);
    var trough: f32 = sat(0.5-0.5*cos(20.0*a));
    var recessed: f32 = smoothstep(0.1,0.96,trough)*smoothstep(0.39,0.47,p.y)*(1.0-smoothstep(4.16,4.26,p.y));
    shadow *= 1.0-0.59*recessed*(0.28+0.72*wear);
    var normalLight: f32 = 0.041+0.629*sat(cosI)+0.227*face;
    var radiant: f32 = up*lobe*gate*normalLight*fade/(0.40+0.897*r2);
    var lightCol: vec3f = vec3f(2.09,1.158,0.476)*radiant;
    var bounce: f32 = (0.49+0.51*sat(-n.y))*fade;
    var ambience: vec3f = vec3f(0.067,0.069,0.085)*(0.47+0.53*fade);
    ambience += vec3f(0.194,0.143,0.105)*up*bounce*sat(0.5-0.5*dot(ray,n));
    var glint: f32 = pow(sat(dot(n,normalize(light-ray+vec3f(0.000001)))),22.0);
    var neck: f32 = 1.0-0.39*exp(-sq((p.y-4.891)*12.4));
    var lamp: f32 = exp(-sq(length(q.xz-vec2f(side*0.25,-0.408))*17.0))*smoothstep(0.066,0.175,p.y)*(1.0-smoothstep(0.176,0.229,p.y));
    var col: vec3f = stone*(lightCol+ambience*(1.0+0.76*carved*(0.37+sat(-n.y))))*shadow*neck;
    var chisel: f32 = contact*(0.24+0.76*overhang);
    col += carved*stone*vec3f(0.537,0.354,0.217)*chisel*sat(-normal.y+0.17)*up*fade;
    col += vec3f(0.84,0.63,0.34)*radiant*glint*(0.23+wet);
    return col+vec3f(1.42,0.89,0.369)*lamp*up;
}

// The nearer barrel determines the tangent of the intrados. Bond lengths
// are commensurate with the bay so alternate courses meet at the crown.
fn brick(p: vec3f, dist: f32, wall: bool) -> vec3f {
    var cell: vec2f = bay(p.xz);
    var d: vec2f = abs(cell);
    var useX: f32 = step(d.x,d.y);
    var arc: f32 = mix(cell.y,cell.x,useX);
    var run: f32 = mix(p.x,p.z,useX);
    var h: f32 = max(0.0,p.y-SPRING);
    var angle: f32 = bearing(vec2f(arc,h));
    var row: f32 = angle*15.2788745;
    var along: f32 = run*3.5;
    var stitch: f32 = 2.0-max(d.x,d.y);
    var rib: f32 = 1.0-smoothstep(0.17,0.218,stitch);
    var ridge: f32 = 1.0-smoothstep(0.02,0.22,abs(d.x-d.y));
    var n: vec3f = vec3f(1.0-2.0*step(0.0,p.x),0.0,0.0);
    if (wall) {
        row = p.y*10.0;
        along = p.z*3.5;
        rib = 0.0;
        ridge = 0.0;
    } else {
        n = vaultNormal(p);
        if (rib>0.5) { row = angle*21.645072; along = run*2.0+0.5; }
    }
    var course: vec2f = vec2f(along+0.5*wrapMod(floor(row),2.0),row);
    var grout: vec2f = abs(fract(course)-vec2f(0.5));
    var coursePeriod: f32 = 84.0;
    if (rib>0.5) { coursePeriod = PERIOD_Z*2.0; }
    var code: vec2f = vec2f(wrapMod(floor(course.x),coursePeriod),floor(course.y));
    var hue: f32 = hash21(vec2i(code));
    var aa: f32 = clamp(dist*0.006,0.031,0.22);
    var channel: f32 = max(grout.x-0.462,grout.y-0.408);
    var mortar: f32 = smoothstep(-aa,aa,channel);
    var lip: f32 = exp(-sq((channel+0.072)*14.6));
    var damp: f32 = fbm3Z(vec2f((p.x+p.y)*1.45,p.z*0.75),18.0);
    var soot: f32 = noise2Z(vec2f(p.x*5.2+p.y*3.8,p.z*3.5),84.0);
    var pits: f32 = noise2Z(vec2f(p.x*47.0+p.y*50.0,p.z*43.5),1044.0);
    var base: vec3f = mix(vec3f(0.172,0.075,0.042),vec3f(0.376,0.219,0.145),hue);
    base *= 0.59+0.33*damp+0.29*soot;
    base = mix(base,vec3f(0.062,0.044,0.036),mortar*0.93);
    base += vec3f(0.086,0.048,0.023)*lip*step(0.5,fract(course.y));
    base = mix(base,vec3f(0.42,0.37,0.321),uniforms.patina*smoothstep(0.54,0.829,damp+0.15*soot)*0.77);
    base *= 0.76+0.46*pits;
    var fade: f32 = 1.0-0.73*smoothstep(3.5,13.8,abs(p.x));
    var shade: f32 = (0.39+0.61*sat(-n.y))*(1.0-0.34*ridge)*(0.78+0.22*rib);
    shade *= 1.0-0.64*exp(-sq((stitch-0.23)*18.6));
    if (wall) {
        var alcove: f32 = length(vec2f(cell.y,max(0.0,p.y-3.59)));
        shade *= 0.42+0.69*smoothstep(1.29,1.37,alcove);
        shade += 0.14*exp(-sq((alcove-1.42)*22.0));
    }
    if (wall) { shade *= 1.37*(0.67+1.33*smoothstep(0.15,2.44,p.y)); }
    return base*(vec3f(0.363,0.289,0.209)*shade*fade*(0.44+uniforms.uplights)+vec3f(0.021,0.019,0.021));
}

fn gallery(eye: vec3f, ray: vec3f, hit: vec2f) -> vec3f {
    var p: vec3f = eye+ray*hit.x;
    var color: vec3f = vec3f(0.009,0.006,0.005);
    if (hit.y==1.0) {
        color = marble(p,ray,hit.x*rigFov());
    } else if (hit.y>=2.0 && hit.y<3.5) {
        color = brick(p,hit.x*rigFov(),hit.y>2.5);
    } else if (hit.y>3.5) {
        var rim: f32 = smoothstep(0.0,0.016,abs(p.y-4.992));
        color = vec3f(0.011,0.006,0.004)+vec3f(0.043,0.021,0.009)*rim;
    }
    var haze: f32 = 1.0-exp(-max(0.0,hit.x-1.5)*(0.015+0.022*uniforms.mist));
    var air: vec3f = vec3f(0.054,0.039,0.033)*(0.34+0.66*uniforms.uplights);
    var endMist: f32 = smoothstep(41.0,61.0,hit.x);
    var breach: vec3f = vec3f(0.055,0.055,0.068)*exp(-0.046*dot(p.xy,p.xy));
    var farGate: f32 = length(vec2f(p.x,max(0.0,p.y-1.47)));
    var aperture: f32 = (1.0-smoothstep(0.41,0.62,farGate))*smoothstep(0.0,0.65,p.y);
    var recess: vec3f = vec3f(0.013,0.008,0.005)+breach+vec3f(0.064,0.091,0.123)*aperture;
    return mix(mix(color,air,haze*0.76),recess,endMist);
}

// Intersect the moving surface before launching the reflected ray. Circular
// wave trains die out before crossing into the next column's domain.
fn level(p: vec2f, t: f32) -> f32 {
    var c: vec2f = localColumn(p);
    var r: f32 = length(c);
    var wake: f32 = cos(r*21.0-2.0*t)*exp(-0.84*r)*(1.0-smoothstep(1.28,1.98,r));
    var a: f32 = sin(p.x*3.91+p.y*(TAU/3.0)+t+0.47*sin(4.0*p.x-2.0*t));
    var b: f32 = sin(-8.65*p.x+p.y*(TAU*23.0/24.0)-3.0*t+0.82*a);
    var h: f32 = noise2Z(vec2f(p.x*6.0+0.31*sin(t),p.y*7.25-0.32*cos(t)),174.0)-0.5;
    return (0.14+1.02*sat(uniforms.ripples))*(0.00065*a+0.00039*b+0.000715*h+0.00138*wake);
}

fn poolTrace(eye: vec3f, ray: vec3f, limit: f32, t: f32) -> f32 {
    if (ray.y>=-0.0001) { return limit; }
    var u: f32 = -eye.y/ray.y;
    if (u>limit+0.44) { return limit; }
    for (var i: i32 = 0; i<4; i++) {
        u = (level(eye.xz+ray.xz*u,t)-eye.y)/ray.y;
    }
    return min(limit,u);
}

// The normal of the moving surface, from the levels on both sides of each axis.
fn poolNormal(p: vec3f, t: f32) -> vec3f {
    var rise: vec2f = vec2f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        var e: vec2f = vec2f(0.011,0.0);
        if (i>1) { e = vec2f(0.0,0.011); }
        var side: f32 = 1.0;
        if (i==1 || i==3) { side = -1.0; }
        var h: f32 = side*level(p.xz-side*e,t);
        if (i<2) { rise.x += h; } else { rise.y += h; }
    }
    return normalize(vec3f(rise.x,0.022,rise.y));
}

// Integrate a low, broken veil of vapor along the visible ray.
fn airLight(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var sum: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<10; i++) {
        var a: f32 = 2.1*f32(i);
        var width: f32 = clamp(depth-a,0.0,2.1);
        if (width<=0.0) { break; }
        var p: vec3f = eye+ray*(a+width*0.5);
        if (p.y>2.37) { continue; }
        var haze: f32 = exp(-sq((p.y-0.59)*1.73));
        var vapor: f32 = noise2Z(vec2f(p.x*0.52+0.27*sin(t),p.z*0.375+0.16*cos(t)),9.0);
        var d: vec2f = localColumn(p.xz);
        var lamp: f32 = 0.095+0.83*exp(-1.44*dot(d,d));
        sum += vec3f(0.098,0.063,0.042)*haze*width*lamp*sq(vapor)*uniforms.mist*uniforms.uplights;
    }
    return sum;
}

fn draw(uv: vec2f) -> vec4f {
    var res: vec2f = max(uniforms.resolution,vec2f(1.0));
    var film: vec2f = (uv-vec2f(0.5))*res/min(res.y,res.x*1.24);
    var t: f32 = TAU*fract(uniforms.time);
    var sway: f32 = (sat(uniforms.drift)-0.5)*1.15+0.085*sin(t);
    var altY: f32 = 1.435+(sat(uniforms.altitude)-0.5)*0.85+0.024*cos(2.0*t);
    var eye: vec3f = vec3f(sway,altY,fract(uniforms.travel)*PERIOD_Z-1.31);
    var fwd: vec3f = normalize(vec3f(-sway*0.78,0.354-0.37*(uniforms.altitude-0.5),12.0));
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var ray: vec3f = normalize(fwd*0.659+right*film.x+up*(film.y+0.079));
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.0);
        ray = rigDirection(normalize(fwd*0.659+rigFov()*(right*film.x+up*(film.y+0.079))),right,up,fwd);
        eye.z = wrapMod(eye.z,PERIOD_Z);
        var entry: f32 = hallEntry(eye,ray);
        if (entry<0.0) { return vec4f(0.011,0.007,0.005,1.0); }
        eye += ray*entry;
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    var waterDepth: f32 = poolTrace(eye,ray,61.0,t);
    // First the view, then from the water what it mirrors. One call traces both, and
    // one shades what is seen last.
    var start: vec3f = eye;
    var way: vec3f = ray;
    var hit: vec2f = vec2f(0.0);
    var limit: f32 = waterDepth;
    var depth: f32 = 0.0;
    var fresnel: f32 = 0.0;
    var pool: bool = false;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1) {
            pool = hit.y==0.0 && waterDepth<61.0;
            if (!pool) { break; }
            var p: vec3f = eye+ray*waterDepth;
            var normal: vec3f = poolNormal(p,t);
            var bounce: vec3f = reflect(ray,normal);
            bounce.y = max(0.004,bounce.y);
            bounce = normalize(bounce);
            fresnel = 0.046+0.794*pow(1.0-sat(dot(normal,-ray)),4.14);
            start = p+bounce*0.001;
            way = bounce;
            limit = 61.0;
        }
        hit = trace(start,way,limit);
        if (i==0) { depth = hit.x; }
    }
    var color: vec3f = gallery(start,way,hit);
    if (pool) { color = mix(vec3f(0.0052,0.004,0.0032),color*vec3f(0.836,0.81,0.782),fresnel); }
    color += airLight(eye,ray,depth,t);
    return vec4f(max(color,vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
