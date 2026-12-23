// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rimTex: texture_2d<f32>;
@group(0) @binding(2) var cellTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 4; i++) {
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sunSlope() -> vec2f { return vec2f(0.419,0.604); }
fn airSun() -> vec3f { return normalize(vec3f(sunSlope().x,1.0,sunSlope().y)); }
fn underwaterSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75019); }
fn camera() -> vec3f {
    var t: f32 = tau();
    return vec3f((uniforms.drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(uniforms.altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
}

fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.257);
    if (moved) { p *= rigFov(); }
    var axis: vec3f = normalize(fwd*0.859+p.x*right+p.y*up);
    if (!moved) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
fn aperture(p: vec2f) -> f32 {
    var v: vec2f = (p-vec2f(0.391,3.271))*vec2f(0.893,0.899);
    var u: f32 = v.x/max(0.00001,abs(v.x)+abs(v.y));
    var j: f32 = 1024.0*(1.0+u);
    if (v.y<0.0) { j = 1024.0*(3.0-u); }
    var span: vec2f = textureLoad(rimTex,vec2i(i32(j)%4096,0),0).xy;
    return mix(span.x,span.y,fract(j))-length(v);
}
// Stereographic chart for the roof and the entire wraparound wall.
// Continue the chart below the waterline to eliminate a longitude seam.
fn shellCoord(p: vec3f) -> vec3f {
    return (p-vec3f(0.0,1.391,1.401))/vec3f(11.91,5.861,12.171);
}
fn chart(q: vec3f) -> vec2f {
    return vec2f(0.5)+q.xz*(0.337/max(0.101,length(q)+q.y));
}
fn chartPoint(uv: vec2f) -> vec3f {
    var s: vec2f = (uv-vec2f(0.5))/0.337;
    var r: f32 = dot(s,s);
    return vec3f(0.0,1.391,1.401)+vec3f(11.91,5.861,12.171)*vec3f(2.0*s.x,1.0-r,2.0*s.y)/(1.0+r);
}


fn cellZ(p: vec2f, offsetY: i32) -> f32 {
    var ij: vec2i = vec2i(floor(p))+vec2i(0,offsetY);
    var corners: vec4f = textureLoad(cellTex,ij,0);
    var f: vec2f = fract(p);
    return mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
}
fn shellZ(uv: vec2f) -> f32 {
    var p: vec2f = clamp(uv*768.0-vec2f(0.5),vec2f(0.0),vec2f(766.999));
    return cellZ(p,0);
}
fn vault(p: vec3f) -> f32 {
    var q: vec3f = shellCoord(p);
    var shell: f32 = 5.861*(1.0-length(vec3f(q.x,max(q.y,0.0),q.z)));
    // The rear wall recedes into a sheltered chamber behind the camera.
    shell += 1.021*smoothstep(6.431,8.019,-p.z);
    var trace: f32 = shell-shellZ(chart(q));
    if (p.y>3.611 && dot(p.xz,p.xz)<88.0) {
        var hole: f32 = aperture(p.xz);
        var chip: f32 = 0.143*(noise2(p.xz*2.71+vec2f(p.y*1.371))-0.5);
        hole += chip+0.142*(p.y-6.271);
        var edge: f32 = min(hole,p.y-3.67);
        trace = -smin(-trace,-edge,0.291);
    }
    return trace;
}

fn probeVault(eye: vec3f, ray: vec3f, first: f32, limit: f32) -> vec2f {
    var roof: f32 = (7.951-eye.y)/max(0.00001,ray.y);
    if (eye.y>=7.951) {
        roof = 0.0;
        if (ray.y<0.0) { roof = limit+1.0; }
    }
    var d: f32 = min(first,roof);
    var nearEdge: f32 = limit;
    var last: f32 = d;
    var o: vec3f = shellCoord(eye);
    var v: vec3f = ray/vec3f(11.91,5.861,12.171);
    var vv: f32 = dot(v,v);
    var mid: f32 = -dot(o,v)/vv;
    var closest: vec3f = o+mid*v;
    var span: f32 = sqrt(max(0.0,(0.449411-dot(closest,closest))/vv));
    var enter: f32 = mid-span;
    var leave: f32 = mid+span;
    for (var i: i32 = 0; i<405; i++) {
        // No relief can enter this inscribed ellipsoid.
        if (d>enter && d<leave) { d = leave; }
        var p: vec3f = eye+ray*d;
        if (d>=limit) { return vec2f(limit,nearEdge); }
        var gap: f32 = vault(p);
        if (gap<0.034 && nearEdge>=limit) { nearEdge = d; }
        if (gap<0.0013) {
            for (var k: i32 = 0; k<6; k++) {
                var at: f32 = 0.5*(last+d);
                if (vault(eye+at*ray)>0.0) { last = at; } else { d = at; }
            }
            return vec2f(d,nearEdge);
        }
        if (d>=roof) { return vec2f(limit,nearEdge); }
        last = d;
        var stepLen: f32 = max(0.0171,mix(0.201,0.691,smoothstep(0.791,2.471,gap))*gap);
        if (p.y>4.57 && gap<1.191) { stepLen = max(0.0031,mix(0.171,0.133,smoothstep(0.16,0.4,gap))*gap); }
        d = min(d+stepLen,roof);
    }
    // A grazing ray may run along a ledge before fully crossing it.
    // Only rays that cleared the roof above can expose open sky.
    return vec2f(min(limit,d),nearEdge);
}

// Probe the roof along each camera ray. Finer rays only retrace
// areas where the depth interval spans a silhouette or cavity.
// A moved lens can pass through the rock surrounding this shaft.
// Clip to the air side of the first crossing before tracing the pool.
fn entryDistance(eye: vec3f, ray: vec3f) -> f32 {
    if (!moved) { return 0.0; }
    if (eye.y<0.0) { return 36.0; }
    var gap: f32 = vault(eye);
    if (gap>=0.07) { return 0.0; }
    var hi: f32 = 0.0;
    for (var j: i32 = 0; j<48; j++) {
        var lo: f32 = hi;
        hi += max(0.02,0.6*(0.8-gap));
        if (hi>=36.0) { break; }
        gap = vault(eye+hi*ray);
        if (gap>=0.8) {
            for (var k: i32 = 0; k<5; k++) {
                var mid: f32 = 0.5*(lo+hi);
                if (vault(eye+mid*ray)>0.8) { hi = mid; }
                else { lo = mid; }
            }
            return hi+0.064;
        }
    }
    return 36.0;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var eye: vec3f = station();
    var ray: vec3f = sight(uv);
    var skipRock: f32 = entryDistance(eye,ray);
    if (skipRock>0.0) {
        eye += skipRock*ray;
        if (skipRock>=36.0 || eye.y<0.0) { return vec4f(0.004,0.021,0.024,0.0); }
    }
    var limit: f32 = min(36.0,(eye.y+0.026)/max(-ray.y,0.0001));
    var probe: vec2f = probeVault(eye,ray,0.0,limit);
    var d: f32 = probe.x;
    var z: f32 = d;
    if (d>=limit) { z = 36.0; }
    // A thin land bridge may pass between adjacent probe rays.
    // Encode the first close approach for the full-resolution march.
    if (probe.y<limit && z>probe.y+0.311) { z = -probe.y; }
    return vec4f(z,0.0,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
