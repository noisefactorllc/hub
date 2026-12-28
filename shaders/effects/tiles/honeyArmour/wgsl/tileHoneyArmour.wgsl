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

fn wrap2(p: vec2f) -> vec2f {
    return fract(p + vec2f(0.5)) - vec2f(0.5);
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

fn hexCell(point: vec2f) -> vec2f {
    var period: vec2f = vec2f(1.0, 1.73205081);
    var a: vec2f = wrap2(point / period) * period;
    var b: vec2f = wrap2(point / period - vec2f(0.5)) * period;
    return mix(a, b, step(dot(b, b), dot(a, a)));
}

fn hexRadius(point: vec2f) -> f32 {
    var v: vec2f = abs(point);
    return max(v.x, dot(v, vec2f(0.5, 0.8660254)));
}

fn sectionAt(x: f32) -> f32 {
    var v: f32 = clamp(x / 6.24 + 0.5, 0.0, 1.0);
    return mix(v, smoothstep(0.0, 1.0, v), 0.146);
}

fn beetleEdge(pos: vec2f, id: vec2f, normal: vec2f, wave: f32) -> f32 {
    var midpoint: vec2f = id + 0.5 * normal;
    var delta: vec2f = pos - midpoint;
    var tangent: vec2f = vec2f(-normal.y, normal.x);
    var k: f32 = dot(delta, tangent);
    var cap: f32 = 1.0 - smoothstep(0.127, 0.277, abs(k));
    var span: f32 = sectionAt(midpoint.x + wave);
    var shoulder: f32 = 0.116 * cos(20.0 * k) * normal.y;
    var side: f32 = normal.x * (0.09 * sin(17.0 * delta.y) - 0.026 * cos(28.0 * delta.y));
    var offset: f32 = mix(side, shoulder, abs(normal.y) * 1.1547);
    return cap * span * offset - dot(delta, normal);
}

fn pattern(p: vec2f, t: f32) -> vec3f {
    var plane: vec2f = p * 2.57;
    var w: f32 = px() * 2.61;
    var v: vec2f = hexCell(plane);
    var id: vec2f = plane - v;
    var wave: f32 = travelAmount() * (1.08 * sin(t - 0.39 + 0.55 * cos(2.0 * t)) + 0.146 * sin(3.0 * t + 1.75));
    var owner: vec2f = id;
    var rim: f32 = 1.0;
    for (var i: i32 = 0; i < 6; i++) {
        var n: vec2f = rot(vec2f(1.0, 0.0), f32(i) * PI / 3.0);
        var d: f32 = beetleEdge(plane, id, n, wave);
        rim = min(rim, abs(d));
        if (d < 0.0) { owner = id + n; }
    }
    var localUV: vec2f = plane - owner;
    var axis: f32 = floor(owner.x * 2.0 + 0.51);
    var band: f32 = 0.5 * axis + wave;
    var growth: f32 = sectionAt(band);
    var hatch: f32 = smoothstep(0.25, 1.0, growth);
    var cycle: f32 = 2.0 * t - 0.94 * axis + 1.16 * sin(t - 2.45 * owner.y);
    var openAngle: f32 = (0.048 + 0.302 * shape + 0.299 * travelAmount() * pulse(cycle)) * hatch;
    var size: f32 = max(0.12, min(1.0, 1.278 * growth));
    var facetUV: vec2f = rot(localUV / size, openAngle);
    var stroke: f32 = w / size;
    var field: f32 = hexRadius(localUV);
    var tone: f32 = fract(axis / 3.0 + 0.05);
    var gold: vec3f = vec3f(0.989, 0.67, 0.217);
    var cream: vec3f = vec3f(1.0, 0.922, 0.653);
    var ink: vec3f = vec3f(0.036, 0.088, 0.145);
    var blue: vec3f = vec3f(0.106, 0.602, 0.631);
    var facet: f32 = floor(angleOf(localUV) * 3.0 / PI + 0.5);
    var wax: vec3f = mix(vec3f(0.897, 0.352, 0.092), cream, tone);
    wax *= 0.932 + 0.2 * relief * cos(facet * PI / 3.0 - 1.9 + 0.89 * travelAmount() * sin(cycle));
    wax *= 1.0 - 0.29 * relief * smoothstep(0.349, 0.47, field);
    var growR: f32 = 0.616 * growth;
    var reach: f32 = field - growR - 0.07 * growth * growth * cos(3.0 * angleOf(localUV));
    // Staggered courses of enamel fold across the facets of the wax.
    var r: f32 = length(facetUV);
    var a: f32 = angleOf(facetUV);
    var ridge: f32 = hexRadius(facetUV);
    var flute: f32 = 0.046 * sin(6.0 * a + 3.41 * ridge + 2.1 * openAngle) * hatch;
    var seam: f32 = 8.7 * (ridge + flute * smoothstep(0.0, 0.27, r));
    var course: f32 = floor(seam);
    var lip: f32 = fract(seam);
    var slot: f32 = cell(12.0 * a / TAU + 0.5 * course + 0.27 * lip);
    var gap: f32 = min(min(lip, 1.0 - lip), abs(slot) * 1.62);
    var polish: f32 = (0.5 + 0.5 * cos(6.0 * a - 5.13 * ridge - 4.0 * openAngle)) * lip;
    var enamel: vec3f = mix(blue * 0.42, mix(gold, cream, polish), smoothstep(0.31, 0.76, polish + 0.27 * cos(course * 1.41)));
    enamel += relief * cream * (0.37 + polish) * bell(9.8 * (lip - 0.72));
    var col: vec3f = mix(ink, enamel, aa(0.094 - gap, stroke * 6.7));
    col = mix(col, gold, aa(ridge - 0.092, stroke));
    col = mix(col, ink, aa(abs(ridge - 0.071) - 0.011, stroke));
    col = mix(wax, col, aa(reach, w) * smoothstep(0.0, 0.02, growR));
    col *= 1.0 - 0.53 * relief * bell(32.0 * rim);
    col = mix(col, cream, aa(abs(rim - 0.043) - 0.008, w));
    return mix(col, ink, aa(rim - 0.014, w));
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
