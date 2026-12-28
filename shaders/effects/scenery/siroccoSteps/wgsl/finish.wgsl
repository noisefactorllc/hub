// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    sunlight: f32,
    ripples: f32,
    wind: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
var<private> moved: bool;
var<private> viewShift: f32;
var<private> baseEye: vec3f;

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

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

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

fn camera() -> vec3f {
    var t: f32 = fract(uniforms.time)*6.28318531;
    return vec3f(4.517+0.637*(uniforms.travel-0.5)+0.081*cos(t*2.0),1.311+0.491*uniforms.altitude+0.055*cos(t*3.0),3.1+10.3*uniforms.approach+0.39*sin(t));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = fract(uniforms.time)*6.28318531;
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.33);
    film = turn(film,0.013*sin(t+1.1));
    var yz: vec2f = turn(vec2f(film.y,0.967),-0.071-0.049*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.232-0.057*(uniforms.travel-0.5));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = baseEye;
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.5);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The court is alike on both sides of its middle. A ray that turns back runs
// forward through the mirrored half.
fn faced(v: vec3f, back: f32) -> vec3f {
    return vec3f(v.xy,v.z*(1.0-2.0*back));
}

// One standing sheet, z along the court.
fn sheet(p: vec2f, z: f32, dist: f32, depth: f32, t: f32) -> vec3f {
    var span: f32 = 0.56+0.04*z;
    var flow: vec2f = (p-(vec2f(1.36*sin(t+z),0.37*cos(t*2.0+z))))/span+vec2f(z*17.0);
    var cell: vec2f = floor(flow);
    var id: f32 = hashCell(vec2i(cell));
    var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
    var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
    delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
    var blur: f32 = min(0.018,0.0024*abs(dist-6.0*uniforms.focus-1.2));
    var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
    var r: f32 = dot(delta,delta)/sq(rad);
    var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
    var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
    return vec3f(1.73,0.88,0.19)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(origin: vec3f, gazeRay: vec3f, depth: f32, t: f32) -> vec3f {
    var eye: vec3f = origin;
    var ray: vec3f = gazeRay;
    var light: vec3f = vec3f(0.0);
    var weight: f32 = 1.0;
    if (moved) {
        // The sheets stand in both halves of the court.
        var back: f32 = 1.0-step(0.0,ray.z);
        eye = faced(eye,back);
        ray = faced(ray,back);
        weight = mix(1.0,smoothstep(0.07,0.27,ray.z),viewShift);
    }
    for (var k: i32 = 0; k < 14; k++) {
        if (k>6 && (!moved || eye.z>0.0)) { break; }
        var z: f32 = f32(k)*2.45+1.5;
        var at: f32 = z;
        if (k>6) {
            z = f32(k-7)*2.45+1.5;
            at = -z;
        }
        var dist: f32 = (at-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        if (moved && (abs(p.x)>9.7 || p.y>13.0)) { continue; }
        light += sheet(p,z,dist,depth,t)*weight;
    }
    if (weight<1.0) {
        // Straight across the court a second set runs along it.
        for (var k: i32 = 0; k < 4; k++) {
            var x: f32 = f32(k)*2.7-4.05;
            var dist: f32 = (x-eye.x)*(2.0*step(0.0,ray.x)-1.0)/max(0.08,abs(ray.x));
            if (dist <= 0.25 || dist >= depth) { continue; }
            var p: vec2f = eye.zy+ray.zy*dist;
            if (abs(p.x)>17.0 || p.y>13.0) { continue; }
            light += sheet(vec2f(abs(p.x),p.y),5.0+x,dist,depth,t)*(1.0-weight);
        }
    }
    return light*uniforms.motes;
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    baseEye = camera();
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(station(),gaze(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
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
