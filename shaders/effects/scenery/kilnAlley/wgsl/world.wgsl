// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var claySampler: sampler;
@group(0) @binding(2) var poseTex: texture_2d<f32>;
@group(0) @binding(3) var boundsTex: texture_2d<f32>;
@group(0) @binding(4) var clayTex: texture_2d<f32>;
@group(0) @binding(5) var hillsTex: texture_2d<f32>;
@group(0) @binding(6) var bedTex: texture_2d<f32>;
@group(0) @binding(7) var blockTex: texture_2d<f32>;
@group(0) @binding(8) var ceilingTex: texture_2d<f32>;
@group(0) @binding(9) var flameTex: texture_2d<f32>;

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

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn gradeY(z: f32) -> f32 { return 0.117*z; }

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

fn shotEye() -> vec3f {
    var t: f32 = turnTime();
    var z: f32 = -0.041+0.79*(uniforms.approach-0.5)+0.071*sin(2.0*t);
    return vec3f(0.503+0.399*(uniforms.travel-0.5),1.213+0.371*(uniforms.altitude-0.5)+gradeY(z),z);
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    // Follow the grade between the firing chambers and the shelves.
    var slide: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.5);
    var reach: f32 = 11.75;
    if (slide.z<0.0) { reach = 15.21; }
    var dz: f32 = slide.z/sqrt(1.0+(slide.z/reach)*(slide.z/reach));
    var z: f32 = origin.z+dz;
    var under: f32 = smoothstep(0.4,2.7,-z);
    var recentre: f32 = smoothstep(0.0,2.4,abs(dz));
    var mid: f32 = mix(origin.x,-0.095+under*0.153,recentre);
    var width: f32 = 0.758+under*0.213-mid;
    if (slide.x<0.0) { width = 1.033+mid; }
    var x: f32 = mid+slide.x/sqrt(1.0+(slide.x/width)*(slide.x/width));
    var ground: f32 = gradeY(z)+0.121*(min(0.0,z)-min(0.0,origin.z))+0.113*max(0.0,z-7.5);
    var bank: f32 = smoothstep(1.3,4.7,z);
    var head: f32 = origin.y-gradeY(origin.z)+0.229*bank;
    var clearance: f32 = head-0.673-0.245*bank;
    if (slide.y>0.0) {
        var gate: f32 = min(abs(z+6.8),abs(z+16.8));
        clearance = mix(2.01,3.79,smoothstep(0.73,3.1,gate))-head;
    }
    var climb: f32 = slide.y/clearance;
    return vec3f(x,ground+head+slide.y/sqrt(1.0+climb*climb),z);
}

fn shotRay(uv: vec2f) -> vec3f {
    var t: f32 = turnTime();
    var narrow: f32 = 1.0-smoothstep(0.69,1.41,uniforms.resolution.x/uniforms.resolution.y);
    var lens: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.397);
    var yz: vec2f = turn(vec2f(lens.y,1.076-0.427*narrow),-0.087+0.013*cos(2.0*t));
    var xz: vec2f = turn(vec2f(lens.x,yz.y),0.163+0.031*sin(t)+0.022*narrow);
    return normalize(vec3f(xz.x,yz.x,max(0.003,xz.y)));
}

