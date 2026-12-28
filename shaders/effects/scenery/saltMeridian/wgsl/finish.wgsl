// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fan: f32,
    sunrise: f32,
    luster: f32,
    chop: f32,
    salinity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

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

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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

fn seleniteView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(2.32*(uniforms.travel-0.5)+0.62*sin(phase*2.0),0.54+0.88*uniforms.altitude+0.32*sq(sin(phase)),4.22*(uniforms.approach-0.5));

}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Move through the clear water between the uniforms.fan roots. Preserve the
    // original tracking path and ease toward the banks on longer moves.
    var xLimit: f32 = mix(0.53,1.46,step(0.0,eye.x));
    var zLimit: f32 = mix(0.99,0.39,step(0.0,eye.z));
    var lateral: f32 = max(0.0,abs(eye.x)-1.78);
    var advance: f32 = max(0.0,abs(eye.z)-2.11);
    eye.x = sign(eye.x)*(min(1.78,abs(eye.x))+lateral/(1.0+lateral/xLimit));
    eye.z = sign(eye.z)*(min(2.11,abs(eye.z))+advance/(1.0+advance/zLimit));
    eye.y = max(0.41,eye.y);
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.036*sin(2.0*phase+0.41));
    var yz: vec2f = turn(vec2f(film.y,0.88),-(0.013+0.062*uniforms.fan));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(-0.47*(uniforms.travel-0.5)+0.107*sin(phase)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn forwardScatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(2.7,1.58,0.61)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes*0.33;
}

// Follow windblown salt through the air on either side of the fans.
// The closest uniforms.approach of the ray determines uniforms.focus and occlusion.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var motion: f32 = seleniteView();
    var light: vec3f = vec3f(0.0);
    if (motion<1.0) { light = forwardScatter(eye,ray,depth,t); }
    if (motion<=0.0 || uniforms.motes<=0.0) { return light; }
    var drift: vec3f = vec3f(0.81*sin(t),0.32*cos(2.0*t),0.41*cos(t));
    var pos: vec3f = eye-drift;
    var cell: vec3f = floor(pos);
    var forward: vec3f = step(vec3f(0.0),ray);
    var stride: vec3f = forward*2.0-vec3f(1.0);
    var scale: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.0000001));
    var edge: vec3f = abs(cell+forward-pos)*scale;
    var dust: vec3f = vec3f(0.0);
    var stop: f32 = min(depth,15.0);
    for (var j: i32 = 0; j<30; j++) {
        var grid: vec2f = cell.xy+cell.z*vec2f(73.0,191.0);
        var seed: f32 = hashCell(vec2i(grid));
        var offset: vec3f = vec3f(hashCell(vec2i(grid+vec2f(13.0,41.0))),hashCell(vec2i(grid+vec2f(52.0,97.0))),seed);
        var phase: f32 = 6.28318530718*seed;
        var pulse: vec3f = vec3f(cos(t+phase),sin(2.0*t+phase),sin(t+phase));
        var rel: vec3f = cell+vec3f(0.25)+0.5*offset+0.077*pulse-pos;
        var d: f32 = dot(rel,ray);
        if (d>0.14 && d<stop && eye.y+rel.y>0.0) {
            var blur: f32 = 0.0021*abs(d-6.0*uniforms.focus-1.2);
            var radius: f32 = 0.0031+0.003*seed+blur+0.00061*d;
            var local: vec3f = (rel-ray*d)/radius;
            var r: f32 = dot(local,local);
            if (r<54.0) {
                var glint: f32 = sq(sq(0.5+0.5*sin(3.0*t+phase*7.0)));
                var weight: f32 = smoothstep(0.14,1.1,d)*smoothstep(0.0,0.44,stop-d);
                weight *= smoothstep(0.0,0.13,eye.y+rel.y)*(1.0-smoothstep(10.1,15.0,d));
                var hue: vec3f = mix(vec3f(2.7,1.58,0.61),vec3f(1.23,1.46,2.6),offset.y);
                dust += hue*(exp(-r)+0.048*exp(-0.18*r))*glint*weight/(1.0+blur*82.0);
            }
        }
        var nearD: f32 = min(edge.x,min(edge.y,edge.z));
        if (nearD>stop) { break; }
        var passAxis: vec3f = step(edge,vec3f(nearD));
        cell += stride*passAxis;
        edge += scale*passAxis;
    }
    return mix(light,dust*uniforms.motes*0.33,motion);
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
    radiance += halo*0.017;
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
