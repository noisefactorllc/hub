// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stoneSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;
@group(0) @binding(3) var stoneTex: texture_2d<f32>;
@group(0) @binding(4) var woodTex: texture_2d<f32>;
@group(0) @binding(5) var binsTex: texture_2d<f32>;
@group(0) @binding(6) var crownTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tide() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn level() -> f32 { return -0.291+0.761*uniforms.fill+0.037*sin(2.0*tide()); }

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

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(9) var<uniform> alpha: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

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
    var t: f32 = tide();
    return vec3f(-2.465+0.876*(uniforms.travel-0.5)+0.171*cos(t),1.916+0.487*(uniforms.altitude-0.5),0.43+1.549*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var p: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    var along: f32 = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    var bank: f32 = smoothstep(2.88,4.08,abs(p.x));
    var quay: f32 = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    var corridor: f32 = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    var crest: f32 = smoothstep(2.97,3.91,abs(p.x))*corridor;
    var sill: f32 = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    var landing: f32 = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    var floorY: f32 = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    var grove: f32 = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var shift: f32 = length(camera()-authoredEye());
    var pivot: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,1.0,max(shift*0.87,pivot*1.37));
}

fn viewRay(uv: vec2f) -> vec3f {
    var narrow: f32 = 1.0-smoothstep(0.69,1.31,uniforms.resolution.x/uniforms.resolution.y);
    var screen: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    var yz: vec2f = turn(vec2f(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    var xz: vec2f = turn(vec2f(screen.x,yz.y),-0.216-0.059*narrow+0.091*(uniforms.travel-0.5));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn lantern(k: f32) -> vec3f {
    return vec3f(-3.913,4.105-0.387*k,5.918+2.177*k);
}
fn swing(k: f32) -> f32 { return 0.071*sin(tide()*3.0+k*2.73)+0.039*sin(5.0*tide()+k); }
fn flame(k: f32) -> f32 { return (0.961+0.041*sin(tide()*7.0+2.19*k)+0.037*sin(tide()*11.0+1.31*k))*(0.17+1.611*uniforms.lamps); }

// World-aligned sheets, each with its own wind phase and focus distance.
fn authoredScatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 5; k++) {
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
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= 1.0-smoothstep(3.47,4.46,p.y);
        fade *= 1.0-smoothstep(0.054,0.094,length(delta));
        light += vec3f(0.47,0.531,0.671)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes*(1.0-smoothstep(10.73,13.57,depth));
}

// Keep the gusts and shimmer of each spillway layer. The drifting cells
// carry particles with depth, so their glints stay round at grazing angles.
fn driftingMist(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var limit: f32 = min(depth,13.57);
    if (limit <= 0.25 || uniforms.motes <= 0.0) { return light; }
    var sense: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var slice: f32 = floor((eye.z-0.275)/2.45);
    var entry: f32 = 0.0;
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = slice*2.45+1.5;
        var finishT: f32 = limit;
        if (abs(ray.z)>0.0000001) {
            finishT = clamp((z+1.225*sense.z-eye.z)/ray.z,entry,limit);
        }
        var span: f32 = clamp(0.56+0.04*z,0.62,1.012);
        var wind: vec2f = vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z));
        var flow: vec2f = (eye.xy+entry*ray.xy-wind)/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var spacing: vec2f = vec2f(span)/max(abs(ray.xy),vec2f(0.0000001));
        var nextT: vec2f = vec2f(entry)+(vec2f(0.5)+sense.xy*(vec2f(0.5)-fract(flow)))*spacing;
        for (var j: i32 = 0; j < 34; j++) {
            var id: f32 = hashCell(vec2i(cell));
            var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
            var flutter: vec2f = vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
            var xy: vec2f = (cell-flow+vec2f(0.5)+(shift-vec2f(0.5))*0.65-flutter)*span;
            var dz: f32 = 1.96*(hashCell(vec2i(cell+vec2f(73.0,19.0)))-0.5)+0.09*cos(t+id*13.0);
            var rel: vec3f = vec3f(xy+entry*ray.xy,z+dz-eye.z);
            var dist: f32 = dot(rel,ray);
            var offset: vec3f = rel-ray*dist;
            var d2: f32 = dot(offset,offset);
            if (dist>0.25 && dist<limit && d2<sq(0.094*span)) {
                var y: f32 = eye.y+rel.y;
                var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
                var rad: f32 = 0.0027+0.004*id+blur+dist*0.00074;
                var r: f32 = d2/sq(rad);
                var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
                fade *= (1.0-smoothstep(3.47,4.46,y))*smoothstep(-0.12,0.08,y-level());
                fade *= (1.0-smoothstep(0.054,0.094,sqrt(d2)/span))*(1.0-smoothstep(10.73,13.57,dist));
                light += vec3f(0.47,0.531,0.671)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
            }
            var crossing: f32 = min(nextT.x,nextT.y);
            if (crossing>=finishT) { break; }
            var advance: vec2f = step(nextT,vec2f(crossing));
            cell += sense.xy*advance;
            nextT += spacing*advance;
        }
        if (finishT>=limit) { break; }
        entry = finishT;
        slice += sense.z;
    }
    return light*uniforms.motes;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var motion: f32 = vistaMotion();
    if (motion<=0.0) { return authoredScatter(eye,ray,depth,t); }
    var cloud: vec3f = driftingMist(eye,ray,depth,t);
    if (motion>=1.0) { return cloud; }
    return mix(authoredScatter(eye,ray,depth,t),cloud,motion);
}

