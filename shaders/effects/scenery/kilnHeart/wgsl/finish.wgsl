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
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ironSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;
@group(0) @binding(3) var steamTex: texture_2d<f32>;
@group(0) @binding(4) var speckTex: texture_2d<f32>;
@group(0) @binding(5) var bankTex: texture_2d<f32>;
@group(0) @binding(6) var landTex: texture_2d<f32>;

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

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
}

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(9) var<uniform> alpha: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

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
    return vec3f(2.717*(uniforms.travel-0.5),2.719+0.93*(uniforms.altitude-0.5),2.19*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    var shift: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.7);
    var span: vec3f = vec3f(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    var scaled: vec3f = shift/span;
    return origin+shift/sqrt(vec3f(1.0)+scaled*scaled);
}
fn sun() -> vec3f { return vec3f(-0.213,1.0,0.171); }
fn projectSun(p: vec3f) -> vec2f {
    return (p.xz-p.y*sun().xz-vec2f(0.0,14.31))/12.0;
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = shotEye();
    var t: f32 = turnTime();
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var narrow: f32 = 1.0-smoothstep(0.69,1.41,aspect);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.191);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.019*sin(t*2.0));
    var pitch: f32 = 0.233+0.021*eye.z-0.047*(eye.y-2.719)+0.013*cos(t);
    var yz: vec2f = turn(vec2f(film.y,1.141-0.311*narrow),-pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.069*eye.x-0.013*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn ironAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    return textureSampleLevel(landTex,ironSampler,(q+vec2f(0.5))/768.0,0.0);
}
fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    var outRGB: vec3f = sqrt(mix(film,colorGain,0.22-0.17*hot));
    outRGB *= vec3f(1.031,0.99,0.983);
    return outRGB*(vec3f(0.791)+vec3f(0.271)*smoothstep(vec3f(0.079),vec3f(0.571),outRGB));
}

fn vaporAt(uv: vec2f) -> vec4f {
    var span: vec2f = vec2f(textureDimensions(steamTex,0));
    var q: vec2f = clamp(uv*span-vec2f(0.5),vec2f(0.0),max(vec2f(0.0),span-vec2f(1.001)));
    var a: vec2i = vec2i(q);
    var b: vec2i = min(a+vec2i(1),vec2i(span)-vec2i(1));
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(steamTex,a,0),textureLoad(steamTex,vec2i(b.x,a.y),0),f.x),
               mix(textureLoad(steamTex,vec2i(a.x,b.y),0),textureLoad(steamTex,b,0),f.x),f.y);
}
// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    // Continue the same wind field behind the shot. At glancing
    // incidence, crossfade to world X and Y sections of the hall.
    var weights: vec3f = vec3f(0.0,0.0,1.0);
    var count: i32 = 7;
    if (rigChanged()) {
        var side: f32 = 1.0-smoothstep(0.24,0.55,abs(ray.z));
        var up: f32 = smoothstep(0.39,0.79,abs(ray.y));
        weights = vec3f(side*(1.0-up),side*up,1.0-side);
        count = 14;
        if (side>0.0) { count = 26; }
    }
    for (var k: i32 = 0; k < count; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var o: vec3f = eye;
        var d: vec3f = ray;
        var strength: f32 = weights.z;
        var seed: f32 = 0.0;
        if (k>=7) { z = f32(6-k)*2.45+1.5; }
        if (k>=14) {
            o = eye.zyx;
            d = ray.zyx;
            z = f32(k-14)*2.41-6.01;
            strength = weights.x;
            seed = 61.7;
        }
        if (k>=20) {
            o = eye.xzy;
            d = ray.xzy;
            z = f32(k-20)*2.13+0.89;
            strength = weights.y;
            seed = 98.3;
        }
        if (strength<=0.0) { continue; }
        var dist: f32 = (z-o.z)/max(0.05,d.z);
        if (rigChanged()) { dist = (z-o.z)/d.z; }
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = o.xy+d.xy*dist;
        var span: f32 = 0.56+0.04*abs(z);
        var phase: f32 = z+seed;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+phase),0.56*cos(t*2.0+phase))))/span+vec2f(phase*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.00161*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        if (rigChanged()) {
            var glancing: f32 = 1.0-smoothstep(0.39,0.59,abs(d.z));
            r = max(0.0,r-glancing*sq(dot(delta,d.xy)/rad));
        }
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        var mask: f32 = 1.0-smoothstep(0.069,0.096,length(delta));
        light += strength*mask*vec3f(3.7,1.131,0.079)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}

