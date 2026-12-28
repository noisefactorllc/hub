const nmExtendedColor: bool = false;

// Linear Display P3 to linear sRGB (D65).
fn nmP3Linear(c: vec3f) -> vec3f {
    return vec3f(dot(c.rg, vec2f(1.22493995, -0.224940095)),
                dot(c.rg, vec2f(-0.042056822, 1.04205693)),
                dot(c, vec3f(-0.019637657, -0.078635984, 1.09827363)));
}

@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;

@group(0) @binding(10) var inputSampler: sampler;
@group(0) @binding(11) var inputTex: texture_2d<f32>;
@group(0) @binding(12) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(13) var<uniform> viewTanHalfFov: f32;

fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn projectPlane(plane: vec2f) -> vec3f {
    if (!rigChanged()) { return vec3f(plane, 1.0); }
    let offset = -viewMatrix[3].xyz;
    let eye = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let localRay = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
    let ray = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    let side = 2.0 * step(0.0, eye.z) - 1.0;
    let facing = -side * ray.z;
    let distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    let hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3f(hit, smoothstep(0.045, 0.18, facing));
}

const TAU: f32 = 6.28318530718;

fn rot(v: vec2f, a: f32) -> vec2f {
    return cos(a) * v + sin(a) * vec2f(-v.y, v.x);
}

fn angleOf(v: vec2f) -> f32 {
    return atan2(v.y, v.x + 0.000001);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn fold(v: vec2f, count: f32) -> vec2f {
    var a: f32 = cell(angleOf(v) * count / TAU) * TAU / count;
    return length(v) * vec2f(cos(a), abs(sin(a)));
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn pigment(tint: f32) -> vec3f {
    var dye: vec3f = vec3f(0.5) + 0.5 * cos(TAU * (vec3f(hue + tint) + vec3f(0.0, 0.67, 0.33)));
    if (nmExtendedColor) { return nmP3Linear(dye * dye + vec3f(0.016, 0.008, 0.028)); }
    return dye * dye + vec3f(0.016, 0.008, 0.028);
}

// Pixel footprint controls the core. The wider optical halo stays in field units.
fn neon(d: f32, width: f32, tint: f32) -> vec3f {
    var span: f32 = max(width, 0.55 * fwidth(d));
    var core: f32 = bell(d / span) * (width / span);
    var halo: f32 = bell(d / (span + 4.0 * width)) * (width / span);
    return pigment(tint) * (1.95 * core + 0.55 * glow * halo) + vec3f(0.55 * core * core);
}

fn ridge(x: f32) -> f32 {
    var v: f32 = max(0.0, x);
    var v2: f32 = v * v;
    return v2 * v2 * v2;
}



@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let proj = projectPlane((position.xy - 0.5 * resolution) / resolution.y);
    var delta = (2.0 * position.xy - resolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * resolution.y; }
    var p: vec2f = delta / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    // Mirror at the source edges before shading in straight color.
    var tilt: f32 = 0.71 * sin(t);
    var turn: vec2f = rot(p, 0.21 + 0.1 * cos(t));
    var projection: f32 = max(0.34, 1.0 + 0.31 * turn.y * sin(tilt));
    var disk: vec2f = vec2f(turn.x, turn.y / cos(tilt)) / projection;
    var r: f32 = length(disk);
    var ring: f32 = 0.46 + 0.27 * sin(2.0 * t) + 0.31 * 0.18f;
    var rotateUV: vec2f = rot(disk, 0.48 * sin(2.0 * t + r * 2.1 + 0.93 * cos(t - 3.46 * r)) + 0.24f);
    var blade: f32 = cell(angleOf(rotateUV) * 9.0 / TAU);
    var curl: f32 = blade * 1.82;
    var bevel: f32 = sqrt(max(0.0, 1.0 - curl * curl));
    var rise: f32 = 0.174 * bevel * smoothstep(ring, ring + 0.189, r);
    var q: vec2f = fold(rotateUV, 9.0) * (1.0 - rise);
    q = mix(p, (q - vec2f(0.72 + 0.26 * sin(3.0 * t), 0.21 * cos(2.0 * t))) * 1.14, smoothstep(ring, ring + 0.076, r));
    var ratio: vec2f = vec2f(resolution.y / resolution.x, 1.0);
    var sourceUV: vec2f = vec2f(0.5) + q * ratio * 0.5;
    var uv: vec2f = vec2f(1.0) - abs(fract(sourceUV * 0.5) * 2.0 - vec2f(1.0));
    var sampleColor: vec4f = textureSample(inputTex, inputSampler, uv);
    var base: vec3f = sampleColor.rgb / max(sampleColor.a, 0.000001);
    var luma: f32 = dot(base, vec3f(0.2126, 0.7152, 0.0722));
    var boundary: f32 = r - ring;
    var tint: f32 = 0.169 * luma + 0.067 * sin(t);
    var ink: f32 = bell(12.0 * boundary);
    col = base * (1.08 + 0.36 * luma);
    col += pigment(tint) * ink * (0.11 + 0.43 * 0.16f);
    var cover: f32 = smoothstep(0.021, 0.053, boundary);
    col *= 1.0 - cover * (0.39 + blade * 0.69);
    col += cover * neon(abs(blade) - 0.487, 0.019, 0.41) * (0.27 + 0.62 * 0.16f);
    col += neon(boundary, 0.014, 0.084) * (0.81 + 0.16f);

    var catchLight: f32 = bell(29.0 * (blade + 0.21 * cos(6.0 * r - 3.0 * t)));
    col += pigment(0.5 * blade + 0.08) * cover * (0.14 + 0.16f) * catchLight;
    col += pigment(0.53) * bell((boundary - 0.124) * 38.0) * (0.52 + luma);

    var n: vec3f = normalize(vec3f(rot(vec2f(curl, 0.19 * sin(4.7 * r)),angleOf(disk)), bevel));
    var shine: f32 = ridge(dot(n, normalize(vec3f(0.48, 0.71, 0.59 + 0.2 * sin(t)))));
    var depth: f32 = smoothstep(0.0, 0.324, boundary);
    col *= 1.0 - cover * (0.671 * (1.0 - bevel) + 0.3 * (1.0 - depth));
    col += cover * (pigment(0.16) + vec3f(0.34)) * shine * (0.316 + 0.83 * depth);

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    if (nmExtendedColor) { return vec4f(clamp(col, vec3f(-128.0), vec3f(128.0)), sampleColor.a); }
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), sampleColor.a);
}
