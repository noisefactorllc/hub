#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
const bool nmExtendedColor = false;

// Linear Display P3 to linear sRGB (D65).
vec3 nmP3Linear(vec3 c) {
    return vec3(dot(c.rg, vec2(1.22493995, -0.224940095)),
                dot(c.rg, vec2(-0.042056822, 1.04205693)),
                dot(c, vec3(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
vec3 nmP3ToWorking(vec3 c) {
    vec3 m = abs(c);
    vec3 decoded = sign(c) * mix(pow((m + vec3(0.055)) / 1.055, vec3(2.4)), m / 12.92, lessThanEqual(m, vec3(0.04045)));
    vec3 rgb = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * mix(1.055 * pow(m, vec3(1.0 / 2.4)) - vec3(0.055), m * 12.92, lessThanEqual(m, vec3(0.0031308)));
}


uniform vec2 fullResolution;
uniform vec2 tileOffset;
uniform float time;
uniform float zoom;
uniform float rotation;
uniform float phase;
uniform float shape;
uniform float relief;
uniform float motion;
uniform float hueRotation;
uniform float alpha;
uniform sampler2D inputTex;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
out vec4 fragColor;

bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 projectPlane(vec2 plane) {
    if (!rigChanged()) { return vec3(plane, 1.0); }
    vec3 offset = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 localRay = vec3(2.0 * plane * viewTanHalfFov, -1.0);
    vec3 ray = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    float side = 2.0 * step(0.0, eye.z) - 1.0;
    float facing = -side * ray.z;
    float distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    vec2 hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3(hit, smoothstep(0.045, 0.18, facing));
}

const float TAU = 6.28318530718;

const float PI = 3.14159265359;
float px() {
    return 2.0 / (fullResolution.y * zoom);
}

vec2 rot(vec2 p, float a) {
    return cos(a) * p + sin(a) * vec2(-p.y, p.x);
}

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float bell(float x) {
    return 1.0 / (1.0 + x * x);
}

float pulse(float a) {
    return 0.5 + 0.5 * cos(a);
}

float aa(float dist, float width) {
    float w = max(0.000001, width);
    return 1.0 - smoothstep(-w, w, dist);
}

// A zero motion setting holds the default animation at the selected phase.
float travelAmount() {
    if (motion == 0.0) { return 0.72; }
    return motion;
}

vec3 pattern(vec2 p, float t) {
    float w = px() * 1.371;
    vec2 g = p * vec2(1.269, 0.694);
    float pinch = (0.151 + 0.196 * shape) + 0.078 * travelAmount() * sin(2.0 * t + 1.23 * g.y - 0.82 * sin(t - 1.41 * g.x));
    float slide = 0.096 * travelAmount() * cos(TAU * g.x - 2.0 * t);
    float y = g.y + slide;
    float leaf = 0.5 + pinch * sin(PI * y);
    float shift = 0.067 * travelAmount() * sin(TAU * y + 3.0 * t);
    float x = cell(g.x * 0.5 + shift) * 2.0;
    float odd = step(leaf, abs(x));
    float side = mix(leaf, 1.0 - leaf, odd);
    float u = mix(abs(x), 1.0 - abs(x), odd);
    float v = cell(0.5 * (y - 0.5 - odd)) * 2.0;
    float cut = side - u;
    float angleV = atan(v, u + 0.000001);
    float flourish = length(vec2(u * 1.361, v)) - 0.476 - 0.124 * cos(6.0 * angleV + 0.861 * travelAmount() * sin(t * 2.0 - 1.57 * g.x));
    float feather = abs(v) - 0.713 + 0.641 * u + 0.023 * travelAmount() * sin(17.43 * u + 3.0 * t);
    vec3 dark = vec3(0.076, 0.107, 0.143);
    vec3 gold = vec3(0.979, 0.698, 0.301);
    vec3 plum = vec3(0.544, 0.084, 0.212);
    vec3 jade = vec3(0.091, 0.443, 0.403);
    vec3 col = mix(plum, jade, odd);
    col *= 0.711 + 0.313 * pulse(38.7 * cut);
    col = mix(col, dark, aa(flourish, w));
    col = mix(col, gold, aa(abs(flourish) - 0.029, w * 1.71));
    col = mix(col, gold, aa(min(abs(feather), abs(cut - 0.071)) - 0.014, w));
    float quill = abs(cell(7.0 * abs(v) - 2.17 * u + 0.141 * sin(17.31 * u + 2.0 * t))) - 0.116;
    col = mix(col, mix(jade, plum, odd), aa(quill, 5.0 * w) * aa(flourish + 0.091, w));
    col = mix(col, gold, aa(u - 0.017, w) * aa(feather, w));
    col = mix(col, gold, aa(abs(flourish + 0.069) - 0.009, w * 1.7));
    col += relief * gold * (0.467 * bell(83.0 * (cut - 0.041)) + 0.193 * pulse(4.1 * v + sin(2.0 * t)));
    return mix(col, dark, aa(cut - 0.022, w));
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    float t = TAU * fract(time + phase);
    if (motion == 0.0) { t = TAU * fract(phase); }
    vec3 proj = projectPlane((gl_FragCoord.xy + tileOffset - 0.5 * fullResolution) / fullResolution.y);
    vec2 delta = (2.0 * (gl_FragCoord.xy + tileOffset) - fullResolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * fullResolution.y; }
    vec2 p = delta / (fullResolution.y * zoom);
    vec3 color = pattern(rot(p, -rotation * PI / 180.0), t);
    color *= proj.z;
    // Rotate chroma around the neutral axis without changing the grays.
    vec3 axis = vec3(0.57735026919);
    float a = TAU * (hueRotation / 360.0);
    vec3 shifted = color * cos(a) + cross(axis, color) * sin(a) + axis * dot(axis, color) * (1.0 - cos(a));
    vec4 outColor = nmExtendedColor ? vec4(nmP3ToWorking(shifted), 1.0) : vec4(clamp(shifted, vec3(0.0), vec3(1.0)), 1.0);
    fragColor = nmCompositeAlpha(outColor);
}
