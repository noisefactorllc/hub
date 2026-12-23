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
    curl: f32,
    pulse: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var waveTex: texture_2d<f32>;
@group(0) @binding(3) var fluxTex: texture_2d<f32>;
@group(0) @binding(4) var poseTex: texture_2d<f32>;
@group(0) @binding(5) var boundsTex: texture_2d<f32>;
@group(0) @binding(6) var tilesTex: texture_2d<f32>;
@group(0) @binding(7) var solarTex: texture_2d<f32>;
@group(0) @binding(8) var cavityTex: texture_2d<f32>;
@group(0) @binding(9) var crestTex: texture_2d<f32>;

fn solarLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(solarTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(solarTex,a,0),textureLoad(solarTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(solarTex,a+vec2i(0,1),0),textureLoad(solarTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn landLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(landTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(landTex,a,0),textureLoad(landTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(landTex,a+vec2i(0,1),0),textureLoad(landTex,a+vec2i(1),0),f.x);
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

fn waveLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(waveTex,a,0),textureLoad(waveTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(waveTex,a+vec2i(0,1),0),textureLoad(waveTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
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

@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;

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

fn vaultAxes() -> mat3x3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var pitch: f32 = -0.117+0.037*(uniforms.approach-0.5);
    var yaw: f32 = 0.121+0.081*sin(t+0.352);
    var roll: f32 = 0.021*cos(2.0*t+0.21);
    var forward: vec3f = vec3f(-sin(yaw)*cos(pitch),-sin(pitch),cos(yaw)*cos(pitch));
    var right: vec3f = vec3f(cos(yaw),0.0,sin(yaw));
    var up: vec3f = cross(forward,right);
    return mat3x3f(cos(roll)*right+sin(roll)*up,cos(roll)*up-sin(roll)*right,forward);
}

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}
fn poolFrame() -> mat3x3f {
    // The reflection lookup and its inverse share this full rolled frame.
    let a = vaultAxes();
    var flip: vec3f = vec3f(1.0,-1.0,1.0);
    var w: f32 = rigBlend();
    var front: vec3f = normalize(mix(vec3f(0.0,0.0,1.0),flip*rigDirection(a[2],a[0],a[1],a[2]),w));
    var pole: vec3f = mix(vec3f(0.0,1.0,0.0),-flip*rigDirection(a[1],a[0],a[1],a[2]),w);
    var right: vec3f = normalize(cross(pole,front));
    return mat3x3f(right,cross(front,right),front);
}
fn poolFilm() -> vec2f {
    var size: vec2f = uniforms.resolution;
    var halfSize: vec2f = size/max(0.643*size.y,min(size.y,size.x*1.24));
    return mix(vec2f(1.3,0.6935),halfSize*(0.5*rigFov()/0.939)+vec2f(0.127),rigBlend());
}

fn camera() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = vec3f(0.721*(uniforms.travel-0.5)+0.13*cos(t),0.626+0.610*uniforms.altitude+0.097*sin(2.0*t),1.71*(uniforms.approach-0.5));
    if (rigChanged()) {
        let axes = vaultAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.85);
    }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(0.643*uniforms.resolution.y,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    if (rigChanged()) {
        let axes = vaultAxes();
        var rawRay: vec3f = axes*vec3f(film*rigFov(),0.939);
        return normalize(rigDirection(rawRay,axes[0],axes[1],axes[2]));
    }
    film = turn(film,0.021*cos(2.0*t+0.21));
    var yz: vec2f = turn(vec2f(film.y,0.939),-0.117+0.037*(uniforms.approach-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.121+0.081*sin(t+0.352));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn driftX(z: f32) -> f32 {
    return 0.269*z-0.86*sin(0.386*z)-0.387*cos(0.877*z-0.47)-0.162;
}
fn tunnel(p: vec3f) -> vec2f { return vec2f(p.x-driftX(p.z),1.367*(p.y-1.39)); }

// Pack the corner samples of every cell to interpolate with one lookup.
fn cavityHeight(uv: vec2f) -> f32 {
    var extent: vec2f = vec2f(textureDimensions(cavityTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var f: vec2f = fract(p);
    var c: vec4f = textureLoad(cavityTex,vec2i(p),0);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

// Polar angle without a transcendental per march step. Place the
// angular cut under the buried floor so carved pockets stay continuous.
fn bearing(p: vec2f) -> f32 {
    var a: vec2f = abs(p);
    var u: f32 = min(a.x,a.y)/max(0.0001,max(a.x,a.y));
    var w: f32 = u*u;
    var phi: f32 = u*(0.999866+w*(-0.330299+w*(0.180141+w*(-0.085133+w*0.020835))));
    if (a.y>a.x) { phi = 1.57079633-phi; }
    if (p.x<0.0) { phi = 3.14159265-phi; }
    return sign(p.y)*phi;
}
fn fieldUV(p: vec3f) -> vec2f {
    var m: vec2f = tunnel(p);
    var phi: f32 = 1.57079633+bearing(vec2f(m.y,-m.x));
    var reach: f32 = max(0.0,-p.z-1.16);
    var survey: f32 = p.z+reach*reach/(reach+0.38);
    survey += 0.71*reach*reach/(reach+0.94);
    return (vec2f((phi+1.57079633)*81.48733086,166.0*sqrt(max(0.0,survey+1.63)))+vec2f(1.0))/vec2f(514.0,1154.0);
}
// The cylindrical atlas contracts to a point on the vault axis.
// Project the end wall face-on, blending heights before intersection.
fn vaultWallUV(p: vec3f) -> vec2f {
    return vec2f(0.567,0.474)+p.xy*vec2f(0.041,0.032)+p.z*vec2f(0.009,-0.008);
}

fn vaultHeight(p: vec3f) -> f32 {
    if (p.z>=-4.13) { return cavityHeight(fieldUV(p)); }
    var h: f32 = cavityHeight(vaultWallUV(p));
    if (p.z<=-6.02) { return h; }
    return mix(h,cavityHeight(fieldUV(p)),smoothstep(-6.02,-4.13,p.z));
}

fn stone(p: vec3f) -> vec4f {
    if (p.z>=-4.13) { return landLinear(fieldUV(p)); }
    var rock: vec4f = landLinear(vaultWallUV(p));
    if (p.z<=-6.02) { return rock; }
    return mix(rock,landLinear(fieldUV(p)),smoothstep(-6.02,-4.13,p.z));
}
fn vaultRadius(v: vec2f, z: f32) -> f32 {
    if (z>=-4.1) { return length(v); }
    return length(vec3f(v,(z+4.1)*0.74));
}
fn hollow(p: vec3f) -> f32 {
    return vaultHeight(p)-vaultRadius(tunnel(p),p.z);
}
// The distance at which a ray enters the cave: over the pool, inside the rock
// face and before the far mouth. 0 for an eye in the cave, -1 for a miss.
fn vaultEntry(eye: vec3f, ray: vec3f) -> f32 {
    var d = 0.0;
    if (eye.y<0.0) {
        if (ray.y<0.0001) { return -1.0; }
        d = -eye.y/ray.y;
    }
    if (eye.z>32.3) {
        if (ray.z>-0.0001) { return -1.0; }
        d = max(d,(32.3-eye.z)/ray.z);
    }
    var a = d;
    for (var j = 0; j<48; j++) {
        var p = eye+ray*d;
        if (p.y< -0.001 || p.z>32.301 || d>90.0) { return -1.0; }
        var h = 7.9-vaultRadius(tunnel(p),p.z);
        if (h>0.0) { h = hollow(p); }
        if (h>0.0) {
            for (var k = 0; k<4 && j>0; k++) {
                var mid = 0.5*(a+d);
                if (hollow(eye+ray*mid)>0.0) { d = mid; } else { a = mid; }
            }
            return d;
        }
        a = d;
        d += max(0.036+0.012*d,-h*0.512);
    }
    return -1.0;
}

fn rockHit(eye: vec3f, ray: vec3f, endDist: f32) -> f32 {
    var a: f32 = 0.18;
    if (eye.y<0.0) { a = max(a,-eye.y/max(ray.y,0.01)); }
    var d: f32 = a;
    for (var j: i32 = 0; j<71; j++) {
        if (j>=46 && eye.y<0.0) { break; }
        var p: vec3f = eye+ray*d;
        if (d>endDist || p.z>32.3) { break; }
        var v: vec2f = tunnel(p);
        var r: f32 = vaultRadius(v,p.z);
        var h: f32 = 3.506-r;
        if (r>1.731) { h = vaultHeight(p)-r; }
        if (h<0.0) {
            for (var k: i32 = 0; k<4; k++) {
                var mid: f32 = 0.5*(a+d);
                if (hollow(eye+ray*mid)>0.0) { a = mid; } else { d = mid; }
            }
            return d;
        }
        if (d>=endDist) { break; }
        a = d;
        d = min(endDist,d+min(1.91,max(0.036+0.012*d,h*0.512)));
    }
    return min(d,endDist);
}

// Compress grazing angles into the same rows used by the moving lamp grid.
fn slopeOf(row: f32) -> f32 {
    if (!rigChanged()) { return row/128.0-0.5; }
    var s = row/128.0-1.0;
    return s/(1.0-abs(s));
}
fn rowOf(slope: f32) -> f32 {
    if (!rigChanged()) { return (slope+0.5)*128.0; }
    return (slope/(1.0+abs(slope))+1.0)*128.0;
}
fn lampAxis(eye: vec3f) -> vec2f {
    if (!rigChanged() || eye.z<4.5) { return vec2f(0.0,1.0); }
    var a = vaultAxes();
    return normalize(rigDirection(a[2],a[0],a[1],a[2]).xz+vec2f(0.0,0.00001));
}
fn lampFrame(p: vec3f, axis: vec2f) -> vec3f {
    return vec3f(p.x*axis.y-p.z*axis.x,p.y,p.x*axis.x+p.z*axis.y);
}

fn lights(eye: vec3f, ray: vec3f, start: f32, depth: f32, side: i32) -> vec4f {
    // Every pendant lies beyond the near end of the pool. The tile
    // grid is in world slopes from the moving eye, independent of roll.
    var axis = lampAxis(eye);
    var lane = lampFrame(ray,axis);
    if (lane.z<=0.00001) { return vec4f(0.0,0.0,0.0,depth); }
    var q: vec2f = lane.xy/lane.z;
    var row: i32 = i32(floor(rowOf(q.y)));
    var tile: i32 = i32(clamp(floor(q.x*14.0+20.0),0.0,39.0));
    if (row<0 || row>=256) { return vec4f(0.0,0.0,0.0,depth); }
    var offset: f32 = q.y-slopeOf(f32(row)+0.5);
    row += side*256;
    var footprint: f32 = 1.528/min(uniforms.resolution.y,1.24*uniforms.resolution.x);
    if (side==1) { footprint = 0.00487; }
    var wide = 1.0;
    if (rigChanged()) { wide = mix(1.0,sqrt(1.0+q.x*q.x),rigBlend()); }
    footprint *= wide;
    var lit: vec3f = vec3f(0.0);
    var t: f32 = tau();
    var closest: f32 = depth;
    for (var g: i32 = 0; g<5; g++) {
        if (g>=2 && axis.y==1.0 && 5.312+(f32(g)*2.0-2.0)*3.42>eye.z+depth*ray.z+1.01) { break; }
        var mask: vec4f = textureLoad(tilesTex,vec2i(tile+40*g,row),0);
        if (dot(mask,vec4f(1.0))<0.5) { continue; }
        for (var k: i32 = 0; k<4; k++) {
            var bits: u32 = u32(mask[k]);
            for (var j: i32 = 0; j<24; j++) {
                if (bits==0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var id: i32 = g*96+k*24+i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var p: vec4f = textureLoad(boundsTex,vec2i(id,row),0);
                var d: f32 = p.z/lane.z;
                if (d>depth+0.045 || d<start) { continue; }
                var dy: f32 = p.w+offset;
                var dx: f32 = (q.x-p.x-offset*p.y)/wide;
                var seed: f32 = hashCell(vec2i(vec2f(f32(id),31.0)));
                var height: f32 = dy*p.z;
                var thick: f32 = (0.0042+0.0054*seed)*(0.74+0.42*smoothstep(0.05,0.41,height))/p.z;
                var pitch: f32 = max(thick,footprint*0.584);
                var across: f32 = abs(dx)*inverseSqrt(1.0+sq(p.y/wide));
                var fiber: f32 = across/pitch;
                var line: f32 = (bell(fiber)+0.126*bell(0.36*fiber))*sat(thick/pitch);
                var gate: f32 = smoothstep(-pitch,pitch,dy);
                var bulb: vec4f = textureLoad(poseTex,vec2i(64,id),0);
                var relLamp = lampFrame(bulb.xyz-eye,axis);
                var gap: vec2f = q-relLamp.xy/relLamp.z;
                var size: f32 = (0.018+0.028*sq(bulb.w))/relLamp.z;
                var aa: f32 = max(footprint*0.72,size);
                gap.x *= (1.0+0.52*smoothstep(0.0,1.0,gap.y/aa))/wide;
                gap.y *= 0.834;
                var r2: f32 = dot(gap,gap)/sq(aa);
                var flash: f32 = 0.432+1.012*uniforms.pulse+0.31*cos(2.0*t+17.01*seed);
                var flame: f32 = (0.65+0.62*seed)*flash;
                var shine: f32 = (1.0-smoothstep(0.24,1.05,r2))*sat(size/aa);
                var glint: f32 = exp(-7.2*dot(gap/aa-vec2f(-0.23,0.21),gap/aa-vec2f(-0.23,0.21)));
                var ring: f32 = exp(-sq((r2-0.66)*4.9));
                var halo: f32 = exp(-0.191*r2)+0.155*exp(-0.047*r2);
                var along: f32 = 0.453+0.472*sq(sin(2.0*t-1.763*height+3.8*seed));
                var tipLight: vec3f = vec3f(4.67,2.39,0.083)*shine+vec3f(0.25,0.125,0.004)*halo*sat(size/aa);
                tipLight += (vec3f(4.11,3.64,1.91)*glint+vec3f(1.16,0.97,0.113)*ring)*sat(size/aa);
                var sap: vec3f = mix(vec3f(0.99,0.539,0.003),vec3f(0.746,0.857,0.003),smoothstep(0.0,1.021,height));
                var fade: f32 = exp(-0.049*(d-start))*(1.0-0.846*smoothstep(10.0,26.2,d-start))*smoothstep(-0.021,0.12,depth-d);
                lit += fade*flame*(tipLight+sap*line*gate*along);
                if (shine+line*gate>0.65) { closest = min(d,closest); }
            }
        }
    }
    return vec4f(lit,closest);
}

fn stoneLight(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var s: vec4f = stone(p);
    var eps: f32 = 0.021+0.0038*d;
    var e: vec3f = vec3f(eps,0.0,0.0);
    var h: f32 = hollow(p);
    var n: vec3f = normalize(vec3f(hollow(p+e),hollow(p+e.yxy),hollow(p+e.yyx))-vec3f(h)+vec3f(0.00001));
    var coord: vec2f = fieldUV(p);
    if (p.z< -4.13) { coord = mix(vaultWallUV(p),coord,smoothstep(-6.02,-4.13,p.z)); }
    var uv: vec2f = vec2f(22.91*coord.x+0.41*p.y,p.z+0.36*p.x-0.21*p.y);
    var pit: f32 = noise2(uv*16.31+vec2f(4.31*s.y));
    var grains: f32 = fbm(uv*23.31+vec2f(1.73*pit,2.12*s.y));
    var ore: f32 = smoothstep(0.33,0.639,s.y+0.31*(grains-0.41));
    var gap: f32 = smoothstep(0.49,0.792,0.537*pit+0.41*grains);
    var clay: vec3f = mix(vec3f(0.167,0.122,0.082),vec3f(0.295,0.329,0.287),ore);
    clay = mix(clay,vec3f(0.042,0.11,0.089),0.82*s.w);
    clay *= 0.453+0.77*grains+0.416*s.z;
    var occ: f32 = 0.28+0.72*sat(hollow(p+n*0.287)*3.11);
    occ *= 1.0-0.571*gap;
    n = normalize(n+vec3f(0.129*(grains-0.49),0.082*(gap-0.3),0.086*(pit-0.51)));
    var wet: vec3f = reflect(ray,n);
    var fres: f32 = 0.118+0.603*pow(1.0-sat(dot(n,-ray)),3.0);
    var blue: vec3f = normalize(vec3f(0.41,0.46,1.0));
    var shine: f32 = pow(sat(dot(wet,blue)),17.0);
    var col: vec3f = vec3f(0.059,0.096,0.093)*clay+vec3f(0.218,0.418,0.445)*(clay*sat(dot(n,blue))+vec3f(fres*shine));
    var zone: f32 = max(0.0,(p.z-5.312)/3.42);
    var lampZ: f32 = 5.312+3.42*(floor(zone)+smoothstep(0.33,0.67,fract(zone)));
    var bulb: vec3f = vec3f(driftX(lampZ),2.63,lampZ);
    bulb.x = mix(-2.617,bulb.x,smoothstep(5.312,8.732,lampZ));
    var sun: vec3f = normalize(bulb-p+vec3f(0.00001));
    var warm: f32 = sat(dot(sun,n));
    var hot: f32 = pow(sat(dot(wet,sun)),9.0+19.0*grains);
    var damp: f32 = 0.41+0.83*(1.0-smoothstep(0.15,0.86,p.y));
    var flux: f32 = (0.64+0.64*uniforms.pulse)*3.74/(1.0+dot(bulb-p,bulb-p));
    col += vec3f(0.861,0.727,0.273)*(clay*(0.07+0.70*warm)+vec3f(0.89*hot*damp*fres))*flux;
    col += vec3f(0.372,0.316,0.160)*sq(grains)*damp*(0.113+0.53*fres)*warm;
    var sidelight: f32 = bell((p.z-4.31)*0.471)*bell((p.x+3.21)*0.612);
    var luster: f32 = 0.11+1.47*sat(dot(n,normalize(vec3f(0.827,0.631,0.391))));
    col += vec3f(1.049,0.811,0.487)*sidelight*clay*luster*(0.47+1.11*fres);
    var seep: vec3f = vec3f(0.105,0.396,0.448)*smoothstep(6.1,19.33,p.z);
    col += seep*(0.041+0.611*grains)*sat(dot(n,blue)+0.27)*damp;
    col *= 1.0-0.213*smoothstep(0.72,0.873,pit);
    var arch: f32 = 0.5+0.5*cos(1.85*p.z+1.3*p.y+3.2*s.z);
    var wash: f32 = bell((p.y-0.46)*1.94)*sat(0.37-dot(n,vec3f(0.0,-0.66,0.34)));
    var edgeLight: f32 = sat(0.71*n.z+0.62*n.y)*arch;
    var lime: vec3f = vec3f(0.52,0.543,0.329)*(0.57+0.47*grains);
    var diffuse: vec3f = lime*(0.035+0.51*edgeLight)*smoothstep(0.3,0.68,ore)*(0.2+0.8*arch);
    var waterGlow: vec3f = vec3f(0.062,0.262,0.215)*wash*(0.18+0.43*arch);
    var truss: f32 = 0.36+0.64*bell(0.71*(p.z-5.01));
    var outcrop: f32 = sat(0.62+0.56*n.x)*bell((p.y-0.41)*2.76)*bell((p.z-4.73)*1.27);
    var rimRock: vec3f = vec3f(0.536,0.333,0.105)*outcrop*(0.15+0.62*grains)*sat(fres+warm);
    col += (diffuse+waterGlow)*truss+rimRock;
    var wetLine: f32 = bell((p.y-0.04)*9.2);
    var shelf: f32 = bell((p.y-0.30)*4.10)*bell((p.z-5.08)*0.79);
    var vein: f32 = noise2(vec2f(p.y*33.7+p.x*17.635,p.z*19.37+1.267*grains));
    var depthTone: f32 = smoothstep(6.12,14.7,p.z);
    var glaze: f32 = pow(sat(dot(wet,normalize(vec3f(-0.18,0.33,0.96)))),7.42);
    var sideKey: f32 = sat(-n.x+0.38*n.y)*smoothstep(0.38,0.86,ore+0.17*pit);
    var cool: vec3f = vec3f(0.191,0.248,0.224)*sideKey*(0.29+0.65*vein);
    var waterLight: vec3f = vec3f(0.047,0.107,0.124)*(0.73*glaze+0.15*wetLine);
    var trim: vec3f = vec3f(1.162,0.78,0.212)*shelf*(0.163+0.74*warm)*(0.25+0.94*vein);
    var warmFall: f32 = 1.0-0.71*bell((p.x+1.68)*0.71)*bell((p.z-5.14)*0.457)*smoothstep(0.52,1.21,p.y);
    col = (col*(0.48+0.78*vein)*warmFall+cool)*occ;
    col += (waterLight+trim)*occ;
    col = mix(col,col*vec3f(0.68,0.818,0.912)+vec3f(0.005,0.021,0.022),depthTone);
    var lipTint: f32 = sat(-n.z+0.09)*bell((p.y-1.3)*0.463);
    var edging: f32 = pow(sat(dot(n,normalize(vec3f(-0.81,0.42,-0.34)))),2.8);
    var silver: vec3f = vec3f(0.165,0.157,0.118)*edging*occ*(0.32+1.29*pit);
    col += 1.18*silver+vec3f(0.009,0.022,0.025)*lipTint;
    var glowRing: f32 = 0.5+0.5*cos(p.z*1.64-1.275);
    var cornice: f32 = smoothstep(0.0,0.83,n.z+0.33*abs(n.x))*glowRing;
    var hazeLift: vec3f = vec3f(0.081,0.232,0.223)*cornice*(0.41+0.67*grains)*smoothstep(6.01,15.23,p.z);
    var breakLight: f32 = 0.5+0.5*cos(0.86*p.z+3.80*s.z-0.41*p.x);
    var splash: f32 = bell((p.y-0.654)*1.69)*sat(n.y+0.51);
    var limeEdge: f32 = smoothstep(0.123,0.546,ore+0.29*grains)*smoothstep(0.211,0.392,s.y);
    var fill: vec3f = vec3f(0.173,0.134,0.071)*splash*breakLight*(0.26+0.93*vein);
    var trimLight: vec3f = vec3f(0.125,0.121,0.082)*limeEdge*sq(breakLight)*pow(sat(0.16-dot(n,ray)),2.0);
    col += hazeLift+occ*(fill+trimLight);
    return col*(0.31+0.87*smoothstep(-0.03,0.16,p.y));
}
// Offset the arches in depth so the lower shelves cross both the real
// and reflected sightlines. A cut in the last sill leads out to daylight.
fn outlet(eye: vec3f, ray: vec3f, water: vec3f) -> vec3f {
    var portal: vec2f = (eye.xy+ray.xy*(42.0-eye.z)/max(0.10,ray.z))-vec2f(11.07,1.08);
    var cloud: f32 = noise2(portal*2.1)+0.39*noise2(portal*8.43);
    var head: f32 = 0.18+0.066*abs(portal.x)+0.59*cloud+0.31*cos(1.49*portal.x);
    var ridge: f32 = smoothstep(head-0.028,head+0.05,portal.y);
    var horizon: vec3f = vec3f(0.021,0.177,0.172)*(0.41+0.83*cloud);
    var daylight: vec3f = vec3f(0.179,0.578,0.701)+vec3f(0.152,0.68,0.63)*cloud;
    var sky: vec3f = mix(horizon,daylight,ridge)+water*0.29;
    for (var i: i32 = 0; i<5; i++) {
        var j: f32 = f32(i);
        var z: f32 = 46.2-5.4*j;
        var v: vec2f = eye.xy+ray.xy*((z-eye.z)/max(ray.z,0.10));
        var local: vec2f = v-vec2f(0.286*z+1.10*sin(2.65*j),1.77+0.08*j);
        local.y *= 1.32;
        var r: f32 = length(local);
        var tangent: vec2f = local/max(0.001,r);
        var a: f32 = noise2(7.18*tangent+vec2f(j*31.75));
        var b: f32 = noise2(33.415*tangent+vec2f(53.47*j));
        var flake: f32 = noise2(12.81*local+vec2f(0.46*b));
        var gap: f32 = r-(2.35+0.49*j+0.812*a+0.26*b);
        var rim: f32 = bell(4.51*(gap-0.12))*(0.27+0.54*flake+0.29*b);
        var rimL: f32 = sat(0.44-0.57*tangent.x+0.16*tangent.y);
        var rock: vec3f = mix(vec3f(0.061,0.391,0.441),vec3f(0.008,0.073,0.093),0.241*j);
        rock *= (0.28+1.24*a)*(0.52+0.81*flake);
        rock += vec3f(0.17,0.586,0.466)*rim*rimL;
        sky = mix(sky,rock,smoothstep(-0.064,0.061,gap));
    }
    return sky;
}
fn chamber(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var p: vec3f = eye+depth*ray;
    var glow: vec3f = normalize(vec3f(0.316,0.015,1.0));
    var dist: f32 = length(ray-glow);
    var skyColor: vec3f = vec3f(0.017,0.158,0.196)+vec3f(0.201,0.522,0.592)*bell(9.31*dist);
    var color: vec3f = skyColor;
    if (p.z>19.1) { color = outlet(eye,ray,skyColor); }
    if (p.z<32.3) { color = mix(stoneLight(p,ray,depth),color,smoothstep(19.1,32.3,p.z)); }
    var haze: f32 = (0.004+0.011*uniforms.veil)*min(20.0,max(depth-3.1,0.0));
    var fog: vec3f = vec3f(0.014,0.101,0.117)*(0.19+0.37*bell(2.1*dist))+skyColor*0.114*bell(11.1*dist);
    color = mix(color,fog,1.0-exp(-haze));
    color += 0.133*skyColor*smoothstep(18.0,31.0,p.z);
    return color;
}

// Direction from the pool toward the glowing skylight.
fn airSun() -> vec3f { return normalize(vec3f(0.241,0.693,1.0)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }
fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(6.0,9.0))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(144.0,216.0)+vec2f(1.0))/vec2f(146.0,218.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(3.14,7.31,depth));
}

// Pack the corner samples of every cell to interpolate with one lookup.
fn crestHeight(uv: vec2f) -> f32 {
    var extent: vec2f = vec2f(textureDimensions(crestTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var f: vec2f = fract(p);
    var c: vec4f = textureLoad(crestTex,vec2i(p),0);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

fn waterDist(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y>=-0.011) { return 53.0; }
    var a: f32 = (eye.y-0.014)/(-ray.y);
    var b: f32 = (eye.y+0.014)/(-ray.y);
    if (a>47.0) { return 53.0; }
    for (var i: i32 = 0; i<7; i++) {
        var mid: f32 = 0.5*(a+b);
        var p: vec3f = eye+mid*ray;
        if (p.y>crestHeight(seaUV(2.8*p.xz))/2.8) { a = mid; } else { b = mid; }
    }
    return 0.5*(a+b);
}
fn bedHeight(q: vec2f) -> f32 {
    var h: f32 = noise2(q*3.51);
    var w: f32 = noise2(q*8.37+vec2f(h*0.931));
    return -1.03+0.44*h+0.19*w+0.191*noise2(q*1.9);
}
fn shallows(p: vec3f, ray: vec3f, n: vec3f) -> vec3f {
    var bent: vec3f = refract(ray,n,0.75);
    var a: f32 = 0.0;
    var b: f32 = 1.83;
    for (var i: i32 = 0; i<8; i++) {
        var u: f32 = (a+b)*0.5;
        var at: vec3f = p+u*bent;
        if (at.y>bedHeight(at.xz)) { a = u; } else { b = u; }
    }
    var stoneP: vec3f = p+b*bent;
    var q: vec2f = stoneP.xz;
    var e: vec2f = vec2f(0.0091,0.0);
    var normal: vec3f = normalize(vec3f(bedHeight(q-e)-bedHeight(q+e),0.0182,bedHeight(q-e.yx)-bedHeight(q+e.yx)));
    var light: f32 = causticAt(2.8*(q-stoneP.y*slopeSun()),-2.8*stoneP.y);
    var m: f32 = noise2(q*33.7);
    var lum: f32 = (0.36+1.41*sat(dot(normal,sunlight())))*sq(light)*(0.61+m*0.51)*exp(-0.912*b);
    return vec3f(0.022,0.453,0.414)*lum;
}
fn surfaceColor(eye: vec3f, ray: vec3f, d: f32) -> vec3f {
    var p: vec3f = eye+d*ray;
    var w: vec3f = waveAt(2.8*p.xz).xyz;
    var fine: vec3f = waveAt(17.0*p.xz).xyz;
    var slope: vec2f = w.yz+0.134*fine.yz;
    var n: vec3f = normalize(vec3f(-slope.x,1.0,-slope.y));
    var back: vec3f = reflect(ray,n);
    var coord: vec2f = vec2f(0.0);
    if (rigChanged()) {
        let inverseView = transpose(poolFrame());
        var planar: vec3f = inverseView*vec3f(ray.x,-ray.y,ray.z);
        var curved: vec3f = inverseView*back;
        var slopeUV: vec2f = mix(planar.xy/max(0.001,planar.z),curved.xy/max(0.151,curved.z),0.182);
        var bias: vec2f = vec2f(0.0,0.6935*(1.0-rigBlend()));
        coord = 0.5*((slopeUV-bias)/poolFilm()+vec2f(1.0));
    } else {
        var q: vec2f = back.xy/max(0.151,back.z);
        q = mix(vec2f(ray.x,-ray.y)/ray.z,q,0.182);
        coord = vec2f(0.5+q.x/2.6,max(0.0,q.y)/1.387);
    }
    var glint: vec3f = solarLinear(coord).rgb;
    var fresnel: f32 = 0.026+0.952*pow(1.0-sat(dot(-ray,n)),4.11);
    var bed: vec3f = vec3f(0.002,0.021,0.014);
    var rangeD: f32 = d/max(1.0,eye.y/1.342);
    if (rangeD<7.40) { bed += shallows(p,ray,n)*(1.0-smoothstep(2.42,7.40,rangeD))*(0.11+1.21*smoothstep(-0.42,1.15,p.x)); }
    var gold: f32 = smoothstep(0.053,0.389,glint.r-glint.b);
    var skirt: f32 = smoothstep(-0.061,0.027,n.z);
    var col: vec3f = mix(bed,glint*(0.73+2.39*gold*skirt),0.346+0.654*fresnel);
    col += vec3f(0.014,0.016,0.017)*smoothstep(8.0,36.0,d);
    var gate: vec3f = vec3f(0.033,0.252,0.291);
    col = mix(col,gate,smoothstep(17.31,45.41,d)*0.78);
    return col;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray = viewRay(uv);
    var start = 0.0;
    var origin = eye;
    if (rigChanged()) {
        start = vaultEntry(eye,ray);
        if (start<0.0) { return vec4f(0.002,0.008,0.008,-1.0); }
        origin = eye+start*ray;
    }
    var water = waterDist(origin,ray);
    var depth = rockHit(origin,ray,water);
    var color = vec3f(0.0);
    if (water<52.0 && depth>=water) { color = surfaceColor(origin,ray,water); }
    else { color = chamber(origin,ray,depth); }
    var sparks: vec4f = lights(eye,ray,start,start+depth,0);
    return vec4f(color+sparks.rgb,sparks.w);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
