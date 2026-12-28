// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    twist: f32,
    lightning: f32,
    sunbreak: f32,
    wind: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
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

fn camera() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.41*(uniforms.travel-0.5)+0.073*sin(2.0*t),1.61+0.4*(uniforms.altitude-0.5)+0.04*sin(3.0*t),0.86*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var plane: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.42);
    if (moved) { plane *= rigFov(); }
    plane = turn(plane,0.019*sin(t)+0.007*cos(3.0*t));
    var yz: vec2f = turn(vec2f(plane.y,0.986),-0.084+0.039*(uniforms.altitude-0.5)+0.014*sin(2.0*t));
    var xz: vec2f = turn(vec2f(plane.x,yz.y),0.081*(uniforms.travel-0.5)-0.028*cos(t)+0.254*(1.0-smoothstep(0.637,1.32,uniforms.resolution.x/uniforms.resolution.y)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));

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
// Airborne husks follow periodic arcs, silhouetted against the bright dry slot.
fn husks(eye: vec3f, ray: vec3f, depth: f32, t: f32, freeView: bool) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 9; k++) {
        var z: f32 = 1.71+0.87*f32(k);
        var dist: f32 = (z-eye.z)/max(0.12,ray.z);
        var layer: f32 = z;
        if (freeView) {
            var way: f32 = 2.0*step(0.0,ray.z)-1.0;
            var first: f32 = floor((eye.z-1.71)/0.87)+step(0.0,way);
            z = 1.71+0.87*(first+way*f32(k));
            dist = (z-eye.z)/ray.z;
            layer = abs(z);
            if (dist<0.018 || dist>11.0) { continue; }
        }
        if (dist > depth) { continue; }
        var p: vec2f = eye.xy+dist*ray.xy;
        var h: f32 = t+z*1.61;
        var q: vec2f = p+vec2f(1.91*sin(h)+0.36*cos(3.0*t-z),0.42*sin(3.0*t+z));
        var span: f32 = 0.41+0.12*layer;
        q = q/span;
        var tile: vec2f = floor(q);
        var id: f32 = hashCell(vec2i(tile+vec2f(z*11.0)));
        var b: f32 = hashCell(vec2i(tile+vec2f(z*63.0)));
        var uv: vec2f = fract(q)-vec2f(0.17)-0.66*vec2f(id,b);
        uv += 0.081*vec2f(cos(t*2.0+41.0*id),sin(t+31.0*b));
        var local: vec2f = turn(uv*span,h*2.0+b*13.71);
        var blur: f32 = 0.0042*abs(dist-7.0*uniforms.focus);
        var r: f32 = length(local/vec2f(0.013+blur+0.017*b,0.005+blur));
        var cover: f32 = 1.0-smoothstep(0.26,1.19,r);
        var arc: f32 = exp(-0.61*sq(p.x+0.69*z)-1.01*sq(p.y-1.61));
        var sun: f32 = 0.27+0.71*sq(sin(2.0*h+id*11.7));
        if (freeView) {
            var gust: f32 = 0.11+0.07*sin(2.7*z+t);
            arc = max(arc,gust*exp(-sq(p.y-1.6)))*smoothstep(0.018,0.52,dist)*(1.0-smoothstep(7.1,11.0,dist));
        }
        light += vec3f(0.67,0.51,0.143)*cover*arc*sun*smoothstep(0.0,0.24,depth-dist);
    }
    return light*uniforms.motes;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    if (viewShift==0.0) { return husks(eye,ray,depth,t,false); }
    var axis: vec3f = abs(ray);
    var weights: vec3f = max(vec3f(0.0),axis/max(max(axis.x,axis.y),axis.z)-vec3f(0.8));
    weights /= weights.x+weights.y+weights.z;
    var sum: vec3f = vec3f(0.0);
    if (weights.z>0.0) { sum += weights.z*husks(eye,ray,depth,t,true); }
    if (weights.x>0.0) { sum += weights.x*husks(eye.zyx,ray.zyx,depth,t,true); }
    if (weights.y>0.0) { sum += weights.y*husks(eye.xzy,ray.xzy,depth,t,true); }
    if (viewShift<1.0) { sum = mix(husks(eye,ray,depth,t,false),sum,viewShift); }
    return sum;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    if (sampleColor.a==0.0) { return vec4f(sampleColor.rgb,1.0); }
    var radiance: vec3f = sampleColor.rgb+scatter(station(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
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
