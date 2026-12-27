// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn tau() -> f32 { return fract(uniforms.time)*6.28318530718; }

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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


fn cayShape(i: i32) -> vec4f {
    if (i==0) { return vec4f(-25.0,39.0,9.0,30.0); }
    if (i==1) { return vec4f(-36.0,-8.0,6.7,15.9); }
    if (i==2) { return vec4f(-12.0,-41.0,6.8,23.1); }
    if (i==3) { return vec4f(25.0,-34.0,5.4,12.3); }
    return vec4f(44.0,4.0,7.7,20.3);
}

fn cayAngle(i: i32) -> f32 {
    if (i==0) { return 0.20; }
    if (i==1) { return -0.38; }
    if (i==2) { return 1.39; }
    if (i==3) { return -0.72; }
    return 0.27;
}

fn sailClear(eye: vec3f) -> vec3f {
    var floorY: f32 = eye.y;
    for (var i: i32 = 0; i<5; i++) {
        var cay: vec4f = cayShape(i);
        var rel: vec2f = eye.xz-cay.xy;
        var a: f32 = cayAngle(i);
        var local: vec2f = rel*cos(a)+vec2f(rel.y,-rel.x)*sin(a);
        var pad: vec2f = max(abs(local)-vec2f(5.17),vec2f(0.0));
        var r: f32 = length(pad/cay.zw);
        var crown: f32 = 1.0-smoothstep(0.97,1.69,r);
        floorY = max(floorY,10.53*crown);
    }
    var reach: f32 = length(eye.xz-vec2f(-9.40,15.71));
    var overhang: f32 = 1.0-smoothstep(4.41,9.37,reach);
    floorY = max(floorY,11.21*overhang);
    return vec3f(eye.x,floorY,eye.z);
}

