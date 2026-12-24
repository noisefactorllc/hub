@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> color: vec3f;

fn hashCell(p: vec2i) -> f32 {
    let q: vec2u = vec2u(p) * vec2u(1597334677u, 3812015801u);
    var h: u32 = q.x ^ q.y;
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Glazed tiles, eight to a side. Each has its own tone, and the glaze thins at its edge.
@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let p: vec2f = position.xy / resolution * 8.0;
    let edge: vec2f = abs(fract(p) - vec2f(0.5));
    var shade: f32 = 0.86 + 0.14 * hashCell(vec2i(floor(p)));
    shade *= 1.0 - 0.34 * smoothstep(0.455, 0.492, max(edge.x, edge.y));
    return vec4f(color * shade, 1.0);
}
