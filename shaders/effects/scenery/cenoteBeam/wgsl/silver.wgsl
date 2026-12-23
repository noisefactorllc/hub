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
@group(0) @binding(3) var dayTex: texture_2d<f32>;
@group(0) @binding(4) var rootTex: texture_2d<f32>;
@group(0) @binding(5) var summitTex: texture_2d<f32>;
@group(0) @binding(6) var crownTex: texture_2d<f32>;
@group(0) @binding(7) var maskTex: texture_2d<f32>;
@group(0) @binding(8) var rimTex: texture_2d<f32>;
@group(0) @binding(9) var cellTex: texture_2d<f32>;
@group(0) @binding(10) var shaftTex: texture_2d<f32>;

@group(0) @binding(11) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(12) var<uniform> viewTanHalfFov: f32;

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
fn rootAt(id: i32, y: f32) -> vec4f {
    var row: f32 = clamp(y*32.0-0.5,0.0,254.999);
    var j: i32 = i32(floor(row));
    return mix(textureLoad(rootTex,vec2i(id,j),0),textureLoad(rootTex,vec2i(id,j+1),0),fract(row));
}
// Integrate the light column once. Each layer only contributes along
// its visible interval. Thin roots partially cover the back layer.
fn mistLight(eye: vec3f, ray: vec3f, stops: vec3f, weights: vec3f, layer: i32) -> vec3f {
    var start: vec2f = eye.xz+(6.631-eye.y)*sunSlope();
    var stepDir: vec2f = ray.xz-ray.y*sunSlope();
    var span: f32 = max(0.041,dot(stepDir,stepDir));
    var u: f32 = dot(vec2f(0.391,3.271)-start,stepDir)/span;
    var begin: f32 = max(0.0,u-4.671*inverseSqrt(span));
    var stop: f32 = min(23.1,stops.x);
    var end: f32 = min(stop,u+4.671*inverseSqrt(span));
    if (begin>=end) { return vec3f(0.0); }
    // Bound the projected light column including the rim filter footprint.
    var delta: vec2f = start-vec2f(0.391,3.271);
    var along: f32 = clamp(-dot(delta,stepDir)/max(0.0000001,dot(stepDir,stepDir)),begin,end);
    var nearestBeam: vec2f = delta+along*stepDir;
    if (dot(nearestBeam,nearestBeam)>24.01) { return vec3f(0.0); }
    var count: i32 = 21;
    if (layer==1) { count = 9; }
    var spacing: f32 = (end-begin)/f32(count);
    var light: vec2f = vec2f(0.0);
    var origin: vec2f = (start-vec2f(0.391,3.271))*46.0+vec2f(255.5);
    var deltaUV: vec2f = stepDir*46.0;
    for (var i: i32 = 0; i<26; i++) {
        if (i>=count) { break; }
        var offset: f32 = begin+spacing*f32(i);
        var widths: vec3f = clamp(stops-vec3f(offset),vec3f(0.0),vec3f(spacing));
        var width: f32 = dot(weights,widths);
        if (width<=0.0) { break; }
        var d: f32 = offset+0.5*dot(weights,widths*widths)/max(0.000001,width);
        var coord: vec2f = clamp(origin+d*deltaUV,vec2f(0.0),vec2f(510.999));
        var corners: vec4f = textureLoad(shaftTex,vec2i(floor(coord)),0);
        var f: vec2f = fract(coord);
        var beam: f32 = mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
        var y: f32 = eye.y+d*ray.y;
        var plume: f32 = beam*smoothstep(-0.5,0.37,y)*(1.0-smoothstep(5.97,7.51,y));
        light += vec2f(1.0,sat(y*0.147))*plume*(0.683+0.065*y)*width;
    }
    var shafts: vec3f = vec3f(0.015,0.178,0.186)*light.x+vec3f(0.211,0.189,0.107)*light.y;
    return shafts*uniforms.sunbeam*(0.117+0.811*uniforms.mist);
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
fn vines(eye: vec3f, ray: vec3f, base: vec4f, layer: i32) -> vec4f {
    var slope: f32 = ray.y/max(0.001,dot(ray.xz,ray.xz));
    var planar: f32 = length(ray.xz);
    var side: vec2f = vec2f(1.0,0.0);
    if (planar>0.000001) { side = normalize(vec2f(-ray.z,ray.x)); }
    var page: i32 = layer;
    if (ray.z<0.0) { page += 2; }
    var nearest: f32 = base.w;
    var coverage: f32 = 0.0;
    var second: f32 = base.w;
    var rear: vec4f = vec4f(0.0);
    var plant: vec3f = vec3f(0.0);
    var angles: vec2f = ray.xy/max(0.000001,planar);
    var cell: vec2f = floor(angles*vec2f(96.0,32.0)+vec2f(96.0,24.0));
    var tile: vec2i = vec2i(clamp(cell,vec2f(0.0),vec2f(191.0,79.0)));
    var lanes: vec4f = textureLoad(maskTex,tile+vec2i(0,page*80),0);
    for (var c: i32 = 0; c<3; c++) {
        if (!moved && ray.z<0.11) { break; }
        var bits: u32 = u32(lanes[c]);
        for (var j: i32 = 0; j<16; j++) {
            if (bits==0u) { break; }
            var lowBit: u32 = bits & (~bits+1u);
            var i: i32 = c*16+i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
            bits = bits & (bits-1u);
            var seed: vec4f = textureLoad(rootTex,vec2i(i,96),0);
            var h: f32 = eye.y+dot(seed.xy-eye.xz,ray.xz)*slope;
            var root: vec4f = vec4f(0.0);
            var d: f32 = 0.0;
            var x: f32 = 0.0;
            if (moved && abs(ray.y)>planar) {
                // Near the zenith, solve along height rather than azimuth.
                var run: vec2f = ray.xz/ray.y;
                h = clamp(h,0.0,7.86);
                var lean: vec2f = vec2f(0.0);
                for (var stepId: i32 = 0; stepId<4; stepId++) {
                    var gap: vec2f = rootAt(i,h).xy-eye.xz-run*(h-eye.y);
                    lean = 2.5*(rootAt(i,h+0.2).xy-rootAt(i,h-0.2).xy);
                    var slip: vec2f = lean-run;
                    h = clamp(h-dot(gap,slip)/max(0.01,dot(slip,slip)),-0.3,8.16);
                }
                if (h<0.0 || h>7.86) { continue; }
                root = rootAt(i,h);
                d = (h-eye.y)/ray.y;
                if (d<0.01 || d>second || root.z<0.0001) { continue; }
                var gap: vec2f = root.xy-eye.xz-ray.xz*d;
                var lateral: vec3f = cross(ray,vec3f(lean.x,1.0,lean.y));
                x = length(gap);
                if (dot(lateral,lateral)>0.0000001) {
                    x = dot(vec3f(gap.x,0.0,gap.y),normalize(lateral));
                }
            } else {
                if (abs(dot(seed.xy-eye.xz,side))>2.531) { continue; }
                if (h< -1.0 || h>10.0) { continue; }
                root = rootAt(i,h);
                if (abs(dot(root.xy-eye.xz,side))>0.931) { continue; }
                for (var k: i32 = 0; k<2; k++) {
                    h = eye.y+dot(root.xy-eye.xz,ray.xz)*slope;
                    root = rootAt(i,h);
                }
                if (h<0.0 || h>7.86 || root.z<0.0001) { continue; }
                d = dot(root.xy-eye.xz,ray.xz)/dot(ray.xz,ray.xz);
                if (d<0.01 || d>second) { continue; }
                x = dot(root.xy-eye.xz,side);
            }
            if (abs(x)>0.573) { continue; }
            var aa: f32 = clamp(0.791*d*rigFov()/min(uniforms.resolution.y,1.257*uniforms.resolution.x),0.002,0.061);
            if (layer==1) {
                // The mirrored eye projects a wider horizontal footprint.
                var reach: f32 = d+station().y/max(0.0001,ray.y);
                var projected: f32 = reach*mix(ray.z*ray.z,dot(ray.xz,ray.xz),viewShift)/max(0.001,planar);
                aa = clamp(0.791*projected*(3.24/248.0),0.002,0.19);
                if (moved) {
                    var az: vec3f = mirrorZ();
                    var ax: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),az));
                    var bx: vec3f = reflectAxis(ax);
                    var by: vec3f = reflectAxis(-cross(az,ax));
                    var bz: vec3f = reflectAxis(az);
                    var bounds: vec3f = mirrorBounds(bx,by,bz);
                    var width: f32 = bounds.x*abs(dot(bx.xz,side))/124.0+(bounds.z-bounds.y)*abs(dot(by.xz,side))/106.0;
                    aa = clamp(0.791*reach*dot(ray,bz)*width,0.002,0.19);
                }
            }
            var body: f32 = smoothstep(-aa,aa,x+root.z)-smoothstep(-aa,aa,x-root.z);
            var thick: f32 = root.z*(0.89+0.11*sin(24.0*h+66.7*root.w));
            var rad: f32 = x/max(thick,0.001);
            var u: f32 = 3.17*(h+1.77*x*x)+6.11*root.w;
            var s: f32 = hashCell(vec2i(vec2f(f32(i),floor(u))));
            var wing: f32 = x*sign(s-0.5);
            var taper: f32 = sq(sin(fract(u)*3.1415926));
            var leaf: f32 = (0.118+0.367*root.w)*taper*(0.61+0.37*sin(91.7*x+33.7*h+2.74*sin(21.0*x)));
            var fern: f32 = smoothstep(0.011,0.081,wing)*(1.0-smoothstep(leaf-aa,leaf+aa,wing));
            fern *= smoothstep(0.0,aa,leaf)*smoothstep(0.21,0.69,uniforms.foliage+0.7*s-0.43)*smoothstep(2.71,4.41,h)*smoothstep(0.001,0.014,thick);
            var alpha: f32 = max(body,fern);
            if (alpha<0.021) { continue; }
            var p: vec3f = vec3f(root.x,h,root.y);
            var lighting: f32 = sunlightAt(p);
            var vein: f32 = sq(0.5+0.5*cos(61.7*x-2.73*h));
            var rim: f32 = smoothstep(0.47,1.07,abs(rad));
            var bark: vec3f = vec3f(0.114,0.049,0.017)*(0.31+0.61*vein);
            var color: vec3f = mix(bark,vec3f(0.113,0.381,0.041)*(0.31+1.171*vein),fern);
            var pigment: vec3f = color*(0.481+1.31*lighting+0.59*rim)+vec3f(0.163,0.169,0.097)*rim*(0.127+lighting)*(0.311+0.84*vein);
            if (d<nearest) {
                rear = vec4f(plant,coverage);
                second = nearest;
                coverage = alpha;
                plant = pigment;
                nearest = d;
            } else {
                rear = vec4f(pigment,alpha);
                second = d;
            }
        }
    }
    var stops: vec3f = vec3f(base.w,second,nearest);
    var weights: vec3f = vec3f((1.0-coverage)*(1.0-rear.a),(1.0-coverage)*rear.a,coverage);
    var trans: vec3f = exp(-(0.002+0.0183*uniforms.mist)*min(vec3f(21.71),stops));
    var energy: vec3f = weights*trans;
    var color: vec3f = base.rgb*energy.x+rear.rgb*energy.y+plant*energy.z;
    color += vec3f(0.013,0.043,0.047)*(1.0-dot(trans,weights));
    color += mistLight(eye,ray,stops,weights,layer);
    return vec4f(color,dot(weights,stops));
}

