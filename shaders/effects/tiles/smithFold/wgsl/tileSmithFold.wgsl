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

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn hash21(id: vec2i) -> f32 {
    var x: u32 = u32(id.x) * 1597334677u + u32(id.y) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return f32((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn pulse(a: f32) -> f32 {
    return 0.5 + 0.5 * cos(a);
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

fn pattern(p: vec2f, t: f32) -> vec3f {
    var v: vec2f = rot(p, 0.785398163 + travelAmount() * 0.087) * 3.13 + vec2f(0.48 * travelAmount(), 0.0);
    v.y += 0.21 * travelAmount() * sin(t) * v.x;
    v.x -= 0.14 * travelAmount() * sin(2.0 * t) * v.y;
    var n: vec2f = floor(v);
    var q: vec2f = fract(v) - vec2f(0.5);
    var key: f32 = floor(4.0 * hash21(vec2i(floor(n))));
    var s: vec2f = rot(q, key * TAU * 0.25);
    var side: f32 = s.x + s.y;
    var g: f32 = smoothstep(-px() * 3.4, px() * 3.4, side);
    var f: f32 = pulse(2.0 * t + v.x - 0.88 * v.y);
    var slice: f32 = 0.073 + 0.27 * shape + 0.142 * travelAmount() * f;
    var stripe: f32 = abs(cell((s.y + s.x) * 3.0 - 2.0 * t / TAU));
    var light: vec3f = mix(vec3f(1.0, 0.81, 0.52), vec3f(1.0, 0.43, 0.16), travelAmount() * f);
    var ink: vec3f = mix(vec3f(0.024, 0.039, 0.157), vec3f(0.089, 0.26, 0.49), pulse(0.92 * n.y + t));
    var col: vec3f = mix(light, ink, g);
    var height: f32 = abs(side);
    var slope: f32 = smoothstep(-slice - 0.042, 0.0, side) * (1.0 - g);
    col *= 1.0 - relief * 0.91 * slope;
    col += vec3f(0.36, 0.61, 0.68) * g * aa(stripe - 0.047, px() * 5.1) * travelAmount();
    col = mix(col, vec3f(0.85, 0.084, 0.077), aa(abs(height - 0.124) - 0.034 * shape, px() * 3.2));
    col *= 0.77 + 0.19 * smoothstep(0.0, 0.71, height) + 0.17 * f;
    col += vec3f(0.51, 0.31, 0.25) * relief * bell(61.0 * (side + 0.029));
    return col;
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