fn viewRay(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return shotRay(uv); }
    var film: vec2f = vec2f(0.5)+(uv-vec2f(0.5))*rigFov();
    return rigDirection(shotRay(film),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn kilnID(z: f32) -> f32 { return clamp(floor((z-3.481)/3.371+0.5),0.0,4.0); }
fn mouth(k: f32) -> vec3f {
    var z: f32 = 3.481+3.371*k;
    return vec3f(-1.761,gradeY(z)+1.113,z);
}
fn flameTint() -> vec3f { return vec3f(1.0,0.211,0.017); }
fn glow(k: f32) -> f32 {
    var t: f32 = turnTime();
    var f: f32 = 0.131*sin(t*8.0+k*2.71)+0.071*cos(t*13.0-k*1.71)+0.037*sin(t*19.0+k*9.17);
    return (0.51+1.19*uniforms.heat+f)*(0.701+0.19*cos(3.511*k)+0.121*bell(k*9.1));
}

fn clayAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*958.999;
    return textureSampleLevel(clayTex,claySampler,(q+vec2f(0.5))/960.0,0.0);
}
fn flameAt(p: vec2f) -> vec4f {
    let q = clamp(p*252.0+vec2f(255.5,0.5),vec2f(0.0),vec2f(510.999,494.999));
    return textureSampleLevel(flameTex,claySampler,(q+vec2f(0.5))/vec2f(512.0,496.0),0.0);
}
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
}
fn fireSpread(z: f32, k: f32) -> f32 {
    var offset: f32 = z-mouth(k).z;
    if (k==0.0 && offset<0.0) { return 1.0; }
    if (k==4.0 && offset>0.0) { return 1.0; }
    return 1.0-smoothstep(1.171,1.6855,abs(offset));
}
fn flameLight(p: vec3f, n: vec3f, ray: vec3f, albedo: vec3f, wet: f32) -> vec3f {
    var k: f32 = kilnID(p.z);
    var source: vec3f = mouth(k);
    var delta: vec3f = source-p;
    var dist: f32 = dot(delta,delta);
    var lightDir: vec3f = delta*inverseSqrt(max(dist,0.00001));
    var r: vec3f = reflect(ray,n);
    var align: f32 = sat(dot(lightDir,r));
    var spread: f32 = fireSpread(p.z,k);
    var power: f32 = glow(k)*0.917*spread/(0.79+dist);
    var sky: vec3f = vec3f(0.481,0.521,0.617)*(0.31+0.61*sat(0.47+0.53*n.y));
    var ambient: f32 = 0.871+0.219*smoothstep(0.13,1.71,1.591-p.x);
    var c: vec3f = albedo*sky*ambient;
    c += flameTint()*power*(albedo*(0.431+1.31*sat(dot(n,lightDir)))+vec3f(wet*pow(align,17.0)*1.71));
    c += vec3f(0.211,0.237,0.279)*ambient*wet*pow(sat(dot(r,normalize(vec3f(0.041,0.491,1.0)))),11.71);
    return c;
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = inverseRay(ray);
    for (var g: i32 = 0; g < 20; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            var rel: vec3f = eye-textureLoad(poseTex,vec2i(0,i),0).xyz;
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var extent: vec3f = vec3f(u.w,v.w,w.w);
            var invLocal: vec3f = inverseRay(d);
            var c0: vec3f = (-extent-o)*invLocal;
            var c1: vec3f = (extent-o)*invLocal;
            var a: vec3f = min(c0,c1);
            var b: vec3f = max(c0,c1);
            var nearT: f32 = max(a.x,max(a.y,a.z));
            var farT: f32 = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}

fn hearth(eye: vec3f, ray: vec3f, start: f32, stopT: f32, back: vec3f, id: f32) -> vec4f {
    var depth: f32 = stopT;
    var c: vec3f = back;
    var t: f32 = turnTime();
    for (var j: i32 = 0; j < 8; j++) {
        var k: f32 = f32(j);
        var u: f32 = f32(j % 3) - 1.0;
        var row: f32 = floor(k / 3.0);
        var base: vec3f = vec3f(-0.831 + 0.201 * u, -0.811 + 0.207 * row, 0.071 * sin(3.71 * k));
        var dir: vec3f = normalize(vec3f(0.181 * cos(k * 9.11), 0.167 * sin(k * 4.931) - 0.311, 1.0));
        if (row == 1.0) {
            base = vec3f(-0.817, -0.609 + 0.057 * u, 0.237 * u);
            dir = normalize(vec3f(1.0, -0.119 + 0.211 * cos(4.71 * k), 0.171 * u));
        }
        var o: vec3f = eye - base;
        var rad: f32 = 0.101 + 0.017 * sin(1.731 * k);
        var len: f32 = 0.367 + 0.071 * cos(11.71 * k);
        if (row==1.0) { len = 0.289+0.041*u; }
        var side: f32 = dot(o, dir);
        var slope: f32 = dot(ray, dir);
        var v: vec3f = ray - dir * slope;
        var a: vec3f = o - dir * side;
        var A: f32 = max(dot(v, v), 0.000001);
        var B: f32 = dot(v, a);
        var h: f32 = B * B - A * (dot(a, a) - rad * rad);
        if (h < 0.0) { continue; }
        var root: f32 = sqrt(h);
        var inv: f32 = mix(-1.0, 1.0, step(0.0, slope)) / max(abs(slope), 0.000001);
        var cap: f32 = -side * inv - abs(inv) * len;
        var s: f32 = max(cap, (-B - root) / A);
        if (s >= depth || s < start || s > min((-B + root) / A, -side * inv + abs(inv) * len)) { continue; }
        depth = s;
        var n: vec3f = normalize(a + v * s + vec3f(0.000001));
        if (cap >= s) { n = -mix(-1.0, 1.0, step(0.0, slope)) * dir; }
        var p: vec3f = eye + ray * s;
        // Alligator-charred deep black bark cracked by glowing incandescent ember grids.
        var along: f32 = dot(p-base,dir);
        var lateral: vec3f = normalize(cross(dir,vec3f(0.0,1.0,0.0)));
        var up: vec3f = cross(lateral,dir);
        var nx: f32 = dot(lateral,n);
        var ny: f32 = dot(up,n);
        var around: f32 = atan2(ny,sideOf(nx)*max(abs(nx),0.000001));
        var bark: vec2f = vec2f(along*17.71+0.117*sin(around*3.0+4.11*along),around*1.90985932);
        var coal: vec4f = clayAt(vec2f(along * 1.45, p.y * 1.8 + 0.65 * p.z));
        var crackTex: vec4f = clayAt(vec2f(along * 5.2, p.y * 6.4 + p.z * 3.1));
        var gridCrack: f32 = smoothstep(0.62, 0.86, coal.w) * (0.45 + 0.55 * smoothstep(0.35, 0.78, crackTex.y));
        var seam: vec2f = abs(fract(bark+vec2f(0.917*coal.y+0.311*crackTex.w+0.49*crackTex.y,0.671*crackTex.x+0.69*coal.x))-vec2f(0.5));
        var fault: f32 = smoothstep(0.347,0.491,max(seam.x,seam.y)+0.217*(coal.y-0.51)+0.149*crackTex.w);
        var charcoal: f32 = 0.033+0.961*pow(sat(1.0-1.571*max(seam.x,seam.y)),0.47);
        var end: f32 = sat(abs(dot(dir,n)));
        var radial: f32 = length(a+v*s)/rad;
        var rings: f32 = sin(radial*39.71+coal.x*11.19+crackTex.z*4.71);
        var tips: f32 = smoothstep(0.71,0.98,rings)*0.11+0.371*gridCrack+0.371*crackTex.w*coal.z+0.131*radial*radial*crackTex.z;
        gridCrack = mix((1.0-0.971*fault)*(0.11*gridCrack+charcoal),tips,end);
        var heatZone: f32 = smoothstep(0.17,0.83,0.71*coal.y+0.19*coal.x+0.29*crackTex.y);
        gridCrack *= (0.079+0.921*heatZone)*(0.177+0.719*crackTex.z+0.29*coal.x);
        var underGlow: f32 = (1.0 - smoothstep(-0.55, 0.18, n.y)) * 0.65;
        var emberPulse: f32 = 0.71 + 0.18 * sin(t * 6.0 + k * 2.3 + along * 8.0);
        var rim: f32 = pow(sat(1.0 + dot(ray, n)), 3.2);
        var charredWood: vec3f = vec3f(0.011,0.008,0.006)*(0.4+0.8*coal.z);
        var ashCover: f32 = smoothstep(0.371,0.711,coal.x+0.111*crackTex.z-0.071*coal.z);
        charredWood += vec3f(0.391,0.219,0.153)*ashCover*sat(n.y+0.291)*(1.0-fault)*crackTex.z;
        var emberRed: vec3f = vec3f(2.45, 0.24, 0.012);
        var emberGold: vec3f = vec3f(4.31, 1.013, 0.079);
        var emberCol: vec3f = mix(emberRed, emberGold, smoothstep(0.55, 0.94, gridCrack + underGlow * 0.45));
        c = charredWood + emberCol * (gridCrack * 1.311 + underGlow * 0.091 + rim * 0.119) * emberPulse * glow(id);
    }
    var stepT: f32 = min(2.81,max(0.0,depth-start))/23.0;
    var sum: vec3f = vec3f(0.0);
    var tau: f32 = 1.0;
    for (var j: i32 = 0; j<23; j++) {
        var q: vec3f = eye+ray*(start+(f32(j)+0.5)*stepT);
        var y: f32 = q.y+0.917;
        var a: f32 = q.x+0.751;
        var shear: f32 = 0.051*sin(3.0*t+id+3.31*y);
        var u: f32 = 0.61*q.z+0.871*a+shear;
        var fire: vec4f = flameAt(vec2f(u,y));
        var side: f32 = clayAt(vec2f(1.37*q.x+0.47*q.z+id,0.91*y-9.0*fract(uniforms.time))).y;
        var plume: f32 = fire.x-5.71*sq(a+0.097)+0.41*(side-0.491);
        var shell: f32 = bell((plume-0.079)*27.71)+fire.z*bell(4.1*a);
        var core: f32 = smoothstep(0.07,0.81,plume);
        var density: f32 = smoothstep(0.0,0.33,y-0.211)+0.217;
        if (depth<stopT) { density *= 0.033; }
        density *= fire.w*(smoothstep(-0.077,0.31,plume)*0.73+0.71*shell);
        var hue: vec3f = mix(vec3f(2.517,0.191,0.003),vec3f(7.731,2.41,0.031),core);
        hue += vec3f(7.711,2.711,0.079)*shell+vec3f(3.791,3.11,0.561)*sq(core);
        var opacity: f32 = 1.0-exp(-stepT*(5.71+6.71*uniforms.heat)*density);
        sum += hue*opacity*tau;
        tau *= 1.0-opacity;
    }
    return vec4f(c*tau+sum*glow(id)*0.87,depth);
}
fn brick(p: vec3f, n: vec3f, ray: vec3f, uv: vec2f, pattern: vec2f, age: f32) -> vec3f {
    var m: vec4f = clayAt(uv * 0.771);
    var s: vec4f = clayAt(uv * 3.11);
    var t: vec2f = pattern;
    t.x += 0.491 * floor(t.y);
    var cellId: vec2f = floor(t);
    var edge: vec2f = abs(fract(t) - vec2f(0.5));
    var joint: f32 = 0.5 - max(edge.x, edge.y);
    var seed: f32 = hashCell(vec2i(cellId));
    // Softer natural hand-laid mortar crevices.
    var erosion: f32 = smoothstep(0.008, 0.068, joint + 0.16 * (s.y - 0.51) + 0.045 * (m.z - 0.5));
    var cool: f32 = sat(m.x * 1.55 - 0.36 + 0.12 * seed);
    var kilnBrick: vec3f = mix(vec3f(0.24, 0.072, 0.028), vec3f(0.38, 0.21, 0.125), seed);
    kilnBrick = mix(kilnBrick, vec3f(0.048, 0.038, 0.034), sat(0.72 * cool + age));
    kilnBrick *= (0.58 + 0.68 * s.z) * (0.48 + 0.78 * s.y);
    // Subtle dark-green damp kiln moss tucked along cool mortar seams.
    var mortarMoss: vec3f = mix(vec3f(0.065, 0.055, 0.044), vec3f(0.036, 0.072, 0.018), smoothstep(0.45, 0.80, m.x));
    var base: vec3f = mix(mortarMoss, kilnBrick, 0.32 + 0.68 * erosion);
    base += vec3f(0.26, 0.25, 0.20) * smoothstep(0.72, 0.85, m.y + 0.12 * s.z);
    var tRef: vec3f = vec3f(0.0, 1.0, 0.0);
    if (abs(n.y) > 0.8) { tRef = vec3f(1.0, 0.0, 0.0); }
    var tangent: vec3f = normalize(cross(n, tRef));
    var b: vec3f = cross(n, tangent);
    var g: vec3f = normalize(n + (s.y - 0.5) * tangent * 0.68 + (s.x - 0.5) * b * 0.74 + (0.90 - erosion) * tangent * 0.36);
    var wet: f32 = sat(m.x + 0.34 * s.y - 0.36);
    return flameLight(p, g, ray, base, wet) * (0.46 + 0.54 * erosion);
}

fn bend(z: f32) -> f32 {
    var front: f32 = -0.331+0.317*sin(0.67*z+0.71)+0.191*sin(z*1.031);
    var farLane: f32 = -0.219+0.791*sin(z*0.671)+0.39*cos(z*0.39-1.0);
    return mix(front,farLane,smoothstep(5.0,11.0,z));
}
fn pavingFinish(p: vec3f, n: vec3f, ray: vec3f, bed: vec4f) -> vec3f {
    var s: vec4f = clayAt(p.xz*1.71);
    var m: vec4f = clayAt(p.xz*0.591);
    var wear: vec4f = clayAt(vec2f(4.71*p.x,3.171*p.z));
    var h: f32 = bed.x;
    var seed: f32 = bed.y;
    var margin: f32 = bed.z;
    var shMask: f32 = smoothstep(0.191,0.671,bed.w);
    var age: f32 = smoothstep(0.451,1.047,abs(p.x-bend(p.z))+0.31*(m.x-0.57));
    var clay: vec3f = mix(vec3f(0.139,0.041,0.019),vec3f(0.397,0.201,0.103),seed);
    clay = mix(clay,vec3f(0.077,0.073,0.069),smoothstep(0.61,0.83,s.x+0.51*(m.y-0.39)));
    var stone: vec3f = mix(vec3f(0.061,0.041,0.029),vec3f(0.191,0.219,0.021),smoothstep(0.441,0.67,m.x));
    age = max(age,smoothstep(0.381,0.891,p.x+0.281*(m.y-0.5))*(1.0-smoothstep(7.1,16.9,p.z)));
    clay = mix(clay,stone,0.91*age);
    clay *= 0.63+0.93*wear.y;
    clay += vec3f(0.31,0.31,0.231)*smoothstep(0.69,0.877,0.619*wear.y+0.39*s.z);
    clay *= (0.317+0.91*s.x+0.391*wear.z)*(0.47+0.53*margin);
    var shCol: vec3f = mix(vec3f(0.061,0.131,0.121),vec3f(0.261,0.179,0.093),fract(seed*7.13));
    var g: vec3f = normalize(n+0.231*(wear.xyz-vec3f(0.5)));
    var c: vec3f = flameLight(p,g,ray,mix(clay,shCol,shMask),0.07);
    var puddle: f32 = smoothstep(0.31,0.671,m.y+0.13*s.y-0.171*age-0.137*wear.w);
    var smoothN: vec3f = normalize(vec3f(0.113*(s.y-0.5),1.0,0.071*(s.x-0.5)-0.117));
    var r: vec3f = reflect(ray,normalize(mix(g,smoothN,puddle*0.93)));
    var wet: vec3f = vec3f(0.193,0.227,0.271)*smoothstep(0.11,0.41,r.y);
    wet *= (0.39+0.71*m.x)*smoothstep(-0.11,0.41,r.z);
    var k: f32 = kilnID(p.z);
    var lamp: vec3f = mouth(k)-p;
    var reflected: f32 = sat(dot(normalize(lamp),r));
    var attenuation: f32 = fireSpread(p.z,k);
    var lobes: vec3f = vec3f(1.19,0.271,0.011)*glow(k)*attenuation;
    wet += lobes*(0.73*pow(reflected,47.0)+4.31*pow(reflected,173.0));
    if (r.x< -0.11) {
        var flight: f32 = (-2.51-p.x)/r.x;
        var landing: vec3f = p+flight*r;
        var id: f32 = kilnID(landing.z);
        var u: vec3f = landing-mouth(id);
        var fire: vec4f = flameAt(vec2f(u.z,u.y+0.917));
        var slit: f32 = smoothstep(-0.913,-0.719,u.y);
        wet += vec3f(9.171,2.831,0.31)*glow(id)*fire.y*slit;
    }
    var sheet: f32 = smoothstep(0.019,0.037,h+0.007*(wear.y-0.511));
    var pool: f32 = (1.0-sheet)*smoothstep(0.117,0.571,n.y)*smoothstep(0.19,0.57,m.x);
    var reflection: f32 = pow(sat(1.0+dot(ray,smoothN)),2.0);
    var glimmer: f32 = smoothstep(0.43,0.731,0.571*s.y+0.71*wear.z-0.39*wear.w);
    var skyGate: f32 = smoothstep(0.21,0.71,r.y+0.271*r.z)*(1.0-smoothstep(0.279,0.513,abs(r.x+0.11)));
    var water: f32 = pool*0.73+glimmer*puddle*skyGate;
    wet += vec3f(0.231,0.251,0.271)*sq(water)*sq(glimmer)*(0.23+0.81*reflection);
    var shine: f32 = sat(puddle+shMask+0.31*s.w);
    c += wet*(1.07*shine+0.31*pool)*(0.07+0.93*margin)*(0.37+0.63*sq(sat(1.0+dot(ray,g))));
    var glint: f32 = sq(sat(n.y))*smoothstep(0.55,0.79,0.69*s.y+0.37*wear.z);
    c += vec3f(0.117,0.137,0.157)*(0.31+0.91*puddle+0.93*shMask)*glint;
    c += vec3f(0.19,0.161,0.137)*wear.w*wear.z*sat(n.y)*shMask;
    var valley: f32 = smoothstep(4.1,14.7,p.z);
    var sun: f32 = smoothstep(0.17,0.69,0.51*m.x+0.41*s.x+0.29*m.y);
    c += vec3f(0.311,0.249,0.167)*valley*sun*sq(sat(n.y));
    c *= 0.591+0.671*sq(m.x)+0.29*wear.y;
    c += vec3f(0.137,0.131,0.121)*wear.w*wear.z*sat(n.y)*age;
    c *= 0.211+0.789*margin;
    c *= 0.49+0.51*sat(0.21+0.79*n.y);
    c *= 0.73 + 0.27 * smoothstep(0.017, 0.43, 1.139 - p.x);
    var stack: f32 = abs(fract((p.z - 5.147) / 3.371 + 0.5) - 0.5);
    c *= 1.0 - 0.72 * smoothstep(4.61, 5.2, p.z) * (1.0 - smoothstep(0.06, 0.19, stack)) * (1.0 - smoothstep(-1.41, -0.71, p.x));
    c *= 1.0 - 0.74 * bell(length(p.xz - vec2f(-1.191, 6.317)) * 3.717);
    c += vec3f(0.079,0.091,0.111)*sq(wear.y)*glimmer*sq(sat(n.y));
    var moss: f32 = smoothstep(0.41,0.711,0.51*m.x+0.71*s.y+0.13*wear.w-0.231*wear.z);
    c += age*vec3f(0.291,0.301,0.031)*moss*sq(wear.y)*sat(n.y+0.19);
    c += vec3f(1.03,0.301,0.011)*glow(k)*attenuation*sq(sat(r.y))*bell(2.71*(p.x+1.41))*sat(n.y)*glimmer;
    return c;
}

// A ray crosses a bilinear patch as a quadratic. Keep the entering
// root even when a ray starts in the opposite half of a saddle.
fn entering(a: f32, b: f32, c: f32) -> f32 {
    var det: f32 = b*b-4.0*a*c;
    if (det<0.0) { return 131.0; }
    var s: f32 = sqrt(det);
    if (b<0.0) { return 2.0*c/max(0.000000001,s-b); }
    if (a< -0.000000001) { return (-b-s)/(2.0*a); }
    return 131.0;
}
fn road(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var freq: vec2f = vec2f(80.0,48.0);
    var vel: vec2f = ray.xz*freq;
    var advance: vec2f = step(vec2f(0.0),vel);
    var inv: vec2f = vec2f(1.0)/max(vec2f(0.0000001),abs(vel));
    var start: f32 = eye.y-gradeY(eye.z);
    var rise: f32 = ray.y-0.117*ray.z;
    var desc: f32 = 0.121*ray.z-rise;
    var d: f32 = 0.0;
    if (desc>0.0) {
        d = max(0.0,(start-0.433-0.121*eye.z)/desc);
    } else if (!rigChanged() || start>0.433+0.121*eye.z) {
        return limit;
    }
    // In a side or downhill view a ray can enter from any boundary.
    if (eye.x< -2.4) {
        if (ray.x<=0.0) { return limit; }
        d = max(d,(-2.4-eye.x)/ray.x+0.00001);
    } else if (eye.x>2.3875) {
        if (ray.x>=0.0) { return limit; }
        d = max(d,(2.3875-eye.x)/ray.x+0.00001);
    }
    if (eye.z>31.97916667) {
        if (ray.z>=0.0) { return limit; }
        d = max(d,(31.97916667-eye.z)/ray.z+0.00001);
    }
    if (eye.z<0.0 && rigChanged()) {
        if (ray.z<=0.0) { return limit; }
        d = max(d,-eye.z/ray.z+0.00001);
    }
    for (var j: i32 = 0; j<1984; j++) {
        if (d>=limit) { break; }
        var q: vec2f = (eye.xz+d*ray.xz)*freq+vec2f(192.0,0.0);
        var lo: vec2f = mix(ceil(q)-vec2f(1.0),floor(q),advance);
        if (lo.x<0.0 || lo.x>382.0 || lo.y>=1535.0) { break; }
        if (lo.y<0.0) {
            if (ray.z<=0.000001) { break; }
            d = -eye.z/ray.z+0.00001;
            continue;
        }
        var cell: vec2i = vec2i(lo);
        var edge: vec2f = abs((floor(lo/8.0)+advance)*8.0-q)*inv;
        var stepT: f32 = min(edge.x,edge.y);
        var y: f32 = start+d*rise;
        if (y+min(0.0,rise)*stepT>textureLoad(ceilingTex,cell/8,0).x) {
            d += stepT+0.0000071;
            continue;
        }
        var h: vec4f = textureLoad(blockTex,cell,0);
        var f: vec2f = q-lo;
        edge = abs(advance-f)*inv;
        stepT = min(edge.x,edge.y);
        var slope: vec2f = h.yz-vec2f(h.x);
        var twist: f32 = h.w-h.z-slope.x;
        var c: f32 = y-h.x-dot(slope,f)-twist*f.x*f.y;
        if (c<=0.0) { return d; }
        var b: f32 = rise-dot(slope,vel)-twist*dot(f.yx,vel);
        var hit: f32 = entering(-twist*vel.x*vel.y,b,c);
        if (hit>=0.0 && hit<=stepT) { return min(limit,d+hit); }
        d += stepT+0.0000071;
    }
    return limit;
}
fn originalBed(p: vec3f, ray: vec3f, d: f32) -> vec4f {
    var q: vec2f = clamp(p.xz*vec2f(80.0,48.0)+vec2f(192.0,0.0),vec2f(0.0),vec2f(382.999,1534.999));
    var ij: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var h: vec4f = textureLoad(blockTex,ij,0);
    var x: f32 = mix(h.x-h.y,h.z-h.w,f.y);
    var z: f32 = mix(h.x-h.z,h.y-h.w,f.x);
    var normal: vec3f = normalize(vec3f(80.0*x,1.0,48.0*z-0.117));
    var bed: vec4f = mix(mix(textureLoad(bedTex,ij,0),textureLoad(bedTex,ij+vec2i(1,0),0),f.x),
                   mix(textureLoad(bedTex,ij+vec2i(0,1),0),textureLoad(bedTex,ij+vec2i(1),0),f.x),f.y);
    return vec4f(pavingFinish(p,normal,ray,bed),d);
}

// Two unequal bevels turn the wet tread down into the exposed riser.
// The tread has a slight fall for drainage. A full pitch drops 0.1428.
fn stairJoint(row: f32) -> vec2f {
    var lip: f32 = 0.284+0.101*(hashCell(vec2i(vec2f(row,71.0)))-0.5);
    return vec2f(lip,0.035-0.1428*row);
}
fn stairTop(z: f32) -> f32 {
    var row: f32 = floor(-z/0.6);
    var q: f32 = -z-0.6*row;
    var joint: vec2f = stairJoint(row);
    var v: f32 = q-joint.x;
    var drop: f32 = 0.012*sat((v+0.018)/0.018)+0.106*sat(v/0.013)+0.0116*sat((v-0.013)/0.018);
    return joint.y-0.022*q-drop;
}

// Restrict the walk to the section of ray crossing the stair envelope.
// Solve each successive face directly, even for a perfectly level view.
fn lowerAlley(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    var best: vec2f = vec2f(limit,0.0);
    var nearD: f32 = 0.0;
    var farD: f32 = limit;
    var h: f32 = eye.y-0.238*eye.z;
    var v: f32 = ray.y-0.238*ray.z;
    if (abs(v)>0.0000001) {
        var times: vec2f = (vec2f(-0.08,0.15)-vec2f(h))/v;
        nearD = max(nearD,min(times.x,times.y));
        farD = min(farD,max(times.x,times.y));
    } else if (h< -0.08 || h>0.15) { return best; }
    if (abs(ray.z)>0.0000001) {
        var gate: f32 = (-0.6-eye.z)/ray.z;
        if (ray.z<0.0) { nearD = max(nearD,gate); }
        else { farD = min(farD,gate); }
    } else if (eye.z> -0.6) { return best; }
    if (nearD>farD) { return best; }
    var a: f32 = -(eye.z+nearD*ray.z)/0.6;
    var b: f32 = -(eye.z+farD*ray.z)/0.6;
    var row: f32 = max(1.0,floor(a));
    var stride: f32 = -sideOf(ray.z);
    var endRow: f32 = max(1.0,floor(b));
    for (var i: i32 = 0; i<96; i++) {
        var joint: vec2f = stairJoint(row);
        var prev: vec2f = vec2f(0.0);
        for (var j: i32 = 0; j<5; j++) {
            var corner: vec2f = vec2f(joint.x-0.018,0.0);
            if (j==1) { corner = vec2f(joint.x,0.012); }
            if (j==2) { corner = vec2f(joint.x+0.013,0.118); }
            if (j==3) { corner = vec2f(joint.x+0.031,0.1296); }
            if (j==4) { corner = vec2f(0.6,0.1296); }
            var slope: f32 = 0.022+(corner.y-prev.y)/(corner.x-prev.x);
            var rate: f32 = ray.y-slope*ray.z;
            if (rate< -0.0000001) {
                var q: f32 = -eye.z-0.6*row;
                var height: f32 = joint.y-0.022*prev.x-prev.y-slope*(q-prev.x);
                var t: f32 = (height-eye.y)/rate;
                var u: f32 = q-t*ray.z;
                var x: f32 = eye.x+t*ray.x;
                if (t>0.0 && t<best.x && u>=prev.x-0.000006 && u<=corner.x+0.000006 && x>= -2.4 && x<=2.3875) {
                    best = vec2f(t,slope);
                }
            }
            prev = corner;
        }
        if (best.x<limit || row==endRow) { break; }
        row += stride;
    }
    return best;
}

// Stitch the first landing to each actual edge sample of the fired bed.
// X runs along the rim. Along Z each strip slopes to the first tread.
fn alleyLanding(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var miss: vec3f = vec3f(limit,0.0,0.0);
    var bound: vec2f = vec2f(0.0,limit);
    for (var k: i32 = 0; k<3; k++) {
        var lo: vec3f = vec3f(-2.4,-0.108,-0.6);
        var hi: vec3f = vec3f(2.3875,0.6,0.0);
        if (abs(ray[k])<0.0000001) {
            if (eye[k]<lo[k] || eye[k]>hi[k]) { return miss; }
        } else {
            var times: vec2f = (vec2f(lo[k],hi[k])-vec2f(eye[k]))/ray[k];
            bound.x = max(bound.x,min(times.x,times.y));
            bound.y = min(bound.y,max(times.x,times.y));
        }
    }
    if (bound.x>bound.y) { return miss; }
    var t: f32 = bound.x;
    var vx: f32 = ray.x*80.0;
    var vz: f32 = ray.z/0.6;
    var edge: f32 = step(0.0,vx);
    var base: f32 = -0.1078;
    for (var i: i32 = 0; i<384; i++) {
        if (t>bound.y) { break; }
        var q: f32 = 192.0+(eye.x+t*ray.x)*80.0;
        var index: f32 = clamp(mix(ceil(q)-1.0,floor(q),edge),0.0,382.0);
        var rim: vec2f = textureLoad(blockTex,vec2i(i32(index),0),0).xy;
        var f: f32 = q-index;
        var g: f32 = 1.0+(eye.z+t*ray.z)/0.6;
        var span: f32 = bound.y-t;
        if (abs(vx)>0.0000001) { span = min(span,abs(edge-f)/abs(vx)); }
        var dx: f32 = rim.y-rim.x;
        var rise: f32 = rim.x-base+dx*f;
        var c: f32 = eye.y+t*ray.y-base-rise*g;
        var b: f32 = ray.y-rise*vz-dx*vx*g;
        var u: f32 = entering(-dx*vx*vz,b,c);
        if (u>= -0.000004 && u<=span+0.000004 && t+u>0.0 && t+u<limit) {
            return vec3f(t+u,80.0*dx*(g+u*vz),(rise+u*dx*vx)/0.6);
        }
        t += span+0.000003;
    }
    return miss;
}


// The lanterns are world-space sources. Broken ripples broaden their
// reflections while the fired edges stay matte above the water film.
fn pavingLight(delta: vec3f, n: vec3f, r: vec3f, wet: f32) -> f32 {
    var radius: f32 = dot(delta,delta);
    var axis: vec3f = delta*inverseSqrt(max(radius,0.00001));
    var glint: f32 = sat(dot(axis,r));
    var lobe: f32 = 0.57*pow(glint,31.0)+1.71*pow(glint,121.0);
    return (0.151*sat(dot(axis,n))+wet*lobe)/(1.11+0.53*radius);
}
fn lowerStone(p: vec3f, n: vec3f, ray: vec3f, distanceToEye: f32) -> vec3f {
    var grit: vec4f = clayAt(p.xz*1.71);
    var moss: vec4f = clayAt(vec2f(p.x+0.31*p.z,p.z)*0.591);
    var wear: vec4f = clayAt(vec2f(4.71*p.x,3.171*p.z+0.89*p.y));
    var gritY: f32 = grit.y-0.5;
    var path: f32 = abs(p.x-0.071-0.19*sin(0.83*p.z));
    var verge: f32 = smoothstep(1.01,1.83,path+0.27*gritY);
    var row: f32 = floor(-p.z/0.6);
    var course: f32 = 2.0*row+step(stairJoint(row).x,-p.z-0.6*row);
    var bond: f32 = 0.51*course+0.11*hashCell(vec2i(vec2f(42.0,course)));
    var tile: f32 = p.x*2.73+bond+0.031*gritY;
    var seed: f32 = hashCell(vec2i(vec2f(floor(tile),course)));
    var xEdge: f32 = 0.5-abs(fract(tile)-0.5);
    var zEdge: f32 = 0.5-abs(fract(-p.z/0.6+0.013*gritY)-0.5);
    var gap: f32 = min(xEdge,1.63*zEdge+0.12*(1.0-n.y));
    var footprint: f32 = min(0.11,1.91*distanceToEye*viewTanHalfFov/uniforms.resolution.y);
    var bevel: f32 = smoothstep(-0.011-footprint,0.069+footprint,gap+0.049*(wear.z-0.5));
    var chip: f32 = smoothstep(0.69,0.81,0.61*grit.z+0.53*wear.y);
    var ash: f32 = smoothstep(0.39,0.771,grit.x+0.57*gritY);
    var clay: vec3f = mix(vec3f(0.119,0.041,0.023),vec3f(0.391,0.231,0.133),seed);
    clay = mix(clay,vec3f(0.091,0.083,0.079),ash);
    var patina: vec3f = mix(vec3f(0.061,0.041,0.029),vec3f(0.171,0.197,0.027),smoothstep(0.419,0.73,moss.x));
    clay = mix(clay,patina,0.91*verge);
    clay *= (0.53+0.91*wear.y)*(0.41+0.89*grit.x+0.39*wear.z)*(0.29+0.71*bevel);
    clay += vec3f(0.31,0.31,0.231)*chip*sq(wear.x);
    var g: vec3f = normalize(n+0.271*(wear.xyz-vec3f(0.5)));
    var pool: f32 = smoothstep(0.31,0.73,moss.y+0.19*gritY-0.13*wear.w)*(1.0-0.73*verge)*sat(n.y);
    var calm: vec3f = normalize(vec3f(0.117*gritY,1.0,0.079*(grit.x-0.5)-0.022));
    var r: vec3f = reflect(ray,normalize(mix(g,calm,pool*0.93)));
    var wet: f32 = (0.17+0.71*pool+0.37*wear.w)*(0.13+0.87*bevel)*sat(0.191+0.81*n.y);
    var fresnel: f32 = sq(sat(1.0+dot(ray,g)));
    var glimmer: f32 = smoothstep(0.49,0.77,0.59*grit.y+0.71*wear.z-0.41*wear.w);
    var c: vec3f = clay*vec3f(0.419,0.461,0.537)*(0.27+0.73*sat(g.y));
    c += vec3f(0.149,0.181,0.217)*wet*(0.231+0.769*fresnel)*smoothstep(-0.21,0.77,r.y+0.17*glimmer);
    c += vec3f(0.157,0.171,0.181)*sq(wear.y)*glimmer*sat(n.y);
    var glowSum: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        var depth: f32 = 4.8*f32(i);
        if (abs(p.z+depth+2.49)>11.9) { continue; }
        var h: f32 = 1.94-0.238*(depth+2.49);
        var reach: f32 = 1.0-smoothstep(7.0,11.9,abs(p.z+depth+2.49));
        var left: f32 = pavingLight(vec3f(-1.54,h,-1.13-depth)-p,g,r,wet);
        var right: f32 = pavingLight(vec3f(1.74,h,-3.44-depth)-p,g,r,wet);
        glowSum += reach*(left+right);
    }
    for (var i: i32 = 0; i<2; i++) {
        var z: f32 = -6.48-10.0*f32(i);
        var h: f32 = 2.08+0.238*z;
        var left: f32 = pavingLight(vec3f(-1.22,h,z)-p,g,r,wet);
        var right: f32 = pavingLight(vec3f(1.22,h,z)-p,g,r,wet);
        glowSum += 1.43*(left+right);
    }
    c += vec3f(2.71,0.531,0.091)*(0.45+0.71*uniforms.heat)*glowSum*(0.31+0.43*grit.y);
    c *= 0.61+0.61*sq(moss.x)+0.37*wear.y;
    c *= 0.51+0.49*sat(0.27+0.73*n.y);
    c += verge*vec3f(0.171,0.197,0.041)*glimmer*sq(wear.y)*sat(n.y+0.19);
    return c;
}


