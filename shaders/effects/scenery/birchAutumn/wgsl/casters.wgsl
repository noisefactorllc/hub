// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootTex: texture_2d<f32>;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

// The whole cell a value belongs to.
fn cellOf(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

// The same lean defines the visible silver stem and its light-space projection.
fn axis(plant: vec4f) -> vec3f {
    var k: vec2f = plant.xz*vec2f(1.0,0.0)+vec2f(0.0,plant.w*53.0);
    return vec3f(0.147*(hash21(cellOf(k))-0.5),1.0,0.123*(hash21(cellOf(k+vec2f(7.3)))-0.5));
}
// Select shadow casters for each column of the sunlight atlas.
// Project the complete tapered shaft, including its lean in light space.
fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = pixel.x/22.0;
    var mask: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var col: i32 = i32(pixel.y)*4+i;
        if (col>9) { break; }
        var bits: f32 = 0.0;
        for (var row: i32 = 15; row>=0; row--) {
            var tree: vec4f = textureLoad(rootTex,vec2i(col,row),0);
            var lean: vec3f = axis(tree);
            var dz: f32 = wrapMod(z+tree.x*0.79-tree.z+16.0,32.0)-16.0;
            var offset: f32 = 10.3*(lean.z-0.79*lean.x)/(1.0-0.48*lean.x);
            var clearance: f32 = min(dz,offset-dz);
            if (offset<0.0) { clearance = min(-dz,dz-offset); }
            bits = bits*2.0+step(-1.35*tree.w-0.0004,clearance);
        }
        mask[i] = bits;
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
