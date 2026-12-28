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

fn catBand(center: f32, front: f32) -> f32 {
    var ramp: f32 = 5.0 - 20.0 * abs(cell((center - 5.0) / 20.0));
    return clamp(0.543 + 0.179 * (ramp - front), 0.0, 1.0);
}

fn cheekCut(edgeID: f32, y: f32, front: f32, t: f32) -> f32 {
    var stage: f32 = catBand(edgeID, front);
    var parity: f32 = 1.0 - 4.0 * fract(0.5 * floor(edgeID));
    var v: f32 = cell(y);
    var stairs: f32 = smoothstep(0.0, 0.279, stage) * (1.0 - smoothstep(0.31, 0.633, stage));
    var cheeks: f32 = smoothstep(0.296, 0.907, stage);
    var shoulder: f32 = 0.131 * clamp((0.227 - abs(v)) * 13.1, -1.0, 1.0);
    var bend: f32 = -0.104 * sin(TAU * v) + 0.024 * travelAmount() * cos(2.0 * t + PI * edgeID) * sin(2.0 * TAU * v);
    return parity * (stairs * shoulder + cheeks * bend);
}

fn pattern(p: vec2f, t: f32) -> vec3f {
    var uv: vec2f = p * 2.529;
    var w: f32 = 2.529 * px();
    var front: f32 = travelAmount() * (1.32 * sin(t + 0.19 * sin(2.0 * t - 0.76 * uv.y)) + 0.217 * sin(3.0 * t + 1.221));

    // One vertical boundary owns the cut on both sides of each column.
    var boundary: f32 = floor(uv.x) + 0.5;
    var bend: f32 = cheekCut(boundary, uv.y, front, t);
    var side: f32 = uv.x - boundary - bend;
    var colID: f32 = floor(uv.x) + step(0.0, side);
    var odd: f32 = 2.0 * fract(0.5 * colID);
    var dir: f32 = 1.0 - 2.0 * odd;
    var stage: f32 = catBand(colID, front);
    var x: f32 = uv.x - colID;
    var dx: f32 = abs(x);
    var roof: f32 = smoothstep(0.0, 0.269, stage) * (1.0 - smoothstep(0.281, 0.618, stage));
    var teeth: f32 = smoothstep(0.193, 0.728, stage);
    var mask: f32 = smoothstep(0.539, 0.939, stage);
    var beat: f32 = 2.0 * t + PI * colID;
    var height: f32 = 0.151 + 0.173 * shape + 0.063 * travelAmount() * sin(beat);
    var point: f32 = max(0.0, 1.0 - 5.69 * abs(dx - 0.318));
    var crown: f32 = roof * max(0.0, 1.0 - 2.0 * dx) * 0.263;
    var cut: f32 = crown + teeth * (height * point + 0.081 * max(0.0, 1.0 - 3.27 * dx));
    var y: f32 = cell(dir * uv.y - cut) + cut;
    var row: f32 = floor(dir * uv.y - cut + 0.5);
    var seam: f32 = min(abs(side), (0.5 - abs(y - cut)) / (1.0 + 0.51 * teeth));
    var q: vec2f = vec2f(dx, y);

    var ink: vec3f = vec3f(0.047, 0.041, 0.092);
    var ochre: vec3f = vec3f(0.941, 0.518, 0.149);
    var indigo: vec3f = vec3f(0.224, 0.174, 0.353);
    var blush: vec3f = vec3f(0.981, 0.537, 0.479);
    var pearl: vec3f = vec3f(1.0, 0.884, 0.677);
    var shade: f32 = 2.0 * fract(row * 0.5);
    var fur: vec3f = mix(ochre, indigo, odd);
    var back: vec3f = mix(indigo, ochre, odd);
    var outcrop: f32 = 0.661 * dx + abs(y - cut) - 0.969 * teeth;
    var col: vec3f = mix(fur, back, shade * aa(-outcrop - w, w));
    var insert: f32 = dx + abs(y - crown);
    var split: f32 = smoothstep(0.261, 0.491, stage) * (1.0 - smoothstep(0.469, 0.679, stage));
    var diamond: f32 = insert - (0.31 + 0.051 * travelAmount() * sin(beat)) * roof;
    col = mix(col, pearl, aa(diamond, w) * smoothstep(0.0, 0.031, roof));
    col = mix(col, ink, aa(diamond + 0.091, w));
    var angular: f32 = abs(dx + 0.73 * abs(y - 0.041) - 0.294) - 0.011;
    col = mix(col, pearl, aa(angular + 0.079 * (1.0 - split), w));

    // The split lozenge grows a woven chevron. Maintain the same
    // shared outline while the slanted threads reverse between rows.
    var incline: f32 = 1.07 * dx - 1.41 * dx * dx;
    var tuft: f32 = y - incline * mask + 0.061 * sin(beat - 4.1 * y + row * 1.73) * travelAmount();
    var dart: f32 = abs(tuft + 0.051) + 0.47 * dx;
    var pleat: f32 = cell(7.3 * tuft - 2.41 * dx + 1.04 * q.y * q.y);
    var pile: f32 = bell(7.4 * pleat);
    var nap: f32 = pulse(29.3 * dx + 7.1 * abs(pleat) - 1.7 * y + 0.71 * sin(beat + row));
    var insertEdge: f32 = dart - 0.41 * mask;
    var velvet: f32 = smoothstep(0.016, 0.042, seam);
    var thread: vec3f = mix(back, pearl, (0.07 + 0.56 * pile) * (0.41 + 0.59 * nap));
    col = mix(col, thread, velvet * aa(insertEdge, w) * mask);
    col = mix(col, blush, velvet * aa(abs(insertEdge + 0.039) - 0.011, w) * mask);
    col *= 1.0 - velvet * relief * 0.44 * bell(21.0 * (insertEdge - 0.031));
    col += pearl * velvet * (0.097 + 0.33 * pile) * nap * teeth;
    col += pearl * relief * (0.34 * bell(71.0 * (seam - 0.038)) + 0.153 * bell(7.0 * (x - 0.211 * travelAmount() * cos(beat))));
    return mix(col, ink, aa(seam - 0.013, w));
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
