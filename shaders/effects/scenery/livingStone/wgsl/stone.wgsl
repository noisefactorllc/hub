// Living Stone: a pierced stone, and inside it the next one. That one grows until it takes the
// place of the first, and by then the one after it stands inside. One loop is one stone.
// 64 slices of 64 by 64: how deep each point lies, with the surface at 0.5, and beside that the way
// out of the stone.

@group(0) @binding(0) var<uniform> time: f32;
@group(0) @binding(1) var<uniform> twist: f32;

const BOX = vec3f(1.0, 1.3, 1.0);
const HALF = vec3f(0.72, 1.2, 0.72);
const WALL = 0.2;

// The farther of two distances, with a round edge of this width where they meet.
fn smoothMax(a: f32, b: f32, width: f32) -> f32 {
    let near = max(width - abs(a - b), 0.0) / width;
    return max(a, b) + near * near * width * 0.25;
}

// A block with curved sides on the ground, less so much on every side.
fn block(p: vec3f, less: f32) -> f32 {
    var q = (p - vec3f(0.0, HALF.y, 0.0)) / (HALF - less);
    q = q * q;
    q = q * q * q;
    return (pow(q.x + q.y + q.z, 1.0 / 6.0) - 1.0) * (HALF.x - less);
}

// It grows and turns until its age is 1, and its two openings widen a little longer.
fn stone(at: vec3f, age: f32) -> f32 {
    let size = max(smoothstep(0.0, 1.0, age), 0.02);
    var p = (at - vec3f(0.0, (WALL - 0.05) * (1.0 - size), 0.0)) / size;
    let way = radians(-90.0 * pow(1.0 - size, 1.5));
    p = vec3f(p.x * cos(way) - p.z * sin(way), p.y, p.x * sin(way) + p.z * cos(way));
    let open = mix(0.22, 0.5, smoothstep(0.0, 1.3, age));
    let low = length(p.yz - vec2f(1.02, 0.0)) - open * 0.95;
    let high = length(p.xy - vec2f(0.0, 1.56)) - open * 1.05;
    // As long as it is small its walls would be thinner than a cell. So it is solid at first.
    let inside = min(block(p, WALL), min(low, high)) + max(0.6 - 2.0 * size, 0.0);
    return smoothMax(block(p, 0.0), -inside, 0.12) * size;
}

// The density at a place in the volume, from -1 to 1 on each side.
fn density(at: vec3f) -> f32 {
    var p = at * BOX;
    let turn = radians(twist) * 0.5 * p.y / HALF.y;
    p = vec3f(p.x * cos(turn) - p.z * sin(turn), p.y + HALF.y, p.x * sin(turn) + p.z * cos(turn));
    let depth = -min(stone(p, time + 1.0), stone(p, time));
    return 0.5 + 4.0 * depth;
}

struct FragOutput {
    @location(0) color: vec4f,
    @location(1) geoOut: vec4f,
}

@fragment
fn main(@builtin(position) position: vec4f) -> FragOutput {
    let cell = vec2i(position.xy);
    let at = vec3f(vec3i(cell.x, cell.y % 64, cell.y / 64)) / 31.5 - 1.0;
    let d = density(at);
    // The differences to the next cells, as synth3d/shape3d takes them.
    let next = vec2f(2.0 / 64.0, 0.0);
    let gradient = (vec3f(density(at + next.xyy), density(at + next.yxy), density(at + next.yyx)) - d) * 64.0;
    let normal = normalize(-gradient + vec3f(1e-6));
    return FragOutput(vec4f(vec3f(d), 1.0), vec4f(normal * 0.5 + 0.5, d));
}
