#version 300 es
precision highp float;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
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

vec2 rot(vec2 v, float a) {
    return cos(a) * v + sin(a) * vec2(-v.y, v.x);
}

float angleOf(vec2 v) {
    return atan(v.y, v.x + 0.000001);
}

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float segment(vec2 v, vec2 a, vec2 b) {
    vec2 axis = b - a;
    float h = clamp(dot(v - a, axis) / max(0.000001, dot(axis, axis)), 0.0, 1.0);
    return length(v - a - h * axis);
}

vec2 fold(vec2 v, float count) {
    float a = cell(angleOf(v) * count / TAU) * TAU / count;
    return length(v) * vec2(cos(a), abs(sin(a)));
}

float bell(float x) {
    return 1.0 / (1.0 + x * x);
}

float pulse(float t) {
    return 0.5 + 0.5 * cos(t);
}

float ridge(float x) {
    float v = max(0.0, x);
    float v2 = v * v;
    return v2 * v2 * v2;
}

vec3 pigment(float tint) {
    vec3 dye = vec3(0.5) + 0.5 * cos(TAU * (vec3(hue + tint) + vec3(0.0, 0.67, 0.33)));
    return dye * dye + vec3(0.016, 0.008, 0.028);
}

// Pixel footprint controls the core. The wider optical halo stays in field units.
vec3 neon(float d, float width, float tint) {
    float span = max(width, 0.55 * fwidth(d));
    float core = bell(d / span) * (width / span);
    float halo = bell(d / (span + 4.0 * width)) * (width / span);
    return pigment(tint) * (1.95 * core + 0.55 * glow * halo) + vec3(0.55 * core * core);
}

// Signed profile of a rounded band with a moving reflection and two cut edges.
vec3 enamel(float d, float width, float tint, float light) {
    float v = d / width;
    float aa = max(fwidth(v), 0.001);
    float cover = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, abs(v));
    float sheen = ridge(cos(3.6 * v + light)) + 0.22 * ridge(cos(11.0 * v - light));
    vec3 metal = pigment(tint + 0.1 * v) * (0.14 + 0.96 * sheen);
    return cover * (metal + vec3(0.34 * sheen * sheen)) + 0.64 * neon(abs(d) - width, width * 0.065, tint + 0.14);
}

