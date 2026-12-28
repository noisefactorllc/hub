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
    aperture: f32,
    sway: f32,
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

fn orchidView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.481*(uniforms.travel-0.5)-0.067,0.496+0.311*(uniforms.altitude-0.5)+0.041*cos(t),0.691*(uniforms.approach-0.5)-0.231);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    if (eye.y<0.271) { eye.y = 0.18+0.008281/(0.362-eye.y); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.67,1.471,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.53);
    if (rigChanged()) { film *= rigFov(); }
    var t: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.014*uniforms.sway*sin(t));
    var yz: vec2f = turn(vec2f(film.y,0.941-0.251*portrait),-0.093-0.031*cos(t*2.0)-0.131*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.051+0.047*(uniforms.travel-0.5)-0.061*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// Wind carries the grains between the trumpet flowers. Sample crossed layers
// with a projected-area weight, including rays looking back along the shore.
fn seedLayer(eye: vec3f, ray: vec3f, axis: vec3f, side: vec3f, rise: vec3f, salt: f32, depth: f32, t: f32) -> vec3f {
    var speed: f32 = dot(axis,ray);
    if (abs(speed)<0.025) { return vec3f(0.0); }
    var base: f32 = dot(axis,eye);
    var start: f32 = floor(base*0.713-salt+0.5);
    var direction: f32 = 2.0*step(0.0,speed)-1.0;
    var light: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<10; i++) {
        var plane: f32 = start+direction*f32(i);
        var idZ: f32 = plane+salt;
        var dist: f32 = (idZ/0.713-base)/speed;
        if (dist<0.051) { continue; }
        if (dist>=depth || dist>11.0) { break; }
        var p: vec3f = eye+ray*dist;
        var altitudeMask: f32 = smoothstep(0.037,0.59,p.y)*(1.0-smoothstep(1.61,3.71,p.y));
        if (altitudeMask<=0.0) { continue; }
        var flow: vec2f = vec2f(dot(side,p),dot(rise,p))+vec2f(0.67*sin(t+idZ),0.43*cos(2.0*t-idZ));
        var index: vec2f = floor(flow)+vec2f(47.0*plane,123.0*salt);
        var id: f32 = hashCell(vec2i(floor(index)));
        var offset: vec2f = vec2f(id,hashCell(vec2i(floor(index)+vec2f(11.0,3.0))))-vec2f(0.5);
        var delta: vec2f = fract(flow)-vec2f(0.5)-0.61*offset;
        delta += 0.087*vec2f(cos(2.0*t+73.0*id),sin(t+41.0*id));
        var blur: f32 = abs(dist-6.0*uniforms.focus-1.2);
        var radius: f32 = 0.0039+0.0031*id+0.0017*blur+0.0011*dist;
        var r2: f32 = dot(delta,delta)/sq(radius);
        var gate: f32 = smoothstep(0.031,0.61,dist)*(1.0-smoothstep(7.51,10.81,dist))*smoothstep(0.0,0.37,depth-dist);
        var flash: f32 = sq(0.5+0.5*sin(3.0*t+79.0*id));
        light += vec3f(1.79,1.41,0.691)*(exp(-r2)+0.073*exp(-0.13*r2))*gate*altitudeMask*flash;
    }
    return light*sq(speed)*smoothstep(0.025,0.11,abs(speed));
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (dist>=depth) { break; }
        var p: vec2f = eye.xy+ray.xy*dist;
        if (p.y>3.411 || p.x>0.861 || p.y< -0.641) { break; }
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0011*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += (1.0-smoothstep(1.431,3.41,p.y))*(1.0-smoothstep(-0.761,0.861,p.x))*vec3f(2.0,1.55294,0.70588)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    if (!rigChanged()) { return light*uniforms.motes*0.371; }
    var x: vec3f = vec3f(1.0,0.0,0.0);
    var y: vec3f = vec3f(0.0,1.0,0.0);
    var zAxis: vec3f = vec3f(0.0,0.0,1.0);
    var grains: vec3f = seedLayer(eye,ray,zAxis,x,y,0.319,depth,t);
    grains += seedLayer(eye,ray,x,zAxis,y,0.821,depth,t);
    grains += seedLayer(eye,ray,y,x,zAxis,0.533,depth,t);
    return mix(light,grains,orchidView())*uniforms.motes*0.371;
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

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var contact: f32 = 0.0;
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var tap: vec4f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0);
        var spill: vec3f = tap.rgb;
        var depth: f32 = (sampleColor.w-tap.w)/max(0.31,sampleColor.w);
        contact += smoothstep(0.009,0.047,depth)*(1.0-smoothstep(0.107,0.449,depth));
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance *= exp(-0.071*contact);
    radiance += halo*0.043;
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
