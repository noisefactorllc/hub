@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


const TAU: f32 = 6.28318530718;

fn rot(v: vec2f, a: f32) -> vec2f {
    return cos(a) * v + sin(a) * vec2f(-v.y, v.x);
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn crest(x: f32) -> f32 {
    var u: f32 = clamp(x, 0.0, 1.0);
    var q: f32 = u * u * u;
    return q * q;
}

fn pigment(tint: f32) -> vec3f {
    var dye: vec3f = vec3f(0.5) + 0.5 * cos(TAU * (vec3f(hue + tint) + vec3f(0.0, 0.67, 0.33)));
    return dye * dye + vec3f(0.016, 0.008, 0.028);
}

// Continuous caustics in world space keep the reflected pattern attached.
fn cascade(point: vec3f, t: f32) -> f32 {
    var q: vec3f = point;
    var f: f32 = 0.0;
    var a: f32 = 0.58;
    for (var i: i32 = 0; i < 4; i++) {
        q = q.yzx * 1.73 + sin(q.zxy + t) * 0.91 + vec3f(0.81, 1.39, 2.62);
        f += a * dot(sin(q), cos(q.yzx)) * 0.47;
        a *= 0.56;
    }
    return f;
}

fn drift(d: vec3f, t: f32, tint: f32) -> vec3f {
    var v: vec3f = 2.7 * d + vec3f(0.19 * sin(2.0 * t + 1.56 * d.y), 0.28, 0.57 * sin(t - 1.83 * d.x));
    var a: f32 = cascade(v, t);
    var b: f32 = cascade(v * 1.86 + a, -t);
    var dust: f32 = bell(5.71 * (d.y + 0.53 * a - 0.27 * b));
    var light: vec3f = pigment(tint + 0.18 * b) * (0.17 + 0.14 * a + 0.48 * dust);
    light += pigment(tint + 0.41 + 0.13 * a) * (0.21 + 0.55 * dust) * (0.34 + b * b);
    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var grid: vec2f = d.xy * (31.0 + 46.0 * k) + vec2f(sin(k + t), cos(t - k)) * (1.21 + k * 0.81);
        var id: vec2f = floor(grid);
        var seed: f32 = fract(dot(id, vec2f(0.43521, 0.7813)) + 0.076 * k);
        var off: vec2f = 0.5 + 0.33 * sin(vec2f(131.0, 248.0) * seed);
        var q: vec2f = fract(grid) - off;
        var sparkle: f32 = crest(cos(41.0 * seed - t));
        light += (vec3f(0.35) + pigment(tint + seed)) * (0.34 + 0.16f) * sparkle * bell(28.0 * length(q));
    }
    return light;
}

fn turn(q: vec3f, yaw: f32, pitch: f32) -> vec3f {
    var v: vec2f = rot(q.xz, yaw);
    return vec3f(v.x, rot(vec2f(q.y, v.y), pitch));
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var ray: vec3f = normalize(vec3f(p, 2.08));
    var rayEye: vec3f = vec3f(0.0, 0.79, -3.27);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.27);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var yaw: f32 = 0.157 * sin(2.0 * t);
    var tilt: f32 = 0.28 + 0.18 * cos(t);
    var o: vec3f = turn(rayEye, yaw, tilt);
    var d: vec3f = turn(ray, yaw, tilt);
    var col: vec3f = drift(ray, t, 0.342) * 0.59;
    // Interference sweeps out from the pivot across overlapping fans. The
    // changing pitch of the aligned fibres separates gold from turquoise.
    for (var i: i32 = 0; i < 6; i++) {
        var z: f32 = -0.72 + 0.46 * f32(i);
        if (d.z > 0.0) { z = 0.86 - z; }
        var depth: f32 = (z - o.z) * sign(d.z) / max(abs(d.z), 0.018);
        var q: vec2f = o.xy + d.xy * depth + vec2f(0.117 * sin(2.0 * t + z), 0.38 + 0.28 * z);
        var r: f32 = length(q);
        var a: f32 = atan2(q.x, q.y + 0.00001);
        var arrival: f32 = 2.0 * t - 2.41 * r + 1.47 * z + 0.67 * sin(4.0 * a - t);
        var sweep: f32 = a + 0.196 * sin(arrival) + 0.121 * sin(5.0 * a + z * 1.73 + t);
        var gap: f32 = 1.69 + 0.59 * z + 0.28 * cos(5.0 * sweep + z) + 0.18 * sin(arrival - 2.0 * sweep);
        var track: f32 = r - gap;
        var spoke: f32 = 39.0 * sweep + 3.96 * r + 0.63 * sin(15.0 * sweep - 1.41 * r) + 1.3 * z;
        var u: f32 = cell(spoke / TAU);
        var barb: f32 = 8.81 * track - 0.91 * abs(u) + 0.21 * sin(spoke - t);
        var silk: f32 = bell(18.0 * cell(barb)) * (1.0 - smoothstep(0.24, 0.64, fwidth(barb)));
        var quill: f32 = bell(14.0 * u) * (1.0 - smoothstep(1.46, 3.89, fwidth(spoke)));
        var flare: f32 = crest(cos(3.0 * sweep - arrival + track * 4.3));
        var ink: f32 = 0.5 + 0.5 * sin(7.0 * sweep + 6.4 * track - t + 0.86 * sin(spoke));
        var coat: f32 = (1.0 - smoothstep(-0.08, 0.41, track + 0.13 * abs(u))) * smoothstep(-1.18, -0.27, track);
        var feather: f32 = coat * (0.36 + 0.61 * ink) + 0.16 * bell(7.1 * track);
        var gate: f32 = smoothstep(0.03, 0.32, depth) * smoothstep(0.21, 0.49, r) * smoothstep(-0.31, 0.12, q.y);
        var border: f32 = bell(31.0 * (track + 0.087 * sin(spoke)));
        var iridescence: vec3f = pigment(0.43 + 0.26 * ink - 0.08 * z + 0.13 * cos(arrival));
        var gold: vec3f = pigment(0.77 + 0.058 * ink) + vec3f(0.27, 0.19, 0.08);
        var plumage: vec3f = iridescence * (0.29 + 1.36 * silk + 0.77 * quill + 0.42 * ink);
        plumage += gold * (0.87 * quill + 1.1 * silk * flare + 0.62 * border);
        col = mix(col, plumage, gate * feather * 0.85);
        col += gate * (0.25 + 0.81 * flare) * (gold * border + vec3f(1.2, 0.85, 0.61) * quill * feather);
    }
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
