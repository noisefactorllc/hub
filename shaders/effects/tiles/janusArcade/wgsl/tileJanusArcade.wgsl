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

fn janusCut(id: f32, side: f32, wave: f32, zig: f32, profile: f32) -> f32 {
    var band: f32 = clamp(0.5 + (id * side - wave) / 6.19, 0.0, 1.0);
    return id + mix(zig, profile, band);
}

fn pattern(p: vec2f, t: f32) -> vec3f {
    var w: f32 = px() * 2.25;
    var yLine: f32 = 1.86 * p.y - 0.091 * travelAmount() * sin(2.0 * t + 2.13 * p.x);
    var y: f32 = cell(yLine);
    var row: f32 = floor(yLine + 0.5);
    var side: f32 = 1.0 - 4.0 * fract(0.5 * row);
    var travel: f32 = travelAmount() * 0.42 * sin(t + 1.27 * row);
    var u: f32 = side * (p.x * 2.91 - travel);
    var nearest: f32 = floor(u + 0.5);
    var wave: f32 = travelAmount() * (0.77 * sin(2.0 * t - 0.87 * row) + 0.43 * cos(t + 0.55 * row)) - travel;
    var tempo: f32 = 3.0 * t + 1.37 * row + 0.94 * sin(t + row);
    var lipY: f32 = y + 0.169 + 0.021 * travelAmount() * sin(tempo);
    var bridge: f32 = clamp(min((0.152 - y) * 5.28, (y + 0.126) * 14.2), 0.0, 1.0);
    var nose: f32 = (0.136 + 0.147 * shape) * bridge;
    var lips: f32 = 0.074 * bell(52.0 * (lipY - 0.022)) + 0.069 * bell(51.0 * (lipY + 0.023));
    var jaw: f32 = 0.111 * bell(15.2 * (y + 0.311)) - 0.127 * smoothstep(0.319, 0.444, -y);
    var forehead: f32 = 0.054 * bell(19.0 * (y - 0.198)) - 0.15 * smoothstep(0.244, 0.481, y);
    var profile: f32 = nose + lips + jaw + forehead;
    var zig: f32 = (0.141 + 0.071 * shape + 0.042 * travelAmount() * cos(tempo)) * (1.0 - 4.0 * abs(y));
    var border: f32 = janusCut(nearest, side, wave, zig, profile);
    var tileId: f32 = nearest - 1.0 + step(border, u);
    var leftCut: f32 = janusCut(tileId, side, wave, zig, profile);
    var rightCut: f32 = janusCut(tileId + 1.0, side, wave, zig, profile);
    var g: f32 = clamp(0.5 + ((tileId + 0.5) * side - wave) / 6.19, 0.0, 1.0);
    var x: f32 = u - tileId;
    var edge: f32 = min(min(u - leftCut, rightCut - u), 0.5 - abs(y));
    var parity: f32 = 2.0 * fract(0.5 * (tileId + row));
    var ink: vec3f = vec3f(0.031, 0.062, 0.138);
    var bone: vec3f = vec3f(0.99, 0.872, 0.679);
    var gold: vec3f = vec3f(0.967, 0.598, 0.154);
    var jade: vec3f = vec3f(0.067, 0.406, 0.423);
    var base: vec3f = mix(ink, bone, parity);
    var counter: vec3f = mix(bone, ink, parity);
    var col: vec3f = mix(base, mix(jade, bone, parity), g * 0.87);
    var curls: f32 = cell(8.1 * length(vec2f(x - 0.125, 1.29 * (y - 0.146))) + angleOf(vec2f(x - 0.125, y - 0.146)) / TAU + 0.31 * travelAmount() * sin(tempo));
    var hair: f32 = mix(leftCut - tileId - 0.044, 0.334 + 0.044 * cos(7.8 * y + travelAmount() * 0.46 * cos(tempo)), g);
    var locks: vec3f = ink + gold * (0.17 + 0.61 * bell(curls * 7.0));
    col = mix(col, locks, aa(x - hair, w));
    var bridgeArc: f32 = abs(x - 0.55) + 0.075 * travelAmount() * sin(tempo + 3.3 * y);
    var angle: f32 = y - 0.49 * bridgeArc + g * (1.71 * bridgeArc * bridgeArc - 0.54 * y * y);
    var fan: f32 = abs(cell(5.41 * angle + 2.11 * x));
    var luster: f32 = pulse(31.0 * x + 4.2 * y + 0.72 * travelAmount() * sin(tempo - y));
    var rib: f32 = aa(fan - 0.053, w * 5.41) * smoothstep(0.022, 0.081, edge);
    col = mix(col, counter, rib * (0.53 + 0.41 * g));
    col += gold * g * (0.08 + 0.39 * luster) * bell(6.7 * (fan - 0.16));
    col *= 1.0 - 0.57 * relief * bell(21.0 * edge);
    col += bone * relief * 0.28 * bell((edge - 0.037) * 67.0);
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
