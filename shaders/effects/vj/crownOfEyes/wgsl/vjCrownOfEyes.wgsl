@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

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

fn segment(v: vec2f, a: vec2f, b: vec2f) -> f32 {
    var axis: vec2f = b - a;
    var h: f32 = clamp(dot(v - a, axis) / max(0.000001, dot(axis, axis)), 0.0, 1.0);
    return length(v - a - h * axis);
}

fn fold(v: vec2f, count: f32) -> vec2f {
    var a: f32 = cell(angleOf(v) * count / TAU) * TAU / count;
    return length(v) * vec2f(cos(a), abs(sin(a)));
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

// Signed profile of a rounded band with a moving reflection and two cut edges.
fn enamel(d: f32, width: f32, tint: f32, light: f32) -> vec3f {
    var v: f32 = d / width;
    var aa: f32 = max(fwidth(v), 0.001);
    var cover: f32 = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, abs(v));
    var sheen: f32 = ridge(cos(3.6 * v + light)) + 0.22 * ridge(cos(11.0 * v - light));
    var metal: vec3f = pigment(tint + 0.1 * v) * (0.14 + 0.96 * sheen);
    return cover * (metal + vec3f(0.34 * sheen * sheen)) + 0.64 * neon(abs(d) - width, width * 0.065, tint + 0.14);
}

