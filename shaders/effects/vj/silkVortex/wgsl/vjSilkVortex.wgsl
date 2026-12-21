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

fn rot(v: vec2f, a: f32) -> vec2f {
    return cos(a) * v + sin(a) * vec2f(-v.y, v.x);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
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

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    // The vortices pull the upper and lower faces of the weave in opposite directions.
    var pole: vec2f = vec2f(0.482 + 0.152 * cos(2.0 * t), 0.391 * sin(t + 0.39 * sin(3.0 * t)));
    var warp: f32 = 3.78 + 1.24 * 0.18f + 0.49 * cos(3.0 * t);
    var eye: vec2f = rot(p, 0.14 * cos(2.0 * t));
    col = pigment(-0.209) * (0.043 + 0.28 * bell(3.9 * length(p + pole)));
    col += pigment(0.113) * 0.262 * bell(3.6 * length(p - pole));
    for (var i: i32 = 0; i < 4; i++) {
        var k: f32 = f32(i);
        var depth: f32 = 0.33333 * k;
        var clock: f32 = 2.0 * t + k * 1.52;
        var drag: f32 = warp * (0.69 + 0.31 * depth);
        var q: vec2f = rot(eye, 0.12 * sin(clock) + 0.18 * 0.24f) * (1.28 - 0.29 * depth);
        q = rot(q - pole, drag * bell(2.42 * length(q - pole))) + pole;
        q = rot(q + pole, -drag * bell(2.19 * length(q + pole))) - pole;
        var ripple: f32 = sin(3.85 * q.x + clock) + 0.23 * sin(8.32 * q.x - 3.0 * t);
        var width: f32 = 0.277 + 0.117 * cos(3.8 * q.x - clock) + 0.039 * 0.18f;
        var along: f32 = (q.y + 0.198 * ripple + 0.33 * cos(clock)) / width;
        var d: f32 = abs(along) - 1.0;
        var turn: f32 = 2.9 * along + 1.64 * sin(4.72 * q.x - clock);
        var lobe: f32 = ridge(cos(turn + 0.69 * cos(clock + q.x)));
        var sheen: f32 = ridge(cos(2.2 * q.x - 3.0 * t + turn * 0.24));
        var yarn: f32 = cell(8.6 * along + 0.079 * sin(9.5 * q.x - 2.0 * t));
        var weave: f32 = bell(6.81 * yarn) * (1.0 - smoothstep(0.02, 0.084, fwidth(along)));
        var dye: f32 = 0.126 * sin(2.88 * depth + q.x + clock) - 0.054;
        var fabric: vec3f = pigment(dye) * (0.19 + 0.29 * pulse(turn) + 0.53 * lobe);
        fabric *= 0.71 + 0.47 * weave;
        fabric += pigment(0.222) * (0.073 + 0.56 * lobe + 0.32 * weave) * sheen;
        fabric += vec3f(0.67, 0.45, 0.48) * (0.82 * lobe * sheen + 0.14 * weave);
        var cover: f32 = 1.0 - smoothstep(-0.021, 0.023, d);
        col *= 0.47 + 0.53 * smoothstep(0.0, 0.36, d);
        col = mix(col, fabric * (0.6 + 0.41 * depth), cover);
        col += neon(d, 0.018, 0.161) * (0.19 + 0.31 * 0.16f + 0.25 * sheen);
        col += neon(d - 0.143 - 0.041 * ripple, 0.007, -0.338) * (0.16 + 0.41 * sheen);
    }

    var rd: vec3f = normalize(vec3f(eye,3.19));
    var rayEye: vec3f = vec3f(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.19);
        rd = rigDirection(normalize(vec3f(rd.xy * rigFov(), rd.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    // Stretch fine fibres through the counter-flow. Slower strands
    // under the folded cloth brighten as a wave of tension passes.
    for (var layer: i32 = 0; layer < 5; layer++) {
        var k: f32 = f32(layer) * 0.25;
        var depth: f32 = (4.31 - 1.9 * k - rayEye.z) * sign(rd.z) / max(0.023, abs(rd.z));
        var uv: vec2f = rayEye.xy + depth * rd.xy;
        var delay: f32 = t - 2.27 * k;
        var bias: vec2f = pole + 0.113 * vec2f(cos(delay), sin(2.0 * delay));
        var around: f32 = warp * (0.73 + 0.51 * k);
        uv = rot(uv - bias, around * bell(2.46 * length(uv - bias))) + bias;
        uv = rot(uv + bias, -around * bell(2.13 * length(uv + bias))) - bias;
        var turn: f32 = 3.06 * uv.x + 2.0 * delay - 1.48 * uv.y;
        var fibre: f32 = uv.y + 0.108 * sin(turn + 0.36 * sin(3.0 * turn)) + 0.41 * (k - 0.5);
        var strain: f32 = sin(2.24 * uv.x - 2.0 * t + 3.17 * k);
        fibre += 0.18 * strain;
        var coil: f32 = 3.76 * fibre + 0.113 * sin(13.7 * fibre + 1.1 * strain);
        var threadU: f32 = coil * 4.3 + 0.172 * cos(2.0 * turn + 0.44 * fibre + delay);
        var lint: f32 = bell(14.6 * cell(threadU)) * (1.0 - smoothstep(0.15, 0.64, fwidth(threadU)));
        var crest: f32 = ridge(cos(2.76 * uv.x - 2.0 * t + 0.5 * turn + 6.1 * fibre));
        var span: f32 = bell(4.89 * fibre) * smoothstep(0.01, 0.68, depth);
        var dye: vec3f = pigment(0.26 * strain - 0.067 - 0.18 * k);
        col += span * (dye + vec3f(0.24, 0.22, 0.32)) * (0.076 + 0.91 * lint + 0.77 * crest * lint);
        col += span * (0.23 + crest) * neon(cell(coil), 0.024, 0.037 + 0.07 * strain);
    }

    // Flecks in the foreground drift at a different speed from the surface.
    for (var j: i32 = 0; j < 3; j++) {
        var depth: f32 = 1.0 + f32(j);
        var fleckWindow: vec2f = eye;
        if (rigChanged()) { fleckWindow = rigLayerUV(eye, 3.19, 1.85 + depth); }
        var stream: vec2f = fleckWindow + 0.16 * vec2f(sin(2.0 * t + depth - eye.y), cos(t + depth + eye.x));
        var grid: vec2f = stream * (3.17 * depth);
        var tile: vec3f = vec3f(floor(grid), depth);
        var seed: vec3f = fract(tile * vec3f(0.28, 0.51, 0.63) + vec3f(0.28, 0.59, 0.13));
        seed = fract((seed.xzy + seed.zxy) * (seed.xyz + vec3f(3.43, 5.91, 11.7)));
        var fleck: vec2f = fract(grid) - vec2f(0.21) - 0.58 * seed.xy;
        var size: f32 = 0.017 + 0.026 * seed.z;
        var blur: f32 = 0.43 * length(fwidth(grid)) + 0.026 / depth;
        var distanceToFleck: f32 = length(fleck * vec2f(0.62, 1.18)) / (size + blur);
        var dust: f32 = (1.0 - smoothstep(0.44, 1.25, distanceToFleck)) * size / (size + blur);
        var twinkle: f32 = 0.18 + 0.82 * ridge(cos(3.0 * t + 17.0 * seed.x));
        col += (pigment(0.203) + vec3f(0.46)) * dust * smoothstep(0.47, 0.95, seed.z) * twinkle * 1.07;
    }
    col *= 0.37 + 0.72 * bell(0.58 * length(p));

    // Carry linear light and coverage separately until the final resolve.
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
