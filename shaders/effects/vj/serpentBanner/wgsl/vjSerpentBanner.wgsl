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

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn ridge(x: f32) -> f32 {
    var v: f32 = max(0.0, x);
    var v2: f32 = v * v;
    return v2 * v2 * v2;
}

fn pigment(tint: f32) -> vec3f {
    var dye: vec3f = vec3f(0.5) + 0.5 * cos(TAU * (vec3f(hue + tint) + vec3f(0.0, 0.67, 0.33)));
    return dye * dye + vec3f(0.016, 0.008, 0.028);
}

// Smooth lattice field. Integer corner products stay inside exact f32 range.
fn grit(p: vec2f) -> f32 {
    var base: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var u: vec4f = vec4f(base.x) + vec4f(0.0, 1.0, 0.0, 1.0);
    var v: vec4f = vec4f(base.y) + vec4f(0.0, 0.0, 1.0, 1.0);
    u -= 251.0 * floor(u / 251.0);
    v -= 241.0 * floor(v / 241.0);
    var z: vec4f = (u + vec4f(57.0)) * (v + vec4f(83.0)) + u * u + v * v;
    z -= 257.0 * floor(z / 257.0);
    z = fract(z * z / 263.0);
    return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

fn relief(p: vec2f) -> f32 {
    var q: vec2f = vec2f(1.69 * p.x - 1.34 * p.y, 1.34 * p.x + 1.69 * p.y);
    return 0.56 * grit(p) + 0.29 * grit(q) + 0.15 * grit(5.17 * p);
}

// Continuous strips wrap around the current. Store the unfolded position
// alongside the distance so every ridge travels with the moving fold.
fn ribbon(pos: vec3f, t: f32) -> vec4f {
    var v: f32 = pos.y;
    var curl: f32 = 2.0 * t - 2.21 * v;
    var q: vec2f = pos.xz - vec2f(0.21 * sin(2.68 * v - t), 3.12 + 0.11 * cos(curl));
    var twist: f32 = 1.89 * v + 0.48 * sin(t - 0.86 * v) + 0.29 * cos(curl);
    var u: vec2f = cos(twist) * q + sin(twist) * vec2f(-q.y, q.x);
    var centre: f32 = 0.62 + 0.093 * cos(2.67 * v + t);
    var across: f32 = abs(u.x) - centre;
    var width: f32 = 0.343 + 0.083 * sin(2.37 * v + 3.0 * t);
    var arc: f32 = u.y + u.x * (0.26 * sin(curl) + across * (0.71 + 0.44 * cos(curl)));
    var reliefZ: f32 = 0.025 * cos(24.0 * across - 2.94 * v);
    var edge: f32 = abs(across) - width;
    var band: f32 = abs(arc + reliefZ) - 0.037;
    return vec4f(max(edge, band), across, v, edge);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    var x: f32 = abs(p.x) + 0.16 * sin(4.0 * p.y - 3.0 * t);
    var wave: f32 = cell(2.3 * x - 0.17 * cos(6.0 * x - 4.0 * p.y + 3.0 * t) + t / TAU);
    col = pigment(0.68) * (0.056 + 0.45 * bell(2.9 * (x - 0.87))) * (0.49 + 0.88 * bell(13.0 * wave));
    // The far vault refracts the central light through successive layers of vapour.
    var radial: f32 = length(p);
    var bearing: f32 = atan2(p.y, p.x + 0.000001);
    var spiralFlow: f32 = 0.43 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    var sootUV: vec2f = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2f(-p.y, p.x));
    var soot: f32 = relief(sootUV);
    var patina: f32 = relief(4.86 * sootUV + vec2f(1.29 * soot));
    var fume: f32 = bell(13.5 * (soot + 0.26 * patina - 0.71));
    var beam: f32 = ridge(cos(7.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    var bronze: vec3f = mix(pigment(0.688), vec3f(1.0, 0.95, 0.66), 0.18);
    var indigo: vec3f = mix(pigment(0.123), vec3f(0.86, 0.91, 1.0), 0.083);
    var descent: f32 = bell(1.79 * (radial - 1.123));
    var vault: vec3f = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.21 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    var rd: vec3f = normalize(vec3f(p,3.12));
    var rayEye: vec3f = vec3f(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.12);
        rd = rigDirection(normalize(vec3f(rd.xy * rigFov(), rd.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var pixel: f32 = max(0.00086, 1.81 / (resolution.y * zoom));
    if (rigChanged()) { pixel *= rigFov(); }
    var aim: vec3f = vec3f(0.0, 0.0, 3.12) - rayEye;
    var midpoint: f32 = dot(aim, rd);
    var depth: f32 = max(0.002, midpoint - 2.41);
    var aura: f32 = 0.0;
    var speed: f32 = 0.61 / (1.0 + 2.21 * abs(rd.y));
    var hit: vec4f = vec4f(1.0);
    for (var i: i32 = 0; i < 58; i++) {
        hit = ribbon(rayEye + depth * rd, t);
        if (hit.x < pixel || depth > midpoint + 2.41) { break; }
        var stride: f32 = speed * hit.x;
        aura += bell(27.4 * hit.x) * stride;
        depth += stride;
    }
    col += indigo * aura * (1.1 + 1.34 * glow);
    if (depth < midpoint + 2.41 && hit.x < 1.93 * pixel) {
        var pos: vec3f = rayEye + depth * rd;
        var e: vec2f = vec2f(1.0, -1.0) * max(pixel, 0.0021);
        var grad: vec3f = e.xyy * ribbon(pos + e.xyy, t).x + e.yyx * ribbon(pos + e.yyx, t).x
            + e.yxy * ribbon(pos + e.yxy, t).x + e.xxx * ribbon(pos + e.xxx, t).x;
        var n: vec3f = grad / max(0.000001, length(grad));
        var key: vec3f = normalize(vec3f(-0.48 + 0.44 * cos(2.0 * t), 0.75, -0.42));
        var light: f32 = 0.23 + 0.84 * max(0.0, dot(n, key));
        var rim: f32 = 1.0 - clamp(dot(n, -rd), 0.0, 1.0);
        var reflected: vec3f = reflect(rd, n);
        var flash: f32 = ridge(dot(reflected, key));
        var film: f32 = relief(6.31 * vec2f(hit.y, hit.z) + 1.71 * vec2f(hit.z, hit.y));
        var along: f32 = 10.3 * hit.z - 1.34 * hit.y + 0.36 * film;
        var slant: f32 = cell(9.27 * hit.y + 0.44 * cos(3.18 * hit.z));
        var serration: f32 = cell(along + 0.87 * slant * slant);
        var lap: f32 = bell(10.3 * serration) * (1.0 - smoothstep(0.35, 0.81, rim));
        var glint: f32 = ridge(cos(3.91 * hit.z - 2.0 * t + 1.32 * hit.y));
        var fringe: f32 = bell(77.4 * (hit.w + 0.018));
        var interference: f32 = 0.12 * cos(24.0 * hit.y + 2.83 * hit.z - t + 2.34 * rim + 1.7 * film);
        var gleam: f32 = bell(8.4 * (reflected.x + 0.38 * sin(4.2 * reflected.z + 2.1 * reflected.y - t)));
        var coat: vec3f = pigment(0.117 + interference - 0.139 * rim);
        var foil: vec3f = coat * (0.073 + 0.33 * light + 0.33 * glint) * (0.39 + film + 0.13 * sin(TAU * serration));
        foil += bronze * (0.21 + 0.92 * glint) * (fringe + 0.54 * lap + 0.79 * gleam);
        foil += vec3f(0.84, 0.94, 1.0) * (0.93 * flash * flash + 0.24 * rim * rim + 0.62 * glint * fringe);
        foil += col * (0.119 + rim * 0.53);
        col = mix(col, foil, 1.0 - smoothstep(0.81, 1.93, hit.x / pixel));
    }
    // Carry linear light and coverage separately until the final resolve.
    col *= 0.86 + 0.26 * glow;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
