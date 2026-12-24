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

// Glazed tiles, eight to a side. Each has its own tone, and the glaze thins at its edge.
void main() {
    vec2 p = gl_FragCoord.xy / resolution * 8.0;
    vec2 edge = abs(fract(p) - vec2(0.5));
    float shade = 0.86 + 0.14 * hashCell(ivec2(floor(p)));
    shade *= 1.0 - 0.34 * smoothstep(0.455, 0.492, max(edge.x, edge.y));
    fragColor = vec4(color * shade, 1.0);
}