// The retaining edges continue beneath the workshops. The outer ground
// follows the lower street and the shallower grade below the first kiln.
fn yardHeight(z: f32) -> f32 {
    return 0.117*z+0.121*min(z,0.0)+0.105*max(z-10.0,0.0)-0.31;
}
fn alleyWallHeight(xz: vec2f) -> f32 {
    var q: vec2f = clamp(xz*vec2f(80.0,48.0)+vec2f(192.0,0.0),vec2f(0.0),vec2f(382.99997,1534.9999));
    if (xz.y<= -0.6) { return stairTop(xz.y); }
    var h: vec4f = textureLoad(blockTex,vec2i(q),0);
    var f: vec2f = fract(q);
    var rim: f32 = mix(h.x,h.y,f.x);
    if (xz.y<0.0) { return mix(-0.1078,rim,1.0+xz.y/0.6); }
    return 0.117*xz.y+mix(rim,mix(h.z,h.w,f.x),f.y);
}
fn alleyYard(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var nearD: f32 = hit.w;
    var n: vec3f = vec3f(0.0,1.0,0.0);
    for (var i: i32 = 0; i<3; i++) {
        var slope: f32 = 0.117;
        var base: f32 = -0.31;
        if (i==0) { slope = 0.238; }
        if (i==2) { slope = 0.222; base -= 1.05; }
        var rate: f32 = ray.y-slope*ray.z;
        if (rate>= -0.0000001) { continue; }
        var t: f32 = (base+slope*eye.z-eye.y)/rate;
        if (t<=0.0 || t>=nearD) { continue; }
        var p: vec3f = eye+t*ray;
        if (i==0 && p.z>0.00001) { continue; }
        if (i==1 && (p.z< -0.00001 || p.z>10.00001)) { continue; }
        if (i==2 && p.z<9.99999) { continue; }
        if (p.z<=31.97916667 && p.x>= -2.4 && p.x<=2.3875) { continue; }
        nearD = t;
        n = normalize(vec3f(0.0,1.0,-slope));
    }
    for (var i: i32 = 0; i<3; i++) {
        var face: vec3f = vec3f(-1.0,0.0,0.0);
        var edge: f32 = 2.4;
        if (i==1) { face = vec3f(1.0,0.0,0.0); edge = 2.3875; }
        if (i==2) { face = vec3f(0.0,0.0,1.0); edge = 31.97916667; }
        var rate: f32 = dot(face,ray);
        if (rate>= -0.0000001) { continue; }
        var t: f32 = (edge-dot(face,eye))/rate;
        if (t<=0.0 || t>=nearD) { continue; }
        var p: vec3f = eye+ray*t;
        if (i<2 && p.z>31.97916667) { continue; }
        if (i==2 && (p.x< -2.4 || p.x>2.3875)) { continue; }
        if (p.y<yardHeight(p.z) || p.y>alleyWallHeight(p.xz)) { continue; }
        nearD = t;
        n = face;
    }
    if (nearD>=hit.w) { return hit; }
    var p: vec3f = eye+ray*nearD;
    var st: vec2f = p.xz;
    if (abs(n.x)>0.5) { st = p.zy; }
    if (n.z>0.5) { st = p.xy; }
    var soil: vec4f = clayAt(st*0.41);
    var dust: vec4f = clayAt(st*3.31);
    var stoneCell: vec2f = st*vec2f(1.73,3.91)+0.031*dust.xy;
    stoneCell.x += 0.47*floor(stoneCell.y);
    var gap: vec2f = abs(fract(stoneCell)-vec2f(0.5));
    var bond: f32 = 1.0-smoothstep(0.413,0.497,max(gap.x,gap.y));
    var stone: vec3f = mix(vec3f(0.047,0.037,0.031),vec3f(0.21,0.14,0.081),hashCell(vec2i(floor(stoneCell))));
    var moss: f32 = smoothstep(0.39,0.77,soil.x+0.27*dust.y);
    var c: vec3f = mix(stone,vec3f(0.103,0.123,0.041),moss)*(0.41+0.59*bond);
    c *= (0.21+0.71*dust.y+0.57*soil.z)*(0.51+0.49*sat(n.y));
    c += vec3f(0.079,0.093,0.121)*dust.w*sq(soil.y);
    return vec4f(c,nearD);
}
fn paving(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var result: vec4f = hit;
    var d: f32 = road(eye,ray,result.w);
    if (d<result.w) { result = originalBed(eye+ray*d,ray,d); }
    if (!rigChanged()) { return result; }
    var landing: vec3f = alleyLanding(eye,ray,result.w);
    var tread: vec2f = lowerAlley(eye,ray,min(result.w,landing.x));
    if (tread.x<min(result.w,landing.x)) {
        var p: vec3f = eye+tread.x*ray;
        var n: vec3f = normalize(vec3f(0.0,1.0,-tread.y));
        result = vec4f(lowerStone(p,n,ray,tread.x),tread.x);
    } else if (landing.x<result.w) {
        var p: vec3f = eye+landing.x*ray;
        var n: vec3f = normalize(vec3f(-landing.y,1.0,-landing.z));
        var old: vec3f = originalBed(vec3f(p.x,p.y,-p.z),ray,landing.x).rgb;
        var stone: vec3f = lowerStone(p,n,ray,landing.x);
        result = vec4f(mix(old,stone,smoothstep(0.0,0.37,-p.z)),landing.x);
    }
    return alleyYard(eye,ray,result);
}

