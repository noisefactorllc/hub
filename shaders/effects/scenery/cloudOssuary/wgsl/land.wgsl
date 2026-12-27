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
    breath: f32,
    curl: f32,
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

fn spine(z: f32) -> f32 {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
fn scaleAt(z: f32) -> f32 {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
fn crest(z: f32) -> f32 {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}

// Trabecular cavities deepen toward the outer sockets.
fn marrowPit(p: vec2f, scale: f32) -> f32 {
    var q: vec2f = turn(p, 0.42) * scale;
    var id: vec2f = floor(q);
    var bestD: f32 = 1.0;
    for (var iy: i32 = -1; iy <= 1; iy++) {
        for (var ix: i32 = -1; ix <= 1; ix++) {
            var g: vec2f = id + vec2f(f32(ix), f32(iy));
            var o: vec2f = vec2f(hashCell(vec2i(g + vec2f(11.0, 3.0))), hashCell(vec2i(g + vec2f(29.0, 17.0))));
            var d: vec2f = (g + vec2f(0.18) + 0.64 * o) - q;
            bestD = min(bestD, dot(d, d));
        }
    }
    return 1.0 - smoothstep(0.02, 0.28, bestD);
}

fn heightAt(p: vec2f) -> f32 {
    var size: f32 = scaleAt(p.y);
    var x: f32 = min(2.7, abs(p.x - spine(p.y)) / size);
    var z: f32 = (p.y - 2.51 - 0.107 * sin((p.y - 2.51) * 1.138)) / 1.687;
    var fold: f32 = abs(fract(z + 0.5) - 0.5);
    var macroWear: f32 = fbm(p * 1.45);
    var fineBone: f32 = fbm(p * 4.20);
    var baseY: f32 = crest(p.y) + 0.047 + 0.032 * (macroWear - 0.5) + 0.022 * (fineBone - 0.5);

    var inlet: f32 = max(0.0, 1.0 - 1.45 * fold);
    var buckle: f32 = abs(fract(z + 0.5 + 0.036 * sin(3.4 * x + 0.72 * p.y) + 0.045 * (noise2(1.8 * p) - 0.5)) - 0.5);

    // Hollow the track between the flared rib roots.
    var pathDip: f32 = -0.027 * (1.0 - smoothstep(0.18, 0.92, x));

    var saddle: f32 = 0.247 * exp(-61.07 * buckle * buckle) * (0.193 + 0.807 * smoothstep(0.29, 1.113, x));
    var ribFlare: f32 = 0.119 * sq(smoothstep(0.55, 1.58, x)) * (0.42 + 0.58 * inlet);
    var ridge: f32 = pathDip + saddle + ribFlare;

    // Marrow cavities cut into both edges of the saddle.
    var flankZone: f32 = smoothstep(0.58, 1.38, x) * (1.0 - smoothstep(1.62, 2.02, x));
    var pitBig: f32 = marrowPit(p, 1.85);
    var pitMid: f32 = marrowPit(p + vec2f(4.7, -2.3), 3.65);
    ridge -= (0.071 * pitBig + 0.041 * pitMid) * flankZone * (0.45 + 0.55 * smoothstep(0.32, 0.76, macroWear));

    var grit: vec2f = turn(p, 0.371) * 6.71;
    var id: vec2f = floor(grit);
    var drift: vec2f = vec2f(hashCell(vec2i(id)), hashCell(vec2i(id + vec2f(3.0)))) - vec2f(0.5);
    var q: vec2f = fract(grit) - vec2f(0.5) - 0.431 * drift;
    var r: f32 = 0.067 + 0.214 * hashCell(vec2i(id + vec2f(5.0)));
    var pebble: f32 = sqrt(max(0.0, r * r - dot(q, q))) * 0.067;
    var scree: f32 = smoothstep(0.637,1.227,x);
    ridge += pebble * scree * smoothstep(0.271, 0.721, 0.511 * hashCell(vec2i(id+vec2f(13.0))) + 0.389*noise2(p * 1.15) + x * 0.131);

    var ledge: vec2f = turn(p, -0.31) * 2.217;
    var key: vec2f = floor(ledge);
    var grain: vec2f = fract(ledge) - vec2f(0.5) - 0.367 * (vec2f(hashCell(vec2i(key)),hashCell(vec2i(key+vec2f(11.0))))-vec2f(0.5));
    var large: f32 = sqrt(max(0.0,sq(0.117+0.201*hashCell(vec2i(key+vec2f(3.1,4.1)))) - dot(grain,grain)));
    ridge += large * 0.193 * scree * smoothstep(0.547,0.803,0.71*macroWear+0.347*hashCell(vec2i(key+vec2f(13.0)))+0.167*x);
    ridge += 0.013 * noise2(p*19.13) * (macroWear+0.217);
    var edge: f32 = smoothstep(1.611, 2.171, x + 0.12 * (macroWear - 0.5) + 0.381 * fold);
    return baseY + ridge * size - edge * 2.07 - smoothstep(1.86, 2.237, x) * 8.0 - smoothstep(24.11, 28.0, p.y) * 9.0;
}

fn draw(pixel: vec2f) -> vec4f {

    var z: f32 = (pixel.y - 65.0) * 0.027;
    var p: vec2f = vec2f(spine(z) + (pixel.x - 160.0) * 0.014, z);
    return vec4f(heightAt(p), 0.0, 0.0, 1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