// Smooth lattice field. Integer corner products stay inside exact f32 range.
fn grit(p: vec2f) -> f32 {
    var base: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var u: vec4f = vec4f(base.x) + vec4f(0.0, 1.0, 0.0, 1.0);
    var v: vec4f = vec4f(base.y) + vec4f(0.0, 0.0, 1.0, 1.0);
    u -= 251.0 * floor(u / 251.0);
    v -= 241.0 * floor(v / 241.0);
    var z: vec4f = (u + vec4f(57.0)) * (v + vec4f(83.0)) + u * u + v * v;
    z -= 257.0 * floor(z / 257.0);
    z = fract(z * z / 263.0);
    return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

fn relief(p: vec2f) -> f32 {
    var q: vec2f = vec2f(1.69 * p.x - 1.34 * p.y, 1.34 * p.x + 1.69 * p.y);
    return 0.56 * grit(p) + 0.29 * grit(q) + 0.15 * grit(5.17 * p);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let proj = projectPlane((position.xy - 0.5 * resolution) / resolution.y);
    var delta = (2.0 * position.xy - resolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * resolution.y; }
    var p: vec2f = delta / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    var outer: f32 = angleOf(p);
    var sun: f32 = length(p);
    var petals: f32 = cell(sun * 4.5 + 0.22 * sin(13.0 * outer + 4.0 * t) - 3.0 * t / TAU);
    var cloud: f32 = ridge(sin(8.0 * outer - 2.0 * t + 1.8 * sin(7.0 * sun - 3.0 * t)));
    col = pigment(0.705) * (0.23 + 0.58 * cloud + 0.4 * bell(11.0 * petals)) * bell(3.1 * (sun - 0.92));
    // The far vault refracts the central light through successive layers of vapour.
    var radial: f32 = length(p);
    var bearing: f32 = angleOf(p);
    var spiralFlow: f32 = 1.31 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    var sootUV: vec2f = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2f(-p.y, p.x));
    var soot: f32 = relief(sootUV);
    var patina: f32 = relief(4.86 * sootUV + vec2f(1.29 * soot));
    var fume: f32 = bell(13.5 * (soot + 0.26 * patina - 0.71));
    var beam: f32 = ridge(cos(7.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    var bronze: vec3f = mix(pigment(0.175), vec3f(1.0, 0.95, 0.66), 0.18);
    var indigo: vec3f = mix(pigment(0.594), vec3f(0.86, 0.91, 1.0), 0.083);
    var descent: f32 = bell(1.79 * (radial - 1.123));
    var vault: vec3f = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.11 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    // Backlit stained glass. Lead seams and irregular inclusions frame the mechanism.
    var lancet: vec2f = rot(p, 0.111 * cos(t)) * vec2f(2.31, 1.63);
    var grid: f32 = min(abs(cell(lancet.x + lancet.y)), abs(cell(lancet.x - lancet.y)));
    var glassSeed: f32 = grit(floor(vec2f(lancet.x + lancet.y, lancet.x - lancet.y) + vec2f(0.5)));
    var vitreous: f32 = relief(lancet * 7.8 + vec2f(0.33 * sin(2.0 * t), 0.27 * cos(t)));
    var windowColor: vec3f = pigment(0.443 + 0.39 * glassSeed) * (0.131 + 0.73 * vitreous) * (0.19 + 0.94 * beam);
    windowColor += bronze * (0.079 + glassSeed * 0.19) * bell(37.31 * (grid - 0.061));
    col = mix(col, windowColor * smoothstep(0.014, 0.041, grid), smoothstep(0.74, 1.26, radial) * 0.86);
    // Unproject each level about a common axle.
    var tilt: f32 = 0.566 * sin(t + 0.37);
    var yaw: f32 = 0.264 * cos(2.0 * t);
    var inclination: vec2f = vec2f(sin(tilt),sin(yaw));
    var denom: f32 = max(0.51,1.0 + dot(inclination,p) * 0.41);
    var plate: vec2f = p / (denom * vec2f(cos(tilt),cos(yaw)));
    var axis: vec2f = (inclination + 0.41 * p) / denom;
    var well: vec2f = plate + 0.17 * axis;
    for (var ringIndex: i32 = 0; ringIndex < 3; ringIndex++) {
        var rank: f32 = f32(ringIndex);
        var ringUV: vec2f = well + 0.067 * axis * rank;
        var theta: f32 = angleOf(ringUV);
        var rotor: f32 = theta + 0.36 * cos(3.14159 * rank) * sin(t - 1.71 * rank) + 1.88 * rank;
        var steps: f32 = 21.0 + 3.0 * rank;
        var run: f32 = cell(rotor * steps / TAU);
        var arc: f32 = length(ringUV) - 1.07 - rank * 0.213 - 0.067 * sin(6.0 * theta + rank - 3.0 * t);
        var groove: f32 = abs(arc) - (0.043 + 0.027 * pulse(t + rank));
        var panel: f32 = max(groove, abs(run) - 0.487);
        var metalGlow: f32 = ridge(cos(rotor * 5.0 + 21.0 * arc + 0.671 * patina));
        var filigree: f32 = bell(11.0 * cell(run * 4.0 + 0.53 * cos(63.2 * arc)));
        var metal: vec3f = bronze * (0.039 + 0.61 * metalGlow + 0.17 * filigree) * (0.46 + patina);
        metal += indigo * bell(131.0 * (groove + 0.024)) * (0.48 + 0.55 * beam);
        metal += bronze * (1.61 + 0.16f) * bell(119.0 * length(vec2f(arc, run * 0.37))) * (0.16 + metalGlow);
        var crown: f32 = sqrt(max(0.0,1.0 - 201.0 * arc * arc));
        var shoulder: f32 = bell(12.0 * (11.0 * arc - crown * cos(theta - t)));
        metal *= 0.33 + 0.79 * crown;
        metal += shoulder * bronze * (0.43 + metalGlow);
        col = mix(col, metal, (1.0 - smoothstep(-0.015, 0.001, panel)));
        col += bronze * bell(133.0 * panel) * (0.143 + 0.66 * metalGlow);
    }
    var turn: f32 = 0.57 * 0.24f + 0.074 * sin(t) + 0.041 * sin(3.0 * t);
    var orbit: vec2f = rot(plate,turn);
    var beat: f32 = -0.087 * sin(2.0 * t) + 0.68 * 0.24f;
    var breath: f32 = 0.049 * sin(4.0 * t) + 0.108 * 0.18f;
    // Turns of the small gears run against the sweep of the long arms.
    var axle: vec2f = vec2f(1.237 + 0.13 * cos(3.0 * t), 0.0);
    var gearUV: vec2f = fold(rot(plate + 0.044 * axis,beat),6.0) - axle;
    var gearBack: vec2f = fold(rot(well,beat),6.0) - axle;
    var gearR: f32 = length(gearUV);
    var gearA: f32 = angleOf(gearUV);
    var cog: f32 = smoothstep(-0.34, 0.24, cos(16.0 * gearA + 9.0 * t));
    var tooth: f32 = max(gearR - 0.216 - 0.039 * cog, 0.152 - gearR);
    var beamSpoke: f32 = max(abs(cell(6.0 * gearA / TAU + 3.0 * t / TAU)) - 0.061, gearR - 0.18);
    var gearEdge: f32 = min(gearR - 0.061, min(tooth, beamSpoke));
    var brass: f32 = ridge(cos(3.1 * gearUV.x + 9.61 * gearUV.y - t));
    var gear: vec3f = bronze * (0.087 + 0.34 * vitreous + 0.721 * brass) + indigo * bell(153.1 * gearEdge);
    var deepR: f32 = length(gearBack);
    var toothBack: f32 = smoothstep(-0.34,0.24,cos(16.0 * angleOf(gearBack) + 9.0 * t));
    var sideD: f32 = max(min(gearR - 0.039 * cog,deepR - 0.039 * toothBack) - 0.216,0.152 - max(gearR,deepR));
    var cutZ: f32 = clamp(abs(tooth) / max(0.001,abs(gearR - deepR)),0.0,1.0);
    var gearSide: vec3f = bronze * (0.14 + 0.13 * toothBack + 0.62 * brass) * (1.0 - 0.69 * cutZ);
    col = mix(col,gearSide,1.0 - smoothstep(-0.007,0.004,sideD));
    gear += bronze * 0.81 * bell(51.0 * length(gearUV - vec2f(0.016,0.026)));
    col = mix(col, gear, 1.0 - smoothstep(-0.011, 0.004, gearEdge));
    // Fan a pleated aperture through the clockwork. The curved
    // seams are shared by the enamel and the fibre caustics.
    var radius: f32 = length(orbit);
    var bearingRing: f32 = angleOf(orbit);
    var torsion: f32 = 0.42 * sin(2.0 * t - 3.8 * radius) + 0.18 * cos(bearingRing * 3.0 - t);
    var arc: f32 = 12.0 * (bearingRing + torsion + 1.14 * radius);
    var rib: f32 = abs(cell(arc / TAU));
    var depth: f32 = 0.17 * sin(arc) + 0.031 * cos(3.0 * arc + 1.2);
    var outerLip: f32 = 0.823 + 0.09 * sin(5.0 * bearingRing + t) + 0.083 * depth + 0.11 * breath;
    var innerLip: f32 = 0.419 + 0.112 * rib + 0.052 * cos(3.0 * bearingRing - t);
    var shell: f32 = max(radius - outerLip, innerLip - radius);
    var split: f32 = 0.041 * (1.0 + cos(2.0 * t - 6.7 * radius));
    var cut: f32 = max(shell, (split - rib) * 0.21);
    var flute: f32 = ridge(cos(6.0 * arc + 18.0 * radius));
    var light: f32 = 0.5 + 0.5 * cos(arc - 0.86 + depth);
    var fire: f32 = ridge(cos(33.0 * radius + 2.1 * depth - 2.0 * t + 2.0 * bearingRing));
    var skin: vec3f = bronze * (0.081 + 0.67 * light + 0.31 * flute) * (0.37 + patina);
    skin += pigment(0.23 + depth) * (0.071 + 0.82 * fire + 1.31 * flute * light);
    skin *= 0.41 + 0.59 * smoothstep(0.0, 0.13, -shell);
    col = mix(col, skin, 1.0 - smoothstep(-0.005, 0.003, cut));
    col += enamel(cut, 0.006, 0.091, arc + 2.0 * t);
    var thorn: vec2f = fold(rot(plate,beat),24.0);
    var bud: f32 = length(thorn - vec2f(0.482 + 0.038 * sin(12.0 * outer + 5.0 * t), 0.0));
    col += neon(bud - 0.038, 0.005, 0.09);
    col *= smoothstep(0.268, 0.322, sun);
    col += enamel(length(p) - 0.349 - breath * 0.25, 0.038, 0.24, 8.0 * angleOf(p) + t);
    col += neon(segment(thorn, vec2f(0.328, 0.0), vec2f(0.578, 0.052)), 0.006, 0.11);
    // A glass oculus reveals a luminous spiral beneath the innermost blades.
    var globeR: f32 = radial / (0.255 + 0.14 * breath);
    var dome: f32 = sqrt(max(0.0, 1.0 - globeR * globeR));
    var spiral: f32 = 4.0 * bearing + 15.16 * dome - 5.0 * t + 3.04 * soot;
    var spiralLight: f32 = ridge(cos(spiral)) * (0.41 + 0.61 * patina);
    var gem: vec3f = indigo * (0.34 + 1.26 * spiralLight + 0.71 * dome);
    gem += bronze * (0.37 + 0.86 * beam) * bell(16.4 * (globeR - 0.83));
    var look: vec2f = p - vec2f(0.063 * sin(2.0 * t + 0.37 * cos(5.0 * t)), 0.044 * cos(3.0 * t));
    var pupilCore: f32 = length(look * vec2f(1.46, 0.79));
    var striae: f32 = ridge(cos(27.0 * angleOf(look) + 13.7 * pupilCore + 2.0 * t));
    gem += bronze * (0.29 + 2.13 * striae) * bell(37.4 * (pupilCore - 0.113));
    gem *= smoothstep(0.041 + 0.043 * 0.18f, 0.091 + 0.043 * 0.18f, pupilCore);
    gem += vec3f(2.46 * bell(44.6 * length(p - vec2f(-0.047, 0.083))));
    col += gem * (1.0 - smoothstep(0.961, 1.0, globeR));
    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
