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

fn wave(q: vec2f, t: f32) -> f32 {
    var a: f32 = sin(2.6 * q.x + 4.8 * q.y - 3.0 * t + sin(2.36 * q.x + t));
    var b: f32 = cos(1.4 * q.y - 1.3 * q.x + t + 0.4 * sin(4.1 * q.y + t));
    return (0.13 + 0.11 * 0.18f) * b + 0.062 * a + 0.019 * sin(16.0 * q.y + 4.3 * q.x - 6.0 * t + a);
}

// Trace both the view and the reflected ray through the same standing waves.
// Adjacent columns share the crest, with delayed light trailing into the spray.
fn wake(source: vec3f, ray: vec3f, limit: f32, t: f32, under: vec3f) -> vec3f {
    var radiance: vec3f = under;
    if (abs(ray.z) < 0.004) { return radiance; }
    for (var i: i32 = 0; i < 7; i++) {
        var k: f32 = f32(i) / 6.0;
        if (ray.z < 0.0) { k = 1.0 - k; }
        var z: f32 = 5.6 - k * 6.21;
        var along: f32 = (z - source.z) / ray.z;
        if (along <= 0.0 || along >= limit) { continue; }
        var pos: vec3f = source + ray * along;
        if (pos.y < -0.27 || pos.y > 4.7) { continue; }
        var x: f32 = pos.x + 0.39 * sin(z * 0.82 + t);
        var front: f32 = 1.41 * x - 2.0 * t + 0.94 * sin(x - t + z * 0.82) + 0.46 * z;
        var wind: f32 = 0.77 * sin(front) + 0.41 * cos(3.07 * x + 1.86 * z - t);
        var h: f32 = pos.y - wave(pos.xz, t);
        var rise: f32 = 0.61 + 1.91 * crest(0.5 + 0.5 * sin(front)) + 0.42 * wind;
        var swell: f32 = h / max(0.18, rise);
        var u: f32 = x - 0.31 * swell * wind + 0.12 * sin(3.0 * h - front + 0.7 * z);
        var line: f32 = u * (5.7 + k * 3.4) + 0.127 * cos(3.43 * x - 1.76 * h + t);
        var beam: f32 = bell(9.8 * cell(line));
        var localHeight: f32 = swell + 0.124 * sin(2.83 * line + t) + 0.13 * cos(0.91 * line - front);
        var rim: f32 = bell(21.0 * (localHeight - 0.9));
        var flame: f32 = crest(cos(1.43 * line - front + 5.0 * swell - 3.0 * t));
        var veil: f32 = smoothstep(-0.05, 0.24, h) * (1.0 - smoothstep(0.59, 1.32, localHeight));
        var span: f32 = bell(0.24 * x) * (0.26 + 0.54 * k) * smoothstep(0.0, 0.56, along);
        var shimmer: f32 = (0.31 + 0.69 * flame) * (0.13 + beam) * veil;
        var light: vec3f = pigment(0.39 - 0.32 * k + 0.08 * wind);
        var sparks: vec3f = pigment(0.048 + 0.06 * wind) + vec3f(0.49, 0.38, 0.32);
        var foam: f32 = bell(12.7 * (h - 0.093)) * (0.16 + 0.84 * beam);
        radiance *= 1.0 - span * 0.36 * veil;
        radiance += span * (light * (0.081 * veil + 1.87 * shimmer + 0.46 * rim) + sparks * (1.51 * shimmer * rim + 0.91 * foam));
    }
    return radiance;
}

fn glint(d: vec3f, t: f32) -> vec3f {
    var r: f32 = abs(d.y + 0.094 * sin(7.0 * d.x - 3.0 * d.z + t));
    var f: f32 = cascade(vec3f(4.0, 1.31, 3.7) * d, t);
    var bars: f32 = crest(sin(37.0 * d.x + 15.0 * d.z + 2.97 * f + t));
    var tide: f32 = cos(7.0 * d.x - 8.0 * d.z + t);
    return (pigment(0.155 + 0.127 * f) * (0.21 + 1.48 * bars) + pigment(0.031) * (0.49 + 0.42 * tide)) * bell((3.1 + 1.38 * tide) * r);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var ro: vec3f = vec3f(0.198 * sin(t), 1.17 + 0.16 * cos(2.0 * t), -3.8);
    var rd: vec3f = normalize(vec3f(p.x + 0.18 + 0.05 * cos(2.0 * t), p.y - 0.227, 1.61));
    if (rigChanged()) {
        ro = rigOrigin(ro, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.8);
        rd = rigDirection(normalize(vec3f(rd.xy * rigFov(), rd.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var col: vec3f = vec3f(0.0);
    if (rd.y > -0.13) { col = 0.39 * drift(rd, t, 0.268) + glint(rd, t); }
    var limit: f32 = 200.0;
    var contact: vec3f = ro;
    var bounceRay: vec3f = rd;
    if (rd.y < -0.005) {
        limit = -ro.y / rd.y;
        var a: f32 = limit;
        for (var i: i32 = 0; i < 5; i++) {
            var q: vec2f = ro.xz + a * rd.xz;
            a = mix(a, (wave(q, t) - ro.y) / rd.y, 0.32);
        }
        var q: vec2f = ro.xz + a * rd.xz;
        var eps: f32 = 0.006 + 0.002 * a;
        var e: vec2f = vec2f(eps, 0.0);
        var n: vec3f = normalize(vec3f(wave(q - e, t) - wave(q + e, t), 2.0 * eps, wave(q - e.yx, t) - wave(q + e.yx, t)));
        contact = ro + a * rd;
        bounceRay = reflect(rd, normalize(mix(vec3f(0.0, 1.0, 0.0), n, 0.23)));
        var refl: vec3f = reflect(rd, n);
        var deep: vec3f = glint(refl, t) + 0.36 * drift(refl, t, 0.156);
        deep += pigment(0.488) * crest(cos(17.4 * q.x + 4.31 * q.y + 5.83 * n.z - t)) * (0.31 + 0.16f);
        col = mix(col, deep, smoothstep(0.0, 0.13, -rd.y));
        limit = a;
    }
    if (limit < 13.0 && bounceRay.y > 0.0) {
        var fresnel: f32 = 0.51 + 0.42 * crest(1.0 + rd.y);
        var fade: f32 = 1.0 - smoothstep(8.0, 13.0, limit);
        col = mix(col, wake(contact, bounceRay, 24.0, t, col), fresnel * fade);
    }
    col = wake(ro, rd, limit, t, col);
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
