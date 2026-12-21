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

// Cast the program view into a layer at its authored distance from the rest eye.
// Bound the slope at grazing angles and keep the image upright through a dolly.
fn rigLayerUV(film: vec2f, lens: f32, depth: f32) -> vec2f {
    var right: vec3f = vec3f(1.0, 0.0, 0.0);
    var up: vec3f = vec3f(0.0, 1.0, 0.0);
    var ahead: vec3f = vec3f(0.0, 0.0, -1.0);
    var eye: vec3f = rigOrigin(vec3f(0.0), right, up, ahead, 5.0);
    var ray: vec3f = rigDirection(vec3f(film * rigFov(), -lens), right, up, ahead);
    var slope: f32 = lens / max(-ray.z, 0.12 * length(ray));
    return eye.xy * (lens / depth) + ray.xy * slope * max(0.12, 1.0 + eye.z / depth);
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

// Integer cell IDs keep the same lights in view when the camera reverses.
fn seedAt(id: vec2f) -> f32 {
    var x: u32 = u32(i32(id.x)) * 1597334677u + u32(i32(id.y)) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return f32((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

fn densityAt(p: vec2f) -> f32 {
    var a: vec2f = floor(p);
    var uv: vec2f = fract(p);
    var u: vec2f = uv * uv * (vec2f(3.0) - 2.0 * uv);
    var b: f32 = mix(seedAt(a), seedAt(a + vec2f(1.0, 0.0)), u.x);
    var c: f32 = mix(seedAt(a + vec2f(0.0, 1.0)), seedAt(a + vec2f(1.0)), u.x);
    return mix(b, c, u.y);
}

fn vaporAt(p: vec2f) -> f32 {
    var q: vec2f = p;
    var density: f32 = 0.0;
    var scale: f32 = 0.53;
    for (var j: i32 = 0; j < 5; j++) {
        density += scale * densityAt(q);
        q = vec2f(q.x * 1.72 + q.y * 1.15, q.y * 1.72 - q.x * 1.15) + vec2f(17.87, 8.21);
        scale *= 0.51;
    }
    return density;
}

// Glints remain inside their cells. The two planes share a camera and drift at different depths.
fn pinlights(uv: vec2f, scale: f32, t: f32, tint: f32, defocus: f32) -> vec3f {
    var q: vec2f = uv * scale;
    var id: vec2f = floor(q);
    var depth: f32 = seedAt(id);
    var orbit: f32 = TAU * seedAt(id + vec2f(11.0, 27.0));
    var center: vec2f = vec2f(0.17) + 0.66 * vec2f(seedAt(id + vec2f(97.0, 0.0)), seedAt(id - vec2f(23.0, 79.0)));
    var wind: vec2f = vec2f(cos(orbit + t), sin(orbit + 2.0 * t));
    var delta: vec2f = fract(q) - center - 0.076 * wind;
    var d: f32 = length(delta);
    var dotSize: f32 = 0.013 + 0.012 * depth;
    var aperture: f32 = max(dotSize + defocus * depth, 1.23 * scale / (resolution.y * zoom));
    var normalized: f32 = d / aperture;
    var transmission: f32 = dotSize / aperture;
    var glint: f32 = 0.36 + 0.64 * ridge(cos(orbit - 2.0 * t));
    var brightness: f32 = 8.0 * depth * depth * depth * glint * transmission * transmission;
    var light: f32 = bell(normalized) * (1.0 - smoothstep(0.035, 0.092, d));
    var rays: f32 = bell(110.0 * delta.x) + bell(110.0 * delta.y);
    light += 0.092 * rays * bell(21.0 * d) * smoothstep(0.8, 1.0, depth);
    return (pigment(tint + 0.21 * depth) + vec3f(0.32)) * light * brightness;
}

// Measure along curling spines. The same branch coordinates locate
// both orders of pinnae and their transmitted light.
fn frond(pos: vec3f, t: f32, tier: f32) -> vec2f {
    var radius: f32 = length(pos.xy);
    var swell: f32 = t - 4.1 * radius + 1.9 * tier;
    var bend: f32 = 0.22 * sin(swell) + 0.12 * cos(2.0 * t - 1.9 * pos.y);
    var sweep: f32 = 1.24 * radius - 0.34 * radius * radius + bend + tier * 0.94;
    var blade: vec2f = fold(rot(pos.xy, sweep), 5.0 + 2.0 * tier);
    var span: f32 = clamp(1.0 - abs(radius - 0.59) * 1.77, 0.0, 1.0);
    var width: f32 = 0.28 * span * (1.0 - 0.25 * tier);
    var z: f32 = pos.z + 0.25 * tier - 0.17 * sin(4.7 * radius + bend * 2.1 + tier)
        - 0.12 * sin(swell + pos.x * 2.4) - blade.y * (0.47 + 0.21 * sin(swell));
    var branch: f32 = radius - 0.69 * blade.y - 1.24 * blade.y * blade.y;
    var leaflet: f32 = abs(cell(branch * 11.0)) / 11.0;
    var edge: f32 = width - blade.y;
    var notch: f32 = 0.009 * cos(151.0 * blade.y - 54.0 * leaflet);
    var cut: f32 = max(leaflet - 0.01 - 0.119 * max(0.0, edge) - notch, -edge);
    var trunk: f32 = blade.y - 0.043 * max(0.0, 1.07 - radius);
    var shape: f32 = max(min(trunk, cut), max(radius - 1.16, 0.067 - radius));
    var skin: f32 = abs(z) - 0.018 - 0.017 * bell(51.0 * blade.y);
    return vec2f(0.46 * max(shape, skin), blade.y);
}

fn sculpture(pos: vec3f, t: f32) -> vec2f {
    var leading: vec2f = frond(pos, t, 0.0);
    var shadow: vec2f = frond(pos, t, 1.0);
    return vec2f(min(leading.x, shadow.x), step(shadow.x, leading.x));
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);
    var windowUV: vec2f = p;
    windowUV.x = windowUV.x * 1.41;
    var weatherUV: vec2f = windowUV;
    if (rigChanged()) { weatherUV = rigLayerUV(p, 2.81, 9.0) * vec2f(1.41, 1.0); }

    p *= 1.176 + 0.031 * cos(2.0 * t);
    p.x -= 0.067 * sin(2.0 * t);

    var mist: f32 = vaporAt(weatherUV * vec2f(3.31, 1.41) + vec2f(sin(t + 1.2 * weatherUV.y), 0.57 * cos(2.0 * t - 2.1 * weatherUV.x)));
    // Out-of-focus pinnae catch the same wave of light behind the crown.
    var pinna: vec2f = rot(weatherUV, -0.63 + 0.16 * cos(t));
    var bend: f32 = pinna.y + 0.31 * sin(2.9 * pinna.x + t) + 0.17 * mist;
    var flank: f32 = abs(bend);
    var rachis: f32 = pinna.x - 0.81 * flank - 0.54 * flank * flank;
    var vane: f32 = 0.5 + 0.5 * cos(29.0 * rachis + 2.31 * mist + 0.67 * sin(6.1 * bend - t));
    var light: f32 = bell(1.31 * bend) * (0.41 + 0.59 * ridge(cos(5.1 * rachis - 3.0 * t)));
    col = pigment(0.14 + 0.26 * mist) * (0.092 + 0.44 * light * vane * vane) * mist;
    col += pigment(0.318) * (0.24 + glow) * bell(2.36 * length(p));

    var yaw: f32 = 0.29 * sin(t);
    var pitch: f32 = 0.482 * cos(2.0 * t);
    var eye: vec3f = vec3f(0.0, 0.0, 3.27);
    var ray: vec3f = normalize(vec3f(p, -2.81));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, -1.0), 3.27);
        ray = rigDirection(normalize(vec3f(ray.xy * rigFov(), ray.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, -1.0));
    }
    eye = vec3f(rot(eye.xz, yaw).x, eye.y, rot(eye.xz, yaw).y);
    ray = vec3f(rot(ray.xz, yaw).x, ray.y, rot(ray.xz, yaw).y);
    eye = vec3f(eye.x, rot(eye.yz, pitch));
    ray = vec3f(ray.x, rot(ray.yz, pitch));
    var depth: f32 = 1.73;
    var farDepth: f32 = 4.83;
    if (rigChanged()) {
        var eyeShift: f32 = length(eye) - 3.27;
        depth = max(0.001, depth + eyeShift);
        farDepth += eyeShift;
    }
    var w: f32 = max(0.00073, 1.58 / (resolution.y * zoom));
    if (rigChanged()) { w *= rigFov(); }
    var aura: f32 = 0.0;
    var result: vec2f = vec2f(1.0);
    var surfaceDepth: f32 = depth;
    for (var i: i32 = 0; i < 58; i++) {
        if (depth > farDepth) { break; }
        var probe: vec2f = sculpture(eye + ray * depth, t);
        if (probe.x < result.x) {
            surfaceDepth = depth;
            result = probe;
        }
        if (probe.x < 0.59 * w) { break; }
        var stride: f32 = 0.871 * probe.x;
        aura += bell(21.1 * probe.x) * stride;
        depth += stride;
    }
    col += pigment(0.139) * (0.48 + glow) * aura;
    if (result.x < 1.43 * w) {
        var hit: vec3f = eye + ray * surfaceDepth;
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
        var specular: f32 = (2.61 * shine * shine + 0.54 * strip) * (0.18 + 0.82 * occlusion);
        var diffuse: f32 = 0.11 + 1.17 * max(0.0, dot(n, lamp)) * occlusion;
        var r: f32 = length(hit.xy);
        var tier: f32 = result.y;
        var across: f32 = frond(hit, t, tier).y;
        var spine: f32 = bell(across / (0.007 + w));
        var u: f32 = r - 0.69 * across - 1.24 * across * across;
        var fork: f32 = abs(cell(u * 11.0)) / 11.0;
        var vein: f32 = bell(fork / (w + 0.003));
        var ribs: f32 = vein + 0.42 * bell(3.6 * sin(103.0 * across - 61.0 * fork));
        var tip: f32 = smoothstep(0.46, 1.1, r);
        var gold: f32 = 0.296 + 0.207 * tip - 0.126 * result.y;
        var wave: f32 = ridge(cos(14.7 * r - 5.0 * t + 1.39 * hit.z));
        var polished: vec3f = pigment(gold) * (0.261 + diffuse) * (0.544 + ribs * 0.573);
        polished += (pigment(gold + 0.121) + vec3f(0.31)) * (specular + 0.671 * rim * rim);
        var internal: vec3f = pigment(0.281 - 0.21 * tip) * (0.173 + wave + 0.43 * 0.16f) * (spine + 0.82 * ribs);
        var sap: f32 = ridge(cos(8.6 * u + 12.0 * across - 2.0 * t + 0.74 * sin(t - 4.0 * r)));
        internal += pigment(gold + 0.38) * (0.27 + glow) * sap * (vein + 0.6 * spine);
        polished *= 1.0 - 0.39 * tier;
        col = mix(col, polished * (0.31 + 0.69 * ao) + internal, 1.0 - smoothstep(0.53, 1.43, result.x / w));
    }

    // Defocus increases as the nearest motes sweep across the focal plane.
    var nearWindow: vec2f = windowUV;
    if (rigChanged()) { nearWindow = rigLayerUV(vec2f(windowUV.x / 1.41, windowUV.y), 2.81, 2.9) * vec2f(1.41, 1.0); }
    var farWindow: vec2f = windowUV;
    if (rigChanged()) { farWindow = rigLayerUV(vec2f(windowUV.x / 1.41, windowUV.y), 2.81, 4.35) * vec2f(1.41, 1.0); }
    var flowUV: vec2f = nearWindow + vec2f(0.23 * sin(t - 1.71 * nearWindow.y), 0.19 + 0.07 * cos(2.0 * t));
    var motes: f32 = 0.46 + 0.64 * 0.16f + 0.53 * smoothstep(0.25, 0.91, abs(nearWindow.y));
    col += motes * pinlights(flowUV, 3.8, t, 0.18, 0.041);
    col += (0.32 + 0.43 * glow) * pinlights(rot(farWindow + vec2f(0.0, 0.26), -0.61), 10.0, t, -0.09, 0.012);

    // Carry linear light and coverage separately until the final resolve.
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
