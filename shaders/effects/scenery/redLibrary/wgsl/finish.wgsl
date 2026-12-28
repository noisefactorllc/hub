// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    orbit: f32,
    polish: f32,
    lamps: f32,
    veil: f32,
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

fn camera() -> vec3f {
    return vec3f(0.29+0.179*(uniforms.travel-0.5),0.121+0.32*(uniforms.altitude-0.5),-5.747+0.099*(uniforms.approach-0.5));
}
fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    film = turn(film,0.041*(uniforms.travel-0.5));
    var yz: vec2f = turn(vec2f(film.y,0.811),0.527-0.046*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.139*(uniforms.travel-0.5)+0.037);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

fn bookView(uv: vec2f) -> mat3x3f {
    var eye: vec3f = camera();
    var rd: vec3f = viewRay(uv);
    var entry: f32 = 0.0;
    if (rigChanged()) {
        // Pitch and roll belong to the film. Orbit and truck use a level frame.
        var yaw: f32 = 0.139*(uniforms.travel-0.5)+0.037;
        let r = vec3f(cos(yaw),0.0,sin(yaw));
        let up = vec3f(0.0,1.0,0.0);
        let f = cross(r,up);
        rd = rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),r,up,f);
        eye = rigOrigin(eye,r,up,f,3.24);
        // Cut away the near gallery for views from beyond the bookcases.
        var c: f32 = dot(eye.xz,eye.xz)-8.3*8.3;
        if (c>0.0) {
            var a: f32 = dot(rd.xz,rd.xz);
            var b: f32 = dot(rd.xz,eye.xz);
            var det: f32 = b*b-a*c;
            if (b>=0.0 || det<=0.0 || a<0.0000001) {
                entry = -1.0;
            } else {
                entry = c/(sqrt(det)-b);
                eye += entry*rd;
            }
        }
    }
    return mat3x3f(eye,rd,vec3f(entry,0.0,0.0));
}


// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var dz: f32 = max(0.05,ray.z);
    if (rigChanged()) {
        if (abs(ray.z)<0.00001) { return light; }
        dz = ray.z;
    }
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*1.85-4.72;
        var dist: f32 = (z-eye.z)/dz;
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var shaft: vec2f = vec2f(p.x+0.43*p.y+3.59,z+1.46+0.097*p.y);
        var ambient: f32 = 0.129+1.43*exp(-0.42*dot(shaft,shaft));
        var span: f32 = 0.39+0.011*z;
        var flow: vec2f = (p-(vec2f(0.19*sin(2.0*t+z),0.127*cos(t+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.00147*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(3.1,1.45,0.41)*ambient*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    // Compress fireflies in the lens footprint before they reach the film curve.
    var radiance: vec3f = sampleColor.rgb;
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    var sumLight: vec3f = vec3f(0.0);
    var low: vec3f = vec3f(8.0);
    var high: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 4; i++) {
        var delta: vec2i = vec2i(1,0);
        if (i == 1) { delta = vec2i(0,1); }
        if (i == 2) { delta = vec2i(-1,0); }
        if (i == 3) { delta = vec2i(0,-1); }
        var c: vec3f = textureLoad(worldTex,clamp(pixel+delta,vec2i(0),hi),0).rgb;
        sumLight += c;
        low = min(low,c);
        high = max(high,c);
    }
    var envelope: vec3f = clamp(radiance,low,high);
    var fade: f32 = smoothstep(1.5,12.0,sampleColor.a);
    radiance = mix(radiance,envelope,0.21+0.29*fade);
    radiance = mix(radiance,0.25*sumLight,0.19+0.21*fade);
    let shot = bookView(uv);
    radiance += scatter(shot[0],shot[1],sampleColor.a-abs(shot[2].x),6.28318530718*fract(uniforms.time));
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
