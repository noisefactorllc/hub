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

vec2 wrap2(vec2 p) {
    return fract(p + vec2(0.5)) - vec2(0.5);
}

float bell(float x) {
    return 1.0 / (1.0 + x * x);
}

float pulse(float a) {
    return 0.5 + 0.5 * cos(a);
}

float angleOf(vec2 p) {
    return atan(p.y, p.x + 0.0000001);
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

vec2 lattice6(vec2 p) {
    vec2 step6 = vec2(1.0, 1.732050808);
    vec2 a = wrap2(p / step6) * step6;
    vec2 b = wrap2(p / step6 - vec2(0.5)) * step6;
    if (dot(a, a) < dot(b, b)) { return a; }
    return b;
}

float plane6(vec2 p) {
    vec2 v = abs(p);
    return max(v.x, dot(v, vec2(0.5, 0.866025404)));
}

vec3 pattern(vec2 p, float t) {
    vec2 plane = p * 1.58 + travelAmount() * vec2(0.34, 0.0);
    vec2 q = lattice6(plane);
    vec2 c = plane - q;
    float f = pulse(2.0 * t - 2.43 * c.x - c.y + 1.09 * sin(t - 1.73 * c.y));
    float clip = plane6(rot(q, PI / 6.0)) - 0.5;
    float d = max(plane6(q) - 0.5, clip);
    float a = angleOf(q);
    float z = cell(12.0 * a / TAU);
    vec2 v = rot(q, -floor(a * 12.0 / TAU + 0.5) * TAU / 12.0);
    float turnWave = pulse(3.0 * t + 6.0 * a + 1.7 * c.y);
    float bend = 0.146 + 0.108 * travelAmount() * f;
    float petal = length((v - vec2(0.283 + 0.044 * travelAmount() * turnWave, 0.0)) * vec2(1.0, 1.93 - shape)) - bend * 0.57;
    float ink = abs(z) - 0.44;
    vec3 col = mix(vec3(0.039, 0.037, 0.124), vec3(0.41, 0.079, 0.16), f * v.x);
    vec3 shell = mix(vec3(0.19, 0.67, 0.81), vec3(1.0, 0.36, 0.23), pulse(6.0 * a + c.x));
    float w = px() * 1.46;
    col = mix(col, shell * (1.0 - 0.76 * relief * smoothstep(-0.078, 0.0, petal)), aa(petal, w));
    col += vec3(0.93, 0.74, 0.34) * (bell(191.0 * (petal - 0.013)) + 0.63 * bell(130.0 * (d + 0.033)) + 0.086 * bell(48.0 * ink));
    col += vec3(1.0, 0.59, 0.11) * (0.72 * bell(29.0 * length(q)) + 0.87 * bell(128.0 * (length(q) - 0.078 - 0.027 * f)));
    return mix(col, vec3(0.96, 0.74, 0.48) * (0.71 + 2.38 * clip), smoothstep(-w, w, clip)) * (1.0 - 0.73 * bell(192.0 * d));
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
