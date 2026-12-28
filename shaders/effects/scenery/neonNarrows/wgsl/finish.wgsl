// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    neon: f32,
    windows: f32,
    vapor: f32,
    traffic: f32,
    rain: f32,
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
var<private> camPhase: f32;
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

// 0 in the original shot, 1 after the first degrees of a turn.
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn camera() -> vec3f {
    var t: f32 = camPhase;
    return vec3f(1.397*(uniforms.travel-0.5)+0.143*sin(2.0*t),1.921+1.064*uniforms.altitude+0.079*sin(t),1.217*(uniforms.approach-0.5));
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = camPhase;
    var tall: f32 = 1.0-smoothstep(0.63,1.57,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    var yz: vec2f = turn(vec2f(p.y,1.018-0.249*tall),0.121+0.118*uniforms.altitude+0.013*sin(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.063*(uniforms.travel-0.5)+0.039*sin(t)+0.113*tall);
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
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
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

// One curtain of rain, k counts them from the eye.
fn curtainOf(p: vec2f, k: f32, dist: f32, depth: f32, side: f32, t: f32) -> vec3f {
    var x: f32 = p.x-0.167*p.y;
    var q: vec2f = vec2f(x*13.16,p.y*1.713)+vec2f(43.01*k,fract(uniforms.time)*31.0);
    var cell: vec2f = floor(q);
    cell.y = floor(31.0*fract(cell.y/31.0)+0.01);
    var id: f32 = hashCell(vec2i(cell));
    var dx: f32 = fract(q.x)-0.157-0.685*id;
    var len: f32 = fract(q.y)-0.491;
    var width: f32 = 0.007+0.0033*dist+uniforms.focus*0.023;
    var streak: f32 = bell(dx/width)*bell(len*6.817)*sq(id)*smoothstep(0.0,0.078,min(fract(q.y),1.0-fract(q.y)));
    var fade: f32 = smoothstep(0.0,0.271,depth-dist);
    var tint: vec3f = mix(vec3f(0.271,0.617,0.871),vec3f(1.371,0.083,0.419),smoothstep(0.231,0.73,-side));
    return tint*streak*fade*(0.307+0.083*cos(4.0*t+k));
}

fn scatter(eye: vec3f, d: vec3f, depth: f32, t: f32) -> vec3f {
    var rainColor: vec3f = vec3f(0.0);
    var weight: f32 = 1.0;
    var ahead: f32 = d.z;
    var start: f32 = 0.0;
    var thin: f32 = 1.0;
    if (moved) {
        // The uniforms.rain falls around the eye, wherever it goes.
        ahead = max(0.00001,abs(d.z));
        weight = mix(1.0,smoothstep(0.31,0.61,ahead),viewShift);
        start = eye.z-baseEye.z;
        thin = mix(1.0,smoothstep(0.13,0.47,length(d.xz)),viewShift);
    }
    for (var i: i32 = 0; i < 6; i++) {
        var k: f32 = f32(i);
        var z: f32 = 1.411+k*(0.949+0.23*k);
        var dist: f32 = (z-(eye.z-start))/ahead;
        if (dist >= depth || (moved && (dist < 0.0 || weight <= 0.0))) { continue; }
        rainColor += curtainOf(eye.xy+d.xy*dist,k,dist,depth,d.x,t)*weight;
    }
    if (weight < 1.0) {
        for (var i: i32 = 0; i < 6; i++) {
            var k: f32 = f32(i);
            var dist: f32 = (1.411+k*(0.949+0.23*k))/max(0.05,abs(d.x));
            if (dist >= depth) { continue; }
            rainColor += curtainOf(eye.zy+d.zy*dist,k,dist,depth,d.x,t)*(1.0-weight)*smoothstep(0.31,0.61,abs(d.x));
        }
    }
    return rainColor*uniforms.rain*thin;
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = tau();
    baseEye = camera();
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(station(),gaze(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var extent: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    var centered: vec2f = uv-vec2f(0.5);
    var dispersion: f32 = 1.846*dot(centered,centered)*uniforms.resolution.y/720.0;
    var delta: vec2i = vec2i(floor(3.0*dispersion*centered+0.5));
    var a: vec3f = textureLoad(worldTex,clamp(pixel+delta,vec2i(0),extent),0).rgb;
    var b: vec3f = textureLoad(worldTex,clamp(pixel-delta,vec2i(0),extent),0).rgb;
    radiance += vec3f(a.r-sampleColor.r,0.0,b.b-sampleColor.b)*0.121;
    var flare: vec3f = vec3f(0.0);
    var streak: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 12; i++) {
        var j: f32 = f32(i);
        var angle: f32 = j*2.39996;
        var size: f32 = (1.0+0.55*j)*uniforms.resolution.y/720.0;
        var offset: vec2f = vec2f(cos(angle),sin(angle));
        var tap: vec2i = pixel+vec2i(floor(offset*size+0.5));
        var light: vec3f = textureLoad(worldTex,clamp(tap,vec2i(0),extent),0).rgb;
        var lum: f32 = max(light.r,max(light.g,light.b));
        flare += light*smoothstep(0.71,1.79,lum)/(1.0+0.37*j);
        var axis: vec2i = pixel+vec2i(i32((j-5.5)*4.01),0);
        var spark: vec3f = textureLoad(worldTex,clamp(axis,vec2i(0),extent),0).rgb;
        streak += spark*smoothstep(2.0,6.0,max(spark.r,spark.b))/(1.0+abs(j-5.5));
    }
    radiance += flare*0.042+streak*vec3f(0.026,0.042,0.071);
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
