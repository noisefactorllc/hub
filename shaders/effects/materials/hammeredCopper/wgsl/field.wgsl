@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> outputMode: i32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> oxidation: f32;
@group(0) @binding(5) var<uniform> buffing: f32;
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



fn cell(p: vec2f, frequency: f32) -> vec3f {
    var rate: vec2f = vec2f(frequency);
    var lattice: vec2f = floor(p * rate);
    var local: vec2f = fract(p * rate);
    var nearest: f32 = 3.0;
    var second: f32 = 3.0;
    var id: f32 = 0.0;
    for (var j: i32 = 0; j < 9; j++) {
        var delta: vec2f = vec2f(f32(j % 3), f32(j / 3)) - vec2f(1.0);
        var ij: vec2f = lattice + delta;
        var rnd: vec2f = vec2f(grainAt(ij, rate), grainAt(ij + vec2f(7.0, 11.0), rate));
        var r: vec2f = delta + vec2f(0.13) + 0.74 * rnd - local;
        var d: f32 = dot(r, r);
        second = min(second, max(nearest, d));
        if (d < nearest) {
            nearest = d;
            id = grainAt(ij + vec2f(3.0, 1.0), rate);
        }
    }
    return vec3f(sqrt(nearest), sqrt(second) - sqrt(nearest), id);
}

// R stores relief, G the body pigment, B the second material and A the local fibre direction.
fn surfaceField(p: vec2f, px: f32) -> vec4f {
    var q: vec2f = p + 0.021 * vec2f(n(p, 5.0), n(p + vec2f(0.4, 0.15), 5.0));
    var hammer: vec3f = cell(q, 9.0);
    var chase: vec3f = cell(q + vec2f(0.31, 0.42), 15.0);
    var broad: f32 = 1.0 - smoothstep(0.0, 0.68, hammer.x);
    var small: f32 = 1.0 - smoothstep(0.0, 0.49, chase.x);
    var dents: f32 = 0.72 * broad + 0.28 * small;
    var oxide: f32 = fb(q, 4.0);
    var scuff: f32 = an(q, vec2f(25.0, 69.0));
    var crown: f32 = smoothstep(0.56 - 0.54 * buffing, 0.94 - 0.47 * buffing, 1.0 - dents);
    var age: f32 = smoothstep(0.78 - 0.64 * oxidation, 0.99 - 0.61 * oxidation, oxide * 0.71 + dents * 0.19 + 0.16 * scuff);
    var patina: f32 = age * (1.0 - 0.94 * crown * buffing) * smoothstep(0.0, 0.23, oxidation);
    var relief: f32 = 0.69 - 0.31 * dents + 0.08 * crown + detail * (0.026 * scuff + 0.034 * patina);
    var copper: f32 = 0.24 + 0.14 * oxide + 0.15 * scuff + 0.41 * crown;
    return vec4f(relief, copper, patina, 0.32 * oxide);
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
    var tooth: f32 = an(stockUV, vec2f(9.0, 99.0)) - 0.5;
    var flecks: f32 = an(stockUV, vec2f(26.0, 227.0)) - 0.5;
    var finishGrain: f32 = detail * (0.82 * tooth + 0.63 * flecks);
    field.r += 0.031 * finishGrain;
    field.g += 0.116 * finishGrain;
    return vec4f(clamp(field.xyz, vec3f(0.0), vec3f(1.0)), field.w - a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    return renderAt(position.xy);
}
