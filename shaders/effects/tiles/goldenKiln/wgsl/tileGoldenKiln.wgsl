const nmExtendedColor: bool = false;

// Linear Display P3 to linear sRGB (D65).
fn nmP3Linear(c: vec3f) -> vec3f {
    return vec3f(dot(c.rg, vec2f(1.22493995, -0.224940095)),
                dot(c.rg, vec2f(-0.042056822, 1.04205693)),
                dot(c, vec3f(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
fn nmP3ToWorking(c: vec3f) -> vec3f {
    var m: vec3f = abs(c);
    var decoded: vec3f = sign(c) * select(pow((m + vec3f(0.055)) / 1.055, vec3f(2.4)), m / 12.92, m <= vec3f(0.04045));
    var rgb: vec3f = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * select(1.055 * pow(m, vec3f(1.0 / 2.4)) - vec3f(0.055), m * 12.92, m <= vec3f(0.0031308));
}

@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> phase: f32;
@group(0) @binding(5) var<uniform> shape: f32;
@group(0) @binding(6) var<uniform> relief: f32;
@group(0) @binding(7) var<uniform> motion: f32;
struct AlphaUniforms {
    hueRotation: f32,
    alpha: f32,
}
@group(0) @binding(8) var<uniform> alphaUniforms: AlphaUniforms;
@group(0) @binding(9) var<uniform> tileOffset: vec2f;
@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(12) var inputTex: texture_2d<f32>;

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

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn px() -> f32 {
    return 2.0 / (fullResolution.y * zoom);
}

fn rot(p: vec2f, a: f32) -> vec2f {
    return cos(a) * p + sin(a) * vec2f(-p.y, p.x);
}

fn hash21(id: vec2i) -> f32 {
    var x: u32 = u32(id.x) * 1597334677u + u32(id.y) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return f32((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

fn noise2(p: vec2f) -> f32 {
    let a = vec2i(floor(p));
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var b: f32 = mix(hash21(a), hash21(a + vec2i(1, 0)), u.x);
    var c: f32 = mix(hash21(a + vec2i(0, 1)), hash21(a + vec2i(1)), u.x);
    return mix(b, c, u.y);
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn pulse(a: f32) -> f32 {
    return 0.5 + 0.5 * cos(a);
}

fn angleOf(p: vec2f) -> f32 {
    return atan2(p.y, p.x + 0.0000001);
}

fn aa(dist: f32, width: f32) -> f32 {
    var w: f32 = max(0.000001, width);
    return 1.0 - smoothstep(-w, w, dist);
}

// A zero motion setting holds the default animation at the selected phase.
fn travelAmount() -> f32 {
    if (motion == 0.0) { return 0.72; }
    return motion;
}

fn hand2(a: vec2f, b: vec2f, p: vec2f) -> f32 {
    var d: vec2f = b - a;
    return d.x * (p.y - a.y) - d.y * (p.x - a.x);
}

// Reuse identical decagon vertices on both sides of each sector and across the polar seam.
const rim = array<vec2f, 10>(
    vec2f(24.727469424, -8.034441854),
    vec2f(24.727469424, 8.034441854),
    vec2f(15.282416560, 21.034441854),
    vec2f(0.000000000, 26.000000000),
    vec2f(-15.282416560, 21.034441854),
    vec2f(-24.727469424, 8.034441854),
    vec2f(-24.727469424, -8.034441854),
    vec2f(-15.282416560, -21.034441854),
    vec2f(0.000000000, -26.000000000),
    vec2f(15.282416560, -21.034441854)
);

fn pattern(p: vec2f, t: f32) -> vec3f {
    var uv: vec2f = p + travelAmount() * vec2f(0.0, 0.66);
    var sector: f32 = floor(angleOf(uv) * 10.0 / TAU + 0.5);
    var a: vec2f = vec2f(0.0);
    let corner = (i32(sector) + 10) % 10;
    var b = rim[corner];
    var c = rim[(corner + 1) % 10];
    if (fract(sector * 0.5) < 0.25) {
        var swapEnd: vec2f = b;
        b = c;
        c = swapEnd;
    }
    // Follow the containing Robinson triangle. Opposing halves share a base.
    var thin: bool = true;
    var invPhi: f32 = 0.61803398875;
    for (var i: i32 = 0; i < 9; i++) {
        var tip: vec2f = a;
        var endB: vec2f = b;
        var endC: vec2f = c;
        if (thin) {
            var split: vec2f = mix(tip, endB, invPhi);
            if (hand2(endC, split, uv) * hand2(endC, split, endB) >= 0.0) {
                a = endC;
                b = split;
                c = endB;
            } else {
                a = split;
                b = endC;
                c = tip;
                thin = false;
            }
        } else {
            var j: vec2f = mix(endB, tip, invPhi);
            var k: vec2f = mix(endB, endC, invPhi);
            if (hand2(k, tip, uv) * hand2(k, tip, endC) >= 0.0) {
                a = k;
                b = endC;
                c = tip;
            } else if (hand2(j, k, uv) * hand2(j, k, endB) >= 0.0) {
                a = j;
                b = k;
                c = endB;
            } else {
                a = k;
                b = j;
                c = tip;
                thin = true;
            }
        }
    }
    var center: vec2f = 0.5 * (b + c);
    var d: vec2f = uv - center;
    var e: vec2f = normalize(a - center);
    var q: vec2f = abs(vec2f(dot(e, d), dot(vec2f(-e.y, e.x), d))) / vec2f(length(a - center), length(b - center));
    var edge: f32 = (1.0 - q.x - q.y) * length(b - center) * length(a - center) / length(a - b);
    var firing: f32 = t - 4.2 * length(center) + 0.81 * sin(2.0 * t - 2.57 * center.x);
    var axis: f32 = dot(e, vec2f(cos(firing), sin(firing)));
    var id: f32 = 0.5 + 0.5 * sin(31.0 * center.x + 14.0 * center.y);
    var glaze: vec3f = mix(vec3f(0.026, 0.061, 0.139), vec3f(0.045, 0.53, 0.6), id);
    if (thin) { glaze = mix(vec3f(0.49, 0.097, 0.026), vec3f(0.99, 0.64, 0.19), id); }
    var stroke: f32 = 0.0011 + shape * 0.0052 + 0.0034 * travelAmount() * pulse(2.0 * firing);
    var vein: f32 = abs(length(vec2f(q.x - 0.82 - 0.19 * sin(firing - 2.1 * q.y), q.y * 0.74)) - 0.47);
    var braid: f32 = min(abs(edge - 0.024), 0.167 * vein);
    var glint: f32 = pulse(t + 3.0 * uv.x + uv.y + 2.0 * id);
    var polish: f32 = bell(19.0 * (dot(uv - center, vec2f(cos(firing), sin(firing))) + 0.094 * sin(3.0 * t + id * 6.0)));
    var imperfection: f32 = noise2(uv * 92.0);
    var enamel: vec3f = glaze * (0.63 + 0.19 * imperfection + 0.29 * axis * axis + relief * (0.28 * glint + 0.47 * polish));
    enamel *= 1.0 - relief * 0.82 * bell(72.0 * (edge - 0.007));
    var gold: vec3f = vec3f(1.0, 0.74, 0.31) * (0.55 + 0.45 * glint);
    enamel = mix(enamel, gold, aa(braid - stroke, px()));
    enamel += relief * vec3f(1.0, 0.87, 0.42) * bell(410.0 * (edge - 0.013)) * glint;
    return mix(vec3f(0.041, 0.015, 0.022), enamel, smoothstep(0.003, 0.003 + px(), edge));
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alphaUniforms.alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var t: f32 = TAU * fract(time + phase);
    if (motion == 0.0) { t = TAU * fract(phase); }
    let proj = projectPlane((position.xy + tileOffset - 0.5 * fullResolution) / fullResolution.y);
    var delta = (2.0 * (position.xy + tileOffset) - fullResolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * fullResolution.y; }
    var p: vec2f = delta / (fullResolution.y * zoom);
    var color: vec3f = pattern(rot(p, -rotation * PI / 180.0), t);
    color *= proj.z;
    // Rotate chroma around the neutral axis without changing the grays.
    var axis: vec3f = vec3f(0.57735026919);
    var a: f32 = TAU * (alphaUniforms.hueRotation / 360.0);
    var shifted: vec3f = color * cos(a) + cross(axis, color) * sin(a) + axis * dot(axis, color) * (1.0 - cos(a));
    let outColor: vec4f = select(vec4f(clamp(shifted, vec3f(0.0), vec3f(1.0)), 1.0), vec4f(nmP3ToWorking(shifted), 1.0), nmExtendedColor);
    return nmCompositeAlpha(outColor, position.xy);
}
