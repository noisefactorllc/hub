// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    tide: f32,
    dusk: f32,
    lanterns: f32,
    mist: f32,
    ripple: f32,
    weathering: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rockTex: texture_2d<f32>;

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
fn hills(q: vec2f) -> f32 {
    var a: f32 = noise2(q);
    var v: vec2f = vec2f(q.x*1.623+q.y*1.217,q.x*1.217-q.y*1.623);
    var b: f32 = noise2(v+vec2f(7.1,11.9));
    var c: f32 = noise2(q*4.139+vec2f(3.81,2.93));
    var d: f32 = noise2(v*4.133+vec2f(17.73,3.71));
    return 0.521*a+0.271*b+0.139*c+0.069*d;
}

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

// The avenue is traced along its axis. A ray that looks back runs through
// the mirror image of the avenue, so heading is 1 ahead and -1 astern. All
// of this is neutral while the program view is at rest.
var<private> moved: bool = false;
var<private> heading: f32 = 1.0;
var<private> shift: f32 = 0.0;
var<private> already: f32 = 0.0;
var<private> trail: f32 = 0.0;
var<private> lift: f32 = 0.0;

fn channel() -> f32 { return 18.9*fract(uniforms.travel)+shift; }
fn waterline() -> f32 { return 0.129*uniforms.tide-0.071; }
fn eyePoint() -> vec3f {
    var t: f32 = season();
    return vec3f(0.51*(uniforms.drift-0.5)+0.097*sin(t),1.411+0.061*sin(t)+0.097*uniforms.tide,0.0);
}
fn primary(uv: vec2f) -> vec3f {
    var ar: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var portrait: f32 = 1.0-smoothstep(0.61,1.33,ar);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(min(uniforms.resolution.y,uniforms.resolution.x*1.032),uniforms.resolution.x*0.481);
    var yz: vec2f = turn(vec2f(film.y,0.947-0.129*portrait),-0.063-0.009*cos(season())-0.051*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),eyePoint().x*0.059);
    return vec3f(xz.x/xz.y,yz.x/xz.y,1.0);
}
// The axes of the original shot.
fn pose(v: vec3f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.61,1.33,uniforms.resolution.x/uniforms.resolution.y);
    var yz: vec2f = turn(v.yz,-0.063-0.009*cos(season())-0.051*portrait);
    var xz: vec2f = turn(vec2f(v.x,yz.y),eyePoint().x*0.059);
    return vec3f(xz.x,yz.x,xz.y);
}
// Axial steps stand for the distance in the original shot. Abeam a step is
// long. Count it by its length there. The air thins out from the height of
// the rail up to a higher eye.
fn paces(d: vec3f) -> f32 { return max(1.0,0.62*length(d)); }
fn aside(d: vec3f) -> f32 {
    if (!moved) { return d.x; }
    return d.x/paces(d);
}
fn gone(d: vec3f, z: f32) -> f32 {
    if (!moved) { return z; }
    var thin: f32 = exp(-lift/6.0);
    var air: f32 = z*thin;
    if (-d.y*z>0.001) {
        air = 6.0*(exp(-max(0.0,lift+d.y*z)/6.0)-thin)/(-d.y)+max(0.0,z+lift/d.y);
    }
    return already+air*paces(d);
}
fn handed(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn wrap(x: f32, y: f32) -> f32 { return x-y*floor(x/y); }
fn keyLight() -> vec3f { return normalize(vec3f(0.899,0.167+0.061*uniforms.dusk,0.137)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
}
// The length of the outward normal carries the surface id. All distances
// are measured along the axis of the channel, including reflected hits.
fn timber(hit: vec4f, q: vec3f, inv: vec3f, size: vec3f, low: f32, material: f32) -> vec4f {
    var middle: vec3f = -q*inv;
    var extent: vec3f = abs(inv)*size;
    var a: vec3f = middle-extent;
    var b: vec3f = middle+extent;
    var z: f32 = max(max(a.x,a.y),a.z);
    var endZ: f32 = min(min(b.x,b.y),b.z);
    if (z>=hit.w || z<=low || z>endZ) { return hit; }
    var n: vec3f = vec3f(0.0,0.0,-1.0);
    if (z==a.y) { n = vec3f(0.0,-handed(inv.y),0.0); }
    if (z==a.x) { n = vec3f(-handed(inv.x),0.0,0.0); }
    return vec4f(n*material,z);
}
fn post(hit: vec4f, q: vec3f, d: vec3f, section: vec2f, radii: vec2f, lean: f32, low: f32, material: f32) -> vec4f {
    var m: f32 = (radii.y-radii.x)/(section.y-section.x);
    var r: f32 = radii.x+(q.y-section.x)*m;
    var p: vec2f = vec2f(q.x-q.y*lean,q.z);
    var v: vec2f = vec2f(d.x-d.y*lean,1.0);
    var a: f32 = dot(v,v)-sq(m*d.y);
    var b: f32 = dot(v,p)-r*m*d.y;
    var c: f32 = dot(p,p)-r*r;
    var delta: f32 = b*b-a*c;
    if (delta<0.0) { return hit; }
    var z: f32 = (-b-sqrt(delta))/a;
    var y: f32 = q.y+d.y*z;
    if (z>low && z<hit.w && y>=section.x && y<=section.y) {
        var n: vec2f = p+v*z;
        return vec4f(material*normalize(vec3f(n.x,-m*(r+m*d.y*z)-lean*n.x,n.y)),z);
    }
    return hit;
}
// Clip against a gently curved beam. At each end the roof sweeps
// upward. The curved upper and lower faces share the same quadratic.
fn lintel(hit: vec4f, q: vec3f, d: vec3f, inv: vec3f, size: vec3f, bend: f32, low: f32, material: f32) -> vec4f {
    var mid: f32 = -q.x*inv.x;
    var width: f32 = size.x*abs(inv.x);
    var first: f32 = max(mid-width,-q.z-size.z);
    var stop: f32 = min(min(mid+width,-q.z+size.z),hit.w);
    if (stop<=max(first,low)) { return hit; }
    var entryX: f32 = q.x+d.x*first;
    var y: f32 = q.y+d.y*first-bend*entryX*entryX;
    if (first>low && abs(y)<=size.y) {
        var normal: vec3f = vec3f(0.0,0.0,-1.0);
        if (first==mid-width) { normal = vec3f(handed(entryX),0.0,0.0); }
        return vec4f(normal*material,first);
    }
    var a: f32 = bend*d.x*d.x;
    var b: f32 = 2.0*entryX*bend*d.x-d.y;
    var side: f32 = handed(y);
    var c: f32 = side*size.y-y;
    var disc: f32 = b*b-4.0*a*c;
    if (disc<0.0) { return hit; }
    var f: f32 = -0.5*(b+handed(b)*sqrt(disc));
    var u: f32 = c/(handed(f)*max(0.0000001,abs(f)));
    var v: f32 = f/max(0.0000001,a);
    if (u<0.0 || (v>0.0 && v<u)) { u = v; }
    var z: f32 = first+u;
    if (z<=max(first,low) || z>=stop) { return hit; }
    var normal: vec3f = normalize(vec3f(-2.0*bend*(q.x+d.x*z),1.0,0.0));
    return vec4f(material*side*normal,z);
}
fn portals(eye: vec3f, way: vec3f, near: f32, under: vec4f) -> vec4f {
    var d: vec3f = vec3f(way.xy,way.z*heading);
    var low: f32 = near;
    if (moved && d.y<0.0) { low = max(low,(6.0-eye.y)/d.y); }
    var inv: vec3f = inverseRay(d);
    var hit: vec4f = under;
    var first: f32 = heading*(9.411-channel());
    first += 9.45*ceil((low-first-0.371)/9.45);
    for (var i: i32 = 0; i<12; i++) {
        var site: f32 = first+9.45*f32(i);
        if (site-0.371>=hit.w) { break; }
        var q: vec3f = eye-vec3f(0.0,0.0,site);
        var center: vec2f = eye.xy+site*d.xy;
        var x: f32 = abs(center.x);
        if (x>3.773+0.371*abs(d.x)) {
            if (center.x*d.x<0.0) { continue; }
            break;
        }
        if (center.y>5.957+0.371*abs(d.y)) {
            if (d.y<0.0) { continue; }
            break;
        }
        // Abeam the ray crosses the timbers well before or after this plane.
        var slack: f32 = 0.0;
        if (moved) { slack = 0.371*abs(d.y); }
        var side: f32 = handed(center.x);
        if (abs(x-1.991)<0.441+0.371*abs(d.x)) {
            var root: vec3f = q-vec3f(2.087*side,0.0,0.0);
            hit = post(hit,root,d,vec2f(-0.351,5.187),vec2f(0.291,0.211),-0.033*side,low,1.0);
            if (center.y<1.421+slack) {
                hit = post(hit,root,d,vec2f(-0.35,1.017),vec2f(0.319,0.291),-0.033*side,low,3.0);
                hit = post(hit,root,d,vec2f(0.991,1.047),vec2f(0.297,0.291),-0.033*side,low,3.0);
            }
            if (center.y>4.421-slack) {
                hit = post(hit,root,d,vec2f(4.931,5.137),vec2f(0.289,0.309),-0.033*side,low,1.0);
            }
        }
        if (center.y>3.49-slack) {
            hit = timber(hit,q-vec3f(0.0,4.251,0.0),inv,vec3f(3.239,0.171,0.123),low,2.0);
            hit = timber(hit,q-vec3f(0.0,4.721,0.0),inv,vec3f(0.191,0.333,0.097),low,2.0);
            if (abs(x-1.947)<0.711) {
                var s: f32 = 1.947+0.291*handed(x-1.947);
                hit = timber(hit,q-vec3f(s*side,4.459,0.0),inv,vec3f(0.109,0.067,0.171),low,2.0);
            }
            hit = lintel(hit,q-vec3f(0.0,5.057,0.0),d,inv,vec3f(3.317,0.151,0.173),0.013,low,2.0);
            hit = lintel(hit,q-vec3f(0.0,5.289,0.0),d,inv,vec3f(3.419,0.097,0.211),0.014,low,2.0);
            hit = lintel(hit,q-vec3f(0.0,5.471,0.0),d,inv,vec3f(3.719,0.129,0.311),0.014,low,4.0);
        }
        if (hit.w<under.w) { break; }
    }
    return hit;
}
// Clip a ray against a course of dressed stone. The slope changes
// between courses to make the waisted shaft and flared hipped cap.
fn course(hit: vec4f, o: vec3f, d: vec3f, y: f32, h: f32, a: f32, b: f32, low: f32, material: f32) -> vec4f {
    var dy: f32 = handed(d.y)/max(abs(d.y),0.000001);
    var rise: f32 = y*dy-o.y*dy;
    var fall: f32 = rise+h*dy;
    var start: f32 = min(rise,fall);
    var stop: f32 = min(max(rise,fall),hit.w);
    if (stop<=max(low,start)) { return hit; }
    var m: f32 = (b-a)/h;
    var radius: f32 = a+m*(o.y-y);
    var normal: vec3f = vec3f(0.0,-handed(d.y),0.0);
    for (var i: i32 = 0; i<3; i++) {
        var axis: vec2f = vec2f(0.0,1.0);
        if (i==1) { axis = vec2f(0.8660254,0.5); }
        if (i==2) { axis = vec2f(-0.8660254,0.5); }
        var p: f32 = dot(axis,o.xz);
        var v: f32 = dot(axis,d.xz);
        for (var j: i32 = 0; j<2; j++) {
            var s: f32 = 2.0*f32(j)-1.0;
            var rate: f32 = s*v-m*d.y;
            var f: f32 = radius-s*p;
            var t: f32 = f*handed(rate)/max(0.000001,abs(rate));
            if (rate<0.0) {
                if (t>start) {
                    start = t;
                    normal = vec3f(s*axis.x,-m,s*axis.y);
                }
            } else { stop = min(stop,t); }
        }
    }
    if (start>low && start<stop) { return vec4f(normalize(normal)*material,start); }
    return hit;
}
// A bent eave rises on each hip of the lantern. Intersect the
// upturned wedges in a local frame along each corner of the roof.
fn eaves(under: vec4f, q: vec3f, d: vec3f, low: f32) -> vec4f {
    var hit: vec4f = under;
    for (var i: i32 = 0; i<6; i++) {
        var signum: f32 = 2.0*step(3.0,f32(i))-1.0;
        var u: vec2f = vec2f(1.0,0.0);
        if (i%3==1) { u = vec2f(0.5,0.8660254); }
        if (i%3==2) { u = vec2f(-0.5,0.8660254); }
        u *= signum;
        var v: vec2f = vec2f(-u.y,u.x);
        var f: f32 = dot(d.xz,u);
        var g: f32 = dot(d.xz,v);
        var x: f32 = dot(q.xz,u)-0.421;
        var y: f32 = q.y-1.901-0.431*x;
        var pos: vec3f = vec3f(x,y,dot(q.xz,v));
        var rate: vec3f = vec3f(f,d.y-0.431*f,g);
        var face: vec4f = timber(hit,pos,inverseRay(rate),vec3f(0.079,0.023,0.051),low,5.0);
        if (face.w<hit.w) {
            var normal: vec2f = u*(face.x-0.431*face.y)+v*(-5.0*handed(g)*step(0.1,abs(face.z)));
            hit = vec4f(5.0*normalize(vec3f(normal.x,face.y,normal.y)),face.w);
        }
    }
    return hit;
}
fn lantern(under: vec4f, origin: vec3f, ray: vec3f, inverseDir: vec3f, low: f32) -> vec4f {
    var q: vec3f = vec3f(origin.x,origin.y*0.939,origin.z);
    var d: vec3f = vec3f(ray.x,ray.y*0.939,ray.z);
    var inv: vec3f = vec3f(inverseDir.x,inverseDir.y/0.939,inverseDir.z);
    var y: f32 = q.y-q.z*d.y;
    var stretch: f32 = 0.517*abs(d.y);
    var hit: vec4f = under;
    if (y<0.719+stretch) {
        hit = timber(hit,q-vec3f(0.0,0.269,0.0),inv,vec3f(0.321,0.201,0.321),low,5.0);
        hit = course(hit,q,d,0.463,0.147,0.311,0.301,low,5.0);
        hit = course(hit,q,d,0.603,0.081,0.289,0.217,low,5.0);
    }
    if (y>0.619-stretch && y<1.473+stretch) {
        hit = course(hit,q,d,0.677,0.311,0.211,0.131,low,5.0);
        hit = course(hit,q,d,0.981,0.291,0.131,0.171,low,5.0);
        hit = course(hit,q,d,1.261,0.091,0.161,0.289,low,5.0);
        hit = course(hit,q,d,1.347,0.107,0.291,0.293,low,5.0);
    }
    if (y>1.409-stretch && y<1.839+stretch) {
        hit = timber(hit,q-vec3f(0.0,1.601,0.0),inv,vec3f(0.189,0.161,0.189),low,6.0);
    }
    if (y>1.69-stretch) {
        if (y<1.991+stretch && y>1.811-stretch) { hit = eaves(hit,q,d,low); }
        hit = course(hit,q,d,1.757,0.061,0.251,0.311,low,5.0);
        hit = course(hit,q,d,1.811,0.063,0.361,0.419,low,5.0);
        hit = course(hit,q,d,1.871,0.089,0.419,0.233,low,5.0);
        hit = course(hit,q,d,1.957,0.157,0.239,0.091,low,5.0);
        hit = course(hit,q,d,2.111,0.059,0.069,0.101,low,5.0);
        hit = course(hit,q,d,2.161,0.071,0.101,0.083,low,5.0);
        hit = course(hit,q,d,2.227,0.061,0.083,0.009,low,5.0);
    }
    if (hit.w<under.w) {
        hit = vec4f(length(hit.xyz)*normalize(hit.xyz*vec3f(1.0,0.939,1.0)),hit.w);
    }
    return hit;
}
fn lampRow(eye: vec3f, d: vec3f, low: f32, under: vec4f, s: f32, x: f32) -> vec4f {
    var v: f32 = max(0.000001,abs(d.x));
    var first: f32 = max(low,(x-0.551)/v);
    var stop: f32 = min(under.w,(x+0.551)/v);
    if (stop<=first) { return under; }
    var anchor: f32 = heading*(5.693-channel());
    var pitch: f32 = 2.3625;
    var site: f32 = anchor+pitch*ceil((first-0.551-anchor)/pitch);
    var inv: vec3f = inverseRay(d);
    for (var i: i32 = 0; i<42; i++) {
        var z: f32 = site+f32(i)*pitch;
        if (z>stop+0.551) { break; }
        var y: f32 = eye.y+d.y*z;
        if (y>2.501+0.551*abs(d.y)) {
            if (d.y<0.0) { continue; }
            break;
        }
        if (y<0.051-0.551*abs(d.y)) { continue; }
        var q: vec3f = eye-vec3f(4.191*s,0.0,z);
        var hit: vec4f = lantern(under,q,d,inv,low);
        if (hit.w<under.w) { return hit; }
    }
    return under;
}
fn avenue(eye: vec3f, way: vec3f, near: f32, under: vec4f) -> vec4f {
    var d: vec3f = vec3f(way.xy,way.z*heading);
    var low: f32 = near;
    if (moved && d.y<0.0) { low = max(low,(2.52-eye.y)/d.y); }
    var s: f32 = handed(d.x);
    var hit: vec4f = under;
    // An eye outside the avenue meets the near row first.
    for (var i: i32 = select(1,0,moved); i<2; i++) {
        var side: f32 = s;
        var x: f32 = 4.191-s*eye.x;
        if (i==0) {
            side = -s;
            x = -4.191-s*eye.x;
        }
        hit = lampRow(eye,d,low,hit,side,x);
    }
    return hit;
}
// A shelf of wind-sheared cloud with a lit underside, above the
// tree line on successively more distant promontories.
fn duskSky(d: vec3f) -> vec3f {
    var ray: vec3f = normalize(d);
    var x: f32 = ray.x;
    var y: f32 = max(0.0,ray.y);
    var east: f32 = smoothstep(-0.231,0.731,x);
    var rim: f32 = bell((y-0.093)*5.317)*east;
    var pale: vec3f = mix(vec3f(0.119,0.119,0.181),vec3f(0.29,0.217,0.231),east);
    var base: vec3f = mix(pale,vec3f(0.033,0.047,0.101),smoothstep(0.031,0.589,y));
    var sky: vec3f = base+vec3f(1.121,0.407,0.053)*rim*(0.49+uniforms.dusk);
    var driftUV: vec2f = vec2f(cos(season()),sin(season()));
    var coord: vec2f = ray.xz/(0.067+y)+0.133*driftUV;
    var cloud: f32 = hills(coord*vec2f(1.11,1.871));
    var curl: f32 = hills(coord*vec2f(2.31,4.79)+vec2f(0.47*cloud)-0.193*driftUV);
    var fine: f32 = noise2(coord*vec2f(11.391,31.713)+vec2f(3.191*curl));
    var v: f32 = 0.591*cloud+0.329*curl+0.08*fine;
    var amount: f32 = smoothstep(0.471,0.719,v)*smoothstep(0.031,0.171,y);
    sky *= 1.0-0.291*amount*(1.0-0.611*smoothstep(0.241,0.491,y));
    sky += vec3f(0.279,0.131,0.071)*bell((y-0.173)*5.771)*(0.29+east)*(0.29+cloud)*(1.0-0.57*amount);
    sky += vec3f(0.067,0.029,0.017)*bell((v-0.439)*17.1)*bell((y-0.17)*7.731)*(east+0.11);
    if (y>0.211) { return sky; }
    var angle: f32 = atan2(d.x,1.0);
    var aa: f32 = 1.0/uniforms.resolution.y;
    if (moved) {
        // Astern the same shores close the bay, mirrored at the beam.
        angle = atan2(d.x,abs(d.z));
        aa *= rigFov();
    }
    for (var i: i32 = 0; i<4; i++) {
        var k: f32 = f32(i);
        var az: f32 = angle+eyePoint().x*(0.00051+k*0.00197);
        var t: f32 = az*9.31+17.31*k;
        var vPeak: f32 = hills(vec2f(t,7.31+k));
        var headland: f32 = smoothstep(0.291+0.097*k,0.781,abs(az));
        var peak: f32 = max(0.001,0.021-0.011*k+0.069*(vPeak-0.391));
        peak += headland*(0.047+0.097*(vPeak-0.5)-0.011*k);
        peak += 0.014*(noise2(vec2f(t*4.49,2.11))-0.5);
        var leaf: f32 = 0.0;
        if (i==3) {
            peak = mix(-0.071,0.079,smoothstep(0.437,0.773,-az))+0.071*(vPeak-0.5);
            peak += 0.011*noise2(vec2f(71.1*az,1.7));
            var crown: f32 = 0.011*noise2(vec2f(169.0*az,93.0));
            peak += crown+0.007*noise2(vec2f(391.9*az,71.7));
            var slope: vec2f = vec2f(az*83.0,(y-0.01*az)*109.0);
            leaf = hills(slope+vec2f(0.61,0.77));
        }
        var tree: f32 = smoothstep(-aa,aa,peak-ray.y);
        var ridge: vec3f = mix(vec3f(0.133,0.103,0.159),vec3f(0.011,0.013,0.021),k*0.333);
        ridge += vec3f(0.137,0.077,0.041)*(east*(1.0-0.237*k));
        ridge *= 0.81+0.31*vPeak;
        ridge += vec3f(0.097,0.083,0.051)*leaf*leaf*leaf*headland;
        ridge += vec3f(0.171,0.093,0.063)*bell(y*43.1)*(0.27+east)*sat(1.0-0.219*k);
        sky = mix(sky,ridge,tree);
    }
    return sky;
}
fn saltyAir(color: vec3f, d: vec3f, z: f32) -> vec3f {
    var haze: f32 = 1.0-exp(-max(0.0,z-4.7)*(0.006+0.013*uniforms.mist));
    var air: vec3f = mix(vec3f(0.071,0.061,0.091),vec3f(0.279,0.179,0.147),sat(aside(d)+0.511));
    return mix(color,air,haze);
}
// Advected swell and short wind ripples. Each wave fits a whole
// number of cycles into the channel. Attenuate the short wavelengths
// first with distance and retain concentric waves around the piers.
fn waves(p: vec3f, away: f32) -> vec3f {
    var x: f32 = p.x;
    var z: f32 = p.z+channel();
    var t: f32 = season();
    var k: f32 = (6.28318530718/18.9)*z;
    var a: f32 = (0.0039+0.0091*uniforms.ripple)*(0.81+0.379*uniforms.tide);
    var swell: f32 = sin(2.371*x+6.0*k-t)+0.611*cos(-3.731*x+11.0*k+2.0*t);
    var wind: f32 = sin(x*5.19+23.0*k+swell-3.0*t)+0.531*sin(x*7.711-49.0*k+swell+t);
    var fade: f32 = 1.0/(1.0+0.0093*away*away);
    var shortWave: f32 = sin(x*17.131+117.0*k+2.11*wind-4.0*t)+0.791*sin(x*21.131-177.0*k+wind+5.0*t);
    var capillary: f32 = cos(31.71*x+293.0*k+1.91*shortWave-5.0*t);
    var slope: vec2f = vec2f(0.49*swell-0.419*wind,0.43*swell+0.729*wind);
    slope += vec2f(shortWave*0.49+0.411*capillary,0.79*shortWave+0.49*capillary)*fade;
    slope *= a/(1.0+0.0031*away*away);
    // Wind on the exposed water breaks the long reflections into fine scales.
    var gust: vec2f = vec2f(4.71*sin(k)+x*4.11,4.71*cos(k)+0.931*cos(t));
    var gusts: f32 = noise2(gust);
    var weave: f32 = noise2(gust*vec2f(2.71,4.71)+vec2f(wind,shortWave));
    var crest: f32 = sin(73.17*x+419.0*k+9.1*weave-7.0*t);
    slope += a*fade*vec2f(weave-0.5,crest+0.731*capillary)*(0.23+gusts);
    var fromPost: vec2f = vec2f(abs(p.x)-2.087,wrap(z-9.411+4.725,9.45)-4.725);
    var r: f32 = length(fromPost);
    if (r<1.931) {
        var ring: f32 = 0.061*cos(21.19*r-3.0*t+wind*0.17)+0.033*sin(43.73*r-5.0*t);
        var envelope: f32 = (1.0-smoothstep(0.291,1.931,r))*(0.43+uniforms.tide);
        slope -= fromPost*vec2f(handed(x),1.0)*(envelope*ring*fade/max(0.29,r));
    }
    return normalize(vec3f(slope.x,1.0,slope.y));
}
// Integrate the broad lobe of the lantern reflection separately
// from the sharp mirror. Vary its width with ripples and distance.
fn lanternGlint(p: vec3f, r: vec3f, away: f32) -> f32 {
    if (abs(p.x)<1.19 || abs(p.x)>3.09 || away>37.0) { return 0.0; }
    var x: f32 = 4.191*handed(p.x)-p.x;
    var y: f32 = 1.701-p.y;
    var base: f32 = heading*(5.693-channel()-p.z);
    var dz: f32 = abs(x)/max(0.001,abs(r.x));
    var site: f32 = base+2.3625*floor((dz-base+1.18125)/2.3625);
    var glow: f32 = 0.0;
    for (var i: i32 = 0; i<3; i++) {
        var gap: f32 = site+2.3625*(f32(i)-1.0);
        var f: f32 = 0.141+0.017*gap;
        if (gap>0.41) {
            var across: f32 = (x-gap*r.x)/f;
            var up: f32 = (y-gap*r.y)/(f+gap*(0.019+0.061*uniforms.ripple));
            glow += bell(across)*bell(up)/(1.0+gap*0.079);
        }
    }
    return glow*smoothstep(1.191,1.719,abs(p.x))*(1.0-smoothstep(2.77,3.09,abs(p.x)))*(1.0-smoothstep(27.0,37.0,away));
}
// Interlocking calcareous rings with recessed apertures around the
// tide line. Filter each scale against its projected pixel footprint.
fn oysters(st: vec2f, footprint: f32) -> vec3f {
    var uv: vec2f = st*vec2f(37.71,31.97);
    var center: vec2f = floor(uv);
    var dist: f32 = 3.0;
    var lit: f32 = 0.0;
    var value: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        var id: vec2f = center+vec2f(f32(i%3)-1.0,f32(i/3)-1.0);
        var a: f32 = hashCell(vec2i(id));
        var b: f32 = hashCell(vec2i(id+vec2f(37.0,9.0)));
        var delta: vec2f = uv-id-vec2f(0.159)-vec2f(a,b)*0.671;
        var r: f32 = length(delta)/(0.251+0.381*b);
        if (r<dist) {
            dist = r;
            value = a;
            lit = sat(0.417+dot(delta,vec2f(1.37,0.491)));
        }
    }
    var edge: f32 = 0.091+26.0*footprint;
    var shell: f32 = (1.0-smoothstep(0.911-edge,0.991+edge,dist))*smoothstep(0.21-edge,0.33+edge,dist);
    var rim: f32 = bell((dist-0.43)/(0.107+edge));
    var bone: vec3f = mix(vec3f(0.037,0.029,0.017),vec3f(0.171,0.179,0.163),value);
    var outCol: vec3f = vec3f(0.004,0.006,0.003)+bone*(shell*lit+0.291*rim);
    return mix(outCol,vec3f(0.031,0.039,0.033),smoothstep(0.009,0.039,footprint));
}
fn lacquer(p: vec3f, n: vec3f, d: vec3f, id: f32, joint: f32, axial: f32, f: f32, wind: f32) -> vec3f {
    var side: f32 = handed(p.x);
    var angle: f32 = atan2(abs(p.x)-2.087+0.033*p.y,-joint)+wind;
    var mark: f32 = wrap(floor((axial-9.411+4.725)/9.45),2.0);
    var uv: vec2f = vec2f(p.x,p.y+0.13*joint);
    if (id==1.0 || id==3.0) { uv = vec2f(p.y,angle*0.291); }
    if (id==1.0 || id==3.0) { uv.x += 1.37*side; }
    uv.y += 0.271*mark;
    var sag: f32 = hills(uv*vec2f(2.31,5.19));
    uv.y += 0.0091*sag;
    var grain: f32 = hills(uv*vec2f(1.91,21.39));
    var chip: f32 = hills(uv*vec2f(7.91,39.19));
    var fiber: f32 = noise2(uv*vec2f(7.31,117.0)+vec2f(1.39*grain));
    var visibility: f32 = 1.0-smoothstep(0.0071,0.031,f);
    var fissure: f32 = (1.0-smoothstep(0.033,0.167,abs(fract(37.19*uv.y+0.29*grain)-0.5)))*smoothstep(0.53,0.631,sag);
    var ring: f32 = min(abs(p.y-4.247),abs(p.y-5.11));
    var age: f32 = uniforms.weathering*(0.119+0.079*bell(ring*4.13)+0.091*bell((p.y-1.03)*2.0));
    var wear: f32 = smoothstep(0.821,0.929,chip+age+0.061*fiber);
    var wood: f32 = sat(0.091+0.37*sag+0.371*grain+0.24*visibility*(fiber-0.5));
    var c: vec3f = mix(vec3f(0.069,0.006,0.0029),vec3f(0.213,0.029,0.013),wood);
    c = mix(c,vec3f(0.077,0.043,0.027),wear);
    c *= 1.0-0.417*visibility*fissure;
    var sun: vec3f = keyLight();
    var key: f32 = sat(dot(n,sun));
    var contact: f32 = 1.0;
    if (id==1.0) {
        var split: f32 = fract(uv.y*9.19+0.093*sag+0.037*chip+0.019*fiber)-0.5;
        var dark: f32 = (1.0-smoothstep(0.003,0.021+f*7.71,abs(split)))*smoothstep(0.31,0.673,grain);
        var pale: f32 = bell((split-0.061)*39.1)*smoothstep(0.47,0.69,sag);
        c = mix(c,vec3f(0.131,0.113,0.091),visibility*pale*0.719);
        c *= 1.0-0.961*visibility*dark;
        contact = 0.541+0.459*smoothstep(0.0,0.239,ring);
        contact *= 0.711+0.289*smoothstep(1.031,1.991,p.y);
    }
    if (id>=2.5) { c = vec3f(0.013,0.013,0.017)*(0.37+grain); }
    if (id==3.0 && p.y<0.747) {
        var cover: f32 = 1.0-smoothstep(0.179,0.529,p.y-waterline()-0.917*(sag-0.481)+0.171*(fiber-0.5));
        var patchy: f32 = smoothstep(0.221,0.491,grain+0.53*(fiber-0.5));
        c = mix(c*0.491,oysters(uv,f),cover*patchy);
    }
    if (id==4.0) {
        var edge: f32 = abs(p.y-5.471-0.014*p.x*p.x);
        var weld: f32 = bell((fract(1.91*p.x+0.5)-0.5)*47.0);
        c += vec3f(0.063,0.061,0.059)*(0.19+grain)*bell((edge-0.113)*61.0);
        c *= 0.61+0.79*chip+0.461*visibility*weld;
    }
    var light: vec3f = vec3f(0.41,0.473,0.571)+vec3f(1.17,0.691,0.351)*key;
    var gloss: vec3f = vec3f(0.059,0.039,0.027)*pow(sat(dot(reflect(normalize(d),n),sun)),13.17);
    return (c*light+gloss)*contact*(0.311+0.689*smoothstep(-0.97,0.0,n.y));
}
fn granite(p: vec3f, n: vec3f, d: vec3f, z: f32, rockID: f32) -> vec3f {
    // Project in the dominant plane to retain the grain down the steep faces.
    // Centre the wrap on this rock so a seam cannot cross a face.
    var key: f32 = wrap(rockID-7.0,24.0);
    var site: f32 = 5.693+0.7875*key;
    var along: f32 = wrap(p.z+channel()-site+9.45,18.9)-9.45+0.917*rockID;
    var uv: vec2f = vec2f(p.x+0.37*p.y,along+0.37*p.y);
    if (abs(n.x)>max(abs(n.z),abs(n.y))) { uv.x = p.y+0.37*p.x; }
    if (abs(n.z)>max(abs(n.x),abs(n.y))) { uv.y = p.y+0.37*along; }
    uv *= vec2f(4.17,4.91);
    var clod: f32 = hills(uv);
    var flake: f32 = hills(uv*7.71+vec2f(clod));
    var pores: f32 = mix(noise2(uv*31.91),0.51,smoothstep(6.1,23.0,z));
    var soaked: f32 = 1.0-smoothstep(0.021,0.111,p.y-waterline()-0.091*flake);
    var normal: vec3f = normalize(n+vec3f(clod-0.5,pores-0.5,flake-0.5)*0.719);
    var sun: f32 = sat(dot(normal,keyLight()));
    var sky: f32 = sat(0.5+0.5*normal.y);
    var moss: f32 = smoothstep(0.591,0.719,clod+0.37*(flake-0.5)+0.131*normal.y-0.071*soaked);
    var color: vec3f = mix(vec3f(0.037,0.031,0.029),vec3f(0.027,0.031,0.013),moss);
    color *= (0.23+1.17*flake+0.711*(pores-0.5))*(0.129+0.517*sky+0.513*sun);
    var reflected: vec3f = reflect(normalize(d),normal);
    var glint: f32 = pow(sat(dot(keyLight(),reflected)),29.0);
    var damp: f32 = 1.0-0.83*moss;
    var sheen: f32 = bell((reflected.y-0.217)*6.391);
    color += damp*sheen*vec3f(0.043,0.037,0.031)*(0.49+0.81*flake)*(0.141+0.857*soaked);
    color += soaked*vec3f(0.259,0.19,0.147)*(glint+0.271*pow(sat(1.0+dot(n,normalize(d))),3.1));
    var lampZ: f32 = wrap(p.z+channel()-5.693+1.18125,2.3625)-1.18125;
    var pool: f32 = bell(1.51*(abs(p.x)-4.191))*bell(1.39*lampZ);
    color += vec3f(0.019,0.009,0.003)*sat(normal.y)*pool*uniforms.lanterns*(0.57+flake);
    return color*(0.57+0.43*smoothstep(0.0,0.17,p.y-waterline()));
}
fn archColor(p: vec3f, n: vec3f, id: f32, d: vec3f, z: f32) -> vec3f {
    var sun: vec3f = keyLight();
    var lit: f32 = sat(dot(n,sun));
    if (id>6.5) { return granite(p,n,d,gone(d,z),id); }
    var axial: f32 = p.z+channel();
    var end: f32 = wrap(axial-9.411+4.725,9.45)-4.725;
    var side: f32 = handed(p.x);
    var under: f32 = 1.0-smoothstep(0.139,0.317,p.y);
    var f: f32 = max(0.001,z/uniforms.resolution.y);
    if (moved) { f = max(0.001,rigFov()*(trail+z*paces(d))/uniforms.resolution.y); }
    var c: vec3f = vec3f(0.0);
    if (id<4.5) {
        // The wood grain meets itself at the back of the post.
        var a: f32 = atan2(abs(p.x)-2.087+0.033*p.y,-end);
        var back: f32 = 0.0;
        if (moved && (id==1.0 || id==3.0)) { back = smoothstep(2.86,3.1415927,abs(a)); }
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
            if (i==0 || back>0.0) {
                var seam: f32 = 0.0;
                if (i==1) { seam = -6.28318530718*handed(a); }
                var coat: vec3f = lacquer(p,n,d,id,end,axial,f,seam);
                if (i==1) { coat = mix(c,coat,0.5*back); }
                c = coat;
            }
        }
    } else {
        var localZ: f32 = wrap(axial-5.693+1.18125,2.3625)-1.18125;
        var q: vec3f = vec3f(p.x-4.191*side,p.y*0.939,localZ);
        var surface: vec2f = vec2f(q.x,q.z);
        if (abs(n.y)<0.731) { surface = vec2f(n.z*q.x-n.x*q.z,q.y); }
        surface += vec2f(3.19,1.71)*side;
        var fleck: f32 = hills(surface*19.71);
        var stain: f32 = hills(surface*3.71+vec2f(3.27*side));
        var pits: f32 = mix(noise2(surface*71.7),0.5,smoothstep(0.007,0.043,f));
        c = vec3f(0.057,0.049,0.041)*(0.487+0.611*fleck);
        c *= vec3f(0.711,0.779,0.881)+vec3f(1.391,0.931,0.679)*lit;
        c = mix(c,vec3f(0.019,0.023,0.011)*(0.61+lit),smoothstep(0.581,0.819,stain+0.511*(fleck-0.5)+0.127*sat(n.y)));
        var lip: f32 = min(abs(q.y-1.327),abs(q.y-0.671));
        var crease: f32 = (1.0-0.51*bell(lip*31.91))*(0.73+0.27*smoothstep(0.19,0.47,q.y));
        c *= (0.641+0.671*pits)*crease;
        c *= 0.361+0.639*smoothstep(-0.931,-0.091,n.y);
        c += vec3f(0.097,0.033,0.009)*(0.341+uniforms.lanterns)*bell((q.y-1.591)*4.19)*sat(n.y*handed(1.59-q.y));
        if (id==6.0) {
            var u: f32 = max(abs(n.z*q.x),abs(n.x*q.z));
            var v: f32 = abs(q.y-1.601);
            var edge: f32 = min(0.097-u,0.117-v);
            var bars: f32 = abs(u-0.039);
            var paper: f32 = smoothstep(-f,f,edge)*smoothstep(0.006-f,0.006+f,bars);
            var glow: f32 = bell(8.37*u)*bell(8.97*(q.y-1.579));
            var amber: vec3f = mix(vec3f(0.379,0.091,0.017),vec3f(1.391,0.541,0.171),glow)*(0.21+uniforms.lanterns);
            amber *= 0.931+0.151*fleck;
            c = mix(c*0.31,amber,paper);
        }
    }
    return c*(1.0-0.49*under);
}
fn shoal(eye: vec3f, d: vec3f, low: f32, under: vec4f, s: f32, inner: f32, outer: f32) -> vec4f {
    var dx: f32 = max(0.000001,abs(d.x));
    var first: f32 = max(low,inner/dx);
    var stop: f32 = min(under.w,outer/dx);
    if (stop<=first) { return under; }
    if (min(eye.y+d.y*first,eye.y+d.y*stop)>0.611) { return under; }
    var best: vec4f = under;
    var pitch: f32 = 0.7875;
    var anchor: f32 = heading*(5.693-channel());
    var base: i32 = i32(ceil((first-anchor-1.131)/pitch));
    var bank: i32 = 0;
    if (s>0.0) { bank = 3; }
    for (var j: i32 = 0; j<88; j++) {
        var row: i32 = base+j;
        var center: f32 = anchor+f32(row)*pitch;
        if (center-0.819>=min(stop,best.w)) { break; }
        var key: i32 = (i32(heading)*row+960)%24;
        for (var layer: i32 = 0; layer<3; layer++) {
            var b: vec4f = textureLoad(rockTex,vec2i(key,layer+bank),0);
            var root: vec3f = vec3f(b.x*s,-0.073,center+heading*b.y);
            var scale: vec3f = vec3f(b.z,b.z*b.w,b.z*0.939);
            var q: vec3f = (eye-root)/scale;
            var v: vec3f = d/scale;
            var t: f32 = -dot(q,v)/dot(v,v);
            var c: vec3f = q+v*t;
            var disc: f32 = 1.0-dot(c,c);
            if (disc<=0.0) { continue; }
            var reach: f32 = sqrt(disc/dot(v,v));
            var z: f32 = t-reach;
            if (z>=best.w) { continue; }
            // Intersect the ellipsoid with the bedding plane and its
            // fractures. Clip both ends, so the cracks open in reflection.
            var top: f32 = 0.51+0.371*fract(b.x*37.19);
            if (layer==0 && key%3==0) { top = 0.819; }
            var stopZ: f32 = min(best.w,t+reach);
            var n: vec3f = c-v*reach;
            var face: vec2f = vec2f(0.871,0.491);
            if (key%2==1) { face = vec2f(0.619,-0.781); }
            var shape: f32 = fract(b.x*11.31+b.y*13.91);
            for (var i: i32 = 0; i<5; i++) {
                var plane: vec3f = vec3f(0.73*(shape-0.5),1.0,heading*(b.z-0.511)*1.39);
                var h: f32 = top;
                if (i!=0) {
                    shape = fract(shape*3.71+0.117);
                    plane = vec3f(face.x,0.19+0.571*shape,heading*face.y);
                    h = 0.649+0.263*fract(b.z*97.1+shape);
                    if (layer==0 && key%3==0) { h += 0.163; }
                    face = vec2f(-face.y,face.x);
                }
                var slope: f32 = dot(plane,v);
                var cut: f32 = (h-dot(q,plane))*handed(slope)/max(0.000001,abs(slope));
                if (slope>=0.0) { stopZ = min(stopZ,cut); }
                if (slope<0.0 && cut>z) {
                    n = plane;
                    z = cut;
                }
            }
            if (z<stopZ && z>low) {
                var rockID: f32 = f32(7+key+24*layer);
                best = vec4f(rockID*normalize(n/scale),z);
            }
        }
    }
    return best;
}
fn stones(eye: vec3f, way: vec3f, near: f32, under: vec4f) -> vec4f {
    var d: vec3f = vec3f(way.xy,way.z*heading);
    var low: f32 = near;
    if (moved && d.y<0.0) { low = max(low,(0.63-eye.y)/d.y); }
    var s: f32 = handed(d.x);
    var hit: vec4f = under;
    if (moved) { hit = shoal(eye,d,low,hit,-s,-5.261-s*eye.x,-2.471-s*eye.x); }
    return shoal(eye,d,low,hit,s,2.471-s*eye.x,5.261-s*eye.x);
}
// Integrate a shallow layer of sea smoke between the rocks, including
// the warm light where a wisp crosses the lantern path.
fn steam(color: vec3f, origin: vec3f, d: vec3f, near: f32, stop: f32) -> vec3f {
    var low: f32 = near;
    var pace: f32 = 1.0;
    if (moved) {
        // A high eye looks for the smoke below the height of the rail.
        pace = paces(d);
        if (d.y<0.0) { low = max(low,lift/(-d.y)); }
    }
    var reach: f32 = min(stop,low+51.0/pace);
    var depth: f32 = reach-low;
    if (depth<0.01 || min(origin.y+d.y*low,origin.y+d.y*reach)>0.97) { return color; }
    var t: f32 = season();
    var vapor: f32 = 0.0;
    var warmth: f32 = 0.0;
    var interval: f32 = 0.2*depth*pace;
    for (var i: i32 = 0; i<5; i++) {
        var u: f32 = (f32(i)+0.61)*0.2;
        var z: f32 = low+depth*u*(2.0-u);
        var p: vec3f = origin+z*d;
        var a: f32 = (6.28318530718/18.9)*(p.z+channel());
        var curl: vec2f = vec2f(1.91*sin(a),2.171*cos(a));
        var q: vec2f = curl+vec2f(1.181*p.x+0.27*cos(t),3.79*p.y+0.173*sin(t));
        var n: f32 = noise2(q);
        var nearBank: f32 = bell((abs(p.x)-3.19)*1.17);
        var up: f32 = max(0.0,p.y-waterline());
        var mask: f32 = bell((up-0.171*n)*(4.69-1.39*nearBank));
        var detail: f32 = noise2(q*vec2f(4.79,2.191)+vec2f(0.73*n+0.371*sin(t)));
        var wisp: f32 = mask*smoothstep(0.379,0.819,0.69*n+0.31*detail);
        var v: f32 = 2.0*(1.0-u)*interval*wisp*(0.139+1.321*nearBank)*smoothstep(3.9,7.1,gone(d,z));
        vapor += v;
        warmth += v*nearBank;
    }
    var glow: vec3f = vec3f(0.431,0.319,0.319)+vec3f(0.161,0.071,0.019)*uniforms.lanterns*warmth/max(vapor,0.01);
    return mix(color,glow,1.0-exp(-0.191*uniforms.mist*vapor));
}
fn scene(eye: vec3f, d: vec3f, low: f32, top: f32, fog: f32, sky: bool) -> vec4f {
    var hit: vec4f = portals(eye,d,low,vec4f(0.0,0.0,0.0,top));
    hit = avenue(eye,d,low,hit);
    hit = stones(eye,d,low,hit);
    var seen: vec4f = vec4f(0.0,0.0,0.0,top);
    if (hit.w<top) {
        var id: f32 = floor(length(hit.xyz)+0.5);
        var n: vec3f = normalize(vec3f(hit.xy,heading*hit.z));
        var c: vec3f = archColor(eye+d*hit.w,n,id,d,hit.w);
        seen = vec4f(steam(saltyAir(c,d,gone(d,hit.w)),eye,d,fog,hit.w),hit.w);
    } else if (sky) {
        seen = vec4f(duskSky(d),top);
    }
    return seen;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = eyePoint();
    var d: vec3f = primary(uv);
    var low: f32 = 0.001;
    var far: f32 = 97.0;
    var veil: f32 = 0.0;
    if (rigChanged()) {
        moved = true;
        var railY: f32 = eye.y;
        var portrait: f32 = 1.0-smoothstep(0.61,1.33,uniforms.resolution.x/uniforms.resolution.y);
        var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(min(uniforms.resolution.y,uniforms.resolution.x*1.032),uniforms.resolution.x*0.481);
        var right: vec3f = pose(vec3f(1.0,0.0,0.0));
        var up: vec3f = vec3f(0.0,1.0,0.0);
        var ahead: vec3f = cross(right,up);
        eye = rigOrigin(eye,right,up,ahead,3.2);
        var ray: vec3f = rigDirection(normalize(pose(vec3f(film*rigFov(),0.947-0.129*portrait))),right,up,ahead);
        if (eye.y<waterline()+0.004) { return vec4f(0.011,0.012,0.017,1.0); }
        shift = eye.z;
        eye.z = 0.0;
        heading = handed(ray.z);
        d = vec3f(ray.xy/max(0.0001,abs(ray.z)),heading);
        low = 0.001/length(d);
        // From higher up the bay melts into its horizon instead of ending
        // at an edge.
        lift = max(0.0,eye.y-railY);
        far = 97.0/paces(d)+lift/max(0.02,-d.y);
        veil = smoothstep(0.0,3.0,lift);
    }
    var t: f32 = min(far,(eye.y-waterline())/max(0.0001,-d.y));
    var mistCol: vec3f = mix(vec3f(0.071,0.061,0.091),vec3f(0.279,0.179,0.147),sat(aside(d)+0.511));
    // The view and the three rays that the water mirrors meet the avenue by
    // the same call. Direct3D would write out a loop whose length it knows.
    var sea: bool = t<far;
    var p: vec3f = eye+d*t;
    var away: f32 = t;
    if (moved) { away = t*paces(d); }
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var r: vec3f = d;
    var width: f32 = 0.0;
    var left: f32 = 97.0;
    var plain: bool = false;
    var height: f32 = lift;
    var seen: vec4f = vec4f(0.0);
    var image: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        if (i==0 || !plain || i==2) {
            var root: vec3f = eye;
            var ray: vec3f = d;
            var start: f32 = low;
            var stop: f32 = t;
            var fog: f32 = low;
            if (sea) { fog = 0.0; }
            if (i>0) {
                ray = r+vec3f(0.523*width,1.31*width,0.0)*(f32(i)-2.0);
                ray.y = max(0.001,ray.y);
                root = p-t*ray;
                start = t+0.0001;
                stop = 97.0;
                if (moved) {
                    root = vec3f(p.xy,0.0);
                    start = 0.0001/length(ray);
                    stop = left/paces(ray);
                }
                fog = start;
            }
            var c: vec4f = scene(root,ray,start,stop,fog,i>0 || !sea);
            if (i>0) {
                var weight: f32 = 0.291;
                if (i==2) { weight = 0.418; }
                if (plain) { weight = 1.0; }
                image += weight*c.rgb;
            } else {
                seen = c;
                if (!sea || c.w<t) { break; }
                n = waves(p,away);
                var reflection: vec3f = reflect(d,n);
                var along: f32 = max(0.0001,heading*reflection.z);
                r = vec3f(reflection.x,max(0.001,reflection.y),heading*along)/along;
                // Integrate the reflected edge over a small anisotropic footprint.
                width = 0.0021+0.0047*uniforms.ripple+0.0037*smoothstep(3.0,15.0,away);
                if (moved) {
                    // Start the image at the water. The path to it still counts.
                    already = gone(d,t);
                    left = max(9.0,97.0-already);
                    trail = away;
                    shift += p.z;
                    width *= paces(r);
                }
                // From steeply above the image is faint. One ray will do.
                plain = moved && dot(normalize(d),n)<-0.54;
                lift = 0.0;
            }
        }
    }
    if (!sea) {
        if (veil>0.0 && d.y<0.0) { seen = mix(seen,vec4f(mistCol,0.0),veil*smoothstep(0.0,0.02,-d.y/length(d))*smoothstep(0.55,1.0,seen.a/far)); }
        return vec4f(seen.rgb,1.0);
    }
    if (seen.w<t) {
        var c: vec3f = seen.rgb;
        if (veil>0.0) { c = mix(c,mistCol,veil*smoothstep(0.55,1.0,seen.w/far)); }
        return vec4f(c,1.0);
    }
    if (moved) {
        already = 0.0;
        trail = 0.0;
        shift -= p.z;
        lift = height;
    }
    var fresnel: f32 = 0.131+0.861*pow(sat(1.0+dot(normalize(d),n)),3.719);
    var deep: vec3f = mix(vec3f(0.023,0.023,0.029),vec3f(0.039,0.037,0.033),sat(0.49+aside(d)));
    var rough: f32 = sat(23.7*abs(n.z)+19.1*abs(n.x));
    deep += vec3f(0.027,0.023,0.019)*rough;
    var water: vec3f = mix(deep,image,fresnel);
    var line: f32 = lanternGlint(p,r,away)*(0.57+0.63*rough)*uniforms.lanterns;
    water += vec3f(0.107,0.043,0.013)*line;
    var spec: f32 = pow(sat(dot(n,normalize(normalize(vec3f(0.39,0.167,1.0))-normalize(d)))),291.0);
    water += vec3f(0.131,0.073,0.031)*spec;
    water = steam(saltyAir(water,d,gone(d,t)),eye,d,0.0,t);
    if (veil>0.0) { water = mix(water,mistCol,veil*smoothstep(0.55,1.0,t/far)); }
    return vec4f(water,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