fn firebox(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (ray.x> -0.001) { return hit; }
    var depth: f32 = (-1.761-eye.x)/ray.x;
    if (depth>hit.w) { return hit; }
    var p: vec3f = eye+depth*ray;
    if (p.z>18.1 || p.z< -0.09) { return hit; }
    var rise: f32 = p.y-gradeY(p.z);
    if (rise>2.639) {
        var o: vec2f = vec2f(eye.x+2.794,eye.y-gradeY(eye.z)-2.639);
        var v: vec2f = vec2f(ray.x,ray.y-0.117*ray.z);
        var a: f32 = dot(v,v);
        var b: f32 = dot(o,v);
        var h: f32 = b*b-a*(dot(o,o)-1.033*1.033);
        if (h<0.0 || a<0.000001) { return hit; }
        depth = (-b-sqrt(h))/a;
        p = eye+depth*ray;
        if (p.z>18.1 || p.z< -0.09 || depth<=0.0 || depth>=hit.w) { return hit; }
    }
    var k: f32 = kilnID(p.z);
    var q: vec3f = p-mouth(k);
    var radial: vec2f = vec2f(q.z,max(0.0,q.y));
    var r: f32 = length(radial);
    if (r>1.493 || q.y< -0.917) {
        var u: f32 = max(p.y-gradeY(p.z)-2.639,0.0);
        var n: vec3f = normalize(vec3f(p.x+2.794,u,-0.117*u));
        var uv: vec2f = vec2f(p.z,p.y-gradeY(p.z)-q.x);
        var c: vec3f = brick(p,n,ray,uv,uv*vec2f(2.75,5.71),0.111);
        var stone: vec4f = clayAt(uv*1.91);
        var fines: vec4f = clayAt(uv*5.71);
        var weather: f32 = smoothstep(0.461,0.671,0.61*stone.x+0.39*fines.y);
        var dapple: f32 = smoothstep(0.417,0.793,stone.y+0.317*(fines.z-0.51));
        c *= 0.341+0.731*stone.z+0.411*weather;
        c += vec3f(0.317,0.289,0.231)*weather*dapple*sq(fines.z);
        c += vec3f(0.167,0.171,0.031)*smoothstep(0.541,0.781,0.71*clayAt(uv*0.61).x+0.27*stone.y)*dapple;
        c += vec3f(0.491,0.397,0.321)*stone.w*sq(fines.y);
        c *= 0.71+0.63*dapple;
        return vec4f(c,depth);
    }
    var start: vec3f = mouth(k);
    var ro: vec3f = eye-start;
    var n: vec3f = vec3f(1.0,0.0,0.0);
    var reach: f32 = depth;
    var band: f32 = -1.0;
    var enter: f32 = depth;
    for (var j: i32 = 0; j<5; j++) {
        var layer: f32 = f32(j);
        var rad: f32 = 1.317-0.161*min(layer,3.0);
        var t: f32 = (-0.097*layer-ro.x)/ray.x;
        var here: vec3f = ro+ray*t;
        if (length(vec2f(max(here.y,0.0),here.z))>=rad) {
            reach = t;
            n = vec3f(1.0,0.0,0.0);
            break;
        }
        var endX: f32 = 0.097*(layer+1.0);
        if (j==4) { endX = 1.913; enter = t; }
        reach = (-endX-ro.x)/ray.x;
        var farP: vec3f = ro+ray*reach;
        if (farP.y< -0.917 || length(vec2f(max(farP.y,0.0),farP.z))>rad) {
            var a: f32 = dot(ray.yz,ray.yz);
            var b: f32 = dot(ro.yz,ray.yz);
            var disc: f32 = b*b-a*(dot(ro.yz,ro.yz)-rad*rad);
            var top: f32 = (-b+sqrt(max(0.0,disc)))/max(a,0.0000001);
            var side: f32 = (sideOf(ray.z)*rad-ro.z)*reciprocal(ray.z);
            var floorT: f32 = (-0.917-ro.y)*reciprocal(ray.y);
            if (ray.y<0.0 && floorT>t && floorT<reach) { reach = floorT; n = vec3f(0.0,1.0,0.0); }
            if (ro.y+side*ray.y<=0.0 && side>t && side<reach) { reach=side; band = 3.0-min(layer,3.0); n=vec3f(0.0,0.0,-1.0); }
            if (ro.y+top*ray.y>0.0 && top>t && top<reach) { reach=top; band = 3.0-min(layer,3.0); n=normalize(vec3f(0.0,-ro.yz-top*ray.yz)); }
            break;
        }
    }
    if (reach>hit.w) { return hit; }
    var wall: vec3f = ro+reach*ray;
    var wp: vec3f = eye+ray*reach;
    var axis: vec2f = vec2f(wall.z,max(0.0,wall.y));
    var angle: f32 = atan2(axis.y,sideOf(axis.x)*max(abs(axis.x),0.000001));
    var radius: f32 = length(axis);
    var pattern: vec2f = vec2f(angle*6.37,(radius-0.834)*6.21);
    if (wall.y<0.0) { pattern.x = wall.y*6.311; }
    var patina: vec2f = vec2f(wall.z,wall.y);
    if (n.x<0.71) {
        var arc: f32 = angle*0.811;
        if (wall.y<0.0) { arc = wall.y; }
        patina = vec2f(wall.x,arc);
        if (n.y>0.97 && wall.y<0.0) { patina.y = wall.z; }
        pattern = patina*vec2f(3.911,6.371);
    }
    var c: vec3f = brick(wp,n,ray,patina,pattern,0.09);
    var grid: vec2f = pattern+vec2f(0.491*floor(pattern.y),0.0);
    var joint: vec2f = abs(fract(grid)-vec2f(0.5));
    var wear: vec4f = clayAt(1.61*patina);
    var recess: f32 = smoothstep(0.373,0.467,max(joint.x,joint.y)+0.51*(wear.x-0.47));
    var ash: f32 = smoothstep(0.47,0.81,0.511*wear.y+0.271*wear.x+0.221*wear.z);
    var nearFire: f32 = smoothstep(0.271,0.691,-wall.x);
    var face: f32 = sat(0.49-0.43*n.z+0.37*n.y);
    var breakage: f32 = sat(1.0-0.81*recess+0.14*wear.w);
    var brickLight: f32 = hashCell(vec2i(floor(grid)));
    var score: f32 = bell(31.71*(joint.y-0.461))*wear.w;
    var state: f32 = 0.431+0.411*brickLight+0.319*wear.x;
    var spore: f32 = smoothstep(0.711,0.831,0.37*wear.z+0.47*wear.y+0.19*wear.w);
    var rim: f32 = smoothstep(0.66,1.0,breakage)*bell(23.71*(radius-1.311));
    c *= (0.29+0.29*nearFire)*(0.31+0.91*wear.z)*breakage;
    c += vec3f(0.157,0.129,0.091)*ash*breakage;
    var light: f32 = glow(k)*nearFire*face*(0.31+0.691*breakage)*(0.039+0.91*wear.y)*(0.39+0.91*wear.z);
    var spall: f32 = smoothstep(0.19,0.83,wear.x+0.47*(wear.y-0.5)+0.27*(wear.z-0.5));
    light *= 0.11+1.531*spall;
    c += vec3f(1.357,0.211,0.021)*light*(0.19+0.89*wear.z)*sat(0.67-0.75*wall.y);
    c += vec3f(0.21,0.091,0.021)*glow(k)*sq(sat(1.23-radius))*breakage;
    c += flameTint()*(0.017+0.097*sat(-wall.x))*glow(k)*sat(1.19-0.71*radius);
    c *= 0.63+0.71*wear.z;
    c += vec3f(0.091,0.073,0.051)*smoothstep(0.391,0.83,ash+0.19*wear.z)*spall;
    c *= state*(0.419+0.891*sq(sat(wear.x+0.113)));
    c += vec3f(0.371,0.29,0.231)*spore;
    c += vec3f(0.21,0.083,0.037)*(rim+0.417*score)*brickLight;
    c += vec3f(0.179,0.041,0.007)*sat(1.0+wall.x)*glow(k)*nearFire;
    var front: f32 = sat(1.0+wall.x*2.37);
    var salt: vec4f = clayAt((patina+0.437*patina.yx)*2.071);
    var crust: f32 = smoothstep(0.37,0.831,0.67*salt.y+0.39*wear.y);
    var broken: f32 = sat(0.11+0.37*breakage+0.73*crust);
    c += vec3f(0.119,0.097,0.083)*sq(salt.z)*broken*front;
    c += vec3f(0.151,0.087,0.041)*glow(k)*crust*sat(1.93-radius)*face;
    c += vec3f(0.51,0.41,0.31)*wear.w*sq(salt.y)*front;
    c += vec3f(0.319,0.061,0.003)*glow(k)*broken*sat(wear.z+0.43*salt.y)*sat(-1.93*wall.x)*sat(1.537-radius);
    c *= 0.777+0.633*crust;
    var edge: f32 = clamp((radius-0.834)/0.161,0.0,3.999);
    // A reveal lies on an integral brick course. Reconstructing the
    // radius after an oblique hit can round to either adjacent course.
    // Preserve the original wide shot. The portrait lens and the free
    // camera bring the reveals close enough to see this instability.
    if (band>=0.0 && (rigChanged() || uniforms.resolution.x<1.41*uniforms.resolution.y)) { edge = band; }
    var proud: f32 = smoothstep(0.17,0.491,fract(edge)+0.091*(wear.x-0.5));
    var cavity: f32 = 1.0-smoothstep(0.017,0.171,fract(edge)+0.131*(wear.y-0.511));
    var soot: f32 = smoothstep(0.371,0.891,wear.x+0.311*(salt.z-0.411));
    var tip: f32 = bell(9.71*(fract(edge)-0.871+0.31*(salt.y-0.47)));
    var inset: f32 = sat(1.0+2.21*wall.x)*sat(n.x);
    var occ: f32 = mix(0.77,0.397+0.47*proud+0.11*soot,inset);
    var fine: f32 = smoothstep(0.273,0.819,0.37*wear.x+0.41*salt.y+0.31*wear.z);
    var lost: f32 = smoothstep(0.079,0.193,abs(fract(pattern.x+0.051*salt.y)-0.5));
    c *= mix(1.11,0.731+0.39*fine,lost);
    c += vec3f(0.261,0.119,0.039)*sat(0.53-0.51*n.y)*spall*sq(1.0-recess)*glow(k);
    c *= occ*(0.41+0.59*breakage)*(1.0-0.53*cavity*front);
    c += vec3f(0.207,0.119,0.071)*tip*inset*broken;
    c += vec3f(0.371,0.067,0.007)*glow(k)*nearFire*(0.27+0.83*wear.z)*sat(1.27-radius);
    if (wall.x< -0.381) {
        return hearth(ro,ray,max(enter,depth-0.31/ray.x),reach,c,k);
    }
    return vec4f(c,reach);
}

