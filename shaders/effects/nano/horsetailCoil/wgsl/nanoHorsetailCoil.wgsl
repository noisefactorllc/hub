@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> phase: f32;
@group(0) @binding(5) var<uniform> shape: f32;
@group(0) @binding(6) var<uniform> motion: f32;
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

const TAU: f32 = 6.28318530718;
const PI: f32 = 3.14159265359;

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

fn cycle() -> f32 {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
fn specimen(p: vec2f, t: f32, drive: f32) -> vec4f {
    var q: vec2f = rot(p * 0.76 + vec2f(0.34, -0.16), -0.43);
    var n: f32 = fbm(p * 9.1);
    q.y *= 1.34;
    var r: f32 = length(q);
    var core: f32 = sqrt(max(0.0, 0.27 - r * r));
    var m: f32 = smoothstep(-0.012, 0.016, 0.52 - r + 0.063 * (n - 0.5));
    var pitting: f32 = bell(6.0 * (noise2(q * 18.0) - 0.54));
    var high: f32 = mix(0.06 + 0.21 * n, 0.366 + 0.457 * core + 0.051 * n - 0.037 * pitting, m);
    var dye: f32 = 0.15 + 0.47 * m;
    var albedo: f32 = 0.26 + 0.34 * m + 0.17 * n;
    for (var i: i32 = 0; i < 6; i++) {
        var k: f32 = f32(i);
        var opening: f32 = 0.16 + 0.37 * shape + 0.19 * drive * sin(1.5 * k + t);
        var u: vec2f = rot(q, k * 2.39 + 0.47 * sin(k) - 0.36);
        var a: f32 = atan2(u.y, u.x + 0.00001) + PI;
        var arclen: f32 = (a - 0.42) / (4.33 + 0.61 * cos(2.7 * k));
        if (arclen < -0.08 || arclen > 1.08) { continue; }
        var twist: f32 = 0.28 + 0.72 * pulse(11.53 * arclen + 1.369 * k - drive * sin(t));
        var breadth: f32 = 0.028 + 0.086 * twist + 0.078 * bell(9.0 * (arclen - 0.922));
        var v: f32 = r - (0.278 + opening * arclen + (0.76 + 0.33 * sin(k)) * arclen * arclen + 0.034 * cos(4.0 * a + k) + 0.041 * n);
        var axis: f32 = v / breadth;
        var ribs: f32 = pulse(109.0 * arclen + 0.91 * axis * axis + n);
        var stria: f32 = pulse(axis * 12.3 + 4.3 * n + twist);
        var tip: f32 = 1.0 - arclen - 0.068 * stria * smoothstep(0.83, 1.0, arclen);
        var side: f32 = smax(abs(v) - breadth * (0.88 + 0.13 * ribs), max(-arclen, -tip), 0.063);
        var bias: f32 = sin(6.0 * arclen + k + 0.45 * drive * cos(t));
        var h: f32 = 0.49 + 0.107 * bias + 0.055 * bell(15.0 * arclen) + clamp(v, -0.2, 0.2) * 0.81 * bias;
        h += 0.036 * bell(47.0 * (side + 0.019)) + 0.021 * stria + 0.11 * bell(axis) + 0.029 * ribs;
        var edge: f32 = smoothstep(-0.005 - 0.75 * px(), 0.014 + 0.88 * px(), -side);
        var take: f32 = edge * smoothstep(-0.022, 0.025, h - high);
        high = mix(high, h, take);
        albedo = mix(albedo, 0.35 + 0.108 * arclen + 0.098 * twist + 0.134 * n + 0.11 * ribs + 0.078 * stria, take);
        dye = mix(dye, 0.49 + 0.24 * bias, take);
    }
    return vec4f(high, albedo, dye, n * 0.5 + 0.15);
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
    var arrival: f32 = 1.03 * p.y - 1.56 * p.x;
    var localPhase: f32 = t - arrival;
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