fn stoneAt(texel: vec2f) -> vec4f {
    var p: vec2f = clamp(texel,vec2f(0.0),vec2f(766.999));
    var i: vec2i = vec2i(p);
    var f: vec2f = fract(p);
    var low: vec4f = mix(textureLoad(stoneTex,i,0),textureLoad(stoneTex,i+vec2i(1,0),0),f.x);
    var high: vec4f = mix(textureLoad(stoneTex,i+vec2i(0,1),0),textureLoad(stoneTex,i+vec2i(1,1),0),f.x);
    return mix(low,high,f.y);
}
fn mineral(q: vec2f) -> vec4f {
    return stoneAt(abs(fract(q*0.179)*2.0-vec2f(1.0))*767.0);
}

fn lampAt(j: f32) -> vec3f {
    var a: f32 = swing(j);
    return lantern(j)-vec3f(sin(a),cos(a),0.0)*0.379;
}
fn hue() -> vec3f { return vec3f(1.0,0.331,0.061); }
fn lit(p: vec3f, n: vec3f, ray: vec3f, albedo: vec3f, wet: f32, metal: f32) -> vec3f {
    var r: vec3f = reflect(ray,n);
    var rim: f32 = pow(sat(1.0+dot(n,ray)),3.0);
    var sky: vec3f = vec3f(0.255,0.396,0.682)*(0.591+0.311*n.y);
    var spec: vec3f = vec3f(0.011,0.023,0.041)*rim;
    var top: f32 = sat(dot(r,normalize(vec3f(-0.19,0.31,0.91))));
    var edge: f32 = smoothstep(0.031,0.531,r.y);
    spec += vec3f(0.071,0.147,0.271)*(0.19+0.59*metal+1.31*wet)*edge;
    spec += vec3f(0.219,0.371,0.731)*pow(top,51.0)*wet;
    var c: vec3f = albedo*sky+spec*(0.071+0.79*rim+0.37*wet);
    for (var k: i32 = 0; k<3; k++) {
        var j: f32 = f32(k);
        var l: vec3f = lampAt(j)-p;
        var s: f32 = max(dot(l,l),0.001);
        var key: vec3f = l*inverseSqrt(s);
        var shine: f32 = pow(sat(dot(r,key)),29.0+117.0*metal);
        var gold: vec3f = hue()*(1.71*flame(j)/(0.139+s+0.073*s*s));
        c += gold*(albedo*sat(dot(key,n))+vec3f(shine*(0.391+1.31*wet+0.19*metal)));
    }
    var street: vec3f = vec3f(-4.29,2.45,2.67)-p;
    var invD: f32 = 1.0/(0.48+dot(street,street));
    var soft: vec3f = hue()*uniforms.lamps*invD;
    c += soft*(albedo*(0.45+1.21*sat(dot(n,normalize(street))))+vec3f(0.071*rim));
    var slit: vec3f = vec3f(1.041,2.841,11.69)-p;
    c += hue()*(0.317*wet+0.41*metal)*pow(sat(dot(r,normalize(slit))),23.0)*bell(slit.x*0.77);
    return c;
}

