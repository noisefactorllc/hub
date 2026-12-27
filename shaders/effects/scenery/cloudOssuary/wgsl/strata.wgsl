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

// The narrow walls between irregular cavities form the trabecular
// lattice. Keep broad channels, small pits and fine grain separate.
// A second octave erodes the walls of the larger marrow spaces.
fn trabecularWebCavity(uv: vec2f, field: f32, grit: f32) -> f32 {
  var cav: f32 = 0.0;
  for (var oct: i32 = 0; oct < 2; oct++) {
    var fOct: f32 = f32(oct);
    var sc: f32 = mix(11.93, 29.7, fOct);
    var p: vec2f = uv * sc + vec2f(field * 0.92 + fOct * 5.3, 0.25 * noise2(uv * 17.0));
    var a: f32 = 9.0;
    var b: f32 = 9.0;
    var key: f32 = 0.0;
    for (var i: i32 = 0; i < 9; i++) {
      var cell: vec2f = floor(p) + vec2f(f32(i % 3), f32(i / 3)) - vec2f(1.0);
      var q: vec2f = cell - p + vec2f(hashCell(vec2i(cell)), hashCell(vec2i(cell + vec2f(1.13, 4.71))));
      var r: f32 = dot(q, q);
      b = min(b, max(a, r));
      if (r < a) {
        a = r;
        key = hashCell(vec2i(cell + vec2f(17.0, 21.0)));
      }
    }
    var webWall: f32 = sqrt(b) - sqrt(a);
    var cMask: f32 = smoothstep(0.097 + 0.051 * grit, 0.413, webWall) * smoothstep(0.371, 0.861, key + 0.307 * field);
    cav = max(cav, cMask * mix(1.0, 0.68, fOct));
  }
  return cav;
}

fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/640.0;
    var field: f32 = fbm(uv*8.77);
    var grit: f32 = noise2(uv*231.0);
    var cavity: f32 = trabecularWebCavity(uv,field,grit);
    var mineral: f32 = fbm(uv*49.0+vec2f(field));
    var relief: f32 = 0.391*field+0.091*grit+0.211*mineral-0.371*cavity;
    return vec4f(field,relief,cavity,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
