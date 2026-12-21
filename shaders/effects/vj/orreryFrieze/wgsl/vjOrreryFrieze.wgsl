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
    var ray: vec3f = normalize(vec3f(p, 2.13));
    var ro: vec3f = vec3f(0.26 + 0.113 * cos(t), 0.069 * sin(2.0 * t), -3.2);
    if (rigChanged()) {
        ro = rigOrigin(ro, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.2);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var col: vec3f = drift(ray, t, 0.622) * 0.67;
    // The centres of the orbital planes exchange sheets of
    // luminous dust. Their changing inclinations shear each other's wakes.
    var radiance: vec3f = vec3f(0.0);
    var density: f32 = 0.0;
    for (var i: i32 = 0; i < 5; i++) {
        var k: f32 = f32(i) - 2.0;
        var wave: f32 = t - 1.14 * k + 0.62 * sin(2.0 * t - 1.71 * k);
        var centre: vec3f = vec3f(k * 1.723, 0.348 * sin(wave), 0.713 * cos(wave));
        var o: vec3f = turn(ro - centre, 0.651 * sin(t + k), 0.517 * cos(wave));
        var d: vec3f = turn(ray, 0.651 * sin(t + k), 0.517 * cos(wave));
        var crossing: f32 = -dot(o, d);
        for (var j: i32 = 0; j < 3; j++) {
            var f: f32 = f32(j);
            var a: f32 = wave + f * 2.09;
            var delay: f32 = 0.63 * sin(a) - 0.3 * f;
            var depth: f32 = crossing + delay;
            var q: vec3f = turn(o + depth * d, 0.617 * f + 0.28 * cos(a + 0.24), 0.823 * sin(a));
            var field: vec2f = vec2f(q.x * 0.52, q.y + 0.21 * sin(3.7 * q.x + a));
            var r: f32 = length(field);
            var angle: f32 = atan2(field.y, field.x + 0.00001);
            var pitch: f32 = 2.0 * angle + 5.41 * r + 0.83 * sin(3.0 * angle + t + 1.7 * q.z);
            var swell: f32 = 0.28 * sin(4.83 * r - 2.0 * a) + 0.31 * cos(pitch + a);
            var stream: f32 = r - 0.42 - 0.17 * f - swell + 0.26 * q.z;
            var focus: f32 = crest(cos(2.0 * a - 3.41 * stream + angle));
            var ring: f32 = bell(5.86 * stream);
            var tide: f32 = 5.81 * stream + 0.71 * sin(3.0 * angle + 1.23 * q.z - t);
            var fineness: f32 = 1.0 - smoothstep(0.24, 0.74, fwidth(tide));
            var fibre: f32 = mix(0.14, bell(16.2 * cell(tide)), fineness);
            var wake: f32 = crest(cos(pitch - a + 2.19 * q.z));
            var flare: f32 = crest(cos(23.0 * angle - t + 7.3 * stream));
            var gate: f32 = smoothstep(0.0, 0.26, depth) * smoothstep(0.013, 0.18, r) * bell(0.21 * depth);
            var weight: f32 = ring * gate * (0.13 + 0.79 * focus + 0.63 * wake) * (0.41 + 0.86 * ring);
            var diffuse: f32 = (0.073 + 0.048 * glow) * bell(2.83 * stream) * wake;
            var dust: vec3f = pigment(0.579 + 0.173 * k + 0.23 * swell + 0.058 * f);
            var light: vec3f = pigment(0.138 + 0.16 * f) + vec3f(0.24, 0.18, 0.11);
            radiance += weight * (dust * (0.21 + 1.64 * fibre) + light * (0.91 * flare * wake + 0.65 * focus * fibre));
            radiance += dust * diffuse * gate + vec3f(1.11, 0.89, 0.84) * weight * flare * focus * fibre * (1.03 + 1.61 * glow);
            density += weight * 0.27;
        }
    }
    col = col * exp(-density) + radiance;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
