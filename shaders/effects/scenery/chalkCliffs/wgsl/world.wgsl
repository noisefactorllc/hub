// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    surf: f32,
    sunlight: f32,
    chalk: f32,
    turf: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var wallTex: texture_2d<f32>;
@group(0) @binding(2) var archTex: texture_2d<f32>;
@group(0) @binding(3) var shingleTex: texture_2d<f32>;
@group(0) @binding(4) var waveTex: texture_2d<f32>;
@group(0) @binding(5) var cloudTex: texture_2d<f32>;
@group(0) @binding(6) var hitTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 48.0;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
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

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(vec2f(i.x,y0))),hash21(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(vec2i(vec2f(i.x,y1))),hash21(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn alongNoise(p: vec2f, cycles: f32) -> f32 {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
fn cove(z: f32) -> f32 { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
fn strata(p: vec3f) -> f32 {
    var z: f32 = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
fn inshore(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
fn wallAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(wallTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(wallTex,i,0),textureLoad(wallTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(wallTex,i+vec2i(0,1),0),textureLoad(wallTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn archAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(archTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(archTex,i,0),textureLoad(archTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(archTex,i+vec2i(0,1),0),textureLoad(archTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn shingleAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(shingleTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(shingleTex,i,0),textureLoad(shingleTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(shingleTex,i+vec2i(0,1),0),textureLoad(shingleTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn waveAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(waveTex,i,0),textureLoad(waveTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(waveTex,i+vec2i(0,1),0),textureLoad(waveTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn cloudAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(cloudTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(cloudTex,i,0),textureLoad(cloudTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(cloudTex,i+vec2i(0,1),0),textureLoad(cloudTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn hitAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(hitTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(hitTex,i,0),textureLoad(hitTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(hitTex,i+vec2i(0,1),0),textureLoad(hitTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn skyKey() -> vec3f { return normalize(vec3f(-0.831,0.401,-0.37)); }
fn camera() -> vec3f {
    var a: f32 = tau();
    return vec3f(-12.51-0.91*sin(a-0.591)+1.641*(uniforms.drift-0.5),4.23+0.293*sin(2.0*a)+2.13*(uniforms.altitude-0.5),PERIOD_Z*fract(uniforms.travel));
}
fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var t: f32 = tau();
    var axis: vec3f = normalize(vec3f(0.419+0.083*sin(t-0.641)-0.099*(uniforms.drift-0.5),-0.044-0.029*sin(t)-0.121*(uniforms.altitude-0.5),1.0));
    var right: vec3f = normalize(vec3f(axis.z,0.0,-axis.x));
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.24,uniforms.resolution.y);
    return normalize(axis*0.973+p.x*right+p.y*cross(axis,right));
}
// The axes of the original shot, and the program view set upon them.
fn shot() -> mat3x3f {
    var t: f32 = tau();
    var axis: vec3f = normalize(vec3f(0.419+0.083*sin(t-0.641)-0.099*(uniforms.drift-0.5),-0.044-0.029*sin(t)-0.121*(uniforms.altitude-0.5),1.0));
    var right: vec3f = normalize(vec3f(axis.z,0.0,-axis.x));
    return mat3x3f(right,cross(axis,right),axis);
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = shot();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return sight(uv); }
    var axes: mat3x3f = shot();
    var p: vec2f = rigFov()*(uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.24,uniforms.resolution.y);
    return rigDirection(normalize(axes[2]*0.973+p.x*axes[0]+p.y*axes[1]),axes[0],axes[1],axes[2]);
}

// The haze counts distance at the height of the original shot. The air
// thins out from there up to a higher eye.
fn reachOf(eye: vec3f, ray: vec3f, d: f32) -> f32 {
    if (!rigChanged()) { return d; }
    var lift: f32 = max(0.0,eye.y-camera().y);
    var thin: f32 = exp(-lift/6.0);
    if (-ray.y*d<0.001) { return d*thin; }
    return 6.0*(exp(-max(0.0,lift+ray.y*d)/6.0)-thin)/(-ray.y)+max(0.0,d+lift/ray.y);
}

// Elevation and plan are sampled independently, so the front can
// project beyond a hollow foot. Half a turn puts the seam offshore.
fn fault(p: vec3f) -> vec4f {
    return wallAt(vec2f((p.y+1.0)/10.0,(fract(p.z/PERIOD_Z)*1536.0+1.0)/1538.0));
}
fn portal(p: vec3f) -> vec4f {
    return archAt((p.xy+vec2f(13.5,1.0))/vec2f(18.0,10.0));
}
fn coveFloor(p: vec2f) -> vec4f {
    return shingleAt(vec2f((p.x*24.0+272.0)/384.0,(fract(p.y/PERIOD_Z)*1152.0+1.0)/1154.0));
}
// Single-scattering approximation near the sun, grading from the
// cool zenith to the maritime haze reflected in the Channel.
fn skyTint(rd: vec3f) -> vec3f {
    var sunDir: vec3f = normalize(vec3f(-0.821,0.197,0.59));
    var sunAmt: f32 = 0.58 + 0.58 * sat(uniforms.sunlight);
    var up: f32 = sat(rd.y);
    var sunCos: f32 = dot(rd, sunDir);
    var sunDot: f32 = sat(sunCos);

    var g: f32 = 0.68;
    var hg: f32 = (1.0 - g * g) / (4.0 * 3.14159265 * pow(max(0.07, 1.0 + g * g - 2.0 * g * sunCos), 1.5));
    var mieGlow: f32 = sat(hg * 0.24) * exp(-up * 4.8);

    var zenBlue: vec3f = vec3f(0.026, 0.119, 0.281);
    var midBlue: vec3f = vec3f(0.091, 0.211, 0.359);
    var coolHor: vec3f = vec3f(0.271, 0.317, 0.351);
    var warmHor: vec3f = vec3f(0.57, 0.413, 0.261) * sunAmt;
    var sunSide: f32 = sat(pow(max(0.0001, sunDot), 1.35) * 0.88 + 0.16);
    var horCol: vec3f = mix(coolHor, warmHor, sunSide);

    var sky: vec3f = mix(horCol, midBlue, smoothstep(0.0, 0.22, up));
    sky = mix(sky, zenBlue, smoothstep(0.18, 0.68, up));
    sky += vec3f(0.98, 0.78, 0.46) * (pow(max(0.0001, sunDot), 14.0) * 0.24 + mieGlow * 0.34) * sunAmt;

    return sky;
}
fn wave(v: vec2f) -> vec4f {
    var uv: vec2f = (fract(v/vec2f(12.0,48.0))*vec2f(384.0,1536.0)+vec2f(1.0))/vec2f(386.0,1538.0);
    return waveAt(uv);
}

fn mineralAt(p: vec3f, cycles: f32) -> f32 {
    var v: vec3f = p*(cycles*64.0/PERIOD_Z);
    var y: f32 = floor(v.y);
    var f: f32 = fract(v.y);
    var q: vec2f = vec2f(v.x+113.0*y,v.z);
    return mix(mappedNoise(q,cycles*64.0),mappedNoise(q+vec2f(113.0,0.0),cycles*64.0),f*f*(3.0-2.0*f));
}

// Flint nodules interrupt fine laminated beds. Decimetre bedding
// relief and exposed seams modulate both albedo and the grazing light.
fn chalkLight(p: vec3f, hit: vec4f, ray: vec3f) -> vec3f {
    var d: f32 = hit.x;
    var ao: f32 = hit.y;
    var direct: f32 = hit.z;
    var split: f32 = strata(p);
    var v: vec2f = vec2f(p.x+0.311*p.y,p.z);
    var joint: f32 = mineralAt(p,1.0);
    var n: f32 = mineralAt(p,4.0);
    var fine: f32 = mineralAt(p,16.0);
    var grain: f32 = mineralAt(p,31.0);
    var level: f32 = split+0.083*(joint-0.5)+0.031*(n-0.5)+0.011*fine;
    var relief: f32 = noise2(vec2f(level*19.17,0.391*p.x+0.53*n));
    var tint: f32 = noise2(vec2f(level*3.31,0.111*p.x+0.11*joint));
    var band: f32 = level*5.891+0.381*sin(6.71*level)+0.139*joint+0.051*relief;
    var flint: f32 = abs(fract(band)-0.5);
    var black: f32 = (1.0-smoothstep(0.007,0.047+0.00073*d,flint))*smoothstep(0.351,0.618,n+0.191*fine);
    var wall: f32 = min(1.0,smoothstep(0.011,0.081,abs(joint-0.541))+0.73*fine);
    var crack: f32 = abs(fract(4.911*split+0.391*joint)-0.5);
    var undercut: f32 = (1.0-smoothstep(0.0,0.113,crack))*(1.0-smoothstep(14.31,33.1,d));
    var detail: f32 = 0.23+0.237*relief+0.253*fine+0.139*tint+0.573*grain;
    detail *= (1.0-0.501*black)*(0.417+0.583*wall)*(1.0-0.201*undercut);
    var plaster: vec3f = mix(vec3f(0.37,0.183,0.087),vec3f(0.911,0.803,0.67),sat(0.19+0.311*uniforms.chalk+0.313*tint+0.217*joint));
    var earth: vec3f = vec3f(0.103,0.069,0.047);
    var tidal: f32 = smoothstep(0.209,0.371,p.y+0.087*(n-0.5));
    var wet: f32 = smoothstep(0.11,1.007,p.y+0.211*n);
    plaster = mix(earth,plaster,0.39*wet+0.61*tidal);
    var cap: f32 = 9.17;
    var tile: vec4f = fault(p);
    cap = tile.y-p.y;
    if (rigChanged()) { cap = mix(cap,-1.5,smoothstep(24.0,43.0,p.x-tile.x)); }
    if (hit.w>2.5) {
        var turfed: f32 = cap;
        cap = portal(p).w;
        if (rigChanged()) { cap = mix(cap,min(cap,turfed),smoothstep(7.0,12.0,p.x)); }
    }
    if (p.x< -2.0 && abs(cove(p.z-7.811))<2.31) { cap = 5.311-p.y; }
    var root: f32 = 1.0-smoothstep(-0.39,0.57,cap-1.471*(n-0.54)-1.76*joint+0.267);
    root *= smoothstep(0.57,1.91,p.y);
    var grass: f32 = sat(root*(0.39+1.331*uniforms.turf));
    var shoot: f32 = alongNoise(vec2f(p.x+0.177*p.y,p.z+0.057*p.y),1584.0);
    var straw: f32 = sat(0.571*joint+0.431*shoot+0.211*n);
    var cover: vec3f = mix(vec3f(0.027,0.041,0.011),vec3f(0.287,0.231,0.063),straw*straw);
    var scatter: f32 = 0.113*max(0.0,shoot-grain);
    if (hit.w>1.5 && hit.w<2.5) {
        var deposit: vec4f = coveFloor(p.xz);
        var chalkRock: f32 = smoothstep(0.044,0.177,deposit.y);
        var pocket: f32 = smoothstep(0.213,0.48,deposit.z+0.13*n);
        var dark: f32 = smoothstep(-0.091,0.41,p.y);
        var wetStone: vec3f = mix(vec3f(0.082,0.084,0.041),vec3f(0.301,0.255,0.167),grain);
        var pale: vec3f = mix(vec3f(0.359,0.319,0.279),vec3f(0.691,0.639,0.533),deposit.z);
        var shingle: vec3f = mix(wetStone,pale,dark);
        plaster = mix(shingle,plaster,0.371*chalkRock*pocket);
        detail = 0.611+0.431*grain+0.451*fine;
        grass = 0.0;
    }
    var base: vec3f = mix(plaster,cover,grass)*detail;
    var ambient: vec3f = vec3f(0.086,0.089,0.113)+vec3f(0.079,0.047,0.031)*smoothstep(0.51,4.09,p.y);
    var energy: f32 = 0.371+1.121*uniforms.sunlight;
    var light: vec3f = vec3f(1.09,0.781,0.497)*energy*(direct+scatter*grass);
    return base*(ambient*(0.83+0.17*joint)*ao*ao+light*mix(0.591,1.0,ao))*(0.481+0.551*tidal);
}
fn chalkSky(ray: vec3f) -> vec3f {
    var q: vec2f = vec2f(0.33+atan2(ray.x,ray.z)/2.43,max(0.0,ray.y)/0.91);
    if (!rigChanged()) { return cloudAt(q).rgb; }
    // The chart covers the sky above the coast. Set it up three times
    // around the horizon. Each copy dissolves into the next at its edge.
    var turnTo: f32 = (q.x-0.5)*2.43;
    var sky: vec3f = vec3f(0.0);
    var tint: vec3f = skyTint(ray);
    var sum: f32 = 0.0;
    for (var i: i32 = 0; i<3; i++) {
        var a: f32 = wrapMod(turnTo-f32(i)*TAU/3.0+0.5*TAU,TAU)-0.5*TAU;
        var w: f32 = 1.0-smoothstep(0.881,1.213,abs(a));
        if (w>0.0) {
            // Take the light of the painted sky out and put the light of
            // this direction in, so the sun stays on its own side.
            var b: f32 = a+0.17*2.43;
            var painted: vec3f = vec3f(sin(b)*length(ray.xz),ray.y,cos(b)*length(ray.xz));
            sky += w*max(vec3f(0.0),cloudAt(vec2f(0.5+a/2.43,q.y)).rgb+tint-skyTint(painted));
            sum += w;
        }
    }
    return mix(sky/sum,tint,smoothstep(0.71,0.93,ray.y));
}
fn projectRay(r: vec3f) -> vec2f {
    if (rigChanged()) {
        // The mirror looks up the visible coast through the program view.
        var axes: mat3x3f = shot();
        var a: vec3f = rigDirection(axes[0],axes[0],axes[1],axes[2]);
        var b: vec3f = rigDirection(axes[1],axes[0],axes[1],axes[2]);
        var c: vec3f = rigDirection(axes[2],axes[0],axes[1],axes[2]);
        var q: vec2f = vec2f(dot(r,a),dot(r,b))*0.973/(rigFov()*max(0.071,dot(r,c)));
        return q*min(uniforms.resolution.x*1.24,uniforms.resolution.y)/uniforms.resolution+vec2f(0.5);
    }
    var t: f32 = tau();
    var axis: vec3f = normalize(vec3f(0.419+0.083*sin(t-0.641)-0.099*(uniforms.drift-0.5),-0.044-0.029*sin(t)-0.121*(uniforms.altitude-0.5),1.0));
    var right: vec3f = normalize(vec3f(axis.z,0.0,-axis.x));
    var p: vec2f = vec2f(dot(r,right),dot(r,cross(axis,right)))*0.973/max(0.071,dot(r,axis));
    return p*min(uniforms.resolution.x*1.24,uniforms.resolution.y)/uniforms.resolution+vec2f(0.5);
}
fn channel(p: vec3f, hit: vec4f, ray: vec3f) -> vec3f {
    var d: f32 = hit.x;
    var w: vec4f = wave(p.xz);
    var cap: vec2f = wave(p.xz*4.0+vec2f(0.719,1.331)).yz;
    var ripple: vec2f = wave(p.xz*9.0+vec2f(0.71,3.91)).yz;
    var lobe: f32 = 1.0-smoothstep(8.0,33.0,d);
    var swell: f32 = 1.0-smoothstep(12.0,57.0,d);
    var grad: vec2f = (w.yz+0.431*cap*lobe+0.211*ripple*lobe*lobe)*swell;
    var n: vec3f = normalize(vec3f(-grad.x,1.0,-grad.y));
    var bounce: vec3f = reflect(ray,n);
    bounce.y = abs(bounce.y);
    var sky: vec3f = chalkSky(bounce);
    var fresnel: f32 = 0.027+0.557*pow(1.0-sat(-dot(ray,n)),4.1);
    var shadow: f32 = hit.z;
    var test: vec2f = projectRay(bounce);
    var mirror: vec4f = hitAt(test);
    var coverage: f32 = smoothstep(0.091,0.89,mirror.w)*smoothstep(0.41,0.971,mirror.x/max(0.01,d));
    var fade: f32 = smoothstep(0.0,0.27,min(min(test.x,test.y),min(1.0-test.x,1.0-test.y)));
    sky = mix(sky,vec3f(0.079,0.061,0.051)+vec3f(0.637,0.411,0.23)*mirror.z,coverage*fade);
    var deep: vec3f = vec3f(0.013,0.059,0.067);
    var jade: vec3f = vec3f(0.032,0.127,0.087);
    var body: vec3f = mix(deep,jade,lobe)*mix(0.317,1.0,shadow)*(0.921+0.93*w.x*swell-0.49*grad.y);
    var color: vec3f = mix(body,sky,fresnel);
    var glint: f32 = pow(sat(dot(bounce,normalize(vec3f(-0.739,0.139,0.571)))),157.0);
    color += vec3f(1.7,1.13,0.71)*glint*(0.13+0.51*uniforms.sunlight);
    if (d<61.0) {
        var q: vec2f = p.xz+vec2f(0.141*sin(tau()),w.x*1.19);
        var wash: f32 = alongNoise(q,129.0);
        var comb: f32 = alongNoise(q*1.0+vec2f(0.173*wash),597.0);
        var lace: f32 = alongNoise(q+vec2f(0.53*wash,0.33*comb),1248.0);
        var nearRock: f32 = 1.0-smoothstep(0.011,0.391+0.59*wash,hit.y);
        var top: f32 = smoothstep(0.063,0.131,w.x-0.047*grad.y+0.079*(wash-0.5));
        var pulse: f32 = smoothstep(0.17,0.73,0.73*comb+0.57*lace-0.231*wash);
        var white: f32 = nearRock*(0.271+0.71*pulse)+top*(0.119+1.21*pulse)*smoothstep(-23.0,-6.0,p.x);
        var eddy: f32 = alongNoise(q+vec2f(0.311*wash),31.0);
        white *= 0.43+0.83*smoothstep(0.11,0.71,eddy+0.371*nearRock);
        var foam: f32 = sat(white)*(1.0-smoothstep(16.0,36.0,d));
        color = mix(color,vec3f(0.761,0.791,0.781)*(0.313+0.611*shadow)*(0.31+1.21*lace),foam);
    }
    var shoreMist: f32 = smoothstep(23.0,71.0,d);
    var slate: vec3f = vec3f(0.051,0.136,0.164)+vec3f(0.071,0.081,0.064)*skyTint(ray);
    return mix(color,slate,shoreMist);
}
// Use the same horizon at the far clip and behind every bank. Water,
// air and distant silhouettes then converge before the coast repeats.
fn horizonColor(eye: vec3f, ray: vec3f) -> vec3f {
    var sky: vec3f = chalkSky(ray);
    var tint: vec3f = skyTint(ray);
    var plane: f32 = min(650.0,eye.y/max(0.001,-ray.y));
    var sea: vec3f = mix(vec3f(0.051,0.136,0.164)+vec3f(0.071,0.081,0.064)*tint,
        vec3f(0.067,0.111,0.136)+0.098*tint,0.631*smoothstep(21.0,211.0,plane));
    var haze: f32 = 0.37*smoothstep(91.0,271.0,plane);
    return mix(mix(sea,tint,haze),sky,smoothstep(-0.016,0.005,ray.y));
}
fn draw(uv: vec2f) -> vec4f {
    var ray: vec3f = gaze(uv);
    var eye: vec3f = station();
    // The visibility and shading passes share an identical pixel grid.
    var size: vec2i = vec2i(textureDimensions(hitTex,0));
    var center: vec2i = clamp(vec2i(uv*vec2f(size)),vec2i(0),size-vec2i(1));
    var hit: vec4f = textureLoad(hitTex,center,0);
    if (hit.w<0.0) { return vec4f(0.012,0.019,0.021,1.0); }
    var reach: f32 = max(reachOf(eye,ray,hit.x),hit.x*exp(-7.0/6.0));
    if (hit.x>=649.0 || reach>53.11) { return vec4f(horizonColor(eye,ray),1.0); }
    var p: vec3f = eye+ray*hit.x;
    var color: vec3f = vec3f(0.0);
    if (hit.w>0.5) {
        color = chalkLight(p,hit,ray);
        var air: f32 = 1.0-exp(-0.0067*max(0.0,reach-8.0));
        color = mix(color,horizonColor(eye,ray),air);
    } else {
        color = channel(p,hit,ray);
        var fog: f32 = smoothstep(21.0,211.0,hit.x);
        color = mix(color,vec3f(0.067,0.111,0.136)+0.098*skyTint(ray),0.631*fog);
    }
    if (reach>34.0) {
        color = mix(color,horizonColor(eye,ray),smoothstep(34.0,52.91,reach));
    }
    return vec4f(max(color,vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
