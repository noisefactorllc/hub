// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0/rigFov(),1.0/rigFov(),-1.0);
}

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.16*(uniforms.travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(uniforms.altitude-0.5)+0.038*sin(3.0*t),0.681*(uniforms.approach-0.5)-0.521);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.2);
}

// Grow flowering spurs on a braided woody vine. Resolve every joint before projecting.
fn trunk(stem: f32, v: f32) -> vec3f {
    var phase: f32 = 16.7*v+2.0944*stem;
    var w: f32 = 0.072+0.041*sin(6.41*v);
    return vec3f(0.798+1.998*smoothstep(0.151,0.975,v)+w*cos(phase)+0.231*sin(v*4.183)+0.09*sin(v*12.1),
                -0.06+v*3.29,1.76+0.356*v+w*sin(phase)+0.11*sin(v*7.6));
}
fn shoot(k: f32, v: f32, t: f32) -> vec3f {
    if (k < 3.0) { return trunk(k,v); }
    var a: f32 = (k-3.0)*0.162;
    if (k == 11.0) { a = 0.019; }
    var stem: f32 = floor(fract(k/3.0+0.019)*3.0);
    var p: vec3f = trunk(stem,0.173+0.693*a);
    var q: vec3f = p;
    if (k == 3.0) { q = vec3f(0.669,0.747,3.983); }
    if (k == 4.0) { q = vec3f(2.131,1.811,1.59); }
    if (k == 5.0) { q = vec3f(1.551,1.676,2.803); }
    if (k == 6.0) { q = vec3f(2.519,2.413,2.071); }
    if (k == 7.0) { q = vec3f(1.819,2.247,2.642); }
    if (k == 8.0) { q = vec3f(1.421,3.144,2.111); }
    if (k == 9.0) { p = vec3f(-0.931,0.691,3.02); q = vec3f(-0.876,1.277,3.04); }
    if (k == 10.0) { p = vec3f(-1.569,1.71,5.81); q = vec3f(-1.184,2.767,5.217); }
    if (k == 11.0) { q = vec3f(1.271,1.014,2.961); }
    var bow: vec3f = vec3f(0.127*cos(13.0*v+k),0.159+0.147*sin(9.0*v+3.0*k),0.159*sin(5.76*v+0.81*k));
    var gust: f32 = uniforms.wind*(0.021*sin(t*3.0+11.0*v+k)+0.043*sin(2.0*t+5.0*k));
    return mix(p,q,v)+4.0*v*(1.0-v)*bow+vec3f(v*gust,0.31*v*gust,0.63*v*gust);
}
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var i: f32 = floor(pixel.y);
    var k: f32 = floor(i/16.0);
    var v: f32 = fract(i/16.0);
    var r: f32 = 0.081-0.047*v+0.009*sin(12.0*v+k*7.2);
    var id: f32 = 0.0;
    var start: vec3f = vec3f(0.0);
    var tip: vec3f = vec3f(0.0);
    if (i < 192.0) {
        if (k > 2.5) { r = 0.009+0.019*(1.0-v); }
        start = shoot(k,v,t);
        tip = shoot(k,v+0.0625,t);
    } else {
        var index: f32 = k-12.0;
        var branch: f32 = 3.0+floor(index/9.0);
        var h: f32 = (fract(index/9.0+0.0001)*9.0+0.861)/9.0;
        var origin: vec3f = shoot(branch,h,t);
        var a: f32 = hashCell(vec2i(vec2f(i,19.0)));
        var b: f32 = hashCell(vec2i(vec2f(i,81.0)));
        var theta: f32 = v*38.48+1.89*index;
        var lengthBud: f32 = (0.079+0.163*b)*(0.81+0.24*sin(3.24*index));
        var gust: f32 = 0.18*uniforms.wind*cos(3.0*t+1.21*k+v*5.67);
        var dir: vec3f = normalize(vec3f(cos(theta+gust),1.079*a-0.437+0.41*sin(32.511*a+1.311*k),sin(theta+gust)));
        if (branch == 9.0) { lengthBud *= 1.081; }
        if (branch == 11.0) { lengthBud *= 0.823; }
        if (branch == 10.0) { lengthBud *= 0.649; }
        var p: vec3f = origin+dir*lengthBud;
        start = origin;
        tip = p;
        r = 0.061+0.047*a;
        id = 1.0;
        if (a > 0.369) { id = 2.0; r *= 0.697; }
        if (branch == 9.0) {
            r *= 1.14;
            if (h < 0.571) { id = 1.0; r *= 1.264; }
            if (id > 1.5) { id = 3.0; }
        }
    }
    if (pixel.x < 1.0) { return vec4f(start,r); }
    if (pixel.x < 2.0) { return vec4f(tip,id); }
    var eye: vec3f = camera();
    var a: vec3f = start-eye;
    var b: vec3f = rigFrame(tip-eye);
    a = rigFrame(a);
    var farDepth: f32 = max(a.z,b.z)+r*1.71;
    if (farDepth<=0.0) { return vec4f(99.0,99.0,-99.0,-99.0); }
    var minDepth: f32 = min(a.z,b.z)-r*1.71;
    if (minDepth<0.0001) {
        var guard: vec2f = vec2f(r*1.71*max(1.0,1.0/rigFov()));
        var lo: vec2f = min(a.xy,b.xy)-guard;
        var hi: vec2f = max(a.xy,b.xy)+guard;
        return vec4f(min(lo/farDepth,lo*1e6),max(hi/farDepth,hi*1e6));
    }
    var u: vec2f = a.xy/a.z;
    var w: vec2f = b.xy/b.z;
    var pad: vec2f = (vec2f(1.0)+max(abs(u),abs(w)))*(r*1.41*max(1.0,1.0/rigFov())/minDepth);
    return vec4f(min(u,w)-pad,max(u,w)+pad);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
