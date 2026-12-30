// The volume channel is an N by N*N atlas of XY slices. A missing
// channel binds the regular single-texel fallback.
fn hasPointVolume() -> bool {
    let size = textureDimensions(inputTex3d, 0);
    return size.x > 1u && size.y == size.x * size.x;
}

fn pointUVW(pos: vec3f, depth: f32) -> vec3f {
    var z = 0.5;
    if (depth > 0.0) { z += pos.z / depth; }
    return vec3f(pos.xy, z);
}

fn pointVoxel(x: i32, y: i32, z: i32, n: i32) -> vec4f {
    return textureLoad(inputTex3d, vec2i(x, y + z * n), 0);
}

fn pointDensity(color: vec4f) -> f32 {
    return dot(color.rgb, vec3f(0.2126, 0.7152, 0.0722)) * color.a;
}

struct PointVolume {
    color: vec4f,
    slope: vec3f,
}

// Differentiate the same trilinear interpolant used for color. Fetch
// corners explicitly so filtering cannot cross an atlas slice boundary.
fn pointVolume(uvw: vec3f) -> PointVolume {
    let n = i32(textureDimensions(inputTex3d, 0).x);
    let p = clamp(uvw, vec3f(0.0), vec3f(1.0)) * f32(n - 1);
    let a = min(vec3i(p), vec3i(n - 2));
    let b = a + vec3i(1);
    let f = p - vec3f(a);
    let c000 = pointVoxel(a.x, a.y, a.z, n);
    let c100 = pointVoxel(b.x, a.y, a.z, n);
    let c010 = pointVoxel(a.x, b.y, a.z, n);
    let c110 = pointVoxel(b.x, b.y, a.z, n);
    let c001 = pointVoxel(a.x, a.y, b.z, n);
    let c101 = pointVoxel(b.x, a.y, b.z, n);
    let c011 = pointVoxel(a.x, b.y, b.z, n);
    let c111 = pointVoxel(b.x, b.y, b.z, n);
    let x00 = mix(c000, c100, f.x);
    let x10 = mix(c010, c110, f.x);
    let x01 = mix(c001, c101, f.x);
    let x11 = mix(c011, c111, f.x);
    let lo = mix(x00, x10, f.y);
    let hi = mix(x01, x11, f.y);
    let dx = mix(mix(c100 - c000, c110 - c010, f.y), mix(c101 - c001, c111 - c011, f.y), f.z);
    let dy = mix(x10 - x00, x11 - x01, f.z);
    let dz = hi - lo;
    let color = mix(lo, hi, f.z);
    let luma = vec3f(0.2126, 0.7152, 0.0722);
    let weights = vec4f(luma * color.a, dot(luma, color.rgb));
    return PointVolume(color, vec3f(dot(weights, dx), dot(weights, dy), dot(weights, dz)) * f32(n - 1));
}

fn pointColor(pos: vec3f, depth: f32, fallback: vec4f) -> vec4f {
    if (hasPointVolume()) { return pointVolume(pointUVW(pos, depth)).color; }
    return fallback;
}