fn mooring() -> vec3f { return vec3f(-3.428,0.819,3.965); }

fn davit(p: vec3f) -> f32 {
    var r: f32 = length(p.xz);
    var shaft: f32 = max(r-0.217,abs(p.y-0.331)-0.337);
    var collar: f32 = length(vec2f(r-0.211,p.y-0.639))-0.091;
    var cap: f32 = max(r-0.237,abs(p.y-0.619)-0.107);
    var foot: f32 = max(r-0.291,abs(p.y-0.071)-0.051);
    var plinth: f32 = max(max(abs(p.x),abs(p.z))-0.319,abs(p.y-0.024)-0.051);
    return min(min(shaft,collar),min(cap,min(foot,plinth)))-0.009;
}
fn moorAt(ray: vec3f, hit: vec4f) -> vec4f {
    var post: vec3f = mooring();
    var origin: vec3f = camera()-post;
    var rel: vec3f = origin-vec3f(0.0,0.361,0.0);
    var mid: f32 = -dot(rel,ray);
    var m: vec3f = rel+ray*mid;
    if (dot(m,m)>0.431 || mid+0.66<=0.0001 || mid-0.66>hit.w) { return hit; }
    var d: f32 = max(0.0001,mid-0.66);
    for (var j: i32 = 0; j<19; j++) {
        if (d>=hit.w || d>mid+0.66) { break; }
        var pos: vec3f = origin+ray*d;
        var h: f32 = abs(davit(pos));
        if (h<0.0011) {
            var e: vec3f = vec3f(0.003,0.0,0.0);
            var n: vec3f = normalize(vec3f(davit(pos+e)-davit(pos-e),davit(pos+e.yxz)-davit(pos-e.yxz),davit(pos+e.zyx)-davit(pos-e.zyx))+vec3f(0.000001));
            var s: vec4f = mineral(pos.xy*2.43+pos.zy);
            var corrosion: f32 = smoothstep(0.47,0.71,0.671*s.x+0.331*s.w+0.131*s.y);
            var albedo: vec3f = mix(vec3f(0.011,0.016,0.023),vec3f(0.289,0.116,0.041),corrosion);
            var rain: vec4f = mineral(pos.zy*3.619+pos.xz*13.1);
            n = normalize(n+0.277*(s.xyz-vec3f(0.5))+0.158*(rain.xyz-vec3f(0.5)));
            var c: vec3f = lit(pos+post,n,ray,albedo,1.0,1.0);
            var specular: f32 = pow(sat(dot(reflect(ray,n),normalize(vec3f(-0.23,0.31,1.0)))),117.0);
            var dew: f32 = smoothstep(0.699,0.831,rain.x+0.14*s.z)*smoothstep(0.477,0.811,rain.w);
            var oxide: f32 = smoothstep(0.417,0.62,s.x+0.231*rain.y)*dew;
            c *= (0.361+0.33*smoothstep(0.0,0.37,abs(pos.y-0.291)))*(1.0-0.71*sat(n.y));
            c += vec3f(0.161,0.279,0.51)*specular+vec3f(0.16,0.32,0.73)*dew;
            var opening: f32 = smoothstep(0.116,0.241,pos.y);
            var iron: vec3f = vec3f(0.016,0.019,0.027)*(0.273+0.771*rain.y);
            c = mix(iron,c,opening);
            c += hue()*oxide*uniforms.lamps*(0.47+opening*(0.37+1.47*sat(n.y)));
            return vec4f(c,d);
        }
        d += h;
    }
    return hit;
}

