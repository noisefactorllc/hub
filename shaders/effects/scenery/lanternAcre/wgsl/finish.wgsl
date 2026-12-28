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
    draft: f32,
    flame: f32,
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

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

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f(0.774*(uniforms.travel-0.5),1.282+0.321*(uniforms.altitude-0.5)+0.066*sin(t),0.882*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var portrait: f32 = 1.0-smoothstep(0.631,1.466,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.131),0.013*sin(t*2.0));
    if (rigChanged()) { p *= rigFov(); }
    var yz: vec2f = turn(vec2f(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.082*(uniforms.travel-0.5)+0.119*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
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

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    // Cross-fade to the side and overhead sections at grazing angles.
    // Only the nearest planes in front of the eye can contribute.
    var weights: vec3f = vec3f(0.0,0.0,1.0);
    var sections: i32 = 1;
    var count: i32 = 7;
    var motion: f32 = 0.0;
    if (rigChanged()) {
        var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        motion = smoothstep(0.0,0.64,length(eye-shotEye())+1.9*tilt+abs(rigFov()-1.0));
        var side: f32 = 1.0-smoothstep(0.24,0.55,abs(ray.z));
        var up: f32 = smoothstep(0.39,0.79,abs(ray.y));
        weights = vec3f(side*(1.0-up),side*up,1.0-side);
        if (side>0.0) { sections = 3; }
        count = 8;
    }
    for (var section: i32 = 0; section<sections; section++) {
        var o: vec3f = eye;
        var d: vec3f = ray;
        var weight: f32 = weights.z;
        var seed: f32 = 0.0;
        if (section==1) {
            o = eye.zyx;
            d = ray.zyx;
            weight = weights.x;
            seed = 43.7;
        }
        if (section==2) {
            o = eye.xzy;
            d = ray.xzy;
            weight = weights.y;
            seed = 73.1;
        }
        if (weight<=0.0) { continue; }
        var first: f32 = 0.0;
        var stride: f32 = 1.0;
        if (rigChanged()) {
            stride = flank(d.z);
            first = floor((o.z-1.5)/2.45)+step(0.0,d.z);
        }
        for (var k: i32 = 0; k<count; k++) {
            var layer: f32 = first+stride*f32(k);
            var z: f32 = layer*2.45+1.5;
            var dist: f32 = (z-o.z)/max(0.05,d.z);
            if (rigChanged()) { dist = (z-o.z)/d.z; }
            if (dist <= 0.25 || dist >= depth) { continue; }
            var p: vec2f = o.xy+d.xy*dist;
            var span: f32 = 0.56+0.04*min(abs(z),16.2);
            var phase: f32 = z+seed;
            var flow: vec2f = (p-(vec2f(1.3*sin(t+phase),0.56*cos(t*2.0+phase))))/span+vec2f(phase*17.0);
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
            if (rigChanged()) {
                var glancing: f32 = 1.0-smoothstep(0.39,0.59,abs(d.z));
                r = max(0.0,r-glancing*sq(dot(delta,d.xy)/rad));
                if (layer>6.0 || layer<0.0) { fade *= motion; }
                fade *= weight*(1.0-motion*smoothstep(16.2,19.59,abs(z-o.z)));
                fade *= 1.0-motion*smoothstep(3.1,8.1,eye.y+ray.y*dist);
            }
            light += (1.0-smoothstep(0.072,0.096,length(delta)))*vec3f(3.0,1.02353,0.12941)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
        }
    }
    var band: f32 = 1.0-smoothstep(0.029,0.32,abs(ray.y));
    return light*uniforms.motes*0.201*(0.17+0.83*band);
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
    radiance += halo*0.023;
    var nearFocus: f32 = 1.0-smoothstep(1.1,2.991+uniforms.focus,sampleColor.a);
    if (nearFocus>0.001) {
        var gather: vec3f = radiance;
        var count: f32 = 1.0;
        for (var j: i32 = 0; j<8; j++) {
            var f: f32 = f32(j);
            var disk: vec2f = vec2f(cos(f*2.39996),sin(f*2.39996))*(0.87+0.22*f)*nearFocus;
            var ij: vec2i = clamp(pixel+vec2i(round(disk*uniforms.resolution.y/720.0)),vec2i(0),hi);
            var tap: vec4f = textureLoad(worldTex,ij,0);
            var weight: f32 = 1.0-smoothstep(0.35,1.0,abs(tap.a-sampleColor.a))*0.871;
            gather += tap.rgb*weight;
            count += weight;
        }
        radiance = mix(radiance,gather/count,0.8*nearFocus);
    }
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
    return nmCompositeAlpha(draw((floor(vec2f(uv.x,1.0-uv.y)*uniforms.resolution)+vec2f(0.5))/uniforms.resolution), position.xy);
}
