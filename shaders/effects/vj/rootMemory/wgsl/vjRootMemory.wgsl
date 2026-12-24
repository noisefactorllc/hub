@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;

@group(0) @binding(10) var branchTex: texture_2d<f32>;
@group(0) @binding(11) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(12) var<uniform> viewTanHalfFov: f32;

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

// Integrate the light along a tapering fibre. Keep the closest point on
// the finite segment so adjacent fibres meet even at grazing angles.
fn fibre(ro: vec3f, rd: vec3f, a: vec3f, b: vec3f, width: f32, limit: f32) -> vec2f {
    var root: vec3f = a - ro;
    var axis: vec3f = b - a;
    var across: vec3f = axis - rd * dot(axis, rd);
    var u: f32 = clamp(-dot(root, across) / max(0.000001, dot(across, across)), 0.0, 1.0);
    var point: vec3f = root + axis * u;
    var z: f32 = dot(point, rd);
    var gap: vec3f = point - rd * z;
    var r: f32 = width * (1.0 - 0.37 * u);
    var blur: f32 = 0.61 * abs(z) / (resolution.y * zoom);
    if (rigChanged()) { blur *= rigFov(); }
    var d2: f32 = dot(gap, gap);
    var core: f32 = r * (r + blur) / (d2 + (r + blur) * (r + blur));
    var halo: f32 = r * r / (d2 + 29.0 * r * r);
    var through: f32 = smoothstep(0.0, 0.061, min(z, limit - z));
    var veil: f32 = through * (1.0 - smoothstep(0.018, 0.033, d2)) / (0.7 + 0.27 * abs(z));
    return vec2f(core, halo) * veil;
}

