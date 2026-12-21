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

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    var theta: f32 = angleOf(p);
    var sun: f32 = length(p);
    var dark: f32 = ridge(cos(11.0 * sun - 6.0 * theta - 8.0 * t));
    col = pigment(0.872) * (0.186 + 0.49 * dark) * bell(2.21 * (sun - 1.07));
    // The far vault refracts the central light through successive layers of vapour.
    var radial: f32 = length(p);
    var bearing: f32 = angleOf(p);
    var spiralFlow: f32 = -2.49 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    var sootUV: vec2f = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2f(-p.y, p.x));
    var soot: f32 = relief(sootUV);
    var patina: f32 = relief(4.86 * sootUV + vec2f(1.29 * soot));
    var fume: f32 = bell(13.5 * (soot + 0.26 * patina - 0.71));
    var beam: f32 = ridge(cos(3.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    var bronze: vec3f = mix(pigment(0.183), vec3f(1.0, 0.95, 0.66), 0.18);
    var indigo: vec3f = mix(pigment(0.681), vec3f(0.86, 0.91, 1.0), 0.083);
    var descent: f32 = bell(1.79 * (radial - 1.123));
    var vault: vec3f = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.35 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    // Feathered eddies and a train of down mark the wake of each orbit.
    var gyre: f32 = 3.0 * (theta + t) - 3.76 * radial + 0.27 * sin(6.0 * theta + 3.0 * t);
    var vane: f32 = ridge(cos(gyre));
    var spray: f32 = cell(8.0 * radial + 0.54 * sin(gyre + 0.871 * soot) - 6.0 * t / TAU);
    var wake: f32 = smoothstep(0.53, 1.39, sun);
    col *= 1.0 - 0.57 * wake;
    col += indigo * (vane + 0.17) * (0.137 + 0.86 * bell(11.7 * spray)) * wake * (0.41 + patina);
    var divide: f32 = pulse(3.0*t+2.67);
    col += pigment(0.137)*(0.36+1.89*divide)*bell(4.17*sun);
    var rd: vec3f = normalize(vec3f(p,3.06));
    var rayEye: vec3f = vec3f(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.06);
        rd = rigDirection(normalize(vec3f(rd.xy * rigFov(), rd.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    // Three pressure fronts converge through a stratified luminous cloud.
    // Integrate extinction toward the core and let gas in front veil the rear arms.
    var mist: vec3f = vec3f(0.0);
    var transmittance: f32 = 1.0;
    var entry: f32 = max(0.01, dot(vec3f(0.0, 0.0, 3.08) - rayEye, rd) - 1.28);
    for (var i: i32 = 0; i < 17; i++) {
        var z: f32 = entry + f32(i) * 0.16;
        var q: vec3f = rayEye + z * rd - vec3f(0.0, 0.0, 3.08);
        var r: f32 = length(q.xy);
        var angle: f32 = angleOf(q.xy);
        var expansion: f32 = t - 3.47 * r + 0.87 * q.z + 0.47 * sin(2.0 * angle - t);
        var curl: f32 = 3.0 * angle - 4.16 * r - 1.76 * q.z + 0.89 * sin(expansion) - 1.43 * sin(t);
        var altitude: f32 = q.z + 0.19 * sin(curl - expansion) + 0.34 * q.x - 0.21 * q.y;
        var cluster: f32 = grit(q.xy * (6.23 + 0.61 * divide) + vec2f(q.z + sin(expansion), 0.57 * cos(curl)));
        var sediment: f32 = 0.36 * sin(9.27 * r - 2.0 * t + 2.13 * cluster);
        var spiral: f32 = curl + sediment + 1.78 * (cluster - 0.5);
        var plume: f32 = ridge(cos(spiral));
        var disc: f32 = bell(4.37 * altitude) * bell(2.31 * (r - 0.57));
        var lobe: f32 = 0.59 + 0.41 * sin(2.0 * expansion + curl + 1.37 * q.z);
        var ridgeGlow: f32 = bell(8.32 * sin(2.0 * spiral + 3.28 * cluster));
        var ring: f32 = 10.34 * r + 1.73 * cluster - 3.0 * t / TAU;
        var dust: f32 = bell(13.4 * cell(ring)) * (1.0 - smoothstep(0.24, 0.67, fwidth(ring)));
        var knot: f32 = smoothstep(0.63, 0.93, cluster) * (0.41 + 0.59 * pulse(1.36 * q.x + 3.0 * t));
        var ions: vec3f = mix(indigo, bronze, lobe);
        var energy: f32 = disc * (0.13 + 0.86 * cluster) * (0.08 + 0.52 * plume + 0.27 * ridgeGlow);
        var flare: vec3f = vec3f(1.04, 0.73, 0.57) * (2.41 * knot + 1.63 * dust + ridgeGlow * plume);
        mist += transmittance * energy * (ions * (0.59 + 1.27 * lobe) + flare);
        transmittance *= 1.0 - 0.38 * energy;
    }
    col = col * transmittance + mist;

    // Carry linear light and coverage separately until the final resolve.
    col *= 0.86 + 0.26 * glow;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
