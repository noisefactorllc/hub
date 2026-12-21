@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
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

// A rift lifts a pair of striated basalt ridges. The strata share a
// displacement field so the bright seams follow the rising rock.
fn strata(pos: vec3f, t: f32) -> vec3f {
    var thrust: f32 = sin(2.0 * t - 1.43 * pos.y + 2.37 * pos.x + 0.68 * pos.z);
    var drift: f32 = 0.11 * pos.y + 0.059 * thrust;
    var bend: f32 = 0.19 * sin(2.37 * pos.y + t) - 0.13 * pos.y;
    var x: f32 = abs(pos.x + drift) - bend;
    return vec3f(x, pos.y - 0.096 * thrust, pos.z + 0.147 * sin(x * 2.36 - t));
}

fn sculpture(pos: vec3f, t: f32) -> vec2f {
    var rock: vec3f = strata(pos, t);
    var rise: f32 = 0.114 * sin(4.57 * rock.x + 2.0 * rock.z - t);
    var flute: f32 = abs(cell(4.61 * rock.x + 0.61 * rock.z));
    var cut: f32 = abs(cell(3.87 * rock.z - 1.39 * rock.x));
    var slot: f32 = max(flute, cut);
    var peak: f32 = 1.179 - 2.12 * abs(rock.x - 0.866) - 0.64 * abs(rock.z) + rise;
    var top: f32 = rock.y - peak + 0.61 * slot;
    var chamfer: f32 = 0.178 * flute + 0.074 * cut;
    var front: f32 = abs(rock.z) - 0.47 + 0.168 * rock.y + chamfer;
    var cleft: f32 = 0.22 + 0.15 * rock.y - rock.x + 0.21 * chamfer;
    var outer: f32 = rock.x - 1.29 + 0.23 * rock.y + 0.24 * chamfer;
    var cliff: f32 = max(max(0.68 * front, cleft), max(outer, 0.35 * top));
    return vec2f(0.61 * cliff, slot);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    // Hot gilded smoke inside a field of broken, counterturning temple rings.
    var sun: f32 = length(p);
    var theta: f32 = angleOf(p);
    var sigil: f32 = cell(sun * 4.2 - 2.0 * t / TAU + 0.14 * sin(9.0 * theta + t));
    var occult: f32 = ridge(sin(12.0 * theta + 5.0 * t + 3.0 * sin(3.0 * theta - t)));
    col = (pigment(0.54) * (0.3 + 0.61 * occult) * bell(3.0 * (sun - 0.81)) + pigment(0.68) * (0.08 + 0.88 * occult) * bell(25.0 * sigil));
    // The far vault refracts the central light through successive layers of vapour.
    var radial: f32 = length(p);
    var bearing: f32 = angleOf(p);
    var spiralFlow: f32 = 0.43 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    var sootUV: vec2f = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2f(-p.y, p.x));
    var soot: f32 = relief(sootUV);
    var patina: f32 = relief(4.86 * sootUV + vec2f(1.29 * soot));
    var fume: f32 = bell(13.5 * (soot + 0.26 * patina - 0.71));
    var beam: f32 = ridge(cos(7.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    var bronze: vec3f = mix(pigment(0.583), vec3f(1.0, 0.95, 0.66), 0.18);
    var indigo: vec3f = mix(pigment(0.129), vec3f(0.86, 0.91, 1.0), 0.083);
    var descent: f32 = bell(1.79 * (radial - 1.123));
    var vault: vec3f = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.21 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    var yaw: f32 = 0.29 * sin(t) + 0.074 * sin(3.0 * t);
    var pitch: f32 = 0.147 * cos(2.0 * t) - 0.049;
    var eye: vec3f = vec3f(0.0, 0.0, 3.27);
    var ray: vec3f = normalize(vec3f(p, -2.798));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, -1.0), 3.27);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, -1.0));
    }
    eye = vec3f(rot(eye.xz, yaw).x, eye.y, rot(eye.xz, yaw).y);
    ray = vec3f(rot(ray.xz, yaw).x, ray.y, rot(ray.xz, yaw).y);
    eye = vec3f(eye.x, rot(eye.yz, pitch));
    ray = vec3f(ray.x, rot(ray.yz, pitch));
    var depth: f32 = 1.62;
    var farDepth: f32 = 4.87;
    if (rigChanged()) {
        var eyeShift: f32 = length(eye) - 3.27;
        depth = max(0.001, depth + eyeShift);
        farDepth += eyeShift;
    }
    var w: f32 = max(0.00073, 1.58 / (resolution.y * zoom));
    if (rigChanged()) { w *= rigFov(); }
    var aura: f32 = 0.0;
    var result: vec2f = vec2f(1.0);
    for (var i: i32 = 0; i < 61; i++) {
        result = sculpture(eye + ray * depth, t);
        if (depth > farDepth || result.x < 0.59 * w) { break; }
        var stride: f32 = 0.79 * result.x;
        aura += bell(21.1 * result.x) * stride;
        depth += stride;
    }
    col += pigment(0.139) * (0.48 + glow) * aura;
    if (depth < farDepth && result.x < 1.43 * w) {
        var hit: vec3f = eye + ray * depth;
        var e: vec2f = vec2f(1.0, -1.0) * max(0.0018, w);
        var grad: vec3f = e.xyy * sculpture(hit + e.xyy, t).x + e.yyx * sculpture(hit + e.yyx, t).x
            + e.yxy * sculpture(hit + e.yxy, t).x + e.xxx * sculpture(hit + e.xxx, t).x;
        var n: vec3f = grad / max(length(grad), 0.000001);
        var lamp: vec3f = normalize(vec3f(-0.57 + 0.34 * sin(2.0 * t), 0.74, 0.59));
        var ao: f32 = clamp(0.47 * sculpture(hit + 0.09 * n, t).x / 0.09 + 0.53 * sculpture(hit + 0.047 * n, t).x / 0.047, 0.0, 1.0);
        var occlusion: f32 = smoothstep(0.0, 0.13, sculpture(hit + 0.039 * n + 0.21 * lamp,t).x);
        var mirror: vec3f = reflect(ray, n);
        var rim: f32 = 1.0 - clamp(dot(n, -ray), 0.0, 1.0);
        var shine: f32 = ridge(dot(mirror, lamp));
        var strip: f32 = bell(13.8 * (mirror.x + 0.31 * mirror.y + 0.19 * cos(t)));
        var specular: f32 = (1.38 * shine * shine + 0.54 * strip) * (0.18 + 0.82 * occlusion);
        var diffuse: f32 = 0.11 + 1.17 * max(0.0, dot(n, lamp)) * occlusion;
        var q: vec3f = strata(hit, t);
        var grain: f32 = relief(15.2 * (q.xy + 0.61 * q.zz));
        var join: f32 = cell(4.61 * q.x + 0.61 * q.z);
        var channel: f32 = bell(13.7 * (0.5 - abs(join)));
        var detail: f32 = cell(17.6 * q.x + 2.33 * q.z + 0.13 * grain);
        var lamina: f32 = bell(9.2 * detail) * (1.0 - smoothstep(0.011, 0.037, w));
        var stratum: f32 = 3.3 * q.y - 1.34 * q.x + 0.42 * q.z + 0.37 * grain;
        var crack: f32 = bell(11.7 * cell(stratum));
        var surge: f32 = ridge(cos(3.1 * q.y - 2.0 * t + 2.87 * q.x + 1.27 * q.z));
        var edge: f32 = bell(17.0 * (0.48 - result.y));
        var body: vec3f = indigo * (0.063 + 0.17 * grain + 0.19 * lamina);
        body += bronze * (0.13 * grain + 0.74 * crack * lamina + 0.47 * edge);
        var internal: vec3f = bronze * (0.062 + 1.48 * surge) * (channel + 0.47 * crack + 0.17 * lamina);
        internal += pigment(0.41) * (0.04 + 0.39 * surge) * edge;
        var polished: vec3f = body * diffuse + (bronze + vec3f(0.329)) * specular + indigo * (0.36 + 0.48 * grain) * rim * rim;
        col = mix(col, polished * (0.31 + 0.69 * ao) + internal, 1.0 - smoothstep(0.53, 1.43, result.x / w));
    }
    // Carry linear light and coverage separately until the final resolve.
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
