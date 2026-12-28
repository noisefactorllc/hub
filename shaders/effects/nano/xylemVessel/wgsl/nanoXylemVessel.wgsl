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

fn bell(x: f32) -> f32 {
    return exp(-x * x);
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
    var q: vec2f = rot(p, 0.63);
    var sway: f32 = 0.22 * drive * sin(t + q.y);
    q.x += 0.14 * sin(1.67 * q.y + sway) + sway;
    var vessel: f32 = q.x / 1.25;
    var v: f32 = cell(vessel);
    var flute: f32 = sqrt(max(0.0, 1.0 - 4.0 * v * v));
    var band: f32 = floor(vessel + 0.5);
    var grain: f32 = noise2(vec2f(q.x * 51.0, q.y * 1.77));
    var shift: f32 = 1.43 * hash21(latticeCell(vec2f(band, 8.0)));
    var row: f32 = (1.764 + 0.161 * sin(band * 1.361)) * q.y + shift + 0.332 * v;
    var indexF: f32 = floor(row + 0.5);
    var cambium: f32 = noise2(q * vec2f(3.76, 8.67));
    var uv: vec2f = vec2f((v + 0.075 * cos(PI * indexF)) * 1.4, cell(row));
    uv.x += 0.057 * (cambium - 0.5);
    var r: f32 = length(uv);
    var swell: f32 = 0.352 + 0.032 * cos(indexF * 4.27 + band + drive * sin(t));
    var theta: f32 = 0.66 * cos(band + indexF) + 0.331 * drive * cos(t + indexF * 0.475);
    var hole: vec2f = rot(uv, theta);
    hole.y += 0.063 * cos(13.47 * hole.x) * sin(4.16 * indexF);
    var pit: f32 = length(hole * vec2f(1.0, 2.16)) - (0.118 + 0.134 * shape);
    var cap: f32 = 1.0 - smoothstep(swell - 0.124, swell, r);
    var rim: f32 = bell((r - swell) * 19.5);
    var dark: f32 = 1.0 - smoothstep(-0.062, 0.022, pit);
    var h: f32 = 0.291 + 0.206 * flute + 0.034 * grain * (1.0 - 0.89 * cap) + 0.191 * cap + 0.093 * rim - 0.299 * dark;
    h += 0.016 * cos(84.0 * r) * cap + 0.047 * cos(band * 2.36);
    return vec4f(h, 0.456 + 0.154 * grain + 0.078 * cambium + 0.143 * cap - 0.38 * dark, 0.182 + 0.48 * cap + 0.23 * rim, 0.57);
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
    var arrival: f32 = 2.81 * p.y + 0.45 * p.x;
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
