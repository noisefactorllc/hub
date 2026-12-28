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

// Signed profile of a rounded band with a moving reflection and two cut edges.
fn enamel(d: f32, width: f32, tint: f32, light: f32) -> vec3f {
    var v: f32 = d / width;
    var aa: f32 = max(fwidth(v), 0.001);
    var cover: f32 = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, abs(v));
    var sheen: f32 = ridge(cos(3.6 * v + light)) + 0.22 * ridge(cos(11.0 * v - light));
    var metal: vec3f = pigment(tint + 0.1 * v) * (0.14 + 0.96 * sheen);
    return cover * (metal + vec3f(0.34 * sheen * sheen)) + 0.64 * neon(abs(d) - width, width * 0.065, tint + 0.14);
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
    var sheet: vec2f = p;
    var warp: f32 = 0.46;
    for (var i: i32 = 0; i < 4; i++) {
        var k: f32 = f32(i);
        var lag: f32 = t - 0.51 * sheet.y + k;
        sheet.x += warp * sin(2.41 * sheet.y + 2.0 * lag + 0.49 * cos(3.31 * sheet.x - t));
        sheet.y += warp * cos(2.73 * sheet.x - t - k * 1.74);
        sheet = vec2f(1.39 * sheet.x + 0.62 * sheet.y, 1.39 * sheet.y - 0.62 * sheet.x);
        warp *= 0.631;
    }
    var seam: f32 = 0.32 * sin(sheet.x + 0.42 * cos(sheet.y)) + 0.112 * p.x;
    var amount: f32 = smoothstep(-0.24, 0.24, seam);
    var curl: f32 = sin(3.2 * sheet.y + 2.0 * t + 2.1 * sin(1.4 * sheet.x - t));
    var veil: f32 = abs(seam) - 0.134 - 0.047 * curl;
    var q: vec2f = p + 0.072 * sheet + 0.16 * vec2f(sin(4.0 * seam - t), cos(1.09 * sheet.y + t));
    q += vec2f(curl, 0.71 * cos(t + 1.82 * sheet.y)) * bell(21.0 * veil) * 0.041;
    var ratio: vec2f = vec2f(resolution.y / resolution.x, 1.0);
    var sourceUV: vec2f = vec2f(0.5) + q * ratio * 0.5;
    var uv: vec2f = vec2f(1.0) - abs(fract(sourceUV * 0.5) * 2.0 - vec2f(1.0));
    var sampleColor: vec4f = textureSample(inputTex, inputSampler, uv);
    var base: vec3f = sampleColor.rgb / max(sampleColor.a, 0.000001);
    var luma: f32 = dot(base, vec3f(0.2126, 0.7152, 0.0722));
    var boundary: f32 = seam;
    var tint: f32 = 0.169 * luma + 0.067 * sin(t);
    var ink: f32 = bell(12.0 * boundary);
    col = base * (1.08 + 0.36 * luma);
    col += pigment(tint) * ink * (0.11 + 0.43 * 0.16f);
    col *= mix(vec3f(1.24, 0.82, 0.66), vec3f(0.57, 1.09, 1.27), amount);
    var hair: f32 = abs(seam) - 0.193 - 0.047 * sin(3.0 * q.y - t);
    col += neon(hair, 0.006, 0.19) * (0.33 + 0.54 * 0.16f);
    col += 0.41 * enamel(boundary, 0.014, 0.016 + 0.463 * amount, t + 4.0 * p.y);

    var bead: f32 = ridge(cos(11.0 * p.y - 7.0 * t + sin(5.0 * p.y + t)));
    col += pigment(0.44) * (0.32 + 1.83 * bead) * bell(25.0 * hair);

    var bank: f32 = abs(veil + 0.031) - 0.021;
    var mercury: f32 = ridge(cos(15.0 * p.y + t + curl));
    col *= 0.24 + 0.76 * smoothstep(-0.023, 0.017, bank);
    col += (pigment(0.51 * amount - 0.11) + vec3f(0.16)) * bell(97.0 * bank) * (0.14 + 1.37 * mercury);
    col += vec3f(1.53 * bell(74.0 * veil) * bead * bead);

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    if (nmExtendedColor) { return vec4f(clamp(col, vec3f(-128.0), vec3f(128.0)), sampleColor.a); }
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), sampleColor.a);
}
