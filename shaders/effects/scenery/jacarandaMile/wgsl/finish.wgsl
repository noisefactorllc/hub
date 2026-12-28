// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flowers: f32,
    breeze: f32,
    sunlight: f32,
    petals: f32,
    wetness: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var driftTex: texture_2d<f32>;
@group(0) @binding(3) var pollenTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn street(z: f32) -> f32 {
    var a: f32 = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
}

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(6) var<uniform> alpha: f32;
@group(0) @binding(7) var inputTex: texture_2d<f32>;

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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0,1.0,-1.0);
}

fn authoredEye() -> vec3f {
    var z: f32 = 40.0*fract(uniforms.travel);
    return vec3f(street(z)-0.711+1.291*(uniforms.approach-0.5),0.974+0.966*uniforms.altitude+0.039*sin(4.0*season()),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var eye: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    var grade: f32 = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    var lift: f32 = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = season();
    var tall: f32 = 1.0-smoothstep(0.67,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.137*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.017*sin(2.0*t+0.411));
    var angle: f32 = 0.005*cos(2.0*t)+(street(40.0*fract(uniforms.travel)+18.0)-authoredEye().x)/18.0;
    var yz: vec2f = turn(vec2f(p.y,1.061-0.291*tall),-0.062-0.012*cos(t)-0.071*tall);
    var xz: vec2f = turn(vec2f(p.x,yz.y),-angle);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn sun() -> vec3f { return normalize(vec3f(-0.319,0.424,1.0)); }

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

fn sprinkle(ray: vec3f, depth: f32, bg: vec3f) -> vec3f {
    var shifted: bool = rigChanged();
    if (uniforms.petals < 0.001 || depth<0.17) { return bg; }
    if (!shifted && (depth<0.51 || ray.z <= 0.0)) { return bg; }
    var q: vec2f = ray.xy/max(abs(ray.xy)+vec2f(abs(ray.z)),vec2f(0.0000001));
    var spatial: f32 = 0.0;
    var width: f32 = 1.0;
    var rise: f32 = 0.0;
    if (shifted) {
        var delta: vec3f = camera()-authoredEye();
        delta.z -= 40.0*floor(delta.z/40.0+0.5);
        rise = delta.y;
        width = rigFov();
        var shift: f32 = length(delta);
        var turnAmount: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        var reveal: f32 = smoothstep(0.0,0.26,shift+turnAmount+abs(width-1.0));
        spatial = max(smoothstep(0.0,1.26,shift),reveal*(1.0-smoothstep(0.04,0.51,ray.z)));
    }
    var shape: f32 = spatial;
    if (shifted && ray.z<0.0001) { shape = 1.0; }
    var uv: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*16.0)),vec2i(0),vec2i(31));
    var light: vec3f = bg;
    for (var j: i32 = 0; j < 8; j++) {
        var words: vec4f = textureLoad(pollenTex,uv+vec2i(j*32,0),0);
        if (dot(words,vec4f(1.0)) < 0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var k: i32 = 0; k < 20; k++) {
                if (bits == 0u) { break; }
                var id: i32 = j*80+lane*20+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var p: vec4f = textureLoad(driftTex,vec2i(id,0),0);
                if (shifted) {
                    // A petal can straddle the side meridian. Keep the
                    // nearby copy in either half until it clears the ray.
                    if (p.z*ray.z<0.0 && abs(p.z)>0.14) { p.z += 40.0*sign(ray.z); }
                    var radius: f32 = length(p.xyz);
                    var front: f32 = smoothstep(0.41,1.3,p.z)*(1.0-smoothstep(22.0,34.0,p.z));
                    var radial: f32 = smoothstep(0.41,1.3,radius)*(1.0-smoothstep(22.0,34.0,radius));
                    p.a *= mix(front,radial,spatial);
                    if (p.a<0.001) { continue; }
                }
                var d: f32 = dot(ray,p.xyz);
                if (d >= depth || d < 0.17) { continue; }
                var diff: vec3f = p.xyz-ray*d;
                if (dot(diff,diff)>0.0169) { continue; }
                var a: f32 = hashCell(vec2i(vec2f(f32(id),17.0)));
                var size: f32 = 0.013+0.019*a+0.00031*d;
                var roll: f32 = 3.0*season()+f32(id)*17.31;
                var tilt: f32 = abs(sin(5.0*season()+f32(id)));
                var squeeze: f32 = 1.11+2.571*tilt;
                var q2: vec2f = vec2f(0.0);
                var r: f32 = 0.0;
                if (shape<1.0) {
                    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
                    var up: vec3f = cross(ray,right);
                    q2 = turn(vec2f(dot(diff,right),dot(diff,up)),roll)/size;
                    q2.y *= squeeze;
                    q2.y += 0.391*q2.x*q2.x;
                    r = dot(q2,q2);
                }
                if (shape>0.0) {
                    // A thin tumbling ellipsoid has the authored projected
                    // width along the street and a finite edge at grazing
                    // incidence. Remove the component along the local ray.
                    var pitch: f32 = sqrt((36.0/(squeeze*squeeze)-1.0)/35.0);
                    var lean: f32 = sqrt(1.0-pitch*pitch);
                    var v: vec3f = vec3f(turn(ray.xy,roll),ray.z);
                    var w: vec3f = vec3f(turn(diff.xy,roll),diff.z)/size;
                    var axis: vec3f = vec3f(v.x,v.y*pitch+v.z*lean,6.0*(v.z*pitch-v.y*lean));
                    var petalPos: vec3f = vec3f(w.x,w.y*pitch+w.z*lean,6.0*(w.z*pitch-w.y*lean));
                    petalPos -= axis*(dot(petalPos,axis)/dot(axis,axis));
                    petalPos.y += 0.391*petalPos.x*petalPos.x;
                    r = mix(r,dot(petalPos,petalPos),shape);
                    q2.y = mix(q2.y,petalPos.y,shape);
                }
                var softness: f32 = min(0.911,d*width/(size*uniforms.resolution.y));
                var layerAlpha: f32 = 1.0-smoothstep(0.93-softness,1.01+softness,r);
                var hot: f32 = sat(0.17+tilt*0.611+0.291*sin((p.y+rise)*7.3)+0.217*q2.y);
                var petal: vec3f = mix(vec3f(0.071,0.017,0.151),vec3f(1.741,0.911,2.031),hot);
                light = mix(light,petal,p.a*layerAlpha*uniforms.petals*smoothstep(0.0,0.27,depth-d));
            }
        }
    }
    return light;
}

