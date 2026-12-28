@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> color: vec3f;
@group(0) @binding(2) var<uniform> alpha: f32;
@group(0) @binding(3) var inputTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    let q: vec2u = vec2u(p) * vec2u(1597334677u, 3812015801u);
    var h: u32 = q.x ^ q.y;
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Glazed tiles, eight to a side. Each has its own tone, and the glaze thins at its edge.
fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let p: vec2f = position.xy / resolution * 8.0;
    let edge: vec2f = abs(fract(p) - vec2f(0.5));
    var shade: f32 = 0.86 + 0.14 * hashCell(vec2i(floor(p)));
    shade *= 1.0 - 0.34 * smoothstep(0.455, 0.492, max(edge.x, edge.y));
    return nmCompositeAlpha(vec4f(color * shade, 1.0), position.xy);
}
