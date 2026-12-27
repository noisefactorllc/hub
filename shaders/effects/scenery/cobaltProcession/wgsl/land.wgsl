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
    ascend: f32,
    bankAngle: f32,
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


// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
fn procession(z: f32, t: f32) -> f32 {
    var a: f32 = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}
fn heightAt(p: vec2f, t: f32) -> vec2f {
    var stairX: f32 = procession(p.y,0.0);
    var sideDist: f32 = abs(p.x - stairX);

    // Sculpted asymmetric barchan dune ridges with crisp knife-edge crests (1.0 - abs(sin(...))).
    var warp: f32 = 0.55 * sin(p.y * 0.19 + p.x * 0.14) + 0.35 * fbm(p * 0.18);
    var ridgeA: f32 = 1.0 - abs(sin(p.x * 0.34 - p.y * 0.14 + warp * 1.15));
    var ridgeB: f32 = 1.0 - abs(sin(p.x * 0.21 + p.y * 0.23 - warp * 0.85 + 1.4));
    var crestA: f32 = pow(clamp(ridgeA, 0.0, 1.0), 1.65);
    var crestB: f32 = pow(clamp(ridgeB, 0.0, 1.0), 1.85);

    // Broad rolling swells rise higher farther off the staircase flanks so dunes frame the procession.
    var flankLift: f32 = smoothstep(1.9, 6.8, sideDist) * 1.29;
    var baseSlope: f32 = p.y * 0.046 - 0.64;
    var macroDune: f32 = (1.219 * crestA + 0.827 * crestB) * (0.45 + 0.55 * smoothstep(1.6, 5.2, sideDist));
    // Subtle periodic wind-driven sand ripples across dune slopes (exact t0 == t1 via sin/cos of t).
    var curl: f32 = 2.33*sin(p.x*1.071+p.y*0.73)+1.771*warp;
    var ripple: f32 = 0.013 * sin(p.x*13.9+p.y*8.731+0.43*sin(t)+curl);
    // Keep dune terrain safely tucked underneath the carved stair treads along the centerline.
    var stairClear: f32 = smoothstep(0.73, 3.73, sideDist);
    var swell: f32 = 0.51*smoothstep(7.0,15.0,p.y)*sin(p.x*0.81+0.271*p.y);
    var ridge: f32 = smoothstep(6.0,12.0,p.y)*(0.431+0.719*crestB);
    var h: f32 = baseSlope + (macroDune + flankLift + swell + ridge)*stairClear + ripple;
    return vec2f(h,h-ripple);
}

fn draw(pixel: vec2f) -> vec4f {
    // Share the elevation field between tracing, shading and contact tests.
    var p: vec2f = (pixel-vec2f(320.0,86.0))*0.084;
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var h: vec2f = heightAt(p,t);
    var wideP: vec2f = (pixel-vec2f(320.0,256.0))*0.513+vec2f(0.0,14.28);
    var wide: vec2f = heightAt(wideP,t)-vec2f(0.046*(wideP.y-clamp(wideP.y,-29.0,37.0)));
    return vec4f(h.x,wide.x,h.y,wide.y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
