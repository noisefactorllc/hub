// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    swell: f32,
    sunlight: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), f.x),
               mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0))), f.x), f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.5;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 5; i++) {
        v += a * noise2(p);
        p = vec2f(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2f(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }

fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }

fn camera() -> vec3f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var bob: f32 = 0.09 * uniforms.swell * sin(2.0 * t + 0.5);
    return vec3f(1.05 * (uniforms.travel - 0.5), 1.56 + 0.36 * (uniforms.altitude - 0.5) + bob, 2.2 * (uniforms.approach - 0.5));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    film = turn(film, 0.018 * uniforms.swell * cos(t + 0.3));
    var yz: vec2f = turn(vec2f(film.y, 0.827), -(0.084 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.09 * (uniforms.travel - 0.5));
    return normalize(vec3f(xz.x, yz.x, xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
    }
    return eye;
}

// A rising bank of Atlantic stratocumulus is sampled along each ray.
// Integrate the tinted light reaching successive layers of cloud.
fn overcast(ray: vec3f, base: vec3f, t: f32, behind: f32) -> vec3f {
    if (ray.y<0.014 || (abs(ray.x)>0.76 && behind<=0.0)) { return base; }
    var slope: vec2f = ray.xz/max(0.064,ray.y+0.108);
    var drift: vec2f = vec2f(0.218*sin(t),0.112*cos(t));
    var visibility: f32 = 1.0;
    var sum: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<7; i++) {
        var h: f32 = f32(i)/6.0;
        var p: vec2f = slope*(1.34+0.24*h)+drift;
        var mass: f32 = fbm(p+vec2f(1.3,3.81));
        var lobe: f32 = noise2(p*4.21+vec2f(3.2*h,0.0));
        var rho: f32 = smoothstep(0.45,0.72,mass+0.23*lobe-0.79*sq(h-0.52));
        var shade: f32 = noise2(p*2.6+vec2f(0.22,0.53));
        var silver: f32 = sat(0.41+0.48*h+0.23*shade-0.37*rho);
        var c: vec3f = mix(vec3f(0.197,0.167,0.142),vec3f(1.41,1.24,1.032),silver);
        var alpha: f32 = 1.0-exp(-0.73*rho);
        sum += c*alpha*visibility;
        visibility *= 1.0-alpha;
    }
    var cover: f32 = 1.0-smoothstep(0.64,0.76,abs(ray.x));
    if (behind>0.0) { cover = mix(cover,1.0,smoothstep(0.02,0.39,behind)); }
    return mix(base,sum+visibility*base,smoothstep(0.025,0.167,ray.y)*cover);
}

// Cached golden sunlit Atlantic coastal sky, textured clouds & craggy distant sea stacks.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var uv: vec2f = pixel / vec2f(864.0, 384.0);
    var az: f32 = (uv.x - 0.5) * 2.4;
    var behind: f32 = 0.0;
    if (pixel.y>384.0) {
        // The upper half holds the sky behind the shot, for a turned view.
        if (!rigChanged()) { return vec4f(0.0); }
        uv.y -= 1.0;
        az = 1.2 + uv.x * 3.88318531;
        behind = min(az-1.2,5.08318531-az);
    }
    var el: f32 = -0.10 + uv.y * 1.15;

    var ray: vec3f = normalize(vec3f(sin(az) * cos(el), sin(el), cos(az) * cos(el)));
    var sunDir: vec3f = normalize(vec3f(-0.04, 0.11, 0.99));
    var sunDot: f32 = sat(dot(ray, sunDir));
    var sunDist: f32 = length(ray - sunDir);

    var slope: vec2f = ray.xy / max(0.28, abs(ray.z) + 0.12);
    var drift: vec2f = vec2f(0.18 * cos(t), 0.11 * sin(t));
    var q: vec2f = vec2f(slope.x * 3.4, slope.y * 5.6) + drift;
    var w1: f32 = fbm(q * 1.35 + vec2f(1.9, 3.4));
    var w2: f32 = fbm(q * 2.85 + vec2f(w1 * 1.5, -w1 * 0.9) - drift * 0.6);
    var cloud: f32 = smoothstep(0.28, 0.76, w1 * 0.64 + w2 * 0.44);

    var sunBoost: f32 = 0.58 + 0.62 * uniforms.sunlight;
    var upperSky: vec3f = vec3f(0.28, 0.38, 0.44);
    var horizonGold: vec3f = vec3f(1.18, 0.86, 0.48) * sunBoost;
    var cloudShadow: vec3f = vec3f(0.32, 0.28, 0.23) * (0.65 + 0.35 * sunBoost);
    var cloudEdge: vec3f = vec3f(1.56, 1.12, 0.56) * sunBoost;

    var hGrad: f32 = exp(-4.5 * max(0.0, ray.y + 0.02));
    var col: vec3f = mix(upperSky, horizonGold, hGrad);
    var silver: f32 = sat((1.0 - cloud) * 0.44 + exp(-4.2 * sunDist) * (0.38 + 0.62 * w2));
    col = mix(col, mix(cloudShadow, cloudEdge, silver * 0.84), cloud * 0.88 * smoothstep(-0.04, 0.22, ray.y));

    // Luminous soft golden sun haze behind coastal clouds (preserving cloud texture).
    col += vec3f(1.10, 0.78, 0.38) * sunBoost * (0.34 * exp(-6.2 * sunDist) + 0.48 * exp(-22.0 * sunDist) * (0.50 + 0.50 * (1.0 - cloud)));

    col = overcast(ray,col,t,behind);
    // Craggy distant volcanic headland and sea stacks along the lower-left Atlantic horizon.
    var crag: f32 = fbm(vec2f(slope.x * 58.0, 2.7)) * 0.022 + noise2(vec2f(slope.x * 315.0, 9.1)) * 0.017;
    var sHead: f32 = (0.089 - abs(slope.x + 0.116) * 1.63 + crag * 1.15) - slope.y;
    var sNeedle: f32 = (0.042 - abs(slope.x + 0.073) * 2.95 + crag * 0.72) - slope.y;
    var sSpire: f32 = (0.026 - abs(slope.x + 0.034) * 3.40 + crag * 0.55) - slope.y;
    var stacks: f32 = max(sHead, max(sNeedle, sSpire));
    if (stacks > -0.002 && slope.y > -0.042 && behind<=0.0) {
        var sMask: f32 = smoothstep(-0.0012, 0.0018, stacks) * smoothstep(-0.042, -0.012, slope.y);
        var rimLit: f32 = exp(-max(0.0, stacks) * 140.0);
        var rockSil: vec3f = mix(vec3f(0.18, 0.16, 0.13), horizonGold * 0.62, 0.072 + 0.129 * uniforms.mist);
        rockSil += vec3f(0.22, 0.15, 0.073) * sunBoost * rimLit;
        col = mix(col, rockSil, sMask);
    }

    // Distant sunlit Atlantic surf horizon band below y = 0.
    if (ray.y < 0.002) {
        var surfMask: f32 = 1.0 - smoothstep(-0.012, 0.002, ray.y);
        var waveBand: f32 = fbm(vec2f(slope.x * 22.0, slope.y * 55.0 - 0.45 * sin(t)));
        var distantSea: vec3f = mix(vec3f(0.14, 0.26, 0.28), horizonGold * 0.76, 0.34 + 0.44 * waveBand * exp(-4.8 * abs(slope.x)));
        col = mix(col, distantSea, surfMask);
    }

    return vec4f(max(col, vec3f(0.0)), sunDot);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
