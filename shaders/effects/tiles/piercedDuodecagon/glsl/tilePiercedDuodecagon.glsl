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

vec2 hexCell(vec2 point) {
    vec2 period = vec2(1.0, 1.73205081);
    vec2 a = wrap2(point / period) * period;
    vec2 b = wrap2(point / period - vec2(0.5)) * period;
    return mix(a, b, step(dot(b, b), dot(a, a)));
}

float hexRadius(vec2 point) {
    vec2 v = abs(point);
    return max(v.x, dot(v, vec2(0.5, 0.8660254)));
}

vec3 pattern(vec2 p, float t) {
    vec2 g = p * 1.277;
    vec2 q = hexCell(g);
    vec2 id = g - q;
    float w = px() * 1.277;
    float phi = 2.0 * t - 2.0943951 * (id.x + id.y / 1.7320508) + 1.38 * sin(t - length(id) * 1.35);
    float r = length(q);
    float a = angleOf(q);
    float gate = hexRadius(q);
    float pitch = 0.137 * travelAmount() * sin(phi + 9.4 * r);
    float edge = 0.5 - gate;
    float breath = travelAmount() * cos(t - dot(id, vec2(1.71, 1.37)));
    float opening = (0.021 + 0.056 * shape) * (1.0 + 0.43 * breath);
    float leafA = abs(r * sin(6.0 * (a + pitch))) * 0.77;
    float leafB = abs(r * sin(6.0 * (a - pitch)));
    float slit = min(max(leafA - opening, r - 0.44), max(leafB - 0.031, 0.237 - r));
    float star = r - 0.161 - 0.035 * breath - 0.057 * cos(12.0 * a + pitch * 14.0);
    float rail = min(abs(gate - 0.458), abs(r - 0.264));
    float d = max(max(min(star, slit), 0.018 - rail), 0.009 - edge);
    vec2 spoke = rot(q, -floor(a * 6.0 / TAU + 0.5) * PI / 3.0);
    float bead = abs(edge - 0.031) + 0.481 * abs(abs(spoke.y) - 0.136) - 0.027;
    d = min(d, bead);
    vec3 brass = vec3(0.541, 0.302, 0.123);
    vec3 glow = vec3(1.0, 0.692, 0.259);
    float halo = bell(r * 3.65) * (0.86 + 0.37 * travelAmount() * sin(phi + r * 31.0));
    vec3 amber = vec3(0.86, 0.191, 0.038) + glow * halo * (1.27 + 1.19 * breath);
    vec3 metal = brass * (0.31 + 0.37 * pulse(12.0 * a)) + vec3(0.061, 0.013, 0.029);
    metal += relief * glow * (0.68 * bell((d - 0.007) * 143.0) + 0.39 * bell((rail - 0.007) * 111.0));
    metal *= 1.0 - relief * 0.69 * bell(95.0 * edge);
    vec3 col = mix(metal, amber, aa(d, w * 2.37));
    float cap = r - 0.111 + 0.027 * breath + 0.014 * cos(12.0 * a + 2.67 * travelAmount() * sin(phi));
    col = mix(col, vec3(0.079, 0.34, 0.361) * (0.57 + relief * 0.92 * pulse(39.0 * q.x + 27.0 * q.y + sin(phi))), aa(cap, w));
    col = mix(col, glow, aa(abs(r - 0.061 - 0.014 * travelAmount() * sin(6.0 * a + phi)) - 0.011, w));
    return col + glow * relief * (0.209 * halo + 0.41 * bell(171.0 * cap));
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
