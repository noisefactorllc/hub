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

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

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

float janusCut(float id, float side, float wave, float zig, float profile) {
    float band = clamp(0.5 + (id * side - wave) / 6.19, 0.0, 1.0);
    return id + mix(zig, profile, band);
}

vec3 pattern(vec2 p, float t) {
    float w = px() * 2.25;
    float yLine = 1.86 * p.y - 0.091 * travelAmount() * sin(2.0 * t + 2.13 * p.x);
    float y = cell(yLine);
    float row = floor(yLine + 0.5);
    float side = 1.0 - 4.0 * fract(0.5 * row);
    float travel = travelAmount() * 0.42 * sin(t + 1.27 * row);
    float u = side * (p.x * 2.91 - travel);
    float nearest = floor(u + 0.5);
    float wave = travelAmount() * (0.77 * sin(2.0 * t - 0.87 * row) + 0.43 * cos(t + 0.55 * row)) - travel;
    float tempo = 3.0 * t + 1.37 * row + 0.94 * sin(t + row);
    float lipY = y + 0.169 + 0.021 * travelAmount() * sin(tempo);
    float bridge = clamp(min((0.152 - y) * 5.28, (y + 0.126) * 14.2), 0.0, 1.0);
    float nose = (0.136 + 0.147 * shape) * bridge;
    float lips = 0.074 * bell(52.0 * (lipY - 0.022)) + 0.069 * bell(51.0 * (lipY + 0.023));
    float jaw = 0.111 * bell(15.2 * (y + 0.311)) - 0.127 * smoothstep(0.319, 0.444, -y);
    float forehead = 0.054 * bell(19.0 * (y - 0.198)) - 0.15 * smoothstep(0.244, 0.481, y);
    float profile = nose + lips + jaw + forehead;
    float zig = (0.141 + 0.071 * shape + 0.042 * travelAmount() * cos(tempo)) * (1.0 - 4.0 * abs(y));
    float border = janusCut(nearest, side, wave, zig, profile);
    float tileId = nearest - 1.0 + step(border, u);
    float leftCut = janusCut(tileId, side, wave, zig, profile);
    float rightCut = janusCut(tileId + 1.0, side, wave, zig, profile);
    float g = clamp(0.5 + ((tileId + 0.5) * side - wave) / 6.19, 0.0, 1.0);
    float x = u - tileId;
    float edge = min(min(u - leftCut, rightCut - u), 0.5 - abs(y));
    float parity = 2.0 * fract(0.5 * (tileId + row));
    vec3 ink = vec3(0.031, 0.062, 0.138);
    vec3 bone = vec3(0.99, 0.872, 0.679);
    vec3 gold = vec3(0.967, 0.598, 0.154);
    vec3 jade = vec3(0.067, 0.406, 0.423);
    vec3 base = mix(ink, bone, parity);
    vec3 counter = mix(bone, ink, parity);
    vec3 col = mix(base, mix(jade, bone, parity), g * 0.87);
    float curls = cell(8.1 * length(vec2(x - 0.125, 1.29 * (y - 0.146))) + angleOf(vec2(x - 0.125, y - 0.146)) / TAU + 0.31 * travelAmount() * sin(tempo));
    float hair = mix(leftCut - tileId - 0.044, 0.334 + 0.044 * cos(7.8 * y + travelAmount() * 0.46 * cos(tempo)), g);
    vec3 locks = ink + gold * (0.17 + 0.61 * bell(curls * 7.0));
    col = mix(col, locks, aa(x - hair, w));
    float bridgeArc = abs(x - 0.55) + 0.075 * travelAmount() * sin(tempo + 3.3 * y);
    float angle = y - 0.49 * bridgeArc + g * (1.71 * bridgeArc * bridgeArc - 0.54 * y * y);
    float fan = abs(cell(5.41 * angle + 2.11 * x));
    float luster = pulse(31.0 * x + 4.2 * y + 0.72 * travelAmount() * sin(tempo - y));
    float rib = aa(fan - 0.053, w * 5.41) * smoothstep(0.022, 0.081, edge);
    col = mix(col, counter, rib * (0.53 + 0.41 * g));
    col += gold * g * (0.08 + 0.39 * luster) * bell(6.7 * (fan - 0.16));
    col *= 1.0 - 0.57 * relief * bell(21.0 * edge);
    col += bone * relief * 0.28 * bell((edge - 0.037) * 67.0);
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
