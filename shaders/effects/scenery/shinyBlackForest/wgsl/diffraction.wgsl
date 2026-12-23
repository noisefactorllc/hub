// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var glowTex: texture_2d<f32>;

// Integrate the long wings of the lens response in the reduced HDR buffer.
// The soft lobe collects diffuse spill. Only intense sources excite the spikes.
fn fetchLight(coord: vec2i, hi: vec2i) -> vec3f {
    return textureLoad(glowTex,clamp(coord,vec2i(0),hi),0).rgb;
}

fn spike(light: vec3f) -> vec3f {
    var peak: f32 = max(light.g,max(light.b,light.r));
    var falloff: f32 = smoothstep(0.52,2.7,peak);
    return light*falloff;
}

fn draw(pixel: vec2f) -> vec4f {
    var hi: vec2i = vec2i(textureDimensions(glowTex,0))-vec2i(1);
    var center: vec2i = vec2i(pixel);
    var veil: vec3f = vec3f(0.0);
    var streak: vec3f = vec3f(0.0);
    var total: f32 = 0.0;
    for (var j: i32 = -4; j <= 4; j++) {
        for (var i: i32 = -4; i <= 4; i++) {
            var radius2: f32 = f32(i*i+j*j);
            var w: f32 = 1.0/(1.0+0.18*radius2);
            var stepXY: vec2i = vec2i(i,j);
            var tap: vec3f = fetchLight(center+stepXY,hi);
            veil += w*tap;
            total += w;
        }
    }
    for (var i: i32 = 1; i <= 12; i++) {
        var r: f32 = f32(i);
        var x: vec2i = vec2i(i,0);
        var a: vec2i = vec2i(i,i);
        var b: vec2i = vec2i(-i,i);
        var tint: vec3f = vec3f(0.65,0.91,1.0)+0.24*cos(vec3f(0.79,0.96,1.2)*r);
        var axis: vec3f = spike(fetchLight(center+x,hi))+spike(fetchLight(center-x,hi));
        axis += 0.52*(spike(fetchLight(center+a,hi))+spike(fetchLight(center-a,hi))
                     +spike(fetchLight(center+b,hi))+spike(fetchLight(center-b,hi)));
        streak += tint*axis/(1.0+0.29*r*r);
    }
    return vec4f(0.48*veil/total+0.056*streak,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