// Branches and spray are binned in camera space. Return the winning
// surface vectors to world space for lighting and twist along the rope.
fn woodVector(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return vec3f(dot(p,rigFrame(vec3f(1.0,0.0,0.0))),
                dot(p,rigFrame(vec3f(0.0,1.0,0.0))),
                dot(p,rigFrame(vec3f(0.0,0.0,1.0))));
}

fn canopy(worldRay: vec3f, bg: vec4f) -> vec4f {
    var ray: vec3f = rigFrame(worldRay);
    if (ray.z <= 0.0) { return bg; }
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(ray.z));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(28.0,23.0))),vec2i(0),vec2i(55,45));
    var nearest: f32 = bg.a;
    var normal: vec3f = vec3f(0.0,1.0,0.0);
    var point: vec3f = vec3f(0.0);
    var tangent: vec3f = vec3f(0.0);
    var leaf: f32 = 0.0;
    var kind: i32 = -1;
    var groups: vec4f = textureLoad(crownTex,cell,0);
    var activeGroups: u32 = u32(groups.x);
    var fineGroups: u32 = u32(groups.y);
    for (var turnId: i32 = 0; turnId < 31; turnId++) {
        var i: i32 = 0;
        if (activeGroups != 0u) {
            i = i32(bitcast<u32>(f32(activeGroups & (~activeGroups+1u)))>>23u)-127;
            activeGroups = activeGroups & (activeGroups-1u);
        } else if (fineGroups != 0u) {
            i = 27+i32(bitcast<u32>(f32(fineGroups & (~fineGroups+1u)))>>23u)-127;
            fineGroups = fineGroups & (fineGroups-1u);
        } else { break; }
        var kindId: i32 = i;
        if (kindId >= 27) { kindId -= 22; }
        var words: vec4f = textureLoad(binsTex,cell+vec2i(56*i,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(woodTex,vec2i(k,2*i),0);
                var b: vec4f = textureLoad(woodTex,vec2i(k,2*i+1),0);
                var tip: f32 = b.w;

                var axis: vec3f = b.xyz-a.xyz;
                var proj: vec3f = axis-ray*dot(ray,axis);
                var s: f32 = sat(-dot(proj,a.xyz)/max(0.000001,dot(proj,proj)));
                var c: vec3f = a.xyz+s*axis;
                var d: f32 = dot(ray,c);
                var w: f32 = mix(a.w,tip,s);
                var delta: vec3f = ray*d-c;
                var h: f32 = w*w-dot(delta,delta);
                if (h>0.0 && d-w < nearest && d+w > 0.0001) {
                    var hit: f32 = d-sqrt(h);
                    if (hit<=0.0001) { hit = d+sqrt(h); }
                    if (hit>0.0001 && hit<nearest) {
                        var p: vec3f = camera()+worldRay*hit;
                        if ((kindId>=13 && (k%4)!=0) || (i>=5 && i<13 && k%3==0)) {
                            var detail: vec4f = mineral((p.xy+p.z*vec2f(0.531,-0.271))*4.91);
                            if (h<0.981*w*w && detail.y+0.36*detail.w<0.653+0.148*(1.0-h/(w*w))) { continue; }
                        }
                        nearest = hit;
                        normal = normalize(ray*hit-c);
                        point = p;
                        tangent = normalize(axis);
                        leaf = s;
                        kind = 0;
                        if (i>=3) { kind = 1; }
                        if (kindId>=5) { kind = 2; }
                        if (i>=5 && i<13 && k%3==0) { kind = 3; }
                        if (kindId>=13) { kind = 4; }
                    }
                }
            }
        }
    }
    if (kind<0) { return bg; }
    normal = woodVector(normal);
    tangent = woodVector(tangent);
    var s: vec4f = mineral(point.xy*7.31+point.zx);
    var baseColor: vec3f = vec3f(0.719,0.416,0.182);
    var iron: f32 = 0.0;
    if (kind==1) { baseColor = vec3f(0.047,0.031,0.027); iron = 1.0; }
    if (kind==2) { baseColor = vec3f(0.348,0.249,0.052); }
    if (kind==3) { baseColor = mix(vec3f(0.207,0.164,0.042),vec3f(0.411,0.089,0.146),smoothstep(0.281,0.76,leaf)); }
    if (kind==4) { return vec4f(vec3f(0.007,0.011,0.023)*(s.x+0.471*normal.y+0.391),nearest); }
    var light: vec3f = lit(point,normal,worldRay,baseColor,0.27+0.41*iron,iron);
    if (kind==3) { light += vec3f(0.422,0.097,0.176)*sq(s.y)*smoothstep(0.311,0.69,s.x); }
    if (kind==2) { light += hue()*0.093*s.y*leaf; }
    if (kind==0) { light += hue()*uniforms.lamps*0.108*sq(s.z+0.47*max(0.0,normal.y)); }
    var twine: f32 = 0.71+0.31*sin(516.71*dot(point,tangent));
    if (kind!=0) { twine = 0.871; }
    return vec4f(light*twine*(0.49+0.91*s.w),nearest);
}

