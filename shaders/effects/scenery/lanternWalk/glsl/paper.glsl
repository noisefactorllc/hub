#version 300 es
precision highp float;
precision highp int;

uniform vec2 resolution;
uniform vec3 color;

out vec4 fragColor;

float hashCell(ivec2 p) {
    uvec2 q = uvec2(p) * uvec2(1597334677u, 3812015801u);
    uint h = q.x ^ q.y;
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float fibers(vec2 p) {
    ivec2 cell = ivec2(floor(p));
    vec2 part = smoothstep(vec2(0.0), vec2(1.0), fract(p));
    float low = mix(hashCell(cell), hashCell(cell + ivec2(1, 0)), part.x);
    float high = mix(hashCell(cell + ivec2(0, 1)), hashCell(cell + ivec2(1, 1)), part.x);
    return mix(low, high, part.y);
}

// One panel of a paper lantern: long fibers, nine hoops of bamboo, a seam at each side.
// The flame stands behind the middle, a little low.
void main() {
    vec2 p = gl_FragCoord.xy / resolution;
    vec2 flame = (p - vec2(0.5, 0.44)) * vec2(1.5, 2.2);
    float light = 0.1 + 1.15 * exp(-1.6 * dot(flame, flame));
    light *= 0.86 + 0.28 * fibers(p * vec2(70.0, 14.0)) * fibers(p * vec2(9.0, 60.0));
    light *= 1.0 - 0.5 * smoothstep(0.34, 0.48, abs(fract(p.y * 9.0) - 0.5));
    light *= 1.0 - 0.65 * smoothstep(0.44, 0.49, abs(p.x - 0.5));
    fragColor = vec4(color * light, 1.0);
}
