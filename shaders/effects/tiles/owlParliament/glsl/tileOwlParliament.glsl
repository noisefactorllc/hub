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

float owlVertex(float id, float t) {
    return 0.5 * id + 0.076 * travelAmount() * cos(PI * id / 3.0 - 2.0 * t);
}

float owlBand(float center, float front) {
    float ramp = 9.0 - 36.0 * abs(cell((center - 9.0) / 36.0));
    return clamp(0.493 + 0.102 * (ramp - front), 0.0, 1.0);
}

vec3 pattern(vec2 p, float t) {
    vec2 plane = p * vec2(1.847, 2.131);
    float w = px() * 2.131;
    float front = 1.081 * travelAmount() * sin(t + 0.49 + 0.45 * sin(2.0 * t));

    // The half-period identifies a single edge between two opposite triangles.
    float nearID = floor(2.0 * plane.x + 0.5);
    float halfID = nearID - 1.0 + step(owlVertex(nearID, t), plane.x);
    float left = owlVertex(halfID, t);
    float right = owlVertex(halfID + 1.0, t);
    float edgeID = halfID + 0.5;
    float rank = owlBand(edgeID, front);
    float side = 2.0 * fract(halfID * 0.5);
    float z = (plane.x - left) / (right - left);
    float u = mix(z, 1.0 - z, side);
    float peak = smoothstep(0.281, 0.889, rank);
    float flare = (0.096 + 0.054 * travelAmount() * cos(2.0 * t + PI * edgeID)) * peak;
    float baseBend = flare * sin(TAU * u);
    float y = plane.y + baseBend;
    float row = floor(y + 0.5);
    float v = y - row;
    float zig = smoothstep(0.0, 0.251, rank) * (1.0 - smoothstep(0.326, 0.644, rank));
    float fold = smoothstep(0.261, 0.854, rank);
    float elbow = max(0.0, 1.0 - abs(abs(v) - 0.213) * 4.691) * sign(v);
    float rhythm = PI * row + 2.0 * t + PI * edgeID;
    float cut = 0.5 + v + 0.199 * zig * elbow;
    cut += fold * ((0.117 + 0.031 * travelAmount() * cos(rhythm)) * sin(TAU * v) - 0.037 * sin(2.0 * TAU * v) * (1.0 - 4.0 * v * v));
    float inverted = step(cut, u);
    float dir = 1.0 - 2.0 * inverted;
    float center = 0.5 * (halfID + abs(side - inverted));
    float edge = min(0.5 - abs(v), 0.461 * abs(u - cut));
    float stage = owlBand(2.0 * center, front);
    float growth = smoothstep(0.029, 0.416, stage);
    float late = stage - 0.047 * inverted;
    float twin = smoothstep(0.263, 0.719, late);
    float opening = smoothstep(0.457, 0.849, late);
    float plume = smoothstep(0.593, 0.904, late);
    float cycle = 2.0 * t - PI * (row + center) + 1.31 * cos(t - 1.82 * row + 0.83 * center);
    float lift = 0.027 * plume * travelAmount() * sin(cycle);
    vec2 local = vec2((u - inverted) * 0.5 * (1.0 - 2.0 * side), dir * (v - baseBend * 0.84));
    vec2 q = vec2(abs(local.x), (local.y + lift) * 0.861);

    vec3 ink = vec3(0.077, 0.048, 0.112);
    vec3 ochre = vec3(0.966, 0.53, 0.091);
    vec3 bone = vec3(1.0, 0.913, 0.716);
    vec3 col = mix(vec3(0.217, 0.128, 0.226), vec3(0.922, 0.556, 0.143), inverted);
    float liner = abs(edge - 0.071 * growth) - 0.011;
    col = mix(col, mix(bone, ink, inverted), aa(liner, w) * growth * (1.0 - 0.947 * plume));
    float vane = abs(cell(q.y * 5.7 - 2.143 * q.x + 0.091 * travelAmount() * sin(cycle)));
    float scallop = cell(5.47 * q.y + 1.31 * cell(8.14 * q.x) * cell(8.14 * q.x));
    float wing = q.x - 0.181 - 0.414 * q.y + 0.031 * travelAmount() * sin(cycle + q.y * 6.1);
    col += bone * 0.323 * plume * mix(bell(8.91 * scallop), bell(6.67 * vane), smoothstep(-w, w, wing));
    col = mix(col, ink, aa(abs(wing) + 0.013 - 0.027 * plume, w));
    col = mix(col, ochre, aa(abs(wing - 0.071) + 0.017 - 0.031 * plume, w));

    // A lozenge opens into a fan of alternating engraved vanes.
    float span = 0.116 + shape * 0.066 + 0.026 * travelAmount() * sin(cycle);
    float arch = abs(q.y - 0.103 + 0.86 * q.x * q.x);
    float facet = mix(0.87 * q.x + arch, max(0.51 * q.x + arch, q.x * 0.74), twin);
    float quill = q.x * (3.7 + 8.1 * plume) + 2.13 * arch + 0.27 * sin(cycle + q.x * 5.1) * travelAmount();
    float notch = abs(cell(quill));
    float incision = facet - span * growth * (1.0 + 0.63 * twin) + 0.057 * opening * notch;
    float band = aa(incision + 0.014, w) * growth;
    float glint = bell(21.0 * (arch - 0.23 * q.x)) * (1.0 - notch);
    vec3 foil = mix(ink, ochre, 0.22 + 0.62 * bell(7.1 * notch));
    foil += bone * (0.43 * glint + 0.33 * bell(9.5 * cell(8.7 * facet)));
    col = mix(col, foil, band);
    col = mix(col, bone, aa(abs(incision) - 0.009, w) * growth);
    col += bone * relief * 0.247 * bell((edge - 0.034) * 67.1);
    col *= 1.0 - relief * 0.613 * bell(21.7 * edge);
    return mix(col, ink, aa(edge - 0.011, w));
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