fn sprayAt(worldRay: vec3f, depth: f32) -> vec3f {
    var ray: vec3f = rigFrame(worldRay);
    if (ray.z<=0.00001) { return vec3f(0.0); }
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(ray.z));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(28.0,23.0))),vec2i(0),vec2i(55,45));
    var sum: f32 = 0.0;
    var groups: u32 = u32(textureLoad(crownTex,cell,0).z);
    for (var turnId: i32 = 0; turnId < 9; turnId++) {
        if (groups == 0u) { break; }
        var i: i32 = 18+i32(bitcast<u32>(f32(groups & (~groups+1u)))>>23u)-127;
        groups = groups & (groups-1u);
        var words: vec4f = textureLoad(binsTex,cell+vec2i(56*i,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits==0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(woodTex,vec2i(k,2*i),0);
                var d: f32 = dot(a.xyz,ray);
                if (d<=0.0001 || d>=depth || a.w<=0.0001) { continue; }
                var delta: vec3f = ray*d-a.xyz;
                var f: f32 = dot(delta,delta)/sq(a.w);
                if (f<1.0) { sum += sq(1.0-f); }
            }
        }
    }
    return vec3f(0.41,0.681,1.11)*(1.0-exp(-sum*0.831));
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var ray: vec3f = viewRay(uv);
    // Compare opposing samples so a flat sloping wall cannot shadow
    // itself. Reject unrelated depths across the silhouette.
    if (sampleColor.a < 18.0) {
        var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
        var motion: f32 = vistaMotion();
        var margin: vec2f = vec2f(min(pixel,hi-pixel));
        var shade: f32 = 0.0;
        for (var i: i32 = 0; i < 5; i++) {
            var a: f32 = f32(i)*2.39996;
            var span: vec2f = vec2f(cos(a),sin(a))*(2.7+f32(i)*2.3)*(uniforms.resolution.y/720.0);
            var offset: vec2i = vec2i(round(span));
            var first: f32 = textureLoad(worldTex,clamp(pixel+offset,vec2i(0),hi),0).a;
            var second: f32 = textureLoad(worldTex,clamp(pixel-offset,vec2i(0),hi),0).a;
            var over: vec2f = abs(span)-margin;
            var paired: f32 = 1.0-motion*smoothstep(0.0,1.0,max(over.x,over.y));
            var v: f32 = 2.0*sampleColor.a-first-second;
            var gap: f32 = max(abs(sampleColor.a-first),abs(sampleColor.a-second));
            shade += paired*smoothstep(0.004,0.061,v)*(1.0-smoothstep(0.16,0.463,gap));
        }
        shade *= 1.0-motion*smoothstep(13.5,18.0,sampleColor.a);
        sampleColor = vec4f(sampleColor.rgb*(1.0-0.061*shade),sampleColor.a);
    }
    sampleColor = canopy(ray,moorAt(ray,sampleColor));
    var radiance: vec3f = sampleColor.rgb+sprayAt(ray,sampleColor.a)+scatter(camera(),ray,sampleColor.a,6.28318530718*fract(uniforms.time));
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance*vec3f(1.106,1.076,1.088))+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