// Smooth lattice field. Integer corner products stay inside exact float range.
float grit(vec2 p) {
    vec2 base = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    vec4 u = vec4(base.x) + vec4(0.0, 1.0, 0.0, 1.0);
    vec4 v = vec4(base.y) + vec4(0.0, 0.0, 1.0, 1.0);
    u -= 251.0 * floor(u / 251.0);
    v -= 241.0 * floor(v / 241.0);
    vec4 z = (u + vec4(57.0)) * (v + vec4(83.0)) + u * u + v * v;
    z -= 257.0 * floor(z / 257.0);
    z = fract(z * z / 263.0);
    return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

float relief(vec2 p) {
    vec2 q = vec2(1.69 * p.x - 1.34 * p.y, 1.34 * p.x + 1.69 * p.y);
    return 0.56 * grit(p) + 0.29 * grit(q) + 0.15 * grit(5.17 * p);
}

void main() {
    vec3 proj = projectPlane((gl_FragCoord.xy - 0.5 * resolution) / resolution.y);
    vec2 delta = (2.0 * gl_FragCoord.xy - resolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * resolution.y; }
    vec2 p = delta / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    float outer = angleOf(p);
    float sun = length(p);
    float petals = cell(sun * 4.5 + 0.22 * sin(13.0 * outer + 4.0 * t) - 3.0 * t / TAU);
    float cloud = ridge(sin(8.0 * outer - 2.0 * t + 1.8 * sin(7.0 * sun - 3.0 * t)));
    col = pigment(0.705) * (0.23 + 0.58 * cloud + 0.4 * bell(11.0 * petals)) * bell(3.1 * (sun - 0.92));
    // The far vault refracts the central light through successive layers of vapour.
    float radial = length(p);
    float bearing = angleOf(p);
    float spiralFlow = 1.31 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    vec2 sootUV = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2(-p.y, p.x));
    float soot = relief(sootUV);
    float patina = relief(4.86 * sootUV + vec2(1.29 * soot));
    float fume = bell(13.5 * (soot + 0.26 * patina - 0.71));
    float beam = ridge(cos(7.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    vec3 bronze = mix(pigment(0.175), vec3(1.0, 0.95, 0.66), 0.18);
    vec3 indigo = mix(pigment(0.594), vec3(0.86, 0.91, 1.0), 0.083);
    float descent = bell(1.79 * (radial - 1.123));
    vec3 vault = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.11 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    // Backlit stained glass. Lead seams and irregular inclusions frame the mechanism.
    vec2 lancet = rot(p, 0.111 * cos(t)) * vec2(2.31, 1.63);
    float grid = min(abs(cell(lancet.x + lancet.y)), abs(cell(lancet.x - lancet.y)));
    float glassSeed = grit(floor(vec2(lancet.x + lancet.y, lancet.x - lancet.y) + vec2(0.5)));
    float vitreous = relief(lancet * 7.8 + vec2(0.33 * sin(2.0 * t), 0.27 * cos(t)));
    vec3 windowColor = pigment(0.443 + 0.39 * glassSeed) * (0.131 + 0.73 * vitreous) * (0.19 + 0.94 * beam);
    windowColor += bronze * (0.079 + glassSeed * 0.19) * bell(37.31 * (grid - 0.061));
    col = mix(col, windowColor * smoothstep(0.014, 0.041, grid), smoothstep(0.74, 1.26, radial) * 0.86);
    // Unproject each level about a common axle.
    float tilt = 0.566 * sin(t + 0.37);
    float yaw = 0.264 * cos(2.0 * t);
    vec2 inclination = vec2(sin(tilt),sin(yaw));
    float denom = max(0.51,1.0 + dot(inclination,p) * 0.41);
    vec2 plate = p / (denom * vec2(cos(tilt),cos(yaw)));
    vec2 axis = (inclination + 0.41 * p) / denom;
    vec2 well = plate + 0.17 * axis;
    for (int ringIndex = 0; ringIndex < 3; ringIndex++) {
        float rank = float(ringIndex);
        vec2 ringUV = well + 0.067 * axis * rank;
        float theta = angleOf(ringUV);
        float rotor = theta + 0.36 * cos(3.14159 * rank) * sin(t - 1.71 * rank) + 1.88 * rank;
        float steps = 21.0 + 3.0 * rank;
        float run = cell(rotor * steps / TAU);
        float arc = length(ringUV) - 1.07 - rank * 0.213 - 0.067 * sin(6.0 * theta + rank - 3.0 * t);
        float groove = abs(arc) - (0.043 + 0.027 * pulse(t + rank));
        float panel = max(groove, abs(run) - 0.487);
        float metalGlow = ridge(cos(rotor * 5.0 + 21.0 * arc + 0.671 * patina));
        float filigree = bell(11.0 * cell(run * 4.0 + 0.53 * cos(63.2 * arc)));
        vec3 metal = bronze * (0.039 + 0.61 * metalGlow + 0.17 * filigree) * (0.46 + patina);
        metal += indigo * bell(131.0 * (groove + 0.024)) * (0.48 + 0.55 * beam);
        metal += bronze * (1.61 + 0.16) * bell(119.0 * length(vec2(arc, run * 0.37))) * (0.16 + metalGlow);
        float crown = sqrt(max(0.0,1.0 - 201.0 * arc * arc));
        float shoulder = bell(12.0 * (11.0 * arc - crown * cos(theta - t)));
        metal *= 0.33 + 0.79 * crown;
        metal += shoulder * bronze * (0.43 + metalGlow);
        col = mix(col, metal, (1.0 - smoothstep(-0.015, 0.001, panel)));
        col += bronze * bell(133.0 * panel) * (0.143 + 0.66 * metalGlow);
    }
    float turn = 0.57 * 0.24 + 0.074 * sin(t) + 0.041 * sin(3.0 * t);
    vec2 orbit = rot(plate,turn);
    float beat = -0.087 * sin(2.0 * t) + 0.68 * 0.24;
    float breath = 0.049 * sin(4.0 * t) + 0.108 * 0.18;
    // Turns of the small gears run against the sweep of the long arms.
    vec2 axle = vec2(1.237 + 0.13 * cos(3.0 * t), 0.0);
    vec2 gearUV = fold(rot(plate + 0.044 * axis,beat),6.0) - axle;
    vec2 gearBack = fold(rot(well,beat),6.0) - axle;
    float gearR = length(gearUV);
    float gearA = angleOf(gearUV);
    float cog = smoothstep(-0.34, 0.24, cos(16.0 * gearA + 9.0 * t));
    float tooth = max(gearR - 0.216 - 0.039 * cog, 0.152 - gearR);
    float beamSpoke = max(abs(cell(6.0 * gearA / TAU + 3.0 * t / TAU)) - 0.061, gearR - 0.18);
    float gearEdge = min(gearR - 0.061, min(tooth, beamSpoke));
    float brass = ridge(cos(3.1 * gearUV.x + 9.61 * gearUV.y - t));
    vec3 gear = bronze * (0.087 + 0.34 * vitreous + 0.721 * brass) + indigo * bell(153.1 * gearEdge);
    float deepR = length(gearBack);
    float toothBack = smoothstep(-0.34,0.24,cos(16.0 * angleOf(gearBack) + 9.0 * t));
    float sideD = max(min(gearR - 0.039 * cog,deepR - 0.039 * toothBack) - 0.216,0.152 - max(gearR,deepR));
    float cutZ = clamp(abs(tooth) / max(0.001,abs(gearR - deepR)),0.0,1.0);
    vec3 gearSide = bronze * (0.14 + 0.13 * toothBack + 0.62 * brass) * (1.0 - 0.69 * cutZ);
    col = mix(col,gearSide,1.0 - smoothstep(-0.007,0.004,sideD));
    gear += bronze * 0.81 * bell(51.0 * length(gearUV - vec2(0.016,0.026)));
    col = mix(col, gear, 1.0 - smoothstep(-0.011, 0.004, gearEdge));
    // Fan a pleated aperture through the clockwork. The curved
    // seams are shared by the enamel and the fibre caustics.
    float radius = length(orbit);
    float bearingRing = angleOf(orbit);
    float torsion = 0.42 * sin(2.0 * t - 3.8 * radius) + 0.18 * cos(bearingRing * 3.0 - t);
    float arc = 12.0 * (bearingRing + torsion + 1.14 * radius);
    float rib = abs(cell(arc / TAU));
    float depth = 0.17 * sin(arc) + 0.031 * cos(3.0 * arc + 1.2);
    float outerLip = 0.823 + 0.09 * sin(5.0 * bearingRing + t) + 0.083 * depth + 0.11 * breath;
    float innerLip = 0.419 + 0.112 * rib + 0.052 * cos(3.0 * bearingRing - t);
    float shell = max(radius - outerLip, innerLip - radius);
    float split = 0.041 * (1.0 + cos(2.0 * t - 6.7 * radius));
    float cut = max(shell, (split - rib) * 0.21);
    float flute = ridge(cos(6.0 * arc + 18.0 * radius));
    float light = 0.5 + 0.5 * cos(arc - 0.86 + depth);
    float fire = ridge(cos(33.0 * radius + 2.1 * depth - 2.0 * t + 2.0 * bearingRing));
    vec3 skin = bronze * (0.081 + 0.67 * light + 0.31 * flute) * (0.37 + patina);
    skin += pigment(0.23 + depth) * (0.071 + 0.82 * fire + 1.31 * flute * light);
    skin *= 0.41 + 0.59 * smoothstep(0.0, 0.13, -shell);
    col = mix(col, skin, 1.0 - smoothstep(-0.005, 0.003, cut));
    col += enamel(cut, 0.006, 0.091, arc + 2.0 * t);
    vec2 thorn = fold(rot(plate,beat),24.0);
    float bud = length(thorn - vec2(0.482 + 0.038 * sin(12.0 * outer + 5.0 * t), 0.0));
    col += neon(bud - 0.038, 0.005, 0.09);
    col *= smoothstep(0.268, 0.322, sun);
    col += enamel(length(p) - 0.349 - breath * 0.25, 0.038, 0.24, 8.0 * angleOf(p) + t);
    col += neon(segment(thorn, vec2(0.328, 0.0), vec2(0.578, 0.052)), 0.006, 0.11);
    // A glass oculus reveals a luminous spiral beneath the innermost blades.
    float globeR = radial / (0.255 + 0.14 * breath);
    float dome = sqrt(max(0.0, 1.0 - globeR * globeR));
    float spiral = 4.0 * bearing + 15.16 * dome - 5.0 * t + 3.04 * soot;
    float spiralLight = ridge(cos(spiral)) * (0.41 + 0.61 * patina);
    vec3 gem = indigo * (0.34 + 1.26 * spiralLight + 0.71 * dome);
    gem += bronze * (0.37 + 0.86 * beam) * bell(16.4 * (globeR - 0.83));
    vec2 look = p - vec2(0.063 * sin(2.0 * t + 0.37 * cos(5.0 * t)), 0.044 * cos(3.0 * t));
    float pupilCore = length(look * vec2(1.46, 0.79));
    float striae = ridge(cos(27.0 * angleOf(look) + 13.7 * pupilCore + 2.0 * t));
    gem += bronze * (0.29 + 2.13 * striae) * bell(37.4 * (pupilCore - 0.113));
    gem *= smoothstep(0.041 + 0.043 * 0.18, 0.091 + 0.043 * 0.18, pupilCore);
    gem += vec3(2.46 * bell(44.6 * length(p - vec2(-0.047, 0.083))));
    col += gem * (1.0 - smoothstep(0.961, 1.0, globeR));
    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
