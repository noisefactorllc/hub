// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }


@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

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

fn shotEye() -> vec3f {
    var t: f32 = loopTime();
    return vec3f(-0.27+1.713*(uniforms.travel-0.5),1.113+0.484*(uniforms.altitude-0.5)+0.051*sin(t),-2.01+1.71*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    var front: f32 = max(0.0,eye.z);
    var side: f32 = max(0.0,abs(eye.x)-4.77-1.13*front);
    var reach: f32 = front+length(vec2f(max(0.0,-eye.z-2.9),0.88*side));
    var clearance: f32 = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.711,1.493,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.211);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    var yz: vec2f = turn(vec2f(film.y,1.011-0.061*portrait),-0.191+0.027*(uniforms.altitude-0.5)-0.039*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.072*(uniforms.travel-0.5)+0.317*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c, vec3f(0.0));
    var peak: f32 = max(light.r, max(light.g, light.b));
    var y: f32 = dot(light, vec3f(0.24, 0.68, 0.08));
    var hot: f32 = smoothstep(1.35, 6.2, y);
    var x: vec3f = mix(light, vec3f(y), 0.24 * hot);
    var film: vec3f = x * (x + vec3f(0.038)) / (x * (x + vec3f(0.24)) + vec3f(0.32));
    var colorGain: vec3f = light * ((peak + 0.056) / (peak * (peak + 0.27) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.18 * hot));
}

// Fine world-aligned storm rain streaks catching the lightning flash.
fn stormRain(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var surge: f32 = pow(sat(0.46 + 0.54 * sin(t - 0.45) + 0.24 * sin(3.0 * t + 0.55)), 2.8);
    var flash: f32 = (0.35 + 0.65 * uniforms.ion) * (0.45 + 0.95 * surge);
    var light: vec3f = vec3f(0.0);
    var sections: i32 = 1;
    var count: i32 = 6;
    var motion: f32 = 0.0;
    var weights: vec3f = vec3f(1.0,0.0,0.0);
    if (rigChanged()) {
        var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.73,length(eye-shotEye())+1.9*tilt+abs(rigFov()-1.0));
        var side: f32 = 1.0-smoothstep(0.22,0.53,abs(ray.z));
        var endOn: f32 = 1.0-smoothstep(0.19,0.43,abs(ray.x-0.43*ray.y));
        weights = vec3f(1.0-side,side*(1.0-endOn),side*endOn);
        count = 8;
        if (side>0.0) { sections = 3; }
    }
    // Rain falls along (0.43,1,0). Rotate the sampling planes around
    // this direction at the sides. Viewed down the wind, drops shorten.
    for (var section: i32 = 0; section<sections; section++) {
        var weight: f32 = weights[section];
        if (weight<=0.0) { continue; }
        var o: vec3f = eye;
        var d: vec3f = ray;
        var base: f32 = 1.95;
        if (section==1) {
            o = vec3f(eye.z,eye.y,eye.x-0.43*eye.y);
            d = vec3f(ray.z,ray.y,ray.x-0.43*ray.y);
        }
        if (section==2) {
            o = vec3f(eye.x-0.43*eye.y,eye.z,eye.y);
            d = vec3f(ray.x-0.43*ray.y,ray.z,ray.y);
            base -= 5.7*fract(uniforms.time);
        }
        var first: f32 = 0.0;
        var stride: f32 = 1.0;
        if (rigChanged()) {
            stride = flank(d.z);
            first = floor((o.z-base)/2.85)+step(0.0,d.z);
        }
        for (var k: i32 = 0; k<count; k++) {
            var fk: f32 = first+stride*f32(k);
            var z: f32 = fk * 2.85 + base;
            var dist: f32 = (z - o.z) * flank(d.z) / max(0.08, abs(d.z));
            if (dist <= 0.40 || dist >= depth) { continue; }
            var p: vec2f = o.xy + d.xy * dist;
            var span: f32 = 0.58 + 0.045 * min(16.2,abs(z));
            var flow: vec2f = (p - vec2f(0.43 * p.y + 0.12 * sin(t + z), -span * fract(uniforms.time) * 8.0)) / span + vec2f(z * 13.0, 0.0);
            if (section==1) {
                flow = (p-vec2f(0.12*sin(t+z),-span*fract(uniforms.time)*8.0))/span+vec2f(z*13.0+47.1,0.0);
            }
            if (section==2) {
                var band: f32 = fk-2.0*floor(0.5*fk);
                span = 0.71;
                flow = p/span+vec2f(17.91*band+0.12*cos(t),1.71*band);
            }
            var cell: vec2f = floor(flow);
            cell.y -= 8.0*floor(cell.y/8.0);
            var id: f32 = hashCell(vec2i(cell));
            var shift: vec2f = vec2f(id, hashCell(vec2i(cell + vec2f(5.0, 29.0))));
            var delta: vec2f = fract(flow) - vec2f(0.5) - (shift - vec2f(0.5)) * 0.64;
            var blur: f32 = 0.00085 * abs(dist - (1.8 + 8.5 * uniforms.focus));
            var rad: f32 = (0.00046 + 0.00055 * id + blur + dist * 0.00044) / span;
            var windowY: f32 = 1.0-smoothstep(0.079,0.171,abs(delta.y));
            delta.x *= 0.97;
            if (section==2) { delta.y *= 0.97; }
            else { delta.y *= 0.091; }
            var r: f32 = dot(delta, delta) / sq(rad);
            var glint: f32 = 0.30 + 0.70 * sq(0.5 + 0.5 * sin(2.0 * t + id * 51.0));
            var fade: f32 = smoothstep(0.40, 1.6, dist) * smoothstep(0.0, 0.55, depth - dist);
            if (rigChanged()) {
                fade *= weight*(1.0-smoothstep(19.2,22.79,abs(z-o.z)));
                if (section!=0 || fk<0.0 || fk>5.0) { fade *= motion; }
            }
            light += vec3f(0.47, 0.597, 0.591) * flash * (exp(-r) + 0.04 * exp(-0.18 * r)) * fade * glint * windowY / (1.0 + blur * 88.0);
        }
    }
    return light * uniforms.motes * 0.934;
}

fn sampleGlow(uv: vec2f) -> vec3f {
    var dims: vec2f = vec2f(textureDimensions(glowTex, 0));
    var xy: vec2f = clamp(uv * dims - vec2f(0.5), vec2f(0.0), dims - vec2f(1.001));
    var i: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var c00: vec3f = textureLoad(glowTex, i, 0).rgb;
    var c10: vec3f = textureLoad(glowTex, i + vec2i(1, 0), 0).rgb;
    var c01: vec3f = textureLoad(glowTex, i + vec2i(0, 1), 0).rgb;
    var c11: vec3f = textureLoad(glowTex, i + vec2i(1, 1), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(worldTex, 0));
    var pixel: vec2i = clamp(vec2i(uv * vec2f(dims)), vec2i(0), dims - vec2i(1));
    var scene: vec4f = textureLoad(worldTex, pixel, 0);
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var radiance: vec3f = scene.rgb + sampleGlow(uv) * 0.30;
    radiance += stormRain(camera(), viewRay(uv), scene.a, t);
    radiance *= 1.06;
    var grain: f32 = (hashCell(vec2i(vec2f(pixel))) - 0.5) * 0.0065;
    return vec4f(clamp(expose(radiance) + vec3f(grain), vec3f(0.0), vec3f(1.0)), 1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