// Fork addresses share a common ancestor. The two remaining branch
// lengths, terminal filaments and their halos fit inside its culling bound.
fn traceCrown(ro: vec3f, rd: vec3f, limit: f32, t: f32) -> vec4f {
    var emission: vec3f = vec3f(0.0);
    var extinction: f32 = 0.0;
    for (var groupId: i32 = -1; groupId < 8; groupId++) {
        // The first group holds the trunk and its first two generations.
        if (groupId >= 0) {
            var joint: vec3f = textureLoad(branchTex, vec2i(3 * (7 + groupId) + 2, 0), 0).xyz;
            // 0.762 * (exp(-0.801) + exp(-1.068)) + sqrt(0.15) < 1.
            var miss: vec3f = cross(rd, joint - ro);
            if (dot(miss, miss) > 1.01) { continue; }
        }
        for (var j: i32 = 0; j < 7; j++) {
            var i: i32 = j;
            if (groupId >= 0) { i = 8 * (j + 1) - 1 + groupId; }
            var bud: vec4f = textureLoad(branchTex, vec2i(3 * i + 2, 0), 0);
            var toBud: vec3f = bud.xyz - ro;
            var depth: f32 = dot(rd, toBud);
            var offset: vec3f = toBud - rd * depth;
            var gap2: f32 = dot(offset, offset);
            var origin: vec4f = textureLoad(branchTex, vec2i(3 * i, 0), 0);
            var bound: f32 = max(0.40, origin.w + 0.19);
            if (gap2 > bound * bound || depth < -bound || depth > limit + bound) { continue; }
            var dir: vec4f = textureLoad(branchTex, vec2i(3 * i + 1, 0), 0);
            var k: f32 = dir.w;
            var a: vec3f = origin.xyz - 0.5 * origin.w * dir.xyz;
            var lag: f32 = 3.0 * t - 4.61 * origin.y - 1.23 * origin.z;
            var seed: f32 = 3.83 * f32(i) + 0.47 * sin(lag);
            var fork: vec3f = vec3f(cos(seed), 0.28 * sin(seed + t), sin(seed));
            var side: vec3f = cross(dir.xyz, fork);
            var mid: vec3f = origin.xyz + origin.w * (0.12 * side + 0.079 * sin(lag) * fork);
            var r: f32 = 0.021 / (1.0 + 0.64 * k);
            var haze: vec2f = fibre(ro, rd, a, mid, r, limit);
            haze += fibre(ro, rd, mid, bud.xyz, r * 0.63, limit);
            // Split a thinner return path at the elbow. A wave of new
            // capillaries continues past the last stored fork.
            var bow: vec3f = mid - origin.w * (0.24 * side + 0.076 * fork);
            haze += 0.52 * fibre(ro, rd, a, bow, r * 0.33, limit);
            haze += 0.52 * fibre(ro, rd, bow, bud.xyz, r * 0.27, limit);
            if (k >= 3.0 && gap2 < 0.15) {
                for (var tip: i32 = 0; tip < 4; tip++) {
                    var level: f32 = f32(tip);
                    var wave: f32 = seed + level * 2.31 + 0.28 * sin(lag + level);
                    var spread: vec3f = vec3f(cos(wave), 0.59 + 0.43 * sin(wave - t), sin(wave));
                    var reach: f32 = 0.061 + 0.041 * bud.w + 0.018 * cos(wave);
                    var apex: vec3f = bud.xyz + reach * (spread + 0.31 * dir.xyz);
                    haze += fibre(ro, rd, bud.xyz, apex, 0.0041, limit);
                    var barb: vec3f = mix(bud.xyz, apex, 0.41) + 0.051 * (side * cos(wave) + dir.xyz);
                    haze += 0.82 * fibre(ro, rd, mix(bud.xyz, apex, 0.41), barb, 0.0027, limit);
                }
            }
            var pulse: f32 = 0.43 + 0.61 * bud.w + 0.51 * crest(cos(lag));
            var flame: vec3f = pigment(0.079 + 0.052 * k + 0.16 * sin(lag));
            emission += (flame + vec3f(0.23, 0.16, 0.31)) * pulse * (0.97 * haze.x + (2.1 + glow) * haze.y);
            extinction += 0.42 * haze.x;
        }
    }
    var transmit: f32 = exp(-extinction);
    return vec4f(emission * (0.46 + 0.54 * transmit), transmit);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var ro: vec3f = vec3f(0.0, 0.956, -3.91);
    var rd: vec3f = normalize(vec3f(p.x, p.y - 0.207, 2.19));
    if (rigChanged()) {
        ro = rigOrigin(ro, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.91);
        rd = rigDirection(normalize(vec3f(rd.xy * rigFov(), rd.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var sky: vec3f = drift(rd, t, 0.153) * 0.51;
    var plane: f32 = min(99.0, ro.y / max(0.0001, -rd.y));
    var wave: vec2f = ro.xz + plane * rd.xz;
    var front: vec4f = vec4f(0.0, 0.0, 0.0, 1.0);
    // Bound the near shore by all fork lengths plus the glow radius.
    if (plane == 99.0 || wave.y > -2.81) {
        front = traceCrown(ro, rd, plane, t);
    }
    var col: vec3f = front.rgb + sky * front.w;
    if (plane < 99.0 && wave.y < 1.82) {
        var r: f32 = length(wave);
        var chop: f32 = sin(wave.x * 8.31 + wave.y * 17.0 - t) * cos(wave.y * 13.71 + t);
        var swell: f32 = sin(11.7 * r - 3.0 * t + 0.56 * chop);
        var ripple: f32 = 0.47 * chop + swell;
        var attenuation: f32 = 0.33 + 0.21 * chop + 0.19 * bell(r);
        // A reflection begins at the surface, so a branch in front stays intact.
        var mirror: vec3f = vec3f(wave.x, 0.0, wave.y);
        var bounce: vec3f = normalize(vec3f(rd.x + 0.028 * chop, -rd.y + 0.061 * ripple, rd.z));
        var reflected: vec4f = traceCrown(mirror, bounce, 99.0, t);
        var light: f32 = crest(cos(24.0 * r + 0.81 * chop - 6.0 * t));
        var water: vec3f = pigment(0.296) * (0.069 + 0.09 * swell + 0.057 * chop);
        water += pigment(0.131) * (0.47 + 0.16f) * light * bell(1.38 * r);
        water += pigment(0.073) * (0.021 + 0.13 * crest(chop)) * bell(2.1 * wave.x);
        var shore: f32 = 1.0 - smoothstep(-0.12, 1.82, wave.y);
        var surface: vec3f = mix(water, reflected.rgb + sky * reflected.w, attenuation);
        surface += pigment(0.156) * 0.24 * bell(14.0 * (p.y + 0.317));
        col = front.rgb + front.w * mix(sky, surface, shore);
    }
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