fn chimney(id: f32) -> vec3f {
    var z: f32 = 12.291+5.17*id;
    return vec3f(-2.379+0.191*id,5.631+0.117*z-0.217*id,z);
}
// Integrate the smoke in world space, front to back within each
// column. Each chimney or vent is clipped by the nearest solid.
fn ash(eye: vec3f, ray: vec3f, bg: vec3f, stopT: f32) -> vec3f {
    if (abs(ray.z)<0.000001 || ray.y<0.043 || ray.x>0.41) { return bg; }
    var color: vec3f = bg;
    var t: f32 = turnTime();
    for (var i: i32 = 0; i<5; i++) {
        var k: f32 = f32(i);
        var origin: vec3f = chimney(1.0-k);
        var width: f32 = 0.29;
        if (i>=2) {
            var z: f32 = 11.741-3.371*(k-2.0);
            origin = vec3f(-1.781,gradeY(z)+2.577,z);
            width = 0.117;
        }
        var middle: f32 = (origin.z-eye.z)/ray.z;
        var rise: f32 = eye.y+ray.y*middle-origin.y;
        if (middle< -2.61 || rise< -1.37 || middle>stopT+2.61) { continue; }
        var spread: f32 = width+max(0.0,rise)*0.431;
        var off: f32 = eye.x+ray.x*middle-origin.x-0.637*rise;
        if (abs(off)>4.91*spread+1.31) { continue; }
        var sum: vec3f = vec3f(0.0);
        var tr: f32 = 1.0;
        var path: f32 = min(2.61,2.73*spread+0.47);
        var stride: f32 = path*0.125;
        for (var j: i32 = 0; j<16; j++) {
            var d: f32 = middle-path+stride*(f32(j)+0.5);
            if (d>stopT+stride) { break; }
            var p: vec3f = eye+ray*d-origin;
            var h: f32 = max(0.0,p.y);
            var f: f32 = 0.31*sin(2.0*t-1.311*h+k)+0.231*cos(3.0*t+3.31*h+k);
            var crosswind: vec2f = p.xz-vec2f(0.41+f,0.217)*h;
            var r: f32 = width+0.377*h;
            var radial: f32 = length(crosswind)/r;
            if (radial>2.47) { continue; }
            var st: vec2f = vec2f(crosswind.x+0.397*p.z+k*1.071,0.517*h+0.291*crosswind.y-9.0*fract(uniforms.time));
            var curls: vec4f = clayAt(0.67*crosswind+vec2f(0.49*h,0.437*h-9.0*fract(uniforms.time)));
            st += 0.61*(curls.xy-vec2f(0.5));
            var wind: vec4f = clayAt(st);
            var eddy: vec4f = clayAt(vec2f(crosswind.y,0.0)+2.0*st+0.43*(wind.yx-vec2f(0.5)));
            var mist: f32 = smoothstep(0.51,0.761,0.57*wind.x+0.37*eddy.x+0.137*eddy.y+0.37*curls.x-0.19*radial);
            var envelope: f32 = (1.0-smoothstep(0.0,2.391,radial))*smoothstep(-0.07,0.117,p.y);
            var plume: f32 = mist*envelope*(1.0-smoothstep(0.37,3.61,h));
            var a: f32 = 1.0-exp(-2.371*stride*plume*smoothstep(-stride,0.0,stopT-d));
            var light: vec3f = mix(vec3f(0.119,0.091,0.093),vec3f(1.731,1.531,1.391),sat(1.171*eddy.x+0.19*h-0.21*wind.x));
            if (i>=2) { a *= 0.397*uniforms.heat; light *= vec3f(1.0,0.941,0.891); }
            sum += tr*a*light;
            tr *= 1.0-a;
        }
        color = tr*color+sum;
    }
    return color;
}
fn workshopWall(q: vec3f, st: vec3f, m: vec4f) -> vec3f {
    var local: vec2f = vec2f(q.x + q.z, q.y);
    var planks: f32 = 0.65 + 0.35 * sin(local.y * 28.0 + 1.4 * m.x);
    var cell: vec2f = fract(local * vec2f(0.54, 0.72) + vec2f(0.5));
    var panel: vec2f = abs(cell - vec2f(0.5));
    var beam: f32 = smoothstep(0.42, 0.475, max(panel.x, panel.y));
    var shojiBox: f32 = 1.0 - smoothstep(0.26, 0.30, max(panel.x, panel.y));
    var lattice: vec2f = abs(fract(local * vec2f(7.5, 5.2)) - vec2f(0.5));
    var paper: f32 = shojiBox * (1.0 - smoothstep(0.32, 0.42, max(lattice.x, lattice.y)));
    // Charred dark-cedar siding & warm cream plaster gable panels with lantern-lit shoji panes.
    var timber: vec3f = vec3f(0.075, 0.052, 0.038) * planks * (0.65 + 0.65 * m.x);
    var plaster: vec3f = vec3f(0.54, 0.47, 0.38) * (0.62 + 0.45 * m.y);
    var wall: vec3f = mix(timber, plaster, smoothstep(-0.12, 0.36, st.y) * 0.78);
    wall = mix(wall, vec3f(0.042, 0.028, 0.022), max(beam, shojiBox));
    wall += vec3f(0.92, 0.56, 0.22) * paper * (0.45 + 0.55 * uniforms.heat);
    return wall;
}

fn horizon(p: vec2f) -> vec3f {
    let q = clamp(p*vec2f(1280.0,384.0)-vec2f(0.5),vec2f(0.0),vec2f(1278.999,382.999));
    return textureSampleLevel(hillsTex,claySampler,(q+vec2f(0.5))/vec2f(1280.0,384.0),0.0).rgb;
}

fn panorama(eye: vec3f) -> f32 {
    var shift: f32 = 0.17*length(eye-shotEye());
    var angle: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.027,0.55,angle+shift+0.37*roll+0.49*abs(rigFov()-1.0));
}

fn skyline(eye: vec3f, ray: vec3f) -> vec3f {
    var film: vec2f = (ray.xy/max(0.001,ray.z)+vec2f(1.313,0.0))/vec2f(2.19,0.911);
    var blend: f32 = panorama(eye);
    if (blend<=0.0) { return horizon(film); }

    var t: f32 = turnTime();
    var elev: f32 = ray.y;
    var sunDir: vec3f = normalize(vec3f(0.32, 0.56, 0.76));
    var sunAlign: f32 = sat(dot(ray, sunDir));

    // Full-dome autumn overcast sky tuned for expose() contrast (isotropic zenith, zero pole pinch).
    var dome: vec2f = ray.xz / (max(elev, 0.0) + 0.38);
    var domeRot: vec2f = vec2f(0.8 * dome.x - 0.6 * dome.y, 0.6 * dome.x + 0.8 * dome.y);
    var c1: f32 = noise2(dome * 1.15 + vec2f(0.11 * sin(t), 0.08 * cos(t)));
    var c2: f32 = noise2(domeRot * 2.55 + vec2f(-0.07 * cos(t), 0.09 * sin(t)));
    var c3: f32 = clayAt(domeRot * 0.82 + vec2f(0.05 * sin(t), -0.04 * cos(t))).x;
    var c4: f32 = noise2(dome * 4.8 - vec2f(0.06 * cos(t), 0.05 * sin(t)));
    var cloudField: f32 = sat(0.44 * c1 + 0.28 * c2 + 0.16 * c3 + 0.12 * c4);
    var cloudCover: f32 = smoothstep(0.28, 0.74, cloudField);
    var cloudRim: f32 = smoothstep(0.50, 0.84, cloudField);
    var domeFade: f32 = smoothstep(0.04, 0.34, elev);

    var skyLow: vec3f = vec3f(0.98, 1.16, 1.36);
    var skyZen: vec3f = vec3f(0.16, 0.28, 0.50);
    var col: vec3f = mix(skyLow, skyZen, smoothstep(0.05, 0.78, elev));
    var cloudShade: vec3f = vec3f(0.28, 0.35, 0.47);
    var cloudMid: vec3f = vec3f(0.76, 0.84, 0.96);
    var cloudLit: vec3f = vec3f(1.22, 1.28, 1.36);
    var cloudCol: vec3f = mix(cloudShade, cloudMid, cloudCover);
    cloudCol = mix(cloudCol, cloudLit, cloudRim * (0.55 + 0.45 * sunAlign));
    col = mix(col, cloudCol, (0.28 + 0.62 * smoothstep(0.24, 0.78, cloudField)) * domeFade);
    col += vec3f(0.38, 0.34, 0.26) * sq(sunAlign) * smoothstep(-0.04, 0.46, elev) * (0.42 + 0.58 * cloudRim);

    // 360-degree layered misty Japanese cedar/pine mountain ridges (seam-free S^1 dirXZ).
    var horizLen: f32 = sqrt(max(0.0001, dot(ray.xz, ray.xz)));
    var dirXZ: vec2f = ray.xz / horizLen;
    var ridgeMask: f32 = smoothstep(-0.24, -0.04, elev) * (1.0 - smoothstep(0.44, 0.68, elev));
    var slopeBias: f32 = 0.068 * dirXZ.y;

    if (ridgeMask > 0.001) {
        for (var i: i32 = 0; i < 5; i++) {
            var k: f32 = f32(i);
            var par: vec2f = eye.xz * (0.0035 * (k + 1.0));
            var broad: f32 = noise2(dirXZ * (2.4 + 0.82 * k) + vec2f(k * 7.3, -k * 5.1) + par);
            var crag: f32 = noise2(dirXZ * (6.8 + 1.55 * k) + vec2f(-k * 11.2, k * 6.7) + par * 1.4);
            var pineA: f32 = noise2(dirXZ * (32.0 + 10.0 * k) + vec2f(19.3 * k, -13.7 * k));
            var pineB: f32 = noise2(dirXZ * (72.0 + 18.0 * k) + vec2f(-23.1 * k, 31.4 * k));
            var canopy: f32 = (0.013 + 0.0045 * k) * smoothstep(0.26, 0.84, 0.58 * pineA + 0.42 * pineB);

            var baseH: f32 = 0.255 - 0.044 * k + slopeBias * (1.0 - 0.10 * k);
            var ridgeH: f32 = baseH + (0.115 - 0.011 * k) * (broad - 0.44) + 0.032 * (crag - 0.5) + canopy;
            var below: f32 = 1.0 - smoothstep(-0.004, 0.004, elev - ridgeH);

            var foli: vec4f = clayAt(dirXZ * (2.8 + 1.4 * k) + vec2f(elev * 6.5 + 0.09 * sin(t), k * 2.41 + 0.07 * cos(t)));
            var depthFrac: f32 = k * 0.25;
            var farMistCol: vec3f = vec3f(0.68, 0.75, 0.85);
            var pineCol: vec3f = vec3f(0.092, 0.168, 0.132) * (0.68 + 0.62 * foli.y);
            var autumnPatch: f32 = smoothstep(0.62, 0.86, foli.x * 0.55 + pineA * 0.45) * smoothstep(1.2, 3.8, k);
            pineCol = mix(pineCol, vec3f(0.30, 0.105, 0.042), autumnPatch * 0.48);
            var ridgeCol: vec3f = mix(farMistCol, pineCol, 0.24 + 0.66 * depthFrac);
            ridgeCol += vec3f(0.11, 0.14, 0.18) * smoothstep(0.0, 0.16, ridgeH - elev) * (1.0 - 0.55 * depthFrac);

            col = mix(col, ridgeCol, below * ridgeMask);

            // Drifting valley mist nestled along the base of each ridge.
            var hAbove: f32 = elev - ridgeH;
            var mistRibbon: f32 = smoothstep(0.36, 0.78, foli.x - hAbove * 3.4 - 0.12) * smoothstep(-0.16, 0.04, hAbove);
            mistRibbon *= (1.0 - smoothstep(0.02, 0.18, hAbove));
            col += vec3f(0.135, 0.165, 0.215) * mistRibbon * (0.55 + 0.45 * (1.0 - depthFrac)) * ridgeMask;
        }
    }

    // Grounded misty cedar-and-maple valley hillside below the horizon (nadir-safe).
    var groundMask: f32 = 1.0 - smoothstep(-0.14, 0.03, elev);
    if (groundMask > 0.001) {
        var hillDrop: f32 = max(eye.y - gradeY(eye.z) + 3.2, 2.4);
        var groundDist: f32 = clamp(hillDrop / max(0.055, -elev + 0.035), 4.0, 92.0);
        var gPos: vec2f = eye.xz + ray.xz * groundDist;
        var gBroad: vec4f = clayAt(gPos * 0.14 + vec2f(1.7, -2.3));
        var gFine: vec4f = clayAt(gPos * 0.44 + vec2f(-3.1, 4.2));
        var gCanopy: f32 = noise2(gPos * 1.15);
        var gCrowns: f32 = noise2(gPos * 2.6 + vec2f(4.3, -1.7));
        var terrace: f32 = smoothstep(0.34, 0.74, noise2(gPos * vec2f(0.19, 0.31)));

        var cedarDark: vec3f = vec3f(0.042, 0.082, 0.062);
        var cedarMoss: vec3f = vec3f(0.118, 0.172, 0.096);
        var slopeCol: vec3f = mix(cedarDark, cedarMoss, sat(0.36 * gBroad.y + 0.34 * gFine.z + 0.18 * gCanopy + 0.12 * gCrowns));
        slopeCol *= 0.76 + 0.46 * smoothstep(0.22, 0.80, gCrowns);
        slopeCol = mix(slopeCol, vec3f(0.085, 0.082, 0.074), terrace * 0.28);

        var maple: f32 = smoothstep(0.64, 0.86, gBroad.x) * smoothstep(0.40, 0.78, gCanopy);
        slopeCol = mix(slopeCol, vec3f(0.30, 0.082, 0.028), maple * 0.76);

        var villageGlow: f32 = exp(-sq(gPos.x * 0.13) - sq((gPos.y - 6.0) * 0.065));
        slopeCol += vec3f(0.19, 0.072, 0.020) * (0.42 + 0.58 * uniforms.heat) * villageGlow;

        var distMist: f32 = 1.0 - exp(-max(0.0, groundDist - 7.0) * 0.024);
        var valleyFog: f32 = sat(distMist * (0.64 + 0.36 * gBroad.w));
        var groundFinal: vec3f = mix(slopeCol, vec3f(0.46, 0.54, 0.64), valleyFog * 0.82);
        col = mix(col, groundFinal, groundMask);
    }

    if (blend>=1.0) { return col; }
    return mix(horizon(film),col,blend);
}

