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

// Pixel footprint controls the core. The wider optical halo stays in field units.
vec3 neon(float d, float width, float tint) {
    float span = max(width, 0.55 * fwidth(d));
    float core = bell(d / span) * (width / span);
    float halo = bell(d / (span + 4.0 * width)) * (width / span);
    return pigment(tint) * (1.95 * core + 0.55 * glow * halo) + vec3(0.55 * core * core);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    // The vortices pull the upper and lower faces of the weave in opposite directions.
    vec2 pole = vec2(0.482 + 0.152 * cos(2.0 * t), 0.391 * sin(t + 0.39 * sin(3.0 * t)));
    float warp = 3.78 + 1.24 * 0.18 + 0.49 * cos(3.0 * t);
    vec2 eye = rot(p, 0.14 * cos(2.0 * t));
    col = pigment(-0.209) * (0.043 + 0.28 * bell(3.9 * length(p + pole)));
    col += pigment(0.113) * 0.262 * bell(3.6 * length(p - pole));
    for (int i = 0; i < 4; i++) {
        float k = float(i);
        float depth = 0.33333 * k;
        float clock = 2.0 * t + k * 1.52;
        float drag = warp * (0.69 + 0.31 * depth);
        vec2 q = rot(eye, 0.12 * sin(clock) + 0.18 * 0.24) * (1.28 - 0.29 * depth);
        q = rot(q - pole, drag * bell(2.42 * length(q - pole))) + pole;
        q = rot(q + pole, -drag * bell(2.19 * length(q + pole))) - pole;
        float ripple = sin(3.85 * q.x + clock) + 0.23 * sin(8.32 * q.x - 3.0 * t);
        float width = 0.277 + 0.117 * cos(3.8 * q.x - clock) + 0.039 * 0.18;
        float along = (q.y + 0.198 * ripple + 0.33 * cos(clock)) / width;
        float d = abs(along) - 1.0;
        float turn = 2.9 * along + 1.64 * sin(4.72 * q.x - clock);
        float lobe = ridge(cos(turn + 0.69 * cos(clock + q.x)));
        float sheen = ridge(cos(2.2 * q.x - 3.0 * t + turn * 0.24));
        float yarn = cell(8.6 * along + 0.079 * sin(9.5 * q.x - 2.0 * t));
        float weave = bell(6.81 * yarn) * (1.0 - smoothstep(0.02, 0.084, fwidth(along)));
        float dye = 0.126 * sin(2.88 * depth + q.x + clock) - 0.054;
        vec3 fabric = pigment(dye) * (0.19 + 0.29 * pulse(turn) + 0.53 * lobe);
        fabric *= 0.71 + 0.47 * weave;
        fabric += pigment(0.222) * (0.073 + 0.56 * lobe + 0.32 * weave) * sheen;
        fabric += vec3(0.67, 0.45, 0.48) * (0.82 * lobe * sheen + 0.14 * weave);
        float cover = 1.0 - smoothstep(-0.021, 0.023, d);
        col *= 0.47 + 0.53 * smoothstep(0.0, 0.36, d);
        col = mix(col, fabric * (0.6 + 0.41 * depth), cover);
        col += neon(d, 0.018, 0.161) * (0.19 + 0.31 * 0.16 + 0.25 * sheen);
        col += neon(d - 0.143 - 0.041 * ripple, 0.007, -0.338) * (0.16 + 0.41 * sheen);
    }

    vec3 rd = normalize(vec3(eye,3.19));
    vec3 rayEye = vec3(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.19);
        rd = rigDirection(normalize(vec3(rd.xy * rigFov(), rd.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    // Stretch fine fibres through the counter-flow. Slower strands
    // under the folded cloth brighten as a wave of tension passes.
    for (int layer = 0; layer < 5; layer++) {
        float k = float(layer) * 0.25;
        float depth = (4.31 - 1.9 * k - rayEye.z) * sign(rd.z) / max(0.023, abs(rd.z));
        vec2 uv = rayEye.xy + depth * rd.xy;
        float delay = t - 2.27 * k;
        vec2 bias = pole + 0.113 * vec2(cos(delay), sin(2.0 * delay));
        float around = warp * (0.73 + 0.51 * k);
        uv = rot(uv - bias, around * bell(2.46 * length(uv - bias))) + bias;
        uv = rot(uv + bias, -around * bell(2.13 * length(uv + bias))) - bias;
        float turn = 3.06 * uv.x + 2.0 * delay - 1.48 * uv.y;
        float fibre = uv.y + 0.108 * sin(turn + 0.36 * sin(3.0 * turn)) + 0.41 * (k - 0.5);
        float strain = sin(2.24 * uv.x - 2.0 * t + 3.17 * k);
        fibre += 0.18 * strain;
        float coil = 3.76 * fibre + 0.113 * sin(13.7 * fibre + 1.1 * strain);
        float threadU = coil * 4.3 + 0.172 * cos(2.0 * turn + 0.44 * fibre + delay);
        float lint = bell(14.6 * cell(threadU)) * (1.0 - smoothstep(0.15, 0.64, fwidth(threadU)));
        float crest = ridge(cos(2.76 * uv.x - 2.0 * t + 0.5 * turn + 6.1 * fibre));
        float span = bell(4.89 * fibre) * smoothstep(0.01, 0.68, depth);
        vec3 dye = pigment(0.26 * strain - 0.067 - 0.18 * k);
        col += span * (dye + vec3(0.24, 0.22, 0.32)) * (0.076 + 0.91 * lint + 0.77 * crest * lint);
        col += span * (0.23 + crest) * neon(cell(coil), 0.024, 0.037 + 0.07 * strain);
    }

    // Flecks in the foreground drift at a different speed from the surface.
    for (int j = 0; j < 3; j++) {
        float depth = 1.0 + float(j);
        vec2 fleckWindow = eye;
        if (rigChanged()) { fleckWindow = rigLayerUV(eye, 3.19, 1.85 + depth); }
        vec2 stream = fleckWindow + 0.16 * vec2(sin(2.0 * t + depth - eye.y), cos(t + depth + eye.x));
        vec2 grid = stream * (3.17 * depth);
        vec3 tile = vec3(floor(grid), depth);
        vec3 seed = fract(tile * vec3(0.28, 0.51, 0.63) + vec3(0.28, 0.59, 0.13));
        seed = fract((seed.xzy + seed.zxy) * (seed.xyz + vec3(3.43, 5.91, 11.7)));
        vec2 fleck = fract(grid) - vec2(0.21) - 0.58 * seed.xy;
        float size = 0.017 + 0.026 * seed.z;
        float blur = 0.43 * length(fwidth(grid)) + 0.026 / depth;
        float distanceToFleck = length(fleck * vec2(0.62, 1.18)) / (size + blur);
        float dust = (1.0 - smoothstep(0.44, 1.25, distanceToFleck)) * size / (size + blur);
        float twinkle = 0.18 + 0.82 * ridge(cos(3.0 * t + 17.0 * seed.x));
        col += (pigment(0.203) + vec3(0.46)) * dust * smoothstep(0.47, 0.95, seed.z) * twinkle * 1.07;
    }
    col *= 0.37 + 0.72 * bell(0.58 * length(p));

    // Carry linear light and coverage separately until the final resolve.
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
