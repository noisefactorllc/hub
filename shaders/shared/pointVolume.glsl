// The volume channel is an N by N*N atlas of XY slices. A missing
// channel binds the regular single-texel fallback.
bool hasPointVolume() {
    ivec2 size = textureSize(inputTex3d, 0);
    return size.x > 1 && size.y == size.x * size.x;
}

vec3 pointUVW(vec3 pos, float depth) {
    float z = 0.5;
    if (depth > 0.0) { z += pos.z / depth; }
    return vec3(pos.xy, z);
}

vec4 pointVoxel(int x, int y, int z, int n) {
    return texelFetch(inputTex3d, ivec2(x, y + z * n), 0);
}

float pointDensity(vec4 color) {
    return dot(color.rgb, vec3(0.2126, 0.7152, 0.0722)) * color.a;
}

struct PointVolume {
    vec4 color;
    vec3 slope;
};

// Differentiate the same trilinear interpolant used for color. Fetch
// corners explicitly so filtering cannot cross an atlas slice boundary.
PointVolume pointVolume(vec3 uvw) {
    int n = textureSize(inputTex3d, 0).x;
    vec3 p = clamp(uvw, vec3(0.0), vec3(1.0)) * float(n - 1);
    ivec3 a = min(ivec3(p), ivec3(n - 2));
    ivec3 b = a + ivec3(1);
    vec3 f = p - vec3(a);
    vec4 c000 = pointVoxel(a.x, a.y, a.z, n);
    vec4 c100 = pointVoxel(b.x, a.y, a.z, n);
    vec4 c010 = pointVoxel(a.x, b.y, a.z, n);
    vec4 c110 = pointVoxel(b.x, b.y, a.z, n);
    vec4 c001 = pointVoxel(a.x, a.y, b.z, n);
    vec4 c101 = pointVoxel(b.x, a.y, b.z, n);
    vec4 c011 = pointVoxel(a.x, b.y, b.z, n);
    vec4 c111 = pointVoxel(b.x, b.y, b.z, n);
    vec4 x00 = mix(c000, c100, f.x);
    vec4 x10 = mix(c010, c110, f.x);
    vec4 x01 = mix(c001, c101, f.x);
    vec4 x11 = mix(c011, c111, f.x);
    vec4 lo = mix(x00, x10, f.y);
    vec4 hi = mix(x01, x11, f.y);
    vec4 dx = mix(mix(c100 - c000, c110 - c010, f.y), mix(c101 - c001, c111 - c011, f.y), f.z);
    vec4 dy = mix(x10 - x00, x11 - x01, f.z);
    vec4 dz = hi - lo;
    vec4 color = mix(lo, hi, f.z);
    vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    vec4 weights = vec4(luma * color.a, dot(luma, color.rgb));
    return PointVolume(color, vec3(dot(weights, dx), dot(weights, dy), dot(weights, dz)) * float(n - 1));
}

vec4 pointColor(vec3 pos, float depth, vec4 fallback) {
    if (hasPointVolume()) { return pointVolume(pointUVW(pos, depth)).color; }
    return fallback;
}