fn shotEye() -> vec3f {
    var t: f32 = tau();
    return vec3f(1.917*(uniforms.travel-0.5),0.711+0.517*uniforms.altitude+0.117*sin(4.0*t),1.717*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    var radius: f32 = length(eye.xz);
    if (radius>36.0) {
        var factor: f32 = (36.0+18.0*(radius-36.0)/(radius-18.0))/radius;
        eye = vec3f(eye.x*factor,eye.y,eye.z*factor);
    }
    var crossing: f32 = (1.0-smoothstep(3.91,5.63,abs(eye.z-7.73)))*(1.0-smoothstep(4.37,6.91,abs(eye.x-1.69)));
    var freeboard: f32 = 0.511+0.56*crossing;
    if (eye.y<freeboard+0.08) { eye.y = freeboard+0.0064/(freeboard+0.16-eye.y); }
    if (eye.y>18.0) { eye.y = 18.0+8.0*(eye.y-18.0)/(eye.y-10.0); }
    return sailClear(eye);
}

fn comb(local: vec2f, t: f32) -> f32 {
    var s: f32 = local.x+1.113+0.31*sin(2.0*t);
    var z: f32 = local.y-1.719+0.591*s+0.037*sq(s)-0.137*cos(t);
    z -= 0.071*sin(6.93*s+3.0*t)+0.031*sin(11.73*s-5.0*t);
    if (abs(z)>1.37 || abs(s)>5.71) { return 0.0; }
    var width: f32 = 4.31+2.31*smoothstep(-0.071,0.191,z);
    var lip: f32 = bell(z*width)+0.311*bell((z-0.231)*7.73);
    return lip*bell((s-0.311)*0.689)*uniforms.breakers;
}

// Integer spatial frequencies and whole turns of time let the lagoon
// slide continuously under the boats while its swells move independently.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = pixel*vec2f(6.28318530718/768.0,6.28318530718/512.0);
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var f: f32 = 1.77*sin(dot(q,vec2f(1.0,1.0))+t);
    var h: vec3f = vec3f(0.0);
    var w0: f32 = dot(q,vec2f(2.0,3.0))+0.000+f*0.2740-t*1.0;
    h += 0.048*vec3f(sin(w0),vec2f(1.04720,2.35619)*cos(w0));
    var w1: f32 = dot(q,vec2f(4.0,-1.0))+1.917+f*0.4110-t*2.0;
    h += 0.031*vec3f(sin(w1),vec2f(2.09440,-0.78540)*cos(w1));
    var w2: f32 = dot(q,vec2f(1.0,-7.0))+3.834+f*0.5480-t*-2.0;
    h += 0.021*vec3f(sin(w2),vec2f(0.52360,-5.49779)*cos(w2));
    var w3: f32 = dot(q,vec2f(8.0,4.0))+5.751+f*0.6850-t*2.0;
    h += 0.012*vec3f(sin(w3),vec2f(4.18879,3.14159)*cos(w3));
    var w4: f32 = dot(q,vec2f(9.0,-7.0))+7.668+f*0.8220-t*2.0;
    h += 0.009*vec3f(sin(w4),vec2f(4.71239,-5.49779)*cos(w4));
    var w5: f32 = dot(q,vec2f(13.0,11.0))+9.585+f*0.9590-t*3.0;
    h += 0.007*vec3f(sin(w5),vec2f(6.80678,8.63938)*cos(w5));
    var w6: f32 = dot(q,vec2f(23.0,-4.0))+11.502+f*1.0960-t*3.0;
    h += 0.0048*vec3f(sin(w6),vec2f(12.04277,-3.14159)*cos(w6));
    var w7: f32 = dot(q,vec2f(14.0,21.0))+13.419+f*1.2330-t*4.0;
    h += 0.0043*vec3f(sin(w7),vec2f(7.33038,16.49336)*cos(w7));
    var w8: f32 = dot(q,vec2f(34.0,-19.0))+15.336+f*1.3700-t*4.0;
    h += 0.0031*vec3f(sin(w8),vec2f(17.80236,-14.92257)*cos(w8));
    var w9: f32 = dot(q,vec2f(3.0,31.0))+17.253+f*1.5070-t*5.0;
    h += 0.0022*vec3f(sin(w9),vec2f(1.57080,24.34734)*cos(w9));
    var w10: f32 = dot(q,vec2f(51.0,18.0))+19.170+f*1.6440-t*4.0;
    h += 0.0019*vec3f(sin(w10),vec2f(26.70354,14.13717)*cos(w10));
    var w11: f32 = dot(q,vec2f(-47.0,34.0))+21.087+f*1.7810-t*5.0;
    h += 0.0015*vec3f(sin(w11),vec2f(-24.60914,26.70354)*cos(w11));
    var w12: f32 = dot(q,vec2f(-19.0,61.0))+23.004+f*1.9180-t*5.0;
    h += 0.0011*vec3f(sin(w12),vec2f(-9.94838,47.90929)*cos(w12));
    var w13: f32 = dot(q,vec2f(82.0,49.0))+24.921+f*2.0550-t*6.0;
    h += 0.00096*vec3f(sin(w13),vec2f(42.93510,38.48451)*cos(w13));
    var w14: f32 = dot(q,vec2f(93.0,-35.0))+26.838+f*2.1920-t*5.0;
    h += 0.0009*vec3f(sin(w14),vec2f(48.69469,-27.48894)*cos(w14));
    var w15: f32 = dot(q,vec2f(107.0,65.0))+28.755+f*2.3290-t*7.0;
    h += 0.00073*vec3f(sin(w15),vec2f(56.02507,51.05088)*cos(w15));

    var p: vec2f = (pixel-vec2f(0.5))/64.0-shotEye().xz-vec2f(t*1.909859317,0.0);
    var origin: vec2f = vec2f(6.0,1.0);
    var period: vec2f = vec2f(12.0,8.0);
    var local: vec2f = fract((p+origin)/period)*period-origin;
    // The breaking crest belongs to the boats' patch of water.
    // Outside its useful sightline the atlas needs only the open swells.
    var crest: f32 = 0.0;
    var delta: vec2f = camera().xz-shotEye().xz;
    if (dot(delta,delta)<9216.0) { crest = comb(local,t); }
    return vec4f(h*(0.56+0.607*uniforms.wind),crest);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
