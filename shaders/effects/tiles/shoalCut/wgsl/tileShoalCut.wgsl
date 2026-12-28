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

// Read the transition at the two ends of a half-column. Every row samples
// the same edge, including the offset rows whose flanks fill the cut.
fn shoalBand(x: f32, tide: f32) -> f32 {
    return clamp(0.5 + (x - tide) / 6.7, 0.0, 1.0);
}

fn shoalHeight(u: f32, stage: f32) -> f32 {
    var k: f32 = abs(cell(u));
    var hex: f32 = (0.25 - k) * 0.66666667;
    var dart: f32 = (0.25 - k) * 1.38;
    var flap: f32 = 0.267 * cos(TAU * (u - 0.071)) + 0.054 * cos(3.0 * TAU * u + 1.19);
    return mix(mix(hex, dart, smoothstep(0.03, 0.48, stage)), flap, smoothstep(0.32, 0.97, stage));
}

fn pattern(p: vec2f, t: f32) -> vec3f {
    var water: vec2f = p * vec2f(2.92, 3.372) + travelAmount() * vec2f(0.32, 0.0);
    var w: f32 = 2.27 * px();
    var tide: f32 = 1.94 * travelAmount() * sin(t + 0.43 * sin(2.0 * t - 0.93 * water.y));
    var left: f32 = floor(2.0 * water.x) * 0.5;
    var stage: f32 = mix(shoalBand(left, tide), shoalBand(left + 0.5, tide), fract(2.0 * water.x));
    var fluid: f32 = smoothstep(0.21, 0.98, stage);
    var sway: f32 = water.y + 0.146 * travelAmount() * sin(2.0 * t + PI * water.x) * fluid;
    var nose: f32 = ((0.055 + 0.104 * shape) * cos(TAU * sway) + 0.058 * travelAmount() * sin(3.0 * t + TAU * sway)) * fluid;
    var u: f32 = water.x - nose;
    var row: f32 = floor(sway + 0.5);
    var cut: f32 = shoalHeight(u + fract(row * 0.5), stage);
    row += sign(sway - row) * step(0.5 + cut, abs(sway - row));
    var parity: f32 = fract(row * 0.5);
    var flank: f32 = shoalHeight(u + parity, stage);
    var xc: f32 = floor(u + parity + 0.5) - parity;
    var q: vec2f = vec2f(u - xc, sway - row);
    var edge: f32 = min(0.5 - abs(q.x), 0.5 + flank - abs(q.y));
    var growth: f32 = shoalBand(xc + 0.51 * (1.0 - 4.0 * parity), tide);
    var gills: f32 = smoothstep(0.22, 0.71, growth);
    var life: f32 = smoothstep(0.49, 0.94, growth);
    var turn: f32 = pulse(PI * xc + 2.0 * t + row * PI);
    var ink: vec3f = vec3f(0.039, 0.074, 0.119);
    var pearl: vec3f = vec3f(1.0, 0.887, 0.68);
    var ochre: vec3f = vec3f(0.87, 0.25, 0.081);
    var teal: vec3f = vec3f(0.041, 0.43, 0.56);
    var facet: f32 = step(0.0, q.x) * (1.0 - step(abs(q.x) * 0.67, q.y)) + 0.5 * step(abs(q.x) * 0.67, q.y);
    var clay: vec3f = mix(ochre, teal, parity * 2.0);
    clay = mix(mix(vec3f(0.95, 0.8, 0.49), ink, 2.0 * parity), clay, smoothstep(0.03, 0.62, growth));
    clay *= 0.61 + 0.44 * growth + (1.0 - growth) * (0.56 * facet + 0.22 * turn);
    var stripe: f32 = abs(cell(3.0 * (abs(q.x) * 0.667 - q.y) - 0.09 * turn));
    var col: vec3f = mix(clay, pearl, 0.049 + 0.119 * turn);
    var web: f32 = 1.0 - smoothstep(0.14, 0.71, growth);
    col += pearl * web * (0.48 * aa(stripe - 0.049, w * 3.0) + 0.37 * bell(47.0 * (edge - 0.061)));
    var stripes: f32 = cell((4.0 + 2.1 * gills) * q.y);
    var scale: f32 = cell((3.6 + 4.5 * gills) * q.x + 2.7 * stripes * stripes + gills * 0.5 * floor(6.1 * q.y + 0.5));
    var gill: f32 = q.x + 0.23 * q.y * q.y - 0.139;
    var tail: f32 = smoothstep(0.216, 0.376, -q.x + 0.317 * abs(q.y));
    var rays: f32 = cell(5.1 * q.y / (0.376 - min(q.x, 0.0)) + 0.32 * sin(7.0 * q.y - 3.0 * t) * travelAmount());
    col = mix(col, pearl, (0.59 * tail + 0.22 * smoothstep(0.0, 0.11, gill)) * gills);
    var fillet: f32 = mix(bell(9.6 * scale), bell(11.0 * rays), tail);
    col = mix(col, ink, 0.58 * fillet * aa(gill, w) * smoothstep(0.28, 0.62, growth));
    col = mix(col, ink, aa(abs(gill) - 0.014 * gills, w) * gills);
    var sweep: f32 = q.y + 0.41 * q.x * q.x + 0.061 * travelAmount() * sin(3.0 * t - 2.71 * q.x);
    var wedge: f32 = abs(sweep - 0.069) + 0.61 * abs(q.x + 0.111);
    var rib: f32 = cell(11.0 * sweep - 3.7 * q.x);
    var raysFine: f32 = bell(8.4 * rib) * smoothstep(0.013, 0.04, edge);
    col = mix(col, pearl, aa(wedge - 0.25 * gills, w) * (0.3 + 0.51 * raysFine) * gills);
    var fluke: f32 = abs(q.y) - 0.671 * (-q.x - 0.241);
    col = mix(col, ink, aa(fluke, w) * (0.63 + 0.31 * pulse(61.4 * q.y + 3.0 * t)) * life);
    col += pearl * raysFine * life * (0.084 + 0.31 * bell(8.0 * (q.x - 0.25)));
    col *= 1.0 - relief * (0.46 * bell(23.0 * edge) + 0.073 * q.y);
    col += pearl * relief * 0.24 * bell(6.91 * (scale + 0.126)) * pulse(9.41 * q.x - 3.0 * t) * aa(gill, w) * gills;
    return mix(col, ink, aa(edge - 0.015, w));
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
