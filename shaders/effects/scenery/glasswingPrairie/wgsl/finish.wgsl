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
    gust: f32,
    furl: f32,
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

const TAU: f32 = 6.28318530718;
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sun() -> vec3f { return normalize(vec3f(0.136,0.135,1.0)); }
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

// Rise from behind the nearest inflorescence into the passing gust.
fn camera() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var lean: f32 = 0.42*(uniforms.travel-0.5);
    return vec3f(lean,1.69+0.48*(uniforms.altitude-0.5)+0.156*sin(t),0.49*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}


fn viewRay(uv: vec2f) -> vec3f {
    var phase: f32 = TAU*fract(uniforms.time);
    var portrait: f32 = 1.0-smoothstep(0.65,1.4,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.018*uniforms.gust*cos(phase));
    var pitch: f32 = 0.142+0.047*sin(phase)+0.128*(uniforms.altitude-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.983),pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.086*(0.5-uniforms.travel)-0.245*portrait);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// World-aligned sheets, each with its own wind phase and focus distance.
fn drift(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    if (abs(ray.z)<0.00001) { return light; }
    var sense: f32 = step(0.0,ray.z)*2.0-1.0;
    var first: f32 = floor((eye.z-1.5)/2.45)+step(0.0,ray.z);
    for (var k: i32 = 0; k < 8; k++) {
        if (!moved && k==7) { break; }
        var sheet: f32 = first+f32(k)*sense;
        var z: f32 = sheet*2.45+1.5;
        var dist: f32 = (z-eye.z)/ray.z;
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.243+0.037*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var nearBed: f32 = (1.0-smoothstep(1.02,1.73,p.y))*(1.0-smoothstep(1.5,3.91,dist));
        var blur: f32 = 0.00082*abs(dist-4.0*uniforms.focus-0.85)+0.0037*nearBed;
        var rad: f32 = (0.00127+0.00268*id+blur+dist*0.00047)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= 1.0-smoothstep(0.053,0.094,length(delta));
        if (moved) {
            var keep: f32 = step(-0.5,sheet)*step(sheet,6.5);
            fade *= mix(keep,1.0-smoothstep(14.0,17.11,dist),viewShift);
        }
        fade *= (1.0-smoothstep(1.41,3.1,p.y))*(0.18+0.82*smoothstep(0.21,0.71,id));
        light += vec3f(4.1,1.9,0.57)*(1.11+1.52*nearBed)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var side: f32 = viewShift*smoothstep(-0.14,0.14,abs(ray.x)-abs(ray.z));
    var light: vec3f = vec3f(0.0);
    if (side<1.0) { light = drift(eye,ray,depth,t); }
    if (side>0.0) { light = mix(light,drift(eye.zyx,ray.zyx,depth,t),side); }
    return light;
}


fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(station(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var soft: f32 = 1.0-smoothstep(0.691+0.61*uniforms.focus,1.144+0.71*uniforms.focus,sampleColor.a);
    var lens: vec3f = sampleColor.rgb;
    var mass: f32 = 1.0;
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var q: vec4f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0);
        var w: f32 = (1.0-smoothstep(0.137,0.821,q.a-sampleColor.a))*bell(f32(i)*0.191);
        lens += q.rgb*w;
        mass += w;
        var spill: vec3f = q.rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += (lens/mass-sampleColor.rgb)*soft+halo*0.016;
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
