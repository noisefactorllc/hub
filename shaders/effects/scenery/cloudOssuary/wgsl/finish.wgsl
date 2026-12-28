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
    breath: f32,
    curl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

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



fn spine(z: f32) -> f32 {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
fn scaleAt(z: f32) -> f32 {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
fn crest(z: f32) -> f32 {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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
    return vec3f(spine(6.3*uniforms.approach-0.27)+0.113+0.591*(uniforms.travel-0.5),1.419+0.699*uniforms.altitude+crest(6.3*uniforms.approach-0.27),6.3*uniforms.approach-0.27);
}

fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var pos: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the eye clear of the raised joints when flying low along the
    // path. Outside the spine the camera can descend into the cloud deck.
    var s: f32 = scaleAt(pos.z);
    var height: f32 = crest(pos.z);
    var track: f32 = 1.0-smoothstep(1.61,2.76,abs(pos.x-spine(pos.z))/s);
    track *= smoothstep(-8.1,-6.7,pos.z)*(1.0-smoothstep(23.81,25.2,pos.z));
    var clearance: f32 = max(0.0,height+1.03*s-pos.y);
    pos.y += track*clearance*clearance/(0.36*s+clearance);
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.013*cos(phase));
    var yz: vec2f = turn(vec2f(film.y,0.749),0.211+0.021*sin(phase));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(0.029*cos(0.417*(6.3*uniforms.approach+2.47))+0.417));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var incidence: f32 = abs(ray.z);
    var grazing: f32 = 0.0;
    if (rigChanged() && incidence<0.41) {
        if (incidence<=0.00001) { return light; }
        var departure: f32 = length(eye-authoredEye())+length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+abs(rigFov()-1.0);
        grazing = smoothstep(0.0,0.21,departure)*(1.0-smoothstep(0.09,0.41,incidence));
    }
    var pixelAngle: f32 = rigFov()/(0.749*min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/rigDivide(ray.z);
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
        var gain: f32 = 1.0;
        if (grazing>0.0) {
            // At a glancing angle a pixel covers a longer interval along
            // the projected ray. Broaden the Gaussian and conserve its flux.
            var along: f32 = sq(dot(delta,normalize(ray.xy)));
            var across: f32 = max(0.0,dot(delta,delta)-along);
            var footprint: f32 = sq(pixelAngle*dist/span)/6.0;
            var shortAxis: f32 = sq(rad)+footprint;
            var longAxis: f32 = sq(rad)+footprint/sq(incidence);
            r = mix(r,along/longAxis+across/shortAxis,grazing);
            var energy: f32 = sq(rad)/sqrt(shortAxis*longAxis);
            // Fade before the footprint spans neighboring random cells.
            gain = mix(1.0,energy*(1.0-smoothstep(0.09,0.29,sqrt(longAxis))),grazing);
        }
        if (r>41.0) { continue; }
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(0.94302,1.73,1.73)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine*gain/(1.0+blur*82.0);
    }
    return light*uniforms.motes*0.19;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var dims: vec2f = vec2f(textureDimensions(worldTex,0));
    var q: vec2f = clamp(uv*dims-vec2f(0.5),vec2f(0.0),dims-vec2f(1.001));
    var lo: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var ab: vec4f = textureLoad(worldTex,lo,0);
    var ac: vec4f = textureLoad(worldTex,lo+vec2i(1,0),0);
    var ad: vec4f = textureLoad(worldTex,lo+vec2i(0,1),0);
    var ae: vec4f = textureLoad(worldTex,lo+vec2i(1,1),0);
    var sampleColor: vec4f = mix(mix(ab,ac,f.x),mix(ad,ae,f.x),f.y);
    sampleColor.a = textureLoad(worldTex,pixel,0).a;
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 5; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.371*f32(i*i))*uniforms.resolution.y/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.0417;
    var peak: f32 = max(max(radiance.r,radiance.g),radiance.b);
    var surplus: f32 = max(peak-0.89,0.0);
    radiance *= (0.89+surplus/(1.0+surplus*0.831))/max(0.89,peak);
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
