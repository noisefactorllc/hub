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

vec3 turn(vec3 q, float yaw, float pitch) {
    vec2 v = rot(q.xz, yaw);
    return vec3(v.x, rot(vec2(q.y, v.y), pitch));
}

// The mantle turns inside out along a fluted lip. Growth bands wrap
// continuously around the bore and diffuse into the submerged back wall.
vec4 mantle(vec3 w, float t) {
    vec3 p = w * 1.117 - vec3(0.0, 0.06552, 0.0);
    float swell = 2.0 * t - 1.47 * p.x + 2.23 * p.z;
    vec2 q = p.xy - vec2(0.16 * sin(t + 1.43 * p.z), 0.56 + 0.14 * sin(swell));
    q.y *= 1.21;
    float r = length(q);
    float a = atan(q.y, q.x + 0.00001);
    float flare = p.z + 0.18 * sin(3.0 * a + t) + 0.093 * cos(5.0 * a - 2.0 * t);
    float rib = sin(13.0 * a + 1.31 * flare + 0.77 * sin(5.0 * a - t));
    float margin = 0.94 + 0.131 * sin(4.0 * a + 2.0 * t) + 0.076 * rib;
    float lip = r - margin;
    float wall = flare + 0.42 - 0.69 * lip * lip - 0.23 * cos(2.0 * a - t);
    float arc = length(vec2(lip, wall * 0.91));
    float pore = arc - (0.37 + 0.058 * rib + 0.047 * cos(2.0 * swell));
    float slit = -wall + 0.21 * lip - 0.089 - 0.147 * rib;
    float seam = atan(wall, lip + 0.00001);
    float striation = cos(17.0 * seam + 2.7 * rib - swell);
    float nacre = abs(pore + 0.009 * striation) - 0.026;
    float roll = max(0.046 - abs(nacre - slit), 0.0);
    float distanceToLip = max(nacre, slit) + roll * roll / 0.184;
    return vec4(max((0.27 - r) * 0.69, 0.332 * distanceToLip), seam, rib, a);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 ray = normalize(vec3(p, 2.33));
    vec3 rayEye = vec3(0.19 * sin(2.0 * t), 0.69, -3.37);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.37);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    float turnAngle = 0.21 * sin(t);
    vec3 o = turn(rayEye, turnAngle, -0.13 + 0.18 * cos(t));
    vec3 d = turn(ray, turnAngle, -0.13 + 0.18 * cos(t));
    // Split the shafts through moving water above the open shell.
    float depth = max(0.27, 1.79 - ray.y * 2.53);
    float u = (p.x + 0.71 * sin(t)) / depth;
    float noise = cascade(ray * vec3(4.1, 5.4, 1.1), t);
    float shaft = cos(14.0 * u + 2.31 * sin(7.3 * u + t) + 1.23 * noise);
    float caustic = crest(cos(37.0 * u + 3.23 * shaft + 3.7 * noise + t));
    vec3 sky = drift(ray * vec3(1.12, 2.13, 0.71), t, 0.621) * 0.61;
    sky += (pigment(0.843) + vec3(0.16)) * (0.068 + 0.064 * shaft + 0.37 * caustic * bell(noise * 2.1)) / (depth * depth + 0.31);
    vec3 col = sky;
    float axial = dot(vec3(0.0, 0.56, 0.0) - o, d);
    float z = max(0.001, axial - 1.96);
    float farZ = axial + 2.0;
    float pixel = max(0.00054, 1.84 / (resolution.y * zoom));
    if (rigChanged()) { pixel *= rigFov(); }
    float closest = 2.0;
    vec4 hit = vec4(1.0);
    for (int i = 0; i < 65; i++) {
        vec4 surface = mantle(o + z * d, t);
        if (surface.x < hit.x) { hit = surface; closest = z; }
        if (surface.x < pixel * 0.28 || z > farZ) { break; }
        z += surface.x * 0.81;
    }
    float scattered = bell(18.6 * hit.x);
    col += (pigment(0.793) + vec3(0.18)) * scattered * (0.14 + 0.21 * glow);
    if (hit.x < 1.21 * pixel && closest < farZ) {
        vec3 pos = o + d * closest;
        vec2 e = vec2(1.0, -1.0) * max(0.0019, pixel * 1.18);
        vec3 grad = e.xyy * mantle(pos + e.xyy, t).x + e.yyx * mantle(pos + e.yyx, t).x
            + e.yxy * mantle(pos + e.yxy, t).x + e.xxx * mantle(pos + e.xxx, t).x;
        vec3 n = grad / max(0.000001, length(grad));
        vec3 reflected = reflect(d, n);
        float ao = smoothstep(0.0, 0.059, mantle(pos + 0.173 * n, t).x);
        vec3 key = normalize(vec3(-0.44 + 0.32 * sin(2.0 * t), 0.71, -0.52));
        float light = 0.19 + 0.81 * max(0.0, dot(key, n));
        float silver = crest(dot(key, reflected));
        float facing = clamp(-dot(d, n), 0.0, 1.0);
        float fresnel = 1.0 - facing;
        float grain = cascade(pos * vec3(6.7, 4.1, 3.6), t);
        float growth = 11.0 * hit.y + 2.36 * hit.z + 0.87 * grain - 2.0 * t;
        float strata = bell(17.0 * cell(3.0 * growth / TAU)) * smoothstep(0.21, 0.92, facing);
        float caustics = bell(5.61 * (reflected.x + 0.16 * sin(9.81 * reflected.z + t)));
        float thickness = 0.171 * cos(growth) + 0.177 * fresnel + 0.064 * grain;
        vec3 enamel = mix(pigment(0.886 + thickness), vec3(0.91, 0.87, 1.0), 0.33 + 0.18 * strata);
        vec3 interior = pigment(0.687 + 0.09 * sin(hit.w + 2.0 * t)) * (0.28 + caustics);
        vec3 film = enamel * (light + 0.36 * strata) * (0.36 + 0.67 * ao) + interior * fresnel;
        film += vec3(0.89, 0.94, 1.0) * (1.21 * silver * silver + 0.43 * caustics + 0.16 * caustic);
        film += drift(reflected, t, 0.821) * (0.11 + 0.31 * fresnel);
        col = mix(col, film, 1.0 - smoothstep(0.27, 1.21, hit.x / pixel));
    }
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
