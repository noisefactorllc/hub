#version 300 es
precision highp float;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
out vec4 fragColor;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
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

// A rift lifts a pair of striated basalt ridges. The strata share a
// displacement field so the bright seams follow the rising rock.
vec3 strata(vec3 pos, float t) {
    float thrust = sin(2.0 * t - 1.43 * pos.y + 2.37 * pos.x + 0.68 * pos.z);
    float drift = 0.11 * pos.y + 0.059 * thrust;
    float bend = 0.19 * sin(2.37 * pos.y + t) - 0.13 * pos.y;
    float x = abs(pos.x + drift) - bend;
    return vec3(x, pos.y - 0.096 * thrust, pos.z + 0.147 * sin(x * 2.36 - t));
}

vec2 sculpture(vec3 pos, float t) {
    vec3 rock = strata(pos, t);
    float rise = 0.114 * sin(4.57 * rock.x + 2.0 * rock.z - t);
    float flute = abs(cell(4.61 * rock.x + 0.61 * rock.z));
    float cut = abs(cell(3.87 * rock.z - 1.39 * rock.x));
    float slot = max(flute, cut);
    float peak = 1.179 - 2.12 * abs(rock.x - 0.866) - 0.64 * abs(rock.z) + rise;
    float top = rock.y - peak + 0.61 * slot;
    float chamfer = 0.178 * flute + 0.074 * cut;
    float front = abs(rock.z) - 0.47 + 0.168 * rock.y + chamfer;
    float cleft = 0.22 + 0.15 * rock.y - rock.x + 0.21 * chamfer;
    float outer = rock.x - 1.29 + 0.23 * rock.y + 0.24 * chamfer;
    float cliff = max(max(0.68 * front, cleft), max(outer, 0.35 * top));
    return vec2(0.61 * cliff, slot);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    // Hot gilded smoke inside a field of broken, counterturning temple rings.
    float sun = length(p);
    float theta = angleOf(p);
    float sigil = cell(sun * 4.2 - 2.0 * t / TAU + 0.14 * sin(9.0 * theta + t));
    float occult = ridge(sin(12.0 * theta + 5.0 * t + 3.0 * sin(3.0 * theta - t)));
    col = (pigment(0.54) * (0.3 + 0.61 * occult) * bell(3.0 * (sun - 0.81)) + pigment(0.68) * (0.08 + 0.88 * occult) * bell(25.0 * sigil));
    // The far vault refracts the central light through successive layers of vapour.
    float radial = length(p);
    float bearing = angleOf(p);
    float spiralFlow = 0.43 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    vec2 sootUV = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2(-p.y, p.x));
    float soot = relief(sootUV);
    float patina = relief(4.86 * sootUV + vec2(1.29 * soot));
    float fume = bell(13.5 * (soot + 0.26 * patina - 0.71));
    float beam = ridge(cos(7.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    vec3 bronze = mix(pigment(0.583), vec3(1.0, 0.95, 0.66), 0.18);
    vec3 indigo = mix(pigment(0.129), vec3(0.86, 0.91, 1.0), 0.083);
    float descent = bell(1.79 * (radial - 1.123));
    vec3 vault = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.21 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    float yaw = 0.29 * sin(t) + 0.074 * sin(3.0 * t);
    float pitch = 0.147 * cos(2.0 * t) - 0.049;
    vec3 eye = vec3(0.0, 0.0, 3.27);
    vec3 ray = normalize(vec3(p, -2.798));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, -1.0), 3.27);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, -1.0));
    }
    eye = vec3(rot(eye.xz, yaw).x, eye.y, rot(eye.xz, yaw).y);
    ray = vec3(rot(ray.xz, yaw).x, ray.y, rot(ray.xz, yaw).y);
    eye = vec3(eye.x, rot(eye.yz, pitch));
    ray = vec3(ray.x, rot(ray.yz, pitch));
    float depth = 1.62;
    float farDepth = 4.87;
    if (rigChanged()) {
        float eyeShift = length(eye) - 3.27;
        depth = max(0.001, depth + eyeShift);
        farDepth += eyeShift;
    }
    float w = max(0.00073, 1.58 / (resolution.y * zoom));
    if (rigChanged()) { w *= rigFov(); }
    float aura = 0.0;
    vec2 result = vec2(1.0);
    for (int i = 0; i < 61; i++) {
        result = sculpture(eye + ray * depth, t);
        if (depth > farDepth || result.x < 0.59 * w) { break; }
        float stride = 0.79 * result.x;
        aura += bell(21.1 * result.x) * stride;
        depth += stride;
    }
    col += pigment(0.139) * (0.48 + glow) * aura;
    if (depth < farDepth && result.x < 1.43 * w) {
        vec3 hit = eye + ray * depth;
        vec2 e = vec2(1.0, -1.0) * max(0.0018, w);
        vec3 grad = e.xyy * sculpture(hit + e.xyy, t).x + e.yyx * sculpture(hit + e.yyx, t).x
            + e.yxy * sculpture(hit + e.yxy, t).x + e.xxx * sculpture(hit + e.xxx, t).x;
        vec3 n = grad / max(length(grad), 0.000001);
        vec3 lamp = normalize(vec3(-0.57 + 0.34 * sin(2.0 * t), 0.74, 0.59));
        float ao = clamp(0.47 * sculpture(hit + 0.09 * n, t).x / 0.09 + 0.53 * sculpture(hit + 0.047 * n, t).x / 0.047, 0.0, 1.0);
        float occlusion = smoothstep(0.0, 0.13, sculpture(hit + 0.039 * n + 0.21 * lamp,t).x);
        vec3 mirror = reflect(ray, n);
        float rim = 1.0 - clamp(dot(n, -ray), 0.0, 1.0);
        float shine = ridge(dot(mirror, lamp));
        float strip = bell(13.8 * (mirror.x + 0.31 * mirror.y + 0.19 * cos(t)));
        float specular = (1.38 * shine * shine + 0.54 * strip) * (0.18 + 0.82 * occlusion);
        float diffuse = 0.11 + 1.17 * max(0.0, dot(n, lamp)) * occlusion;
        vec3 q = strata(hit, t);
        float grain = relief(15.2 * (q.xy + 0.61 * q.zz));
        float join = cell(4.61 * q.x + 0.61 * q.z);
        float channel = bell(13.7 * (0.5 - abs(join)));
        float detail = cell(17.6 * q.x + 2.33 * q.z + 0.13 * grain);
        float lamina = bell(9.2 * detail) * (1.0 - smoothstep(0.011, 0.037, w));
        float stratum = 3.3 * q.y - 1.34 * q.x + 0.42 * q.z + 0.37 * grain;
        float crack = bell(11.7 * cell(stratum));
        float surge = ridge(cos(3.1 * q.y - 2.0 * t + 2.87 * q.x + 1.27 * q.z));
        float edge = bell(17.0 * (0.48 - result.y));
        vec3 body = indigo * (0.063 + 0.17 * grain + 0.19 * lamina);
        body += bronze * (0.13 * grain + 0.74 * crack * lamina + 0.47 * edge);
        vec3 internal = bronze * (0.062 + 1.48 * surge) * (channel + 0.47 * crack + 0.17 * lamina);
        internal += pigment(0.41) * (0.04 + 0.39 * surge) * edge;
        vec3 polished = body * diffuse + (bronze + vec3(0.329)) * specular + indigo * (0.36 + 0.48 * grain) * rim * rim;
        col = mix(col, polished * (0.31 + 0.69 * ao) + internal, 1.0 - smoothstep(0.53, 1.43, result.x / w));
    }
    // Carry linear light and coverage separately until the final resolve.
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
