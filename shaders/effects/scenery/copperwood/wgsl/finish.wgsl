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
    spread: f32,
    twist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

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

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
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

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}


@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn authoredEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.28*sin(phase)+0.69*(uniforms.travel-0.5),1.07+0.53*uniforms.altitude,1.11*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.2);
    var delta: vec3f = pos-origin;
    // Pass outside the flared trunk on a left orbit. Forward tracks
    // thread the opening between its long root and the low bough.
    var west: f32 = smoothstep(-0.63,0.63,-delta.x-0.53*delta.z+1.24*smoothstep(2.05,3.74,-delta.x));
    var lane: f32 = 1.0-smoothstep(0.45,2.35,abs(delta.x));
    var turnIn: f32 = smoothstep(0.4,1.5,length(delta.xz));
    var bend: f32 = smoothstep(0.25,2.94,pos.z)*(1.0-smoothstep(4.78+1.28*lane,7.45+1.24*lane,pos.z));
    bend *= turnIn*(1.0-smoothstep(4.0,10.0,pos.y));
    pos.x += bend*mix(max(0.0,1.16-0.78*origin.x-0.88*delta.x),-2.71,west);
    pos.z -= 0.84*bend*west;
    var bough: f32 = (1.0-smoothstep(0.72,3.74,abs(pos.z-4.1)))*(1.0-smoothstep(0.91,3.01,abs(pos.x-0.74)));
    pos.y -= 0.66*max(0.0,delta.y)*bough*turnIn*(1.0-smoothstep(4.52,7.18,pos.y));

    // Ease up from the moss to the higher banks and exposed roots.
    var bank: f32 = 0.61+1.27*smoothstep(0.5,3.1,length(pos.xz));
    var root: f32 = 0.47*(1.0-smoothstep(0.8,2.87,length(pos.xz-vec2f(-2.77,2.7))));
    var lift: f32 = max(0.0,bank+root-pos.y);
    pos.y += lift*lift/(0.16+lift);
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.021*sin(phase));
    var yz: vec2f = turn(vec2f(film.y,0.84),-(0.202+0.052*uniforms.spread));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.079*sin(phase)-0.011*cos(2.0*phase));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    var ray: vec3f = rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    // Swing the whole image plane toward the original point of aim
    // as the eye rises and turns. Keep the authored roll and lens.
    var direct: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.2);
    var forward: vec3f = rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    var aim: vec3f = direct-camera();
    aim += forward*max(4.2,1.0-dot(aim,forward));
    aim = normalize(aim);
    var axis: vec3f = cross(forward,aim);
    var swing: vec3f = cross(axis,ray);
    return ray+swing+cross(axis,swing)/(1.0+dot(forward,aim));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn airMove() -> f32 {
    if (!rigChanged()) { return 0.0; }
    let shift = length(camera() - authoredEye());
    let turnAng = length(viewMatrix[2].xyz - vec3f(0.0, 0.0, 1.0));
    return smoothstep(0.0, 0.45, max(shift, max(turnAng, abs(rigFov() - 1.0))));
}

fn airHash3(p: vec3i) -> f32 {
    return hashCell(vec2i(p.x + p.z * 37, p.y - p.z * 19));
}

fn airScatterAuthored(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.53;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(1.86,1.116,0.29906)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}

