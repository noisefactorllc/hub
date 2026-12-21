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

float fb(vec2 p, float rate) {
    return 0.50 * n(p, rate) + 0.27 * n(p + vec2(0.27), rate * 2.0)
        + 0.15 * n(p + vec2(0.13), rate * 4.0) + 0.08 * n(p + vec2(0.51), rate * 8.0);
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

vec3 cell(vec2 p, float frequency) {
    vec2 rate = vec2(frequency);
    vec2 lattice = floor(p * rate);
    vec2 local = fract(p * rate);
    float nearest = 3.0;
    float second = 3.0;
    float id = 0.0;
    for (int j = 0; j < 9; j++) {
        vec2 delta = vec2(float(j % 3), float(j / 3)) - vec2(1.0);
        vec2 ij = lattice + delta;
        vec2 rnd = vec2(grainAt(ij, rate), grainAt(ij + vec2(7.0, 11.0), rate));
        vec2 r = delta + vec2(0.13) + 0.74 * rnd - local;
        float d = dot(r, r);
        second = min(second, max(nearest, d));
        if (d < nearest) {
            nearest = d;
            id = grainAt(ij + vec2(3.0, 1.0), rate);
        }
    }
    return vec3(sqrt(nearest), sqrt(second) - sqrt(nearest), id);
}

// R stores relief, G the body pigment, B the second material and A the local fibre direction.
vec4 surfaceField(vec2 p, float px) {
    float skin = fb(p,6.0)-0.5;
    float biasA = 3.0*(p.x+p.y)+0.115*skin;
    float biasB = 3.0*(p.x-p.y)+0.084*(n(p,5.0)-0.5);
    float pads = (1.0-wave(biasA))*(1.0-wave(biasB));
    float puff = pow(max(0.0001,pads),0.16+0.22*spread);
    float join = ridge(biasA,0.19)*ridge(biasB,0.19);
    float creaseA = ridge(biasA+0.047*sin(TAU*3.0*biasB),0.029);
    float creaseB = ridge(biasB+0.047*sin(TAU*3.0*biasA),0.029);
    float wrinkle = max(creaseA,creaseB);
    vec3 pebble = cell(p+vec2(skin,skin)*0.013,39.0);
    float grain = smoothstep(0.0,0.22,pebble.y);
    float relief = 0.32+(0.20+0.25*form)*puff-0.13*join-0.10*wrinkle+0.061*detail*grain+0.083*skin;
    float shade = 0.41+0.21*puff+0.17*grain+0.28*skin-0.15*join-0.14*wrinkle;
    return vec4(relief,shade,pads*(0.13+0.32*grain),0.785398*(creaseA-creaseB));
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
    float tooth = an(stockUV, vec2(66.0, 55.0)) - 0.5;
    float flecks = an(stockUV, vec2(155.0, 164.0)) - 0.5;
    float finishGrain = detail * (0.82 * tooth + 0.63 * flecks);
    field.r += 0.066 * finishGrain;
    field.g += 0.178 * finishGrain;
    return vec4(clamp(field.xyz, vec3(0.0), vec3(1.0)), field.w - a);
}

void main() {
    fragColor = renderAt(gl_FragCoord.xy);
}
