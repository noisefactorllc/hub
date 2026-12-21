#version 300 es
precision highp float;
precision highp sampler2D;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
uniform sampler2D pathTex;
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

float segment(vec2 v, vec2 a, vec2 b) {
    vec2 axis = b - a;
    float h = clamp(dot(v - a, axis) / max(0.000001, dot(axis, axis)), 0.0, 1.0);
    return length(v - a - h * axis);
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

// Recessed wall panels, grilles, and travelling lights at successive depths.
vec3 gallery(vec2 uv, float t, float tint, float corners) {
    vec2 ray = rot(uv, 0.19 * sin(t));
    float a = atan(ray.y, ray.x + 0.000001);
    float sector = TAU / corners;
    float local = fract(a / sector + 0.5) - 0.5;
    float span = max(0.045, length(ray) * cos(sector * local));
    float travel = 2.6 / span + 0.77 * sin(t);
    vec2 panel = vec2((local + floor(a / sector + 0.5)) * 5.0, travel);
    vec2 id = floor(panel);
    id.x = fract(id.x / (5.0 * corners)) * (5.0 * corners);
    float depth = seedAt(floor(id + vec2(0.1)));
    vec2 seam = abs(fract(panel) - vec2(0.5));
    float gap = max(seam.x, seam.y);
    float light = ridge(cos(2.0 * travel - 5.0 * t));
    float gate = smoothstep(0.24, 0.84, span);
    float groove = bell(71.0 * (gap - 0.435));
    float slit = bell(131.0 * (seam.x - 0.33)) * step(0.68, depth);
    vec3 plate = pigment(tint + 0.27 * depth) * (0.046 + 0.28 * depth * depth) * (1.0 - smoothstep(0.43, 0.5, gap));
    plate += pigment(tint + 0.39) * (0.054 + 0.42 * light) * groove;
    plate += (pigment(tint + 0.17) + vec3(0.31)) * (0.21 + 1.84 * light) * slit;
    return plate * gate;
}

// Fractures in the obsidian pavement catch glancing light from above.
vec3 tessellate(vec3 sky, vec2 uv, float t, float tint, float lamp) {
    float z = 1.0 / (max(-uv.y, 0.0) + 0.17);
    vec2 p = vec2(uv.x * z + 0.61 * sin(t), 1.52 * z + 0.45 * cos(2.0 * t));
    vec2 id = floor(p);
    float v = seedAt(id);
    vec2 gap = fract(p) - vec2(0.5);
    float cut = abs(gap.y - (v * 1.36 - 0.68) * gap.x - 0.17 * v);
    float d = min(0.5 - max(abs(gap.x), abs(gap.y)), cut);
    float aa = max(0.013, 1.32 * z * z / (resolution.y * zoom));
    float groove = bell(d / aa) * min(1.0, 0.037 / aa);
    float spec = bell(4.3 * (uv.x - lamp + 0.28 * (v - 0.5)));
    float wave = ridge(cos(3.56 * length(p) - 5.0 * t));
    float shine = 0.04 + 0.47 * spec + 0.37 * wave;
    vec3 glass = pigment(tint - 0.162 + 0.12 * v) * (0.035 + 0.4 * spec + 0.18 * v * v);
    glass += pigment(tint) * (0.28 + 2.01 * shine) * groove;
    glass += (vec3(0.18) + pigment(tint + 0.09)) * shine * bell(47.0 * (d - 0.056));
    return mix(sky, glass, smoothstep(0.0, 0.127, -uv.y));
}

vec3 colonnade(vec3 sky, vec2 uv, float t, float tint) {
    vec3 eye = vec3(0.73 * sin(t), 0.113 * cos(2.0 * t), 0.39 * sin(2.0 * t));
    vec3 rd = vec3(uv, 1.62);
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.3);
        rd = rigDirection(vec3(rd.xy * rigFov(), rd.z), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
        if (rd.z < 0.001) { return sky; }
    }
    vec2 dir = normalize(rd.xz);
    float pitch = 1.53;
    float nearest = 128.0;
    vec3 result = sky;
    for (int row = 0; row < 4; row++) {
        float layer = float(row);
        float z = 2.51 + 1.39 * layer;
        if (rigChanged() && z <= eye.z) { continue; }
        float x = eye.x + (z - eye.z) * rd.x / rd.z;
        float id = floor(x / pitch + 0.39 * layer);
        for (int j = 0; j < 2; j++) {
            float index = id + float(j);
            float seed = seedAt(vec2(index, layer + 13.1));
            vec2 centre = vec2((index - 0.39 * layer) * pitch, z);
            vec2 delta = centre - eye.xz;
            float radius = 0.087 + 0.118 * seed;
            float proj = dot(delta, dir);
            float radial = dot(delta, vec2(dir.y,-dir.x));
            float disc = radius * radius - radial * radial;
            if (disc <= 0.0) { continue; }
            float entry = (proj - sqrt(disc)) / length(rd.xz);
            if (entry >= nearest) { continue; }
            vec3 pos = eye + entry * rd;
            vec2 n = (pos.xz - centre) / radius;
            float a = atan(n.x, -n.y + 0.00001);
            float light = max(0.0, dot(n, vec2(-0.76, -0.649)));
            float spec = ridge(cos(a - 0.47 * sin(t + layer) + 0.52));
            float band = 0.5 + 0.5 * cos(3.19 * pos.y + 2.17 * index - 3.0 * t);
            float groove = bell(6.4 * sin(a * 8.0 + 1.8 * pos.y));
            float wrap = 0.5 + 0.5 * cos(15.1 * pos.y + 3.0 * a - 4.0 * t);
            vec3 stone = pigment(tint + 0.17 * seed) * (0.031 + 0.18 * light + 0.13 * groove);
            stone += (pigment(tint + 0.42) + vec3(0.11)) * (0.19 + band) * (0.33 * spec + groove * wrap);
            nearest = entry;
            result = mix(stone, sky, min(0.79, 0.07 + 0.166 * layer));
        }
    }
    return result;
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);
    vec2 vista = p;
    vec2 windowUV = p;

    vec2 drift = vec2(0.39 * sin(2.0 * t), 0.031 * cos(3.0 * t));
    p = (p - drift) * (1.043 + 0.1 * 0.18);
    vec2 vault = rot(p + 0.57 * drift, -0.44 * cos(2.0 * t));
    float shaft = abs(vault.x + 0.158 * sin(4.23 * vault.y - 3.0 * t));
    float ladder = ridge(cos(19.0 * vault.y - 8.0 * t + 3.36 * shaft));
    float beacon = ridge(cos(4.7 * shaft + 3.0 * t));
    col = pigment(0.211) * (0.069 + 0.28 * beacon) * (0.46 + ladder);
    col += pigment(-0.11) * (0.11 + 0.35 * glow) * bell(8.0 * (shaft - 0.85));
    col += pigment(0.063) * 0.27 * bell(2.11 * shaft);
    for (int j = 1; j < 18; j++) {
        float rung = TAU * float(j) / 18.0;
        vec3 left = texelFetch(pathTex, ivec2(48 + j, 0), 0).xyz;
        vec3 right = texelFetch(pathTex, ivec2(48 + j, 1), 0).xyz;
        if (max(left.z, right.z) >= 3.25) { continue; }
        float spark = ridge(cos(1.83 * rung - 5.0 * t));
        vec2 pearl = mix(left.xy, right.xy, pulse(2.0 * rung - 5.0 * t));
        col += neon(segment(p, left.xy, right.xy), 0.008, 0.15 + 0.041 * rung) * (0.44 + spark);
        col += neon(length(p - pearl), 0.019 + 0.016 * spark, -0.13) * (0.79 + 0.84 * spark);
    }
    vec3 hall = pigment(0.119) * (0.18 + 0.66 * bell(1.8 * vista.x));
    vec2 hallWindow = windowUV;
    if (rigChanged()) { hallWindow = rigLayerUV(windowUV, 3.3, 10.0); }
    hall += gallery(rot(hallWindow, 0.0), t, -0.021, 4.0) * 0.31;
    hall = colonnade(hall, rot(vista, 0.137 * sin(t)), t, -0.122);
    hall = tessellate(hall, vista + vec2(0.0, 0.51), t, -0.048, drift.x);
    col = 0.64 * col + hall;

    if (rigChanged() || length(p) < 1.59) {
        // Keep both emissive strands visible through the crossing.
        float transmission = 1.0;
        vec3 radiance = vec3(0.0);
        for (int j = 0; j < 2; j++) {
            float aura = 0.0;
            float nearest = 1000.0;
            float radial = 10.0;
            float span = 1.0;
            float z = 0.0;
            float flow = 0.0;
            vec2 local = vec2(0.0);
            vec2 tangent = vec2(1.0, 0.0);
            float strand = float(j);
            vec3 prev = texelFetch(pathTex, ivec2(0, j), 0).xyz;
            for (int i = 1; i <= 47; i++) {
                vec3 next = texelFetch(pathTex, ivec2(i, j), 0).xyz;
                vec2 axis = next.xy - prev.xy;
                // Skip spans outside the support of the widest halo.
                vec2 gapToBox = abs(p - 0.5 * (next.xy + prev.xy)) - 0.5 * abs(axis);
                float support = 0.313;
                if (rigChanged()) {
                    if (max(prev.z, next.z) >= 3.25) { prev = next; continue; }
                    float widest = 1.33 * (0.044 + 0.014 * 0.18) * (1.0 + 0.393 * max(prev.z, next.z));
                    support = max(support, 2.53 * widest / rigFov());
                }
                if (max(gapToBox.x, gapToBox.y) < support) {
                    float along = clamp(dot(p - prev.xy, axis) / max(dot(axis, axis), 0.000001), 0.0, 1.0);
                    vec3 samplePos = mix(prev, next, along);
                    vec2 offset = p - samplePos.xy;
                    float d = length(offset);
                    float f = (float(i - 1) + along) / 47.0;
                    float width = 1.33 * (0.044 + 0.014 * 0.18) * (1.0 + 0.393 * samplePos.z);
                    if (rigChanged()) { width = max(0.0001, width / rigFov()); }
                    float gap = d - width;
                    float falloff = 1.0 / (1.0 + 75.0 * dot(offset, offset));
                    aura += max(0.0, falloff * falloff - 0.0144) * length(axis);
                    float score = gap - 0.071 * (1.0 - smoothstep(-0.014, 0.0, gap)) * max(0.0, 1.11 + samplePos.z);
                    // Make a shared endpoint choose the same tangent on both backends.
                    if (score + 0.000001 < nearest) {
                        nearest = score;
                        radial = d / width;
                        span = width;
                        z = samplePos.z;
                        flow = f;
                        local = offset / width;
                        tangent = axis;
                    }
                }
                prev = next;
            }
            float pixel = 2.0 / (resolution.y * zoom);
            float aa = max(0.018, 0.68 * pixel / span);
            float pulseLight = ridge(cos(TAU * flow * 3.0 - 8.0 * t + 0.5 * TAU * strand));
            float tint = strand * 0.407 + 0.081 * sin(TAU * flow + 3.0 * t) + 0.067 * z;
            float weight = 0.21 + 0.83 * smoothstep(-0.62, 0.46, z);
            float bank = dot(local, vec2(-tangent.y, tangent.x)) / max(length(tangent), 0.0001);
            float arcPhase = TAU * flow;
            // A standing wave opens gaps in the transverse rungs at its nodes.
            float nodes = sin(4.0 * arcPhase + 1.26 * sin(3.0 * t + 3.7 * z));
            float sweep = bank * (1.19 - 0.53 * nodes) - 0.34 * sin(5.0 * arcPhase - 3.0 * t);
            float fibres = sin(18.0 * arcPhase + 2.65 * sweep * sweep - 5.0 * t);
            float accent = bell((abs(sweep) - 0.71 * abs(nodes)) / (aa + 0.084));
            float energy = 0.24 + nodes * nodes + 1.21 * pulseLight;
            float prism = 0.21 * sweep + 0.15 * nodes;
            float veil = (1.0 - smoothstep(1.13, 2.46, radial)) * bell(0.94 * sweep);
            float threads = bell(fibres / (0.19 + 2.64 * aa)) / (1.0 + 6.4 * aa);
            float foldLight = (0.32 + 0.68 * veil) * accent / (1.0 + 3.1 * aa);
            vec3 emission = pigment(tint + prism) * veil * (0.17 + 1.81 * threads);
            emission += (pigment(tint + 0.093 - 0.42 * prism) + vec3(0.57)) * (1.73 * foldLight);
            emission += vec3(0.81 * threads * veil * pulseLight);
            float fade = 1.0 - smoothstep(1.39, 2.53, radial);
            transmission *= 1.0 - 0.42 * veil * weight;
            radiance += emission * (0.82 * weight) * (0.34 + energy) * fade;
            // The halo integrates over arc length, so it remains continuous across joints.
            radiance += pigment(0.14 + 0.086 * sin(3.0 * t + 3.0 * p.x)) * (0.13 + 0.69 * glow) * aura;
            radiance += pigment(tint) * (0.12 + 0.29 * glow) * (0.07 + 0.43 * pulseLight) * (1.0 - smoothstep(0.93, 1.84, radial));
        }
        col = col * transmission + radiance;
    }


    // Carry linear light and coverage separately until the final resolve.
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
