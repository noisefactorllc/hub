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
@group(0) @binding(2) var skyTex: texture_2d<f32>;
@group(0) @binding(3) var stoneTex: texture_2d<f32>;
@group(0) @binding(4) var poseTex: texture_2d<f32>;
@group(0) @binding(5) var boundsTex: texture_2d<f32>;
@group(0) @binding(6) var screenTex: texture_2d<f32>;
@group(0) @binding(7) var ashlarTex: texture_2d<f32>;
@group(0) @binding(8) var foldTex: texture_2d<f32>;
@group(0) @binding(9) var basinTex: texture_2d<f32>;
@group(0) @binding(10) var crestTex: texture_2d<f32>;
@group(0) @binding(11) var cornersTex: texture_2d<f32>;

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

@group(0) @binding(12) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(13) var<uniform> viewTanHalfFov: f32;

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

fn boxHit(eye: vec3f, ray: vec3f, i: i32, keep: vec3f) -> vec3f {
    var best: vec3f = keep;
    var rel: vec3f = eye-textureLoad(poseTex,vec2i(0,i),0).xyz;
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
    var extent: vec3f = vec3f(u.w,v.w,w.w);
    var invLocal: vec3f = vec3f(1.0)/(d+vec3f(1e-8));
    var m: vec3f = -o*invLocal;
    var r: vec3f = abs(invLocal)*extent;
    var a: vec3f = m-r;
    var b: vec3f = m+r;
    var nearT: f32 = max(a.x,max(a.y,a.z));
    var farT: f32 = min(b.x,min(b.y,b.z));
    if (i>=99 && (i%9==1 || i%9==6)) {
        // Taper the lantern and flare its rain hood in the swinging frame.
        var tilt: f32 = 0.091;
        if (i%9==6) { tilt = -0.911; }
        var miter: vec4f = vec4f(o.x,-o.x,o.z,-o.z)-vec4f(tilt*o.y);
        var velocity: vec4f = vec4f(d.x,-d.x,d.z,-d.z)-vec4f(tilt*d.y);
        var span: vec4f = (vec4f(extent.x-abs(tilt)*extent.y)-miter)/(velocity+vec4f(1e-8));
        for (var f: i32 = 0; f<4; f++) {
            if (velocity[f]>0.0) { farT = min(farT,span[f]); }
            else { nearT = max(nearT,span[f]); }
        }
    }
    if (nearT > 0.0 && nearT < min(farT,best.x)) {
        best = vec3f(nearT,f32(i),farT-nearT);
    }
    return best;
}
fn primary(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var localDir: vec3f = rigFrame(ray);
    var q: vec2f = localDir.xy/(abs(localDir.xy)+vec2f(max(0.00001,localDir.z)));
    var tile: vec2i = clamp(vec2i((q+vec2f(1.0))*384.0),vec2i(0),vec2i(767));
    for (var g: i32 = 0; g < 2; g++) {
        var columns: vec4f = textureLoad(screenTex,vec2i(tile.x,g),0);
        var rows: vec4f = textureLoad(screenTex,vec2i(tile.y,g+2),0);
        for (var lane: i32 = 0; lane < 3; lane++) {
            var mask: u32 = u32(columns[lane]) & u32(rows[lane]);
            for (var j: i32 = 0; j < 21; j++) {
                if (mask==0u) { break; }
                var next: u32 = mask & (mask-1u);
                var index: i32 = i32(bitcast<u32>(f32(next ^ mask))>>23u)-127;
                mask = next;
                best = boxHit(eye,ray,63*g+21*lane+index,best);
            }
        }
    }
    return best;
}
fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < 14; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            best = boxHit(eye,ray,i,best);
        }
    }
    return best;
}

// Logarithmic radial spacing preserves detail in the nearer glens.
// Logarithmic radial spacing preserves detail in the nearer glens.
fn ridgeDistance(row: f32) -> f32 { return 13.0*exp2(row/47.0); }
fn skySpan() -> f32 {
    if (!rigChanged()) { return 3.144; }
    var blend: f32 = max(vistaMotion(),smoothstep(1.05,1.35,rigFov()));
    return mix(3.144,6.28318530718,blend);
}
fn compass(col: f32) -> vec2f {
    var a: f32 = (col-895.5)*(skySpan()/1792.0);
    return vec2f(sin(a),cos(a));
}
fn wrapCol(i: i32) -> i32 {
    var w: i32 = i-1792*(i/1792);
    if (w < 0) { w += 1792; }
    return w;
}
fn ridgeAt(i: i32, j: i32, f: f32, full: bool) -> vec4f {
    var i0: i32 = i;
    var i1: i32 = i+1;
    if (full) {
        i0 = wrapCol(i);
        i1 = wrapCol(i+1);
    }
    var a: vec4f = textureLoad(skyTex,vec2i(i0,j),0);
    var b: vec4f = textureLoad(skyTex,vec2i(i1,j),0);
    return mix(a,b,f);
}
fn ridge(ray: vec3f) -> vec4f {
    var span: f32 = skySpan();
    var full: bool = span >= 6.283;
    var col: f32 = 895.5+atan2(ray.x,ray.z)*(1792.0/span);
    if (full) {
        col = col-1792.0*floor(col/1792.0);
        if (col >= 1792.0 || col < 0.0) { col = 0.0; }
    } else {
        col = clamp(col,1.0,1789.99);
    }
    var i: i32 = i32(floor(col));
    var f: f32 = col-f32(i);
    var horiz: f32 = length(ray.xz);
    if (horiz < 0.0001) { return vec4f(-1.0); }
    var height: f32 = ray.y/horiz;
    if (height > 0.74) { return vec4f(-1.0); }
    var i0: i32 = i;
    var i1: i32 = i+1;
    if (full) {
        i0 = wrapCol(i);
        i1 = wrapCol(i+1);
    }
    for (var j: i32 = 0; j < 6; j++) {
        var a: vec4f = textureLoad(foldTex,vec2i(i0,j),0);
        var b: vec4f = textureLoad(foldTex,vec2i(i1,j),0);
        var bounds: vec4f = mix(a,b,f);
        for (var k: i32 = 0; k < 4; k++) {
            if (height > bounds[k]) { continue; }
            var line: i32 = j*32+k*8;
            var prev: vec4f = ridgeAt(i,line,f,full);
            for (var u: i32 = 1; u <= 8; u++) {
                var y: i32 = line+u;
                var next: vec4f = ridgeAt(i,y,f,full);
                if (next.x >= height) {
                    var w: f32 = sat((height-prev.x)/max(0.000001,next.x-prev.x));
                    return vec4f(col,f32(y-1)+w,mix(prev.zw,next.zw,w));
                }
                prev = next;
            }
        }
    }
    return vec4f(-1.0);
}

