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

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn crest(x: f32) -> f32 {
    var u: f32 = clamp(x, 0.0, 1.0);
    var q: f32 = u * u * u;
    return q * q;
}

fn pigment(tint: f32) -> vec3f {
    var dye: vec3f = vec3f(0.5) + 0.5 * cos(TAU * (vec3f(hue + tint) + vec3f(0.0, 0.67, 0.33)));
    return dye * dye + vec3f(0.016, 0.008, 0.028);
}

// Continuous caustics in world space keep the reflected pattern attached.
fn cascade(point: vec3f, t: f32) -> f32 {
    var q: vec3f = point;
    var f: f32 = 0.0;
    var a: f32 = 0.58;
    for (var i: i32 = 0; i < 4; i++) {
        q = q.yzx * 1.73 + sin(q.zxy + t) * 0.91 + vec3f(0.81, 1.39, 2.62);
        f += a * dot(sin(q), cos(q.yzx)) * 0.47;
        a *= 0.56;
    }
    return f;
}

fn drift(d: vec3f, t: f32, tint: f32) -> vec3f {
    var v: vec3f = 2.7 * d + vec3f(0.19 * sin(2.0 * t + 1.56 * d.y), 0.28, 0.57 * sin(t - 1.83 * d.x));
    var a: f32 = cascade(v, t);
    var b: f32 = cascade(v * 1.86 + a, -t);
    var dust: f32 = bell(5.71 * (d.y + 0.53 * a - 0.27 * b));
    var light: vec3f = pigment(tint + 0.18 * b) * (0.17 + 0.14 * a + 0.48 * dust);
    light += pigment(tint + 0.41 + 0.13 * a) * (0.21 + 0.55 * dust) * (0.34 + b * b);
    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var grid: vec2f = d.xy * (31.0 + 46.0 * k) + vec2f(sin(k + t), cos(t - k)) * (1.21 + k * 0.81);
        var id: vec2f = floor(grid);
        var seed: f32 = fract(dot(id, vec2f(0.43521, 0.7813)) + 0.076 * k);
        var off: vec2f = 0.5 + 0.33 * sin(vec2f(131.0, 248.0) * seed);
        var q: vec2f = fract(grid) - off;
        var sparkle: f32 = crest(cos(41.0 * seed - t));
        light += (vec3f(0.35) + pigment(tint + seed)) * (0.34 + 0.16f) * sparkle * bell(28.0 * length(q));
    }
    return light;
}

fn turn(q: vec3f, yaw: f32, pitch: f32) -> vec3f {
    var v: vec2f = rot(q.xz, yaw);
    return vec3f(v.x, rot(vec2f(q.y, v.y), pitch));
}

