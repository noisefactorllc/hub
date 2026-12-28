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
    suspension: f32,
    striation: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;
var<private> viewShift: f32;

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

fn passage(z: f32) -> f32 {
    var a: f32 = 0.25*z+6.28318530718*fract(uniforms.time);
    return 0.611*sin(2.0*a)+0.321*sin(3.0*a+0.713)+0.157*sin(5.0*a-0.617);
}

fn camera() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var z: f32 = 0.571+0.397*(uniforms.approach-0.5);
    var x: f32 = mix(passage(z),passage(5.37),0.433)+0.25*(uniforms.travel-0.5)+0.109*sin(3.0*phase);
    return vec3f(x,1.041+0.56*uniforms.altitude+0.079*cos(3.0*phase),z);
}

fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,-0.029*sin(2.0*phase+0.58));
    var yz: vec2f = turn(vec2f(film.y,0.937),-0.013-0.041*sin(3.0*phase));
    var turnAngle: f32 = 0.201*(passage(5.37)-eye.x)-0.047+0.019*sin(phase);
    var xz: vec2f = turn(vec2f(film.x,yz.y),turnAngle);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],4.4);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// One sheet with its own wind phase and focus distance.
fn sheet(p: vec2f, k: f32, z: f32, dist: f32, depth: f32, t: f32) -> vec3f {
    var span: f32 = 0.71+0.036*k;
    var flow: vec2f = (p-(vec2f(0.63*sin(t+k),0.31*cos(t*2.0+k))))/span+vec2f(k*17.0);
    var cell: vec2f = floor(flow);
    var id: f32 = hashCell(vec2i(cell));
    var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
    var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
    delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
    var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
    var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
    var r: f32 = dot(delta,delta)/sq(rad);
    var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
    var fade: f32 = (1.0-smoothstep(16.0,24.0,z))*smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
    return vec3f(2.0,1.24706,0.41569)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
}

// Dust only floats between the walls.
fn between(p: vec3f) -> f32 {
    return (1.0-smoothstep(1.3,1.9,abs(p.x-passage(abs(p.z)))))*smoothstep(0.05,0.2,p.y)*(1.0-smoothstep(4.1,5.3,p.y));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var turned: f32 = 0.0;
    var weight: f32 = 1.0;
    if (moved) {
        if (depth <= 0.0) { return light; }
        turned = viewShift;
        weight = mix(1.0,smoothstep(0.17,0.43,abs(ray.z)),turned);
    }
    for (var i: i32 = 0; i < 14; i++) {
        if (i > 6 && !moved) { break; }
        var k: f32 = f32(i%7);
        var z: f32 = 25.13274123*fract(k/7.0-fract(uniforms.time));
        var at: f32 = z;
        if (i > 6) { at = -z; }
        var dist: f32 = (at-eye.z)/max(0.05,ray.z);
        if (moved) { dist = (at-eye.z)*(2.0*step(0.0,ray.z)-1.0)/max(0.05,abs(ray.z)); }
        if (dist <= 0.25 || dist >= depth || weight <= 0.0) { continue; }
        var add: vec3f = sheet(eye.xy+ray.xy*dist,k,z,dist,depth,t);
        if (turned > 0.0) { add *= weight*mix(1.0,between(eye+ray*dist)*smoothstep(0.0,1.5,z),turned); }
        light += add;
    }
    if (weight < 1.0) {
        // Straight at the walls a second set runs along the canyon.
        for (var i: i32 = 0; i < 4; i++) {
            var k: f32 = f32(i);
            var dist: f32 = (0.8*k-1.2+passage(eye.z)-eye.x)*(2.0*step(0.0,ray.x)-1.0)/max(0.1,abs(ray.x));
            if (dist <= 0.25 || dist >= depth) { continue; }
            light += sheet(eye.zy+ray.zy*dist,k,4.0,dist,depth,t)*(1.0-weight)*between(eye+ray*dist)*smoothstep(0.1,0.4,abs(ray.x));
        }
    }
    return light*uniforms.motes;
}

fn intensity(c: vec3f) -> f32 { return dot(c,vec3f(0.299,0.587,0.114)); }

fn resolve(p: vec2i) -> vec3f {
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    var c: vec4f = textureLoad(worldTex,p,0);
    var l: vec4f = textureLoad(worldTex,max(p-vec2i(1,0),vec2i(0)),0);
    var r: vec4f = textureLoad(worldTex,min(p+vec2i(1,0),hi),0);
    var b: vec4f = textureLoad(worldTex,max(p-vec2i(0,1),vec2i(0)),0);
    var t: vec4f = textureLoad(worldTex,min(p+vec2i(0,1),hi),0);
    var jump: vec2f = abs(vec2f(r.a-l.a,t.a-b.a))/max(0.1,c.a);
    var silhouette: vec2f = smoothstep(vec2f(0.04),vec2f(0.32),jump);
    var gx: f32 = abs(intensity(r.rgb-l.rgb))+0.34*silhouette.x;
    var gy: f32 = abs(intensity(t.rgb-b.rgb))+0.34*silhouette.y;
    var contrast: f32 = abs(intensity(4.0*c.rgb-l.rgb-r.rgb-b.rgb-t.rgb));
    var detail: f32 = contrast/(0.10+contrast+gx+gy);
    var edge: f32 = max(silhouette.x,silhouette.y);
    var direction: f32 = (gx+0.023)/(gx+gy+0.046);
    var along: vec3f = mix(l.rgb+r.rgb,t.rgb+b.rgb,mix(direction,0.5,edge*0.28));
    var blend: f32 = mix(0.041+0.079*detail,0.51,edge);
    return mix(c.rgb,0.5*along,blend);
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = resolve(pixel)+scatter(station(),gaze(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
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
