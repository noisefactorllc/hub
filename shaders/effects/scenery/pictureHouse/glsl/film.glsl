#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 resolution;
uniform float time;
uniform vec3 color;

uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

// Sky above, sky at the horizon, sun and land of four places.
const vec3 PLACES[16] = vec3[16](
    vec3(0.0, 0.04, 0.45), vec3(0.0, 0.4, 1.0), vec3(0.86, 0.95, 1.0), vec3(0.0, 0.02, 0.17),
    vec3(0.58, 0.0, 0.02), vec3(1.0, 0.3, 0.02), vec3(1.0, 0.86, 0.45), vec3(0.17, 0.0, 0.02),
    vec3(0.0, 0.32, 0.17), vec3(0.36, 0.95, 0.12), vec3(0.95, 1.0, 0.72), vec3(0.0, 0.11, 0.06),
    vec3(0.32, 0.02, 0.58), vec3(1.0, 0.22, 0.6), vec3(1.0, 0.9, 0.8), vec3(0.11, 0.0, 0.21)
);

float ridge(float x, float place) {
    return 0.6 * sin(x * 2.3 + place * 1.7) + 0.3 * sin(x * 5.1 + place * 4.1) + 0.1 * sin(x * 11.7 + place);
}

// A film of four shots. In each the sun moves over a sky, and three ridges pass by as from a train.
vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    vec2 p = gl_FragCoord.xy / resolution.y;
    float middle = 0.5 * resolution.x / resolution.y;
    float reel = fract(time) * 4.0;
    int shot = int(fract(time) * 4.0);
    float run = fract(reel);
    vec3 above = PLACES[shot * 4];
    vec3 horizon = PLACES[shot * 4 + 1];
    vec2 sun = vec2(middle + 0.42 - 0.22 * run, 0.58 + 0.09 * run);
    vec3 light = mix(horizon, above, smoothstep(0.25, 1.0, p.y));
    float far = distance(p, sun);
    light = mix(light, PLACES[shot * 4 + 2], max(0.45 * exp(-5.0 * far), 1.0 - smoothstep(0.13, 0.137, far)));
    for (int i = 0; i < 3; i++) {
        float near = float(i + 1) / 3.0;
        float top = 0.42 - 0.13 * float(i) + 0.075 * ridge(p.x / near * 0.7 + run * near * 1.2, float(shot * 3 + i));
        light = mix(light, mix(horizon, PLACES[shot * 4 + 3], 0.25 + 0.75 * near), 1.0 - smoothstep(-0.002, 0.002, p.y - top));
    }
    fragColor = nmCompositeAlpha(vec4(light * color, 1.0));
}
