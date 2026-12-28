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
    traffic: f32,
    wave: f32,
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
    var t: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.79*(uniforms.travel-0.5),1.32+0.32*uniforms.altitude+0.071*uniforms.wave*sin(5.0*t),0.71*(uniforms.approach-0.5));
}
// Harbour sheds below the old masonry warehouses. Heights are relative to the paving.
fn wharfHouse(k: f32) -> vec4f {
    if (k < 6.0) {
        return vec4f(-8.0-0.47*sin(2.1*k),-6.95-6.43*k,2.66,3.31+0.36*cos(k*2.49));
    }
    var z: f32 = 1.8-8.7*(k-6.0);
    if (k > 10.5) { z = 24.9+8.7*(k-11.0); }
    return vec4f(-18.21-0.91*sin(k*3.6),z,3.66,6.7+2.51*cos(1.86*k));
}

fn quayFloor(xz: vec2f) -> f32 {
    var offset: vec2f = xz-vec2f(-2.11,3.42);
    var q: vec2f = vec2f(dot(offset,vec2f(0.773643,0.633622)),dot(offset,vec2f(-0.633622,0.773643)));
    var level: f32 = 0.0;
    if (q.x < -0.7 && q.x > -27.0) {
        for (var j: i32 = 0; j < 13; j++) {
            var shed: vec4f = wharfHouse(f32(j));
            var halfZ: f32 = 4.1;
            if (j < 6) { halfZ = 3.08; }
            var gap: vec2f = max(vec2f(0.0),abs(q-shed.xy)-vec2f(shed.z,halfZ));
            level = max(level,(1.1+shed.w)*(1.0-smoothstep(0.0,3.9,length(gap))));
        }
        var toe: f32 = min(length(xz-vec2f(-10.775,6.742)),length(xz-vec2f(-13.054,10.435)));
        level = max(level,3.95*(1.0-smoothstep(0.95,2.07,toe)));
    }
    if (abs(q.x) < 1.55) {
        var j: f32 = clamp(round((-q.y-6.58)/5.23),0.0,5.0);
        var s: f32 = clamp(round((q.y-9.12)/5.23),0.0,2.0);
        var lamp: f32 = min(abs(q.y+6.58+5.23*j),abs(q.y-9.12-5.23*s));
        level = max(level,3.52*(1.0-smoothstep(0.18,1.55,length(vec2f(q.x,lamp)))));
    }
    return level;
}

// The camera floats above the quay. Out in the crossing, leave room
// for the masts to uniforms.travel under the lens throughout their route.
fn camera() -> vec3f {
    var anchor: vec3f = authoredEye();
    if (!rigChanged()) { return anchor; }
    var p: vec3f = rigOrigin(anchor,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),11.0);
    var crawl: vec2f = p.xz-anchor.xz;
    var run: f32 = length(crawl);
    var reach: f32 = max(0.0,run-22.0);
    var offset: vec2f = crawl*((run-reach+reach/(1.0+reach*0.048))/max(0.000001,run));
    var berthPos: vec2f = anchor.xz+offset;
    // Ease around the near end of the truss and the first plane tree.
    berthPos.x += 2.58*(1.0-smoothstep(0.91,4.65,length(berthPos-vec2f(-10.54,12.49))));
    var above: f32 = max(p.y-anchor.y,0.0);
    var below: f32 = min(p.y-anchor.y,0.0);
    var pad: f32 = smoothstep(-0.15,0.56,dot(berthPos,vec2f(0.773643,0.633622))-0.967);
    var drop: f32 = max(0.058,anchor.y-mix(1.205,0.57,pad));
    var clearance: f32 = 2.61*smoothstep(6.0,13.0,berthPos.y)*(1.0-smoothstep(11.0,16.0,abs(berthPos.x)));
    var y: f32 = anchor.y+below/(1.0-below/drop)+above/sqrt(1.0+above*above/544.0);
    var ground: f32 = quayFloor(berthPos);
    var altitudeY: f32 = y+clearance*(1.0-smoothstep(0.0,4.1,above));
    return vec3f(berthPos.x,max(ground,altitudeY),berthPos.y);
}

fn portMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),11.0);
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var bank: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,length(moveBy)/1.7+max(tilt,bank)*1.82+abs(rigFov()-1.0));
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var t: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,uniforms.wave*(0.014*sin(3.0*t)+0.007*cos(7.0*t)));
    var yz: vec2f = turn(vec2f(film.y,0.879),-(0.109+0.012*uniforms.wave*cos(5.0*t)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.113*(uniforms.travel-0.5)-0.031);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Follow individual droplets through the sun shafts. Moving the lattice
// with the gust keeps the same droplet in view through the whole loop.
fn spindrift(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var flow: vec3f = vec3f(1.3*sin(t),0.56*cos(t*2.0),0.47*sin(t+0.19));
    var pos: vec3f = (eye-flow)/0.97;
    var cell: vec3f = floor(pos);
    var axis: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var stride: vec3f = vec3f(0.97)/max(abs(ray),vec3f(0.000001));
    var nextT: vec3f = (vec3f(0.5)+axis*(vec3f(0.5)-fract(pos)))*stride;
    var energy: f32 = 0.0;
    var span: f32 = min(16.0,depth);
    for (var j: i32 = 0; j<32; j++) {
        var key: vec2f = cell.xy+cell.z*vec2f(113.0,223.0);
        var id: f32 = hashCell(vec2i(key));
        var seed: vec3f = vec3f(id,hashCell(vec2i(key+vec2f(3.0,27.0))),hashCell(vec2i(key+vec2f(47.0,52.0))));
        var center: vec3f = cell+vec3f(0.5)+0.53*(seed-vec3f(0.5));
        center -= vec3f(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*31.0))*0.078;
        var delta: vec3f = center-pos;
        var along: f32 = dot(delta,ray);
        var dist: f32 = along*0.97;
        if (dist>0.25 && dist<span) {
            var r: f32 = length(delta-along*ray);
            if (r<0.148) {
                var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
                var rad: f32 = (0.0019+0.0031*id+0.44*blur+dist*0.00074)/0.97;
                var a: f32 = sq(r/rad);
                var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,span-dist);
                energy += (exp(-a)+0.058*exp(-0.14*a))*(1.0-smoothstep(0.092,0.148,r))*fade*shine/(1.0+blur*82.0);
            }
        }
        var hop: f32 = min(nextT.x,min(nextT.y,nextT.z));
        if (hop>=span) { break; }
        var advance: vec3f = step(nextT,vec3f(hop));
        cell += advance*axis;
        nextT += advance*stride;
    }
    return vec3f(2.63,1.89773,0.5982)*energy*0.47;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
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
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.53;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(2.63,1.89773,0.5982)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    var moved: f32 = portMotion();
    if (moved>0.0) { light = mix(light,spindrift(eye,ray,depth,t),moved); }
    return light*uniforms.motes*0.064;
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
    radiance += halo*0.05;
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
