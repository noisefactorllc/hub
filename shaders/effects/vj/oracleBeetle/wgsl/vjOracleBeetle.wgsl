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

// A continuous, perforated skin thickens around the advancing wave.
// Return the material coordinates with the distance for the thin-film layers.
fn shellField(pos: vec3f, t: f32) -> vec4f {
    var arrival: f32 = 2.0 * t - 1.63 * pos.y + 1.27 * pos.x;
    var bend: f32 = 0.22 * sin(arrival) + 0.17 * cos(1.73 * pos.x - t);
    var q: vec3f = vec3f(pos.x + 0.18 * sin(2.13 * pos.y + t), pos.y, pos.z - bend);
    var u: vec3f = q * vec3f(3.63, 4.29, 3.27);
    u.y += 0.53 * cos(2.3 * q.x - t + q.z);
    var lace: f32 = dot(sin(u), cos(u.zxy));
    var aperture: f32 = 0.22 + 0.127 * cos(2.7 * q.x + 2.3 * q.y - t);
    var hull: f32 = abs(q.z + 0.24 * cos(1.84 * q.x + t)) - 0.82;
    var throat: f32 = 0.21 - length(vec2f(q.x, 0.81 * q.y));
    var wall: f32 = max(0.53 * hull, 0.63 * throat);
    return vec4f(max(0.095 * (abs(lace) - aperture), wall), u);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var eye: vec3f = vec3f(0.0, 0.0, -3.31);
    var ray: vec3f = normalize(vec3f(p, 2.06));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.31);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var hub: vec3f = vec3f(0.14 * sin(3.0 * t), 0.11 * sin(2.0 * t + 0.4), 0.24 * cos(t));
    var surround: f32 = smoothstep(0.37, 1.81, length(cross(eye - hub, ray)));
    var col: vec3f = drift(ray, t, 0.376) * (0.29 + 0.37 * surround);
    for (var j: i32 = 0; j < 14; j++) {
        var z: f32 = f32(j) * 0.389 + 4.962;
        var pos: vec3f = eye + z * ray;
        pos.x += 0.49 * sin(t + z * 0.346);
        var a: f32 = 3.7 * pos.x + 0.45 * sin(2.31 * pos.y + t);
        var radial: f32 = 2.91 + sin(pos.x * 2.341 + t) * sin(7.84 * pos.y + z);
        var f: f32 = radial - 3.67 - 0.937 * cos(5.0 * a + t + z) - 0.476 * cos(8.0 * a + z);
        var filaments: f32 = 8.0 * a + 3.0 * f - t;
        var contrast: f32 = 1.0 - smoothstep(0.71, 2.81, fwidth(filaments));
        var wisp: f32 = mix(0.15625, crest(cos(filaments)), contrast);
        col += pigment(0.376 + 0.213 + 0.131 * sin(z)) * (0.031 + 0.17 * wisp) * (0.13 + 0.87 * surround) * bell(4.2 * f);
    }
    var swing: f32 = -0.46 + 0.36 * sin(t - 1.37);
    var beat: f32 = cos(2.0 * t + 0.83 * sin(t));
    var o: vec3f = turn(eye - hub, swing, 0.33 * sin(2.0 * t));
    var d: vec3f = turn(ray, swing, 0.33 * sin(2.0 * t));
    var roll: f32 = 0.25 * sin(t - 0.19);
    o = vec3f(rot(o.xy, roll), o.z);
    d = vec3f(rot(d.xy, roll), d.z);
    var pixel: f32 = max(0.00069, 1.73 / (resolution.y * zoom));
    if (rigChanged()) { pixel *= rigFov(); }
    var middle: f32 = -dot(o, d);
    var along: f32 = max(0.001, middle - 2.54);
    var halo: f32 = 0.0;
    var hit: vec4f = vec4f(1.0);
    for (var i: i32 = 0; i < 58; i++) {
        hit = shellField(o + along * d, t);
        if (along > middle + 2.54 || hit.x < pixel * 0.63) { break; }
        var stepZ: f32 = 0.87 * hit.x;
        halo += stepZ * bell(49.2 * hit.x);
        along += stepZ;
    }
    col += pigment(0.58) * (0.43 + glow) * halo;
    if (along < middle + 2.54 && hit.x < 1.48 * pixel) {
        var pos: vec3f = o + along * d;
        var e: vec2f = vec2f(1.0, -1.0) * max(pixel, 0.0017);
        var grad: vec3f = e.xyy * shellField(pos + e.xyy, t).x + e.yyx * shellField(pos + e.yyx, t).x
            + e.yxy * shellField(pos + e.yxy, t).x + e.xxx * shellField(pos + e.xxx, t).x;
        var n: vec3f = grad / max(0.000001, length(grad));
        var q: vec3f = hit.yzw;
        var lamp: vec3f = normalize(vec3f(0.56 + 0.36 * beat, 0.68, -0.73));
        var exposure: f32 = smoothstep(0.0, 0.121, shellField(pos + n * 0.053 + 0.24 * lamp, t).x);
        var ao: f32 = smoothstep(0.0, 0.081, shellField(pos + n * 0.139, t).x);
        var facing: f32 = clamp(dot(n, -d), 0.0, 1.0);
        var mirror: vec3f = reflect(d, n);
        var strip: f32 = bell(12.3 * (mirror.y + 0.51 * mirror.x + 0.31 * sin(t + 2.46 * mirror.z)));
        var spark: f32 = crest(dot(mirror, lamp));
        var ink: f32 = 0.51 * sin(q.z - 1.79 * q.x) + 0.38 * sin(1.61 * q.y + q.z);
        var lamina: f32 = 6.71 * q.y + 2.19 * q.x + 0.94 * ink;
        var groove: f32 = bell(10.8 * cell(lamina)) * smoothstep(0.18, 0.72, facing);
        var interference: f32 = 0.19 * cos(7.39 * facing + 1.38 * ink + 1.67 * q.z - t);
        var nacre: vec3f = pigment(0.392 + interference + 0.069 * ink);
        var thinFilm: vec3f = pigment(0.653 + 0.26 * facing - 0.14 * ink);
        var diffuse: f32 = max(0.0, dot(n, lamp)) * exposure;
        var coat: vec3f = nacre * (0.113 + 0.68 * diffuse + 0.37 * groove);
        coat += thinFilm * (0.17 + 0.64 * (1.0 - facing) + 0.79 * strip);
        coat += vec3f(0.77, 0.88, 1.0) * (0.72 * strip * strip + 1.88 * spark * spark) * (0.27 + 0.73 * exposure);
        coat *= (0.38 + 0.62 * ao) * (1.0 - 0.44 * smoothstep(-0.52, 0.72, pos.z));
        col = mix(col, coat + 0.083 * col, 1.0 - smoothstep(0.57, 1.48, hit.x / pixel));
    }
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
