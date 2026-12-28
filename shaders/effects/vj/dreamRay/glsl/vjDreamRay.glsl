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

    // Refracted light and suspended motes behind the ray.
    float veil = p.x - 0.46 * p.y + 0.21 * sin(3.7 * p.y + 2.0 * t);
    float ray = 8.0 * veil + 1.1 * sin(4.5 * veil - t) - 2.0 * t;
    float shaft = ridge(cos(ray)) + 0.49 * ridge(cos(13.0 * veil + 1.76 * sin(4.5 * veil - t) - 3.0 * t + 0.6 * sin(17.0 * veil + t)));
    vec2 dust = p * 3.0 + vec2(0.34 * sin(2.0 * t + p.y), 8.0 * t / TAU);
    vec2 tile = floor(dust);
    vec2 grain = fract(vec2(tile.x, fract(tile.y * 0.125) * 8.0) * vec2(0.1977, 0.1643));
    grain += vec2(dot(grain, grain.yx + vec2(15.19)));
    float scatter = 18.0 * fract((grain.x + grain.y) * grain.y);
    vec2 mote = fract(dust) - vec2(0.5) - 0.26 * sin(vec2(scatter, 2.3 * scatter));
    float sparks = (1.0 - smoothstep(0.08, 0.237, length(mote))) * bell(length(mote) * (17.0 + 10.0 * sin(scatter))) * ridge(cos(4.0 * scatter - 2.0 * t));
    col = pigment(0.043) * (0.168 + 0.14 * shaft) * bell(1.6 * (p.y - 0.76));
    col += pigment(0.24) * (0.16 * bell(1.57 * length(p)) + (0.34 + 0.37 * 0.16) * sparks);

    // Sun shafts spread from a moving lens on the surface of the water.
    vec2 driftUV = p + vec2(0.21 * sin(t), -0.073 * cos(2.0 * t));
    float depthUV = max(0.15, 1.47 - p.y);
    float beamUV = (p.x - 0.36 + 0.28 * cos(t)) / depthUV;
    float mist = relief(3.7 * driftUV + 0.47 * vec2(cos(t + 1.16 * p.y), sin(2.0 * t - 1.43 * p.x)));
    float shaftField = relief(vec2(6.3 * beamUV, 9.87 + 0.89 * sin(t)));
    float lensLight = smoothstep(0.472, 0.97, shaftField + 0.25 * mist) * bell(0.63 * beamUV);
    vec2 surface = vec2(4.1 * beamUV + 0.46 * cos(t), 7.24 / depthUV + 0.57 * sin(2.0 * t));
    float caustics = relief(surface + vec2(mist, shaftField));
    float laceLight = bell(16.4 * (caustics - 0.528));
    vec3 sunlight = mix(pigment(0.215), vec3(0.89, 0.95, 1.0), 0.233);
    col += sunlight * (0.09 + 1.07 * lensLight + 0.4 * mist) * bell(1.23 * depthUV);
    col += sunlight * (0.26 + 1.42 * lensLight) * laceLight * smoothstep(0.31, 1.16, p.y);
    col += pigment(0.043) * (0.26 + lensLight) * bell((mist - 0.58) * 9.2) * bell(1.8 * p.y);

    // View from above. Project travelling sand ripples through the refracted light.
    float seafloorZ = 1.47 / max(0.64,0.97 - p.y);
    vec2 bottom = vec2(p.x * seafloorZ + 0.21,seafloorZ + 0.092 * sin(2.0 * t));
    float trench = length(vec2(bottom.x + 0.46 * sin(3.01 * bottom.y - t), 0.46 * bottom.y));
    float swell = 8.1 * bottom.y + 2.0 * sin(1.73 * bottom.x + t + 1.24 * cos(1.63 * bottom.y - 2.0 * t)) + 4.0 * t;
    vec2 sandUV = vec2(cos(swell), sin(swell)) + vec2(bottom.x * 2.16, 0.34 * sin(3.77 * p.x));
    float gritSand = relief(sandUV);
    float sand = bell(2.87 * (p.y + 0.633 - 0.21 * mist));
    float furrows = smoothstep(-0.77, 0.63, sin(4.0 * swell + 3.24 * gritSand + 2.78 * bottom.x));
    float web = bell(16.7 * (relief(bottom * 4.83 + sandUV * 0.41) - 0.57));
    vec3 dunes = mix(pigment(0.132), pigment(0.038), furrows * 0.77) * (0.171 + 0.79 * gritSand);
    dunes += sunlight * (0.79 * web + 0.47 * lensLight + 0.36 * laceLight) * (0.33 + 0.84 * furrows);
    col = mix(col, dunes, smoothstep(-0.17, 0.72, -p.y) * (0.47 + 0.43 * sand));
    float bank = smoothstep(0.91, 1.61, trench + gritSand * 0.47 - 0.73 * p.y);
    col *= 1.0 - 0.44 * bank;

    // Successive wavefronts bend into the channel at different depths.
    // The same optical coordinate drives the filaments and their caustics.
    float inside = 0.0;
    for (int sheet = 0; sheet < 5; sheet++) {
        float z = float(sheet) * 0.25;
        float across = p.x * (1.34 - 0.54 * z);
        float arrival = 2.0 * t - 3.12 * across - 3.5 * z + 0.76 * sin(t + 2.46 * across);
        float curl = sin(arrival) + 0.27 * sin(2.0 * arrival + 1.13 * z);
        float spread = 0.23 + 0.14 * cos(3.67 * across - 1.73 * z + t);
        float height = 0.247 + 0.147 * curl + 0.24 * cos(2.03 * across + 1.6 * z - t) - 0.41 * z;
        float offset = (p.y - height) / spread;
        float fold = offset + 0.56 * sin(1.84 * offset + 2.91 * across + 2.4 * z - t);
        float focus = ridge(cos(arrival - 0.67 * fold));
        float drift = 0.57 * sin(2.0 * t - 1.42 * fold + 3.74 * across + z);
        vec2 warp = vec2(4.73 * across + 0.71 * fold - drift, 2.6 * fold + drift + z);
        float reef = grit(warp);
        float trace = fold + 0.099 * (reef - 0.5);
        float envelope = bell(1.86 * trace) * (1.0 - smoothstep(1.03, 2.31, abs(offset)));
        float row = 3.61 * trace + 0.23 * curl + 0.093 * sin(8.13 * across + 3.0 * t);
        float vein = bell(13.0 * cell(row)) * (1.0 - smoothstep(0.18, 0.52, fwidth(row)));
        float ripples = bell(12.0 * (reef - 0.56));
        float glint = ridge(cos(19.1 * across + 2.0 * t + 1.31 * trace));
        float density = envelope * (0.47 + 0.38 * reef + 0.14 * focus);
        col *= 1.0 - 0.42 * density;
        vec3 foil = pigment(0.128 * sin(1.67 * trace + arrival) + 0.023 * z);
        vec3 transmitted = sunlight * (0.11 + 1.54 * lensLight + 0.83 * focus + 0.42 * shaft);
        col += density * (foil * (0.14 + 0.53 * vein + 0.21 * ripples) + transmitted * (0.16 + 0.61 * ripples + glint * vein));
        col += neon(trace, 0.021, 0.01 + 0.126 * z) * (0.12 + 0.76 * focus) * (0.32 + 0.61 * reef);
        col += sunlight * bell(19.7 * (trace + 0.47)) * (0.07 + glint * reef);
        inside = max(inside, density * z);
    }

    // Near-field caustics refract through the troughs at a steeper angle.
    float edge = smoothstep(0.54, 1.39, abs(p.x)) * 0.34;
    float highWater = p.y + 0.89 - edge * mist + 0.18 * cos(3.74 * p.x - t + 0.5 * swell);
    float trough = 1.0 - smoothstep(-0.27, 0.43, highWater);
    vec2 closeUV = vec2(bottom.x * 7.63, bottom.y * 14.21 + 0.37 * sin(t));
    float rough = relief(closeUV + vec2(0.53 * sandUV.y, 0.52 * gritSand));
    float lace = rough + 0.12 * sin(swell + 2.0 * mist) - 0.58;
    float blur = 0.029 + 0.54 * fwidth(lace);
    float residue = bell(lace / blur) * (0.029 / blur) * (0.28 + 0.71 * furrows);
    vec3 glass = pigment(0.17 + 0.06 * rough) * (0.063 + 0.37 * rough * web);
    glass += sunlight * (0.41 + 0.69 * lensLight) * residue;
    col = mix(col, glass + 0.23 * col, trough * (0.92 - 0.74 * inside));

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
