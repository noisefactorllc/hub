// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}


fn square(a: f32) -> f32 {
    return a*a;
}

fn centered(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)/uniforms.resolution.y*max(1.0,1.16*uniforms.resolution.y/uniforms.resolution.x);
}

fn eyeShift() -> vec2f {
    return vec2f(1.65*(uniforms.travel-0.5),0.58*(uniforms.altitude-0.5));
}

fn inclination(t: f32) -> f32 {
    return -0.371-0.151*cos(t+0.471)+0.107*sin(2.0*t);
}
// Index live tentacles in bell coordinates. The centerline slope never
// exceeds 2.91. Include its change over half a row, the tile half-width,
// the full glow cutoff and the antialiasing radius.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.2831853*fract(uniforms.time);
    var x: f32 = (pixel.x-48.0)/32.0;
    var y: f32 = (pixel.y-35.0)/50.0;
    var spread: f32 = 0.965-0.52*smoothstep(0.02,1.6,y);
    var baseAngle: f32 = 0.21*sin(t);
    var masks: vec4f = vec4f(0.0);
    for (var g: i32 = 0; g<2; g++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<22; j++) {
            var k: f32 = f32(j+22*g);
            var angle: f32 = k*2.39996+baseAngle;
            var tiltY: f32 = inclination(t)*cos(angle);
            var offset: f32 = tiltY*(0.73+0.22*uniforms.pulse)*inverseSqrt(1.0+square(tiltY))-0.031;
            var seed: f32 = hashCell(vec2i(vec2f(k,31.0)));
            var age: f32 = y-offset;
            if (age< -0.011 || age>0.571+2.80*seed) { continue; }
            var id: f32 = hashCell(vec2i(vec2f(k,41.0)));
            var phase: f32 = t*3.0+6.2831853*id-(2.3+seed*1.4)*y;
            var flicker: f32 = t*5.0+6.2*y+19.0*id;
            var stem: f32 = sin(angle)*spread+sin(phase)*(0.029+0.11*y)+0.033*sin(flicker)*y;
            if (abs(x-stem)<=0.143) { bits = bits | (1u<<u32(j)); }
        }
        masks[g] = f32(bits);
    }
    return masks;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
