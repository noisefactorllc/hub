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

fn fibers(p: vec2f) -> f32 {
    let cell: vec2i = vec2i(floor(p));
    let part: vec2f = smoothstep(vec2f(0.0), vec2f(1.0), fract(p));
    let low: f32 = mix(hashCell(cell), hashCell(cell + vec2i(1, 0)), part.x);
    let high: f32 = mix(hashCell(cell + vec2i(0, 1)), hashCell(cell + vec2i(1, 1)), part.x);
    return mix(low, high, part.y);
}

// One panel of a paper lantern: long fibers, nine hoops of bamboo, a seam at each side.
// The flame stands behind the middle, a little low.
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
    let flame: vec2f = (p - vec2f(0.5, 0.44)) * vec2f(1.5, 2.2);
    var light: f32 = 0.1 + 1.15 * exp(-1.6 * dot(flame, flame));
    light *= 0.86 + 0.28 * fibers(p * vec2f(70.0, 14.0)) * fibers(p * vec2f(9.0, 60.0));
    light *= 1.0 - 0.5 * smoothstep(0.34, 0.48, abs(fract(p.y * 9.0) - 0.5));
    light *= 1.0 - 0.65 * smoothstep(0.44, 0.49, abs(p.x - 0.5));
    return nmCompositeAlpha(vec4f(color * light, 1.0), position.xy);
}
