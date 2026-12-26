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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }

// The log-spaced smoke columns share a repeating sequence. Store the
// orbit, height and inverse scale once for both eye and shadow rays.
fn draw(pixel: vec2f) -> vec4f {
    var fi: f32 = floor(pixel.x)-6.0;
    var key: f32 = 2.09439510239*fi;
    var s: f32 = 0.143*exp((fi+3.0*fract(uniforms.time))/4.53);
    if (pixel.y<1.0) {
        return vec4f(0.193*s*cos(key),s,0.092*s*sin(key),1.0/s);
    }
    var a: f32 = key+1.03+tau();
    return vec4f(0.262*cos(a),0.149*sin(a),-0.206,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