fn airMoteCell(cell: vec3f, eye: vec3f, ray: vec3f, maxD: f32, t: f32, fovScale: f32) -> vec3f {
    let cellSize = 1.62;
    var acc = vec3f(0.0);
    for (var s: i32 = 0; s < 2; s++) {
        let key = cell + vec3f(f32(s) * 13.0, f32(s) * 29.0, f32(s) * 47.0);
        let id = airHash3(vec3i(key));
        let jx = airHash3(vec3i(key + vec3f(3.0, 17.0, 5.0)));
        let jy = airHash3(vec3i(key + vec3f(19.0, 7.0, 23.0)));
        let jz = airHash3(vec3i(key + vec3f(11.0, 31.0, 13.0)));
        let baseLocal = vec3f(0.24) + 0.52 * vec3f(jx, jy, jz);
        let drift = vec3f(
            0.082 * sin(t + id * 41.0 + f32(s) * 2.1),
            0.074 * cos(t * 2.0 + id * 53.0),
            0.082 * sin(t - id * 37.0)
        );
        let pos = (cell + baseLocal + drift) * cellSize;
        let proj = dot(pos - eye, ray);
        if (proj <= 0.28 || proj >= maxD) { continue; }
        let perp = (eye + ray * proj) - pos;
        let dPerp = length(perp);
        if (dPerp > 0.24) { continue; }
        let blur = 0.0024 * abs(proj - 6.0 * uniforms.focus - 1.2);
        let rad = 0.0036 + 0.0052 * id + blur + proj * 0.00078 * fovScale;
        let r2 = dot(perp, perp) / sq(rad);
        let shine = sq(sq(0.5 + 0.5 * sin(3.0 * t + id * 73.0 + f32(s) * 1.9)));
        let heightBand = smoothstep(-0.45, 0.35, pos.y) * (1.0 - smoothstep(12.5, 21.0, pos.y));
        let distBand = smoothstep(0.28, 1.45, proj) * (1.0 - smoothstep(14.5, 22.5, proj)) * smoothstep(0.0, 0.48, maxD - proj);
        let shellClip = 1.0 - smoothstep(0.14, 0.23, dPerp);
        let energy = (exp(-r2) + 0.058 * exp(-0.14 * r2)) * shellClip * heightBand * distBand * shine / (1.0 + blur * 78.0);
        acc += vec3f(1.86, 1.116, 0.29906) * energy;
    }
    return acc;
}

// World-space isotropic 3D mote lattice traversed by DDA for 360-degree moved lenses.
fn airWorldMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    let cellSize = 1.62;
    let maxD = min(depth, 23.0);
    if (maxD <= 0.28) { return vec3f(0.0); }
    let fovScale = clamp(rigFov(), 0.25, 2.5);
    let startP = (eye + ray * 0.28) / cellSize;
    var cell = floor(startP);
    let stepDir = vec3f(
        select(-1.0, 1.0, ray.x >= 0.0),
        select(-1.0, 1.0, ray.y >= 0.0),
        select(-1.0, 1.0, ray.z >= 0.0)
    );
    let absRay = max(abs(ray), vec3f(0.00001));
    let tDelta = vec3f(cellSize) / absRay;
    let nextBound = (cell + max(stepDir, vec3f(0.0))) * cellSize;
    let safeDen = vec3f(
        select(1.0, ray.x, abs(ray.x) > 0.00001),
        select(1.0, ray.y, abs(ray.y) > 0.00001),
        select(1.0, ray.z, abs(ray.z) > 0.00001)
    );
    var tMax = vec3f(
        select(100000.0, (nextBound.x - eye.x) / safeDen.x, abs(ray.x) > 0.00001),
        select(100000.0, (nextBound.y - eye.y) / safeDen.y, abs(ray.y) > 0.00001),
        select(100000.0, (nextBound.z - eye.z) / safeDen.z, abs(ray.z) > 0.00001)
    );
    var light = vec3f(0.0);
    for (var stepIdx: i32 = 0; stepIdx < 20; stepIdx++) {
        light += airMoteCell(cell, eye, ray, maxD, t, fovScale);
        let tNext = min(tMax.x, min(tMax.y, tMax.z));
        if (tNext >= maxD) { break; }
        if (tMax.x <= tMax.y && tMax.x <= tMax.z) {
            cell.x += stepDir.x;
            tMax.x += tDelta.x;
        } else if (tMax.y <= tMax.z) {
            cell.y += stepDir.y;
            tMax.y += tDelta.y;
        } else {
            cell.z += stepDir.z;
            tMax.z += tDelta.z;
        }
    }
    return light * uniforms.motes;
}

// World-aligned sheets at rest; isotropic 3D world-space motes as the lens departs.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    let motion = airMove();
    if (motion <= 0.0) { return airScatterAuthored(eye, ray, depth, t); }
    if (motion >= 1.0) { return airWorldMotes(eye, ray, depth, t); }
    return mix(airScatterAuthored(eye, ray, depth, t), airWorldMotes(eye, ray, depth, t), motion);
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.041;
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
