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
@group(0) @binding(2) var casterTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

// The same for whole numbers, safe where a device rounds the division.
fn wrapCell(x: f32, m: f32) -> f32 { return x - m * floor((x + 0.5) / m); }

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
fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapCell(i.y,period);
    var y1: f32 = wrapCell(i.y+1.0,period);
    return mix(mix(hash21(cellOf(vec2f(i.x,y0))),hash21(cellOf(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(cellOf(vec2f(i.x,y1))),hash21(cellOf(vec2f(i.x+1.0,y1))),u.x),u.y);
}

// Orthographic atlas perpendicular to the rising sun. Store the nearest
// occluder in light space separately from diffuse crown transmission.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = vec2f(pixel.y/16.0-7.0,pixel.x/22.0);
    var cover: f32 = -18.0;
    for (var block: i32 = 0; block<3; block++) {
        var mask: vec4f = textureLoad(casterTex,vec2i(i32(pixel.x),block),0);
        for (var i: i32 = 0; i<4; i++) {
            var col: i32 = 4*block+i;
            var bits: u32 = u32(mask[i]);
            for (var j: i32 = 0; j<16; j++) {
                if (bits==0u) { break; }
                var keep: u32 = bits & (~bits+1u);
                var row: i32 = i32(bitcast<u32>(f32(keep))>>23u)-127;
                bits = bits & (bits-1u);
                var tree: vec4f = textureLoad(rootTex,vec2i(col,row),0);
                var h: f32 = q.x+tree.x*0.48-tree.y;
                if (h<0.0 || h>10.3) { continue; }
                var dz: f32 = wrapMod(q.y+tree.x*0.79-tree.z+16.0,32.0)-16.0;
                var lean: vec3f = axis(tree);
                h /= (1.0-lean.x*0.48);
                var offset: f32 = dz-h*(lean.z-0.79*lean.x);
                var r: f32 = tree.w*(1.35-0.099*h);
                if (abs(offset)<r) { cover = max(cover,tree.x+lean.x*h); }
            }
        }
    }
    var t: f32 = TAU*fract(uniforms.time);
    var bank: f32 = mappedNoise(q*vec2f(0.369,0.28125),9.0);
    var tuft: f32 = mappedNoise(q*vec2f(1.49,1.25)+vec2f(0.08*sin(t)),40.0);
    var veil: f32 = mappedNoise(q*vec2f(4.67,4.5)+vec2f(0.16*cos(t)),144.0);
    var gaps: f32 = 0.41*bank+0.33*tuft+0.17*veil+0.09*hash21(cellOf(pixel));
    var light: f32 = smoothstep(0.304,0.507,gaps-0.164*uniforms.canopy);
    return vec4f(cover,light,bank,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
