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

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    // Refracted light and suspended motes pass behind the silhouette.
    vec2 waterUV = p;
    if (rigChanged()) { waterUV = rigLayerUV(p, 2.83, 13.0); }
    vec2 siltUV = p;
    if (rigChanged()) { siltUV = rigLayerUV(p, 2.83, 6.7); }
    float veil = waterUV.x - 0.26 * waterUV.y + 0.21 * sin(3.7 * waterUV.y + 2.0 * t);
    float ray = 8.0 * veil + 1.1 * sin(4.5 * veil - t) - 2.0 * t;
    float shaft = ridge(cos(ray)) + 0.49 * ridge(cos(13.0 * veil + 1.76 * sin(4.5 * veil - t) - 3.0 * t + 0.6 * sin(17.0 * veil + t)));
    vec2 dust = siltUV * 5.0 + vec2(0.34 * sin(2.0 * t + siltUV.y), 8.0 * t / TAU);
    vec2 tile = floor(dust);
    vec2 grain = fract(vec2(tile.x, fract(tile.y * 0.125) * 8.0) * vec2(0.1977, 0.1643));
    grain += vec2(dot(grain, grain.yx + vec2(15.19)));
    float scatter = 18.0 * fract((grain.x + grain.y) * grain.y);
    vec2 mote = fract(dust) - vec2(0.5) - 0.26 * sin(vec2(scatter, 2.3 * scatter));
    float sparks = (1.0 - smoothstep(0.08, 0.237, length(mote))) * bell(length(mote) * (17.0 + 10.0 * sin(scatter))) * ridge(cos(4.0 * scatter - 2.0 * t));
    col = pigment(0.935) * (0.14 + 0.14 * shaft) * bell(1.6 * (waterUV.y - 0.76));
    col += pigment(0.138) * (0.16 * bell(1.57 * length(waterUV)) + (0.34 + 0.37 * 0.16) * sparks);

    // Sun shafts spread from a moving lens on the surface of the water.
    vec2 driftUV = waterUV + vec2(0.21 * sin(t), -0.073 * cos(2.0 * t));
    float depthUV = max(0.15, 1.47 - waterUV.y);
    float beamUV = (waterUV.x + 1.13 + 0.28 * cos(t)) / depthUV;
    float mist = relief(3.7 * driftUV + 0.47 * vec2(cos(t - 2.03 * driftUV.y), sin(2.0 * t + 1.51 * driftUV.x)));
    float shaftField = relief(vec2(6.3 * beamUV, 9.87 + 0.89 * sin(t)));
    float lensLight = smoothstep(0.472, 0.97, shaftField + 0.25 * mist) * bell(0.63 * beamUV);
    vec2 surface = vec2(4.1 * beamUV + 0.46 * cos(t), 7.24 / depthUV + 0.57 * sin(2.0 * t));
    float caustics = relief(surface + vec2(mist, shaftField));
    float laceLight = bell(16.4 * (caustics - 0.528));
    vec3 sunlight = mix(pigment(0.867), vec3(0.89, 0.95, 1.0), 0.233);
    col += sunlight * (0.09 + 1.07 * lensLight + 0.4 * mist) * bell(1.23 * depthUV);
    col += sunlight * (0.26 + 1.42 * lensLight) * laceLight * smoothstep(0.31, 1.16, waterUV.y);
    col += pigment(0.935) * (0.26 + lensLight) * bell((mist - 0.58) * 9.2) * bell(1.8 * waterUV.y);

    // Trace suspended filaments in the same water volume as the light shafts.
    vec3 rd = normalize(vec3(p,2.83));
    vec3 rayEye = vec3(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 2.83);
        rd = rigDirection(normalize(vec3(rd.xy * rigFov(), rd.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    // Each depth intersects a different section of the current.
    // A contraction travels down the filaments and opens the trailing fans.
    vec3 waterLight = col;
    col = vec3(0.0);
    float transmit = 1.0;
    vec2 slope = rd.xy / max(0.025, abs(rd.z));
    float footprint = length(fwidth(slope));
    if (abs(rd.z) > 0.025) {
        for (int i = 0; i < 11; i++) {
            float k = float(i);
            if (rd.z < 0.0) { k = 10.0 - k; }
            float z = 1.69 + 0.34 * k + 0.073 * k * k;
            float distanceAlong = (z - rayEye.z) / rd.z;
            if (distanceAlong <= 0.0) { continue; }
            vec2 v = rayEye.xy + rd.xy * distanceAlong;
            float s = 0.72 * z + 0.43 * sin(1.69 * z);
            float beat = 2.0 * t - 2.38 * v.y + s;
            float flow = 0.32 * sin(1.89 * v.y - t + s) + 0.126 * sin(3.7 * v.y + t + s);
            float x = v.x - flow - 0.31 * sin(beat + 1.38 * v.x) + 1.68 * s;
            float band = floor(x / 2.37 + 0.5);
            float seed = grit(vec2(band, z));
            float y = v.y - 1.85 * (seed - 0.5) - 0.48 * sin(2.0 * t - 1.2 * band + z);
            float head = 0.25 * cos(beat + seed);
            float fan = smoothstep(-0.37, 0.42, head - y);
            float flex = 0.51 + 0.39 * sin(beat - y * 2.0 + seed * TAU);
            float width = 0.092 + 0.48 * fan + 0.125 * flex;
            float u = (x - band * 2.37) / width;
            float curl = 1.82 * y + 0.68 * sin(3.1 * u - beat);
            float thread = u * (7.9 + 3.7 * seed) + 0.51 * sin(curl + beat) + 0.23 * sin(4.17 * curl + u);
            float lengthwise = head - y + 0.095 * cos(4.1 * u + s);
            float wave = ridge(cos(10.1 * lengthwise - 3.0 * t + s + 2.8 * u));
            // Fade unresolved threads to the area under a single period.
            float cycles = footprint * abs(z - rayEye.z) * (7.9 + 3.7 * seed) / width;
            float line = mix(bell(cell(thread) * 12.0), 0.2343, smoothstep(0.08, 0.63, cycles));
            float net = mix(bell(cell(0.46 * thread + 1.62 * curl) * 7.1), 0.3652, smoothstep(0.12, 1.22, cycles));
            float endFade = smoothstep(-0.27, 0.0, lengthwise) * (1.0 - smoothstep(0.41, 1.91, lengthwise));
            float envelope = endFade * (1.0 - smoothstep(0.3, 1.0, abs(u)));
            float points = ridge(cos(48.7 * lengthwise + 2.4 * thread + 2.0 * t));
            float density = envelope * (0.091 + 0.54 * line + 0.28 * net);
            vec3 fiber = pigment(0.014 + 0.19 * seed + 0.13 * wave) * (0.67 + 1.33 * flex);
            fiber += sunlight * (0.23 + 2.36 * wave * line + 2.18 * points * net);
            col += transmit * density * fiber * (1.31 + glow) * bell(0.24 * distanceAlong);
            transmit *= 1.0 - density * 0.71;
        }
    }

    col += waterLight * transmit;

    // Carry linear light and coverage separately until the final resolve.
    col *= 0.86 + 0.26 * glow;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