fn squall(ray: vec3f) -> vec3f {
    var t: f32 = tide();
    var motion: f32 = vistaMotion();
    var wind: vec2f = vec2f(sin(t),cos(t));
    var up: f32 = ray.y/max(0.001,length(ray.xz));
    var x: f32 = ray.x;
    var sunFwd: f32 = 1.0-motion*(1.0-smoothstep(-0.12,0.28,ray.z));
    var glow: f32 = bell((x-0.44)*5.98)*sunFwd;
    var dusk: f32 = bell((up-0.326)*43.11)*glow;
    var denom: f32 = max(ray.y+0.021,0.104);
    if (motion > 0.0) {
        var smoothDenom: f32 = sqrt(sq(max(ray.y,0.0)+0.021)+0.011)+0.042*(1.0-smoothstep(0.0,0.34,ray.y));
        denom = mix(denom,smoothDenom,motion*(1.0-smoothstep(0.24,0.42,ray.y)));
    }
    var p: vec2f = ray.xz/denom;
    p = p*vec2f(2.98,4.716)+vec2f(19.3,13.22)+wind*0.249;
    var roll: f32 = noise2(p*1.69-0.19*wind);
    var upper: f32 = fbm(p+vec2f(0.37*roll));
    var lower: f32 = fbm(p*1.73+vec2f(31.41,17.2)+wind*0.35);
    var cover: f32 = upper*0.72+lower*0.28;
    var shadow: f32 = fbm(p+vec2f(0.16*(0.42-x),0.16)+vec2f(0.37*roll));
    var w: f32 = cover+1.73*(up-0.385);
    if (motion > 0.0) {
        // Carry overcast storm clouds cleanly down to lower saddles away from the sunset break.
        var lowLift: f32 = motion*(1.0-sunFwd*glow)*(1.0-smoothstep(0.12,0.38,up))*0.34;
        w += lowLift;
    }
    var lip: f32 = bell((w-0.404)*22.0)*glow;
    var overcast: f32 = smoothstep(0.316,0.533,w);
    var openSky: vec3f = vec3f(0.116,0.197,0.372)+vec3f(3.11,0.847,0.183)*dusk;
    if (motion > 0.0) {
        var coolSky: f32 = motion*(1.0-sunFwd)*(1.0-smoothstep(0.12,0.55,ray.y));
        openSky = mix(openSky,vec3f(0.074,0.138,0.268),0.45*coolSky);
    }
    var cloud: vec3f = mix(vec3f(0.119,0.209,0.394),vec3f(0.009,0.017,0.061),smoothstep(0.277,0.717,cover+0.19*(shadow-0.5)));
    var bounce: f32 = (0.163+0.496*sat(0.84-shadow))*dusk+0.41*lip;
    var skyCol: vec3f = mix(openSky,cloud+vec3f(1.61,0.522,0.132)*bounce,overcast);
    if (motion > 0.0) {
        var lowVeil: f32 = motion*(1.0-sunFwd*glow)*(1.0-smoothstep(0.02,0.26,ray.y))*0.42;
        skyCol = mix(skyCol,vec3f(0.079,0.145,0.274),lowVeil);
    }
    return skyCol;
}
fn vista(ray: vec3f) -> vec3f {
    var hit: vec4f = ridge(ray);
    if (hit.x < 0.0) {
        if (!rigChanged() || ray.y >= 0.0) { return squall(ray); }
        var eye: vec3f = camera();
        var d: f32 = clamp((eye.y-1.6)/max(0.001,-ray.y),13.0,220.0);
        var gp: vec2f = eye.xz+ray.xz*d;
        var heath: f32 = fbm(gp*0.085+vec2f(17.3,9.1));
        var peat: f32 = noise2(gp*0.23+vec2f(4.1,11.7));
        var moor: vec3f = mix(vec3f(0.018,0.028,0.044),vec3f(0.042,0.049,0.056),heath)*(0.68+0.54*peat);
        var farMist: f32 = smoothstep(7.0,48.0,d)*(0.31+0.41*uniforms.weather);
        return mix(moor,vec3f(0.032,0.056,0.102),sat(farMist+0.18*(1.0-smoothstep(0.0,0.25,-ray.y))));
    }
    var span: f32 = skySpan();
    var full: bool = span >= 6.283;
    var col: f32 = hit.x;
    if (full && (col >= 1792.0 || col < 0.0)) { col = 0.0; }
    var i: i32 = i32(floor(col));
    var j: i32 = min(191,i32(hit.y));
    var f: f32 = col-f32(i);
    var fy: f32 = fract(hit.y);
    var r: f32 = ridgeDistance(hit.y);
    var stepZ: f32 = ridgeDistance(f32(j+1))-ridgeDistance(f32(j));
    var dz: f32 = (ridgeAt(i,j+1,f,full).y-ridgeAt(i,j,f,full).y)/stepZ;
    var motion: f32 = vistaMotion();
    if (motion > 0.0) {
        var jm1: i32 = max(0,j-1);
        var jp2: i32 = min(192,j+2);
        var hjm1: f32 = ridgeAt(i,jm1,f,full).y;
        var hj0: f32 = ridgeAt(i,j,f,full).y;
        var hj1: f32 = ridgeAt(i,j+1,f,full).y;
        var hjp2: f32 = ridgeAt(i,jp2,f,full).y;
        var dz0: f32 = (hj1-hjm1)/max(0.001,ridgeDistance(f32(j+1))-ridgeDistance(f32(jm1)));
        var dz1: f32 = (hjp2-hj0)/max(0.001,ridgeDistance(f32(jp2))-ridgeDistance(f32(j)));
        dz = mix(dz,mix(dz0,dz1,fy),motion);
    }
    var side0: f32 = ridgeAt(i+1,j,f,full).y-ridgeAt(i-1,j,f,full).y;
    var side1: f32 = ridgeAt(i+1,j+1,f,full).y-ridgeAt(i-1,j+1,f,full).y;
    var dx: f32 = mix(side0,side1,fy)/(r*((2.0*span)/1792.0));
    var dir: vec2f = normalize(ray.xz);
    var grad: vec2f = -dx*vec2f(dir.y,-dir.x)-dz*dir;
    var n: vec3f = normalize(vec3f(grad.x,1.0,grad.y));
    var p: vec3f = camera()+ray*(r/max(0.00001,length(ray.xz)));
    var rock: f32 = fbm(vec2f(p.x+0.53*p.z,p.y*0.77));
    var drift: f32 = 0.307*sin(tide());
    var mist: f32 = fbm(vec2f(p.x*0.092+p.z*0.033+drift,p.y*0.431+0.11*cos(tide())));
    var snowMask: f32 = 1.0-smoothstep(-0.132,0.16,ray.x);
    var snow: f32 = smoothstep(0.82,1.064,0.0063*p.y+0.379*rock+0.321*n.y)*snowMask;
    if (motion > 0.0) {
        // Keep authored forward peaks crisp; soften non-forward snow onto upper summits/corries.
        var authoredView: f32 = smoothstep(0.15,0.65,ray.z)*(1.0-smoothstep(0.55,0.85,abs(ray.x)));
        var rearFade: f32 = motion*(1.0-authoredView);
        var altSnow: f32 = smoothstep(26.0,62.0,p.y);
        var naturalMask: f32 = max(snowMask*0.85,0.52*altSnow);
        var naturalSnow: f32 = smoothstep(0.74,1.24,0.0072*p.y+0.41*rock+0.16*n.y)*naturalMask*(0.35+0.65*altSnow);
        snow = mix(snow,naturalSnow,rearFade);
    }
    var blue: vec3f = mix(vec3f(0.012,0.026,0.057),vec3f(0.049,0.091,0.176),hit.z);
    var crag: vec3f = mix(blue,vec3f(0.186,0.33,0.478),snow)*(0.63+0.42*n.y+0.54*(rock-0.46));
    var fog: f32 = smoothstep(0.392,0.671,mist)*bell(13.1*(ray.y-0.25+0.13*(mist-0.5)));
    var haze: f32 = sat(0.00264*r+0.69*fog);
    var sunFwd: f32 = 1.0-motion*(1.0-smoothstep(-0.12,0.28,ray.z));
    var twilight: vec3f = vec3f(0.13,0.23,0.416)+vec3f(0.522,0.181,0.114)*bell((ray.x-0.423)*7.73)*bell((ray.y-0.306)*20.4)*sunFwd;
    var colOut: vec3f = mix(crag,twilight,haze*0.48)+vec3f(0.084,0.142,0.226)*fog;
    if (motion > 0.0) {
        // Extend lower glen haze into the shared moor far-mist tone with no horizon step.
        var valleyMist: f32 = motion*smoothstep(16.0,72.0,r)*(1.0-smoothstep(-2.0,22.0,p.y))*(0.34+0.38*uniforms.weather)*(0.72+0.28*mist);
        colOut = mix(colOut,vec3f(0.032,0.056,0.102),sat(valleyMist));
    }
    return colOut;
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

fn reliefAt(texel: vec2f) -> vec4f {
    var p: vec2f = clamp(texel,vec2f(0.0),vec2f(958.999,430.999));
    var i: vec2i = vec2i(p);
    var f: vec2f = fract(p);
    var low: vec4f = mix(textureLoad(ashlarTex,i,0),textureLoad(ashlarTex,i+vec2i(1,0),0),f.x);
    var high: vec4f = mix(textureLoad(ashlarTex,i+vec2i(0,1),0),textureLoad(ashlarTex,i+vec2i(1,1),0),f.x);
    return mix(low,high,f.y);
}
fn cutDepth(start: vec2f, velocity: vec2f, rate: f32, span: f32) -> f32 {
    var last: f32 = 0.0;
    var h: f32 = reliefAt(start).x;
    for (var k: i32 = 1; k <= 8; k++) {
        var d: f32 = span*f32(k)*0.125;
        var gap: f32 = reliefAt(start+velocity*d).x-rate*d;
        if (gap < 0.0) { return mix(last,d,h/(h-gap)); }
        last = d;
        h = gap;
    }
    return last;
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

// Wet banks slope into heather below the mountain line. A cut through
// the ground leaves room for the chamber, then closes at both ends.
fn braidHeight(q: vec2f) -> f32 {
    var bank: f32 = smoothstep(5.61,10.71,abs(q.x));
    var glen: f32 = smoothstep(4.36,28.0,abs(q.x));
    var shelf: f32 = smoothstep(4.48,7.16,abs(q.x))*(1.0-smoothstep(3.71,8.61,abs(q.y-12.09)));
    var peat: f32 = noise2(q*0.133)+0.37*noise2(q*0.273);
    var rolling: f32 = 0.85+0.91*noise2(q*0.058+vec2f(8.8,2.88));
    return 0.667+0.224*smoothstep(40.1,41.93,abs(q.y-6.0))+0.286*bank+1.43*bank*peat+1.97*shelf+glen*rolling*(1.791*noise2(q*0.093)+0.321);
}

fn bankGap(p: vec3f) -> f32 {
    var outside: f32 = max(abs(p.x)-5.61,abs(p.z-6.0)-41.94);
    return max(p.y-braidHeight(p.xz),-outside);
}

fn moors(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (eye.y>7.78 && ray.y>=0.0) { return hit; }
    var d: f32 = 0.0;
    if (eye.y>7.78) { d = (eye.y-7.78)/max(0.0001,-ray.y); }
    for (var i: i32 = 0; i<128; i++) {
        if (d >= hit.a || d >= 54.0) { return hit; }
        var p: vec3f = eye+ray*d;
        if (p.y>7.8 && ray.y>=0.0) { return hit; }
        var gap: f32 = bankGap(p);
        if (gap<0.006+0.0015*d) {
            var e: vec2f = vec2f(0.087,0.0);
            var bGrad: vec2f = vec2f(0.0);
            for (var bi: i32 = 0; bi < 4; bi++) {
                var off: vec2f = select(select(select(e.yx, -e.yx, bi == 2), e, bi == 1), -e, bi == 0);
                var bv: f32 = braidHeight(p.xz+off);
                if (bi < 2) { bGrad.x += select(-bv, bv, bi == 0); } else { bGrad.y += select(-bv, bv, bi == 2); }
            }
            var n: vec3f = normalize(vec3f(bGrad.x,0.174,bGrad.y));
            // Heather grows in wind-combed drifts. Fade the wet grit with distance.
            var drift: vec2f = p.xz*vec2f(0.43,0.21)+vec2f(0.27*p.y);
            var tufts: f32 = fbm(p.xz*vec2f(3.97,1.43)+vec2f(0.72*p.y));
            var bands: f32 = noise2(drift*vec2f(1.6,4.51)+vec2f(p.y*2.33,1.43*tufts));
            var brush: f32 = 0.56*fbm(drift+vec2f(3.49,1.11))+0.25*bands+0.19*tufts;
            var bed: f32 = noise2(drift*0.51+vec2f(5.61,8.11));
            var scree: f32 = smoothstep(0.49,0.75,0.51*bed+0.39*brush+1.98*(1.0-n.y));
            var earth: vec3f = mix(vec3f(0.044,0.053,0.034),vec3f(0.253,0.11,0.159),smoothstep(0.31,0.62,brush));
            var albedo: vec3f = mix(earth,vec3f(0.181,0.203,0.237),scree);
            var grit: f32 = (mineral(0.41*p.xz).x-0.5)*(1.0-smoothstep(2.0,23.0,d));
            var rain: f32 = sq(sat(brush+0.5*grit));
            var sunset: f32 = smoothstep(0.137,0.83,dot(n,normalize(vec3f(0.49,0.173,0.809))));
            var c: vec3f = albedo*(vec3f(0.19,0.31,0.55)*(0.29+0.71*n.y)+hue()*sunset*0.53);
            c *= 0.12+0.79*tufts+0.38*bands+0.63*grit;
            c += vec3f(0.041,0.086,0.124)*rain*uniforms.weather;
            c += vec3f(0.157,0.079,0.054)*smoothstep(0.51,0.72,tufts)*bands*sunset;
            var seam: f32 = smoothstep(5.97,7.2,abs(p.x));
            c *= mix(0.41+0.59*seam,1.0,smoothstep(41.71,44.39,abs(p.z-6.0)));
            var mist: f32 = smoothstep(7.0,48.0,d)*(0.31+0.41*uniforms.weather);
            c = mix(c,vec3f(0.032,0.056,0.102),mist);
            // Match the valley at the far limit and feather grazing hillside silhouettes.
            var fade: f32 = smoothstep(18.0,54.0,d);
            fade = max(fade,smoothstep(74.0,127.0,f32(i)));
            if (fade>0.0) { c = mix(c,vista(ray),fade); }
            return vec4f(c,d);
        }
        d += 0.295*gap;
    }
    return hit;
}

// The chamber opens onto a stepped landing and a second pair of mitre
// gates. Keep the nearest solid in ray units, including in the mirror.
fn outerLock(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (eye.y > 2.71 && ray.y >= 0.0) { return hit; }
    var depth: f32 = hit.a;
    var tag: f32 = -1.0;
    var normal: vec3f = vec3f(0.0);
    var grainU: vec3f = vec3f(1.0,0.0,0.0);
    var grainV: vec3f = vec3f(0.0,1.0,0.0);
    var local: vec3f = vec3f(0.0);
    var unitBox: vec3f = vec3f(0.0);
    var wickIndex: f32 = 0.0;
    for (var hand: i32 = 0; hand < 2; hand++) {
        var side: f32 = 2.0*f32(hand)-1.0;
        // Each leaf and its handrails share a frame. The other sections
        // are square to the channel, including the lantern standards.
        for (var partGroup: i32 = 0; partGroup < 8; partGroup++) {
            var origin: vec3f = vec3f(0.0);
            var u: vec3f = vec3f(side,0.0,0.0);
            var v: vec3f = vec3f(0.0,1.0,0.0);
            var w: vec3f = vec3f(0.0,0.0,1.0);
            var lo: vec3f = vec3f(2.08,-1.56,-36.08);
            var hi: vec3f = vec3f(6.66,2.23,48.08);
            var parts: i32 = 12;
            if (partGroup == 1) {
                origin.z = -11.39;
                u = vec3f(0.98006658*side,0.0,-0.19866933);
                w = vec3f(0.19866933*side,0.0,0.98006658);
                lo = vec3f(-0.04,-0.94,-0.391);
                hi = vec3f(6.01,2.45,0.391);
                parts = 22;
            } else if (partGroup == 7) {
                // The closing walls face each other across the valley.
                if (side*(eye.z-6.0)+max(0.0,side*ray.z*depth) < 39.99) { continue; }
                origin.z = 6.0;
                w.z = side;
                lo = vec3f(-6.66,-1.56,39.99);
                hi = vec3f(6.66,2.66,42.07);
                parts = 41;
            } else if (partGroup >= 2) {
                var z: f32 = 15.76+13.52*f32(partGroup-4);
                var y: f32 = 2.083;
                if (partGroup == 2) { z = -24.47; }
                if (partGroup == 3) { z = -10.95; y = 2.363; }
                origin = vec3f(side*4.54,y,z);
                lo = vec3f(-0.225,-1.42,-0.225);
                hi = vec3f(0.225,0.331,0.225);
                parts = 5;
            }
            var rel: vec3f = eye-origin;
            var o: vec3f = vec3f(dot(rel,u),rel.y,dot(rel,w));
            var d: vec3f = vec3f(dot(ray,u),ray.y,dot(ray,w));
            var inv: vec3f = (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
            var t0: vec3f = (lo-o)*inv;
            var t1: vec3f = (hi-o)*inv;
            var enter: vec3f = min(t0,t1);
            var leave: vec3f = max(t0,t1);
            var first: f32 = max(0.0,max(enter.x,max(enter.y,enter.z)));
            if (first >= min(depth,min(leave.x,min(leave.y,leave.z)))) { continue; }
            for (var k: i32 = 0; k < parts; k++) {
                var c: vec3f = vec3f(0.0);
                var b: vec3f = vec3f(0.0);
                var kind: f32 = 0.0;
                var rod: vec3f = u;
                var up: vec3f = v;
                var localEye: vec3f = o;
                var reciprocal: vec3f = inv;
                if (partGroup == 0) {
                    // Bank, coping and backing course against the old walls.
                    if (k == 0) { c = vec3f(5.41,-0.24,-19.32); b = vec3f(1.24,1.3,16.74); }
                    if (k == 1) { c = vec3f(5.41,-0.135,30.33); b = vec3f(1.24,1.405,17.73); }
                    if (k == 2) { c = vec3f(5.94,-0.135,5.01); b = vec3f(0.71,1.405,7.82); }
                    if (k == 3) { c = vec3f(4.356,1.073,-19.32); b = vec3f(0.231,0.057,16.74); }
                    if (k == 4) { c = vec3f(4.356,1.283,30.33); b = vec3f(0.231,0.057,17.73); }
                    if (k == 5) { c = vec3f(4.79,0.23,-3.137); b = vec3f(0.65,1.708,0.613); }
                    if (k == 6) { c = vec3f(4.79,0.39,13.21); b = vec3f(0.65,1.818,0.636); }
                    if (k == 7) { c = vec3f(4.611,0.16,-12.29); b = vec3f(0.638,1.53,0.594); }
                    if (k == 8) { c = vec3f(4.32,-0.413,-1.47); b = vec3f(0.164,1.06,1.13); }
                    if (k > 8 && side > 0.0) { break; }
                    if (k == 9) { c = vec3f(3.303,-0.31,-6.74); b = vec3f(1.21,1.129,2.696); }
                    if (k == 10) { c = vec3f(3.303,-0.25,-9.681); b = vec3f(1.21,1.19,0.275); }
                    if (k == 11) { c = vec3f(3.303,-0.19,-10.292); b = vec3f(1.21,1.25,0.372); }
                } else if (partGroup == 1) {
                    // Oak boards and paired horizontal walers. Keep the
                    // iron straps and the raking brace proud of both faces.
                    kind = 1.0;
                    if (k == 0) { c = vec3f(2.149,0.39,0.0); b = vec3f(2.141,1.236,0.122); }
                    if (k >= 1 && k <= 3) {
                        c = vec3f(2.15,0.171+0.687*f32(k-1),0.0);
                        b = vec3f(2.137,0.089,0.245);
                        kind = 2.0;
                    }
                    if (k == 4 || k == 5) {
                        // Capstan balance beams run back over the hinges.
                        c = vec3f(2.259,1.723,0.0);
                        b = vec3f(2.263,0.081,0.31);
                        if (k == 5) { c = vec3f(4.53,1.862,0.0); b = vec3f(1.461,0.105,0.128); }
                        kind = 2.0;
                    }
                    if (k >= 6 && k <= 9) {
                        c = vec3f(0.103+1.334*f32(k-6),0.554,0.0);
                        b = vec3f(0.079,1.158,0.282);
                        kind = 3.0;
                    }
                    if (k == 10 || k == 11) {
                        var tilt: f32 = 0.336;
                        rod = cos(tilt)*u+sin(tilt)*v;
                        up = cos(tilt)*v-sin(tilt)*u;
                        var pivot: vec3f = vec3f(2.143,0.816,0.0);
                        var a: vec3f = o-pivot;
                        localEye = vec3f(dot(a.xy,vec2f(cos(tilt),sin(tilt))),dot(a.xy,vec2f(-sin(tilt),cos(tilt))),a.z);
                        var slope: vec3f = vec3f(dot(ray,rod),dot(ray,up),d.z);
                        reciprocal = (2.0*step(vec3f(0.0),slope)-vec3f(1.0))/max(abs(slope),vec3f(1e-8));
                        c = vec3f(0.0,0.0,0.187*f32(2*k-21));
                        b = vec3f(2.075,0.081,0.082);
                        kind = 2.0;
                    }
                    if (k >= 12) {
                        c = vec3f(0.09+0.578*f32(k-12),2.08,-0.206);
                        b = vec3f(0.023,0.329,0.023);
                        if (k >= 20) {
                            c = vec3f(2.113,2.091+0.306*f32(k-20),-0.206);
                            b = vec3f(2.049,0.026,0.026);
                        }
                        kind = 3.0;
                    }
                } else if (partGroup == 7) {
                    // The stone headwall returns into the bank on both sides.
                    // The grilles sit behind its face, ahead of the dark throat.
                    kind = 5.0;
                    if (k == 0) { c = vec3f(0.0,0.168,40.962); b = vec3f(4.51,1.708,0.766); }
                    if (k == 1) { c = vec3f(0.0,0.164,41.805); b = vec3f(4.51,1.704,0.255); }
                    if (k == 2) { c = vec3f(0.0,1.929,41.078); b = vec3f(4.561,0.072,0.975); }
                    if (k == 3 || k == 4) {
                        c = vec3f(5.552*f32(2*k-7),0.039,41.302);
                        b = vec3f(1.068,1.579,0.758);
                    }
                    if (k == 5 || k == 6) {
                        c = vec3f(5.552*f32(2*k-11),1.663,41.269);
                        b = vec3f(1.098,0.07,0.79);
                    }
                    if (k >= 7 && k < 15) {
                        var pier: f32 = 1.34*f32(2*((k-7)%4)-3);
                        c = vec3f(pier,0.218,40.29);
                        b = vec3f(0.211,1.755,0.241);
                        if (k >= 11) { c = vec3f(pier,2.08,40.422); b = vec3f(0.294,0.113,0.408); }
                    }
                    if (k >= 15) {
                        kind = 3.0;
                        if (k < 17) {
                            c = vec3f(0.0,2.293+0.311*f32(k-15),40.517);
                            b = vec3f(4.04,0.027,0.032);
                        } else if (k < 24) {
                            c = vec3f(1.34*f32(k-20),2.31,40.517);
                            b = vec3f(0.041,0.34,0.041);
                        } else if (k < 39) {
                            var slot: f32 = 2.68*f32((k-24)/5-1)+0.34*f32((k-24)%5-2);
                            c = vec3f(slot,0.521,40.591);
                            b = vec3f(0.042,1.122,0.047);
                        } else {
                            c = vec3f(0.0,0.541+0.614*f32(k-39),40.521);
                            b = vec3f(3.883,0.052,0.039);
                        }
                    }
                } else {
                    kind = 3.0;
                    if (k == 0) { c.y = -0.794; b = vec3f(0.043,0.621,0.043); }
                    if (k == 1) { c.y = -0.233; b = vec3f(0.162,0.049,0.162); }
                    if (k == 2) { b = vec3f(0.136,0.192,0.136); kind = 4.0; }
                    if (k == 3) { c.y = 0.228; b = vec3f(0.184,0.043,0.184); }
                    if (k == 4) { c.y = 0.291; b = vec3f(0.096,0.033,0.096); }
                }
                var a0: vec3f = (c-b-localEye)*reciprocal;
                var a1: vec3f = (c+b-localEye)*reciprocal;
                var nearT: vec3f = min(a0,a1);
                var farT: vec3f = max(a0,a1);
                var start: f32 = max(nearT.x,max(nearT.y,nearT.z));
                var stop: f32 = min(depth,min(farT.x,min(farT.y,farT.z)));
                if (start < 0.0001 || start >= stop) { continue; }
                var n: vec3f = rod;
                if (nearT.y > nearT.x) { n = up; }
                if (nearT.z > max(nearT.x,nearT.y)) { n = w; }
                if (partGroup == 7 && k == 0) {
                    // Subtract a vaulted passage from the slab. Inside the
                    // opening, solve for the nearer reveal or curved soffit.
                    var q: vec2f = o.xy+d.xy*start;
                    q -= vec2f(2.68*clamp(floor(q.x/2.68+0.5),-1.0,1.0),0.59);
                    var radius: f32 = 0.97;
                    if (sq(q.x)+sq(max(0.0,q.y)) < sq(radius)) {
                        var exitQ: vec2f = q+d.xy*(stop-start);
                        if (sq(exitQ.x)+sq(max(0.0,exitQ.y)) < sq(radius)) { continue; }
                        var signX: f32 = 2.0*step(0.0,d.x)-1.0;
                        var span: f32 = (signX*radius-q.x)*inv.x;
                        if (q.y+d.y*span <= 0.0) {
                            n = -signX*u;
                        } else {
                            var a: f32 = dot(d.xy,d.xy);
                            var crossQ: f32 = q.x*d.y-q.y*d.x;
                            var root: f32 = sqrt(max(0.0,sq(radius)*a-sq(crossQ)));
                            span = (root-dot(q,d.xy))/max(a,1e-16);
                            var radial: vec2f = q+d.xy*span;
                            n = -(radial.x*u+radial.y*v)/radius;
                        }
                        start += span;
                        if (start >= stop) { continue; }
                    }
                }
                depth = start;
                tag = kind;
                normal = n*(1.0-2.0*step(0.0,dot(ray,n)));
                grainU = rod;
                grainV = up;
                local = (localEye-c)+vec3f(dot(rod,ray),dot(up,ray),d.z)*start;
                unitBox = local/b;
                wickIndex = f32(partGroup)+side;
            }
        }
    }
    if (tag < 0.0) { return hit; }
    var p: vec3f = eye+depth*ray;
    var n: vec3f = normal;
    var tint: vec3f = vec3f(0.0);
    var wet: f32 = 0.0;
    var metal: f32 = 0.0;
    var ao: f32 = 1.0;
    if (tag == 4.0) {
        var frame: vec3f = abs(unitBox);
        var pane: f32 = min(frame.x,frame.z);
        var fret: f32 = 1.0-smoothstep(0.033,0.067,abs(pane-0.55+0.15*unitBox.y));
        var rim: f32 = smoothstep(0.78,0.94,max(frame.y,pane));
        var wick: f32 = bell(length(vec2f(pane,0.71*unitBox.y))*4.11);
        var rain: f32 = noise2(vec2f(p.x+p.z,p.y)*63.1);
        var glass: vec3f = mix(vec3f(0.891,0.237,0.029),vec3f(1.0,0.751,0.331),rain);
        return vec4f(glass*flame(wickIndex)*(0.54+5.93*wick)*(1.0-0.91*rim)*(1.0-0.66*fret),depth);
    }
    if (tag == 0.0 || tag == 5.0) {
        // Turn the weathered ashlar back on itself between courses,
        // leaving the splash line fixed to the lock water level.
        var across: vec3f = vec3f(0.0,0.0,1.0);
        var rise: vec3f = vec3f(0.0,1.0,0.0);
        if (abs(normal.z) > 0.9) { across = vec3f(1.0,0.0,0.0); }
        if (abs(normal.y) > 0.9) { rise = vec3f(1.0,0.0,0.0); }
        var st: vec2f = vec2f(dot(across,p),dot(rise,p));
        if (abs(normal.z) > 0.9) { st.x += 6.53; }
        if (abs(normal.y) > 0.9) { st.y += 6.57-10.36*step(0.0,st.y); }
        if (tag == 5.0 && abs(normal.z) < 0.001) {
            if (normal.y < -0.001 && p.y < 1.61 && abs(p.x) < 3.89) {
                across = vec3f(0.0,0.0,1.0);
                rise = vec3f(normal.y,-normal.x,0.0);
                st = vec2f(p.z,2.1+atan2(normal.x,-normal.y));
            } else if (abs(normal.y) > 0.9) {
                across = vec3f(1.0,0.0,0.0);
                rise = vec3f(0.0,0.0,sign(p.z-6.0));
                st = vec2f(p.x+6.53,abs(p.z-6.0)-39.21);
            }
        }
        var repeatU: f32 = fract((st.x+0.21)/25.8);
        st.x = 12.9-abs(25.8*repeatU-12.9);
        if (repeatU > 0.5) { across = -across; }
        var texel: vec2f = vec2f(28.0,81.0)+st*70.0;
        var stone: vec4f = reliefAt(texel);
        var du: vec2f = vec2f(0.894,0.0);
        var chisel: vec2f = vec2f(reliefAt(texel+du).x-reliefAt(texel-du).x,reliefAt(texel+du.yx).x-reliefAt(texel-du.yx).x);
        var m: vec4f = mineral(st*0.67);
        var s: vec4f = mineral(st*3.19);
        var bump: vec2f = chisel*32.61+vec2f(s.x-0.50,s.y-0.49)*0.891;
        n = normalize(normal+bump.x*across+bump.y*rise);
        var seed: f32 = stone.w;
        var splash: f32 = smoothstep(level()+0.05,level()+0.85,p.y);
        var moss: f32 = stone.z*(0.571+0.416*uniforms.weather);
        tint = mix(vec3f(0.042,0.044,0.056),vec3f(0.268,0.27,0.289),sat(0.75*s.x+0.65*m.y-0.42+0.42*seed));
        tint = mix(tint,vec3f(0.24,0.23,0.17),smoothstep(0.62,0.88,fract(seed*7.41)*0.6+m.z*0.4)*0.35);
        tint = mix(tint,vec3f(0.166,0.221,0.016)*(0.55+1.15*sq(s.y)),moss);
        ao = (0.281+0.719*stone.y)*(0.489+0.671*seed)*(0.51+0.78*s.w)*(0.52+0.48*splash);
        wet = sat((m.x-0.38)*2.5+0.48+0.32*normal.y+0.28*(s.w-0.5)+0.336*(1.0-splash));
        if (tag == 5.0 && abs(normal.z) > 0.9 && abs(abs(p.z-6.0)-40.196) < 0.01) {
            // The joints in the dressed stone arch radiate from its spring line.
            var q: vec2f = vec2f(p.x-2.68*clamp(floor(p.x/2.68+0.5),-1.0,1.0),p.y-0.59);
            var r: f32 = length(q);
            var band: f32 = (1.0-smoothstep(1.211,1.252,r))*smoothstep(-0.02,0.0,q.y);
            var angle: f32 = atan2(q.x,max(q.y,0.001))*4.138+0.5;
            var joint: f32 = smoothstep(0.017,0.103,0.5-abs(fract(angle)-0.5));
            var face: f32 = 0.91+0.42*hashCell(vec2i(vec2f(floor(angle),floor(p.x/2.68+0.5))));
            tint = mix(tint,vec3f(0.192,0.207,0.241)*face*(0.52+0.88*s.x),band);
            ao = mix(ao,(0.17+0.71*joint)*(0.57+0.81*s.w),band);
        }
        if (normal.y > 0.9) {
            var film: f32 = smoothstep(0.414,0.56,0.51*m.x+0.41*m.y+0.13*s.y);
            n = normalize(mix(n,normal,0.78*film));
            ao *= 0.82-0.289*film;
            wet = max(wet,film);
        }
    } else {
        var uv: vec2f = local.xy;
        if (tag == 2.0) { uv = local.yx; }
        var oak: vec4f = mineral(uv+vec2f(0.39*p.x,0.12*p.z));
        var grit: vec4f = mineral(uv*5.79);
        var edge: f32 = max(abs(unitBox.y),abs(unitBox.x));
        var chip: f32 = smoothstep(0.98,0.998,edge);
        tint = mix(vec3f(0.037,0.019,0.011),vec3f(0.231,0.127,0.071),smoothstep(0.291,0.717,oak.z));
        ao = 0.57+0.79*grit.w;
        wet = smoothstep(0.27,0.91,oak.x+oak.y*0.49);
        n = normalize(normal+grainU*(oak.z-0.5)*0.37+grainV*(grit.y-0.5)*0.23);
        if (tag == 1.0) {
            var board: f32 = (local.x+2.141)*5.138;
            var seam: f32 = fract(board)-0.5;
            var bevel: f32 = smoothstep(0.428,0.494,abs(seam));
            ao *= (1.0-0.81*bevel)*(0.53+0.68*hashCell(vec2i(vec2f(floor(board),sign(p.x)))));
            n = normalize(n+grainU*sign(seam)*bevel*0.47);
        }
        if (tag == 3.0) {
            var rust: f32 = smoothstep(0.52,0.721,oak.y*0.591+grit.y*0.32+grit.w*0.111);
            tint = mix(vec3f(0.021,0.027,0.039),vec3f(0.437,0.137,0.011),rust);
            metal = 1.0;
            var bolt: vec2f = vec2f(local.x,fract(local.y*4.71)*0.211-0.105);
            var stud: f32 = 1.0-smoothstep(0.014,0.023,length(bolt));
            n = normalize(n+stud*(bolt.x*grainU+bolt.y*grainV)*35.0);
            ao *= 1.0-0.81*bell(173.0*(length(bolt)-0.021));
        }
        tint += vec3f(0.048,0.068,0.081)*chip;
        ao *= 0.52+0.48*smoothstep(level(),level()+0.47,p.y);
    }
    var color: vec3f = lit(p,n,ray,tint,wet,metal)*ao;
    var reflected: vec3f = reflect(ray,n);
    for (var hand: i32 = 0; hand < 2; hand++) {
        var s: f32 = 2.0*f32(hand)-1.0;
        var z: f32 = 15.76+13.52*clamp(round((p.z-15.76)/13.52),0.0,2.0);
        var y: f32 = 2.083;
        var j: f32 = 4.0+round((z-15.76)/13.52);
        if (p.z < 2.405) { z = -10.95; y = 2.363; j = 3.0; }
        if (p.z < -17.71) { z = -24.47; y = 2.083; j = 2.0; }
        var delta: vec3f = vec3f(4.54*s,y,z)-p;
        var r2: f32 = max(0.001,dot(delta,delta));
        var dir: vec3f = delta*inverseSqrt(r2);
        var bright: f32 = flame(j+s)*(1.0-smoothstep(4.71,6.73,abs(delta.z)));
        var light: vec3f = hue()*(2.41*bright/(0.139+r2+0.063*r2*r2));
        var spec: f32 = pow(sat(dot(reflected,dir)),29.0+117.0*metal);
        color += light*(tint*(0.19+1.41*sat(dot(n,dir)))+vec3f(spec*(0.391+1.31*wet+0.19*metal)));
        if (tag == 0.0 && normal.y > 0.9) {
            var glimmer: f32 = pow(sat(dot(reflected,dir)),73.0);
            color += hue()*bright*wet*glimmer*0.64;
        }
    }
    if (abs(p.z-6.0) > 40.19 && abs(p.x) < 3.89 && p.y < 1.61) {
        // Light falls away rapidly beneath the coping, behind the ironwork.
        var recess: f32 = smoothstep(40.196,41.55,abs(p.z-6.0));
        color *= 1.0-0.941*recess*(1.0-smoothstep(41.61,41.98,abs(p.z-6.0)));
    }
    return vec4f(color,depth);
}

fn solidsAt(eye: vec3f, ray: vec3f, limit: f32, record: vec3f) -> vec4f {
    var hit: vec3f = record;
    if (hit.y<0.0) {
        if (ray.y>0.0) {
            var slot: vec3f = eye+ray*((11.97-eye.z)/max(ray.z,0.0001));
            if (eye.z<11.97 && ray.z>0.0 && abs(slot.x-1.041)<0.109 && slot.y<4.29) { return vec4f(vec3f(1.347,0.453,0.073)*bell((slot.y-3.51)*1.39),limit); }
        }
        return vec4f(vista(ray),limit);
    }
    var p: vec3f = eye+hit.x*ray;

    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var st: vec3f = q/size;
    var key: f32 = origin.w;

    var edge: vec3f = size-abs(q);
    var normal: vec3f = u.xyz*sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz*sign(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*sign(q.z); }

    var n: vec3f = normal;
    var albedo: vec3f = vec3f(0.0);
    var metal: f32 = 0.0;
    var wet: f32 = 0.0;
    var ao: f32 = 1.0;
    var uv: vec2f = q.xy;
    if (abs(st.y)>0.99991) { uv = q.xz; }
    if (abs(st.x)>0.99991) { uv = q.zy; }
    var m: vec4f = mineral(uv+vec2f(7.733*f32(i)));
    var s: vec4f = mineral(uv*5.79);
    if (key==4.0) {
        var j: f32 = f32(i/9-11);
        var core: f32 = bell(length(vec2f(st.x+st.z*0.43,st.y*0.71))*4.113);
        var glass: vec3f = mix(vec3f(0.891,0.237,0.029),vec3f(1.0,0.751,0.331),m.y);
        var frame: vec3f = abs(st);
        var lip: f32 = min(max(frame.x,frame.y),min(max(frame.x,frame.z),max(frame.y,frame.z)));
        var rain: f32 = smoothstep(0.469,0.744,m.x+0.182*s.w);
        var wick: vec3f = glass*(0.32+5.93*core+0.277*rain)*(1.0-0.87*smoothstep(0.59,0.914,lip));
        var pane: f32 = min(frame.x,frame.z);
        var fret: f32 = 1.0-smoothstep(0.033,0.067,abs(pane-0.55+0.15*st.y));
        return vec4f(wick*flame(j)*(1.0-0.567*fret),hit.x);
    }
    if (key == 3.0) {
        var pos: vec2f = vec2f(p.z, p.y);
        var h: vec3f = vec3f(0.0, 0.0, 1.0);
        var j: vec3f = vec3f(0.0, 1.0, 0.0);
        if (abs(n.y) > 0.9) { pos = p.zx; j = vec3f(1.0, 0.0, 0.0); }
        if (abs(n.z) > 0.9) { pos = p.xy; h = vec3f(1.0, 0.0, 0.0); }
        if (abs(n.y)>0.9) { pos.y += 4.73-8.33*step(0.0,pos.y); }
        if (abs(n.z)>0.9) { pos.x += 5.21; }
        if (pos.x < -0.36) { pos.x = -0.72-pos.x; h = -h; }
        var stoneloc: vec2f = vec2f(28.0,81.0)+pos*70.0;
        var velocity: vec2f = vec2f(dot(h,ray),dot(j,ray))*70.0;
        var rate: f32 = max(0.13,-dot(normal,ray));
        var span: f32 = min(min(0.061/rate,hit.z),limit-hit.x);
        var retreat: f32 = cutDepth(stoneloc,velocity,rate,span);
        hit.x += retreat;
        p += ray*retreat;
        stoneloc += velocity*retreat;
        var stone: vec4f = reliefAt(stoneloc);
        var stepUV: vec2f = vec2f(0.894,0.0);
        var chisels: vec2f = vec2f(reliefAt(stoneloc+stepUV).x-reliefAt(stoneloc-stepUV).x,
                            reliefAt(stoneloc+stepUV.yx).x-reliefAt(stoneloc-stepUV.yx).x);
        var mortar: f32 = stone.y;
        var seed: f32 = stone.w;
        var seed2: f32 = fract(seed*7.41);
        var moss: f32 = stone.z;
        var spot: vec2f = (stoneloc-vec2f(28.0,81.0))/70.0;
        m = mineral(spot*0.67);
        s = mineral(spot*3.19);
        var g: vec2f = chisels*32.61+vec2f(s.x-0.50,s.y-0.49)*0.891;
        n = normalize(n+g.x*h+g.y*j);
        var darkGranite: vec3f = vec3f(0.042, 0.044, 0.056);
        var paleGranite: vec3f = vec3f(0.268, 0.27, 0.289);
        var lichenTint: vec3f = vec3f(0.24, 0.23, 0.17);
        albedo = mix(darkGranite, paleGranite, sat(s.x * 0.75 + m.y * 0.65 - 0.42 + 0.42 * seed));
        albedo = mix(albedo, lichenTint, smoothstep(0.62, 0.88, seed2 * 0.6 + m.z * 0.4) * 0.35);
        albedo = mix(albedo, vec3f(0.166, 0.221, 0.016) * (0.55 + 1.15 * sq(s.y)), moss * (0.571+0.416*uniforms.weather));
        var splashDark: f32 = 0.52 + 0.48 * smoothstep(level() + 0.05, level() + 0.85, p.y);
        ao = (0.281 + 0.719 * mortar) * (0.489 + 0.671 * seed) * (0.51 + 0.78 * s.w) * splashDark;
        wet = sat((m.x - 0.38) * 2.5 + 0.48 + 0.32 * normal.y + 0.28 * (s.w - 0.5) + (1.0 - splashDark) * 0.7);
    } else {
        var grain: f32 = m.z;
        if (key==1.0) { grain = mineral(uv.yx).z; }
        albedo = mix(vec3f(0.037,0.019,0.011),vec3f(0.231,0.127,0.071),smoothstep(0.291,0.717,grain));
        ao = 0.57+0.79*s.w;
        wet = smoothstep(0.27,0.91,m.x+m.y*0.49);
        n = normalize(normal+u.xyz*(grain-0.5)*0.37+v.xyz*(s.y-0.5)*0.23);
        if (key==2.0) {
            metal = 1.0;
            var rust: f32 = smoothstep(0.52,0.721,m.y*0.591+s.y*0.32+s.w*0.111);
            albedo = mix(vec3f(0.021,0.027,0.039),vec3f(0.437,0.137,0.011),rust);
            if (size.y>1.0) {
                var bolt: vec2f = vec2f(abs(uv.x)-0.041,fract(uv.y*4.71)*0.211-0.105);
                var cap: f32 = 1.0-smoothstep(0.011,0.019,length(bolt));
                n = normalize(n+cap*(bolt.x*u.xyz+bolt.y*v.xyz)*61.0);
                ao *= 1.0-0.81*bell(173.0*(length(bolt)-0.021));
            }
        }
    }
    var c: vec3f = lit(p,n,ray,albedo,wet,metal)*ao;
    if (key==3.0) {
        var shade: f32 = bell((p.x+4.461)*3.77)*smoothstep(0.681,0.921,p.y);
        c *= 1.0-0.19*shade;
        if (p.x>3.91) {
            var runoff: f32 = smoothstep(0.41,0.78,mix(mineral(vec2f(p.z*0.81,p.y*0.138)).z,mineral(vec2f(p.z*0.56+0.059*m.x,p.y*0.491)).z,0.57*vistaMotion()));
            var side: f32 = smoothstep(1.32,3.17,p.y+runoff);
            c += vec3f(0.091,0.129,0.168)*side*(0.39+0.72*s.x)*sat(0.48+n.y);
            c = mix(c,vec3f(0.107,0.124,0.017)*(0.24+1.31*s.y),0.69*side*runoff);
            var crossLight: f32 = bell((p.y-1.539)*0.957)*bell((p.z-8.47)*0.421);
            c += hue()*uniforms.lamps*crossLight*(0.049+0.211*runoff)*sq(s.w+0.671*sat(n.y));
        }
        if (normal.y>0.9) {
            var puddle: f32 = smoothstep(0.414,0.56,0.51*m.x+0.41*m.y+0.13*s.y);
            c *= 0.68-0.331*puddle;
            var forward: vec3f = reflect(ray,normalize(vec3f(0.33*(s.y-0.5),1.0,0.48*(m.y-0.5))));
            for (var k: i32 = 0; k<3; k++) {
                var keyDir: vec3f = normalize(lampAt(f32(k))-p);
                var d: f32 = dot(keyDir,forward);
                c += hue()*(0.156*pow(sat(d),69.71)+1.581*pow(sat(d),191.1))*puddle;
            }
            var heat: f32 = bell((p.x+3.61)*3.1)*smoothstep(3.16,7.871,p.z);
            c += vec3f(0.021,0.039,0.061)*puddle+hue()*uniforms.lamps*heat*puddle*sq(s.w)*0.876;
            c *= 1.0-0.51*bell((p.x+3.428)*2.5)*bell((p.z-3.965)*2.43);
        } else {
            var leak: f32 = sq(sat((p.z-1.17)/8.71))*bell((p.y-1.611)*0.97);
            c += hue()*uniforms.lamps*(0.041+0.381*s.w)*leak*sq(sat(m.y+s.x-0.571));
        }
    }
    if (key<3.0 && p.z>10.49) {
        var wetEdge: f32 = exp(-min(max(edge.x,edge.y),min(max(edge.y,edge.z),max(edge.z,edge.x)))*73.0);
        c += vec3f(0.011,0.018,0.029)*(0.19+1.41*m.z+1.784*wetEdge);
        var runnel: f32 = bell((p.y-1.645-1.311*floor((p.y-0.994)/1.311))*23.1);
        c += vec3f(0.081,0.126,0.162)*runnel*(0.24+0.83*s.x)*wet;
    }
    if (p.z>11.37 && p.z<12.53) {
        var crack: f32 = abs(p.x-1.041);
        c += hue()*(1.89*bell(crack*43.0)+0.163*bell(crack*6.1))*bell((p.y-3.451)*1.631);
    }
    return vec4f(c,hit.x);
}

// Each lintel has its own lip. The lowest outlets feed the wave
// surface and the ballistic particles with the same launch conditions.
fn spill(k: i32, tier: i32) -> vec4f {
    var wing: f32 = 1.0;
    if (k%2==0) { wing = -1.0; }
    var along: f32 = 0.834-0.097*wing+0.057*f32(tier);
    if (k>=2) { along = 2.42+0.118*wing; }
    if (k>=4) { along = 1.418+0.137*wing; }
    if (k>=6) { along = 2.891+0.051*wing; }
    var lip: f32 = 0.703-0.134*f32(tier);
    var angle: f32 = 0.213+0.011*uniforms.pressure+0.0017*sin(2.0*tide());
    var y: f32 = 1.645+1.311*f32(tier);
    var x: f32 = 1.041+wing*(0.009+0.021*uniforms.pressure+cos(angle)*along-sin(angle)*lip);
    var z: f32 = 11.97-sin(angle)*along-cos(angle)*lip;
    var v: f32 = 0.094+uniforms.pressure*(0.097+0.063*sin(17.91*f32(k)));
    if (tier==0) { v = 0.428+uniforms.pressure*(0.514+0.257*sin(17.91*f32(k))); }
    if (k==8) { x = 1.041; z = 11.281; y = 2.471; }
    return vec4f(x,y,z,v);
}
fn outlet(k: i32) -> vec4f { return spill(k,0); }

// Vertical noise is periodic in flight time. The water speeds up
// under gravity and every filament passes continuously through wrap.
fn ribbon(x: f32, y: f32, cycle: f32) -> f32 {
    var p: vec2f = vec2f(x,y);
    var a: vec2f = floor(p);
    var b: vec2f = a+vec2f(1.0);
    a.y -= cycle*floor(a.y/cycle);
    b.y -= cycle*floor(b.y/cycle);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}
// In a cross-section normal to the lintel, the stream follows
// (height, depth) = (lipY - 4.905*t*t, lipZ - speed*t).
// Either crossing may be visible. Recover the smaller root by product
// to avoid cancellation on steep views, including the linear limit.
fn cascadeTimes(rel: vec2f, dir: vec2f, speed: f32) -> vec2f {
    if (abs(dir.y)<0.0000001) {
        if (abs(dir.x)<0.0000001) { return vec2f(-1.0); }
        return vec2f(rel.y/speed,-1.0);
    }
    var h: f32 = rel.x*dir.y-rel.y*dir.x;
    var b: f32 = speed*dir.x;
    var disc: f32 = b*b+19.62*dir.y*h;
    if (disc<0.0) { return vec2f(-1.0); }
    var root: f32 = sqrt(disc);
    if (b<0.0) { root = -root; }
    var q: f32 = b+root;
    if (abs(q)<0.0000001) { return vec2f(0.0,-1.0); }
    return vec2f(q/(9.81*dir.y),-2.0*h/q);
}

fn cascade(eye: vec3f, ray: vec3f, hit: vec4f) -> vec3f {
    var motion: f32 = vistaMotion();
    var midZ: f32 = 10.932;
    var slope: f32 = 0.0;
    var guide: f32 = 0.0;
    var waterY: f32 = level();
    var stop: vec3f = eye+ray*hit.w;
    var lo: vec3f = min(eye,stop);
    var hi: vec3f = max(eye,stop);
    if (motion<=0.0) {
        if (ray.z<0.01 || eye.z+hit.w*ray.z<8.77) { return hit.rgb; }
        slope = ray.y/ray.z;
        guide = eye.y+slope*(midZ-eye.z);
        if (guide>4.52+abs(slope) || guide<waterY-0.29-abs(slope)) { return hit.rgb; }
    } else if (hit.w<=0.0 || hi.z<8.77 || lo.z>12.20 || hi.y<waterY-0.29 || lo.y>4.52 || hi.x< -3.8 || lo.x>5.9) {
        return hit.rgb;
    }
    var mistCloud: f32 = 0.0;
    var veilAcc: f32 = 0.0;
    var threadAcc: f32 = 0.0;
    var c: vec3f = hit.rgb;
    var curT: f32 = tide();
    var angle: f32 = 0.213+0.011*uniforms.pressure+0.0017*sin(2.0*curT);
    var tilt: f32 = motion*sin(angle)/cos(angle);
    var lipDepth: f32 = motion*0.027/cos(angle);
    for (var strand: i32 = 0; strand < 19; strand++) {
        var tier: i32 = 0;
        var k: i32 = strand;
        if (strand >= 9) { tier = 1; k = strand-9; }
        if (strand >= 13) { k += 2; }
        if (strand >= 15) { tier = 2; k = strand-15; }
        if (strand >= 17) { k += 4; }
        var baseY: f32 = waterY;
        if (tier>0) { baseY = 0.334+1.311*f32(tier); }
        if (motion<=0.0) {
            if (tier>0 && (guide<baseY-abs(slope)-0.071 || guide>baseY+1.393+abs(slope))) { continue; }
            if (tier==0 && guide>2.48+abs(slope)) { continue; }
        } else if (hi.y<baseY-0.063) { continue; }
        var p: vec4f = spill(k,tier);
        var id: f32 = f32(strand);
        var times: vec2f = vec2f(-1.0);
        var rel: vec2f = p.yz-eye.yz;
        var dir: vec2f = ray.yz;
        var speed: f32 = p.w;
        var grazing: f32 = 0.0;
        var count: i32 = 1;
        if (motion<=0.0) {
            var a: f32 = p.w*slope;
            var h: f32 = p.y-eye.y-slope*(p.z-eye.z);
            var disc: f32 = a*a+19.62*h;
            if (disc<=0.0) { continue; }
            times = vec2f((a+sqrt(disc))/9.81,-1.0);
        } else {
            if (lo.y>p.y+0.06 || hi.x<p.x-2.17 || lo.x>p.x+2.17) { continue; }
            // Follow each angled crossbar across its full width. Bridge the
            // lip to the wood while keeping the original basin impact point.
            if (k!=8) {
                var wing: f32 = tilt;
                if (k%2==0) { wing = -tilt; }
                var duration: f32 = sqrt((p.y-baseY)/4.905);
                rel = vec2f(rel.x,rel.y+lipDepth+wing*(p.x-eye.x));
                dir = vec2f(ray.y,ray.z+wing*ray.x);
                speed += lipDepth/duration;
            }
            times = cascadeTimes(rel,dir,speed);
            grazing = 1.0-smoothstep(0.025,0.14,length(dir));
            count = 2;
            if (grazing>0.0) { count = 3; }
        }
        for (var face: i32 = 0; face < count; face++) {
            var floorY: f32 = baseY;
            var t: f32 = times.x;
            var d: f32 = 0.0;
            var coverage: f32 = 1.0-grazing;
            if (motion<=0.0) {
                var z: f32 = p.z-p.w*t;
                d = (z-eye.z)/ray.z;
                if (t<=0.0) { continue; }
            } else if (face==2) {
                // A ray along the lip sees the stream's cross-section.
                d = (p.x-eye.x)/ray.x;
                var delta: vec2f = rel-dir*d;
                t = sqrt(max(0.0,delta.x)/4.905);
                var gap: f32 = length(delta-vec2f(4.905*t*t,speed*t));
                coverage = grazing*(1.0-smoothstep(0.017,0.055+0.043*t,gap));
            } else {
                if (face==1) {
                    t = times.y;
                    if (dir.x>=0.0 && dir.y>0.0) { coverage *= motion; }
                    coverage *= smoothstep(0.0,0.007,abs(times.x-times.y));
                }
                if (t<0.0 || t>0.80 || coverage<=0.0) { continue; }
                var displacement: vec2f = rel-vec2f(4.905*t*t,speed*t);
                d = dot(displacement,dir)/max(dot(dir,dir),0.0000001);
            }
            if (coverage<=0.0 || d<=0.0 || d>hit.w) { continue; }
            var y: f32 = p.y-4.905*t*t;
            var fallSpread: f32 = 0.094*t;
            if (tier==0) { fallSpread = 0.274*t; }
            var span: f32 = 0.436+fallSpread+0.104*cos(id*5.31);
            if (k>5) { span = 0.097+fallSpread; }
            if (k==2 || k==3) { span += 0.132; }
            var x: f32 = (eye.x+ray.x*d-p.x)/span;
            if (abs(x)>2.4) { continue; }
            var wavelet: f32 = 0.043*sin(6.11*x+id+curT*3.0)+0.019*sin(22.31*x+4.0*curT);
            floorY += wavelet;
            if (y<floorY) { continue; }
            var aboveWater: f32 = (y - floorY) * 1.91;
            var puff: f32 = noise2(vec2f(x * 2.4 + 0.24 * sin(curT * 2.0 + id), aboveWater * 3.8 + 0.48 * cos(curT * 3.0)));
            var mistStrength: f32 = 1.0;
            if (tier>0) { mistStrength = 0.31; }
            mistCloud += coverage*(mistStrength*bell(aboveWater * (1.35 - 0.92 * puff)) * bell(x * 0.72) * (0.27 + 0.73 * puff));

            var u: f32 = x+0.023*sin(13.17*t+id+2.0*curT)+0.041*t*cos(3.0*curT+7.87*x);
            var bank: f32 = 1.0-smoothstep(0.061,1.09,abs(u));
            var lane: f32 = 12.4*u+id*17.44;
            var fall: f32 = t*0.431-fract(uniforms.time);
            var run: f32 = ribbon(lane*0.763,fall*11.0,11.0);
            var spine: f32 = noise2(vec2f(lane*0.591,id+1.314*t));
            var thread: f32 = ribbon(lane*1.67+0.461*run,fall*19.0,19.0);
            var drops: f32 = ribbon(lane*2.17+0.38*thread,fall*53.0,53.0);
            var env: f32 = bank*(0.064+0.936*smoothstep(0.397,0.723,spine+0.371*(run-0.5)));
            var splash: f32 = bell((y-2.87)*6.71)*step(3.319,p.y)+bell((y-1.57)*5.44)*step(2.117,p.y);
            var aerated: f32 = smoothstep(0.312,0.773,0.54*thread+0.46*run+0.29*(spine-0.49));
            var spray: f32 = smoothstep(floorY,floorY+0.061,y);
            veilAcc += coverage*(env*(0.023+0.167*aerated+0.123*t)*spray);
            threadAcc += coverage*(env*(0.079*aerated+0.263*sq(thread)+0.931*pow(drops,5.0)+0.178*exp(-9.17*t))*spray);
            var crash: f32 = (1.0-smoothstep(0.0,0.157,y-floorY))*bank;
            var lip: f32 = (1.0-smoothstep(0.0,0.043,p.y-y))*bank;
            threadAcc += coverage*((crash*0.51+lip*0.641)*sq(drops+0.21*thread));
            var shelf: f32 = bell((y-floorY)*13.71)*bank;
            threadAcc += coverage*(shelf*(0.239+0.467*sq(drops))*(0.41+0.74*run));
            mistCloud += coverage*(0.693*shelf*(0.41+thread));
            mistCloud += coverage*(splash*bell(x*1.061)*puff*0.431+0.453*crash*(0.36+run));
        }
    }
    var mistTint: vec3f = vec3f(0.29, 0.45, 0.63) + hue() * 0.12 * uniforms.lamps;
    var bounced: vec3f = vec3f(0.0);
    if (motion<1.0 && ray.z>=0.01 && eye.z<midZ && stop.z>=8.77) {
        var along: f32 = eye.x+ray.x*(midZ-eye.z)/ray.z;
        guide = eye.y+(ray.y/ray.z)*(midZ-eye.z);
        bounced = hue()*uniforms.lamps*bell((along-1.041)*1.31)*bell((guide-2.731)*1.417);
    }
    if (motion>0.0) {
        // Test the amber glow against the same visible segment as the water.
        var slit: vec3f = vec3f(1.041,2.731,midZ)-eye;
        var along: f32 = dot(slit,ray);
        var delta: vec3f = (slit-along*ray)*vec3f(1.31,1.417,1.417);
        var visible: f32 = smoothstep(0.0,0.07,along)*smoothstep(0.0,0.07,hit.w-along);
        bounced = mix(bounced,hue()*uniforms.lamps*exp(-dot(delta,delta))*visible,motion);
    }
    var outCol: vec3f = mix(c+0.126*bounced, mistTint, sat(veilAcc * 0.68 + mistCloud * 0.253));
    outCol += vec3f(0.84, 0.98, 1.24) * sat(threadAcc);
    return outCol;
}

fn sparkle(eye: vec3f, ray: vec3f, hit: vec4f) -> vec3f {
    var c: vec3f = cascade(eye,ray,hit);
    for (var k: i32 = 0; k < 3; k++) {
        var j: f32 = f32(k);
        var lamp: vec3f = lampAt(j)-eye;
        var u: f32 = dot(lamp,ray);
        if (u<0.0 || u-0.211>hit.a) { continue; }
        var d: f32 = length(ray*u-lamp);
        c += hue()*flame(j)*(bell(d*2.1)*0.131+0.017*bell(d*0.91));
    }
    return c;
}

fn basinUV(p: vec2f) -> vec2f { return p*40.0+vec2f(196.0,18.0); }

// Coordinates passed to waterAt stay in the chamber's units so that
// the slope taps keep a fixed separation across changes of cell size.
fn canalGrid(texel: vec2f) -> vec2f {
    var row: f32 = texel.y;
    if (row < -256.0) { row = -160.0+(row+256.0)*0.25; }
    else if (row < -64.0) { row = -64.0+(row+64.0)*0.5; }
    else if (row > 768.0) { row = 672.0+(row-768.0)*0.25; }
    else if (row > 576.0) { row = 576.0+(row-576.0)*0.5; }
    return vec2f(texel.x,row);
}

// Clip to the wave slab, skip dry blocks, then solve the bilinear
// interface in the traversed cells, including tangential crests.
fn contact(eye: vec3f, ray: vec3f) -> f32 {
    var shifted: bool = rigChanged();
    if (ray.y >= 0.0 || (!shifted && ray.y >= -0.01)) { return 121.0; }
    var d: f32 = (eye.y-level()-0.121)/(-ray.y);
    var end: f32 = (eye.y-level()+0.121)/(-ray.y);
    var inv: vec2f = vec2f(1.0)/max(abs(ray.xz),vec2f(0.0000001));
    var side: vec2f = step(vec2f(0.0),ray.xz);
    if (shifted) {
        var along: vec2f = inv*(side*2.0-vec2f(1.0));
        var lower: vec2f = (vec2f(-4.456,-36.0)-eye.xz)*along;
        var upper: vec2f = (vec2f(4.26,48.0)-eye.xz)*along;
        var enter: vec2f = min(lower,upper);
        var leave: vec2f = max(lower,upper);
        d = max(max(0.0,d),max(enter.x,enter.y));
        end = min(min(end,121.0),min(leave.x,leave.y));
    }
    for (var k: i32 = 0; k < 2048; k++) {
        if (d > end+0.0001 || (!shifted && k >= 224)) { break; }
        var p: vec3f = eye+ray*d;
        var uv: vec2f = basinUV(p.xz);
        var back: vec2f = vec2f(0.0);
        var nudge: f32 = 0.000003;
        if (shifted) {
            uv = canalGrid(uv);
            // A ray exactly on a gridline enters the preceding cell when
            // travelling backwards. Offset the integer fetch, not the ray.
            back = (vec2f(1.0)-side)*step(fract(uv),vec2f(0.0));
            nudge = max(nudge,0.00000015*d);
        } else if (uv.x < 0.0 || uv.x >= 383.0 || uv.y < 0.0 || uv.y >= 511.0) { break; }
        var cell: vec2i = vec2i(floor(uv)-back)+vec2i(0,512);
        var rowScale: f32 = 1.0;
        if (cell.y < 352 || cell.y >= 1184) { rowScale = 4.0; }
        else if (cell.y < 448 || cell.y >= 1088) { rowScale = 2.0; }
        var high: f32 = textureLoad(crestTex,cell/vec2i(8),0).x;
        var blockEdge: vec2f = fract((uv-back)*0.125)+back*0.125;
        var nextBlock: vec2f = abs(side-blockEdge)*inv;
        var skip: f32 = 0.2*min(nextBlock.x,nextBlock.y*rowScale);
        if (p.y+ray.y*skip > high) {
            d += skip+nudge;
            continue;
        }
        var a: vec2f = fract(uv)+back;
        var nextCell: vec2f = abs(side-a)*inv;
        var span: f32 = 0.025*min(nextCell.x,nextCell.y*rowScale);
        var h: vec4f = textureLoad(cornersTex,cell,0);
        var bend: f32 = h.w-h.z-h.y+h.x;
        var grad: vec2f = vec2f(h.y-h.x,h.z-h.x);
        var c: f32 = p.y-h.x-dot(a,grad)-bend*a.x*a.y;
        var hit: f32 = d;
        if (c > 0.0) {
            var v: vec2f = 40.0*ray.xz/vec2f(1.0,rowScale);
            var b: f32 = ray.y-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
            var disc: f32 = b*b+4.0*bend*v.x*v.y*c;
            if (disc < 0.0) { d += span+nudge; continue; }
            var denom: f32 = sqrt(disc)-b;
            if (denom*span < 2.0*c) { d += span+nudge; continue; }
            hit = d+2.0*c/max(0.0000001,denom);
        }
        if (shifted) {
            var place: vec2f = eye.xz+ray.xz*hit;
            if (hit > end+0.0001 || ((place.y < -2.6 || place.y > 12.62) && abs(place.x) > 4.2)) { break; }
        }
        return hit;
    }
    return 121.0;
}

fn waterAt(texel: vec2f) -> vec4f {
    var p: vec2f = clamp(texel,vec2f(0.0),vec2f(382.999,510.999));
    if (rigChanged()) { p = clamp(canalGrid(texel),vec2f(0.0,-512.0),vec2f(382.999,1022.999)); }
    var i: vec2i = vec2i(floor(p))+vec2i(0,512);
    var f: vec2f = fract(p);
    var low: vec4f = mix(textureLoad(basinTex,i,0),textureLoad(basinTex,i+vec2i(1,0),0),f.x);
    var high: vec4f = mix(textureLoad(basinTex,i+vec2i(0,1),0),textureLoad(basinTex,i+vec2i(1,1),0),f.x);
    return mix(low,high,f.y);
}

// Resolve the same half-float ripple footprint with the linear sampler.
fn rippleTap(q: vec2f) -> vec4f {
    let p = clamp(abs(fract(q*0.179)*2.0-vec2f(1.0))*767.0,vec2f(0.0),vec2f(766.999));
    return textureSampleLevel(stoneTex,stoneSampler,(p+vec2f(0.5))/768.0,0.0);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var dist: f32 = contact(eye,ray);
    var record: vec3f = primary(eye,ray,dist);
    // A wide lens can reach behind the angular bins of the near plane.
    if (rigChanged() && rigFrame(ray).z<=0.0) { record = trace(eye,ray,dist); }
    var edgeHit: vec4f = moors(eye,ray,outerLock(eye,ray,vec4f(0.0,0.0,0.0,record.x)));
    if (edgeHit.a<record.x || record.y >= 0.0 || dist >= 121.0) {
        var hit: vec4f = edgeHit;
        if (edgeHit.a>=record.x) { hit = solidsAt(eye,ray,dist,record); }
        return vec4f(sparkle(eye,ray,hit),hit.a);
    }
    var p: vec3f = eye+ray*dist;
    var texel: vec2f = basinUV(p.xz);
    var current: vec4f = waterAt(texel);
    var e: vec2f = vec2f(0.92,0.0);
    var slope: vec2f = vec2f(waterAt(texel+e).x-waterAt(texel-e).x,waterAt(texel+e.yx).x-waterAt(texel-e.yx).x);
    var t: f32 = tide();
    var wash: f32 = current.y;
    var foam: f32 = current.z;
    var curl: f32 = current.w;
    var sampleUV: vec2f = p.xz*vec2f(1.14,3.19)+vec2f(0.23*cos(t),0.43*sin(t))+vec2f(0.149*curl);
    var sum: vec3f = vec3f(0.0);
    for (var tap: i32 = 0; tap < 2; tap++) {
        var small: vec4f = mineral(sampleUV);
        if (tap==1) { small = rippleTap(sampleUV); }
        var wave: vec2f = slope + (small.xy-vec2f(0.5))*(0.029+0.019*wash);
        var n: vec3f = normalize(vec3f(-wave.x,0.046,-wave.y));
        var r: vec3f = reflect(ray,n);
        var horizon: f32 = smoothstep(-0.181,0.033,r.y);
        r.y = max(0.001,r.y);
        r = normalize(r);
        var mirrorHit: vec4f = moors(p,r,outerLock(p,r,solidsAt(p,r,91.0,trace(p,r,91.0))));
        var sky: vec3f = sparkle(p,r,mirrorHit);
        var f: f32 = 0.12+0.84*pow(sat(1.0+dot(n,ray)),4.4);
        var basinBody: vec3f = mix(vec3f(0.003,0.021,0.039),vec3f(0.008,0.105,0.139),sat(0.43*curl+0.316*wash));
        var water: vec3f = mix(basinBody,sky,horizon*f*0.944);
        water += vec3f(0.018,0.163,0.208)*wash*(0.087+0.422*curl);
        var lace: f32 = bell(20.6*(small.x+0.286*small.z+foam*0.069-0.705));
        var bubbles: f32 = sat(foam*(0.21+1.29*small.x+1.19*small.w+0.911*lace));
        water = mix(water,vec3f(0.62,0.82,0.94)*(0.59+0.41*small.y),bubbles);
        water += vec3f(0.65,0.82,0.98)*wash*pow(sat(dot(r,normalize(vec3f(0.31,0.33,1.0)))),84.0);
        var slit: f32 = (1.041-p.x)/max(0.12,11.97-p.z);
        var fire: f32 = 2.61*bell(18.1*(r.x-slit*r.z))*bell(3.72*(r.y-0.317));
        for (var j: i32 = 0; j < 3; j++) {
            var key: vec3f = normalize(lampAt(f32(j))-p);
            fire += flame(f32(j))*pow(sat(dot(key,r)),62.0);
            var x: f32 = p.x+max(0.0,9.1-p.z)*r.x;
            fire += 1.047*bell(5.291*(x+1.711-0.76*f32(j)))*bell(3.9*(r.y-0.37));
        }
        // Keep reflected gate fire in the chamber, with glints along the other pounds.
        var chamber: f32 = smoothstep(-4.81,-0.61,p.z)*(1.0-smoothstep(11.77,13.51,p.z));
        fire *= chamber*mix(1.0,smoothstep(-0.21,0.29,r.z),vistaMotion());
        for (var k: i32 = 0; k < 5; k++) {
            var z: f32 = -10.95;
            if (k==1) { z = -24.47; }
            if (k==2) { z = 15.76; }
            if (k==3) { z = 29.28; }
            if (k==4) { z = 42.8; }
            var toLamp: vec3f = vec3f(4.54*sign(r.x),2.083+0.28*(1.0-step(0.5,f32(k))),z)-p;
            fire += (1.0-chamber)*pow(sat(dot(normalize(toLamp),r)),48.0)*6.9/(3.0+length(toLamp));
        }
        water += hue()*uniforms.lamps*fire*(0.067+2.167*small.x*small.w)*(1.0-bubbles);
        sum += water;
    }
    var water: vec3f = 0.5*sum;
    if (vistaMotion()>0.0) { water = mix(water,cascade(eye,ray,vec4f(water,dist)),vistaMotion()); }
    return vec4f(water,dist);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
