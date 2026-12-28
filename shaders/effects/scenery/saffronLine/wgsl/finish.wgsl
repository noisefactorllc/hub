// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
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

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn saffronView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    var sway: f32 = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3f(-0.218+0.38*(uniforms.approach-0.5)+sway,1.34+0.51*(uniforms.altitude-0.5)+0.013*sin(t*8.0),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    var dx: f32 = max(0.0,abs(eye.x)-0.79);
    var shoulder: f32 = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    var uphill: f32 = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.56,1.53,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.26);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.011*sin(4.0*t)+0.004*cos(6.0*t));
    var yz: vec2f = turn(vec2f(p.y,1.04-0.172*up),0.066+0.023*sin(2.0*t+0.36));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.15-0.116*up+0.048*sin(t)-0.06*(uniforms.approach-0.5));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn frontScatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(0.77*sin(t+z),0.97*cos(t*2.0+z))))/span+vec2f(z*17.0);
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
        light += vec3f(1.864,0.784,0.081)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.needles;
}

// Needles cross the track on the wind. Project them through three
// intersecting sets of planes so edge-on views keep the same density.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var amount: f32 = saffronView();
    var original: vec3f = vec3f(0.0);
    if (amount<1.0) { original = frontScatter(eye,ray,depth,t); }
    if (amount<=0.0 || uniforms.needles<=0.0) { return original; }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0).z;
    var origin: vec3f = vec3f(eye.xy,48.0*fract(uniforms.travel+advance/48.0));
    var glints: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<3; j++) {
        var src: vec3f = origin;
        var dir: vec3f = ray;
        if (j==1) { src = origin.zyx; dir = ray.zyx; }
        if (j==2) { src = origin.zxy; dir = ray.zxy; }
        if (abs(dir.z)<0.03) { continue; }
        var direction: f32 = sign(dir.z);
        var layer: f32 = floor((src.z-0.71)/2.4)+step(0.0,dir.z);
        for (var i: i32 = 0; i<8; i++) {
            var slot: f32 = layer+direction*f32(i);
            var d: f32 = (slot*2.4+0.71-src.z)/dir.z;
            if (d>=min(depth,17.91)) { break; }
            if (d<=0.21) { continue; }
            var phase: f32 = (slot-20.0*floor(slot/20.0))+f32(j)*31.0;
            var drift: vec2f = vec2f(0.83*sin(t+phase),0.71*cos(2.0*t+phase))*(0.36+0.84*uniforms.windage);
            var wind: vec2f = (src.xy+dir.xy*d-drift)/0.75;
            var cell: vec2f = floor(wind);
            if (j>0) { cell.x -= 64.0*floor(cell.x/64.0); }
            cell += vec2f(phase*37.0,phase*13.0);
            var id: f32 = hashCell(vec2i(cell));
            var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
            var delta: vec2f = fract(wind)-vec2f(0.5)-(shift-vec2f(0.5))*0.58;
            delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.069;
            delta = turn(delta,17.7*id+0.77*sin(t+phase));
            var blur: f32 = 0.0024*abs(d-6.0*uniforms.focus-1.2);
            var radius: f32 = (0.0027+0.004*id+blur+d*0.00074)/0.75;
            var r: f32 = sq(delta.x/(radius+0.019*id))+sq(delta.y/radius);
            var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
            var fade: f32 = smoothstep(0.21,1.31,d)*smoothstep(0.0,0.44,depth-d)*(1.0-smoothstep(11.0,17.9,d));
            var hue: vec3f = mix(vec3f(1.07,0.47,0.061),vec3f(2.12,1.079,0.165),id);
            glints += hue*(exp(-r)+0.058*exp(-0.14*r))*fade*shine*sq(dir.z)/(1.0+blur*82.0);
        }
    }
    return mix(original,glints*uniforms.needles,amount);
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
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
