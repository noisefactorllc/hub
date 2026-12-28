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

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn cycle() -> f32 {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
fn specimen(p: vec2f, t: f32, drive: f32) -> vec4f {
    var u: vec2f = rot(p, 0.57);
    var veins: f32 = bell(8.0 * cell(u.x * 2.4 + 0.19 * sin(u.y * 4.5)));
    var fine: f32 = fbm(13.0 * p);
    var high: f32 = 0.09 + 0.08 * veins + 0.19 * fine;
    var dye: f32 = 0.19 + 0.1 * veins;
    var albedo: f32 = 0.29 + 0.21 * fine;
    for (var i: i32 = 0; i < 8; i++) {
        var layer: f32 = floor(f32(i) / 4.0);
        var k: f32 = f32(i) - 4.0 * layer;
        var c: vec2f = vec2f(-1.39 + 1.05 * k, sin(k * 3.7 + 1.45) * 0.58);
        var q: vec2f = p * (0.89 - 0.22 * layer) - c;
        if (i < 4) { q = rot(q + vec2f(0.43, -1.27 * c.y), 1.9); }
        q.y *= 1.108 + 0.194 * cos(k);
        var r: f32 = length(q);
        if (r > 1.45) { continue; }
        var arms: f32 = 4.0 + k + 2.0 * (1.0 - layer);
        var a: f32 = atan2(q.y, q.x + 0.00001) + 0.45 * k;
        var torsion: f32 = 0.36 * sin(2.3 * r + k + 0.56 * drive * sin(t)) + 0.13 * sin(2.0 * a - k) + 0.091 * sin(3.0 * a + k);
        var ray: f32 = cell((a + torsion) * arms / TAU) * TAU / arms;
        var b: f32 = a + torsion - ray;
        var span: f32 = 0.83 + 0.251 * sin(3.0 * b + k) + 0.209 * sin(2.0 * b - k) + 0.104 * drive * cos(2.0 * b + t);
        var x: f32 = r / max(0.24, span);
        var v: f32 = r * ray + 0.039 * r * sin(6.1 * r + b + 0.57 * drive * sin(t));
        var taper: f32 = 1.0 - smoothstep(0.0, 1.0, x);
        var width: f32 = 0.0036 + (0.013 + 0.03 * shape) * taper;
        // Lateral barbs lean away from the rachis and divide as they approach the tip.
        var wing: f32 = min(0.86 * r * PI / arms, 0.019 + (0.21 + 0.17 * shape) * taper);
        var side: f32 = abs(v) / max(0.004, wing);
        var barb: f32 = r * (11.6 + 2.7 * sin(b)) - 1.51 * side - 0.93 * side * side;
        barb += 0.37 * sin(5.0 * b + 2.0 * r) + 0.23 * smoothstep(-0.012, 0.01, v);
        var spine: f32 = abs(cell(barb)) * 0.083 - 0.0114 * (1.0 - 0.56 * side);
        var tine: f32 = abs(cell(3.0 * barb + 2.6 * side)) * 0.029 - 0.0045;
        var tuft: f32 = smin(spine, max(tine, spine - 0.013), 0.003);
        var edge: f32 = abs(v) - wing * (0.83 + 0.17 * sin(15.5 * r + k));
        var d: f32 = smin(abs(v) - width, max(tuft, edge), 0.01);
        d = smin(max(d, r - span), r - 0.079, 0.037);
        var bed: f32 = bell(8.8 * r);
        var chord: f32 = bell(v / width);
        var barbTip: f32 = 1.0 - smoothstep(0.08, 1.03, side);
        var z: f32 = 0.278 + 0.258 * layer + 0.04 * k + 0.079 * sin(3.2 * r - k) + 0.018 * fine + 0.129 * bed;
        z += (0.081 * chord + 0.036 * barbTip + 0.057 * cos(2.0 * b) - 0.04 * x) * (1.0 - bed);
        var mask: f32 = smoothstep(-0.82 * px(), 0.82 * px(), -d) * smoothstep(-0.008, 0.023, z - high);
        high = mix(high, z, mask);
        dye = mix(dye, 0.77 + 0.16 * bed - 0.075 * k - 0.17 * barbTip, mask);
        albedo = mix(albedo, 0.21 + 0.16 * layer + 0.12 * fine + 0.23 * chord + 0.077 * barbTip + 0.11 * bed, mask);
    }
    return vec4f(high, albedo, dye, 0.42 + 0.33 * fine);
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
    var arrival: f32 = 1.38 * p.x - 2.67 * p.y;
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
