#version 300 es
precision highp float;
precision highp sampler2D;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
uniform sampler2D branchTex;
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

float bell(float x) {
    return 1.0 / (1.0 + x * x);
}

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float crest(float x) {
    float u = clamp(x, 0.0, 1.0);
    float q = u * u * u;
    return q * q;
}

vec3 pigment(float tint) {
    vec3 dye = vec3(0.5) + 0.5 * cos(TAU * (vec3(hue + tint) + vec3(0.0, 0.67, 0.33)));
    return dye * dye + vec3(0.016, 0.008, 0.028);
}

// Continuous caustics in world space keep the reflected pattern attached.
float cascade(vec3 point, float t) {
    vec3 q = point;
    float f = 0.0;
    float a = 0.58;
    for (int i = 0; i < 4; i++) {
        q = q.yzx * 1.73 + sin(q.zxy + t) * 0.91 + vec3(0.81, 1.39, 2.62);
        f += a * dot(sin(q), cos(q.yzx)) * 0.47;
        a *= 0.56;
    }
    return f;
}

vec3 drift(vec3 d, float t, float tint) {
    vec3 v = 2.7 * d + vec3(0.19 * sin(2.0 * t + 1.56 * d.y), 0.28, 0.57 * sin(t - 1.83 * d.x));
    float a = cascade(v, t);
    float b = cascade(v * 1.86 + a, -t);
    float dust = bell(5.71 * (d.y + 0.53 * a - 0.27 * b));
    vec3 light = pigment(tint + 0.18 * b) * (0.17 + 0.14 * a + 0.48 * dust);
    light += pigment(tint + 0.41 + 0.13 * a) * (0.21 + 0.55 * dust) * (0.34 + b * b);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        vec2 grid = d.xy * (31.0 + 46.0 * k) + vec2(sin(k + t), cos(t - k)) * (1.21 + k * 0.81);
        vec2 id = floor(grid);
        float seed = fract(dot(id, vec2(0.43521, 0.7813)) + 0.076 * k);
        vec2 off = 0.5 + 0.33 * sin(vec2(131.0, 248.0) * seed);
        vec2 q = fract(grid) - off;
        float sparkle = crest(cos(41.0 * seed - t));
        light += (vec3(0.35) + pigment(tint + seed)) * (0.34 + 0.16) * sparkle * bell(28.0 * length(q));
    }
    return light;
}

// Integrate the light along a tapering fibre. Keep the closest point on
// the finite segment so adjacent fibres meet even at grazing angles.
vec2 fibre(vec3 ro, vec3 rd, vec3 a, vec3 b, float width, float limit) {
    vec3 root = a - ro;
    vec3 axis = b - a;
    vec3 across = axis - rd * dot(axis, rd);
    float u = clamp(-dot(root, across) / max(0.000001, dot(across, across)), 0.0, 1.0);
    vec3 point = root + axis * u;
    float z = dot(point, rd);
    vec3 gap = point - rd * z;
    float r = width * (1.0 - 0.37 * u);
    float blur = 0.61 * abs(z) / (resolution.y * zoom);
    if (rigChanged()) { blur *= rigFov(); }
    float d2 = dot(gap, gap);
    float core = r * (r + blur) / (d2 + (r + blur) * (r + blur));
    float halo = r * r / (d2 + 29.0 * r * r);
    float through = smoothstep(0.0, 0.061, min(z, limit - z));
    float veil = through * (1.0 - smoothstep(0.018, 0.033, d2)) / (0.7 + 0.27 * abs(z));
    return vec2(core, halo) * veil;
}

