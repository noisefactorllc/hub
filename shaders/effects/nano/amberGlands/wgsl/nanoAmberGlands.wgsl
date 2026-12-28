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

fn bell(x: f32) -> f32 {
    return exp(-x * x);
}

fn pulse(x: f32) -> f32 {
    return 0.5 + 0.5 * cos(x);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn cycle() -> f32 {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
fn specimen(p: vec2f, t: f32, drive: f32) -> vec4f {
    var u: vec2f = rot(p * 0.773, -0.373);
    var ground: f32 = fbm(u * vec2f(13.0, 3.2));
    var grain: f32 = noise2(26.0 * u);
    // The small stalks behind the calyx follow the same wind at a lower height.
    var tufts: vec2f = vec2f(8.2 * u.x + 0.62 * sin(4.1 * u.y + drive * sin(t - u.x)), 1.7 * u.y);
    var spire: f32 = cell(tufts.x);
    var tuftTip: f32 = tufts.y + 1.03 - hash21(latticeCell(vec2f(tufts.x + 0.5, 17.0)));
    var velvet: f32 = bell(6.6 * spire) * (1.0 - smoothstep(-0.18, 0.09, tuftTip));
    var high: f32 = 0.075 + 0.19 * ground + 0.12 * velvet;
    var dye: f32 = 0.12 + ground * 0.19;
    var albedo: f32 = 0.24 + 0.21 * ground + 0.16 * velvet;
    for (var i: i32 = 0; i < 17; i++) {
        var k: f32 = f32(i);
        var rng: f32 = hash21(latticeCell(vec2f(k, 31.0)));
        var root: f32 = cell(k * 0.618034 + 0.32) * 4.9;
        var crown: f32 = 0.91 - 1.6 * rng;
        var size: f32 = max(0.051, 0.062 + 0.0094 * k + 0.123 * shape + 0.029 * drive * sin(t - k + 2.1 * rng));
        var slope: f32 = 0.153 + 0.197 * drive * sin(t + 2.0 * rng + k) - 0.38 * sin(2.12 * k);
        var y: f32 = clamp((u.y + 1.6) / (1.6 + crown), 0.0, 1.0);
        var x: f32 = u.x - root - slope * y * y - 0.072 * sin(y * 5.0 + k);
        var qy: f32 = (u.y - crown) / size;
        var qx: f32 = x / size - clamp(qy, -1.1, 1.5) * (0.29 * sin(k) + 0.15 * drive * sin(t + k));
        if (abs(qx) > 1.7 || qy > 1.65) { continue; }
        // The fluted neck opens into a folded cup. Ridges continue around its rim.
        var throat: f32 = smoothstep(-1.36, 0.53, qy);
        var aperture: f32 = 0.76 + 0.32 * rng + 0.18 * drive * sin(t - k + qy);
        var width: f32 = 0.134 + 0.11 * (1.0 - y) + aperture * throat * throat;
        var s: f32 = qx / max(0.08, width);
        var ribs: f32 = pulse(16.4 * s + 2.3 * rng + 0.77 * sin(6.5 * s - qy));
        var lip: f32 = 0.56 + 0.22 * s * s + 0.16 * sin(4.4 * s + 7.1 * k) + 0.18 * ribs + 0.11 * (grain - 0.5);
        var rimDist: f32 = qy - lip;
        var d: f32 = smax(abs(qx) - width * (0.91 + 0.07 * ribs), rimDist, 0.14);
        var roll: f32 = sqrt(max(0.0, 1.0 - s * s));
        var rim: f32 = bell(5.9 * (rimDist + 0.115));
        var throatShade: f32 = bell(2.9 * (rimDist + 0.32)) * roll;
        var relief: f32 = roll * (0.049 + 0.066 * throat) + 0.025 * ribs * throat + 0.047 * rim - 0.056 * throatShade;
        var z: f32 = 0.213 + 0.028 * k + 0.035 * y + relief + 0.019 * grain + 0.013 * bell(12.0 * cell(y * 6.0));
        var mask: f32 = smoothstep(-0.66 * px(), 0.66 * px(), -size * d) * smoothstep(-0.015, 0.018, z - high);
        high = mix(high, z, mask);
        albedo = mix(albedo, 0.36 + 0.17 * roll + 0.19 * rim + 0.09 * grain + 0.14 * throat * ribs - 0.19 * throatShade, mask);
        dye = mix(dye, 0.27 + 0.63 * throat - 0.058 * ribs + 0.08 * rng, mask);
    }
    return vec4f(high, albedo, dye, 0.66 - 0.46 * dye);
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
    var arrival: f32 = 1.84 * p.y + 0.48 * sin(2.7 * p.x);
    var localPhase: f32 = t - arrival + 0.28 * sin(2.0 * t - 0.71 * arrival);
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
