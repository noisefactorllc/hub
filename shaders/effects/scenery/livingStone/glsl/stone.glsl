#version 300 es
precision highp float;
precision highp int;

// Living Stone: a pierced stone, and inside it the next one. That one grows until it takes the
// place of the first, and by then the one after it stands inside. One loop is one stone.
// 64 slices of 64 by 64: how deep each point lies, with the surface at 0.5, and beside that the way
// out of the stone.

uniform float time;
uniform float twist;

layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 geoOut;

const vec3 BOX = vec3(1.0, 1.3, 1.0);
const vec3 HALF = vec3(0.72, 1.2, 0.72);
const float WALL = 0.2;

// The farther of two distances, with a round edge of this width where they meet.
float smoothMax(float a, float b, float width) {
    float near = max(width - abs(a - b), 0.0) / width;
    return max(a, b) + near * near * width * 0.25;
}

// A block with curved sides on the ground, less so much on every side.
float block(vec3 p, float less) {
    vec3 q = (p - vec3(0.0, HALF.y, 0.0)) / (HALF - less);
    q *= q;
    q *= q * q;
    return (pow(q.x + q.y + q.z, 1.0 / 6.0) - 1.0) * (HALF.x - less);
}

// It grows and turns until its age is 1, and its two openings widen a little longer.
float stone(vec3 p, float age) {
    float size = max(smoothstep(0.0, 1.0, age), 0.02);
    p.y -= (WALL - 0.05) * (1.0 - size);
    p /= size;
    float way = radians(-90.0 * pow(1.0 - size, 1.5));
    p.xz = vec2(p.x * cos(way) - p.z * sin(way), p.x * sin(way) + p.z * cos(way));
    float open = mix(0.22, 0.5, smoothstep(0.0, 1.3, age));
    float low = length(p.yz - vec2(1.02, 0.0)) - open * 0.95;
    float high = length(p.xy - vec2(0.0, 1.56)) - open * 1.05;
    // As long as it is small its walls would be thinner than a cell. So it is solid at first.
    float inside = min(block(p, WALL), min(low, high)) + max(0.6 - 2.0 * size, 0.0);
    return smoothMax(block(p, 0.0), -inside, 0.12) * size;
}

// The density at a place in the volume, from -1 to 1 on each side.
float density(vec3 at) {
    vec3 p = at * BOX;
    float turn = radians(twist) * 0.5 * p.y / HALF.y;
    p.xz = vec2(p.x * cos(turn) - p.z * sin(turn), p.x * sin(turn) + p.z * cos(turn));
    p.y += HALF.y;
    float depth = -min(stone(p, time + 1.0), stone(p, time));
    return 0.5 + 4.0 * depth;
}

void main() {
    ivec2 cell = ivec2(gl_FragCoord.xy);
    vec3 at = vec3(cell.x, cell.y % 64, cell.y / 64) / 31.5 - 1.0;
    float d = density(at);
    // The differences to the next cells, as synth3d/shape3d takes them.
    vec2 next = vec2(2.0 / 64.0, 0.0);
    vec3 gradient = (vec3(density(at + next.xyy), density(at + next.yxy), density(at + next.yyx)) - d) * 64.0;
    vec3 normal = normalize(-gradient + vec3(1e-6));
    fragColor = vec4(vec3(d), 1.0);
    geoOut = vec4(normal * 0.5 + 0.5, d);
}
