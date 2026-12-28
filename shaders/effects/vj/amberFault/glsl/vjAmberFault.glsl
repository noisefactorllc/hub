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
    vec3 proj = projectPlane((gl_FragCoord.xy - 0.5 * resolution) / resolution.y);
    vec2 delta = (2.0 * gl_FragCoord.xy - resolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * resolution.y; }
    vec2 p = delta / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    // Amber strata shear above the slower, dark bed of the fissure.
    float shear = 0.18 * sin(2.0 * t);
    vec2 eye = vec2(p.x, p.y + shear * p.x - 0.152 * sin(2.46 * p.x - 2.0 * t + 0.77 * cos(t + 5.62 * p.x)));
    float vein = 0.04 * sin(7.2 * eye.x + 2.0 * t) + 0.017 * cos(16.0 * eye.x - 3.0 * t);
    float y = eye.y - vein;
    float side = 2.0 * smoothstep(-0.04, 0.04, y) - 1.0;
    float fault = abs(y) - 0.102 - 0.139 * 0.18 - 0.046 * cos(5.1 * eye.x - 3.0 * t);
    col = pigment(0.636) * (0.026 + 0.072 * bell(8.0 * y));
    col += pigment(0.065) * 0.35 * bell(32.0 * (fault + 0.043));
    for (int i = 0; i < 4; i++) {
        float k = float(i);
        float z = 0.33333 * k;
        float drift = 2.0 * t + 1.318 * k;
        float x = p.x + side * (0.21 + 0.31 * z) * sin(drift) + 0.122 * 0.24;
        float bank = fault - 0.49 * z - 0.124 * z * cos(3.9 * x + drift);
        float crackle = sin(8.8 * x + drift) * cos(17.4 * x - 2.0 * t);
        bank += 0.053 * crackle + 0.013 * sin(49.0 * x + 3.0 * drift);
        float cap = 1.0 - smoothstep(-0.012, 0.012, -bank);
        float strata = 8.0 * bank + 0.47 * sin(7.1 * x + 1.51 * bank - 2.0 * t);
        float film = 0.43 + 0.57 * pulse(strata + 1.16 * crackle);
        float fleck = ridge(cos(17.37 * x - 3.0 * t + 4.0 * bank));
        float scratch = cell(4.1 * strata + 0.16 * cos(9.9 * x + drift));
        float line = bell(26.0 * scratch) * (1.0 - smoothstep(0.21, 0.51, fwidth(strata)));
        float flare = ridge(cos(2.4 * x + 4.0 * bank - 3.0 * t));
        vec3 stone = pigment(0.061 + 0.05 * film) * (0.123 + 0.37 * film + 0.19 * fleck);
        stone += pigment(0.712) * 0.102 * (1.0 - film);
        stone *= 0.53 + 0.51 * line + 0.23 * pulse(11.0 * strata);
        stone += pigment(0.133) * bell(16.0 * bank) * (0.28 + 0.66 * flare + 0.43 * fleck);
        stone += vec3(0.69, 0.43, 0.184) * bell(11.0 * (bank - 0.122)) * (0.23 + flare);
        float profile = clamp(bank * 9.3,0.0,1.0);
        float bevel = sqrt(max(0.0,profile * (2.0 - profile)));
        stone *= 0.36 + 0.64 * bevel;
        stone += pigment(0.137) * bell(11.0 * (bevel - 0.81)) * (0.41 + flare) * cap;
        col = mix(col, stone, cap * (0.83 + 0.14 * z));
        col += neon(bank, 0.005 + 0.003 * 0.16, 0.149) * (0.22 + 0.47 * flare + 0.38 * fleck);
    }

    // Strain travels through translucent seams. Where they separate, a comb
    // of angular cleavage planes catches the light from the molten bed.
    float strain = 3.83 * eye.x - 2.0 * t + 1.12 * sin(2.04 * eye.x + t);
    float opening = 0.37 + 0.63 * pulse(strain);
    float plume = bell(3.75 * y) * (0.17 + opening);
    col += pigment(0.102) * 0.29 * plume * bell(7.0 * fault);
    for (int layer = 0; layer < 4; layer++) {
        float depth = float(layer) / 3.0;
        float split = strain - 1.27 * depth;
        float tip = y + (depth - 0.5) * (0.23 + 0.34 * opening) + 0.042 * sin(2.0 * split + y * 5.9);
        float facetU = (eye.x + tip * (0.65 - 1.52 * depth)) * (6.8 + 4.0 * depth) + 0.36 * sin(split + 1.93 * y);
        float flank = cell(facetU);
        float seam = tip + 0.047 * abs(flank) + 0.053 * abs(cell(facetU * 0.47 + 0.15 * sin(split)));
        float light = ridge(cos(split + 3.3 * seam));
        float reach = (0.101 + 0.278 * opening) * (0.74 + 0.26 * sin(1.71 * facetU + 1.08 * tip));
        float face = abs(seam) / reach + abs(1.28 * flank);
        float lip = 1.0 - smoothstep(0.62, 1.1, face);
        float relief = pulse(5.6 * flank + 1.84 * depth + split);
        float glint = ridge(cos(4.9 * flank - 4.1 * seam - 1.37 * depth + split));
        float stair = 8.3 * seam + 0.35 * abs(flank) + 0.27 * sin(1.07 * facetU);
        float striae = bell(18.0 * cell(stair)) * (1.0 - smoothstep(0.29, 0.72, fwidth(stair)));
        vec3 mineral = mix(pigment(0.622), pigment(0.099), relief) * (0.09 + 0.61 * relief);
        mineral += vec3(1.0, 0.69, 0.33) * (0.11 + glint) * (0.41 + striae + light);
        col = mix(col, mineral + col * 0.34, lip * (0.33 + 0.53 * depth));
        col += neon(seam, 0.004 + 0.002 * depth, 0.113 + 0.051 * depth) * (0.18 + 0.92 * light);
        col += vec3(0.98, 0.84, 0.59) * lip * glint * bell(15.0 * flank);
    }

    // Flecks in the foreground drift at a different speed from the surface.
    for (int j = 0; j < 3; j++) {
        float depth = 1.0 + float(j);
        vec2 stream = eye + vec2(0.36 * side * sin(t + depth), 0.27 * sin(2.0 * t + depth));
        vec2 grid = stream * (3.17 * depth);
        vec3 tile = vec3(floor(grid), depth);
        vec3 seed = fract(tile * vec3(0.28, 0.51, 0.63) + vec3(0.28, 0.59, 0.13));
        seed = fract((seed.xzy + seed.zxy) * (seed.xyz + vec3(3.43, 5.91, 11.7)));
        vec2 fleck = fract(grid) - vec2(0.21) - 0.58 * seed.xy;
        float size = 0.017 + 0.026 * seed.z;
        float blur = 0.43 * length(fwidth(grid)) + 0.026 / depth;
        float distanceToFleck = length(fleck * vec2(1.4, 0.66)) / (size + blur);
        float dust = (1.0 - smoothstep(0.44, 1.25, distanceToFleck)) * size / (size + blur);
        float twinkle = 0.18 + 0.82 * ridge(cos(3.0 * t + 17.0 * seed.x));
        col += (pigment(0.122) + vec3(0.46)) * dust * smoothstep(0.47, 0.95, seed.z) * twinkle * 1.31;
    }
    col *= 0.37 + 0.72 * bell(0.58 * length(p));

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
