// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var plateTex: texture_2d<f32>;
@group(0) @binding(2) var bankTex: texture_2d<f32>;
@group(0) @binding(3) var waveTex: texture_2d<f32>;
@group(0) @binding(4) var fluxTex: texture_2d<f32>;
@group(0) @binding(5) var dayTex: texture_2d<f32>;
@group(0) @binding(6) var summitTex: texture_2d<f32>;
@group(0) @binding(7) var crownTex: texture_2d<f32>;
@group(0) @binding(8) var probeTex: texture_2d<f32>;
@group(0) @binding(9) var silverTex: texture_2d<f32>;
@group(0) @binding(10) var rimTex: texture_2d<f32>;
@group(0) @binding(11) var cellTex: texture_2d<f32>;
@group(0) @binding(12) var crestTex: texture_2d<f32>;

@group(0) @binding(13) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(14) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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
    for (var i: i32 = 0; i < 4; i++) {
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sunSlope() -> vec2f { return vec2f(0.419,0.604); }
fn airSun() -> vec3f { return normalize(vec3f(sunSlope().x,1.0,sunSlope().y)); }
fn underwaterSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75019); }
fn camera() -> vec3f {
    var t: f32 = tau();
    return vec3f((uniforms.drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(uniforms.altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
}

fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.257);
    if (moved) { p *= rigFov(); }
    var axis: vec3f = normalize(fwd*0.859+p.x*right+p.y*up);
    if (!moved) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
fn aperture(p: vec2f) -> f32 {
    var v: vec2f = (p-vec2f(0.391,3.271))*vec2f(0.893,0.899);
    var u: f32 = v.x/max(0.00001,abs(v.x)+abs(v.y));
    var j: f32 = 1024.0*(1.0+u);
    if (v.y<0.0) { j = 1024.0*(3.0-u); }
    var span: vec2f = textureLoad(rimTex,vec2i(i32(j)%4096,0),0).xy;
    return mix(span.x,span.y,fract(j))-length(v);
}
// Stereographic chart for the roof and the entire wraparound wall.
// Continue the chart below the waterline to eliminate a longitude seam.
fn shellCoord(p: vec3f) -> vec3f {
    return (p-vec3f(0.0,1.391,1.401))/vec3f(11.91,5.861,12.171);
}
fn chart(q: vec3f) -> vec2f {
    return vec2f(0.5)+q.xz*(0.337/max(0.101,length(q)+q.y));
}
fn chartPoint(uv: vec2f) -> vec3f {
    var s: vec2f = (uv-vec2f(0.5))/0.337;
    var r: f32 = dot(s,s);
    return vec3f(0.0,1.391,1.401)+vec3f(11.91,5.861,12.171)*vec3f(2.0*s.x,1.0-r,2.0*s.y)/(1.0+r);
}
fn plateAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(plateTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(plateTex,i,0),textureLoad(plateTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(plateTex,i+vec2i(0,1),0),textureLoad(plateTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn bankAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(bankTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(bankTex,i,0),textureLoad(bankTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(bankTex,i+vec2i(0,1),0),textureLoad(bankTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn dayAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(dayTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(dayTex,i,0),textureLoad(dayTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(dayTex,i+vec2i(0,1),0),textureLoad(dayTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn windowUV(p: vec2f) -> vec2f {
    return (p-vec2f(0.391,3.271))*(46.0/512.0)+vec2f(0.5);
}
fn daylight(p: vec3f) -> vec4f {
    return dayAt(windowUV(p.xz+sunSlope()*(6.631-p.y)));
}
fn sunlightAt(p: vec3f) -> f32 {
    return daylight(p).w;
}
fn waveLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(waveTex,a,0),textureLoad(waveTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(waveTex,a+vec2i(0,1),0),textureLoad(waveTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(3.0,4.5))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(3.0,4.5))*vec2f(192.0,288.0)+vec2f(1.0))/vec2f(194.0,290.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(0.961,2.392,depth));
}


fn rock(p: vec3f) -> vec4f {
    var q: vec3f = shellCoord(p);
    return plateAt(chart(q));
}
fn cellZ(p: vec2f, offsetY: i32) -> f32 {
    var ij: vec2i = vec2i(floor(p))+vec2i(0,offsetY);
    var corners: vec4f = textureLoad(cellTex,ij,0);
    var f: vec2f = fract(p);
    return mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
}
fn shellZ(uv: vec2f) -> f32 {
    var p: vec2f = clamp(uv*768.0-vec2f(0.5),vec2f(0.0),vec2f(766.999));
    return cellZ(p,0);
}
fn vault(p: vec3f) -> f32 {
    var q: vec3f = shellCoord(p);
    var shell: f32 = 5.861*(1.0-length(vec3f(q.x,max(q.y,0.0),q.z)));
    // The rear wall recedes into a sheltered chamber behind the camera.
    shell += 1.021*smoothstep(6.431,8.019,-p.z);
    var trace: f32 = shell-shellZ(chart(q));
    if (p.y>3.611 && dot(p.xz,p.xz)<88.0) {
        var hole: f32 = aperture(p.xz);
        var chip: f32 = 0.143*(noise2(p.xz*2.71+vec2f(p.y*1.371))-0.5);
        hole += chip+0.142*(p.y-6.271);
        var edge: f32 = min(hole,p.y-3.67);
        trace = -smin(-trace,-edge,0.291);
    }
    return trace;
}
fn groundUV(p: vec2f) -> vec2f {
    return (p*27.0+vec2f(320.0,216.0))/vec2f(640.0,576.0);
}
fn floorHeight(p: vec2f) -> f32 {
    return cellZ(clamp(p*27.0+vec2f(319.5,215.5),vec2f(0.0),vec2f(638.999,574.999)),768);
}
fn findBank(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (eye.y>1.171 && ray.y>=0.0) { return limit; }
    var start: vec2f = eye.xz*27.0+vec2f(319.5,215.5);
    var slope: vec2f = ray.xz*27.0;
    var vel: vec2f = mix(vec2f(-1.0),vec2f(1.0),step(vec2f(0.0),slope))*max(vec2f(0.00001),abs(slope));
    var inv: vec2f = vec2f(1.0)/vel;
    var side: vec2f = step(vec2f(0.0),slope);
    var a: vec2f = (vec2f(0.0)-start)*inv;
    var b: vec2f = (vec2f(638.99,574.99)-start)*inv;
    var nearD: f32 = max(0.0,max(min(a.x,b.x),min(a.y,b.y)));
    var farD: f32 = min(limit,min(max(a.x,b.x),max(a.y,b.y)));
    var d: f32 = nearD;
    if (eye.y>1.171) { d = max(d,(1.171-eye.y)/ray.y); }
    for (var j: i32 = 0; j<118; j++) {
        if (d>=farD) { break; }
        var point: vec2f = clamp(start+vel*d+(side-vec2f(0.5))*0.00018,vec2f(0.0),vec2f(638.99,574.99));
        var h: f32 = eye.y+ray.y*d;
        var top: f32 = 0.0;
        var end: f32 = d;
        for (var level: i32 = 0; level<2; level++) {
            var size: f32 = 16.0-12.0*f32(level);
            var tile: vec2f = floor(point/size);
            var next: vec2f = ((tile+side)*size-start)*inv;
            end = min(min(next.x,next.y),farD);
            if (level==0) {
                top = textureLoad(crownTex,vec2i(tile),0).x;
            } else {
                top = textureLoad(summitTex,vec2i(tile),0).x;
            }
            if (min(h,eye.y+ray.y*end)>top) { break; }
        }
        if (min(h,eye.y+ray.y*end)>top) { d = end+0.000001; continue; }
        var tile: vec2f = floor(point);
        var next: vec2f = ((tile+side)-start)*inv;
        end = min(min(next.x,next.y),farD);
        var ij: vec2i = vec2i(tile);
        var z: vec4f = textureLoad(cellTex,ij+vec2i(0,768),0);
        // Along a ray the interpolated height in one texel is quadratic.
        var f: vec2f = clamp(start+vel*d-tile,vec2f(0.0),vec2f(1.0));
        var delta: vec2f = vel*(end-d);
        var gradient: vec2f = vec2f(z.y-z.x,z.z-z.x);
        var curve: f32 = z.x+z.w-z.y-z.z;
        var c0: f32 = h-z.x-dot(gradient,f)-curve*f.x*f.y;
        if (c0<=0.0) { return d; }
        var b0: f32 = ray.y*(end-d)-dot(gradient,delta)-curve*dot(f.yx,delta);
        var a0: f32 = -curve*delta.x*delta.y;
        var disc: f32 = b0*b0-4.0*a0*c0;
        if (disc>=0.0) {
            var den: f32 = sqrt(disc)-b0;
            if (den>=2.0*c0) { return d+(end-d)*2.0*c0/den; }
        }
        d = end+0.000001;
    }
    return limit;
}
fn scanVault(eye: vec3f, ray: vec3f, first: f32, limit: f32) -> f32 {
    var roof: f32 = (7.951-eye.y)/max(0.00001,ray.y);
    if (eye.y>=7.951) {
        roof = 0.0;
        if (ray.y<0.0) { roof = limit+1.0; }
    }
    var d: f32 = min(first,roof);
    var last: f32 = d;
    var o: vec3f = shellCoord(eye);
    var v: vec3f = ray/vec3f(11.91,5.861,12.171);
    var vv: f32 = dot(v,v);
    var mid: f32 = -dot(o,v)/vv;
    var closest: vec3f = o+mid*v;
    var span: f32 = sqrt(max(0.0,(0.449411-dot(closest,closest))/vv));
    var enter: f32 = mid-span;
    var leave: f32 = mid+span;
    for (var i: i32 = 0; i<405; i++) {
        // No relief can enter this inscribed ellipsoid.
        if (d>enter && d<leave) { d = leave; }
        var p: vec3f = eye+ray*d;
        if (d>=limit) { return limit; }
        var gap: f32 = vault(p);
        if (gap<0.0013) {
            for (var k: i32 = 0; k<6; k++) {
                var at: f32 = 0.5*(last+d);
                if (vault(eye+at*ray)>0.0) { last = at; } else { d = at; }
            }
            return d;
        }
        if (d>=roof) { return limit; }
        last = d;
        var stepLen: f32 = max(0.0171,mix(0.201,0.691,smoothstep(0.791,2.471,gap))*gap);
        if (p.y>4.57 && gap<1.191) { stepLen = max(0.0031,mix(0.171,0.133,smoothstep(0.16,0.4,gap))*gap); }
        d = min(d+stepLen,roof);
    }
    // A grazing ray may run along a ledge before fully crossing it.
    // Only rays that cleared the roof above can expose open sky.
    return min(limit,d);
}
fn findVault(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    return scanVault(eye,ray,0.0,limit);
}
fn karst(p: vec3f, ray: vec3f, d: f32, low: bool, mirror: bool) -> vec3f {
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var e: vec3f = vec3f(0.031,0.0,0.0);
    var ao: f32 = 1.0;
    var deposit: f32 = 0.0;
    var moss: f32 = 0.0;
    var crust: f32 = 0.0;
    if (low) {
        var h: vec4f = bankAt(groundUV(p.xz));
        n = normalize(vec3f(floorHeight(p.xz-e.xz)-floorHeight(p.xz+e.xz),0.062,floorHeight(p.xz-e.zx)-floorHeight(p.xz+e.zx)));
        ao = sat(0.689+0.39*h.y-0.3*h.w);
        deposit = 0.73*h.z;
        moss = h.z;
        crust = 0.587+0.811*h.y;
    } else {
        var layer: vec4f = rock(p);
        var slope: vec3f = vec3f(vault(p+e)-vault(p-e),vault(p+e.yxz)-vault(p-e.yxz),vault(p+e.yzx)-vault(p-e.yzx));
        n = normalize(slope+vec3f(0.0,-0.00001,0.0));
        var a: f32 = vault(p+0.187*n);
        var b: f32 = vault(p+0.671*n);
        ao = sat(0.211+1.97*a+0.731*b);
        deposit = layer.y;
        moss = layer.w;
        crust = layer.z;
    }
    var q: vec2f = p.xz+vec2f(0.791,-1.17)*p.y;
    var bedding: f32 = noise2(vec2f(q.x*2.611,p.y*9.371+0.29*q.y));
    var grains: f32 = noise2(q*27.9+vec2f(p.y*21.91));
    var pits: f32 = noise2(q*53.31+vec2f(grains*0.361));
    var fissure: f32 = noise2(vec2f(q.x*2.7+q.y*5.891,p.y*1.187));
    var grain: f32 = 0.67+0.57*grains;
    if (!mirror) {
        var crack: f32 = abs(noise2(q*5.31+vec2f(0.29*grains))-0.49);
        var f: f32 = 1.0-smoothstep(0.001,0.103,crack);
        grain *= (1.0-0.581*f)*(0.67+0.67*pits);
        var abrasion: vec3f = vec3f(grains,noise2(p.yz*21.1+vec2f(fissure)),noise2(p.xy*31.71))-vec3f(0.5);
        n = normalize(n+0.41*abrasion);
    }
    var sun: vec3f = airSun();
    var face: vec3f = normalize(vec3f(0.391,6.63,3.271)-p+vec3f(0.0001));
    var key: f32 = sat(dot(n,face));
    var direct: f32 = sunlightAt(p)*sat(dot(n,sun));
    var wet: f32 = 1.0-smoothstep(-0.09,0.49,p.y+0.191*grains);
    var lime: f32 = sat(0.69*crust+0.291*bedding+0.31*fissure+0.39*deposit-0.211);
    var base: vec3f = mix(vec3f(0.079,0.059,0.033),vec3f(0.631,0.519,0.411),lime);
    var green: f32 = sat(0.91*uniforms.foliage+0.79*moss+0.271*grain+0.39*n.y-0.691*wet);
    var lichen: f32 = smoothstep(0.857,1.131,0.59*moss+0.17*bedding+0.411*green+0.21*fissure+0.201*grains);
    base = mix(base,vec3f(0.097,0.167,0.011)*(0.37+0.87*pits),lichen*green);
    base *= (1.0-0.53*wet)*grain;
    var indirect: vec3f = vec3f(0.041,0.041,0.037)+vec3f(0.493,0.477,0.417)*key*(0.47+0.63*uniforms.sunbeam);
    var edge: f32 = bell(p.y*0.73);
    var pool: f32 = edge*(0.53-0.41*n.y);
    indirect += vec3f(0.069,0.137,0.117)*pool;
    var wash: f32 = bell(0.671*(p.x+4.19))*bell(0.217*(p.z+0.13));
    wash += 0.67*bell(0.731*(p.x-3.391))*bell(0.471*(p.z-2.19));
    indirect += vec3f(0.271,0.257,0.181)*wash*(0.17+0.83*key);
    var overhead: f32 = smoothstep(2.17,5.41,p.y);
    var west: f32 = bell((p.x+4.431)*0.217);
    var gleam: f32 = bell((p.z+0.31)*0.291)*west;
    var wrap: f32 = 0.331+0.739*sat(dot(n,normalize(vec3f(0.31,0.711,-0.47))));
    indirect += vec3f(0.221,0.187,0.107)*overhead*west*wrap;
    indirect += vec3f(0.241,0.259,0.171)*(1.0-overhead)*(0.21+0.79*wrap);
    var ledge: f32 = (0.43+1.31*uniforms.sunbeam)*gleam*wrap*sat(n.y+0.437);
    indirect += vec3f(0.469,0.381,0.217)*ledge;
    var c: vec3f = base*indirect*ao*ao;
    c += base*vec3f(2.11,1.98,1.413)*direct*(0.471+2.71*uniforms.sunbeam);
    var sheen: f32 = pow(sat(dot(n,normalize(face-ray+vec3f(0.0001)))),13.0);
    c += vec3f(0.081,0.151,0.181)*sheen*ao*(0.137+0.731*wet+0.43*deposit);
    return c;
}

fn silverAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(silverTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(silverTex,i,0),textureLoad(silverTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(silverTex,i+vec2i(0,1),0),textureLoad(silverTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
// Transport the reflected film with the rig. Use the same axes for
// projecting a wave reflection and for tracing the atlas texels.
fn reflectAxis(v: vec3f) -> vec3f {
    return rigDirection(v,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0))*vec3f(1.0,-1.0,1.0);
}
fn mirrorZ() -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    return normalize(mix(vec3f(0.0,0.0,1.0),fwd,viewShift));
}
fn mirrorBounds(bx: vec3f, by: vec3f, bz: vec3f) -> vec3f {
    var f: f32 = rigFov();
    var a: vec2f = uniforms.resolution*f/(1.718*min(uniforms.resolution.y,1.257*uniforms.resolution.x));
    var r: f32 = sqrt(1.0+a.x*a.x);
    var expand: f32 = a.x+0.2*(r*r*(sqrt(max(0.0,1.0-by.y*by.y))+0.1)+a.y*r);
    var wide: f32 = 1.62*f+viewShift*max(0.0,expand-1.62*f);
    var low: f32 = -(a.y+0.2*sqrt((1.0+a.y*a.y)*(1.0+dot(a,a))));
    var k: f32 = abs(bx.y)*wide+bz.y;
    var y0: f32 = 0.0;
    if (k+by.y*low>=0.0) { y0 = low; }
    else if (by.y>0.0) { y0 = min(0.0,-k/by.y); }
    var y1: f32 = 0.994*f;
    if (uniforms.resolution.x*16.0<uniforms.resolution.y*9.0) { y1 += viewShift*max(0.0,-low-y1); }
    return vec3f(wide,0.013+y0,y1);
}
fn mirrorCoord(axis: vec3f, bx: vec3f, by: vec3f, bz: vec3f, bounds: vec3f) -> vec2f {
    var q: vec2f = vec2f(dot(axis,bx),dot(axis,by))/max(0.1,dot(axis,bz));
    return vec2f(0.5+0.5*q.x/bounds.x,(q.y-bounds.y)/(bounds.z-bounds.y));
}
fn mirrorAt(p: vec3f, bounce: vec3f) -> vec3f {
    var eye: vec3f = station()*vec3f(1.0,-1.0,1.0);
    if (moved) { eye.y = min(-0.05,eye.y); }
    var toPoint: vec3f = p-eye;
    var axis: vec3f = toPoint+max(1.0,14.271-length(toPoint))*bounce;
    var uv: vec2f = axis.xy/max(0.1,axis.z);
    var lookup: vec2f = vec2f(0.5+uv.x/3.24,(uv.y-0.013)/0.981);
    var bx: vec3f = vec3f(0.0);
    var by: vec3f = vec3f(0.0);
    var bz: vec3f = vec3f(0.0);
    var bounds: vec3f = vec3f(0.0);
    if (moved) {
        var z: vec3f = mirrorZ();
        var x: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),z));
        bx = reflectAxis(x);
        by = reflectAxis(-cross(z,x));
        bz = reflectAxis(z);
        bounds = mirrorBounds(bx,by,bz);
        lookup = mirrorCoord(axis,bx,by,bz,bounds);
    }
    var estimate: vec4f = silverAt(lookup);
    axis = toPoint+max(0.0,estimate.w-length(toPoint))*bounce;
    uv = axis.xy/max(0.1,axis.z);
    var refined: vec2f = vec2f(0.5+uv.x/3.24,(uv.y-0.013)/0.981);
    if (moved) { refined = mirrorCoord(axis,bx,by,bz,bounds); }
    return mix(estimate.rgb,silverAt(refined).rgb,smoothstep(0.13,1.571,estimate.w));
}
fn envelope(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(probeTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = textureLoad(probeTex,i,0);
    var b: vec4f = textureLoad(probeTex,i+vec2i(1,0),0);
    var c: vec4f = textureLoad(probeTex,i+vec2i(0,1),0);
    var e: vec4f = textureLoad(probeTex,i+vec2i(1),0);
    var mean: vec4f = mix(mix(a,b,f.x),mix(c,e,f.x),f.y);
    var lo: f32 = min(min(a.x,b.x),min(c.x,e.x));
    var hi: f32 = max(max(a.x,b.x),max(c.x,e.x));
    if (lo<0.0) {
        mean.x = -min(min(abs(a.x),abs(b.x)),min(abs(c.x),abs(e.x)));
    } else if (hi-lo>0.219) { mean.x = -lo; }
    return mean;
}
// Four heights of the interpolated wave cell in one fetch.
fn waterHeight(p: vec2f) -> f32 {
    var q: vec2f = fract(p/vec2f(3.0,4.5))*vec2f(384.0,576.0)+vec2f(0.5);
    var h: vec4f = textureLoad(crestTex,vec2i(floor(q)),0);
    var f: vec2f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
// Solve for the first crest crossing. The differential of this same
// wave is used for mirror rays and for the refracted light footprints.
fn poolDistance(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y> -0.023) { return 36.0; }
    var d: f32 = max(0.0,(eye.y-0.026)/(-ray.y));
    var end: f32 = min(33.0,(eye.y+0.026)/(-ray.y));
    if (d>end) { return 36.0; }
    var b: f32 = d;
    var crossed: bool = false;
    var stepSize: f32 = (end-d)*0.0625;
    for (var j: i32 = 0; j<16; j++) {
        b += stepSize;
        var p: vec3f = eye+ray*b;
        if (p.y<waterHeight(p.xz)) { crossed = true; break; }
        d = b;
    }
    if (!crossed) { return 36.0; }
    for (var j: i32 = 0; j<5; j++) {
        var m: f32 = (b+d)*0.5;
        var p: vec3f = eye+ray*m;
        if (p.y>waterHeight(p.xz)) { d = m; } else { b = m; }
    }
    return (b+d)*0.5;
}
fn poolNormal(p: vec2f) -> vec3f {
    var w: vec3f = waveAt(p).xyz;
    var cap: vec2f = waveAt(2.77*p+vec2f(0.613,1.183)).yz;
    var d: vec2f = p-vec2f(-0.671,0.319);
    var dist: f32 = length(d);
    var ring: f32 = sin(26.71*dist-4.0*tau())*exp(-1.13*dist)*0.061*uniforms.ripples;
    var slant: vec2f = w.yz+0.37*cap+ring*d/max(0.001,dist);
    return normalize(vec3f(-slant.x,1.0,-slant.y));
}
fn poolLight(p: vec3f, ray: vec3f, n: vec3f) -> vec3f {
    var r: vec3f = refract(ray,n,0.75019);
    var d: f32 = findBank(p,r,9.37);
    var bed: vec3f = p+d*r;
    var strata: vec4f = bankAt(groundUV(bed.xz));
    var sun: vec3f = underwaterSun();
    var q: vec2f = bed.xz-bed.y*sun.xz/sun.y;
    var beam: f32 = sunlightAt(vec3f(q.x,0.0,q.y));
    var net: f32 = min(3.271,causticAt(q,-bed.y));
    var grit: f32 = noise2(bed.xz*31.71+vec2f(strata.y));
    var groove: f32 = sq(2.0*noise2(bed.xz*9.171)-1.0);
    var e: f32 = 0.033;
    var x: f32 = floorHeight(bed.xz-vec2f(e,0.0))-floorHeight(bed.xz+vec2f(e,0.0));
    var z: f32 = floorHeight(bed.xz-vec2f(0.0,e))-floorHeight(bed.xz+vec2f(0.0,e));
    var normal: vec3f = normalize(vec3f(x,e*2.0,z));
    var key: f32 = sat(dot(normal,sun));
    var occlusion: f32 = sat(0.623+0.91*strata.y-0.28*strata.w);
    var rock: vec3f = mix(vec3f(0.059,0.111,0.047),vec3f(0.59,0.531,0.307),sat(0.17+strata.z+strata.y));
    rock *= occlusion*(0.41+0.237*groove+0.71*grit);
    var sunlight: f32 = (0.43+uniforms.sunbeam)*(0.061+1.27*beam+0.541*bell((bed.x+1.87)*0.371)*bell(bed.z*0.197));
    var condense: f32 = (1.0-uniforms.caustics*0.91)+uniforms.caustics*(0.087+0.811*sq(net*net));
    var lit: vec3f = rock*(vec3f(0.039,0.063,0.049)+vec3f(1.1,1.47,1.21)*sunlight*key*condense);
    var trans: vec3f = exp(-vec3f(0.931,0.371,0.391)*d*(1.371-0.81*uniforms.clarity));
    var teal: vec3f = vec3f(0.001,0.021,0.023)+sunlight*vec3f(0.001,0.451,0.417);
    return mix(teal,lit,trans);
}
fn cave(eye: vec3f, ray: vec3f, limit: f32, hint: f32) -> vec4f {
    var d: f32 = min(limit,hint);
    if (hint<0.0) {
        d = scanVault(eye,ray,max(0.0,-hint-0.197),limit);
    }
    if (d>0.113 && d<limit) {
        var hit: vec3f = eye+ray*d;
        var u: f32 = vault(hit);
        var du: f32 = vault(hit-0.091*ray)-u;
        d = min(limit,d+clamp(0.091*u/max(0.033,du),-0.097,0.097));
    }
    // A clear corner quartet can still straddle a thin pendant. Test
    // apparent sky directly, as well as surface estimates off the wall.
    if (d>=35.99 || (d<limit && abs(vault(eye+d*ray))>0.041)) {
        d = findVault(eye,ray,limit);
    }
    var bank: f32 = findBank(eye,ray,d);
    var low: bool = bank<d;
    d = min(d,bank);
    var c: vec3f = vec3f(0.0);
    if (d<limit) {
        c = karst(eye+d*ray,ray,d,low,false);
    } else if (limit>35.0) {
        var top: f32 = (6.851-eye.y)/max(0.041,ray.y);
        var q: vec2f = eye.xz+top*ray.xz;
        var v: vec2f = (q-vec2f(0.391,3.271))*vec2f(0.91,0.713);
        var back: vec2f = eye.xy+ray.xy*(9.731-eye.z)/max(0.01,ray.z);
        var canopy: vec2f = back;
        if (moved) {
            // Unroll an integral number of trunks around the skylight.
            var origin: vec2f = eye.xz-vec2f(0.391,3.271);
            var a: f32 = max(0.000001,dot(ray.xz,ray.xz));
            var b: f32 = dot(origin,ray.xz);
            var radius: f32 = 78.0/(1.91*6.28318530718);
            var reach: f32 = max(0.0,(sqrt(max(0.0,b*b+a*(radius*radius-dot(origin,origin))))-b)/a);
            var ring: vec2f = origin+ray.xz*reach;
            var angle: f32 = atan2(ring.x,ring.y+0.000001);
            var tall: f32 = min(27.0,eye.y+ray.y*reach);
            back = mix(back,vec2f(0.391+radius*angle,tall),viewShift);
            canopy = mix(canopy,vec2f(0.391+ring.x,tall+0.53*(radius-ring.y)),viewShift);
        }
        var high: vec2f = turn(canopy-vec2f(0.53,9.171),0.191)*vec2f(0.621,0.527);
        var lowTree: vec4f = dayAt(windowUV(high+vec2f(0.391,3.271)));
        var crown: vec4f = dayAt(windowUV(vec2f(0.391,3.271)+turn(v*0.87,1.479)));
        var sky: f32 = sq(sat(1.0-0.411*length(v-vec2f(0.471,0.091))));
        c = mix(crown.rgb,lowTree.rgb,0.071+0.681*crown.a);
        // Beyond the hanging roots, a taller stand breaks up the upper sky.
        var branch: vec2f = back*vec2f(1.91,0.071);
        var bend: f32 = 0.163*sin(back.y*1.371+0.491*cos(tau()))+0.11*sin(4.31*back.y+0.61);
        branch.x += 0.671*cos(3.91*branch.y+mix(0.47,0.483321946706122,viewShift)*branch.x)+bend;
        var stem: f32 = abs(fract(branch.x)-0.5);
        var trunkId: f32 = floor(branch.x);
        var tree: f32 = hashCell(vec2i(vec2f(trunkId,31.0)));
        if (moved) {
            var wrapped: f32 = trunkId-78.0*floor((trunkId+38.0)/78.0);
            tree = mix(tree,hashCell(vec2i(vec2f(wrapped,31.0))),viewShift);
        }
        var width: f32 = 0.011+0.026*tree;
        var trunk: f32 = 1.0-smoothstep(width,width+0.061,stem);
        trunk *= 1.0-viewShift*smoothstep(14.0,26.0,back.y);
        trunk *= smoothstep(0.071,0.311,tree)*smoothstep(0.391,1.331,abs(back.x-0.51));
        c = mix(c,vec3f(0.047,0.053,0.019),trunk*(0.83-0.171*crown.a));
        // A second level of leaf clusters projects past the near crown.
        var spray: vec2f = turn(high*0.94,0.611)+vec2f(0.37,3.16);
        var thicket: vec4f = dayAt(windowUV(spray));
        var spread: f32 = smoothstep(0.11,0.9,0.339*length(v)+0.363*noise2(4.7*v));
        var dapple: f32 = (1.0-thicket.a)*spread;
        c = mix(c,thicket.rgb*vec3f(0.63,0.931,0.511),0.631*dapple);
        sky *= (1.0-0.86*dapple)*(0.41+0.59*lowTree.a);
        c *= 0.161+0.86*uniforms.sunbeam;
        c += vec3f(0.693,1.06,1.21)*sky*(0.073+0.813*crown.a);
        c *= smoothstep(0.091,0.31,ray.y);
    }
    return vec4f(c,d);
}

// A moved lens can pass through the rock surrounding this shaft.
// Clip to the air side of the first crossing before tracing the pool.
fn entryDistance(eye: vec3f, ray: vec3f) -> f32 {
    if (!moved) { return 0.0; }
    if (eye.y<0.0) { return 36.0; }
    var gap: f32 = vault(eye);
    if (gap>=0.07) { return 0.0; }
    var hi: f32 = 0.0;
    for (var j: i32 = 0; j<48; j++) {
        var lo: f32 = hi;
        hi += max(0.02,0.6*(0.8-gap));
        if (hi>=36.0) { break; }
        gap = vault(eye+hi*ray);
        if (gap>=0.8) {
            for (var k: i32 = 0; k<5; k++) {
                var mid: f32 = 0.5*(lo+hi);
                if (vault(eye+mid*ray)>0.8) { hi = mid; }
                else { lo = mid; }
            }
            return hi+0.064;
        }
    }
    return 36.0;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var eye: vec3f = station();
    var ray: vec3f = sight(uv);
    var skipRock: f32 = entryDistance(eye,ray);
    if (skipRock>0.0) {
        eye += skipRock*ray;
        if (skipRock>=36.0 || eye.y<0.0) { return vec4f(0.004,0.021,0.024,0.0); }
    }
    var depth: f32 = poolDistance(eye,ray);
    var info: vec4f = envelope(uv);
    var scene: vec4f = cave(eye,ray,depth,info.x);
    if (depth<35.0 && scene.w>=depth) {
        var p: vec3f = eye+depth*ray;
        var n: vec3f = poolNormal(p.xz);
        var underwater: vec3f = poolLight(p,ray,n);
        var bounce: vec3f = reflect(ray,n);
        bounce.y = max(0.011,bounce.y);
        bounce = normalize(bounce);
        var reflection: vec3f = mirrorAt(p,bounce);
        var fresnel: f32 = 0.021+0.957*pow(1.0-sat(-dot(ray,n)),5.0);
        var glint: f32 = pow(sat(dot(airSun(),bounce)),371.0)*sunlightAt(p);
        var c: vec3f = mix(underwater,reflection,fresnel)+vec3f(2.03,1.91,1.71)*glint;
        // A broad sky source grazes ripples inside the projected light.
        var glimmer: f32 = smoothstep(0.051,0.198,n.x-0.41*n.z);
        var poolRay: f32 = sunlightAt(p)*uniforms.sunbeam*glimmer*glimmer;
        c += vec3f(0.127,0.689,0.617)*poolRay*bell(0.277*length(p.xz+vec2f(2.37,0.739)));
        scene = vec4f(c,depth);
    }
    if (skipRock>0.0) { scene.w += skipRock; }
    return scene;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
