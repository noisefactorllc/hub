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

float catBand(float center, float front) {
    float ramp = 5.0 - 20.0 * abs(cell((center - 5.0) / 20.0));
    return clamp(0.543 + 0.179 * (ramp - front), 0.0, 1.0);
}

float cheekCut(float edgeID, float y, float front, float t) {
    float stage = catBand(edgeID, front);
    float parity = 1.0 - 4.0 * fract(0.5 * floor(edgeID));
    float v = cell(y);
    float stairs = smoothstep(0.0, 0.279, stage) * (1.0 - smoothstep(0.31, 0.633, stage));
    float cheeks = smoothstep(0.296, 0.907, stage);
    float shoulder = 0.131 * clamp((0.227 - abs(v)) * 13.1, -1.0, 1.0);
    float bend = -0.104 * sin(TAU * v) + 0.024 * travelAmount() * cos(2.0 * t + PI * edgeID) * sin(2.0 * TAU * v);
    return parity * (stairs * shoulder + cheeks * bend);
}

vec3 pattern(vec2 p, float t) {
    vec2 uv = p * 2.529;
    float w = 2.529 * px();
    float front = travelAmount() * (1.32 * sin(t + 0.19 * sin(2.0 * t - 0.76 * uv.y)) + 0.217 * sin(3.0 * t + 1.221));

    // One vertical boundary owns the cut on both sides of each column.
    float boundary = floor(uv.x) + 0.5;
    float bend = cheekCut(boundary, uv.y, front, t);
    float side = uv.x - boundary - bend;
    float colID = floor(uv.x) + step(0.0, side);
    float odd = 2.0 * fract(0.5 * colID);
    float dir = 1.0 - 2.0 * odd;
    float stage = catBand(colID, front);
    float x = uv.x - colID;
    float dx = abs(x);
    float roof = smoothstep(0.0, 0.269, stage) * (1.0 - smoothstep(0.281, 0.618, stage));
    float teeth = smoothstep(0.193, 0.728, stage);
    float mask = smoothstep(0.539, 0.939, stage);
    float beat = 2.0 * t + PI * colID;
    float height = 0.151 + 0.173 * shape + 0.063 * travelAmount() * sin(beat);
    float point = max(0.0, 1.0 - 5.69 * abs(dx - 0.318));
    float crown = roof * max(0.0, 1.0 - 2.0 * dx) * 0.263;
    float cut = crown + teeth * (height * point + 0.081 * max(0.0, 1.0 - 3.27 * dx));
    float y = cell(dir * uv.y - cut) + cut;
    float row = floor(dir * uv.y - cut + 0.5);
    float seam = min(abs(side), (0.5 - abs(y - cut)) / (1.0 + 0.51 * teeth));
    vec2 q = vec2(dx, y);

    vec3 ink = vec3(0.047, 0.041, 0.092);
    vec3 ochre = vec3(0.941, 0.518, 0.149);
    vec3 indigo = vec3(0.224, 0.174, 0.353);
    vec3 blush = vec3(0.981, 0.537, 0.479);
    vec3 pearl = vec3(1.0, 0.884, 0.677);
    float shade = 2.0 * fract(row * 0.5);
    vec3 fur = mix(ochre, indigo, odd);
    vec3 back = mix(indigo, ochre, odd);
    float outcrop = 0.661 * dx + abs(y - cut) - 0.969 * teeth;
    vec3 col = mix(fur, back, shade * aa(-outcrop - w, w));
    float insert = dx + abs(y - crown);
    float split = smoothstep(0.261, 0.491, stage) * (1.0 - smoothstep(0.469, 0.679, stage));
    float diamond = insert - (0.31 + 0.051 * travelAmount() * sin(beat)) * roof;
    col = mix(col, pearl, aa(diamond, w) * smoothstep(0.0, 0.031, roof));
    col = mix(col, ink, aa(diamond + 0.091, w));
    float angular = abs(dx + 0.73 * abs(y - 0.041) - 0.294) - 0.011;
    col = mix(col, pearl, aa(angular + 0.079 * (1.0 - split), w));

    // The split lozenge grows a woven chevron. Maintain the same
    // shared outline while the slanted threads reverse between rows.
    float incline = 1.07 * dx - 1.41 * dx * dx;
    float tuft = y - incline * mask + 0.061 * sin(beat - 4.1 * y + row * 1.73) * travelAmount();
    float dart = abs(tuft + 0.051) + 0.47 * dx;
    float pleat = cell(7.3 * tuft - 2.41 * dx + 1.04 * q.y * q.y);
    float pile = bell(7.4 * pleat);
    float nap = pulse(29.3 * dx + 7.1 * abs(pleat) - 1.7 * y + 0.71 * sin(beat + row));
    float insertEdge = dart - 0.41 * mask;
    float velvet = smoothstep(0.016, 0.042, seam);
    vec3 thread = mix(back, pearl, (0.07 + 0.56 * pile) * (0.41 + 0.59 * nap));
    col = mix(col, thread, velvet * aa(insertEdge, w) * mask);
    col = mix(col, blush, velvet * aa(abs(insertEdge + 0.039) - 0.011, w) * mask);
    col *= 1.0 - velvet * relief * 0.44 * bell(21.0 * (insertEdge - 0.031));
    col += pearl * velvet * (0.097 + 0.33 * pile) * nap * teeth;
    col += pearl * relief * (0.34 * bell(71.0 * (seam - 0.038)) + 0.153 * bell(7.0 * (x - 0.211 * travelAmount() * cos(beat))));
    return mix(col, ink, aa(seam - 0.013, w));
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
