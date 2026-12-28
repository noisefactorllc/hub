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

// A golden sun in relief on brushed brass, over nine wings by three.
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
    let p: vec2f = position.xy / resolution;
    // Halfway around a wing the place runs from one edge to the other like a cosine
    let plate: f32 = p.x * 9.0;
    let across: f32 = floor(plate) + 0.5 - 0.5 * cos(3.14159265358979 * fract(plate));
    let m: vec2f = vec2f(across * 0.5 - 2.25, (p.y - 0.5) * 3.63);
    let r: f32 = length(m);
    // Rays that end in a point, a long and a short one in turn
    let turn: f32 = atan2(m.y, select(1.0, m.x, r > 0.0)) * 16.0 / 6.283185307179586 + 16.0;
    let reach: f32 = mix(1.3, 1.75, f32(i32(floor(turn)) % 2));
    let wide: f32 = clamp((reach - r) / (reach - 0.7), 0.0, 1.0) * 0.8;
    let soft: f32 = 0.02 * 16.0 / (3.14159265358979 * max(r, 0.3));
    let rays: f32 = (1.0 - smoothstep(wide - soft, wide + soft, abs(fract(turn) - 0.5) * 2.0)) * smoothstep(0.68, 0.7, r) * step(r, reach);
    let sun: f32 = max(rays, 1.0 - smoothstep(0.58, 0.6, r));
    let line: f32 = across * 32.0;
    let brush: f32 = mix(hashCell(vec2i(i32(floor(line)), 0)), hashCell(vec2i(i32(floor(line)) + 1, 0)), smoothstep(0.0, 1.0, fract(line)));
    return nmCompositeAlpha(vec4f(mix(color * color * 0.6, color, sun) * (0.9 + 0.1 * brush), 1.0), position.xy);
}