fn buildings(eye: vec3f, ray: vec3f) -> vec4f {
    var hit: vec3f = trace(eye,ray,47.0);
    if (hit.y<0.0) {
        return vec4f(skyline(eye,ray),hit.x);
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
    var normal: vec3f = u.xyz*sideOf(q.x);
    if (edge.y < edge.x) { normal = v.xyz*sideOf(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*sideOf(q.z); }

    var tex: vec2f = q.xy;
    if (edge.x<min(edge.y,edge.z)) { tex = q.zy; }
    if (edge.y<min(edge.z,edge.x)) { tex = q.xz; }
    if (key==5.0) {
        var stain: vec4f = clayAt(tex*1.73);
        var moss: vec4f = clayAt(tex.yx*4.71);
        var mortar: vec3f = brick(p,normal,ray,tex,tex*vec2f(3.27,6.71),0.11);
        var green: vec3f = vec3f(0.191,0.207,0.039)*sq(stain.x)*(0.31+0.91*moss.z);
        var chips: f32 = smoothstep(0.471,0.791,0.611*moss.x+0.471*stain.z);
        var top: f32 = sat(normal.y+0.471*chips+0.29*moss.w);
        var corner: f32 = min(max(edge.x,edge.y),min(max(edge.y,edge.z),max(edge.z,edge.x)));
        mortar *= 0.371+0.831*stain.z;
        mortar += green*chips+vec3f(0.51,0.29,0.111)*chips*top*stain.w;
        mortar += vec3f(0.271,0.193,0.137)*(1.0-smoothstep(0.0,0.017,corner))*sq(stain.y);
        var z: f32 = mouth(kilnID(p.z)).z;
        var facing: f32 = sat(normal.y+0.33*normal.x);
        var depth: f32 = abs(p.y-gradeY(z)-0.19);
        var edgeT: f32 = smoothstep(0.51,0.91,stain.y+0.21*moss.w);
        mortar += vec3f(0.23,0.197,0.171)*edgeT*sq(moss.z);
        var direct: f32 = glow(kilnID(p.z))*exp(-abs(p.z-z)*1.31-3.71*depth);
        mortar += vec3f(1.617,0.437,0.091)*direct*(0.061+0.931*facing)*stain.z;
        mortar *= 0.491+0.71*stain.y;
        var fleck: vec4f = clayAt(vec2f(p.z+p.x,p.y-p.z*0.19)*4.71);
        var raised: f32 = smoothstep(0.37,0.691,stain.x+0.29*(fleck.z-0.47));
        mortar += vec3f(0.341,0.261,0.137)*sq(moss.y)*raised*(0.31+0.57*facing);
        mortar += vec3f(1.711,0.47,0.079)*direct*(0.31+0.93*top)*sq(fleck.z);
        mortar += vec3f(0.31,0.279,0.227)*fleck.w*moss.y;
        var joint: f32 = abs(fract(p.z*3.271-0.47+0.171*moss.x)-0.5);
        var cavity: f32 = smoothstep(0.427,0.501,joint+0.097*(stain.y-0.23))*sat(normal.x+normal.y);
        mortar *= (1.0-0.811*cavity)*(0.49+0.81*fleck.z+0.571*stain.x);
        mortar += vec3f(0.931,0.391,0.137)*sq(raised)*direct*pow(sat(0.119+normal.y),3.0);
        return vec4f(mortar,hit.x);
    }
    if (key==3.0) {
        var stone: vec3f = brick(p,normal,ray,tex,tex*vec2f(3.911,7.91),0.0);
        if (i==7) {
            var glazeDust: vec4f = clayAt(tex*1.319);
            stone *= 0.61+0.97*glazeDust.x;
            stone += vec3f(0.271,0.191,0.119)*sq(glazeDust.y)*sat(normal.y+0.231);
            var foot: f32 = min(length(p.xz-vec2f(1.469,1.511))-0.237,length(p.xz-vec2f(1.373,2.261))-0.237);
            foot = min(foot,min(length(p.xz-vec2f(1.433,3.047))-0.29,length(p.xz-vec2f(0.996,2.661))-0.069));
            stone *= 0.37+0.63*smoothstep(0.0,0.153,foot);
        }
        if (i>=48 && i<56) {
            var unit: vec2f = vec2f(tex.x*4.0,tex.y*11.11);
            unit.x += 0.5*floor(unit.y);
            var groove: vec2f = abs(fract(unit)-vec2f(0.5));
            var edgeLight: f32 = smoothstep(0.391,0.493,groove.y);
            var speck: vec4f = clayAt(tex*1.117);
            stone *= 0.191+1.131*speck.z;
            stone += vec3f(0.241,0.171,0.117)*(edgeLight+speck.w)*sat(0.31+normal.x);
            stone *= 0.63+1.57*sat(normal.x);
        }
        return vec4f(stone,hit.x);
    }
    var m: vec4f = clayAt(tex*vec2f(1.631,0.31));
    var c: vec3f = vec3f(0.091,0.037,0.017)*(0.31+1.91*m.x)*(0.41+0.71*m.y);
    if (key==4.0) { c = workshopWall(q,st,m); }
    if (key==2.0) {
        var ridge: f32 = sin(51.117*tex.x);
        c = vec3f(0.091,0.081,0.071)*(0.51+0.41*ridge);
        normal = normalize(normal+u.xyz*ridge*0.619);
    }
    var knots: vec4f = clayAt(tex*vec2f(6.71,1.37));
    if (key==1.0) {
        var grain: f32 = 0.43+0.59*cos(tex.x*111.71+11.11*m.x+3.33*knots.x);
        c *= 0.81+0.47*grain+0.71*knots.y;
        c += vec3f(0.231,0.179,0.11)*smoothstep(0.49,0.79,0.39*m.y+0.47*knots.y+0.21*knots.w);
        var trim: f32 = smoothstep(0.93,0.997,max(max(abs(st.y*st.z),abs(st.x*st.z)),abs(st.x*st.y)));
        c += vec3f(0.173,0.097,0.041)*trim;
    }
    c = flameLight(p,normal,ray,c,0.13)*(1.211+0.41*knots.z);
    if (key==2.0) {
        var crisp: f32 = bell((fract(3.17*tex.y)-0.091)*11.31);
        c += vec3f(0.491,0.53,0.63)*sat(0.17+normal.y)*(crisp+sq(knots.y))*knots.x;
        c += vec3f(0.211,0.191,0.163)*knots.y*smoothstep(0.951,0.999,abs(st.z));
    }
    if (key==4.0) { c += vec3f(0.61,0.471,0.313)*sq(sat(st.y))*m.x; }
    if (key==1.0) { c += vec3f(0.37,0.23,0.119)*sq(knots.z)*knots.y*sat(0.411+0.511*normal.y-0.31*normal.x); }
    return vec4f(c,hit.x);
}

// Timber workshops step down the bluff. Each uses a local frame with +x
// pointing into the building and +z uphill. Hits store distance, surface and axis.
fn wareBox(best: vec3f, o: vec3f, inv: vec3f, radius: vec3f, kind: f32) -> vec3f {
    var mid: vec3f = -o*inv;
    var span: vec3f = radius*abs(inv);
    var lo: vec3f = mid-span;
    var hi: vec3f = mid+span;
    var enter: f32 = max(lo.x,max(lo.y,lo.z));
    if (enter<=0.0001 || enter>=min(best.x,min(hi.x,min(hi.y,hi.z)))) { return best; }
    var axis: f32 = -sideOf(inv.x);
    if (lo.y>lo.x) { axis = -2.0*sideOf(inv.y); }
    if (lo.z>max(lo.x,lo.y)) { axis = -3.0*sideOf(inv.z); }
    return vec3f(enter,kind,axis);
}

fn wareLamp(best: vec3f, o: vec3f, d: vec3f) -> vec3f {
    var scale: vec3f = vec3f(6.1,3.41,6.1);
    var q: vec3f = o*scale;
    var v: vec3f = d*scale;
    var inv: f32 = 1.0/dot(v,v);
    var center: f32 = -dot(q,v)*inv;
    var nearest: vec3f = q+center*v;
    var h: f32 = 1.0-dot(nearest,nearest);
    if (h<=0.0) { return best; }
    var t: f32 = center-sqrt(h*inv);
    if (t>0.0001 && t<best.x) { return vec3f(t,7.0,0.0); }
    return best;
}

// Cut a barrel-vaulted fire chamber back into the brickwork. The visible
// returns of the arch obscure the coals when viewed at a grazing angle.
fn wareKiln(best: vec3f, o: vec3f, d: vec3f, inv: vec3f) -> vec3f {
    var outer: vec3f = wareBox(best,o+vec3f(0.15,0.0,0.0),inv,vec3f(0.165,0.826,0.774),8.0);
    if (outer.x>=best.x || outer.z != -1.0) { return outer; }
    var q: vec3f = o+outer.x*d;
    if (q.y < -0.49 || sq(q.z)+sq(max(q.y,0.0))>=sq(0.517)) { return outer; }
    var back: f32 = -0.014*inv.x-o.x*inv.x;
    var jamb: f32 = (0.517*sideOf(d.z)-o.z)*inv.z;
    if (d.y<0.0) { jamb = min(jamb,(-0.49-o.y)*inv.y); }
    var a: f32 = dot(d.yz,d.yz);
    var b: f32 = dot(q.yz,d.yz);
    var discr: f32 = b*b-a*(dot(q.yz,q.yz)-sq(0.517));
    if (discr>0.0 && a>0.0000001) {
        var ceilingT: f32 = outer.x+(-b+sqrt(discr))/a;
        if (o.y+ceilingT*d.y>0.0) { jamb = min(jamb,ceilingT); }
    }
    if (jamb<min(best.x,back)) { return vec3f(jamb,10.0,0.0); }
    if (back<best.x) { return vec3f(back,9.0,-1.0); }
    return best;
}

fn wareHouse(o: vec3f, d: vec3f, inv: vec3f, limit: f32, side: f32, ridge: f32, pitch: f32, lip: f32, seed: f32) -> vec3f {
    var best: vec3f = vec3f(limit,0.0,0.0);
    var shell: vec3f = wareBox(best,o-vec3f(2.171,0.5*ridge,0.0),inv,vec3f(2.171,0.5*ridge,2.211),1.0);
    var point: vec3f = o+shell.x*d;
    if (point.y<=ridge-pitch*abs(point.z)) { best = shell; }
    best = wareBox(best,o-vec3f(2.141,-0.43,0.0),inv,vec3f(2.227,1.01,2.253),2.0);

    // Shear the ray instead of sampling the sloping tiles.
    for (var i: i32 = 0; i<2; i++) {
        var wing: f32 = 2.0*f32(i)-1.0;
        var slope: f32 = wing*pitch;
        var q: vec3f = vec3f(o.x-2.21+0.5*lip,o.y+slope*o.z-ridge,o.z-wing*1.188);
        var v: vec3f = vec3f(inv.x,reciprocal(d.y+slope*d.z),inv.z);
        best = wareBox(best,q,v,vec3f(2.21+0.5*lip,0.091,1.189),3.0);
    }
    best = wareBox(best,o-vec3f(2.21-0.5*lip,ridge+0.103,0.0),inv,vec3f(2.26+0.5*lip,0.111,0.128),4.0);

    var oven: f32 = 1.191*side;
    var fired: bool = seed<0.43;
    if (fired) {
        var crown: f32 = ridge+0.911+1.07*seed;
        var flue: vec3f = o-vec3f(1.143,crown,oven);
        best = wareBox(best,flue+vec3f(0.0,1.139,0.0),inv,vec3f(0.276,1.139,0.276),2.0);
        best = wareBox(best,flue,inv,vec3f(0.347,0.103,0.347),12.0);
    }

    var front: f32 = (-0.711-o.x)*inv.x;
    var rear: f32 = (0.147-o.x)*inv.x;
    if (min(front,rear)>best.x || max(front,rear)<=0.0) { return best; }
    var eave: f32 = ridge-2.211*pitch;
    var reach: f32 = lip+0.044;
    var soffit: vec3f = vec3f(o.x+0.5*reach,o.y-0.29*o.x-2.621,o.z);
    var below: vec3f = vec3f(inv.x,reciprocal(d.y-0.29*d.x),inv.z);
    best = wareBox(best,soffit,below,vec3f(0.5*reach+0.017,0.072,2.187),6.0);
    best = wareBox(best,o-vec3f(-0.054,eave-0.08,0.0),inv,vec3f(0.08,0.107,2.227),5.0);
    best = wareBox(best,o-vec3f(-0.051,2.451,0.0),inv,vec3f(0.076,0.106,2.218),5.0);
    best = wareBox(best,o-vec3f(-0.072,0.61,0.0),inv,vec3f(0.092,0.085,2.217),5.0);
    for (var i: i32 = 0; i<4; i++) {
        var post: f32 = 1.417*(f32(i)-1.5);
        var cap: f32 = 0.5*(ridge-abs(post)*pitch);
        best = wareBox(best,o-vec3f(-0.029,cap,post),inv,vec3f(0.079,cap,0.075),5.0);
    }

    var lampZ: f32 = 1.36;
    if (side>0.0) { lampZ = -0.95; }
    var lamp: vec3f = o-vec3f(-0.46,1.94,lampZ);
    best = wareBox(best,lamp-vec3f(0.203,0.446,0.0),inv,vec3f(0.289,0.039,0.041),5.0);
    best = wareBox(best,lamp-vec3f(0.0,0.339,0.0),inv,vec3f(0.014,0.131,0.014),5.0);
    best = wareLamp(best,lamp,d);
    if (fired) {
        var portal: vec3f = o-vec3f(0.0,1.193,oven);
        best = wareKiln(best,portal,d,inv);
        best = wareBox(best,portal-vec3f(-0.219,-0.583,0.0),inv,vec3f(0.234,0.068,0.817),2.0);
    } else {
        // The indigo split curtain hangs in front of the paper doors.
        for (var i: i32 = 0; i<3; i++) {
            var fold: f32 = f32(i)-1.0;
            var drop: vec3f = vec3f(-0.143-0.016*fold,1.943,0.427*fold);
            best = wareBox(best,o-drop,inv,vec3f(0.015,0.439+0.017*fold,0.206),11.0);
        }
    }
    return best;
}

// A paper screen sits behind the posts. Blur its fine lattice as the
// projected period falls below the pixel footprint.
fn wareScreen(uv: vec2f, wall: vec3f, stain: vec4f, seed: f32, width: f32) -> vec3f {
    var pane: f32 = floor(uv.x+0.5);
    var a: vec2f = vec2f(fract(uv.x+0.5)-0.5,uv.y);
    var distanceToFrame: f32 = max(abs(a.x)-0.396,abs(a.y)-0.436);
    var opening: f32 = 1.0-smoothstep(-0.009-width,0.009+width,distanceToFrame);
    var thin: vec2f = abs(fract(a*vec2f(10.0,6.0)+vec2f(0.5))-vec2f(0.5));
    var lattice: f32 = smoothstep(0.041,0.131,min(thin.x,thin.y));
    lattice = mix(lattice,0.68,smoothstep(0.014,0.061,width));
    var lamp: f32 = hashCell(vec2i(vec2f(pane+8.0,17.0+floor(seed*251.0))));
    var paper: f32 = (0.47+0.71*lamp)*(0.37+0.67*uniforms.heat)*(0.67+0.43*stain.x);
    paper *= 1.0-0.73*smoothstep(0.29,0.78,abs(a.x-0.14)+abs(a.y+0.19));
    var rim: f32 = 1.0-smoothstep(0.013,0.073+width,abs(distanceToFrame));
    var frameWood: vec3f = mix(wall,vec3f(0.021,0.013,0.009),rim);
    var lit: vec3f = vec3f(0.029,0.016,0.009)+vec3f(0.749,0.359,0.111)*lattice*paper;
    return mix(frameWood,lit,opening);
}

fn wareShade(p: vec3f, ray: vec3f, q: vec3f, found: vec3f, side: f32, ridge: f32, pitch: f32, seed: f32) -> vec3f {
    var kind: f32 = found.y;
    var axis: f32 = found.z;
    var n: vec3f = vec3f(side*sideOf(axis),0.0,0.0);
    if (abs(axis)==2.0) { n = vec3f(0.0,sideOf(axis),0.0); }
    if (abs(axis)==3.0) { n = vec3f(0.0,0.0,sideOf(axis)); }
    var uv: vec2f = q.zy;
    if (abs(axis)==3.0) { uv = q.xy; }
    if (abs(axis)==2.0) { uv = q.zx; }
    var lampZ: f32 = 1.36;
    if (side>0.0) { lampZ = -0.95; }
    var lamp: vec3f = vec3f(-0.46,1.94,lampZ)-q;
    var furnace: vec3f = vec3f(-0.341,1.193,1.191*side)-q;
    var flare: f32 = 0.45+0.71*uniforms.heat;
    flare *= 1.0+0.057*sin(4.0*turnTime()+17.0*seed);
    var width: f32 = found.x*rigFov()/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.397));
    var footprint: f32 = min(0.311,width/max(0.117,abs(dot(ray,n))));
    var stain: vec4f = clayAt(uv+vec2f(3.7*seed,1.43));
    var pores: vec4f = clayAt(uv*vec2f(4.91,2.33));
    if (kind==7.0) {
        var rel: vec3f = -lamp*vec3f(6.1,3.41,6.1);
        var ribs: f32 = 0.5+0.5*cos(59.0*rel.y);
        var paperLight: f32 = (0.51+0.49*sat(1.0-rel.y*rel.y))*(0.71+0.41*pores.y);
        paperLight *= 1.0-0.43*ribs*(1.0-smoothstep(0.009,0.041,width));
        var collar: f32 = smoothstep(0.817,0.85,abs(rel.y));
        var glowPaper: vec3f = mix(vec3f(2.71,0.531,0.091),vec3f(2.87,1.23,0.317),step(0.69,seed));
        return mix(glowPaper*paperLight*flare,vec3f(0.067,0.041,0.024),collar);
    }
    if (kind==9.0 || kind==10.0) {
        var coals: vec2f = vec2f(-furnace.z,0.49-furnace.y);
        var fire: vec4f = flameAt(vec2f(1.49,1.81)*coals);
        var intensity: f32 = (0.57+uniforms.heat)*(0.73+0.29*stain.x);
        if (kind==10.0) {
            var joint: f32 = smoothstep(0.37,0.49,abs(fract(q.x*11.0)-0.5));
            return vec3f(0.881,0.131,0.017)*intensity*(0.37+1.1*pores.y)*(0.21+0.69*sat(1.0+3.0*q.x))*(1.0-0.69*joint);
        }
        var clinker: vec3f = vec3f(1.391,0.191,0.013)*(0.17+1.3*pores.w+0.57*pores.y);
        return intensity*(clinker+vec3f(3.13,1.491,0.191)*(fire.y+0.43*fire.z));
    }

    var c: vec3f = vec3f(0.0);
    if (kind==2.0 || kind==8.0 || kind==12.0) {
        var block: vec2f = uv*vec2f(2.83,5.91);
        if (kind==8.0 && axis == -1.0) {
            var angle: f32 = atan2(furnace.z,max(0.0001,-furnace.y));
            var r: f32 = length(vec2f(furnace.z,min(furnace.y,0.0)));
            if (r<0.719 && furnace.y<0.0) { block = vec2f(0.5+4.14*angle,5.0*(r-0.517)); }
        }
        c = brick(p,n,ray,uv,block,0.041);
        c += vec3f(0.089,0.103,0.029)*sq(pores.x)*smoothstep(0.51,0.93,stain.x);
        if (kind==12.0 && axis==2.0) {
            var gap: vec2f = abs(q.xz-vec2f(1.143,1.191*side));
            c *= 0.04+0.96*smoothstep(0.177,0.203,max(gap.x,gap.y));
        }
    } else if (kind==3.0 || kind==4.0 || kind==6.0) {
        if (kind==3.0 && abs(axis)==2.0) { n = normalize(vec3f(0.0,1.0,pitch*sideOf(q.z)))*sideOf(axis); }
        if (kind==6.0 && abs(axis)==2.0) { n = normalize(vec3f(-0.29*side,1.0,0.0))*sideOf(axis); }
        var tile: vec2f = vec2f(q.x,abs(q.z));
        var tangent: vec3f = vec3f(side,0.0,0.0);
        if (kind==6.0) { tile = vec2f(q.z,q.x); tangent = vec3f(0.0,0.0,1.0); }
        var arc: f32 = sin(43.11*tile.x);
        var roll: f32 = 1.0-smoothstep(0.029,0.147,footprint);
        var cap: vec3f = normalize(n+tangent*(0.47*arc*roll));
        var base: vec3f = vec3f(0.109,0.111,0.129)*(0.79+0.24*arc*roll+0.21*stain.y);
        c = flameLight(p,cap,ray,base,0.239);
        var joint: f32 = bell(13.0*(fract(3.53*tile.y)-0.113));
        var shine: f32 = (0.077+0.23*joint+0.13*sq(pores.y))*stain.x;
        c += vec3f(0.67,0.751,0.943)*shine*sat(cap.y+0.119)*(0.41+0.71*uniforms.glaze);
        if (kind==4.0) { c *= 0.391+0.779*smoothstep(0.03,0.189,fract(q.x*2.81)); }
    } else if (kind==11.0) {
        // A bowl motif on the indigo curtain.
        var mark: vec2f = (q.zy-vec2f(0.0,1.911))*vec2f(2.081,3.39);
        var bowl: f32 = length(mark+vec2f(0.0,0.157));
        var motif: f32 = (1.0-smoothstep(0.67,0.711,bowl))*step(mark.y,-0.023);
        motif += bell(21.0*(mark.y-0.113))*step(abs(mark.x),0.743);
        motif += bell(13.0*(mark.y+0.891))*step(abs(mark.x),0.39);
        var indigo: vec3f = mix(vec3f(0.013,0.043,0.061),vec3f(0.131,0.039,0.017),step(0.779,seed));
        c = mix(indigo,vec3f(0.611,0.537,0.39),sat(motif))*(0.77+0.21*cos(34.1*q.z)+0.241*pores.x);
    } else {
        var timber: vec2f = uv;
        if (kind==5.0 && (abs(q.y-2.451)<0.109 || abs(q.y-0.61)<0.1)) { timber = uv.yx; }
        var knot: vec4f = clayAt(timber*vec2f(5.13,0.447));
        var grain: f32 = 0.49+0.51*cos(timber.x*113.7+6.7*stain.x+5.17*knot.x);
        var plank: vec3f = vec3f(0.119,0.049,0.023)*(0.53+0.51*grain+0.79*knot.y)*(0.29+1.1*stain.x);
        plank += vec3f(0.279,0.189,0.111)*smoothstep(0.51,0.91,knot.y+0.111*knot.w);
        c = flameLight(p,n,ray,plank,0.131);
        if (kind==1.0) {
            var eave: f32 = ridge-2.211*pitch;
            var plaster: vec3f = vec3f(0.311,0.261,0.191)*(0.71+0.49*stain.x+0.17*pores.z);
            var reveal: f32 = smoothstep(0.031,0.241,abs(q.z)) * smoothstep(0.09,0.31,ridge-q.y-pitch*abs(q.z));
            if (q.y>eave) { c = mix(c,plaster,reveal); }
            else {
                var row: f32 = 1.487;
                if (q.y>2.61) { row = 3.367; }
                var st: vec2f = vec2f(uv.x*0.706,(q.y-row)*0.661);
                if (abs(axis)==3.0) { st.x -= 0.51; }
                if (row<2.0 || eave>4.01) { c = wareScreen(st,c,stain,seed,footprint); }
                else { c = mix(c,plaster,0.73); }
            }
        }
    }
    // Bounce warm light onto nearby cedar and masonry.
    var localN: vec3f = vec3f(n.x*side,n.yz);
    var light: f32 = sat(dot(localN,lamp)*inverseSqrt(0.001+dot(lamp,lamp)));
    var warmth: f32 = flare*(0.141+0.86*light)/(0.141+dot(lamp,lamp));
    if (seed<0.43) { warmth += (0.31+uniforms.heat)*0.71/(0.29+dot(furnace,furnace)); }
    c += vec3f(1.0,0.349,0.077)*warmth*(vec3f(0.029)+0.217*c)*(0.49+0.71*pores.y);
    return c;
}

