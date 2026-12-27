// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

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

fn phaseAngle() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn polar(a: f32) -> f32 { return 2.0*step(0.0,a)-1.0; }

// The centre is specified as a half-integral column and an integer
// row. The nearest-site test and the ray walk use the same bisectors.
fn siteAt(p: vec2f) -> vec2f {
    var row: f32 = floor(p.y*1.15470054+0.5);
    var shift: f32 = fract(0.5*row);
    var site: vec2f = vec2f(floor(p.x-shift+0.5)+shift,row);
    var q: vec2f = p-vec2f(site.x,site.y*0.8660254);
    if (0.5*abs(q.x)+0.8660254*abs(q.y)>0.5) {
        site += vec2f(0.5*polar(q.x),polar(q.y));
    }
    return site;
}
fn centre(site: vec2f) -> vec2f { return vec2f(site.x,site.y*0.8660254); }
fn basalt(site: vec2f, surfaceZ: f32) -> vec4f {
    if (surfaceZ>=0.0 && site.x<=-3.0 && site.y<=0.0) { return vec4f(-97.0); }
    var key: vec2i = vec2i(floor(site)+vec2f(36.0,40.0));
    if (key.x<0 || key.x>=72 || key.y<0 || key.y>=80) { return vec4f(-97.0); }
    return textureLoad(poseTex,key,0);
}

fn hexagon(q: vec2f) -> f32 { return max(abs(q.x),0.5*abs(q.x)+0.8660254*abs(q.y)); }
fn planeNormal(i: i32) -> vec3f {
    if (i==0) { return vec3f(1.0,0.0,0.0); }
    if (i==1) { return vec3f(0.5,0.0,0.8660254); }
    return vec3f(-0.5,0.0,0.8660254);
}

// Crests progress toward the shore, with a steep front and long
// shoulder. Each crest arrives at the rock on the next impact phase.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(517.0,512.0))/16.0;
    var t: f32 = phaseAngle();
    var drift: vec2f = vec2f(cos(t),sin(t));
    var sway: f32 = 0.071*sin(0.763*p.x+1.39*p.y+3.0*t);
    var longWave: f32 = 0.133*cos(1.131*p.y-0.371*p.x+2.0*t);
    var f: f32 = fbm(p*vec2f(0.91,1.319)+0.771*drift);
    var front: f32 = p.y-11.971+0.217*p.x+0.187*sin(1.7*p.x)+0.691*(f-0.5);
    var a: f32 = 5.71*(fract(front/5.71+3.0*fract(uniforms.time)+0.637)-0.5);
    var high: f32 = 0.891*bell(p.y*0.117-1.291)*smoothstep(4.0,8.91,p.y);
    if (p.y<0.0) {
        // The lee of the headland shelters the inner cove.
        high = 0.711*bell(p.y*0.093+1.171)*smoothstep(3.91,9.17,-p.y);
    }
    var crest: f32 = bell(a*mix(2.19,1.11,smoothstep(-0.09,0.191,a)));
    var breaking: f32 = smoothstep(0.219,0.79,noise2(p*vec2f(0.471,0.337)+drift*0.711));
    var crestHeight: f32 = crest*(0.079+0.781*f+0.167*uniforms.wash+0.461*breaking)*high;
    var y: f32 = sway+longWave+crestHeight+0.311*(f-0.5)+0.103*uniforms.wash;
    var froth: f32 = 0.0;
    if ((p.x<5.19 && p.y<22.0) || (p.y<0.0 && p.x<23.7)) {
        var site: vec2f = siteAt(p);
        var nearest: f32 = 3.0;
        for (var i: i32 = 0; i<7; i++) {
            var other: vec2f = site;
            if (i<6) {
                var s: f32 = 2.0*step(3.0,f32(i))-1.0;
                other += planeNormal(i%3).xz*vec2f(1.0,1.15470054)*s;
                other.y = floor(other.y+0.5);
            }
            var b: vec4f = basalt(other,p.y);
            var d: f32 = hexagon(p-centre(other))-b.y;
            nearest = min(nearest,max(d,0.131-b.x));
        }
        var lather: f32 = sat(1.0-max(0.0,nearest));
        froth = lather*lather*(0.411+uniforms.wash*0.417);
        y += froth*(0.017+0.191*f);
    }
    y *= 1.0-smoothstep(24.0,31.9,p.y);
    var state: vec4f = vec4f(y,crest*high*(0.739+0.791*breaking),f,froth);
    if (p.x< -23.0 || p.x>27.71 || p.y< -24.0) {
        var rim: f32 = max(smoothstep(23.0,32.1,-p.x),smoothstep(27.71,31.51,p.x));
        rim = max(rim,smoothstep(24.0,31.9,-p.y));
        state = mix(state,vec4f(0.0,0.0,0.5,0.0),rim);
    }
    return state;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