// The mantle turns inside out along a fluted lip. Growth bands wrap
// continuously around the bore and diffuse into the submerged back wall.
fn mantle(w: vec3f, t: f32) -> vec4f {
    var p: vec3f = w * 1.117 - vec3f(0.0, 0.06552, 0.0);
    var swell: f32 = 2.0 * t - 1.47 * p.x + 2.23 * p.z;
    var q: vec2f = p.xy - vec2f(0.16 * sin(t + 1.43 * p.z), 0.56 + 0.14 * sin(swell));
    q.y *= 1.21;
    var r: f32 = length(q);
    var a: f32 = atan2(q.y, q.x + 0.00001);
    var flare: f32 = p.z + 0.18 * sin(3.0 * a + t) + 0.093 * cos(5.0 * a - 2.0 * t);
    var rib: f32 = sin(13.0 * a + 1.31 * flare + 0.77 * sin(5.0 * a - t));
    var margin: f32 = 0.94 + 0.131 * sin(4.0 * a + 2.0 * t) + 0.076 * rib;
    var lip: f32 = r - margin;
    var wall: f32 = flare + 0.42 - 0.69 * lip * lip - 0.23 * cos(2.0 * a - t);
    var arc: f32 = length(vec2f(lip, wall * 0.91));
    var pore: f32 = arc - (0.37 + 0.058 * rib + 0.047 * cos(2.0 * swell));
    var slit: f32 = -wall + 0.21 * lip - 0.089 - 0.147 * rib;
    var seam: f32 = atan2(wall, lip + 0.00001);
    var striation: f32 = cos(17.0 * seam + 2.7 * rib - swell);
    var nacre: f32 = abs(pore + 0.009 * striation) - 0.026;
    var roll: f32 = max(0.046 - abs(nacre - slit), 0.0);
    var distanceToLip: f32 = max(nacre, slit) + roll * roll / 0.184;
    return vec4f(max((0.27 - r) * 0.69, 0.332 * distanceToLip), seam, rib, a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var ray: vec3f = normalize(vec3f(p, 2.33));
    var rayEye: vec3f = vec3f(0.19 * sin(2.0 * t), 0.69, -3.37);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 3.37);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    var turnAngle: f32 = 0.21 * sin(t);
    var o: vec3f = turn(rayEye, turnAngle, -0.13 + 0.18 * cos(t));
    var d: vec3f = turn(ray, turnAngle, -0.13 + 0.18 * cos(t));
    // Split the shafts through moving water above the open shell.
    var depth: f32 = max(0.27, 1.79 - ray.y * 2.53);
    var u: f32 = (p.x + 0.71 * sin(t)) / depth;
    var noise: f32 = cascade(ray * vec3f(4.1, 5.4, 1.1), t);
    var shaft: f32 = cos(14.0 * u + 2.31 * sin(7.3 * u + t) + 1.23 * noise);
    var caustic: f32 = crest(cos(37.0 * u + 3.23 * shaft + 3.7 * noise + t));
    var sky: vec3f = drift(ray * vec3f(1.12, 2.13, 0.71), t, 0.621) * 0.61;
    sky += (pigment(0.843) + vec3f(0.16)) * (0.068 + 0.064 * shaft + 0.37 * caustic * bell(noise * 2.1)) / (depth * depth + 0.31);
    var col: vec3f = sky;
    var axial: f32 = dot(vec3f(0.0, 0.56, 0.0) - o, d);
    var z: f32 = max(0.001, axial - 1.96);
    var farZ: f32 = axial + 2.0;
    var pixel: f32 = max(0.00054, 1.84 / (resolution.y * zoom));
    if (rigChanged()) { pixel *= rigFov(); }
    var closest: f32 = 2.0;
    var hit: vec4f = vec4f(1.0);
    for (var i: i32 = 0; i < 65; i++) {
        var surface: vec4f = mantle(o + z * d, t);
        if (surface.x < hit.x) { hit = surface; closest = z; }
        if (surface.x < pixel * 0.28 || z > farZ) { break; }
        z += surface.x * 0.81;
    }
    var scattered: f32 = bell(18.6 * hit.x);
    col += (pigment(0.793) + vec3f(0.18)) * scattered * (0.14 + 0.21 * glow);
    if (hit.x < 1.21 * pixel && closest < farZ) {
        var pos: vec3f = o + d * closest;
        var e: vec2f = vec2f(1.0, -1.0) * max(0.0019, pixel * 1.18);
        var grad: vec3f = e.xyy * mantle(pos + e.xyy, t).x + e.yyx * mantle(pos + e.yyx, t).x
            + e.yxy * mantle(pos + e.yxy, t).x + e.xxx * mantle(pos + e.xxx, t).x;
        var n: vec3f = grad / max(0.000001, length(grad));
        var reflected: vec3f = reflect(d, n);
        var ao: f32 = smoothstep(0.0, 0.059, mantle(pos + 0.173 * n, t).x);
        var key: vec3f = normalize(vec3f(-0.44 + 0.32 * sin(2.0 * t), 0.71, -0.52));
        var light: f32 = 0.19 + 0.81 * max(0.0, dot(key, n));
        var silver: f32 = crest(dot(key, reflected));
        var facing: f32 = clamp(-dot(d, n), 0.0, 1.0);
        var fresnel: f32 = 1.0 - facing;
        var grain: f32 = cascade(pos * vec3f(6.7, 4.1, 3.6), t);
        var growth: f32 = 11.0 * hit.y + 2.36 * hit.z + 0.87 * grain - 2.0 * t;
        var strata: f32 = bell(17.0 * cell(3.0 * growth / TAU)) * smoothstep(0.21, 0.92, facing);
        var caustics: f32 = bell(5.61 * (reflected.x + 0.16 * sin(9.81 * reflected.z + t)));
        var thickness: f32 = 0.171 * cos(growth) + 0.177 * fresnel + 0.064 * grain;
        var enamel: vec3f = mix(pigment(0.886 + thickness), vec3f(0.91, 0.87, 1.0), 0.33 + 0.18 * strata);
        var interior: vec3f = pigment(0.687 + 0.09 * sin(hit.w + 2.0 * t)) * (0.28 + caustics);
        var film: vec3f = enamel * (light + 0.36 * strata) * (0.36 + 0.67 * ao) + interior * fresnel;
        film += vec3f(0.89, 0.94, 1.0) * (1.21 * silver * silver + 0.43 * caustics + 0.16 * caustic);
        film += drift(reflected, t, 0.821) * (0.11 + 0.31 * fresnel);
        col = mix(col, film, 1.0 - smoothstep(0.27, 1.21, hit.x / pixel));
    }
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
