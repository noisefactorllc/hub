@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> phase: f32;
@group(0) @binding(5) var<uniform> shape: f32;
@group(0) @binding(6) var<uniform> motion: f32;
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn rot(p: vec2f, angleRad: f32) -> vec2f {
    return cos(angleRad) * p + sin(angleRad) * vec2f(-p.y, p.x);
}

fn px() -> f32 {
    return 2.0 / (fullResolution.y * zoom);
}

fn hash21(id: vec2i) -> f32 {
    var x: u32 = u32(id.x) * 1597334677u + u32(id.y) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return f32((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

fn latticeCell(p: vec2f) -> vec2i {
    return vec2i(floor(p));
}

fn noise2(p: vec2f) -> f32 {
    var a: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var b: f32 = mix(hash21(latticeCell(a)), hash21(latticeCell(a + vec2f(1.0, 0.0))), u.x);
    var c: f32 = mix(hash21(latticeCell(a + vec2f(0.0, 1.0))), hash21(latticeCell(a + vec2f(1.0))), u.x);
    return mix(b, c, u.y);
}

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var value: f32 = 0.0;
    var weight: f32 = 0.53333333;
    for (var i: i32 = 0; i < 4; i++) {
        value += weight * noise2(q);
        q = vec2f(q.x * 1.79 - q.y * 1.13, q.x * 1.13 + q.y * 1.79) + vec2f(8.4, 4.6);
        weight *= 0.5;
    }
    return value;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = clamp(0.5 + 0.5 * (b - a) / max(k, 0.00001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn smax(a: f32, b: f32, k: f32) -> f32 {
    return -smin(-a, -b, k);
}

fn cycle() -> f32 {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
fn specimen(p: vec2f, t: f32, drive: f32) -> vec4f {
    var q: vec2f = rot((p + vec2f(0.34, 0.03)) * 0.78, 0.18);
    var dust: f32 = fbm(q * 17.0);
    var h: f32 = 0.13 + dust * 0.19;
    var a: f32 = 0.13 + 0.34 * dust;
    var dye: f32 = 0.13;
    var grain: f32 = 0.78;
    for (var i: i32 = 0; i < 30; i++) {
        var n: f32 = f32(i);
        var r: f32 = fract(n * 0.618034);
        var phaseN: f32 = n * 5.278;
        var f: f32 = n / 30.0;
        var sway: f32 = drive * sin(t + n * 4.04);
        var turn: f32 = 2.4 * n + 0.594 * cos(phaseN);
        var v: vec2f = rot(q, turn + 0.15 * sway);
        v += vec2f(0.194 - 0.41 * r, 0.311 * cos(n * 2.805) + 0.041 * sway);
        var reach: f32 = max(0.21, (2.47 - f * 1.56) * (0.548 + 0.54 * r + 0.156 * sway));
        var width: f32 = max(0.046, (0.091 + shape * 0.159 + 0.039 * drive * sin(t + 3.9 * r)) * (0.72 + 0.572 * r));
        if (abs(v.y) > width * 1.17 || v.x > reach * 1.13) { continue; }
        // Stepped prisms grow in bundles with interlocking cleavage faces.
        var bundle: f32 = v.y / width;
        var facets: f32 = bundle * 2.5 + 0.29 * dust;
        var key: f32 = floor(facets + 0.5);
        var rib: f32 = abs(facets - key) * 2.0;
        var offsetZ: f32 = cos(2.09 * key + n);
        var x: f32 = v.x / reach + 0.139 * abs(key) + 0.081 * offsetZ;
        var heel: f32 = smoothstep(-0.39, 0.26, x);
        var tip: f32 = min(1.0, (1.0 - x) * (7.6 + 2.66 * r));
        var d: f32 = smax(max(rib - tip, abs(key) - 2.7) * width * 0.19, -v.x - 0.362 + 0.43 * r, 0.005);
        var cap: f32 = min(tip, 1.0 - 0.94 * rib);
        var striation: f32 = fract(13.0 * x + 0.29 * rib + 0.12 * dust);
        var z: f32 = 0.15 + 0.091 * heel + 0.389 * f + 0.066 * r + 0.058 * cap + 0.045 * offsetZ;
        z += x * (0.126 + 0.051 * sway) + 0.021 * dust + 0.013 * striation;
        var aa: f32 = max(0.003, 0.68 * px());
        var k: f32 = smoothstep(-aa, aa, -d) * smoothstep(-0.007, 0.009, z - h);
        h = mix(h, z, k);
        a = mix(a, 0.386 + 0.19 * r + 0.133 * cap + 0.13 * bundle + 0.128 * striation, k);
        dye = mix(dye, 0.107 + 0.541 * f + 0.221 * offsetZ, k);
        grain = mix(grain, 0.25 + 0.55 * r, k);
    }
    return vec4f(h, a, dye, grain);
}

fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn projectPlane(plane: vec2f) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let eye = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let localRay = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
    let ray = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    let side = 2.0 * step(0.0, eye.z) - 1.0;
    let facing = -side * ray.z;
    let distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    let hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3f(hit, smoothstep(0.045, 0.18, facing));
}

fn renderAt(coord: vec2f, lensK: f32) -> vec4f {
    var t: f32 = cycle();
    // At rest the phase slider selects an exact frame of the default loop.
    var drive: f32 = motion;
    if (motion == 0.0) { drive = 0.75; }
    var uv: vec2f = (2.0 * coord - fullResolution) / fullResolution.y;
    var q: vec2f = uv + uv * (lensK * dot(uv, uv));
    var p: vec2f = rot(q, -rotation * PI / 180.0) / zoom;
    var arrival: f32 = 1.92 * length(p + vec2f(0.13, 0.0));
    var localPhase: f32 = t - arrival + 0.63 * sin(t - arrival + 0.9);
    var surface: vec4f = specimen(p, localPhase, drive);
    var grain: f32 = noise2(p * 87.0) - 0.5;
    var grain2: f32 = noise2(p * 187.0) - 0.5;
    var rough: f32 = surface.w * (grain + 0.52 * grain2);
    surface.x += 0.007 * rough;
    surface.y *= 1.0 + 0.27 * rough;
    return clamp(surface, vec4f(0.0), vec4f(1.0));
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var coord: vec2f = position.xy;
    var lensK: f32 = 0.012;
    if (rigChanged()) {
        let uv = (2.0 * coord - fullResolution) / fullResolution.y;
        let lens = uv + uv * (0.012 * dot(uv, uv));
        coord = projectPlane(0.5 * lens).xy * fullResolution.y + 0.5 * fullResolution;
        lensK = 0.0;
    }
    return renderAt(coord, lensK);
}