fn pottersRow(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (!rigChanged() || (eye.z>=-0.1 && ray.z>=0.0)) { return hit; }
    var best: vec3f = vec3f(hit.w,0.0,0.0);
    var localHit: vec3f = vec3f(0.0);
    var style: vec4f = vec4f(0.0);
    for (var bank: i32 = 0; bank<2; bank++) {
        var side: f32 = 2.0*f32(bank)-1.0;
        var d: vec3f = vec3f(side*ray.x,ray.yz);
        var across: f32 = side*eye.x-2.0-0.2*f32(bank);
        if (across < -0.711 && across+d.x*best.x < -0.711) { continue; }
        var inv: vec3f = inverseRay(d);
        var first: f32 = (-0.711-across)*inv.x;
        var last: f32 = (4.481-across)*inv.x;
        for (var i: i32 = 0; i<9; i++) {
            var id: f32 = f32(i);
            var z: f32 = -2.49-4.8*id;
            var o: vec3f = vec3f(across,eye.y-0.238*z,eye.z-z);
            var lower: vec2f = (vec2f(-1.47,-2.38)-o.yz)*inv.yz;
            var upper: vec2f = (vec2f(7.23,2.38)-o.yz)*inv.yz;
            var lo: vec2f = min(lower,upper);
            var hi: vec2f = max(lower,upper);
            var start: f32 = max(0.0,max(min(first,last),max(lo.x,lo.y)));
            var endT: f32 = min(best.x,min(max(first,last),min(hi.x,hi.y)));
            if (start>=endT) { continue; }
            var seed: f32 = hashCell(vec2i(vec2f(id,28.0+side)));
            var tall: f32 = hashCell(vec2i(vec2f(id,81.0+side)));
            var ridge: f32 = 4.109+0.631*seed+1.019*step(0.471,tall);
            var pitch: f32 = 0.409+0.127*tall;
            var lip: f32 = 0.511+0.103*tall;
            if (i==1 || i==3) { lip = 0.279; }
            var found: vec3f = wareHouse(o,d,inv,best.x,side,ridge,pitch,lip,seed);
            if (found.x<best.x) {
                best = found;
                style = vec4f(side,ridge,pitch,seed);
                localHit = o+found.x*d;
            }
        }
    }
    if (best.x>=hit.w) { return hit; }
    var col: vec3f = wareShade(eye+best.x*ray,ray,localHit,best,style.x,style.y,style.z,style.w);
    return vec4f(col,best.x);
}

