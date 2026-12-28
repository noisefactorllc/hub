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

float sectionAt(float x) {
    float v = clamp(x / 6.24 + 0.5, 0.0, 1.0);
    return mix(v, smoothstep(0.0, 1.0, v), 0.146);
}

float beetleEdge(vec2 pos, vec2 id, vec2 normal, float wave) {
    vec2 midpoint = id + 0.5 * normal;
    vec2 delta = pos - midpoint;
    vec2 tangent = vec2(-normal.y, normal.x);
    float k = dot(delta, tangent);
    float cap = 1.0 - smoothstep(0.127, 0.277, abs(k));
    float span = sectionAt(midpoint.x + wave);
    float shoulder = 0.116 * cos(20.0 * k) * normal.y;
    float side = normal.x * (0.09 * sin(17.0 * delta.y) - 0.026 * cos(28.0 * delta.y));
    float offset = mix(side, shoulder, abs(normal.y) * 1.1547);
    return cap * span * offset - dot(delta, normal);
}

vec3 pattern(vec2 p, float t) {
    vec2 plane = p * 2.57;
    float w = px() * 2.61;
    vec2 v = hexCell(plane);
    vec2 id = plane - v;
    float wave = travelAmount() * (1.08 * sin(t - 0.39 + 0.55 * cos(2.0 * t)) + 0.146 * sin(3.0 * t + 1.75));
    vec2 owner = id;
    float rim = 1.0;
    for (int i = 0; i < 6; i++) {
        vec2 n = rot(vec2(1.0, 0.0), float(i) * PI / 3.0);
        float d = beetleEdge(plane, id, n, wave);
        rim = min(rim, abs(d));
        if (d < 0.0) { owner = id + n; }
    }
    vec2 localUV = plane - owner;
    float axis = floor(owner.x * 2.0 + 0.51);
    float band = 0.5 * axis + wave;
    float growth = sectionAt(band);
    float hatch = smoothstep(0.25, 1.0, growth);
    float cycle = 2.0 * t - 0.94 * axis + 1.16 * sin(t - 2.45 * owner.y);
    float openAngle = (0.048 + 0.302 * shape + 0.299 * travelAmount() * pulse(cycle)) * hatch;
    float size = max(0.12, min(1.0, 1.278 * growth));
    vec2 facetUV = rot(localUV / size, openAngle);
    float stroke = w / size;
    float field = hexRadius(localUV);
    float tone = fract(axis / 3.0 + 0.05);
    vec3 gold = vec3(0.989, 0.67, 0.217);
    vec3 cream = vec3(1.0, 0.922, 0.653);
    vec3 ink = vec3(0.036, 0.088, 0.145);
    vec3 blue = vec3(0.106, 0.602, 0.631);
    float facet = floor(angleOf(localUV) * 3.0 / PI + 0.5);
    vec3 wax = mix(vec3(0.897, 0.352, 0.092), cream, tone);
    wax *= 0.932 + 0.2 * relief * cos(facet * PI / 3.0 - 1.9 + 0.89 * travelAmount() * sin(cycle));
    wax *= 1.0 - 0.29 * relief * smoothstep(0.349, 0.47, field);
    float growR = 0.616 * growth;
    float reach = field - growR - 0.07 * growth * growth * cos(3.0 * angleOf(localUV));
    // Staggered courses of enamel fold across the facets of the wax.
    float r = length(facetUV);
    float a = angleOf(facetUV);
    float ridge = hexRadius(facetUV);
    float flute = 0.046 * sin(6.0 * a + 3.41 * ridge + 2.1 * openAngle) * hatch;
    float seam = 8.7 * (ridge + flute * smoothstep(0.0, 0.27, r));
    float course = floor(seam);
    float lip = fract(seam);
    float slot = cell(12.0 * a / TAU + 0.5 * course + 0.27 * lip);
    float gap = min(min(lip, 1.0 - lip), abs(slot) * 1.62);
    float polish = (0.5 + 0.5 * cos(6.0 * a - 5.13 * ridge - 4.0 * openAngle)) * lip;
    vec3 enamel = mix(blue * 0.42, mix(gold, cream, polish), smoothstep(0.31, 0.76, polish + 0.27 * cos(course * 1.41)));
    enamel += relief * cream * (0.37 + polish) * bell(9.8 * (lip - 0.72));
    vec3 col = mix(ink, enamel, aa(0.094 - gap, stroke * 6.7));
    col = mix(col, gold, aa(ridge - 0.092, stroke));
    col = mix(col, ink, aa(abs(ridge - 0.071) - 0.011, stroke));
    col = mix(wax, col, aa(reach, w) * smoothstep(0.0, 0.02, growR));
    col *= 1.0 - 0.53 * relief * bell(32.0 * rim);
    col = mix(col, cream, aa(abs(rim - 0.043) - 0.008, w));
    return mix(col, ink, aa(rim - 0.014, w));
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
