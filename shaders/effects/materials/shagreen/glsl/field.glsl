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
    float pull = n(p,4.0)-0.5;
    vec2 skinUV = p+vec2(pull,n(p,5.0)-0.5)*0.024;
    vec3 beads = cell(skinUV,25.0);
    float bias = an(p,vec2(4.0,10.0));
    float crown = smoothstep(0.015,0.19+0.13*spread,beads.y);
    float radiusB = 0.20+0.17*beads.z+0.046*bias;
    float dome = crown*(1.0-smoothstep(0.035,radiusB+0.26,beads.x));
    float polish = smoothstep(0.47,0.91,dome);
    float pores = n(p,63.0);
    float relief = 0.21+0.11*pull+0.10*crown+(0.22+0.22*form)*dome+0.07*detail*pores*(1.0-polish);
    float shade = 0.22+0.29*crown+0.25*bias+0.14*pores+0.08*pull;
    return vec4(relief,shade,polish*(0.33+0.44*beads.z+0.19*bias),0.13+0.67*pull);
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