// The transverse roofs over the downhill passage turn up at the gable ends.
// Trace the roof panels in sheared coordinates, then shade in timber space.
fn gateSlab(o: vec3f, inv: vec3f, span: vec3f, prior: vec4f) -> vec4f {
    var a: vec3f = -o*inv-abs(inv)*span;
    var b: vec3f = -o*inv+abs(inv)*span;
    var d: f32 = max(max(a.x,a.y),a.z);
    if (d<0.0 || d>min(min(b.x,b.y),b.z) || d>=prior.w) { return prior; }
    var n: vec3f = vec3f(0.0,0.0,-sign(inv.z));
    if (a.x==d) { n = vec3f(-sign(inv.x),0.0,0.0); }
    if (a.y==d) { n = vec3f(0.0,-sign(inv.y),0.0); }
    return vec4f(n,d);
}

fn kilnGate(eye: vec3f, ray: vec3f, z: f32, ahead: vec4f) -> vec4f {
    var o: vec3f = eye-vec3f(0.0,0.238*z,z);
    if ((abs(o.z)>0.78 && o.z*ray.z>=0.0) || abs(o.z)>0.78+ahead.w*abs(ray.z)) { return ahead; }
    var inv: vec3f = inverseRay(ray);
    var crossbar: vec4f = gateSlab(o-vec3f(0.0,2.633,0.0),inv,vec3f(1.91,0.14,0.124),vec4f(0.0,0.0,0.0,ahead.w));
    crossbar = gateSlab(o-vec3f(0.0,2.943,0.0),inv,vec3f(1.96,0.081,0.243),crossbar);
    var roof: vec4f = gateSlab(o-vec3f(0.0,3.315,0.0),inv,vec3f(2.063,0.078,0.083),crossbar);
    var timber: vec4f = roof;
    var stone: vec4f = roof;
    var lamp: vec4f = roof;
    var t: f32 = turnTime();
    for (var i: i32 = 0; i<2; i++) {
        var side: f32 = f32(i)*2.0-1.0;
        var slope: f32 = side*0.432;
        var dv: vec3f = vec3f(ray.x,ray.y+ray.z*slope,ray.z);
        var bias: vec3f = vec3f(o.x,o.y-3.246+o.z*slope,o.z-side*0.349);
        var pane: vec4f = gateSlab(bias,inverseRay(dv),vec3f(2.069,0.05,0.349),roof);
        if (pane.w<roof.w) { roof = vec4f(normalize(pane.xyz+vec3f(0.0,0.0,slope*pane.y)),pane.w); }
        var post: vec3f = o-vec3f(side*1.42,0.0,0.0);
        timber = gateSlab(post-vec3f(0.0,1.617,0.0),inv,vec3f(0.121,1.384,0.141),timber);
        timber = gateSlab(post-vec3f(0.0,2.856,0.0),inv,vec3f(0.207,0.079,0.538),timber);
        stone = gateSlab(post-vec3f(0.0,0.083,0.0),inv,vec3f(0.174,0.262,0.179),stone);
        stone = gateSlab(post-vec3f(0.0,0.37,0.0),inv,vec3f(0.204,0.039,0.203),stone);
        var grip: vec3f = o-vec3f(side*1.22,2.08,0.32);
        timber = gateSlab(grip-vec3f(0.0,0.395,0.0),inv,vec3f(0.013,0.345,0.013),timber);
        var scale: vec3f = vec3f(6.35,4.047,6.35);
        var u: vec3f = grip*scale;
        var v: vec3f = ray*scale;
        var a: f32 = dot(v,v);
        var b: f32 = dot(v,u);
        var h: f32 = b*b-a*(dot(u,u)-1.0);
        if (h>0.0) {
            var d: f32 = (-b-sqrt(h))/a;
            if (d>0.0 && d<lamp.w) { lamp = vec4f(normalize((u+v*d)*scale),d); }
        }
    }
    var hit: vec4f = crossbar;
    if (roof.w<hit.w) { hit = roof; }
    if (timber.w<hit.w) { hit = timber; }
    if (stone.w<hit.w) { hit = stone; }
    if (lamp.w<hit.w) { hit = lamp; }
    if (hit.w>=ahead.w) { return ahead; }
    var p: vec3f = o+ray*hit.w;
    var n: vec3f = hit.xyz;
    var toLamp: vec3f = vec3f(sideOf(p.x)*1.22,2.08,0.32)-p;
    var lampPower: f32 = (0.52+1.09*uniforms.heat)*(1.0+0.052*sin(3.0*t+z+p.x)+0.041*cos(5.0*t-z));
    var rim: f32 = 1.0-sat(-dot(ray,n));
    var plank: vec2f = vec2f(p.x+p.z*0.51,p.y+z);
    if (hit.w==timber.w) { plank = plank.yx; }
    var grit: vec4f = clayAt(plank*vec2f(2.64,19.7));
    if (hit.w==lamp.w) {
        var v: f32 = p.y-2.08;
        var hoops: f32 = smoothstep(0.79,0.971,cos(v*213.0));
        var paper: vec3f = mix(vec3f(1.0,0.185,0.024),vec3f(1.38,0.659,0.175),bell(v*7.3)*(1.0-rim));
        paper *= lampPower*(1.43+0.261*grit.y-0.431*hoops);
        return vec4f(mix(paper,vec3f(0.092,0.047,0.024),smoothstep(0.199,0.216,abs(v))),hit.w);
    }
    var c: vec3f = vec3f(0.323,0.139,0.062)*(0.32+grit.z+0.31*grit.x);
    if (hit.w==stone.w) { c = vec3f(0.254,0.257,0.279)*(0.47+clayAt(p.xy*6.3+p.z).x); }
    if (hit.w==roof.w) {
        var rib: f32 = cos(37.5*p.x);
        var row: f32 = smoothstep(0.661,0.934,cos(31.7*p.z));
        c = vec3f(0.127,0.174,0.23)*(0.86+0.239*rib-0.29*row+0.48*grit.y);
        c += vec3f(0.27,0.32,0.41)*smoothstep(0.8,1.0,rib)*(0.37+0.59*rim);
    }
    var light: f32 = 0.59+0.36*n.y+0.16*n.z;
    var fire: vec3f = flameTint()*lampPower*(0.061+0.39*sat(dot(n,normalize(toLamp))))/(0.072+dot(toLamp,toLamp));
    var col: vec3f = c*(vec3f(light)+fire)+vec3f(0.071,0.089,0.13)*rim*rim;
    return vec4f(col,hit.w);
}

// A capped retaining curb turns back to the shelf at the outer end of
// the side lane. The nearest stone or maple spray hides the lower yard.
fn terraceCurb(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (!rigChanged() || ray.x<=0.0 || eye.x+ray.x*hit.w<2.47) { return hit; }
    var inv: vec3f = inverseRay(ray);
    var none: vec4f = vec4f(0.0,0.0,0.0,hit.w);
    var bounds: vec4f = gateSlab(eye-vec3f(4.84,0.57,1.03),inv,vec3f(2.39,1.29,2.41),none);
    if (bounds.w>=hit.w) { return hit; }

    var o: vec3f = eye-vec3f(5.67,0.0,1.11);
    var base: vec4f = gateSlab(o-vec3f(0.0,-0.141,0.0),inv,vec3f(0.163,0.421,1.49),none);
    base = gateSlab(o-vec3f(-1.509,-0.141,1.349),inv,vec3f(1.531,0.421,0.141),base);
    var cap: vec4f = gateSlab(o-vec3f(0.0,0.333,0.0),inv,vec3f(0.203,0.061,1.521),none);
    cap = gateSlab(o-vec3f(-1.509,0.333,1.349),inv,vec3f(1.581,0.061,0.175),cap);
    for (var i: i32 = 0; i<2; i++) {
        var post: vec3f = o-vec3f(0.0,0.0,1.339*f32(i)-1.031*f32(1-i));
        base = gateSlab(post-vec3f(0.0,-0.013,0.0),inv,vec3f(0.211,0.527,0.201),base);
        cap = gateSlab(post-vec3f(0.0,0.549,0.0),inv,vec3f(0.233,0.057,0.233),cap);
    }
    var face: vec4f = base;
    if (cap.w<base.w) { face = cap; }
    var result: vec4f = hit;
    if (face.w<hit.w) {
        var p: vec3f = eye+face.w*ray;
        var st: vec2f = p.zy;
        if (abs(face.z)>0.5) { st = p.xy; }
        if (face.y>0.5) { st = p.zx; }
        var fleck: vec4f = clayAt(st*4.17);
        var stain: vec4f = clayAt(st*1.33+vec2f(0.37));
        var masonry: vec2f = st*vec2f(2.09,5.13)+vec2f(0.13,0.49);
        masonry.x += 0.49*floor(masonry.y);
        if (cap.w<base.w) { masonry = vec2f(1.71*st.x,0.5); }
        var joint: vec2f = abs(fract(masonry)-vec2f(0.5));
        var seam: f32 = max(joint.x,joint.y)+0.051*(fleck.x-0.51);
        var rock: f32 = hashCell(vec2i(floor(masonry)));
        var edge: f32 = 1.0-smoothstep(0.43,0.518,seam);
        var light: f32 = 0.51+0.53*face.y+0.23*face.z;
        var c: vec3f = mix(vec3f(0.077,0.061,0.057),vec3f(0.279,0.222,0.179),rock);
        c *= light*(0.37+0.93*fleck.z+0.39*stain.y)*(0.19+0.81*edge);
        var moss: f32 = smoothstep(0.49,0.81,stain.x+0.27*(fleck.y-0.41)+0.17*face.y);
        c += vec3f(0.131,0.149,0.031)*moss*sq(fleck.y);
        c += vec3f(0.39,0.411,0.46)*sq(fleck.w)*sat(face.y+0.23*edge);
        result = vec4f(c,face.w);
    }

    // Low shrubs root just beyond the coping. Sample the leaves on each
    // rounded crown so the red sprays separate when viewed from above.
    for (var i: i32 = 0; i<8; i++) {
        var f: f32 = f32(i);
        var seed: f32 = hashCell(vec2i(vec2f(f32(i),113.0)));
        var z: f32 = -0.27+0.417*f;
        var tall: f32 = 0.53+0.213*seed+0.091*cos(2.31*f);
        var center: vec3f = vec3f(6.27+0.123*sin(1.71*f),yardHeight(z)+tall*0.89,z);
        var scale: vec3f = vec3f(0.51, tall,0.39+0.11*seed);
        var rel: vec3f = (eye-center)/scale;
        var v: vec3f = ray/scale;
        var invSq: f32 = 1.0/dot(v,v);
        var mid: f32 = -dot(rel,v)*invSq;
        if (mid<=0.0 || mid>result.w+0.91) { continue; }
        var closest: vec3f = rel+v*mid;
        var r2: f32 = dot(closest,closest);
        if (r2>=1.0) { continue; }
        var t: f32 = mid-sqrt((1.0-r2)*invSq);
        if (t<=0.0 || t>=result.w) { continue; }
        var q: vec3f = rel+v*t;
        var st: vec2f = q.zy+q.x*vec2f(0.37,0.71)+vec2f(2.37*f,0.53*f);
        var tuft: f32 = noise2(st*4.17);
        var leaves: vec4f = clayAt(st*0.37);
        var cover: f32 = 0.19+0.57*tuft+0.37*leaves.y+0.11*leaves.w;
        if (r2>cover) { continue; }
        var sheen: f32 = sat(0.23+0.57*q.y+0.39*leaves.y+0.17*q.z);
        var red: f32 = smoothstep(0.37,0.71,leaves.x+0.39*tuft);
        var c: vec3f = mix(vec3f(0.079,0.039,0.013),vec3f(0.673,0.061,0.009),red);
        c += vec3f(0.631,0.311,0.039)*sq(leaves.w)*smoothstep(0.43,0.79,tuft);
        result = vec4f(c*(0.13+0.97*sq(sheen))*(0.37+0.97*leaves.z),t);
    }
    return result;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var scene: vec4f = buildings(eye,ray);
    scene = pottersRow(eye,ray,scene);
    scene = kilnGate(eye,ray,-6.8,scene);
    scene = kilnGate(eye,ray,-16.8,scene);
    scene = paving(eye,ray,scene);
    scene = terraceCurb(eye,ray,scene);
    scene = firebox(eye,ray,scene);
    var blend: f32 = panorama(eye);
    var original: vec3f = scene.rgb;
    if (blend<1.0) {
        var haze: f32 = 0.0171*(0.87+0.611*clayAt((ray.xy+vec2f(0.071*sin(turnTime()),0.081*cos(turnTime())))*vec2f(2.171,5.171)).y);
        var mist: f32 = 1.0-exp(-haze*max(scene.w-6.311,0.0));
        var veil: vec3f = mix(scene.rgb,vec3f(0.691,0.743,0.839),mist);
        original = veil;
    }
    var t: f32 = turnTime();
    var mistCoord: vec2f = ray.xz*2.15+vec2f(ray.y*3.4+0.071*sin(t),-ray.y*2.1+0.081*cos(t));
    var haze: f32 = 0.0145*(0.85+0.55*clayAt(mistCoord).y);
    var isSky: f32 = smoothstep(46.2,46.95,scene.w);
    var geomDist: f32 = min(max(scene.w-6.311,0.0),26.0);
    var mistGeom: f32 = (1.0-exp(-haze*geomDist))*(0.64+0.24*(1.0-smoothstep(-0.08,0.38,ray.y)));
    var mistSky: f32 = 0.22*(1.0-smoothstep(0.02,0.36,ray.y))*smoothstep(-0.28,-0.02,ray.y);
    var mist: f32 = mix(mistGeom,mistSky,isSky);
    var veilCol: vec3f = mix(vec3f(0.60,0.67,0.77),vec3f(0.74,0.79,0.88),smoothstep(-0.12,0.34,ray.y));
    var veil: vec3f = mix(scene.rgb,veilCol,mist);
    return vec4f(ash(eye,ray,mix(original,veil,blend),scene.w),scene.w);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
