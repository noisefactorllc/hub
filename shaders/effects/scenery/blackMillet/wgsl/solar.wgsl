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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var scatterTex: texture_2d<f32>;

fn hashCell(p: vec2i, layer: i32) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u) ^ (u32(layer)*2654435761u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f, layer: i32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i),layer),hashCell(vec2i(i+vec2f(1.0,0.0)),layer),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0)),layer),hashCell(vec2i(i+vec2f(1.0)),layer),f.x),f.y);
}

// Extend the authored noise plane into the sky sphere. Its zero layer
// keeps the original cell hashes. Neighbouring layers resolve rays whose
// horizontal or vertical variation falls along the depth axis.
fn fbm(q: vec2f, depth: f32) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    var z = depth;
    for (var i: i32 = 0; i < 6; i++) {
        let layer = i32(floor(z));
        var n = noise2(p,layer);
        if (depth>0.0) {
            n = mix(n,noise2(p,layer+1),smoothstep(0.0,1.0,fract(z)));
        }
        v += a*n;
        z *= 2.054;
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

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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
    if (!rigChanged()) { return 1.0; }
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
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.823*(uniforms.travel-0.5)+0.127*sin(phase),0.933+0.274*uniforms.altitude+0.21*sq(uniforms.approach),1.071*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    // Keep the film coordinates unchanged at the edges of the fine bristles.
    var focal: f32 = 0.946;
    if (rigChanged()) { focal /= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.029*uniforms.wind*sin(2.0*phase+0.64));
    var yz: vec2f = turn(vec2f(film.y,focal),0.046+0.061*uniforms.approach);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.087*sin(phase+0.48));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn sundir() -> vec3f { return normalize(vec3f(-0.078,0.324,1.0)); }


