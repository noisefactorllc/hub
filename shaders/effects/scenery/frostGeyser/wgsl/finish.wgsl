// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunrise: f32,
    eruption: f32,
    wind: f32,
    steam: f32,
    frost: f32,
    clarity: f32,
    ripples: f32,
    flurries: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn cellIndex(p: vec2f) -> vec2i {
    return vec2i(i32(p.x),i32(p.y));
}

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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2f(0.0,1.0))),hashCell(cellIndex(i+vec2f(1.0))),f.x),f.y);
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


fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(a: f32) -> f32 { return exp(-a*a); }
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
    var t: f32 = tau();
    return vec3f(3.16*(uniforms.travel-0.5)+0.34*sin(2.0*t),1.285+0.721*uniforms.altitude,1.49*(uniforms.approach-0.5)+0.066);
}
fn vistaShift() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),9.0);
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var yaw: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.5*length(vistaShift())+1.93*max(yaw,roll)+abs(rigFov()-1.0));
}

// Keep the central orbit at the authored focal distance, then ease
// the flight into the far terraces before reaching the edge of the map.
fn flight() -> vec3f {
    var anchor: vec3f = authoredEye();
    var drift: vec3f = vistaShift();
    var span: f32 = length(drift.xz);
    var tail: f32 = max(0.0,span-18.0);
    var rangeEnd: f32 = 23.0+12.0*smoothstep(0.71,0.986,drift.z/max(0.001,span));
    var reach: f32 = span-tail+tail/(1.0+tail/(rangeEnd-18.0));
    var shift: vec2f = drift.xz*(reach/max(0.000001,span));
    var up: f32 = max(0.0,drift.y);
    var down: f32 = min(0.0,drift.y);
    var y: f32 = anchor.y+up/sqrt(1.0+up*up/585.0)+down/(1.0-down/(anchor.y-0.62));
    return vec3f(anchor.x+shift.x,y,anchor.z+shift.y);
}

fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return flight();
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.56,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.36);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(t)-0.008*sin(t*3.0));
    var yz: vec2f = turn(vec2f(p.y,0.974-0.19*tall),0.097+0.113*uniforms.altitude+0.021*cos(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.193*(uniforms.travel-0.5)+0.044*sin(t)-0.261*tall);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.781+0.044*z;
        var flow: vec2f = (p-(vec2f(0.39*sin(t+z),0.441*cos(t+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(cellIndex(cell));
        var shift: vec2f = vec2f(id,hashCell(cellIndex(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.53;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.000471*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(0.477,0.391,0.611)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    light *= 1.0-vistaMotion();
    return light*uniforms.flurries;
}


// Opposing depth slopes cancel on a flat facade and accumulate in
// reveals, under tiled eaves and where pottery meets stone.
fn obscurance(uv: vec2f, depth: f32) -> f32 {
    if (depth > 63.0) { return 1.0; }
    var sum: f32 = 0.0;
    var r: f32 = clamp(0.148*min(uniforms.resolution.x*1.32,uniforms.resolution.y)/max(0.21,depth),2.0,22.0);
    var spoke: vec2f = vec2f(0.942,0.335);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    var origin: vec2i = vec2i(uv*uniforms.resolution);
    for (var j: i32 = 0; j < 8; j++) {
        var pixels: f32 = 1.0+r*(0.089+0.11*f32(j));
        var span: vec2f = floor(spoke*pixels+vec2f(0.5));
        var a: f32 = textureLoad(worldTex,clamp(origin-vec2i(span),vec2i(0),hi),0).a;
        var b: f32 = textureLoad(worldTex,clamp(origin+vec2i(span),vec2i(0),hi),0).a;
        var delta: vec2f = vec2f(depth)-vec2f(a,b);
        var len: f32 = depth*length(span)/min(uniforms.resolution.x*1.32,uniforms.resolution.y);
        var slope: vec2f = delta*inverseSqrt(delta*delta+vec2f(1.31*len*len+0.000003));
        var weight: vec2f = vec2f(1.0)-smoothstep(vec2f(0.097),vec2f(0.49),abs(delta));
        var factor: f32 = slope.x*weight.x+slope.y*weight.y;
        sum += clamp(factor-0.11,0.0,1.71);
        spoke = vec2f(0.36236*spoke.x-0.93204*spoke.y,0.93204*spoke.x+0.36236*spoke.y);
    }
    return exp(-sum*0.139);
}
fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb*obscurance(uv,sampleColor.a)+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var grain: f32 = (hashCell(cellIndex(vec2f(pixel)))-0.5)*0.007;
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
