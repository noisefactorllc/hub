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

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    // Refracted light and suspended motes pass behind the silhouette.
    var waterUV: vec2f = p;
    if (rigChanged()) { waterUV = rigLayerUV(p, 2.83, 13.0); }
    var siltUV: vec2f = p;
    if (rigChanged()) { siltUV = rigLayerUV(p, 2.83, 6.7); }
    var veil: f32 = waterUV.x - 0.26 * waterUV.y + 0.21 * sin(3.7 * waterUV.y + 2.0 * t);
    var ray: f32 = 8.0 * veil + 1.1 * sin(4.5 * veil - t) - 2.0 * t;
    var shaft: f32 = ridge(cos(ray)) + 0.49 * ridge(cos(13.0 * veil + 1.76 * sin(4.5 * veil - t) - 3.0 * t + 0.6 * sin(17.0 * veil + t)));
    var dust: vec2f = siltUV * 5.0 + vec2f(0.34 * sin(2.0 * t + siltUV.y), 8.0 * t / TAU);
    var tile: vec2f = floor(dust);
    var grain: vec2f = fract(vec2f(tile.x, fract(tile.y * 0.125) * 8.0) * vec2f(0.1977, 0.1643));
    grain += vec2f(dot(grain, grain.yx + vec2f(15.19)));
    var scatter: f32 = 18.0 * fract((grain.x + grain.y) * grain.y);
    var mote: vec2f = fract(dust) - vec2f(0.5) - 0.26 * sin(vec2f(scatter, 2.3 * scatter));
    var sparks: f32 = (1.0 - smoothstep(0.08, 0.237, length(mote))) * bell(length(mote) * (17.0 + 10.0 * sin(scatter))) * ridge(cos(4.0 * scatter - 2.0 * t));
    col = pigment(0.935) * (0.14 + 0.14 * shaft) * bell(1.6 * (waterUV.y - 0.76));
    col += pigment(0.138) * (0.16 * bell(1.57 * length(waterUV)) + (0.34 + 0.37 * 0.16f) * sparks);

    // Sun shafts spread from a moving lens on the surface of the water.
    var driftUV: vec2f = waterUV + vec2f(0.21 * sin(t), -0.073 * cos(2.0 * t));
    var depthUV: f32 = max(0.15, 1.47 - waterUV.y);
    var beamUV: f32 = (waterUV.x + 1.13 + 0.28 * cos(t)) / depthUV;
    var mist: f32 = relief(3.7 * driftUV + 0.47 * vec2f(cos(t - 2.03 * driftUV.y), sin(2.0 * t + 1.51 * driftUV.x)));
    var shaftField: f32 = relief(vec2f(6.3 * beamUV, 9.87 + 0.89 * sin(t)));
    var lensLight: f32 = smoothstep(0.472, 0.97, shaftField + 0.25 * mist) * bell(0.63 * beamUV);
    var surface: vec2f = vec2f(4.1 * beamUV + 0.46 * cos(t), 7.24 / depthUV + 0.57 * sin(2.0 * t));
    var caustics: f32 = relief(surface + vec2f(mist, shaftField));
    var laceLight: f32 = bell(16.4 * (caustics - 0.528));
    var sunlight: vec3f = mix(pigment(0.867), vec3f(0.89, 0.95, 1.0), 0.233);
    col += sunlight * (0.09 + 1.07 * lensLight + 0.4 * mist) * bell(1.23 * depthUV);
    col += sunlight * (0.26 + 1.42 * lensLight) * laceLight * smoothstep(0.31, 1.16, waterUV.y);
    col += pigment(0.935) * (0.26 + lensLight) * bell((mist - 0.58) * 9.2) * bell(1.8 * waterUV.y);

    // Trace suspended filaments in the same water volume as the light shafts.
    var rd: vec3f = normalize(vec3f(p,2.83));
    var rayEye: vec3f = vec3f(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 2.83);
        rd = rigDirection(normalize(vec3f(rd.xy * rigFov(), rd.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    // Each depth intersects a different section of the current.
    // A contraction travels down the filaments and opens the trailing fans.
    var waterLight: vec3f = col;
    col = vec3f(0.0);
    var transmit: f32 = 1.0;
    var slope: vec2f = rd.xy / max(0.025, abs(rd.z));
    var footprint: f32 = length(fwidth(slope));
    if (abs(rd.z) > 0.025) {
        for (var i: i32 = 0; i < 11; i++) {
            var k: f32 = f32(i);
            if (rd.z < 0.0) { k = 10.0 - k; }
            var z: f32 = 1.69 + 0.34 * k + 0.073 * k * k;
            var distanceAlong: f32 = (z - rayEye.z) / rd.z;
            if (distanceAlong <= 0.0) { continue; }
            var v: vec2f = rayEye.xy + rd.xy * distanceAlong;
            var s: f32 = 0.72 * z + 0.43 * sin(1.69 * z);
            var beat: f32 = 2.0 * t - 2.38 * v.y + s;
            var flow: f32 = 0.32 * sin(1.89 * v.y - t + s) + 0.126 * sin(3.7 * v.y + t + s);
            var x: f32 = v.x - flow - 0.31 * sin(beat + 1.38 * v.x) + 1.68 * s;
            var band: f32 = floor(x / 2.37 + 0.5);
            var seed: f32 = grit(vec2f(band, z));
            var y: f32 = v.y - 1.85 * (seed - 0.5) - 0.48 * sin(2.0 * t - 1.2 * band + z);
            var head: f32 = 0.25 * cos(beat + seed);
            var fan: f32 = smoothstep(-0.37, 0.42, head - y);
            var flex: f32 = 0.51 + 0.39 * sin(beat - y * 2.0 + seed * TAU);
            var width: f32 = 0.092 + 0.48 * fan + 0.125 * flex;
            var u: f32 = (x - band * 2.37) / width;
            var curl: f32 = 1.82 * y + 0.68 * sin(3.1 * u - beat);
            var thread: f32 = u * (7.9 + 3.7 * seed) + 0.51 * sin(curl + beat) + 0.23 * sin(4.17 * curl + u);
            var lengthwise: f32 = head - y + 0.095 * cos(4.1 * u + s);
            var wave: f32 = ridge(cos(10.1 * lengthwise - 3.0 * t + s + 2.8 * u));
            // Fade unresolved threads to the area under a single period.
            var cycles: f32 = footprint * abs(z - rayEye.z) * (7.9 + 3.7 * seed) / width;
            var line: f32 = mix(bell(cell(thread) * 12.0), 0.2343, smoothstep(0.08, 0.63, cycles));
            var net: f32 = mix(bell(cell(0.46 * thread + 1.62 * curl) * 7.1), 0.3652, smoothstep(0.12, 1.22, cycles));
            var endFade: f32 = smoothstep(-0.27, 0.0, lengthwise) * (1.0 - smoothstep(0.41, 1.91, lengthwise));
            var envelope: f32 = endFade * (1.0 - smoothstep(0.3, 1.0, abs(u)));
            var points: f32 = ridge(cos(48.7 * lengthwise + 2.4 * thread + 2.0 * t));
            var density: f32 = envelope * (0.091 + 0.54 * line + 0.28 * net);
            var fiber: vec3f = pigment(0.014 + 0.19 * seed + 0.13 * wave) * (0.67 + 1.33 * flex);
            fiber += sunlight * (0.23 + 2.36 * wave * line + 2.18 * points * net);
            col += transmit * density * fiber * (1.31 + glow) * bell(0.24 * distanceAlong);
            transmit *= 1.0 - density * 0.71;
        }
    }

    col += waterLight * transmit;

    // Carry linear light and coverage separately until the final resolve.
    col *= 0.86 + 0.26 * glow;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