fn smokeSlice(q: vec2f, j: i32) -> vec4f {
    var index: vec2f = q*128.0-vec2f(0.5);
    var i: vec2i = vec2i(j%8,j/8)*128+vec2i(index);
    var f: vec2f = fract(index);
    var lo: vec4f = mix(textureLoad(scatterTex,i,0),textureLoad(scatterTex,i+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(scatterTex,i+vec2i(0,1),0),textureLoad(scatterTex,i+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

// Clip oblique, interior and reverse views in the sheared atlas frame.
// Integrate in order from the eye, interpolating between depth slices.
fn crossSmoke(eye: vec3f, ray: vec3f) -> vec4f {
    let origin = vec3f(eye.x-0.094-0.54*(eye.y-0.068),eye.y-0.068,eye.z-0.616);
    let dir = vec3f(ray.x-0.54*ray.y,ray.y,ray.z);
    let inv = mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),dir))/max(abs(dir),vec3f(0.000001));
    let a = (vec3f(-0.425,0.0,0.0)-origin)*inv;
    let b = (vec3f(0.425,0.75,0.768)-origin)*inv;
    let lo = min(a,b);
    let hi = max(a,b);
    let nearT = max(0.0,max(lo.x,max(lo.y,lo.z)));
    let farT = min(hi.x,min(hi.y,hi.z));
    var smoke = vec3f(0.0);
    var through = 1.0;
    if (farT>nearT) {
        let spacing = 0.012/max(0.5,abs(ray.z));
        for (var j: i32 = 0; j<80; j++) {
            let startT = nearT+f32(j)*spacing;
            if (startT>=farT) { break; }
            let width = min(spacing,farT-startT);
            let p = origin+dir*(startT+0.5*width);
            let q = vec2f(p.x/0.85+0.5,p.y/0.75);
            if (q.x<=0.004 || q.y<=0.004 || q.x>=0.996 || q.y>=0.996) { continue; }
            let z = clamp(p.z/0.012-0.5,0.0,63.0);
            let k = i32(z);
            let cloud = mix(smokeSlice(q,k),smokeSlice(q,min(k+1,63)),fract(z));
            let weight = through*(width/spacing);
            smoke += weight*cloud.rgb;
            through -= weight*cloud.a;
            if (through<0.006) { break; }
        }
    }
    return vec4f(smoke,through);
}

fn cloudField(ray: vec3f, t: f32, depth: f32) -> vec2f {
    var wisp: f32 = fbm(ray.xy*5.17+vec2f(cos(t)*0.126,sin(t)*0.219),5.17*depth);
    var haze: f32 = fbm(ray.xy*14.1+vec2f(wisp)+vec2f(cos(t),sin(t))*0.443,14.1*depth);
    return vec2f(wisp,haze);
}

// Sample both fields in fixed world directions. Blend their values near
// the authored shot so turning or opening the lens never drags the noise.
fn skyClouds(ray: vec3f, t: f32) -> vec2f {
    if (!rigChanged() || ray.z>=0.78) { return cloudField(ray,t,0.0); }
    let turnDistance = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    let amount = smoothstep(0.0,0.32,max(turnDistance,rigFov()-1.0));
    if (amount<=0.0) { return cloudField(ray,t,0.0); }
    // Sample depth at the same scale as the other axes of the dome.
    let depth = 0.78-ray.z;
    let dome = cloudField(ray,t,depth);
    if (amount>=1.0) { return dome; }
    return mix(cloudField(ray,t,0.0),dome,amount);
}

// Composite the illuminated slices front to back. The integration step
// follows the wind shear, keeping the column continuous under the dolly.
fn draw(uv: vec2f) -> vec4f {
    var ray: vec3f = viewRay(uv);
    var eye: vec3f = camera()/49.0;
    var sun: vec3f = sundir();
    var t: f32 = tau();
    var disk: f32 = length(ray-sun);
    var through: f32 = 1.0;
    var smoke: vec3f = vec3f(0.0);
    if (!rigChanged() || (ray.z>=0.5 && eye.z<=0.616)) {
        var slope: vec3f = ray/max(ray.z,0.001);
        var dy: f32 = eye.y-slope.y*eye.z-0.068;
        var dx: f32 = eye.x-0.094-slope.x*eye.z-0.54*dy;
        var stepX: f32 = slope.x-0.54*slope.y;
        var left: f32 = dx+0.622*stepX;
        var right: f32 = dx+1.378*stepX;
        if (ray.z>0.0 && dy+max(0.622*slope.y,1.378*slope.y)>0.0 && min(left,right)<0.425 && max(left,right)>-0.425) {
            for (var j: i32 = 0; j<64; j++) {
                var z: f32 = 0.616+(f32(j)+0.5)*0.012;
                var p: vec3f = eye+slope*(z-eye.z);
                var height: f32 = p.y-0.068;
                var q: vec2f = vec2f((p.x-0.094-0.54*height)/0.85+0.5,height/0.75);
                if (q.x<=0.004 || q.y<=0.004 || q.x>=0.996 || q.y>=0.996) { continue; }
                let cloud = smokeSlice(q,j);
                smoke += through*cloud.rgb;
                through *= 1.0-cloud.a;
                if (through<0.006) { break; }
            }
        }
    } else {
        let column = crossSmoke(eye,ray);
        smoke = column.rgb;
        through = column.a;
    }
    let clouds = skyClouds(ray,t);
    let wisp = clouds.x;
    let haze = clouds.y;
    var storm: f32 = smoothstep(0.23,0.94,0.749*wisp+0.46*haze);
    var sky: vec3f = mix(vec3f(0.148,0.154,0.169),vec3f(0.413,0.415,0.424),storm);
    // Keep the angular solar disk tied to the field light. Widen only
    // the filter at its edge when a pixel covers more of the sky.
    var edge = 0.0;
    if (rigChanged()) {
        edge = min(0.026,0.65*max(rigFov()-1.0,0.0)/min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    }
    sky += vec3f(1.0,0.876,0.749)*(0.197*exp(-5.91*disk)+0.211*exp(-24.0*disk)+4.64*(1.0-smoothstep(0.026-edge,0.030+edge,disk)));
    sky *= 0.736+0.513*haze;
    return vec4f(smoke+sky*through,through);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
