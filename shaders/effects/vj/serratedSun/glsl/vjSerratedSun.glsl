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

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    float advance = (8.0 * t + 0.79 * sin(3.0 * t)) / TAU;
    vec2 eye = p - vec2(0.151 + 0.059 * cos(2.0 * t), 0.037 * sin(3.0 * t));
    float r = length(eye);
    float a = angleOf(eye);
    float eclipse = 0.117 + 0.025 * cos(3.0 * t) + 0.022 * 0.18;
    float corona = 0.58 + 0.42 * cos(17.0 * a + 2.0 * t + 1.87 * sin(7.0 * a - t + 0.69 * cos(3.0 * t + 2.0 * a)));
    col = pigment(-0.094) * (0.092 + (0.84 + corona) * bell(4.7 * r));
    vec3 gearEye = vec3(0.0);
    vec3 gearRay = normalize(vec3(eye, 2.61));
    if (rigChanged()) {
        gearEye = rigOrigin(gearEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 2.61);
        gearRay = rigDirection(normalize(vec3(gearRay.xy * rigFov(), gearRay.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    for (int i = 0; i < 7; i++) {
        float z = (6.0 - float(i) + fract(-advance)) / 7.0;
        float gate = smoothstep(0.0, 0.126, z) * (1.0 - smoothstep(0.78, 1.0, z));
        float side = cos(0.5 * TAU * (7.0 * z + advance));
        float swing = 0.28 * sin(3.0 * t + 6.0 * z);
        float turn = side*(t+0.24*0.24+0.24*z)+0.23*swing;
        vec2 roll = rot(eye,turn);
        float distanceZ = 2.61*exp(3.62*z-1.41);
        vec3 rd = normalize(vec3(roll,2.61));
        if (rigChanged()) { rd = vec3(rot(gearRay.xy, turn), gearRay.z); }
        vec2 rq = rot(rd.yz,swing);
        vec3 sight = vec3(rd.x,rq);
        vec2 shift = rot(vec2(0.0,distanceZ),swing);
        vec3 center = vec3(0.0,shift);
        if (rigChanged()) {
            vec2 offsetXY = rot(gearEye.xy, turn);
            center -= vec3(offsetXY.x, rot(vec2(offsetXY.y, gearEye.z), swing));
        }
        vec2 q = sight.xy*(center.z/max(0.063,sight.z))-center.xy;
        float ray = angleOf(q);
        // Resolve separate sheets of the solar wind at the depth
        // of each eclipse. Fine threads emerge where the folds pinch.
        float radial = length(q);
        float burn = 3.0 * ray + side * 4.9 * radial + 2.0 * t - 7.0 * z;
        float arc = ray + 0.12 * sin(burn) - 0.48 * side * radial;
        float flare = ridge(cos(7.0 * arc + t + sin(burn)));
        float heat = vaporAt(1.71 * vec2(cos(arc), sin(arc)) + vec2(0.47 * radial, 0.43 * sin(t - radial)));
        float gust = cos(19.0 * arc + 0.8 * sin(6.0 * ray + t));
        float ridgeR = 0.64 + 0.25 * heat + 0.083 * sin(burn) + 0.056 * gust;
        float d = radial - ridgeR;
        float drape = bell(8.0 * d) + 0.43 * bell(11.0 * (d - 0.286 * flare));
        float ribbon = bell(47.0 * (d - 0.031 * sin(burn) - 0.021 * gust));
        float split = ridge(cos(71.0 * arc + 13.1 * d + 2.0 * t));
        float threads = split * (0.19 + 1.26 * flare) * bell(6.0 * (d - 0.14));
        vec3 scatter = pigment(-0.168 + 0.23 * heat) * drape * (0.17 + 0.41 * gust * gust);
        scatter += (pigment(0.058 - 0.11 * gust) + vec3(0.33)) * (ribbon * (0.25 + flare) + threads);
        col = col * (1.0 - 0.42 * gate * drape) + gate * scatter * (1.39 - z) * (0.72 + glow);
        // Keep the same glint on each passing layer when the stack recycles.
        float layerNo = floor(fract((7.0 * z + advance + 0.25) / 8.0) * 8.0);
        vec2 dustGrid = q * 4.7 + 0.18 * vec2(cos(t + layerNo), sin(2.0 * t - layerNo));
        vec3 tileSeed = vec3(floor(dustGrid), layerNo);
        vec3 flicker = fract(tileSeed * vec3(0.195, 0.287, 0.417) + vec3(0.359, 0.73, 0.26));
        flicker = fract((flicker.xxy + flicker.yzz) * (flicker.zyx + vec3(8.17, 5.9, 12.4)));
        vec2 speck = fract(dustGrid) - vec2(0.18) - 0.64 * flicker.xy;
        float radiusDust = 0.038 * (0.43 + 0.86 * flicker.z);
        float blur = length(fwidth(dustGrid)) * 0.48 + 0.027 * bell(9.0 * (z - 0.13));
        float profile = (length(speck * vec2(1.0, 0.57))) / (radiusDust + blur);
        float coverDust = (1.0 - smoothstep(0.43, 1.25, profile)) * radiusDust / (radiusDust + blur);
        float twinkle = smoothstep(0.47, 0.969, flicker.z) * (0.32 + 0.68 * ridge(cos(3.0 * t + 8.0 * flicker.x)));
        col += (pigment(0.014) + vec3(0.39)) * gate * coverDust * twinkle * (0.65 + 0.16) * (1.0 - smoothstep(0.46, 0.76, z));
    }
    col += pigment(-0.031) * (0.51 + 0.81 * corona) * bell((r - eclipse) * 18.0);
    float depthSun = sqrt(max(0.0,1.0-r*r/(eclipse*eclipse)));
    vec3 eclipseSurface = pigment(-0.18)*(0.068+0.26*ridge(cos(36.0*depthSun+11.0*eye.y-2.0*t)));
    col = mix(eclipseSurface,col,smoothstep(eclipse-0.009,eclipse+0.006,r));
    col += neon(r - eclipse, 0.004 + 0.003 * 0.16, 0.028) * corona;

    vec2 solar = vec2(cos(a), sin(a));
    float plumes = vaporAt(solar * (3.6 + r * 1.46) + vec2(sin(t - 4.18 * r), cos(2.0 * t + 3.91 * solar.x)));
    float arcs = bell(86.0 * (r - eclipse - 0.108 * plumes));
    col += (pigment(-0.06) + vec3(0.42)) * arcs * plumes * (1.2 + 0.18);
    col *= 0.59 + plumes;

    // Carry linear light and coverage separately until the final resolve.
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
