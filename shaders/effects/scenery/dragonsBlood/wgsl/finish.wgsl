// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    spread: f32,
    wind: f32,
    veil: f32,
    resin: f32,
    sunset: f32,
    focus: f32,
    motes: f32,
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

fn groveSite(tree: f32) -> vec3f {
    if (tree==0.0) { return vec3f(-2.86,7.53,1.0); }
    if (tree==1.0) { return vec3f(2.76,15.51,0.77); }
    if (tree==2.0) { return vec3f(-5.16,18.2,0.73); }
    if (tree<9.0) {
        var rnd: f32 = hashCell(vec2i(vec2f(tree,55.0)));
        return vec3f(-12.7+2.74*(tree-3.0)+0.53*rnd,12.61+1.91*(tree-3.0)+1.9*rnd,0.31+0.28*rnd);
    }
    if (tree==9.0) { return vec3f(-9.71,0.93,0.86); }
    if (tree==10.0) { return vec3f(-4.62,-7.81,0.80); }
    if (tree==11.0) { return vec3f(1.03,-10.38,0.71); }
    if (tree==12.0) { return vec3f(-13.92,7.09,0.47); }
    if (tree==13.0) { return vec3f(-13.45,-4.85,0.55); }
    if (tree==14.0) { return vec3f(-10.5,-11.82,0.42); }
    if (tree==15.0) { return vec3f(-7.29,-12.28,0.42); }
    if (tree==16.0) { return vec3f(-13.69,-0.71,0.37); }
    return vec3f(1.6,-4.32,0.46);
}

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.11+1.28*(uniforms.travel-0.5),1.81+0.71*(uniforms.altitude-0.5)+0.057*sin(3.0*t),-0.33+1.72*(uniforms.approach-0.5)+0.27*sin(2.0*t));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var pos: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    // Keep a low travelling lens clear of the high bedding plane.
    var floorY: f32 = 1.13-0.057*pos.x;
    // Raise a crossing over the umbrella of branches. Read the same
    // sites used for the wood, including the smaller hillside trees.
    if (pos.x<8.0 && pos.x> -21.0 && pos.z<30.0 && pos.z> -19.0) {
        for (var i: i32 = 0; i<18; i++) {
            var site: vec3f = groveSite(f32(i));
            var r: f32 = length(pos.xz-site.xy)/site.z;
            var crown: f32 = 1.0-smoothstep(4.66,6.37,r);
            var canopy: f32 = 0.47-0.057*site.x+site.z*4.99;
            floorY = max(floorY,mix(1.13-0.057*pos.x,canopy,crown));
        }
    }
    var above: f32 = pos.y-floorY;
    if (above<0.23) { pos.y = floorY+0.23*exp((above-0.23)/0.23); }
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.32);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.896),-0.047+0.03*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.117*(uniforms.travel-0.5)+0.034);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Follow individual grains through the sun shafts. Moving the lattice
// with the gust keeps the same grain in view through the whole loop.
fn pollen(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var flow: vec3f = vec3f(1.56*sin(2.0*t),0.81*cos(t),0.58*cos(t+0.41));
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
    return vec3f(3.11,1.51,0.39)*energy;
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.56*sin(t*2.0+z),0.81*cos(t+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.53;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0019+0.0031*id+0.44*blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(3.11,1.51,0.39)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    var amount: f32 = 0.0;
    if (rigChanged()) {
        var yaw: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        amount = smoothstep(0.0,0.48,max(yaw,length(eye-authoredEye())));
        light = mix(light,pollen(eye,ray,depth,t),amount);
    }
    light *= 0.19;
    // A backlit seed has fine vanes around a dark moving husk.
    for (var i: i32 = 0; i<12; i++) {
        if (i>=4 && amount<=0.0) { break; }
        var k: f32 = f32(i);
        var z: f32 = 3.76+k*0.927+0.471*cos(t+k);
        var a: f32 = k*3.11;
        var stem: vec2f = vec2f(2.41+0.55*k+1.64*sin(t+a),1.74+0.44*cos(t*2.0+a));
        if (i>=4) {
            var offset: vec2f = turn(vec2f(stem.x-4.96,z-3.12),1.51+0.581*(k-4.0));
            stem.x = offset.x;
            z = offset.y;
        }
        var d: f32 = (z-eye.z)/rigDivide(ray.z);
        var q: vec2f = eye.xy+ray.xy*d-stem;
        if (amount>0.0) {
            var diff: vec3f = vec3f(stem,z)-eye;
            var range: f32 = dot(diff,ray);
            var residual: vec3f = ray*range-diff;
            var axis: vec3f = vec3f(0.0,1.0,0.0);
            if (abs(ray.y)>0.97) { axis = vec3f(0.0,0.0,-1.0); }
            var across: vec3f = normalize(cross(axis,ray));
            var seen: vec2f = vec2f(dot(residual,across),dot(residual,cross(ray,across)));
            q = mix(q,seen,amount);
            d = mix(d,range,amount);
        }
        if (d < 0.21 || d > depth) { continue; }
        if (length(q) > 0.18) { continue; }
        q = turn(q,0.44*sin(t*3.0+a)+0.19*k);
        var radius: f32 = length(q);
        var blur: f32 = 0.001*abs(d-4.7*uniforms.focus-1.41);
        var width: f32 = 0.0011+0.00057*d+blur;
        var radial: vec2f = q/max(0.0001,radius);
        var feather: f32 = noise2(7.14*radial+vec2f(k*11.0));
        var halo: f32 = exp(-403.0*sq(radius))*smoothstep(-0.021,0.061,q.y);
        var silk: f32 = halo*(0.051+0.76*smoothstep(0.48,0.88,feather));
        var glint: f32 = exp(-sq(radius/width));
        var fiber: f32 = exp(-sq((q.x-0.091*q.y)/width))*smoothstep(-0.12,-0.061,q.y)*smoothstep(0.0,0.021,-q.y);
        var presence: f32 = 1.0;
        if (i>=4) { presence = amount; }
        light += presence*vec3f(4.31,2.04,0.83)*(silk+glint+0.16*fiber)*smoothstep(0.0,0.39,depth-d);
    }
    return light*uniforms.motes;
}


// Opposing depth slopes cancel on a flat slope and accumulate in
// fissures, at fork joints and beneath overhanging roots.
fn obscurance(uv: vec2f, depth: f32) -> f32 {
    if (depth > 36.0) { return 1.0; }
    var sum: f32 = 0.0;
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var center: vec2i = vec2i(uv*vec2f(size));
    var r: f32 = clamp(0.118*min(uniforms.resolution.x*1.32,uniforms.resolution.y)/max(0.21,depth),2.0,22.0);
    var spoke: vec2f = vec2f(0.942,0.335);
    for (var j: i32 = 0; j<8; j++) {
        var pixels: f32 = 1.0+r*(0.089+0.11*f32(j));
        var span: vec2f = floor(spoke*pixels+vec2f(0.5));
        var shift: vec2i = vec2i(span);
        var a: f32 = textureLoad(worldTex,clamp(center-shift,vec2i(0),size-vec2i(1)),0).a;
        var b: f32 = textureLoad(worldTex,clamp(center+shift,vec2i(0),size-vec2i(1)),0).a;
        var delta: vec2f = vec2f(depth)-vec2f(a,b);
        var len: f32 = depth*length(span)/min(uniforms.resolution.x*1.32,uniforms.resolution.y);
        var slope: vec2f = delta*inverseSqrt(delta*delta+vec2f(1.31*len*len+0.000003));
        var weight: vec2f = vec2f(1.0)-smoothstep(vec2f(0.097),vec2f(0.49),abs(delta));
        var factor: f32 = slope.x*weight.x+slope.y*weight.y;
        sum += clamp(factor-0.11,0.0,1.71);
        spoke = vec2f(0.36236*spoke.x-0.93204*spoke.y,0.93204*spoke.x+0.36236*spoke.y);
    }
    return exp(-sum*0.12);
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb*obscurance(uv,sampleColor.a)+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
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
