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

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var p: vec2f = (2.0 * position.xy - resolution) / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    var advance: f32 = (8.0 * t + 0.79 * sin(3.0 * t)) / TAU;
    var eye: vec2f = p - vec2f(0.151 + 0.059 * cos(2.0 * t), 0.037 * sin(3.0 * t));
    var r: f32 = length(eye);
    var a: f32 = angleOf(eye);
    var eclipse: f32 = 0.117 + 0.025 * cos(3.0 * t) + 0.022 * 0.18f;
    var corona: f32 = 0.58 + 0.42 * cos(17.0 * a + 2.0 * t + 1.87 * sin(7.0 * a - t + 0.69 * cos(3.0 * t + 2.0 * a)));
    col = pigment(-0.094) * (0.092 + (0.84 + corona) * bell(4.7 * r));
    var gearEye: vec3f = vec3f(0.0);
    var gearRay: vec3f = normalize(vec3f(eye, 2.61));
    if (rigChanged()) {
        gearEye = rigOrigin(gearEye, vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), 2.61);
        gearRay = rigDirection(normalize(vec3f(gearRay.xy * rigFov(), gearRay.z)), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0));
    }
    for (var i: i32 = 0; i < 7; i++) {
        var z: f32 = (6.0 - f32(i) + fract(-advance)) / 7.0;
        var gate: f32 = smoothstep(0.0, 0.126, z) * (1.0 - smoothstep(0.78, 1.0, z));
        var side: f32 = cos(0.5 * TAU * (7.0 * z + advance));
        var swing: f32 = 0.28 * sin(3.0 * t + 6.0 * z);
        var turn: f32 = side*(t+0.24*0.24f+0.24*z)+0.23*swing;
        var roll: vec2f = rot(eye,turn);
        var distanceZ: f32 = 2.61*exp(3.62*z-1.41);
        var rd: vec3f = normalize(vec3f(roll,2.61));
        if (rigChanged()) { rd = vec3f(rot(gearRay.xy, turn), gearRay.z); }
        var rq: vec2f = rot(rd.yz,swing);
        var sight: vec3f = vec3f(rd.x,rq);
        var shift: vec2f = rot(vec2f(0.0,distanceZ),swing);
        var center: vec3f = vec3f(0.0,shift);
        if (rigChanged()) {
            var offsetXY: vec2f = rot(gearEye.xy, turn);
            center -= vec3f(offsetXY.x, rot(vec2f(offsetXY.y, gearEye.z), swing));
        }
        var q: vec2f = sight.xy*(center.z/max(0.063,sight.z))-center.xy;
        var ray: f32 = angleOf(q);
        // Resolve separate sheets of the solar wind at the depth
        // of each eclipse. Fine threads emerge where the folds pinch.
        var radial: f32 = length(q);
        var burn: f32 = 3.0 * ray + side * 4.9 * radial + 2.0 * t - 7.0 * z;
        var arc: f32 = ray + 0.12 * sin(burn) - 0.48 * side * radial;
        var flare: f32 = ridge(cos(7.0 * arc + t + sin(burn)));
        var heat: f32 = vaporAt(1.71 * vec2f(cos(arc), sin(arc)) + vec2f(0.47 * radial, 0.43 * sin(t - radial)));
        var gust: f32 = cos(19.0 * arc + 0.8 * sin(6.0 * ray + t));
        var ridgeR: f32 = 0.64 + 0.25 * heat + 0.083 * sin(burn) + 0.056 * gust;
        var d: f32 = radial - ridgeR;
        var drape: f32 = bell(8.0 * d) + 0.43 * bell(11.0 * (d - 0.286 * flare));
        var ribbon: f32 = bell(47.0 * (d - 0.031 * sin(burn) - 0.021 * gust));
        var split: f32 = ridge(cos(71.0 * arc + 13.1 * d + 2.0 * t));
        var threads: f32 = split * (0.19 + 1.26 * flare) * bell(6.0 * (d - 0.14));
        var scatter: vec3f = pigment(-0.168 + 0.23 * heat) * drape * (0.17 + 0.41 * gust * gust);
        scatter += (pigment(0.058 - 0.11 * gust) + vec3f(0.33)) * (ribbon * (0.25 + flare) + threads);
        col = col * (1.0 - 0.42 * gate * drape) + gate * scatter * (1.39 - z) * (0.72 + glow);
        // Keep the same glint on each passing layer when the stack recycles.
        var layerNo: f32 = floor(fract((7.0 * z + advance + 0.25) / 8.0) * 8.0);
        var dustGrid: vec2f = q * 4.7 + 0.18 * vec2f(cos(t + layerNo), sin(2.0 * t - layerNo));
        var tileSeed: vec3f = vec3f(floor(dustGrid), layerNo);
        var flicker: vec3f = fract(tileSeed * vec3f(0.195, 0.287, 0.417) + vec3f(0.359, 0.73, 0.26));
        flicker = fract((flicker.xxy + flicker.yzz) * (flicker.zyx + vec3f(8.17, 5.9, 12.4)));
        var speck: vec2f = fract(dustGrid) - vec2f(0.18) - 0.64 * flicker.xy;
        var radiusDust: f32 = 0.038 * (0.43 + 0.86 * flicker.z);
        var blur: f32 = length(fwidth(dustGrid)) * 0.48 + 0.027 * bell(9.0 * (z - 0.13));
        var profile: f32 = (length(speck * vec2f(1.0, 0.57))) / (radiusDust + blur);
        var coverDust: f32 = (1.0 - smoothstep(0.43, 1.25, profile)) * radiusDust / (radiusDust + blur);
        var twinkle: f32 = smoothstep(0.47, 0.969, flicker.z) * (0.32 + 0.68 * ridge(cos(3.0 * t + 8.0 * flicker.x)));
        col += (pigment(0.014) + vec3f(0.39)) * gate * coverDust * twinkle * (0.65 + 0.16f) * (1.0 - smoothstep(0.46, 0.76, z));
    }
    col += pigment(-0.031) * (0.51 + 0.81 * corona) * bell((r - eclipse) * 18.0);
    var depthSun: f32 = sqrt(max(0.0,1.0-r*r/(eclipse*eclipse)));
    var eclipseSurface: vec3f = pigment(-0.18)*(0.068+0.26*ridge(cos(36.0*depthSun+11.0*eye.y-2.0*t)));
    col = mix(eclipseSurface,col,smoothstep(eclipse-0.009,eclipse+0.006,r));
    col += neon(r - eclipse, 0.004 + 0.003 * 0.16f, 0.028) * corona;

    var solar: vec2f = vec2f(cos(a), sin(a));
    var plumes: f32 = vaporAt(solar * (3.6 + r * 1.46) + vec2f(sin(t - 4.18 * r), cos(2.0 * t + 3.91 * solar.x)));
    var arcs: f32 = bell(86.0 * (r - eclipse - 0.108 * plumes));
    col += (pigment(-0.06) + vec3f(0.42)) * arcs * plumes * (1.2 + 0.18f);
    col *= 0.59 + plumes;

    // Carry linear light and coverage separately until the final resolve.
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
