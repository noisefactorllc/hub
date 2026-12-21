@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> outputMode: i32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> form: f32;
@group(0) @binding(5) var<uniform> spread: f32;
@group(0) @binding(6) var<uniform> detail: f32;
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

const TAU: f32 = 6.28318530718;
const PI: f32 = 3.14159265359;

fn grainHash(q: vec2u) -> f32 {
    var bits: u32 = q.x * 1597334677u + q.y * 3812015801u;
    bits = (bits ^ (bits >> 16u)) * 2246822519u;
    bits = (bits ^ (bits >> 13u)) * 3266489917u;
    return f32((bits ^ (bits >> 16u)) & 16777215u) / 16777216.0;
}

// Bias integer lattice addresses by half a cell so reciprocal rounding cannot cross a repeat boundary.
fn grainAt(ij: vec2f, period: vec2f) -> f32 {
    var q: vec2f = ij - period * floor((ij + vec2f(0.5)) / period);
    return grainHash(vec2u(q));
}

fn an(p: vec2f, rate: vec2f) -> f32 {
    var q: vec2f = p * rate;
    var i: vec2f = floor(q);
    var u: vec2f = fract(q);
    var w: vec2f = u * u * (vec2f(3.0) - 2.0 * u);
    var a: f32 = mix(grainAt(i, rate), grainAt(i + vec2f(1.0, 0.0), rate), w.x);
    var b: f32 = mix(grainAt(i + vec2f(0.0, 1.0), rate), grainAt(i + vec2f(1.0), rate), w.x);
    var footprint: vec2f = rate / (zoom * fullResolution);
    return mix(mix(a, b, w.y), 0.5, smoothstep(0.48, 1.6, max(footprint.x, footprint.y)));
}

fn n(p: vec2f, rate: f32) -> f32 {
    return an(p, vec2f(rate));
}

fn fb(p: vec2f, rate: f32) -> f32 {
    return 0.50 * n(p, rate) + 0.27 * n(p + vec2f(0.27), rate * 2.0)
        + 0.15 * n(p + vec2f(0.13), rate * 4.0) + 0.08 * n(p + vec2f(0.51), rate * 8.0);
}


fn ridge(x: f32, w: f32) -> f32 {
    var span: f32 = fwidth(x);
    var width: f32 = max(0.0001, sqrt(w * w + 0.17 * span * span));
    var k: f32 = (fract(x + 0.5) - 0.5) / max(width, 0.00001);
    return mix(exp(-k * k) * w / width, min(1.0, w * 1.77245), smoothstep(0.23, 0.66, span));
}

// R stores relief, G the body pigment, B the second material and A the local fibre direction.
fn surfaceField(p: vec2f, px: f32) -> vec4f {
    var bleach: f32 = fb(p, 5.0);
    var q: vec2f = p + vec2f(0.012 * (bleach - 0.5), 0.0);
    var row: f32 = p.y * 4.0 + (0.03 + 0.08 * form) * an(q, vec2f(47.0, 4.0));
    var board: f32 = 7.0 * q.x + 0.5 * floor(row);
    var batch: f32 = n(vec2f((floor(board) - 0.5 * floor(row)) / 7.0, floor(row) / 4.0), 11.0);
    var course: f32 = fract(row);
    var lip: f32 = smoothstep(0.0, 0.085, course) * (1.0 - smoothstep(0.955, 1.0, course));
    var gap: f32 = ridge(board, 0.05 + 0.04 * spread);
    var grain: f32 = an(q, vec2f(122.0, 6.0));
    var checks: f32 = smoothstep(0.66, 0.92, grain) * course;
    var plank: f32 = 0.23 + 0.19 * course + 0.15 * batch + detail * (0.07 * grain - 0.073 * checks);
    var field: f32 = lip * (1.0 - gap);
    var tint: f32 = field * (0.22 + 0.42 * batch + 0.28 * grain);
    var silver: f32 = smoothstep(0.71 - spread * 0.41, 0.83, 0.56 * bleach + 0.27 * course + 0.17 * grain);
    return vec4f(0.16 + field * plank, tint, silver * field, 1.57);
}

fn renderAt(coord: vec2f) -> vec4f {
    var plane: vec2f = coord / fullResolution - vec2f(0.5);
    if (outputMode == 0) {
        plane = (coord - 0.5 * fullResolution) / fullResolution.y;
        var offset: vec3f = -viewMatrix[3].xyz;
        var eye: vec3f = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
        var localRay: vec3f = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
        var ray: vec3f = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
        var side: f32 = 2.0 * step(0.0, eye.z) - 1.0;
        var facing: f32 = -side * ray.z;
        var distanceToPlane: f32 = max(0.075, abs(eye.z)) / max(0.045, facing);
        plane = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    }
    var a: f32 = rotation * (PI / 180.0);
    var p: vec2f = vec2f(0.5) + (cos(a) * plane + sin(a) * vec2f(-plane.y, plane.x)) / zoom;
    var px: f32 = max(length(dpdx(p)), length(dpdy(p)));
    var field: vec4f = surfaceField(p, px);
    var stockUV: vec2f = p + 0.017 * vec2f(field.r, field.g);
    var tooth: f32 = an(stockUV, vec2f(87.0, 11.0)) - 0.5;
    var flecks: f32 = an(stockUV, vec2f(175.0, 32.0)) - 0.5;
    var finishGrain: f32 = detail * (0.82 * tooth + 0.63 * flecks);
    field.r += 0.053 * finishGrain;
    field.g += 0.164 * finishGrain;
    return vec4f(clamp(field.xyz, vec3f(0.0), vec3f(1.0)), field.w - a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    return renderAt(position.xy);
}
