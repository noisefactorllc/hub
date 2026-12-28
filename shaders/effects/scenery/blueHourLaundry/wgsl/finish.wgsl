// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var auraTex: texture_2d<f32>;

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

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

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
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.16*(uniforms.travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(uniforms.altitude-0.5)+0.038*sin(3.0*t),0.681*(uniforms.approach-0.5)-0.521);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.2);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var plane: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    var focal: f32 = 0.892;
    if (rigChanged()) { focal /= rigFov(); }
    plane = turn(plane,0.016*cos(2.0*t));
    var yz: vec2f = turn(vec2f(plane.y,focal),0.032-0.034*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(plane.x,yz.y),-0.047+0.061*(uniforms.travel-0.5)-0.043*sin(t));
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
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(0.69*sin(t+z),0.39*cos(2.0*t-z))))/span+vec2f(z*17.0);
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
        light += vec3f(0.61,0.293,0.161)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}

fn glare(uv: vec2f) -> vec3f {
    var p: vec2f = uv*vec2f(textureDimensions(auraTex,0))-vec2f(0.5);
    var hi: vec2i = vec2i(textureDimensions(auraTex,0))-vec2i(1);
    var i: vec2i = max(vec2i(floor(p)),vec2i(0));
    var j: vec2i = min(vec2i(floor(p))+vec2i(1),hi);
    var u: vec2f = fract(p);
    return mix(mix(textureLoad(auraTex,i,0),textureLoad(auraTex,vec2i(j.x,i.y),0),u.x),
               mix(textureLoad(auraTex,vec2i(i.x,j.y),0),textureLoad(auraTex,j,0),u.x),u.y).rgb;
}
fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance*vec3f(1.097,1.039,1.082)+glare(uv)*vec3f(0.279,0.207,0.157))+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
