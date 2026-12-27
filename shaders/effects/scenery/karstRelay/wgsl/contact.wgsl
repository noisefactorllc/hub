// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sag: f32,
    sunrise: f32,
    overgrowth: f32,
    haze: f32,
    enamel: f32,
    swing: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var karstTex: texture_2d<f32>;
@group(0) @binding(2) var sideTex: texture_2d<f32>;
@group(0) @binding(3) var capTex: texture_2d<f32>;
@group(0) @binding(4) var peakTex: texture_2d<f32>;
@group(0) @binding(5) var portalTex: texture_2d<f32>;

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
fn wrap(v: f32, per: f32) -> f32 { return per*fract(v/per+0.5)-0.5*per; }
fn bell(v: f32) -> f32 { return exp(-v*v); }
fn taper(y: f32) -> f32 { return 0.0171*(y+13.0); }
fn bedJoint(layer: f32) -> f32 {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
fn bedding(p: vec3f) -> f32 { return 0.431*p.y+0.079*p.x; }
fn cycle() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn lineHeight(z: f32) -> f32 {
    var x: f32 = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*uniforms.sag);
}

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

fn shotEye() -> vec3f {
    var z: f32 = 48.0*fract(uniforms.travel);
    var t: f32 = cycle();
    return vec3f(-2.137+0.111*sin(3.0*t)+0.191*(uniforms.approach-0.5),lineHeight(z)-3.041+(uniforms.altitude-0.5)*1.1,z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var place: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    place.z = 48.0*fract(place.z/48.0);
    return place;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = cycle();
    var tall: f32 = 1.0-smoothstep(0.69,1.59,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.157*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    var yz: vec2f = turn(vec2f(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.057-0.121*(uniforms.approach-0.5)-0.071*tall);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn sun() -> vec3f { return normalize(vec3f(-0.311,0.049+0.043*uniforms.sunrise,1.0)); }
fn field(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x*10.66666667+511.5,0.0,1022.99),p.y*10.66666667-0.5);
    var f: vec2f = fract(q);
    var k: i32 = i32(q.x);
    var m: i32 = i32(floor(q.y)) & 511;
    var n: i32 = (m+1) & 511;
    var a: vec4f = mix(textureLoad(karstTex,vec2i(k,m),0),textureLoad(karstTex,vec2i(k+1,m),0),f.x);
    var b: vec4f = mix(textureLoad(karstTex,vec2i(k,n),0),textureLoad(karstTex,vec2i(k+1,n),0),f.x);
    return mix(a,b,f.y);
}
fn rock(p: vec3f) -> f32 {
    var h: vec2f = field(p.xz).xy;
    return max(h.x+taper(p.y)+bedJoint(bedding(p)),p.y-h.y);
}
// A ray crosses a bilinear patch as a quadratic. Keep the entering
// root even when a ray starts in the opposite half of a saddle.
fn entering(a: f32, b: f32, c: f32) -> f32 {
    var det: f32 = b*b-4.0*a*c;
    if (det<0.0) { return 131.0; }
    var s: f32 = sqrt(det);
    if (b<0.0) { return 2.0*c/max(0.000000001,s-b); }
    if (a< -0.000000001) { return (-b-s)/(2.0*a); }
    return 131.0;
}
fn trace(eye: vec3f, ray: vec3f) -> f32 {
    var d: f32 = 0.19;
    // A camera outside the rock volume can see into it. Advance to the
    // entering plane before testing cells, including on near-parallel rays.
    if (eye.y>10.0) {
        if (ray.y>=0.0) { return 117.0; }
        d = max(d,(10.0-eye.y)/ray.y+0.00002);
    } else if (eye.y< -41.0) {
        if (ray.y<=0.0) { return 117.0; }
        d = max(d,(-41.0-eye.y)/ray.y+0.00002);
    }
    if (abs(eye.x)>47.91) {
        var inward: f32 = -sign(eye.x)*ray.x;
        if (inward<=0.0) { return 117.0; }
        d = max(d,(abs(eye.x)-47.91)/inward+0.00002);
    }
    // Match the portal's axis and sign. Steep and out-of-bin rays
    // enter the same field directly without a coarse distance hint.
    var across: bool = abs(viewMatrix[0].z)>abs(viewMatrix[2].z);
    var heading: f32 = viewMatrix[2].z;
    var bundle: vec3f = ray;
    if (across) {
        bundle = ray.zyx;
        heading = -viewMatrix[0].z;
    }
    if (heading<0.0) { bundle.z = -bundle.z; }
    if (bundle.z>0.01) {
        var bin: vec2f = (bundle.xy/bundle.z+vec2f(1.75,1.25))*64.0;
        if (min(bin.x,bin.y)>=0.0 && bin.x<224.0 && bin.y<160.0) {
            d = max(d,textureLoad(portalTex,vec2i(bin),0).x/bundle.z);
        }
    }
    var edges: vec2f = step(vec2f(0.0),ray.xz);
    var v: vec2f = ray.xz*10.66666667;
    var inv: vec2f = vec2f(1.0)/max(vec2f(0.0000001),abs(v));
    var grade: vec2f = vec2f(0.0171,1.0);
    var polarity: vec2f = vec2f(1.0,-1.0);
    var rate: f32 = bedding(ray);
    var rateInv: f32 = 1.0/max(0.0000001,abs(rate));
    // Clip empty volumes against conservative bounds at two resolutions.
    for (var k: i32 = 0; k<1408; k++) {
        var p: vec3f = eye+d*ray;
        if (d>=88.0 || p.y< -41.0 || p.y>10.0 || abs(p.x)>47.91) { break; }
        var uv: vec2f = p.xz*10.66666667-vec2f(0.5);
        var lower: vec2f = mix(ceil(uv)-vec2f(1.0),floor(uv),edges);
        var cell: vec2i = vec2i(lower);
        cell.x += 512;
        cell.y = cell.y & 511;
        var offsets: vec2f = vec2f(taper(p.y),p.y);
        var next: vec2f = abs((floor(lower/32.0)+edges)*32.0-uv)*inv;
        var span: f32 = min(next.x,next.y);
        var low: vec2f = offsets+grade*(span*min(ray.y,0.0));
        var peak: vec2f = textureLoad(peakTex,cell/32,0).xy;
        if (low.x>peak.x || low.y>peak.y) {
            d += span+0.000011;
            continue;
        }
        next = abs((floor(lower*0.125)+edges)*8.0-uv)*inv;
        span = min(next.x,next.y);
        low = offsets+grade*(span*min(ray.y,0.0));
        peak = textureLoad(capTex,cell/8,0).xy;
        if (low.x>peak.x || low.y>peak.y) {
            d += span+0.000011;
            continue;
        }
        var uv0: vec2f = (eye.xz-(lower+vec2f(0.5))*0.09375+d*ray.xz)*10.66666667;
        next = abs(edges-uv0)*inv;
        span = min(next.x,next.y);
        // Split at the lip and the apex of each inclined bedding joint.
        // Both rock constraints remain quadratic within a segment.
        var layer: f32 = bedding(p);
        var start: f32 = bedJoint(layer);
        var f: f32 = fract(layer*(2.0*step(0.0,rate)-1.0));
        var kink: f32 = 0.5-0.107/0.671;
        var limit: f32 = 1.0+kink;
        if (f<kink) { limit = kink; }
        else if (f<0.5) { limit = 0.5; }
        else if (f<1.0-kink) { limit = 1.0-kink; }
        span = min(span,(limit-f)*rateInv);
        var slope: f32 = (bedJoint(layer+rate*span)-start)/max(0.0000001,span);
        offsets.x += start;
        var row: vec4f = textureLoad(sideTex,cell,0);
        var head: vec4f = textureLoad(sideTex,vec2i(cell.x,(cell.y+1) & 511),0);
        var dx: vec2f = row.zw-row.xy;
        var dz: vec2f = head.xy-row.xy;
        var twist: vec2f = head.zw-head.xy-dx;
        var a: vec2f = polarity*twist*(v.x*v.y);
        var b: vec2f = grade*ray.y+polarity*(dx*v.x+dz*v.y+twist*(uv0.x*v.y+uv0.y*v.x));
        b.x += slope;
        var c: vec2f = offsets+polarity*(row.xy+dx*uv0.x+dz*uv0.y+twist*(uv0.x*uv0.y));
        if (max(c.x,c.y)<=0.0) { return d; }
        var t: f32 = entering(a.x,b.x,c.x);
        var u: f32 = entering(a.y,b.y,c.y);
        var hit: f32 = 131.0;
        if (t>=0.0 && t<=span && (a.y*t+b.y)*t+c.y<=0.0) { hit = t; }
        if (u>=0.0 && u<=span && (a.x*u+b.x)*u+c.x<=0.0) { hit = min(hit,u); }
        if (hit<88.0 && hit<=span) { return d+hit; }
        d += span+0.000011;
    }
    return 117.0;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var d: f32 = trace(eye,ray);
    if (d>=88.0) { return vec4f(0.0,1.0,0.0,117.0); }
    var p: vec3f = eye+d*ray;
    var h: vec3f = vec3f(0.023+0.0013*d,0.0,0.0);
    var a: vec3f = vec3f(rock(p+h),rock(p+h.yxy),rock(p+h.yyx));
    var b: vec3f = vec3f(rock(p-h),rock(p-h.yxy),rock(p-h.yyx));
    return vec4f(normalize(a-b+vec3f(0.000001)),d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
