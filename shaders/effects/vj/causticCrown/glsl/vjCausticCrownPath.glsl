#version 300 es
precision highp float;

uniform float time;
uniform float phase;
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

vec3 rigProject(vec3 point, float focusDistance) {
    vec3 projected = (viewMatrix * vec4(point * (5.0 / focusDistance), 1.0)).xyz;
    return projected * (focusDistance / 5.0) + vec3(0.0, 0.0, focusDistance);
}


const float TAU = 6.28318530718;

vec2 rot(vec2 v, float a) {
    return cos(a) * v + sin(a) * vec2(-v.y, v.x);
}

float ridge(float x) {
    float v = max(0.0, x);
    float v2 = v * v;
    return v2 * v2 * v2;
}

vec3 pathPoint(float a, float t, float side) {
    float lag = t - 0.61 * cos(a) + 0.19 * side;
    float roller = 0.42 * sin(2.0 * a - t) + 0.16 * sin(3.0 * a + lag);
    float flex = 0.21 * cos(5.0 * a - 3.0 * lag) + 0.12 * sin(4.0 * a + lag);
    float ribbon = 2.0 * side - 1.0;
    vec3 q = vec3(1.21 * cos(a) + 0.46 * flex, roller, 0.72 * sin(a));
    q += ribbon * vec3(0.18 * cos(a) * cos(3.0 * a + lag), 0.19 + 0.59 * flex, 0.23 * sin(3.0 * a + lag));
    q = vec3(q.x, rot(q.yz, 0.32 + 0.19 * sin(t + 1.24 * q.x)));
    if (rigChanged()) {
        vec3 projected = rigProject(q, 3.3);
        float magnification = 3.3 / max(0.05, 3.3 - projected.z);
        return vec3(projected.xy * magnification / rigFov(), projected.z);
    }
    float perspective = 3.3 / (3.3 - q.z);
    return vec3(q.xy * perspective, q.z);
}

void main() {
    float t = TAU * fract(time + phase);
    vec2 coord = floor(gl_FragCoord.xy);
    float side = coord.y;
    float intervals = (46.0 + 38.0 * side);
    float u = min(coord.x, intervals) / intervals;
    float angle = TAU * u;
    if (coord.x >= 85.0) {
        angle = (TAU * (coord.x - 85.0) + 4.0 * t) / 7.0;
    }
    fragColor = vec4(pathPoint(angle, t, side), 1.0);
}
