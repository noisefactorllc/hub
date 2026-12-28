#version 300 es
precision highp float;
const bool nmExtendedColor = false;

// Linear Display P3 to linear sRGB (D65).
vec3 nmP3Linear(vec3 c) {
    return vec3(dot(c.rg, vec2(1.22493995, -0.224940095)),
                dot(c.rg, vec2(-0.042056822, 1.04205693)),
                dot(c, vec3(-0.019637657, -0.078635984, 1.09827363)));
}


uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
uniform sampler2D inputTex;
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
    if (nmExtendedColor) { return nmP3Linear(dye * dye + vec3(0.016, 0.008, 0.028)); }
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

    // Mirror at the source edges before shading in straight color.
    vec2 v = p;
    v.x += 0.32 * sin(t) * v.y;
    v.y += 0.21 * sin(2.0 * t) * v.x;
    vec2 grid = vec2(v.x + v.y * 0.57735, v.y * 1.1547) * (2.04 + 0.52 * cos(t));
    vec2 pane = fract(grid) - vec2(0.5);
    float side = 2.0 * step(0.0, pane.x + pane.y) - 1.0;
    float wave = sin(dot(floor(grid), vec2(1.37, 2.71)) - 3.0 * t + 0.79 * sin(t - length(floor(grid))));
    vec2 q = p + (0.23 + 0.42 * 0.18) * rot(pane, 1.36 * wave + side * 0.24 * 1.4);
    q += side * vec2(0.18, 0.117) * wave;
    vec2 ratio = vec2(resolution.y / resolution.x, 1.0);
    vec2 sourceUV = vec2(0.5) + q * ratio * 0.5;
    vec2 uv = vec2(1.0) - abs(fract(sourceUV * 0.5) * 2.0 - vec2(1.0));
    vec4 sampleColor = texture(inputTex, uv);
    vec3 base = sampleColor.rgb / max(sampleColor.a, 0.000001);
    float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
    float boundary = min(0.5 - max(abs(pane.x), abs(pane.y)), abs(pane.x + pane.y));
    float tint = 0.169 * luma + 0.067 * sin(t);
    float ink = bell(12.0 * boundary);
    col = base * (1.08 + 0.36 * luma);
    col += pigment(tint) * ink * (0.079 + 0.16 * 0.16);
    col *= 0.84 + 0.21 * side + 0.14 * wave;
    col += pigment(0.12 * side) * 0.126 * ridge(cos(8.0 * pane.x - t)) * pulse(wave * 3.0);
    col += neon(boundary, 0.009 + 0.009 * 0.16, 0.175 * side + 0.15 * wave) * (0.172 + 0.82 * luma);

    // A second virtual facet is visible through the bevel.
    vec2 faceUV = sourceUV + vec2(wave, -side) * ratio * 0.083;
    vec4 face = texture(inputTex, vec2(1.0) - abs(fract(faceUV * 0.5) * 2.0 - vec2(1.0)));
    float bevel = bell(17.0 * (boundary - 0.093));
    float vis = min(1.0, face.a / max(sampleColor.a, 0.000001));
    col = mix(col, face.rgb * (1.92 / max(face.a, 0.000001)), bevel * 0.51 * vis);

    float plane = min(0.5 - abs(pane.x), 0.5 - abs(pane.y));
    float diagonal = abs(pane.x + pane.y) * 0.707;
    float facet = min(plane, diagonal);
    float chamfer = 0.032 + 0.011 * wave;
    float rake = ridge(cos(3.3 * pane.y - 1.98 * pane.x + 4.0 * t + 2.2 * wave + side));
    float rim = bell(134.0 * (facet - chamfer));
    float catchLight = bell(47.0 * (plane - diagonal)) * bell(6.1 * (plane - 0.041));
    col *= 0.29 + 0.71 * smoothstep(0.0, chamfer, facet);
    col += (pigment(0.23 * side - 0.12 * wave) + vec3(0.27)) * (rim + 2.5 * catchLight) * (0.064 + rake * (1.62 + 0.16));

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    if (nmExtendedColor) { fragColor = vec4(clamp(col, vec3(-128.0), vec3(128.0)), sampleColor.a); return; }
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), sampleColor.a);
}
