#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 fullResolution;
uniform int outputMode;
uniform float zoom;
uniform float rotation;
uniform float form;
uniform float spread;
uniform float detail;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PI = 3.14159265359;

float grainHash(uvec2 q) {
    uint bits = q.x * 1597334677u + q.y * 3812015801u;
    bits = (bits ^ (bits >> 16u)) * 2246822519u;
    bits = (bits ^ (bits >> 13u)) * 3266489917u;
    return float((bits ^ (bits >> 16u)) & 16777215u) / 16777216.0;
}

// Bias integer lattice addresses by half a cell so reciprocal rounding cannot cross a repeat boundary.
float grainAt(vec2 ij, vec2 period) {
    vec2 q = ij - period * floor((ij + vec2(0.5)) / period);
    return grainHash(uvec2(q));
}

float an(vec2 p, vec2 rate) {
    vec2 q = p * rate;
    vec2 i = floor(q);
    vec2 u = fract(q);
    vec2 w = u * u * (vec2(3.0) - 2.0 * u);
    float a = mix(grainAt(i, rate), grainAt(i + vec2(1.0, 0.0), rate), w.x);
    float b = mix(grainAt(i + vec2(0.0, 1.0), rate), grainAt(i + vec2(1.0), rate), w.x);
    vec2 footprint = rate / (zoom * fullResolution);
    return mix(mix(a, b, w.y), 0.5, smoothstep(0.48, 1.6, max(footprint.x, footprint.y)));
}

float n(vec2 p, float rate) {
    return an(p, vec2(rate));
}


float wave(float x) {
    return 0.5 + 0.5 * cos(TAU * x) * (1.0 - smoothstep(0.24, 0.62, fwidth(x)));
}

float ridge(float x, float w) {
    float span = fwidth(x);
    float width = max(0.0001, sqrt(w * w + 0.17 * span * span));
    float k = (fract(x + 0.5) - 0.5) / max(width, 0.00001);
    return mix(exp(-k * k) * w / width, min(1.0, w * 1.77245), smoothstep(0.23, 0.66, span));
}

// R stores relief, G the body pigment, B the second material and A the local fibre direction.
vec4 surfaceField(vec2 p, float px) {
    float heft = an(p, vec2(13.0, 4.0));
    float drift = n(p, 3.0) - 0.5;
    vec2 q = p + vec2(0.06 * drift, 0.0);
    float incision = q.x * 16.0 + q.y * 5.0 + (0.22 + form * 0.94) * heft;
    float edge = abs(fract(incision + 0.5) - 0.5);
    float pressure = smoothstep(0.14, 0.76, an(q, vec2(24.0, 4.0)));
    float cut = max(0.0, 1.0 - edge / (0.13 + 0.27 * spread)) * pressure;
    float raised = ridge(incision - 0.13 - 0.27 * spread, 0.05) * pressure;
    float grain = an(q, vec2(96.0, 8.0));
    float ring = wave(11.0 * q.x - q.y + heft);
    float shards = smoothstep(0.68, 0.91, grain);
    float h = 0.51 - 0.34 * cut + 0.072 * ring + 0.067 * raised + detail * (0.05 * grain - 0.05 * shards);
    float tint = 0.28 + 0.28 * ring + 0.38 * grain - 0.21 * cut;
    return vec4(h, tint, raised * 0.67 + cut * 0.21, 1.57 + 0.19 * drift);
}

vec4 renderAt(vec2 coord) {
    vec2 plane = coord / fullResolution - vec2(0.5);
    if (outputMode == 0) {
        plane = (coord - 0.5 * fullResolution) / fullResolution.y;
        vec3 offset = -viewMatrix[3].xyz;
        vec3 eye = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
        vec3 localRay = vec3(2.0 * plane * viewTanHalfFov, -1.0);
        vec3 ray = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
        float side = 2.0 * step(0.0, eye.z) - 1.0;
        float facing = -side * ray.z;
        float distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
        plane = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    }
    float a = rotation * (PI / 180.0);
    vec2 p = vec2(0.5) + (cos(a) * plane + sin(a) * vec2(-plane.y, plane.x)) / zoom;
    float px = max(length(dFdx(p)), length(dFdy(p)));
    vec4 field = surfaceField(p, px);
    vec2 stockUV = p + 0.017 * vec2(field.r, field.g);
    float tooth = an(stockUV, vec2(87.0, 11.0)) - 0.5;
    float flecks = an(stockUV, vec2(175.0, 32.0)) - 0.5;
    float finishGrain = detail * (0.82 * tooth + 0.63 * flecks);
    field.r += 0.053 * finishGrain;
    field.g += 0.164 * finishGrain;
    return vec4(clamp(field.xyz, vec3(0.0), vec3(1.0)), field.w - a);
}

void main() {
    fragColor = renderAt(gl_FragCoord.xy);
}
