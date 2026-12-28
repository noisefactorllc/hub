@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> color: vec3f;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

// Sky above, sky at the horizon, sun and land of four places.
const PLACES = array<vec3f, 16>(
    vec3f(0.0, 0.04, 0.45), vec3f(0.0, 0.4, 1.0), vec3f(0.86, 0.95, 1.0), vec3f(0.0, 0.02, 0.17),
    vec3f(0.58, 0.0, 0.02), vec3f(1.0, 0.3, 0.02), vec3f(1.0, 0.86, 0.45), vec3f(0.17, 0.0, 0.02),
    vec3f(0.0, 0.32, 0.17), vec3f(0.36, 0.95, 0.12), vec3f(0.95, 1.0, 0.72), vec3f(0.0, 0.11, 0.06),
    vec3f(0.32, 0.02, 0.58), vec3f(1.0, 0.22, 0.6), vec3f(1.0, 0.9, 0.8), vec3f(0.11, 0.0, 0.21)
);

fn ridge(x: f32, place: f32) -> f32 {
    return 0.6 * sin(x * 2.3 + place * 1.7) + 0.3 * sin(x * 5.1 + place * 4.1) + 0.1 * sin(x * 11.7 + place);
}

// A film of four shots. In each the sun moves over a sky, and three ridges pass by as from a train.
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
    let p: vec2f = position.xy / resolution.y;
    let middle: f32 = 0.5 * resolution.x / resolution.y;
    let reel: f32 = fract(time) * 4.0;
    let shot: i32 = i32(fract(time) * 4.0);
    let run: f32 = fract(reel);
    var places = PLACES;
    let above: vec3f = places[shot * 4];
    let horizon: vec3f = places[shot * 4 + 1];
    let sun: vec2f = vec2f(middle + 0.42 - 0.22 * run, 0.58 + 0.09 * run);
    var light: vec3f = mix(horizon, above, smoothstep(0.25, 1.0, p.y));
    let far: f32 = distance(p, sun);
    light = mix(light, places[shot * 4 + 2], max(0.45 * exp(-5.0 * far), 1.0 - smoothstep(0.13, 0.137, far)));
    for (var i: i32 = 0; i < 3; i++) {
        let near: f32 = f32(i + 1) / 3.0;
        let top: f32 = 0.42 - 0.13 * f32(i) + 0.075 * ridge(p.x / near * 0.7 + run * near * 1.2, f32(shot * 3 + i));
        light = mix(light, mix(horizon, places[shot * 4 + 3], 0.25 + 0.75 * near), 1.0 - smoothstep(-0.002, 0.002, p.y - top));
    }
    return nmCompositeAlpha(vec4f(light * color, 1.0), position.xy);
}