fn cave(eye: vec3f, ray: vec3f, limit: f32, mirror: bool) -> vec4f {
    var d: f32 = findVault(eye,ray,limit);
    var bank: f32 = findBank(eye,ray,d);
    var low: bool = bank<d;
    d = min(d,bank);
    var c: vec3f = vec3f(0.0);
    if (d<limit) {
        c = karst(eye+d*ray,ray,d,low,mirror);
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
        var high: vec2f = turn(canopy-vec2f(0.53,9.171),0.191);
        var lowTree: vec4f = dayAt(windowUV(high+vec2f(0.391,3.271)));
        var crown: vec4f = dayAt(windowUV(vec2f(0.391,3.271)+turn(v*1.21,1.479)));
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
        var spread: f32 = smoothstep(0.11,0.9,0.47*length(v)+0.54*noise2(4.7*v));
        var dapple: f32 = (1.0-thicket.a)*spread;
        c = mix(c,thicket.rgb*vec3f(0.63,0.931,0.511),0.817*dapple);
        sky *= (1.0-0.86*dapple)*(0.41+0.59*lowTree.a);
        c *= 0.161+0.86*uniforms.sunbeam;
        c += vec3f(0.693,1.06,1.21)*sky*(0.073+0.813*crown.a);
        c *= smoothstep(0.091,0.31,ray.y);
    }
    return vec4f(c,d);
}

