// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    sunbeam: f32,
    bounce: f32,
    strata: f32,
    dust: f32,
    shadows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var wallTex: texture_2d<f32>;
@group(0) @binding(2) var sandTex: texture_2d<f32>;
@group(0) @binding(3) var sunTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2Z(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(vec2i(vec2f(i.x,y0))),hashCell(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hashCell(vec2i(vec2f(i.x,y1))),hashCell(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var s: vec2f = vec2f(7.13,0.0);
    return 0.571*noise2Z(p,repY)+0.286*noise2Z(p*2.0+s,repY*2.0)+0.143*noise2Z(p*4.0+s*3.0,repY*4.0);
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
fn sides(y: f32, z: f32) -> vec4f {
    var uv: vec2f = vec2f((y+0.75)*32.0+0.5,fract(z/PERIOD_Z)*1152.0+1.0);
    return wallAt(uv/vec2f(352.0,1154.0));
}
fn slope() -> vec2f { return vec2f(-0.191,0.11); }
fn sandAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(sandTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(sandTex,i,0),textureLoad(sandTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(sandTex,i+vec2i(0,1),0),textureLoad(sandTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn floorField(p: vec2f) -> vec4f {
    return sandAt(vec2f(40.0*p.x+256.0,fract(p.y/PERIOD_Z)*960.0+1.0)/vec2f(512.0,962.0));
}
fn field(p: vec3f) -> f32 {
    var f: vec4f = sides(p.y,p.z);
    var rock: f32 = min(p.x-f.x,f.y-p.x);
    if (p.y>0.61) { return rock; }
    return min(rock,p.y-floorField(p.xz).x);
}
fn camera() -> vec3f {
    var z: f32 = PERIOD_Z*fract(uniforms.travel);
    var y: f32 = 1.461+0.781*(uniforms.altitude-0.5)+0.039*sin(4.0*TAU*fract(uniforms.time));
    var f: vec4f = sides(y,z);
    return vec3f(mix(f.x,f.y,0.5+0.26*(uniforms.sway-0.5)),y,z);
}
fn axisAt(z: f32) -> f32 {
    var f: vec2f = sides(1.51,z).xy;
    return 0.5*(f.x+f.y);
}
fn heading(eye: vec3f) -> vec3f {
    var tx: f32 = 0.29*axisAt(eye.z+2.43)+0.51*axisAt(eye.z+4.57)+0.20*axisAt(eye.z+7.33);
    var f: vec3f = normalize(vec3f(0.56*(tx-eye.x),0.381+0.131*sin(TAU*fract(uniforms.time)),4.23));
    return f;
}
fn sight(uv: vec2f, f: vec3f) -> vec3f {
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.17,uniforms.resolution.y);
    if (rigChanged()) { p *= rigFov(); }
    var r: vec3f = normalize(vec3f(f.z,0.0,-f.x));
    return normalize(f*0.817+r*p.x+cross(f,r)*p.y);
}
fn stoneRay(eye: vec3f, ray: vec3f) -> f32 {
    var d: f32 = 0.027;
    var prev: f32 = 0.0;
    // Enter the same aperture from above. Outside it the upper face
    // of the sandstone is visible before any wall.
    if (eye.y>8.37) {
        if (ray.y>=0.0) { return 27.0; }
        var roof: f32 = (8.37-eye.y)/ray.y;
        if (roof>26.73) { return 27.0; }
        var entry: vec3f = eye+ray*roof;
        if (field(entry)<=0.0017) { return roof; }
        prev = roof;
        d = max(d,roof+0.0001);
    }
    // Leave room for rays that graze a flute or skim the sand.
    for (var i: i32 = 0; i<1300; i++) {
        var p: vec3f = eye+ray*d;
        if (d>26.73 || (p.y>8.37 && ray.y>0.0)) { break; }
        var gap: f32 = field(p);
        if (gap<0.0017) {
            for (var j: i32 = 0; j<5; j++) {
                var mid: f32 = (prev+d)*0.5;
                if (field(eye+ray*mid)>0.0) { prev = mid; } else { d = mid; }
            }
            return d;
        }
        prev = d;
        // A ray skimming the sand can follow it to the far plane.
        // Widen the minimum stride only after the near traversal.
        d += max((0.0047+d*0.0011)*select(1.0,2.0,i>=800),0.194*gap);
    }
    return 27.0;
}
fn stoneNormal(p: vec3f, e: f32) -> vec3f {
    var dx: vec3f = vec3f(e,0.0,0.0);
    var dy: vec3f = dx.yxy;
    var dz: vec3f = dx.yyx;
    var n: vec3f = vec3f(field(p+dx)-field(p-dx),field(p+dy)-field(p-dy),field(p+dz)-field(p-dz));
    return normalize(n+vec3f(0.0,0.000001,0.0));
}
fn sunAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(sunTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(sunTex,i,0),textureLoad(sunTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(sunTex,i+vec2i(0,1),0),textureLoad(sunTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn solar(p: vec3f) -> vec4f {
    var s: vec2f = p.xz-p.y*slope();
    var uv: vec2f = vec2f((p.y+0.5)*12.0+0.5,fract(s.y/PERIOD_Z)*576.0+1.0)/vec2f(124.0,578.0);
    var span: vec4f = sunAt(uv);
    var edge: f32 = min(s.x-span.x,span.y-s.x);
    var width: f32 = 0.021+0.014*max(0.0,9.1-p.y);
    var lit: f32 = smoothstep(-width,width,edge);
    var glow: f32 = exp(1.27*min(0.0,edge));
    return vec4f(lit,glow,span.z,span.w);
}
fn reflected(p: vec3f, n: vec3f, light: vec4f, ray: vec3f) -> vec3f {
    var sw: vec3f = normalize(vec3f(slope().x,1.0,slope().y));
    var direct: f32 = sat(dot(n,sw))*light.x;
    var exposed: f32 = sat(0.45+0.53*n.y);
    var ao1: f32 = sat(field(p+n*0.21)/0.21);
    var ao2: f32 = sat(field(p+n*0.71)/0.71);
    var cavity: f32 = 0.19+0.39*ao1+0.42*ao2;
    var high: f32 = sat(p.y/8.71);
    var nearWall: vec2f = sides(p.y,p.z).xy;
    var side: f32 = sign(nearWall.x+nearWall.y-2.0*p.x);
    var opposite: f32 = mix(nearWall.x,nearWall.y,sat(side));
    var crossWall: vec3f = vec3f(opposite-0.117*side,p.y+0.47,p.z);
    var litWall: vec4f = solar(crossWall);
    var lift: f32 = 0.048+0.37*high+0.213*light.z+1.671*pow(high,1.81);
    var sky: f32 = sat(0.171+0.571*exposed+0.279*sat(n.z))*lift;
    var plum: f32 = 0.073+0.391*(1.0-uniforms.shadows);
    var cool: f32 = sky*0.97+0.39*high*exposed;
    var diff: vec3f = vec3f(0.069,0.067,0.117)*plum+vec3f(0.691,0.871,1.097)*cool;
    diff += vec3f(0.279,0.327,0.471)*exposed*(0.531+0.39*light.z)*(1.0-high);
    var energy: f32 = 0.13+1.31*uniforms.bounce;
    var tip: f32 = pow(1.0-sat(-dot(n,ray)),3.0);
    var back: f32 = (0.21+0.79*sat(dot(n,vec3f(side,0.19,0.13))))*energy;
    var radiance: vec3f = vec3f(1.271,0.457,0.147)*back*(0.279*litWall.y+1.17*litWall.x);
    radiance += vec3f(0.589,0.219,0.097)*(0.47+tip)*(0.061+0.631*light.y)*energy;
    if (p.y<3.19) {
        var pool: vec4f = solar(vec3f(p.x+0.471*side,0.15,p.z));
        var reflectedPool: f32 = (0.219*pool.y+0.67*pool.x)*(1.0-smoothstep(0.291,3.19,p.y));
        radiance += vec3f(1.67,0.571,0.153)*reflectedPool*energy*(0.67-0.41*n.y)*uniforms.sunbeam;
    }
    return (diff+radiance)*cavity+vec3f(3.619,2.61,1.917)*direct*uniforms.sunbeam;
}
fn sediment(p: vec3f, nIn: vec3f, ray: vec3f, light: vec4f, dist: f32) -> vec3f {
    var pzLin: f32 = p.z;
    var stAmp: f32 = 0.319+0.811*uniforms.strata;
    // Shifting dune slopes are truncated by the next bed of sediment.
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    var macroWarp: f32 = 0.71 * sin(a * 2.0 + p.x * 0.91) + 0.24 * cos(a * 3.0 - p.y * 0.46)
                    + 0.263 * fbm3Z(vec2f(p.y * 1.15, pzLin * 1.0), 24.0);
    var packet: f32 = smoothstep(0.35, 0.65, 0.5 + 0.5 * sin(p.y * 1.15 + 0.45 * sin(a)));
    var crossTilt: f32 = mix(0.641, -0.401, packet) * p.x;
    var bedY: f32 = p.y * 3.71 + macroWarp * 1.27 + crossTilt * 0.95;

    var fbmLayer: f32 = fbm3Z(vec2f(bedY * 1.45, pzLin * 0.5), 12.0);
    var fineBed: f32 = fbm3Z(vec2f(bedY * 5.4 + p.x * 0.35, pzLin * 2.0), 48.0);
    var aeolian: f32 = noise2Z(vec2f(p.y*0.57+p.x*0.37,p.z),24.0);
    var rockGrain: f32 = noise2Z(vec2f(p.y * 14.0 + p.x * 5.0, pzLin * 8.0), 192.0);
    var microGrit: f32 = noise2Z(vec2f(p.y * 28.0 - p.x * 7.0, pzLin * 16.0), 384.0);

    var ironSeam: f32 = pow(1.0 - abs(fract(bedY * 1.65 + fbmLayer * 0.72) * 2.0 - 1.0), 6.0);
    var fineLamina: f32 = 0.5 + 0.5 * sin(bedY * 18.0 + fineBed * 4.2);
    var mottle: f32 = noise2Z(vec2f(bedY*27.01-5.1*p.x,p.z*37.0),888.0);
    var fabric: f32 = noise2Z(vec2f(bedY*13.73+p.x*3.77,p.z*0.5),12.0);
    var hair: f32 = sin(119.0*bedY+6.93*fineBed+4.71*rockGrain);
    var focus: f32 = 1.0-smoothstep(2.83,9.57,dist);
    var paperCut: f32 = pow(sat(1.0 - abs(sin(bedY * 11.5 + fineBed * 3.4))), 7.0) * smoothstep(0.30, 0.80, rockGrain);
    var bandVal: f32 = sat(fbmLayer*0.27+fineBed*0.23+fabric*0.29+fineLamina*0.13+mottle*0.08);

    var n: vec3f = normalize(nIn + vec3f(
        (rockGrain - 0.5) * 0.18,
        (fineBed - 0.5) * 0.34 * stAmp + (fineLamina - 0.5) * 0.18 * stAmp - paperCut * 0.18,
        (microGrit - 0.5) * 0.16
    ));

    var deepPlum: vec3f = vec3f(0.115, 0.052, 0.056);
    var cinnabar: vec3f = vec3f(0.391, 0.235, 0.163);
    var copperSienna: vec3f = vec3f(0.641, 0.421, 0.293);
    var buffSand: vec3f = vec3f(0.84, 0.58, 0.38);

    var rockAlbedo: vec3f = mix(deepPlum, cinnabar, smoothstep(0.16, 0.54, bandVal));
    rockAlbedo = mix(rockAlbedo, copperSienna, smoothstep(0.46, 0.78, bandVal) * stAmp);
    rockAlbedo = mix(rockAlbedo, buffSand, smoothstep(0.72, 0.94, fineBed * 0.58 + fineLamina * 0.42) * 0.48 * stAmp);
    rockAlbedo *= (1.0 - ironSeam * 0.44 * stAmp - paperCut * 0.28) * (0.74 + 0.34 * rockGrain + 0.16 * microGrit);


    rockAlbedo = mix(rockAlbedo,vec3f(0.631,0.379,0.271),0.189);
    var ledge: f32 = 0.041+0.018*dist;
    var shadow: f32 = sat(field(p+vec3f(0.0,ledge,0.0)+ledge*nIn)/ledge);
    var grain: f32 = 0.631+0.173*mottle+0.253*noise2Z(vec2f(71.99*p.x+38.9*p.y,pzLin*81.0),1944.0)+0.079*hair*focus+0.09*fabric+0.11*aeolian;
    var response: vec3f = reflected(p,n,light,ray);
    var tint: vec3f = mix(vec3f(1.0,0.671,0.413),vec3f(0.87,0.721,0.71),sat(0.611*packet+0.46*rockGrain));
    var polish: f32 = pow(sat(dot(n,normalize(vec3f(-0.31,0.73,-0.41)-ray))),18.1);
    return rockAlbedo*tint*grain*response*(0.49+0.511*shadow)+vec3f(0.047,0.063,0.107)*polish*shadow;
}
fn wash(p: vec3f, n: vec3f, light: vec4f) -> vec3f {
    var sand: vec4f = floorField(p.xz);
    var ripple: f32 = 0.5+0.5*sand.w;
    var grit: f32 = noise2Z(p.xz*vec2f(47.0,53.0),1272.0);
    var pebbles: f32 = noise2Z(p.xz*vec2f(13.9,21.0),504.0);
    var shine: f32 = sat(dot(n,normalize(vec3f(0.63,0.61,0.23))));
    var mineral: vec3f = mix(vec3f(0.419,0.259,0.173),vec3f(0.61,0.381,0.261),sat(0.28*sand.y+0.29*pebbles+0.591*grit));
    var span: vec2f = sides(0.29,p.z).xy;
    var ao: f32 = smoothstep(-0.031,0.811,min(p.x-span.x,span.y-p.x));
    var indirect: vec3f = vec3f(0.251,0.211,0.27)*(0.36+light.z)+vec3f(0.573,0.309,0.169)*uniforms.bounce*(0.61+light.y);
    var noon: vec3f = vec3f(6.1,5.81,4.971)*uniforms.sunbeam*light.x*sat(n.y);
    var rough: f32 = (0.39+0.801*shine)*(0.811+0.193*ripple+0.171*grit);
    return mineral*(indirect*(0.47+0.71*ao)+noon)*rough*(1.0-0.207*sand.z);
}
// Integrate through the same aperture that lights the sandstone.
// The staggered steps are in world units and end at the first surface.
fn shaft(eye: vec3f, ray: vec3f, color: vec3f, limit: f32) -> vec3f {
    var stepSize: f32 = min(limit,14.0)/44.0;
    var t: f32 = TAU*fract(uniforms.time);
    var glow: vec3f = vec3f(0.0);
    var u: f32 = dot(ray,normalize(vec3f(slope().x,1.0,slope().y)));
    for (var j: i32 = 0; j<44; j++) {
        var at: f32 = (f32(j)+0.51+0.31*sin(2.37*f32(j)))*stepSize;
        var p: vec3f = eye+ray*at;
        if (p.y>8.26) {
            if (ray.y<0.0) { continue; }
            break;
        }
        var path: vec4f = solar(p);
        if (path.x<0.001) { continue; }
        var base: vec2f = p.xz-p.y*slope();
        var streak: f32 = 0.63+0.37*noise2Z(base*vec2f(11.71,8.0),192.0);
        var swirl: f32 = 0.711+0.31*sin(2.0*t+2.17*p.y+4.31*p.x+0.7853981634*p.z);
        var endWeight: f32 = smoothstep(0.0,0.391,limit-at)*smoothstep(0.017,2.37,at)*(1.0+0.57*(1.0-smoothstep(0.0,1.51,p.y)));
        var fall: f32 = noise2Z(vec2f(base.x*56.0+0.51*cos(t),base.y*21.0),504.0);
        streak *= (0.691+0.59*fall);
        var tint: vec3f = mix(vec3f(1.13,0.869,0.671),vec3f(1.41,1.29,1.151),sat(0.13*p.y));
        glow += tint*(streak*swirl*path.x*endWeight);
    }
    var amt: f32 = 0.007+0.029*uniforms.dust;
    var trans: f32 = exp(-amt*max(0.0,limit-2.11));
    var fog: vec3f = vec3f(0.187,0.117,0.118)*uniforms.bounce;
    return mix(fog,color,trans)+glow*(uniforms.sunbeam*stepSize*(0.049+0.117*uniforms.dust)*(0.831+0.671*u));
}
// Independent advected flecks in the air. Sample the illumination where
// the ray crosses each particle, including shadowing by distant fins.
fn motes(eye: vec3f, ray: vec3f, limit: f32, axis: i32) -> f32 {
    var t: f32 = TAU*fract(uniforms.time);
    var light: f32 = 0.0;
    var depth: f32 = eye.z;
    var direction: f32 = ray.z;
    if (axis==1) { depth = eye.x; direction = ray.x; }
    if (axis==2) { depth = eye.y; direction = ray.y; }
    var advance: f32 = 1.0;
    if (direction<0.0) { advance = -1.0; }
    for (var i: i32 = 0; i<10; i++) {
        var layer: f32 = floor(depth)+advance*f32(i);
        var seed: f32 = wrapMod(layer,24.0)+f32(axis)*31.0;
        var z: f32 = layer+0.5+0.29*sin(t+7.14*seed);
        var at: f32 = (z-depth)*advance/max(0.071,abs(direction));
        if (at<=0.21 || at>=limit || at>9.01) { continue; }
        var p: vec3f = eye+ray*at;
        var grid: vec2f = p.xy*3.79;
        if (axis!=0) {
            // Wrap whole cells down the gorge, including the hash at the seam.
            grid = vec2f(p.z*(91.0/24.0),p.y*3.79);
            if (axis==2) { grid.y = p.x*3.79; }
        }
        var xy: vec2f = grid+vec2f(0.41*sin(t+seed*19.51),0.53*cos(t*2.0+0.731*seed));
        var id: vec2f = floor(xy);
        if (axis!=0) { id.x = wrapMod(id.x,91.0); }
        id += vec2f(17.0*seed);
        var a: f32 = hashCell(vec2i(id));
        if (a<0.737) { continue; }
        var offset: vec2f = vec2f(hashCell(vec2i(id+vec2f(13.0))),hashCell(vec2i(id+vec2f(71.0))));
        offset = (offset-vec2f(0.5))*0.53+0.107*vec2f(sin(t+a*177.1),cos(2.0*t+a*197.0));
        var q: vec2f = fract(xy)-vec2f(0.5)-offset;
        var radius: f32 = 0.0049+0.0043*at+0.037*bell(at*1.39);
        var r: f32 = dot(q,q)/sq(radius);
        if (r>14.0) { continue; }
        var fade: f32 = smoothstep(0.21,0.83,at)*(1.0-smoothstep(6.1,9.0,at));
        var fleck: f32 = exp(-r)+0.081*exp(-r*0.31);
        light += solar(p).x*fade*fleck*(0.619+0.411*cos(4.0*t+74.0*a));
    }
    return light;
}
fn specks(eye: vec3f, ray: vec3f, color: vec3f, limit: f32) -> vec3f {
    var side: f32 = 0.0;
    if (rigChanged()) {
        var swing: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        var offAxis: f32 = smoothstep(0.0,0.15,max(swing,abs(rigFov()-1.0)));
        side = offAxis*(1.0-smoothstep(0.38,0.62,abs(ray.z)));
    }
    var light: f32 = 0.0;
    if (side<1.0) { light = (1.0-side)*motes(eye,ray,limit,0); }
    if (side>0.0) {
        var up: f32 = smoothstep(-0.17,0.17,abs(ray.y)-abs(ray.x));
        if (up<1.0) { light += side*(1.0-up)*motes(eye,ray,limit,1); }
        if (up>0.0) { light += side*up*motes(eye,ray,limit,2); }
    }
    return color+vec3f(0.52,0.38,0.24)*(light*uniforms.dust*uniforms.sunbeam);
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var f: vec3f = heading(eye);
    var ray: vec3f = sight(uv,f);
    if (rigChanged()) {
        var r: vec3f = normalize(vec3f(f.z,0.0,-f.x));
        var up: vec3f = vec3f(0.0,1.0,0.0);
        var ahead: vec3f = cross(r,up);
        eye = rigOrigin(eye,r,up,ahead,1.0);
        ray = rigDirection(ray,r,up,ahead);
    }
    var d: f32 = stoneRay(eye,ray);
    var p: vec3f = eye+d*ray;
    var c: vec3f = vec3f(0.129,0.057,0.033);
    if (d<26.99) {
        var n: vec3f = stoneNormal(p,0.0037+0.00117*d);
        var illumination: vec4f = solar(p+0.039*n);
        if (eye.y>8.37 && p.y>=8.36999) {
            n = vec3f(0.0,1.0,0.0);
            illumination = vec4f(1.0);
        }
        if (p.y<0.61 && p.y-floorField(p.xz).x<0.0037) {
            c = wash(p,n,illumination);
        } else {
            c = sediment(p,n,ray,illumination,d);
        }
    } else if (p.y>8.37) {
        c = vec3f(2.79,1.73,1.031)*(0.517+uniforms.sunbeam);
    }
    if (eye.y>7.37) {
        var height: f32 = smoothstep(7.37,8.37,eye.y);
        var glare: f32 = max(0.0,dot(ray,normalize(vec3f(slope().x,1.0,slope().y))));
        var sky: vec3f = mix(vec3f(2.79,1.73,1.031),vec3f(0.47,0.56,0.78),smoothstep(0.0,0.84,ray.y));
        sky += vec3f(4.3,3.3,1.9)*pow(glare,83.0);
        c = mix(c,sky*(0.517+uniforms.sunbeam),height*smoothstep(13.0,26.73,d));
    }
    var volume: vec3f = shaft(eye,ray,c,d);
    return vec4f(specks(eye,ray,volume,d),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
