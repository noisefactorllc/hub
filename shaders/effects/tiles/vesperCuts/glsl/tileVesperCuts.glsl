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

float aa(float dist, float width) {
    float w = max(0.000001, width);
    return 1.0 - smoothstep(-w, w, dist);
}

// A zero motion setting holds the default animation at the selected phase.
float travelAmount() {
    if (motion == 0.0) { return 0.72; }
    return motion;
}

float vesperBand(float column, float spread) {
    float r = column / spread;
    float density = exp(-0.5 * r * r);
    float ramp = clamp((0.714 - density) / 0.579, 0.0, 1.0);
    return mix(ramp, ramp * ramp * (3.0 - 2.0 * ramp), 0.27);
}

vec3 pattern(vec2 p, float t) {
    vec2 localPoint = rot(p, 0.049);
    float bend = 0.391 + 0.173 * travelAmount() * sin(t - 0.58 * localPoint.y);
    float centre = -0.182 + 0.173 * travelAmount() * cos(2.0 * t + 1.21 * localPoint.y);
    float hyperX = 0.569 * (localPoint.x - centre) + sinh(bend);
    float hyperY = sinh(0.81 * localPoint.y);
    float hyperZ = sqrt(1.0 + hyperX * hyperX + hyperY * hyperY);
    float normalArc = asinh(cosh(bend) * hyperX - sinh(bend) * hyperZ);
    float alongArc = asinh(hyperY / cosh(normalArc));
    vec2 plane = vec2(2.71 * normalArc, 2.67 * alongArc);
    float x = abs(cell(plane.x));
    float b = 0.5 - x;
    float wing = floor(plane.x * 2.0) * 0.5 + 0.25;
    float spread = 0.789 + 0.069 * travelAmount() * cos(2.0 * t);
    float stage = vesperBand(wing, spread);
    float birdStage = vesperBand(floor(plane.x + 0.5), spread);
    float batStage = vesperBand(floor(plane.x) + 0.5, spread);
    float feathers = 1.0 - birdStage;
    float membrane = batStage;
    float w = 0.54 * max(fwidth(plane.x), fwidth(plane.y));
    float stroke = 0.077 * sin(2.0 * t + 1.41 * plane.x);
    float lift = travelAmount() * (stroke * sin(TAU * x) + 0.151 * cos(t + 0.57 * plane.x));
    float y = plane.y - lift;
    float head = 0.175 * bell(15.0 * x) + 0.126 * max(0.0, 1.0 - x * 23.0);
    float sweep = 0.251 * smoothstep(0.071, 0.39, x) - 0.181 * smoothstep(0.39, 0.5, x);
    float birdTop = 0.113 + head + sweep;
    float tail = 0.239 * bell(x * 17.0) + 0.149 * bell((x - 0.045) * 67.0);
    float birdBottom = -0.133 - tail + 0.204 * smoothstep(0.21, 0.5, x) - 0.055 * pow(pulse(TAU * x * 7.0), 3.0);
    float ears = max(0.0, 1.0 - abs(b - 0.059) * 27.0);
    float batTop = 0.179 + 0.072 * smoothstep(0.0, 0.124, b) - 0.221 * ears;
    batTop += -0.283 * smoothstep(0.12, 0.307, b) + 0.445 * smoothstep(0.303, 0.5, b);
    float scallop = abs(cell((b - 0.021) * 6.53)) * 2.0;
    float web = (0.127 + 0.139 * shape) * (1.0 - sqrt(max(0.0, 1.0 - scallop * scallop)));
    float batBottom = 0.068 - 0.389 * smoothstep(0.0, 0.151, b) - 0.136 * smoothstep(0.301, 0.5, b) + web;
    float endLock = smoothstep(0.0, 0.048, min(x, b));
    float hi = mix(birdTop, batTop, stage * endLock);
    float lo = min(hi - 0.043, mix(birdBottom, batBottom, stage * endLock));
    float middle = 0.5 * (lo + hi);
    float avian = cell(y - middle) + middle;
    float nocturne = cell(y - middle - 0.5) + middle + 0.5;
    float edge = (hi - lo) * 0.5 - abs(avian - middle);
    vec3 ink = vec3(0.034, 0.031, 0.087);
    vec3 gold = vec3(0.995, 0.686, 0.229);
    vec3 ivory = vec3(0.978, 0.879, 0.663);
    vec3 teal = vec3(0.086, 0.29, 0.342);
    vec3 coral = vec3(0.946, 0.243, 0.125);
    vec3 bird = mix(ivory, gold, 0.81 * smoothstep(0.14, 0.91, birdStage));
    float distanceToTip = hi - avian;
    float plume = abs(cell((x - 0.38 * avian) * 8.2)) * 0.122;
    float fan = clamp((avian - lo) / max(hi - lo, 0.025), 0.0, 1.0);
    float goldLine = abs(fan - 0.17) * max(hi - lo, 0.025);
    bird = mix(bird, mix(teal, ivory, birdStage), aa(goldLine - 0.011, w) * smoothstep(0.057, 0.123, x));
    bird *= 0.77 + 0.19 * fan + 0.12 * bell(plume * 32.0);
    float wingMask = max(0.073 - x, 0.067 - distanceToTip);
    float plumeCut = max(wingMask, plume - 0.019);
    bird = mix(bird, mix(teal, coral, birdStage), aa(plumeCut + 0.012 * (1.0 - feathers), w));
    float mantle = max(0.076 - x, abs(distanceToTip - 0.041) - 0.013);
    bird = mix(bird, coral, aa(mantle + 0.036 * (1.0 - feathers), w));
    float keel = x - 0.12 * (0.47 - avian);
    float feather = abs(cell(9.0 * avian - 2.7 * x)) * 0.111;
    bird = mix(bird, teal, aa(keel - 0.026 * feathers, w) * feathers);
    bird += gold * feathers * aa(abs(keel) - 0.009, w) * (0.16 + 0.51 * bell(71.0 * feather));
    bird += ivory * 0.21 * relief * feathers * bell((edge - 0.038) * 47.0);
    vec3 bat = ink + vec3(0.156, 0.048, 0.136) * membrane;
    float stretch = 1.0 - hi + lo;
    float wingV = clamp((nocturne - hi) / max(0.035, stretch), 0.0, 1.0);
    float lining = abs(wingV - 0.875) * stretch;
    vec3 filigree = mix(vec3(0.059, 0.38, 0.46), vec3(0.92, 0.41, 0.112), membrane);
    bat = mix(bat, filigree, aa(lining - 0.012, w) * smoothstep(0.047, 0.112, b));
    float crest = abs(nocturne - hi - 0.069);
    float outline = max(0.093 - b, crest - 0.017);
    bat = mix(bat, mix(teal, gold, membrane), aa(outline + 0.012 * (1.0 - membrane), w));
    float ray = abs(cell((b - 0.24) * 7.62 / (0.72 + wingV))) * 0.148;
    float vein = max(max(0.091 - b, ray - 0.018), 0.093 - (nocturne - hi));
    bat += filigree * 0.46 * relief * bell(ray * 31.0) * smoothstep(0.078, 0.139, b);
    bat = mix(bat, filigree, aa(vein + 0.009 * (1.0 - membrane), w));
    float fanRib = abs(cell(6.0 * wingV + 2.1 * b)) * stretch / 6.0;
    bat += gold * membrane * bell(b * 7.3) * aa(fanRib - 0.009, w);
    bat += gold * relief * membrane * 0.41 * bell((edge + 0.034) * 64.0);
    // The same contour encloses both flocks, even at the steep wing tips.
    float localWidth = max(w, 0.5 * fwidth(edge));
    vec3 col = mix(bat, bird, aa(-edge, localWidth));
    return mix(col, ink, aa(abs(edge) - 0.007, localWidth) * min(1.0, 0.014 / localWidth));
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