// Render the surroundings seen through a mirrored eye. Reproject at
// the displaced water normal in the final pass, including the lianas.
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var cam: vec3f = station()*vec3f(1.0,-1.0,1.0);
    // At grazing angles a virtual sightline can meet the water beyond
    // the far bank. Continue the last valid reflection to the horizon.
    var x: f32 = (uv.x-0.5)*3.24;
    var axis: vec2f = normalize(vec2f(x,1.0));
    var origin: vec2f = cam.xz-vec2f(0.0,1.401);
    var b: f32 = dot(axis,origin);
    var exitR: f32 = sqrt(max(0.0,b*b+10.67*10.67-dot(origin,origin)))-b;
    var edgeSlope: f32 = -cam.y*sqrt(1.0+x*x)/max(0.019,exitR);
    var ray: vec3f = normalize(vec3f(x,max(uv.y*0.981+0.013,edgeSlope),1.0));
    if (moved) {
        cam.y = min(-0.05,cam.y);
        var z: vec3f = mirrorZ();
        var h: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),z));
        var bx: vec3f = reflectAxis(h);
        var by: vec3f = reflectAxis(-cross(z,h));
        var bz: vec3f = reflectAxis(z);
        var bounds: vec3f = mirrorBounds(bx,by,bz);
        var v: vec3f = bz+bx*((2.0*uv.x-1.0)*bounds.x)+by*mix(bounds.y,bounds.z,uv.y);
        var pad: f32 = abs(bx.y)*bounds.x/124.0+abs(by.y)*(bounds.z-bounds.y)/106.0;
        if (v.y< -2.0*pad) { return vec4f(0.0); }
        var planar: f32 = max(length(v.xz),0.00001);
        axis = v.xz/planar;
        b = dot(axis,origin);
        var edge: f32 = sqrt(max(0.0,b*b+12.74*12.74-dot(origin,origin)))-b;
        var r: f32 = 10.67+2.07*viewShift*smoothstep(6.431,8.019,-cam.z-axis.y*edge);
        exitR = sqrt(max(0.0,b*b+r*r-dot(origin,origin)))-b;
        v.y = max(v.y,-cam.y*planar/max(0.019,exitR));
        ray = normalize(v);
    }
    var d: f32 = -cam.y/ray.y;
    var start: vec3f = cam+ray*d;
    var scene: vec4f = cave(start,ray,36.0,true);
    scene = vines(start,ray,scene,1);
    return vec4f(scene.rgb,scene.w+d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
