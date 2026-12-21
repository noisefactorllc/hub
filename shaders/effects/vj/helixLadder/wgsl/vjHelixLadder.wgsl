@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;

@group(0) @binding(10) var pathTex: texture_2d<f32>;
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

// Cast the program view into a layer at its authored distance from the rest eye.
// Bound the slope at grazing angles and keep the image upright through a dolly.
fn rigLayerUV(film: vec2f, lens: f32, depth: f32) -> vec2f {
    var right: vec3f = vec3f(1.0, 0.0, 0.0);
    var up: vec3f = vec3f(0.0, 1.0, 0.0);
    var ahead: vec3f = vec3f(0.0, 0.0, -1.0);
    var eye: vec3f = rigOrigin(vec3f(0.0), right, up, ahead, 5.0);
    var ray: vec3f = rigDirection(vec3f(film * rigFov(), -lens), right, up, ahead);
    var slope: f32 = lens / max(-ray.z, 0.12 * length(ray));
    return eye.xy * (lens / depth) + ray.xy * slope * max(0.12, 1.0 + eye.z / depth);
}


const TAU: f32 = 6.28318530718;

fn rot(v: vec2f, a: f32) -> vec2f {
    return cos(a) * v + sin(a) * vec2f(-v.y, v.x);
}

fn segment(v: vec2f, a: vec2f, b: vec2f) -> f32 {
    var axis: vec2f = b - a;
    var h: f32 = clamp(dot(v - a, axis) / max(0.000001, dot(axis, axis)), 0.0, 1.0);
    return length(v - a - h * axis);
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn pulse(t: f32) -> f32 {
    return 0.5 + 0.5 * cos(t);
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

// Pixel footprint controls the core. The wider optical halo stays in field units.
fn neon(d: f32, width: f32, tint: f32) -> vec3f {
    var span: f32 = max(width, 0.55 * fwidth(d));
    var core: f32 = bell(d / span) * (width / span);
    var halo: f32 = bell(d / (span + 4.0 * width)) * (width / span);
    return pigment(tint) * (1.95 * core + 0.55 * glow * halo) + vec3f(0.55 * core * core);
}

// Integer cell IDs keep the same lights in view when the camera reverses.
fn seedAt(id: vec2f) -> f32 {
    var x: u32 = u32(i32(id.x)) * 1597334677u + u32(i32(id.y)) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return f32((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

// Recessed wall panels, grilles, and travelling lights at successive depths.
fn gallery(uv: vec2f, t: f32, tint: f32, corners: f32) -> vec3f {
    var ray: vec2f = rot(uv, 0.19 * sin(t));
    var a: f32 = atan2(ray.y, ray.x + 0.000001);
    var sector: f32 = TAU / corners;
    var local: f32 = fract(a / sector + 0.5) - 0.5;
    var span: f32 = max(0.045, length(ray) * cos(sector * local));
    var travel: f32 = 2.6 / span + 0.77 * sin(t);
    var panel: vec2f = vec2f((local + floor(a / sector + 0.5)) * 5.0, travel);
    var id: vec2f = floor(panel);
    id.x = fract(id.x / (5.0 * corners)) * (5.0 * corners);
    var depth: f32 = seedAt(floor(id + vec2f(0.1)));
    var seam: vec2f = abs(fract(panel) - vec2f(0.5));
    var gap: f32 = max(seam.x, seam.y);
    var light: f32 = ridge(cos(2.0 * travel - 5.0 * t));
    var gate: f32 = smoothstep(0.24, 0.84, span);
    var groove: f32 = bell(71.0 * (gap - 0.435));
    var slit: f32 = bell(131.0 * (seam.x - 0.33)) * step(0.68, depth);
    var plate: vec3f = pigment(tint + 0.27 * depth) * (0.046 + 0.28 * depth * depth) * (1.0 - smoothstep(0.43, 0.5, gap));
    plate += pigment(tint + 0.39) * (0.054 + 0.42 * light) * groove;
    plate += (pigment(tint + 0.17) + vec3f(0.31)) * (0.21 + 1.84 * light) * slit;
    return plate * gate;
}

// Fractures in the obsidian pavement catch glancing light from above.
fn tessellate(sky: vec3f, uv: vec2f, t: f32, tint: f32, lamp: f32) -> vec3f {
    var z: f32 = 1.0 / (max(-uv.y, 0.0) + 0.17);
    var p: vec2f = vec2f(uv.x * z + 0.61 * sin(t), 1.52 * z + 0.45 * cos(2.0 * t));
    var id: vec2f = floor(p);
    var v: f32 = seedAt(id);
    var gap: vec2f = fract(p) - vec2f(0.5);
    var cut: f32 = abs(gap.y - (v * 1.36 - 0.68) * gap.x - 0.17 * v);
    var d: f32 = min(0.5 - max(abs(gap.x), abs(gap.y)), cut);
    var aa: f32 = max(0.013, 1.32 * z * z / (resolution.y * zoom));
    var groove: f32 = bell(d / aa) * min(1.0, 0.037 / aa);
    var spec: f32 = bell(4.3 * (uv.x - lamp + 0.28 * (v - 0.5)));
    var wave: f32 = ridge(cos(3.56 * length(p) - 5.0 * t));
    var shine: f32 = 0.04 + 0.47 * spec + 0.37 * wave;
    var glass: vec3f = pigment(tint - 0.162 + 0.12 * v) * (0.035 + 0.4 * spec + 0.18 * v * v);
    glass += pigment(tint) * (0.28 + 2.01 * shine) * groove;
    glass += (vec3f(0.18) + pigment(tint + 0.09)) * shine * bell(47.0 * (d - 0.056));
    return mix(sky, glass, smoothstep(0.0, 0.127, -uv.y));
}

fn colonnade(sky: vec3f, uv: vec2f, t: f32, tint: f32) -> vec3f {
    var eye: vec3f = vec3f(0.73 * sin(t), 0.113 * cos(2.0 * t), 0.39 * sin(2.0 * t));
    var rd: vec3f = vec3f(uv, 1.62);
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.3);
        rd = rigDirection(vec3f(rd.xy * rigFov(), rd.z), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
        if (rd.z < 0.001) { return sky; }
    }
    var dir: vec2f = normalize(rd.xz);
    var pitch: f32 = 1.53;
    var nearest: f32 = 128.0;
    var result: vec3f = sky;
    for (var row: i32 = 0; row < 4; row++) {
        var layer: f32 = f32(row);
        var z: f32 = 2.51 + 1.39 * layer;
        if (rigChanged() && z <= eye.z) { continue; }
        var x: f32 = eye.x + (z - eye.z) * rd.x / rd.z;
        var id: f32 = floor(x / pitch + 0.39 * layer);
        for (var j: i32 = 0; j < 2; j++) {
            var index: f32 = id + f32(j);
            var seed: f32 = seedAt(vec2f(index, layer + 13.1));
            var centre: vec2f = vec2f((index - 0.39 * layer) * pitch, z);
            var delta: vec2f = centre - eye.xz;
            var radius: f32 = 0.087 + 0.118 * seed;
            var proj: f32 = dot(delta, dir);
            var radial: f32 = dot(delta, vec2f(dir.y,-dir.x));
            var disc: f32 = radius * radius - radial * radial;
            if (disc <= 0.0) { continue; }
            var entry: f32 = (proj - sqrt(disc)) / length(rd.xz);
            if (entry >= nearest) { continue; }
            var pos: vec3f = eye + entry * rd;
            var n: vec2f = (pos.xz - centre) / radius;
            var a: f32 = atan2(n.x, -n.y + 0.00001);
            var light: f32 = max(0.0, dot(n, vec2f(-0.76, -0.649)));
            var spec: f32 = ridge(cos(a - 0.47 * sin(t + layer) + 0.52));
            var band: f32 = 0.5 + 0.5 * cos(3.19 * pos.y + 2.17 * index - 3.0 * t);
            var groove: f32 = bell(6.4 * sin(a * 8.0 + 1.8 * pos.y));
            var wrap: f32 = 0.5 + 0.5 * cos(15.1 * pos.y + 3.0 * a - 4.0 * t);
            var stone: vec3f = pigment(tint + 0.17 * seed) * (0.031 + 0.18 * light + 0.13 * groove);
            stone += (pigment(tint + 0.42) + vec3f(0.11)) * (0.19 + band) * (0.33 * spec + groove * wrap);
            nearest = entry;
            result = mix(stone, sky, min(0.79, 0.07 + 0.166 * layer));
        }
    }
    return result;
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);
    var vista: vec2f = p;
    var windowUV: vec2f = p;

    var drift: vec2f = vec2f(0.39 * sin(2.0 * t), 0.031 * cos(3.0 * t));
    p = (p - drift) * (1.043 + 0.1 * 0.18f);
    var vault: vec2f = rot(p + 0.57 * drift, -0.44 * cos(2.0 * t));
    var shaft: f32 = abs(vault.x + 0.158 * sin(4.23 * vault.y - 3.0 * t));
    var ladder: f32 = ridge(cos(19.0 * vault.y - 8.0 * t + 3.36 * shaft));
    var beacon: f32 = ridge(cos(4.7 * shaft + 3.0 * t));
    col = pigment(0.211) * (0.069 + 0.28 * beacon) * (0.46 + ladder);
    col += pigment(-0.11) * (0.11 + 0.35 * glow) * bell(8.0 * (shaft - 0.85));
    col += pigment(0.063) * 0.27 * bell(2.11 * shaft);
    for (var j: i32 = 1; j < 18; j++) {
        var rung: f32 = TAU * f32(j) / 18.0;
        var left: vec3f = textureLoad(pathTex, vec2i(48 + j, 0), 0).xyz;
        var right: vec3f = textureLoad(pathTex, vec2i(48 + j, 1), 0).xyz;
        if (max(left.z, right.z) >= 3.25) { continue; }
        var spark: f32 = ridge(cos(1.83 * rung - 5.0 * t));
        var pearl: vec2f = mix(left.xy, right.xy, pulse(2.0 * rung - 5.0 * t));
        col += neon(segment(p, left.xy, right.xy), 0.008, 0.15 + 0.041 * rung) * (0.44 + spark);
        col += neon(length(p - pearl), 0.019 + 0.016 * spark, -0.13) * (0.79 + 0.84 * spark);
    }
    var hall: vec3f = pigment(0.119) * (0.18 + 0.66 * bell(1.8 * vista.x));
    var hallWindow: vec2f = windowUV;
    if (rigChanged()) { hallWindow = rigLayerUV(windowUV, 3.3, 10.0); }
    hall += gallery(rot(hallWindow, 0.0), t, -0.021, 4.0) * 0.31;
    hall = colonnade(hall, rot(vista, 0.137 * sin(t)), t, -0.122);
    hall = tessellate(hall, vista + vec2f(0.0, 0.51), t, -0.048, drift.x);
    col = 0.64 * col + hall;

    if (rigChanged() || length(p) < 1.59) {
        // Keep both emissive strands visible through the crossing.
        var transmission: f32 = 1.0;
        var radiance: vec3f = vec3f(0.0);
        for (var j: i32 = 0; j < 2; j++) {
            var aura: f32 = 0.0;
            var nearest: f32 = 1000.0;
            var radial: f32 = 10.0;
            var span: f32 = 1.0;
            var z: f32 = 0.0;
            var flow: f32 = 0.0;
            var local: vec2f = vec2f(0.0);
            var tangent: vec2f = vec2f(1.0, 0.0);
            var strand: f32 = f32(j);
            var prev: vec3f = textureLoad(pathTex, vec2i(0, j), 0).xyz;
            for (var i: i32 = 1; i <= 47; i++) {
                var next: vec3f = textureLoad(pathTex, vec2i(i, j), 0).xyz;
                var axis: vec2f = next.xy - prev.xy;
                // Skip spans outside the support of the widest halo.
                var gapToBox: vec2f = abs(p - 0.5 * (next.xy + prev.xy)) - 0.5 * abs(axis);
                var support: f32 = 0.313;
                if (rigChanged()) {
                    if (max(prev.z, next.z) >= 3.25) { prev = next; continue; }
                    var widest: f32 = 1.33 * (0.044 + 0.014 * 0.18f) * (1.0 + 0.393 * max(prev.z, next.z));
                    support = max(support, 2.53 * widest / rigFov());
                }
                if (max(gapToBox.x, gapToBox.y) < support) {
                    var along: f32 = clamp(dot(p - prev.xy, axis) / max(dot(axis, axis), 0.000001), 0.0, 1.0);
                    var samplePos: vec3f = mix(prev, next, along);
                    var offset: vec2f = p - samplePos.xy;
                    var d: f32 = length(offset);
                    var f: f32 = (f32(i - 1) + along) / 47.0;
                    var width: f32 = 1.33 * (0.044 + 0.014 * 0.18f) * (1.0 + 0.393 * samplePos.z);
                    if (rigChanged()) { width = max(0.0001, width / rigFov()); }
                    var gap: f32 = d - width;
                    var falloff: f32 = 1.0 / (1.0 + 75.0 * dot(offset, offset));
                    aura += max(0.0, falloff * falloff - 0.0144) * length(axis);
                    var score: f32 = gap - 0.071 * (1.0 - smoothstep(-0.014, 0.0, gap)) * max(0.0, 1.11 + samplePos.z);
                    // Make a shared endpoint choose the same tangent on both backends.
                    if (score + 0.000001 < nearest) {
                        nearest = score;
                        radial = d / width;
                        span = width;
                        z = samplePos.z;
                        flow = f;
                        local = offset / width;
                        tangent = axis;
                    }
                }
                prev = next;
            }
            var pixel: f32 = 2.0 / (resolution.y * zoom);
            var aa: f32 = max(0.018, 0.68 * pixel / span);
            var pulseLight: f32 = ridge(cos(TAU * flow * 3.0 - 8.0 * t + 0.5 * TAU * strand));
            var tint: f32 = strand * 0.407 + 0.081 * sin(TAU * flow + 3.0 * t) + 0.067 * z;
            var weight: f32 = 0.21 + 0.83 * smoothstep(-0.62, 0.46, z);
            var bank: f32 = dot(local, vec2f(-tangent.y, tangent.x)) / max(length(tangent), 0.0001);
            var arcPhase: f32 = TAU * flow;
            // A standing wave opens gaps in the transverse rungs at its nodes.
            var nodes: f32 = sin(4.0 * arcPhase + 1.26 * sin(3.0 * t + 3.7 * z));
            var sweep: f32 = bank * (1.19 - 0.53 * nodes) - 0.34 * sin(5.0 * arcPhase - 3.0 * t);
            var fibres: f32 = sin(18.0 * arcPhase + 2.65 * sweep * sweep - 5.0 * t);
            var accent: f32 = bell((abs(sweep) - 0.71 * abs(nodes)) / (aa + 0.084));
            var energy: f32 = 0.24 + nodes * nodes + 1.21 * pulseLight;
            var prism: f32 = 0.21 * sweep + 0.15 * nodes;
            var veil: f32 = (1.0 - smoothstep(1.13, 2.46, radial)) * bell(0.94 * sweep);
            var threads: f32 = bell(fibres / (0.19 + 2.64 * aa)) / (1.0 + 6.4 * aa);
            var foldLight: f32 = (0.32 + 0.68 * veil) * accent / (1.0 + 3.1 * aa);
            var emission: vec3f = pigment(tint + prism) * veil * (0.17 + 1.81 * threads);
            emission += (pigment(tint + 0.093 - 0.42 * prism) + vec3f(0.57)) * (1.73 * foldLight);
            emission += vec3f(0.81 * threads * veil * pulseLight);
            var fade: f32 = 1.0 - smoothstep(1.39, 2.53, radial);
            transmission *= 1.0 - 0.42 * veil * weight;
            radiance += emission * (0.82 * weight) * (0.34 + energy) * fade;
            // The halo integrates over arc length, so it remains continuous across joints.
            radiance += pigment(0.14 + 0.086 * sin(3.0 * t + 3.0 * p.x)) * (0.13 + 0.69 * glow) * aura;
            radiance += pigment(tint) * (0.12 + 0.29 * glow) * (0.07 + 0.43 * pulseLight) * (1.0 - smoothstep(0.93, 1.84, radial));
        }
        col = col * transmission + radiance;
    }


    // Carry linear light and coverage separately until the final resolve.
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
