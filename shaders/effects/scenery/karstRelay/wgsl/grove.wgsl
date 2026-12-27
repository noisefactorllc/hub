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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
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
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    var yz: vec2f = turn(vec2f(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.057-0.121*(uniforms.approach-0.5)-0.071*tall);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn sun() -> vec3f { return normalize(vec3f(-0.311,0.049+0.043*uniforms.sunrise,1.0)); }
// The summits, cliff gardens and way stations share these coordinates.
fn summit(k: i32) -> vec4f {
    if (k==0) { return vec4f(-11.113,10.671,4.017,-1.937); }
    if (k==1) { return vec4f(-11.31,18.79,2.317,-12.791); }
    if (k==2) { return vec4f(-14.63,26.5,2.17,-13.7); }
    if (k==3) { return vec4f(-17.8,39.2,3.35,-16.2); }
    if (k==4) { return vec4f(12.731,17.2,2.57,-16.8); }
    if (k==5) { return vec4f(10.91,39.97,3.171,-7.291); }
    if (k==6) { return vec4f(9.8,43.2,2.55,-11.4); }
    if (k==7) { return vec4f(3.41,6.8,1.93,-22.9); }
    if (k==8) { return vec4f(-3.8,28.8,1.85,-18.2); }
    return vec4f(0.0,34.0,3.85,-13.631);
}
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
// Root each trunk in the sampled relief. The last stands are tucked
// into the foreground cliff along its exposed wall.
fn draw(pixel: vec2f) -> vec4f {
    var k: i32 = i32(pixel.x);
    var id: f32 = f32(k);
    var row: f32 = floor(pixel.y);
    var spire: vec4f = summit(k/18);
    var theta: f32 = 2.39996*id;
    var f: f32 = hashCell(vec2i(vec2f(id,17.0)));
    var r: f32 = 0.241+0.617*hashCell(vec2i(vec2f(id,97.0)));
    if (k>=162 && k<180) { r = 0.84+0.071*f; }
    var size: f32 = 0.671+1.911*f*f;
    var root: vec2f = spire.xy+spire.z*r*vec2f(sin(theta),cos(theta));
    var bed: vec4f = field(root);
    var height: f32 = bed.y-0.21;
    if (k>=180) {
        spire = summit(0);
        height = min(field(vec2f(spire.x,spire.y)).y-0.13,-1.531-0.79*f32(k-180));
        var z: f32 = spire.y+0.61*spire.z*sin(id*7.31);
        var lo: f32 = spire.x;
        height = min(height,field(vec2f(lo,z)).y-0.37);
        var hi: f32 = lo+spire.z+1.9;
        for (var i: i32 = 0; i<10; i++) {
            var x: f32 = 0.5*(lo+hi);
            if (rock(vec3f(x,height,z))<0.0) { lo = x; } else { hi = x; }
        }
        root = vec2f(lo-0.091,z);
        size = 1.417+0.931*f;
    }
    for (var i: i32 = 0; i<18; i++) {
        if (rock(vec3f(root.x,height,root.y))< -0.01) { break; }
        root = mix(root,spire.xy,0.13);
        if (k<180) { height = field(root).y-0.21; }
    }
    // Leave a clear view of the truss deck and eastern relay.
    if ((k>=162 && k<180) || (k>=90 && k<108)) {
        var a: f32 = 0.34906585*f32(k%18)+0.071;
        var heading: vec2f = vec2f(sin(a),cos(a));
        if (k>=162) {
            size = 1.271+1.597*f;
            height = -14.117-0.77*f;
        } else {
            size *= 0.97;
            height = -8.37-0.17*f;
        }
        var lo: f32 = 0.7;
        var hi: f32 = spire.z+1.41;
        for (var j: i32 = 0; j<10; j++) {
            var r0: f32 = 0.5*(lo+hi);
            var test: vec2f = spire.xy+heading*r0;
            if (rock(vec3f(test.x,height,test.y))<0.0) { lo = r0; } else { hi = r0; }
        }
        root = spire.xy+heading*lo;
    }
    var dz: f32 = 48.0*fract((root.y-camera().z+4.0)/48.0)-4.0+48.0*row;
    return vec4f(root.x,height,dz,size);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
