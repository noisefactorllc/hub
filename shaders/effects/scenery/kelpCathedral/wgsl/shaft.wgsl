// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fluxTex: texture_2d<f32>;

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(144.0,216.0)+vec2f(1.0))/vec2f(146.0,218.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

// Parameterize each refracted sheet by its footprint on the surface.
// Two neighboring flux samples fit in one fetch at integration time.
fn profileAt(x: f32, z: f32) -> f32 {
    var band: f32 = causticAt(vec2f(x,z)*0.375,2.693);
    var iris: f32 = exp(-0.131*(x+0.53)*(x+0.53));
    var cone: f32 = smoothstep(0.576,3.374,band);
    var thin: f32 = causticAt(vec2f(x*0.876,z*0.375),2.417);
    cone *= 0.274+1.341*smoothstep(0.57,2.271,thin);
    return (0.137+iris)*(0.017+cone)*(1.0-smoothstep(8.1,11.8,abs(x)));
}
fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = (floor(pixel.x)-512.0)*(24.0/1024.0);
    var z: f32 = 1.2*floor(pixel.y);
    return vec4f(profileAt(x,z),profileAt(x+24.0/1024.0,z),0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
