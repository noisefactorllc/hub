#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 resolution;
uniform vec3 color;

uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uvec2 q = uvec2(p) * uvec2(1597334677u, 3812015801u);
    uint h = q.x ^ q.y;
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// A golden sun in relief on brushed brass, over nine wings by three.
vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    vec2 p = gl_FragCoord.xy / resolution;
    // Halfway around a wing the place runs from one edge to the other like a cosine
    float plate = p.x * 9.0;
    float across = floor(plate) + 0.5 - 0.5 * cos(3.14159265358979 * fract(plate));
    vec2 m = vec2(across * 0.5 - 2.25, (p.y - 0.5) * 3.63);
    float r = length(m);
    // Rays that end in a point, a long and a short one in turn
    float turn = atan(m.y, r > 0.0 ? m.x : 1.0) * 16.0 / 6.283185307179586 + 16.0;
    float reach = mix(1.3, 1.75, float(int(floor(turn)) % 2));
    float wide = clamp((reach - r) / (reach - 0.7), 0.0, 1.0) * 0.8;
    float soft = 0.02 * 16.0 / (3.14159265358979 * max(r, 0.3));
    float rays = (1.0 - smoothstep(wide - soft, wide + soft, abs(fract(turn) - 0.5) * 2.0)) * smoothstep(0.68, 0.7, r) * step(r, reach);
    float sun = max(rays, 1.0 - smoothstep(0.58, 0.6, r));
    float line = across * 32.0;
    float brush = mix(hashCell(ivec2(int(floor(line)), 0)), hashCell(ivec2(int(floor(line)) + 1, 0)), smoothstep(0.0, 1.0, fract(line)));
    fragColor = nmCompositeAlpha(vec4(mix(color * color * 0.6, color, sun) * (0.9 + 0.1 * brush), 1.0));
}