// Fork addresses share a common ancestor. The two remaining branch
// lengths, terminal filaments and their halos fit inside its culling bound.
vec4 traceCrown(vec3 ro, vec3 rd, float limit, float t) {
    vec3 emission = vec3(0.0);
    float extinction = 0.0;
    for (int groupId = -1; groupId < 8; groupId++) {
        // The first group holds the trunk and its first two generations.
        if (groupId >= 0) {
            vec3 joint = texelFetch(branchTex, ivec2(3 * (7 + groupId) + 2, 0), 0).xyz;
            // 0.762 * (exp(-0.801) + exp(-1.068)) + sqrt(0.15) < 1.
            vec3 miss = cross(rd, joint - ro);
            if (dot(miss, miss) > 1.01) { continue; }
        }
        for (int j = 0; j < 7; j++) {
            int i = j;
            if (groupId >= 0) { i = 8 * (j + 1) - 1 + groupId; }
            vec4 bud = texelFetch(branchTex, ivec2(3 * i + 2, 0), 0);
            vec3 toBud = bud.xyz - ro;
            float depth = dot(rd, toBud);
            vec3 offset = toBud - rd * depth;
            float gap2 = dot(offset, offset);
            vec4 origin = texelFetch(branchTex, ivec2(3 * i, 0), 0);
            float bound = max(0.40, origin.w + 0.19);
            if (gap2 > bound * bound || depth < -bound || depth > limit + bound) { continue; }
            vec4 dir = texelFetch(branchTex, ivec2(3 * i + 1, 0), 0);
            float k = dir.w;
            vec3 a = origin.xyz - 0.5 * origin.w * dir.xyz;
            float lag = 3.0 * t - 4.61 * origin.y - 1.23 * origin.z;
            float seed = 3.83 * float(i) + 0.47 * sin(lag);
            vec3 fork = vec3(cos(seed), 0.28 * sin(seed + t), sin(seed));
            vec3 side = cross(dir.xyz, fork);
            vec3 mid = origin.xyz + origin.w * (0.12 * side + 0.079 * sin(lag) * fork);
            float r = 0.021 / (1.0 + 0.64 * k);
            vec2 haze = fibre(ro, rd, a, mid, r, limit);
            haze += fibre(ro, rd, mid, bud.xyz, r * 0.63, limit);
            // Split a thinner return path at the elbow. A wave of new
            // capillaries continues past the last stored fork.
            vec3 bow = mid - origin.w * (0.24 * side + 0.076 * fork);
            haze += 0.52 * fibre(ro, rd, a, bow, r * 0.33, limit);
            haze += 0.52 * fibre(ro, rd, bow, bud.xyz, r * 0.27, limit);
            if (k >= 3.0 && gap2 < 0.15) {
                for (int tip = 0; tip < 4; tip++) {
                    float level = float(tip);
                    float wave = seed + level * 2.31 + 0.28 * sin(lag + level);
                    vec3 spread = vec3(cos(wave), 0.59 + 0.43 * sin(wave - t), sin(wave));
                    float reach = 0.061 + 0.041 * bud.w + 0.018 * cos(wave);
                    vec3 apex = bud.xyz + reach * (spread + 0.31 * dir.xyz);
                    haze += fibre(ro, rd, bud.xyz, apex, 0.0041, limit);
                    vec3 barb = mix(bud.xyz, apex, 0.41) + 0.051 * (side * cos(wave) + dir.xyz);
                    haze += 0.82 * fibre(ro, rd, mix(bud.xyz, apex, 0.41), barb, 0.0027, limit);
                }
            }
            float pulse = 0.43 + 0.61 * bud.w + 0.51 * crest(cos(lag));
            vec3 flame = pigment(0.079 + 0.052 * k + 0.16 * sin(lag));
            emission += (flame + vec3(0.23, 0.16, 0.31)) * pulse * (0.97 * haze.x + (2.1 + glow) * haze.y);
            extinction += 0.42 * haze.x;
        }
    }
    float transmit = exp(-extinction);
    return vec4(emission * (0.46 + 0.54 * transmit), transmit);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 ro = vec3(0.0, 0.956, -3.91);
    vec3 rd = normalize(vec3(p.x, p.y - 0.207, 2.19));
    if (rigChanged()) {
        ro = rigOrigin(ro, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.91);
        rd = rigDirection(normalize(vec3(rd.xy * rigFov(), rd.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    vec3 sky = drift(rd, t, 0.153) * 0.51;
    float plane = min(99.0, ro.y / max(0.0001, -rd.y));
    vec2 wave = ro.xz + plane * rd.xz;
    vec4 front = vec4(0.0, 0.0, 0.0, 1.0);
    // Bound the near shore by all fork lengths plus the glow radius.
    if (plane == 99.0 || wave.y > -2.81) {
        front = traceCrown(ro, rd, plane, t);
    }
    vec3 col = front.rgb + sky * front.w;
    if (plane < 99.0 && wave.y < 1.82) {
        float r = length(wave);
        float chop = sin(wave.x * 8.31 + wave.y * 17.0 - t) * cos(wave.y * 13.71 + t);
        float swell = sin(11.7 * r - 3.0 * t + 0.56 * chop);
        float ripple = 0.47 * chop + swell;
        float attenuation = 0.33 + 0.21 * chop + 0.19 * bell(r);
        // A reflection begins at the surface, so a branch in front stays intact.
        vec3 mirror = vec3(wave.x, 0.0, wave.y);
        vec3 bounce = normalize(vec3(rd.x + 0.028 * chop, -rd.y + 0.061 * ripple, rd.z));
        vec4 reflected = traceCrown(mirror, bounce, 99.0, t);
        float light = crest(cos(24.0 * r + 0.81 * chop - 6.0 * t));
        vec3 water = pigment(0.296) * (0.069 + 0.09 * swell + 0.057 * chop);
        water += pigment(0.131) * (0.47 + 0.16) * light * bell(1.38 * r);
        water += pigment(0.073) * (0.021 + 0.13 * crest(chop)) * bell(2.1 * wave.x);
        float shore = 1.0 - smoothstep(-0.12, 1.82, wave.y);
        vec3 surface = mix(water, reflected.rgb + sky * reflected.w, attenuation);
        surface += pigment(0.156) * 0.24 * bell(14.0 * (p.y + 0.317));
        col = front.rgb + front.w * mix(sky, surface, shore);
    }
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