// Invert the current eye basis and gather the actual gaps between branches.
fn sunPosition() -> vec2f {
    var t: f32 = season();
    var tall: f32 = 1.0-smoothstep(0.67,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var angle: f32 = 0.005*cos(2.0*t)+(street(40.0*fract(uniforms.travel)+18.0)-authoredEye().x)/18.0;
    var lightAxis: vec3f = rigFrame(sun());
    var xz: vec2f = turn(lightAxis.xz,angle);
    var yz: vec2f = turn(vec2f(lightAxis.y,xz.y),0.062+0.012*cos(t)+0.071*tall);
    var p: vec2f = vec2f(xz.x,yz.x)*(1.061-0.291*tall)/rigDivide(yz.y);
    if (yz.y<=0.00001) { return vec2f(-3.0); }
    if (rigChanged()) { p /= rigFov(); }
    return vec2f(0.5)+turn(p,-0.017*sin(2.0*t+0.411))*min(uniforms.resolution.y,1.137*uniforms.resolution.x)/uniforms.resolution;
}
fn rays(uv: vec2f, depth: f32, grit: f32) -> vec3f {
    var delta: vec2f = sunPosition()-uv;
    var d: f32 = length(delta*uniforms.resolution)/min(uniforms.resolution.y,1.137*uniforms.resolution.x);
    if (d>0.71) { return vec3f(0.0); }
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var integral: f32 = 0.0;
    for (var j: i32 = 0; j < 18; j++) {
        var f: f32 = (f32(j)+grit+0.5)/18.0;
        var p: vec2f = uv+delta*(0.27+0.71*f);
        if (min(p.x,p.y)<0.0 || max(p.x,p.y)>=1.0) { continue; }
        var sampleRay: vec4f = textureLoad(worldTex,vec2i(p*vec2f(size)),0);
        var scatter: f32 = smoothstep(0.41,1.13,sampleRay.g)+1.19*smoothstep(1.19,4.31,sampleRay.r);
        integral += scatter*(0.53+0.67*f);
    }
    var fade: f32 = 1.0-smoothstep(0.29,0.711,d);
    var visibility: f32 = 0.31+0.69*smoothstep(2.0,11.0,depth);
    var sensor: vec2f = delta*uniforms.resolution/min(uniforms.resolution.y,1.137*uniforms.resolution.x);
    var spokes: vec2f = turn(sensor,0.357);
    var spokes2: vec2f = turn(sensor,1.1424);
    var star: f32 = bell(min(abs(spokes.x),abs(spokes.y))*497.1);
    star += bell(min(abs(spokes2.x),abs(spokes2.y))*391.17);
    var diffraction: f32 = (star*0.741*bell(d*14.37)+2.71*bell(d*69.0));
    var light: f32 = integral*0.018*visibility+diffraction*(0.31+0.69*sat(integral*0.31));
    return vec3f(1.813,0.891,0.237)*uniforms.sunlight*light*fade;
}
fn draw(uv: vec2f) -> vec4f {
    var scene: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var grit: f32 = hashCell(vec2i(floor(uv*uniforms.resolution)))-0.5;
    return vec4f(clamp(expose(sprinkle(viewRay(uv),scene.a,scene.rgb)+rays(uv,scene.a,grit))+vec3f(0.013*grit),vec3f(0.0),vec3f(1.0)),1.0);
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
