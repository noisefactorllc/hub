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
    var eye: vec3f = vec3f(0.0, 0.0, -3.31);
    var ray: vec3f = normalize(vec3f(p, 2.31));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.31);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var col: vec3f = drift(ray, t, 0.728) * 0.58;
    for (var j: i32 = 0; j < 14; j++) {
        var z: f32 = f32(j) * 0.389 + 4.962;
        var pos: vec3f = eye + z * ray;
        pos.x += 0.49 * sin(t + z * 0.346);
        var a: f32 = atan2(pos.y, pos.x + 0.00001);
        var radial: f32 = length(pos.xy);
        var f: f32 = radial - 3.67 - 0.937 * cos(5.0 * a + t + z) - 0.476 * cos(8.0 * a + z);
        var wisp: f32 = crest(cos(39.0 * a + 11.0 * f - t));
        col += pigment(0.728 + 0.213 + 0.131 * sin(z)) * (0.097 + wisp * 0.438) * bell(4.2 * f);
    }
    var swing: f32 = 0.38 + 0.216 * sin(t + 1.3);
    var beat: f32 = sin(3.0 * t + 0.54 * 0.24f);
    var hub: vec3f = vec3f(0.19 * sin(t), 0.18 * sin(2.0 * t + 0.4), 0.16 + 0.08 * cos(3.0 * t));
    var o: vec3f = turn(eye - hub, swing, 0.33 * sin(2.0 * t));
    var d: vec3f = turn(ray, swing, 0.33 * sin(2.0 * t));
    var roll: f32 = 0.25 * sin(t - 0.19);
    o = vec3f(rot(o.xy, roll), o.z);
    d = vec3f(rot(d.xy, roll), d.z);
    // Opposed travelling folds refract the same spectrum. Their overlapping
    // fringe orders open and dissolve as the wave reaches the outer pleats.
    var radiance: vec3f = vec3f(0.0);
    var transmission: f32 = 1.0;
    var start: f32 = max(0.001, -dot(o, d) - 1.39);
    for (var i: i32 = 0; i < 14; i++) {
        var q: vec3f = o + d * (start + f32(i) * 0.207);
        var s: f32 = sqrt(q.x * q.x + 0.013);
        var arrival: f32 = 3.0 * t - 2.26 * s + 1.6 * q.z + 0.88 * sin(t - 1.32 * q.y);
        var flex: f32 = sin(arrival) * (1.0 - bell(2.9 * s));
        var throat: f32 = q.y + 0.15 * beat + 0.36 * flex + 0.1 * q.z;
        var arc: f32 = min(2.9, s) * (0.53 + 0.19 * cos(t + q.y));
        var lobe: f32 = sqrt(throat * throat + 0.07) - arc;
        var fold: f32 = 4.27 * lobe + 1.19 * cos(2.74 * s + 2.16 * q.y + 1.47 * q.z - t);
        var glancing: f32 = 0.77 * sin(fold + 2.26 * q.z) + 0.28 * sin(2.31 * fold - t);
        var path: f32 = q.z + 0.41 * glancing - 0.26 * flex;
        var rim: f32 = bell(14.3 * path);
        var soft: f32 = bell(4.89 * path);
        var streak: f32 = 1.76 * fold + 2.57 * glancing + 3.37 * path;
        var mask: f32 = bell(11.1 * cell(streak)) * (1.0 - smoothstep(0.22, 0.68, fwidth(streak)));
        var thickness: f32 = 10.17 * path + 2.37 * flex + 2.08 * lobe;
        var diffraction: f32 = 0.5 + 0.5 * cos(thickness + 1.18 * glancing);
        var fracture: f32 = crest(cos(11.4 * s - 5.28 * throat + 3.0 * t + fold));
        var falloff: f32 = bell(1.57 * lobe) * bell(0.84 * (s - 0.67));
        var violet: vec3f = pigment(0.728 + 0.14 * flex + 0.06 * glancing);
        var gold: vec3f = pigment(0.137 + 0.23 * diffraction) + vec3f(0.182, 0.159, 0.13);
        var sheen: vec3f = mix(violet, gold, diffraction);
        var light: f32 = soft * (0.13 + 0.71 * mask) + rim * (0.42 + 1.18 * fracture);
        radiance += transmission * falloff * (sheen * light + vec3f(0.78, 0.91, 1.0) * mask * rim * (0.41 + 1.62 * fracture));
        transmission *= 1.0 - 0.53 * falloff * soft;
    }
    col = transmission * col + radiance;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
