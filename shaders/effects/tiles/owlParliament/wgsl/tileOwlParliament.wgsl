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

const TAU: f32 = 6.28318530718;

const PI: f32 = 3.14159265359;
fn px() -> f32 {
    return 2.0 / (fullResolution.y * zoom);
}

fn rot(p: vec2f, a: f32) -> vec2f {
    return cos(a) * p + sin(a) * vec2f(-p.y, p.x);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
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

fn owlVertex(id: f32, t: f32) -> f32 {
    return 0.5 * id + 0.076 * travelAmount() * cos(PI * id / 3.0 - 2.0 * t);
}

fn owlBand(center: f32, front: f32) -> f32 {
    var ramp: f32 = 9.0 - 36.0 * abs(cell((center - 9.0) / 36.0));
    return clamp(0.493 + 0.102 * (ramp - front), 0.0, 1.0);
}

fn pattern(p: vec2f, t: f32) -> vec3f {
    var plane: vec2f = p * vec2f(1.847, 2.131);
    var w: f32 = px() * 2.131;
    var front: f32 = 1.081 * travelAmount() * sin(t + 0.49 + 0.45 * sin(2.0 * t));

    // The half-period identifies a single edge between two opposite triangles.
    var nearID: f32 = floor(2.0 * plane.x + 0.5);
    var halfID: f32 = nearID - 1.0 + step(owlVertex(nearID, t), plane.x);
    var left: f32 = owlVertex(halfID, t);
    var right: f32 = owlVertex(halfID + 1.0, t);
    var edgeID: f32 = halfID + 0.5;
    var rank: f32 = owlBand(edgeID, front);
    var side: f32 = 2.0 * fract(halfID * 0.5);
    var z: f32 = (plane.x - left) / (right - left);
    var u: f32 = mix(z, 1.0 - z, side);
    var peak: f32 = smoothstep(0.281, 0.889, rank);
    var flare: f32 = (0.096 + 0.054 * travelAmount() * cos(2.0 * t + PI * edgeID)) * peak;
    var baseBend: f32 = flare * sin(TAU * u);
    var y: f32 = plane.y + baseBend;
    var row: f32 = floor(y + 0.5);
    var v: f32 = y - row;
    var zig: f32 = smoothstep(0.0, 0.251, rank) * (1.0 - smoothstep(0.326, 0.644, rank));
    var fold: f32 = smoothstep(0.261, 0.854, rank);
    var elbow: f32 = max(0.0, 1.0 - abs(abs(v) - 0.213) * 4.691) * sign(v);
    var rhythm: f32 = PI * row + 2.0 * t + PI * edgeID;
    var cut: f32 = 0.5 + v + 0.199 * zig * elbow;
    cut += fold * ((0.117 + 0.031 * travelAmount() * cos(rhythm)) * sin(TAU * v) - 0.037 * sin(2.0 * TAU * v) * (1.0 - 4.0 * v * v));
    var inverted: f32 = step(cut, u);
    var dir: f32 = 1.0 - 2.0 * inverted;
    var center: f32 = 0.5 * (halfID + abs(side - inverted));
    var edge: f32 = min(0.5 - abs(v), 0.461 * abs(u - cut));
    var stage: f32 = owlBand(2.0 * center, front);
    var growth: f32 = smoothstep(0.029, 0.416, stage);
    var late: f32 = stage - 0.047 * inverted;
    var twin: f32 = smoothstep(0.263, 0.719, late);
    var opening: f32 = smoothstep(0.457, 0.849, late);
    var plume: f32 = smoothstep(0.593, 0.904, late);
    var cycle: f32 = 2.0 * t - PI * (row + center) + 1.31 * cos(t - 1.82 * row + 0.83 * center);
    var lift: f32 = 0.027 * plume * travelAmount() * sin(cycle);
    var local: vec2f = vec2f((u - inverted) * 0.5 * (1.0 - 2.0 * side), dir * (v - baseBend * 0.84));
    var q: vec2f = vec2f(abs(local.x), (local.y + lift) * 0.861);

    var ink: vec3f = vec3f(0.077, 0.048, 0.112);
    var ochre: vec3f = vec3f(0.966, 0.53, 0.091);
    var bone: vec3f = vec3f(1.0, 0.913, 0.716);
    var col: vec3f = mix(vec3f(0.217, 0.128, 0.226), vec3f(0.922, 0.556, 0.143), inverted);
    var liner: f32 = abs(edge - 0.071 * growth) - 0.011;
    col = mix(col, mix(bone, ink, inverted), aa(liner, w) * growth * (1.0 - 0.947 * plume));
    var vane: f32 = abs(cell(q.y * 5.7 - 2.143 * q.x + 0.091 * travelAmount() * sin(cycle)));
    var scallop: f32 = cell(5.47 * q.y + 1.31 * cell(8.14 * q.x) * cell(8.14 * q.x));
    var wing: f32 = q.x - 0.181 - 0.414 * q.y + 0.031 * travelAmount() * sin(cycle + q.y * 6.1);
    col += bone * 0.323 * plume * mix(bell(8.91 * scallop), bell(6.67 * vane), smoothstep(-w, w, wing));
    col = mix(col, ink, aa(abs(wing) + 0.013 - 0.027 * plume, w));
    col = mix(col, ochre, aa(abs(wing - 0.071) + 0.017 - 0.031 * plume, w));

    // A lozenge opens into a fan of alternating engraved vanes.
    var span: f32 = 0.116 + shape * 0.066 + 0.026 * travelAmount() * sin(cycle);
    var arch: f32 = abs(q.y - 0.103 + 0.86 * q.x * q.x);
    var facet: f32 = mix(0.87 * q.x + arch, max(0.51 * q.x + arch, q.x * 0.74), twin);
    var quill: f32 = q.x * (3.7 + 8.1 * plume) + 2.13 * arch + 0.27 * sin(cycle + q.x * 5.1) * travelAmount();
    var notch: f32 = abs(cell(quill));
    var incision: f32 = facet - span * growth * (1.0 + 0.63 * twin) + 0.057 * opening * notch;
    var band: f32 = aa(incision + 0.014, w) * growth;
    var glint: f32 = bell(21.0 * (arch - 0.23 * q.x)) * (1.0 - notch);
    var foil: vec3f = mix(ink, ochre, 0.22 + 0.62 * bell(7.1 * notch));
    foil += bone * (0.43 * glint + 0.33 * bell(9.5 * cell(8.7 * facet)));
    col = mix(col, foil, band);
    col = mix(col, bone, aa(abs(incision) - 0.009, w) * growth);
    col += bone * relief * 0.247 * bell((edge - 0.034) * 67.1);
    col *= 1.0 - relief * 0.613 * bell(21.7 * edge);
    return mix(col, ink, aa(edge - 0.011, w));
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
