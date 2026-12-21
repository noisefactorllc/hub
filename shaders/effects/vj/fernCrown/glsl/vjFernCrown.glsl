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

// Cast the program view into a layer at its authored distance from the rest eye.
// Bound the slope at grazing angles and keep the image upright through a dolly.
vec2 rigLayerUV(vec2 film, float lens, float depth) {
    vec3 right = vec3(1.0, 0.0, 0.0);
    vec3 up = vec3(0.0, 1.0, 0.0);
    vec3 ahead = vec3(0.0, 0.0, -1.0);
    vec3 eye = rigOrigin(vec3(0.0), right, up, ahead, 5.0);
    vec3 ray = rigDirection(vec3(film * rigFov(), -lens), right, up, ahead);
    float slope = lens / max(-ray.z, 0.12 * length(ray));
    return eye.xy * (lens / depth) + ray.xy * slope * max(0.12, 1.0 + eye.z / depth);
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

// Integer cell IDs keep the same lights in view when the camera reverses.
float seedAt(vec2 id) {
    uint x = uint(int(id.x)) * 1597334677u + uint(int(id.y)) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return float((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

float densityAt(vec2 p) {
    vec2 a = floor(p);
    vec2 uv = fract(p);
    vec2 u = uv * uv * (vec2(3.0) - 2.0 * uv);
    float b = mix(seedAt(a), seedAt(a + vec2(1.0, 0.0)), u.x);
    float c = mix(seedAt(a + vec2(0.0, 1.0)), seedAt(a + vec2(1.0)), u.x);
    return mix(b, c, u.y);
}

float vaporAt(vec2 p) {
    vec2 q = p;
    float density = 0.0;
    float scale = 0.53;
    for (int j = 0; j < 5; j++) {
        density += scale * densityAt(q);
        q = vec2(q.x * 1.72 + q.y * 1.15, q.y * 1.72 - q.x * 1.15) + vec2(17.87, 8.21);
        scale *= 0.51;
    }
    return density;
}

// Glints remain inside their cells. The two planes share a camera and drift at different depths.
vec3 pinlights(vec2 uv, float scale, float t, float tint, float defocus) {
    vec2 q = uv * scale;
    vec2 id = floor(q);
    float depth = seedAt(id);
    float orbit = TAU * seedAt(id + vec2(11.0, 27.0));
    vec2 center = vec2(0.17) + 0.66 * vec2(seedAt(id + vec2(97.0, 0.0)), seedAt(id - vec2(23.0, 79.0)));
    vec2 wind = vec2(cos(orbit + t), sin(orbit + 2.0 * t));
    vec2 delta = fract(q) - center - 0.076 * wind;
    float d = length(delta);
    float dotSize = 0.013 + 0.012 * depth;
    float aperture = max(dotSize + defocus * depth, 1.23 * scale / (resolution.y * zoom));
    float normalized = d / aperture;
    float transmission = dotSize / aperture;
    float glint = 0.36 + 0.64 * ridge(cos(orbit - 2.0 * t));
    float brightness = 8.0 * depth * depth * depth * glint * transmission * transmission;
    float light = bell(normalized) * (1.0 - smoothstep(0.035, 0.092, d));
    float rays = bell(110.0 * delta.x) + bell(110.0 * delta.y);
    light += 0.092 * rays * bell(21.0 * d) * smoothstep(0.8, 1.0, depth);
    return (pigment(tint + 0.21 * depth) + vec3(0.32)) * light * brightness;
}

// Measure along curling spines. The same branch coordinates locate
// both orders of pinnae and their transmitted light.
vec2 frond(vec3 pos, float t, float tier) {
    float radius = length(pos.xy);
    float swell = t - 4.1 * radius + 1.9 * tier;
    float bend = 0.22 * sin(swell) + 0.12 * cos(2.0 * t - 1.9 * pos.y);
    float sweep = 1.24 * radius - 0.34 * radius * radius + bend + tier * 0.94;
    vec2 blade = fold(rot(pos.xy, sweep), 5.0 + 2.0 * tier);
    float span = clamp(1.0 - abs(radius - 0.59) * 1.77, 0.0, 1.0);
    float width = 0.28 * span * (1.0 - 0.25 * tier);
    float z = pos.z + 0.25 * tier - 0.17 * sin(4.7 * radius + bend * 2.1 + tier)
        - 0.12 * sin(swell + pos.x * 2.4) - blade.y * (0.47 + 0.21 * sin(swell));
    float branch = radius - 0.69 * blade.y - 1.24 * blade.y * blade.y;
    float leaflet = abs(cell(branch * 11.0)) / 11.0;
    float edge = width - blade.y;
    float notch = 0.009 * cos(151.0 * blade.y - 54.0 * leaflet);
    float cut = max(leaflet - 0.01 - 0.119 * max(0.0, edge) - notch, -edge);
    float trunk = blade.y - 0.043 * max(0.0, 1.07 - radius);
    float shape = max(min(trunk, cut), max(radius - 1.16, 0.067 - radius));
    float skin = abs(z) - 0.018 - 0.017 * bell(51.0 * blade.y);
    return vec2(0.46 * max(shape, skin), blade.y);
}

vec2 sculpture(vec3 pos, float t) {
    vec2 leading = frond(pos, t, 0.0);
    vec2 shadow = frond(pos, t, 1.0);
    return vec2(min(leading.x, shadow.x), step(shadow.x, leading.x));
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);
    vec2 windowUV = p;
    windowUV.x = windowUV.x * 1.41;
    vec2 weatherUV = windowUV;
    if (rigChanged()) { weatherUV = rigLayerUV(p, 2.81, 9.0) * vec2(1.41, 1.0); }

    p *= 1.176 + 0.031 * cos(2.0 * t);
    p.x -= 0.067 * sin(2.0 * t);

    float mist = vaporAt(weatherUV * vec2(3.31, 1.41) + vec2(sin(t + 1.2 * weatherUV.y), 0.57 * cos(2.0 * t - 2.1 * weatherUV.x)));
    // Out-of-focus pinnae catch the same wave of light behind the crown.
    vec2 pinna = rot(weatherUV, -0.63 + 0.16 * cos(t));
    float bend = pinna.y + 0.31 * sin(2.9 * pinna.x + t) + 0.17 * mist;
    float flank = abs(bend);
    float rachis = pinna.x - 0.81 * flank - 0.54 * flank * flank;
    float vane = 0.5 + 0.5 * cos(29.0 * rachis + 2.31 * mist + 0.67 * sin(6.1 * bend - t));
    float light = bell(1.31 * bend) * (0.41 + 0.59 * ridge(cos(5.1 * rachis - 3.0 * t)));
    col = pigment(0.14 + 0.26 * mist) * (0.092 + 0.44 * light * vane * vane) * mist;
    col += pigment(0.318) * (0.24 + glow) * bell(2.36 * length(p));

    float yaw = 0.29 * sin(t);
    float pitch = 0.482 * cos(2.0 * t);
    vec3 eye = vec3(0.0, 0.0, 3.27);
    vec3 ray = normalize(vec3(p, -2.81));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, -1.0), 3.27);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, -1.0));
    }
    eye = vec3(rot(eye.xz, yaw).x, eye.y, rot(eye.xz, yaw).y);
    ray = vec3(rot(ray.xz, yaw).x, ray.y, rot(ray.xz, yaw).y);
    eye = vec3(eye.x, rot(eye.yz, pitch));
    ray = vec3(ray.x, rot(ray.yz, pitch));
    float depth = 1.73;
    float farDepth = 4.83;
    if (rigChanged()) {
        float eyeShift = length(eye) - 3.27;
        depth = max(0.001, depth + eyeShift);
        farDepth += eyeShift;
    }
    float w = max(0.00073, 1.58 / (resolution.y * zoom));
    if (rigChanged()) { w *= rigFov(); }
    float aura = 0.0;
    vec2 result = vec2(1.0);
    float surfaceDepth = depth;
    for (int i = 0; i < 58; i++) {
        if (depth > farDepth) { break; }
        vec2 probe = sculpture(eye + ray * depth, t);
        if (probe.x < result.x) {
            surfaceDepth = depth;
            result = probe;
        }
        if (probe.x < 0.59 * w) { break; }
        float stride = 0.871 * probe.x;
        aura += bell(21.1 * probe.x) * stride;
        depth += stride;
    }
    col += pigment(0.139) * (0.48 + glow) * aura;
    if (result.x < 1.43 * w) {
        vec3 hit = eye + ray * surfaceDepth;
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
        float specular = (2.61 * shine * shine + 0.54 * strip) * (0.18 + 0.82 * occlusion);
        float diffuse = 0.11 + 1.17 * max(0.0, dot(n, lamp)) * occlusion;
        float r = length(hit.xy);
        float tier = result.y;
        float across = frond(hit, t, tier).y;
        float spine = bell(across / (0.007 + w));
        float u = r - 0.69 * across - 1.24 * across * across;
        float fork = abs(cell(u * 11.0)) / 11.0;
        float vein = bell(fork / (w + 0.003));
        float ribs = vein + 0.42 * bell(3.6 * sin(103.0 * across - 61.0 * fork));
        float tip = smoothstep(0.46, 1.1, r);
        float gold = 0.296 + 0.207 * tip - 0.126 * result.y;
        float wave = ridge(cos(14.7 * r - 5.0 * t + 1.39 * hit.z));
        vec3 polished = pigment(gold) * (0.261 + diffuse) * (0.544 + ribs * 0.573);
        polished += (pigment(gold + 0.121) + vec3(0.31)) * (specular + 0.671 * rim * rim);
        vec3 internal = pigment(0.281 - 0.21 * tip) * (0.173 + wave + 0.43 * 0.16) * (spine + 0.82 * ribs);
        float sap = ridge(cos(8.6 * u + 12.0 * across - 2.0 * t + 0.74 * sin(t - 4.0 * r)));
        internal += pigment(gold + 0.38) * (0.27 + glow) * sap * (vein + 0.6 * spine);
        polished *= 1.0 - 0.39 * tier;
        col = mix(col, polished * (0.31 + 0.69 * ao) + internal, 1.0 - smoothstep(0.53, 1.43, result.x / w));
    }

    // Defocus increases as the nearest motes sweep across the focal plane.
    vec2 nearWindow = windowUV;
    if (rigChanged()) { nearWindow = rigLayerUV(vec2(windowUV.x / 1.41, windowUV.y), 2.81, 2.9) * vec2(1.41, 1.0); }
    vec2 farWindow = windowUV;
    if (rigChanged()) { farWindow = rigLayerUV(vec2(windowUV.x / 1.41, windowUV.y), 2.81, 4.35) * vec2(1.41, 1.0); }
    vec2 flowUV = nearWindow + vec2(0.23 * sin(t - 1.71 * nearWindow.y), 0.19 + 0.07 * cos(2.0 * t));
    float motes = 0.46 + 0.64 * 0.16 + 0.53 * smoothstep(0.25, 0.91, abs(nearWindow.y));
    col += motes * pinlights(flowUV, 3.8, t, 0.18, 0.041);
    col += (0.32 + 0.43 * glow) * pinlights(rot(farWindow + vec2(0.0, 0.26), -0.61), 10.0, t, -0.09, 0.012);

    // Carry linear light and coverage separately until the final resolve.
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
