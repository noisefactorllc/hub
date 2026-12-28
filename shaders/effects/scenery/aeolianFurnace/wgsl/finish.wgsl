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
    pitch: f32,
    heat: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var landTex: texture_2d<f32>;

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


fn landSample(p: vec2f) -> vec4f {
    // Invert the ground grid analytically, including the curved far span.
    var z: f32 = max(0.0, p.y - 16.0);
    var u: f32 = p.x / (1.0 + 0.063 * max(0.0, p.y - 9.0));
    var v: f32 = min(16.0, p.y) + 2.0 * z / (1.0 + sqrt(1.0 + 1.28 * z));
    var behind: f32 = max(0.0,-p.y-3.0);
    var lateral: f32 = max(0.0,abs(u)-13.0);
    if (behind>0.0) { v = -3.0-2.0*behind/(1.0+sqrt(1.0+4.16*behind)); }
    if (lateral>0.0) { u = sign(u)*(13.0+2.0*lateral/(1.0+sqrt(1.0+3.84*lateral))); }
    var pixel: vec2f = vec2f(u, v) / 0.076 + vec2f(319.5, 61.5);
    var clamped: vec2f = clamp(pixel, vec2f(0.0,-128.0), vec2f(638.999, 510.999));
    var i: vec2i = vec2i(floor(clamped))+vec2i(0,128);
    var f: vec2f = fract(clamped);
    var s00: vec4f = textureLoad(landTex, i, 0);
    var s10: vec4f = textureLoad(landTex, i + vec2i(1, 0), 0);
    var s01: vec4f = textureLoad(landTex, i + vec2i(0, 1), 0);
    var s11: vec4f = textureLoad(landTex, i + vec2i(1, 1), 0);
    var texVal: vec4f = mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);

    return texVal;
}

fn floorAt(p: vec2f) -> f32 {
    return landSample(p).r;
}

fn camera() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(2.31*(uniforms.travel-0.5),1.59+0.49*uniforms.altitude+0.39*sq(sin(phase)),2.88*(uniforms.approach-0.5));

}

fn lensVector(lens: vec3f) -> vec3f {
    var film: vec2f = lens.xy;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,-0.069*cos(phase));
    var yz: vec2f = turn(vec2f(film.y,lens.z),-(0.089+0.021*sin(phase*2.0)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(-0.085*cos(phase+0.6)));
    return vec3f(xz.x,yz.x,xz.y);
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) {
        var dir: vec3f = lensVector(vec3f(film*rigFov(),0.81));
        return normalize(rigDirection(dir,lensVector(vec3f(1.0,0.0,0.0)),lensVector(vec3f(0.0,1.0,0.0)),lensVector(vec3f(0.0,0.0,1.0))));
    }
    return normalize(lensVector(vec3f(film,0.81)));
}


// World-aligned sheets, each with its own wind phase and focus distance.
fn emberSheet(eye: vec3f, ray: vec3f, depth: f32, t: f32, axis: vec3f) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var along: f32 = dot(ray,axis);
        var base: f32 = dot(eye,axis);
        if (along<0.0) { z = -z; }
        var dist: f32 = (z-base)/along;
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var height: f32 = p.y;
        if (axis.x>0.5) { p.x = eye.z+ray.z*dist; }
        if (axis.y>0.5) { p.y = eye.z+ray.z*dist; }
        var span: f32 = 0.56+0.04*abs(z);
        var flow: vec2f = (p-(vec2f(0.78*sin(t+z),0.67*sin(z+t*2.0))))/span+vec2f(z*17.0);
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
        light += (1.0-smoothstep(0.75,3.9,height))*vec3f(4.0,0.83137,0.06275)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes*0.42;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    // Use the authored ember field in the forward cone. Cross-fade
    // orthogonal sheets at grazing angles so individual flecks stay round.
    var lobe: vec3f = smoothstep(vec3f(0.19),vec3f(0.52),abs(ray));
    lobe.x *= 1.0-lobe.z;
    lobe.y *= 1.0-lobe.z;
    var embers: vec3f = vec3f(0.0);
    if (lobe.z>0.0) { embers += lobe.z*emberSheet(eye,ray,depth,t,vec3f(0.0,0.0,1.0)); }
    if (lobe.x>0.0) { embers += lobe.x*emberSheet(eye,ray,depth,t,vec3f(1.0,0.0,0.0)); }
    if (lobe.y>0.0) { embers += lobe.y*emberSheet(eye,ray,depth,t,vec3f(0.0,1.0,0.0)); }
    return embers/(lobe.x+lobe.y+lobe.z);
}

fn draw(uv: vec2f) -> vec4f {
    // Reconstruct HDR radiance before bloom. Keep focus and particles at display resolution.
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var exact: vec2f = uv*vec2f(size)-vec2f(0.5);
    var pixel: vec2i = min(vec2i(uv*vec2f(size)),size-vec2i(1));
    var lo: vec2i = max(vec2i(floor(exact)),vec2i(0));
    var hi: vec2i = min(vec2i(floor(exact))+vec2i(1),size-vec2i(1));
    var f: vec2f = fract(exact);
    var a0: vec4f = textureLoad(worldTex,lo,0);
    var a1: vec4f = textureLoad(worldTex,vec2i(hi.x,lo.y),0);
    var b0: vec4f = textureLoad(worldTex,vec2i(lo.x,hi.y),0);
    var b1: vec4f = textureLoad(worldTex,hi,0);
    var sampleColor: vec4f = mix(mix(a0,a1,f.x),mix(b0,b1,f.x),f.y);
    var eye: vec3f = camera();
    if (rigChanged()) {
        eye = rigOrigin(eye,lensVector(vec3f(1.0,0.0,0.0)),lensVector(vec3f(0.0,1.0,0.0)),lensVector(vec3f(0.0,0.0,1.0)),4.2);
        if (eye.y<floorAt(eye.xz)) { return vec4f(0.012,0.003,0.002,1.0); }
    }
    var radiance: vec3f = sampleColor.rgb+scatter(eye,viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var halo: vec3f = vec3f(0.0);

    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*f32(size.y)/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),size-vec2i(1)),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.051;
    var grain: f32 = (hashCell(vec2i(floor(uv*uniforms.resolution)))-0.5)*0.007;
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