fn splash(ray: vec3f, depth: f32) -> vec3f {
    var tile: vec2i = vec2i(0);
    if (rigChanged()) {
        // The closest feed is just beyond z=6, even at full reach.
        if (camera().z+depth*max(ray.z,0.0)<6.0) { return vec3f(0.0); }
        var disk: vec2f = (ray.xy+vec2f(1.0))*vec2f(27.0,21.0);
        tile = clamp(vec2i(floor(disk)),vec2i(0),vec2i(53,41));
    } else {
        if (ray.z<=0.00001) { return vec3f(0.0); }
        var query: vec2f = (ray.xy/ray.z+vec2f(0.87,0.41))*vec2f(31.0,29.0);
        tile = vec2i(floor(query));
        if (tile.x<0 || tile.x>53 || tile.y<0 || tile.y>41 || depth<5.0) { return vec3f(0.0); }
    }
    var c: vec3f = vec3f(0.0);
    for (var g: i32 = 0; g<24; g++) {
        var words: vec4f = textureLoad(bankTex,tile+vec2i(54*g,0),0);
        if (dot(words,vec4f(1.0))<0.5) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 80*g+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var parcel: vec4f = textureLoad(speckTex,vec2i(0,i),0);
                var d: f32 = dot(parcel.xyz,ray);
                if (d<=0.0 || d>depth+0.017) { continue; }
                var delta: vec3f = parcel.xyz-ray*d;
                var rad: f32 = parcel.w+0.00063*abs(d-2.1-16.1*uniforms.focus);
                var r: f32 = dot(delta,delta)/sq(rad);
                if (r>19.0) { continue; }
                var light: vec4f = textureLoad(speckTex,vec2i(1,i),0);
                var glow: f32 = exp(-1.171*r)+0.031*exp(-0.231*r);
                glow *= smoothstep(0.0,0.11,depth-d)*(1.0-smoothstep(14.0,19.0,r));
                glow *= light.z*sq(parcel.w/rad);
                c += vec3f(12.671,5.431*light.w,1.611*sq(light.w))*glow;
            }
        }
    }
    return c*uniforms.motes;
}
fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var smoke: vec4f = vaporAt(uv);
    var ray: vec3f = viewRay(uv);
    var eye: vec3f = camera();
    var plane: f32 = (10.31-eye.z)/max(abs(ray.z),0.00001);
    if (ray.z<0.0) { plane = -plane; }
    if (plane>0.0 && sampleColor.w>plane-0.71) {
        var sheet: vec2f = eye.xy+ray.xy*plane;
        var eddy: vec4f = ironAt(vec2f(0.61*sheet.x,0.471*sheet.y-9.0*fract(uniforms.time)));
        var heat: f32 = bell(0.311*sheet.x)*bell(0.63*(sheet.y-2.931))*smoothstep(1.79,2.21,sheet.y);
        var span: vec2f = vec2f(textureDimensions(worldTex,0));
        var offset: vec2f = heat*(0.51+1.41*uniforms.veil)*(eddy.xy-vec2f(0.5))*4.711;
        var coord: vec2f = clamp(vec2f(pixel)+offset*span.y/720.0,vec2f(0.0),max(vec2f(0.0),span-vec2f(1.001)));
        var a: vec2i = vec2i(coord);
        var b: vec2i = min(vec2i(span)-vec2i(1),a+vec2i(1));
        var f: vec2f = fract(coord);
        var refracted: vec3f = mix(mix(textureLoad(worldTex,a,0),textureLoad(worldTex,vec2i(b.x,a.y),0),f.x),
                             mix(textureLoad(worldTex,vec2i(a.x,b.y),0),textureLoad(worldTex,b,0),f.x),f.y).rgb;
        var mask: f32 = smoothstep(-0.71,0.11,sampleColor.w-plane);
        sampleColor = vec4f(mix(sampleColor.rgb,refracted,mask),sampleColor.w);
    }
    var radiance: vec3f = sampleColor.rgb*smoke.w+smoke.rgb+scatter(eye,ray,sampleColor.a,6.28318530718*fract(uniforms.time));
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.013+splash(ray,sampleColor.w);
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
