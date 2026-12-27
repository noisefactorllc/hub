// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    lamps: f32,
    sunlight: f32,
    haze: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var mesaTex: texture_2d<f32>;
@group(0) @binding(2) var pathTex: texture_2d<f32>;
@group(0) @binding(3) var sunTex: texture_2d<f32>;
@group(0) @binding(4) var hitTex: texture_2d<f32>;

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
@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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
    var t: f32 = tau();
    var z: f32 = 3.931*uniforms.approach-2.661;
    return vec3f(-1.691+0.601*(uniforms.travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*uniforms.altitude+0.056*sin(8.0*t),z);
}
fn faceX(z: f32) -> f32 { return 3.917-0.307*z; }
fn lip(z: f32) -> f32 {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
fn bench(z: f32) -> f32 {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

// Travel down the canyon along the line cut by the galleries. The
// cross-canyon rail bends up the east wall as it approaches the stone.
fn camera() -> vec3f {
    var eye: vec3f = authoredEye();
    if (!rigChanged()) { return eye; }
    var place: vec3f = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.5);
    var dz: f32 = place.z-eye.z;
    var bend: f32 = bench(place.z);
    var side: f32 = max(0.0,place.x-eye.x-2.11);
    var lift: f32 = side*side/(side+6.41);
    place.x += bend-0.307*dz-side+1.76*side/(1.76+side);
    // Follow the west rim past the outer pillar of the return gallery.
    place.x -= 1.27*smoothstep(10.5,14.0,-place.z);
    place.y += 0.631*lift;
    var floorY: f32 = -0.89+2.31*smoothstep(-4.69,-3.87,place.x-faceX(place.z)-bend);
    var gap: f32 = max(0.0,floorY+0.571-place.y);
    place.y += gap*gap/(gap+0.521);
    return place;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.49,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.241);
    var focal: f32 = 1.029-0.347*tall;
    if (rigChanged()) { focal /= rigFov(); }
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    var yz: vec2f = turn(vec2f(p.y,focal),0.011+0.061*(0.5-uniforms.altitude)+0.026*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.202-0.098*(uniforms.travel-0.5)-0.154*tall);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


fn keyLight() -> vec3f { return normalize(vec3f(-1.131,0.417,1.0)); }
fn meander(z: f32) -> f32 {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}

fn mesaSection(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(log((21.0+max(-5.0,p.x))/16.0)/0.00290,(p.y+20.0)/0.086667)-vec2f(0.5);
    q = clamp(q,vec2f(0.0),vec2f(846.99,510.99));
    var i: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var a: vec4f = mix(textureLoad(mesaTex,i,0),textureLoad(mesaTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(mesaTex,i+vec2i(0,1),0),textureLoad(mesaTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y);
}

// A shoulder behind each cap of resistant sandstone leads to the higher shelf.
fn rimSlope(y: f32, cap: f32) -> f32 {
    var h: f32 = y-cap;
    var rise: f32 = max(0.0,h-2.41);
    return 8.71*smoothstep(-1.271,1.131,h)+18.71*smoothstep(1.91,4.11,h)+1.31*rise*rise;
}

fn strata(p: vec2f) -> vec4f {
    var z: f32 = p.x;
    if (z>= -5.0) { return mesaSection(p); }

    // Read sediment and fissures back along the survey, bending the beds
    // behind the entrance. Fold high samples back beneath the survey limit.
    var y: f32 = p.y;
    var run: f32 = -5.0-z;
    var bend: f32 = sin(0.183*run);
    var along: f32 = 0.93*run+1.13*bend;
    var across: f32 = y+0.57*bend*smoothstep(0.0,4.71,run);
    var mappedZ: f32 = 147.0-abs(152.0-304.0*fract(along/304.0));
    var mappedY: f32 = mix(across,22.0-abs(22.0-across),smoothstep(0.0,4.71,run));
    var layer: vec4f = mesaSection(vec2f(mappedZ,mappedY));
    var fault: f32 = noise2(vec2f(0.091*run,4.13+0.019*y));
    var dip: f32 = fract(0.213*(y-0.031*z+0.77*layer.z)+0.19*fault);
    var ledge: f32 = smoothstep(0.11,0.36,dip)*(1.0-smoothstep(0.69,0.997,dip));
    var cut: f32 = 1.07*ledge+0.971*layer.z+0.234*fault;
    var ribs: f32 = (0.731*cut+0.81*layer.w-2.63)*(0.73+0.571*uniforms.erosion);

    var valley: f32 = -12.97-0.494*z;
    var river: f32 = meander(z);
    var apron: f32 = exp(-max(0.0,y+13.03)*(0.311+0.117*cut));
    var spur: f32 = smoothstep(0.36,0.67,fault+0.193*bend);
    var cap: f32 = 2.31+7.71*fault+5.13*spur+0.47*cut;
    var west: f32 = valley-19.41+6.81*bend+6.13*spur+(cut-1.07)*1.49+layer.w-2.1;
    west -= rimSlope(y,cap);
    west = mix(min(west,river-2.1),river-1.33-0.63*layer.z-0.47*fault,apron);

    // The road rests on a broad rock foot until the river swings east.
    var recede: f32 = smoothstep(25.0,51.0,run);
    var mesa: f32 = faceX(z);
    var bluff: f32 = sin(0.137*run+0.47);
    var top: f32 = 10.1+6.41*(1.0-fault)+1.91*bluff+0.74*cut;
    var east: f32 = mix(mesa+2.97,valley+14.41,recede)+2.31*bluff+3.11*fault-1.31-ribs;
    east += rimSlope(y,top);
    east = mix(max(east,mesa+1.121),east,recede);
    var toe: f32 = mesa+lip(z)+0.53+0.167*y-0.411*cut;
    east = mix(east,min(east,toe),(1.0-recede)*smoothstep(0.159,0.71,-y));
    east = mix(max(east,river+2.191),river+1.31+0.481*layer.z+0.53*fault,apron*smoothstep(0.0,6.31,-y));

    // Match the first measured section, letting both faces follow the bend
    // until they separate into distinct spurs.
    if (run<4.71) {
        var seam: f32 = smoothstep(0.0,4.71,run);
        var drift: f32 = run+along;
        var rise: f32 = max(0.0,y-20.41);
        west = mix(layer.x+mix(0.39*drift,river-meander(mappedZ),apron)-seam*rise*rise,west,seam);
        var shoulder: f32 = layer.y+0.307*drift+seam*rise*rise+0.011*smoothstep(0.0,0.03,run);
        shoulder = mix(shoulder,min(shoulder,toe),smoothstep(0.159,0.71,-y)*smoothstep(0.0,0.91,run));
        east = mix(shoulder,east,seam);
    }
    return vec4f(west,east,layer.zw);
}

fn box(p: vec3f, w: vec3f) -> f32 {
    var q: vec3f = abs(p)-w;
    return length(max(q,vec3f(0.0)))+min(0.0,max(q.x,max(q.y,q.z)));
}
fn wrap(x: f32, span: f32) -> f32 {
    return (fract(x/span+0.5)-0.5)*span;
}

fn pathMap(p: vec2f) -> vec4f {
    var q: vec2f = (p+vec2f(6.0,0.521))*vec2f(73.0,61.0)-vec2f(0.5);
    var over: f32 = min(q.x,0.0)/73.0;
    q = clamp(q,vec2f(0.0),vec2f(510.99,830.99));
    var i: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var a: vec4f = mix(textureLoad(pathTex,i,0),textureLoad(pathTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(pathTex,i+vec2i(0,1),0),textureLoad(pathTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y)+vec4f(0.0,over,0.0,0.0);
}
// Use fresh worn paving below the last mapped course. Match both
// the height and the exposed edge of the existing trail at the join.
fn trailAt(p: vec2f) -> vec4f {
    var samplePath: vec4f = pathMap(p);
    if (p.y>= -0.512) { return samplePath; }
    var into: f32 = -0.512-p.y;
    var joinWeight: f32 = smoothstep(0.0,1.35,into);
    var grid: vec2f = vec2f(p.x-0.039*p.y,p.y)*vec2f(1.19,1.68);
    grid.x += 0.37*floor(grid.y);
    var rock: f32 = noise2(p*vec2f(3.83,2.67));
    var ledge: f32 = p.x-lip(p.y)-0.19*(rock-0.5);
    var seam: vec2f = abs(fract(grid+0.026*rock)-vec2f(0.5));
    var joint: f32 = smoothstep(0.459,0.496,max(seam.x,seam.y));
    var flag: f32 = hashCell(vec2i(floor(grid)));
    var height: f32 = 0.011+0.027*flag+0.024*rock-0.026*joint;
    height -= (0.84+0.32*flag)*smoothstep(-0.37,0.21,-ledge);
    var fall: f32 = smoothstep(27.0,34.0,into);
    return mix(samplePath,vec4f(height-14.0*fall,ledge-10.0*fall,joint,rock),joinWeight);
}

fn bay(x: f32, y: f32, z: f32) -> vec4f {
    var b: vec4f = vec4f(0.0,0.917,4.877,2.507);
    if (z>14.81) {
        b = vec4f(-3.131,0.271,3.13,2.143);
        if (y>4.212) { b = vec4f(-2.411,4.961,5.041,2.411); }
        if (y< -1.817) { b = vec4f(-4.131,-6.831,3.571,2.49); }
    }
    if (z>36.41) {
        b = vec4f(-7.64,2.013,3.373,2.013);
        if (y<0.731) { b = vec4f(-8.571,-4.911,3.731,2.571); }
    }
    if (z>14.81 && z<=36.41) { b.x += -0.717-0.197*(z-17.63); }
    if (z>36.41) { b.x += -4.241-0.181*(z-39.431); }
    return b;
}
fn hall(z: f32) -> vec2f {
    if (z<14.81) { return vec2f(6.11,13.63); }
    if (z<36.41) { return vec2f(17.63,33.161); }
    return vec2f(39.431,54.721);
}
// Rear rock-cut canyon sanctuary & ascending trail for z < -1.5.



fn rearLip(z: f32) -> f32 {
    let back: f32 = smoothstep(3.2,6.2,-z);
    return -4.40+0.32*sin(0.62*z+0.5)*back-0.65*smoothstep(5.8,11.8,-z);
}

fn rearFloorY(x: f32, z: f32) -> f32 {
    let st: f32 = (-3.25-z+0.12*sin(0.95*x+0.4*z))/0.48;
    let stair: f32 = clamp(floor(st)+smoothstep(0.76,1.0,fract(st)),0.0,5.0)*0.18;
    let thresh: f32 = 0.14*smoothstep(12.2,12.6,-z)+0.14*smoothstep(12.8,13.2,-z);
    return 0.02+stair+thresh;
}

fn rearColumn(q: vec3f, h: f32) -> vec2f {
    let capital: f32 = min(q.y,h-0.84-q.y);
    var radius: f32 = 0.215+0.055*sq(1.0-sat(q.y/h));
    radius += 0.125*(1.0-smoothstep(0.11,0.40,capital));
    radius += 0.072*bell(25.7*(capital-0.33))+0.040*bell(36.3*(capital-0.46));
    var petal: f32 = 0.0;
    if (capital < 0.85 && capital > 0.05) {
        var rot: vec2f = q.xz/max(0.001,length(q.xz));
        for (var i: i32 = 0; i < 4; i++) {
            rot = vec2f(sq(rot.x)-sq(rot.y),2.0*rot.x*rot.y);
        }
        let leaf: f32 = 0.5+0.5*rot.x;
        let foliage: f32 = smoothstep(0.12,0.34,capital)*(1.0-smoothstep(0.49,0.77,capital+0.075*leaf));
        let bud: f32 = bell((capital-0.59+0.09*leaf)*26.7);
        petal = foliage*(0.018+0.031*leaf)+0.021*bud;
    }
    let col: f32 = length(q.xz)-radius-petal;
    let foot: f32 = box(q-vec3f(0.0,0.09,0.0),vec3f(0.39,0.12,0.39))-0.02;
    let head: f32 = box(q-vec3f(0.0,h-0.90,0.0),vec3f(0.40,0.10,0.40))-0.025;
    return vec2f(min(min(foot,head),max(col,max(-q.y,q.y-h+0.84))),capital);
}

fn rearShrine(p: vec3f, base: vec3f) -> vec3f {
    if (!rigChanged()) { return base; }
    let x: f32 = p.x-faceX(p.z);
    // Conservative skewed AABB around z in [-23.2, -1.5], x in [-7.8, 3.6], y in [-14.2, 10.6].
    let bq: vec3f = abs(vec3f(x+2.1,p.y+1.8,p.z+12.35))-vec3f(5.7,12.4,10.85);
    let bound: f32 = (length(max(bq,vec3f(0.0)))+min(0.0,max(bq.x,max(bq.y,bq.z))))*0.93;
    if (bound >= base.x) { return base; }
    if (bound > 0.28) { return vec3f(bound,base.y,base.z); }

    // Clip all rear geometry strictly behind z = -1.5.
    let clipZ: f32 = p.z+1.5;
    var dMin: f32 = base.x;
    var mat: f32 = base.y;
    var key: f32 = base.z;

    // The trail climbs from the landing to the forecourt.
    let zFront: f32 = max(clipZ,-16.8-p.z);
    let edge: f32 = rearLip(p.z);
    let flY: f32 = rearFloorY(x,p.z);
    let wearNoise: f32 = noise2(vec2f(x*2.1+0.4*p.z,p.z*2.3));
    let stoneFloor: f32 = flY+0.016*(wearNoise-0.5);
    let drop: f32 = max(0.0,flY-p.y);
    let strataRib: f32 = 0.22*sin(0.72*p.y+0.21*p.z)+0.14*sin(1.91*p.y-0.37*p.z);
    let cliffEdge: f32 = edge+0.12*drop-0.16*smoothstep(0.0,2.5,drop)+strataRib*smoothstep(0.20,1.2,drop);
    let ledgeOuter: f32 = max(max(zFront,cliffEdge-x),x-2.6);
    let dTrail: f32 = max(ledgeOuter,max(p.y-stoneFloor,-13.8-p.y))*0.86;
    if (dTrail < dMin) {
        dMin = dTrail;
        if (p.y > stoneFloor-0.18 && x > edge+0.04) {
            mat = 7.0;
            key = wearNoise;
        } else {
            mat = 7.25;
            key = 0.0;
        }
    }

    // Low weathered sandstone parapet along the forecourt canyon brink (z in [-13.15, -5.75]).
    let px: f32 = edge+0.34;
    let paraRaw: f32 = box(vec3f(x-px,p.y-1.22,p.z+9.45),vec3f(0.21,0.32,3.70))-0.04;
    if (paraRaw*0.90 < dMin) {
        let emb: f32 = abs(wrap(p.z+7.4,2.4))-0.55;
        let para: f32 = max(max(paraRaw,-max(emb,1.28-p.y)),clipZ)*0.90;
        if (para < dMin) { dMin = para; mat = 8.0; key = 0.0; }
    }

    // Carve the gallery into the east wall.
    let cq: vec3f = abs(vec3f(x-0.6,p.y-3.2,p.z+9.6))-vec3f(2.2,2.9,4.5);
    let cBound: f32 = (length(max(cq,vec3f(0.0)))+min(0.0,max(cq.x,max(cq.y,cq.z))))*0.92;
    if (cBound < dMin) {
        let rimWall: f32 = max(-13.65-p.z,p.z+5.35);
        // Solid sandstone pier/back mass anchored into the cliff at x >= 0.78 and mitered into the rock spur.
        var backMass: f32 = max(rimWall,max(0.78-x,max(0.88-p.y,p.y-5.52)));
        // Recess the arches in the pier face.
        let bayZ: f32 = wrap(p.z+7.6,3.0);
        let bayMask: f32 = max(-12.1-p.z,p.z+6.1);
        let nicheArch: f32 = length(vec2f(bayZ,max(p.y-2.75,0.0)))-0.76;
        let nicheCut: f32 = max(max(bayMask,nicheArch),max(0.68-x,max(x-1.45,1.22-p.y)));
        backMass = max(backMass,-nicheCut);
        // Heavy stepped entablature cornice crowning the side gallery (y in [4.72, 5.36]), mitered into the facade.
        let cornice: f32 = abs(p.y-5.04);
        let entab: f32 = max(rimWall,max(-0.82-x-0.12*smoothstep(0.16,0.26,cornice),max(x-1.65,cornice-0.32)));
        // Raised stone apron along the colonnade stylobate.
        let stylo: f32 = max(rimWall,max(-0.82-x,max(x-1.45,abs(p.y-0.96)-0.16)));
        var gal: f32 = min(backMass,min(entab,stylo));
        var gKey: f32 = 0.0;
        // The column heads meet the cornice.
        let colZ: f32 = wrap(p.z+6.1,3.0);
        let colBox: f32 = max(max(-12.55-p.z,p.z+5.65),max(abs(x+0.35)-0.45,max(0.86-p.y,p.y-4.76)));
        if (colBox < gal) {
            let colC: vec2f = rearColumn(vec3f(x+0.35,p.y-0.92,colZ),4.50);
            if (colC.x < gal) { gal = colC.x; gKey = colC.y; }
        }
        // Semicircular arches spanning between the side columns.
        let archDist: f32 = length(vec2f(bayZ,max(p.y-3.82,0.0)));
        let sideArch: f32 = max(max(bayMask,abs(x+0.35)-0.31),max(3.82-p.y,max(p.y-4.78,1.12-archDist)));
        if (sideArch < gal) { gal = sideArch; gKey = 0.0; }
        gal = max(gal,clipZ)*0.90;
        if (gal < dMin) { dMin = gal; mat = 8.0; key = gKey; }

        // Suspend brass lamps in the side bays.
        let sLampBox: f32 = max(max(-10.9-p.z,p.z+7.3),max(abs(x-0.18)-0.22,max(3.65-p.y,p.y-4.88)))*0.92;
        if (sLampBox < dMin) {
            let lp: vec3f = vec3f(x-0.18,p.y-3.88,bayZ);
            let pot: f32 = length(lp*vec3f(1.0,1.42,1.0))-0.175;
            let chain: f32 = max(length(lp.xz)-0.017,abs(lp.y-0.46)-0.46);
            let dLamp: f32 = min(pot,chain)*0.92;
            if (dLamp < dMin) { dMin = dLamp; mat = 9.0; key = lp.y; }
        }
        // Carved stone votive bowls & flames on the side stylobate.
        let sBowlBox: f32 = max(max(-10.9-p.z,p.z+7.3),max(abs(x+0.08)-0.28,max(0.92-p.y,p.y-1.45)))*0.92;
        if (sBowlBox < dMin) {
            let bv: vec2f = vec2f(x+0.08,bayZ);
            let bowl: f32 = max(length(bv)-0.22-0.025*cos(p.y*35.0),abs(p.y-1.08)-0.13)*0.92;
            if (bowl < dMin) { dMin = bowl; mat = 8.0; key = 0.0; }
            let flame: f32 = length(vec3f(bv.x,0.65*(p.y-1.27),bv.y))-0.082;
            if (flame < dMin) { dMin = flame; mat = 9.5; key = p.y-1.27; }
        }
    }

    // Vaulted doorway and broken pediment around the tholos.
    let archX: f32 = -2.45;
    let sqB: vec3f = abs(vec3f(x+2.0,p.y+2.0,p.z+17.5))-vec3f(5.5,12.2,5.5);
    let sBound: f32 = (length(max(sqB,vec3f(0.0)))+min(0.0,max(sqB.x,max(sqB.y,sqB.z))))*0.92;
    if (sBound < dMin) {
        // Massive stratified red-sandstone cliff spur projecting from the east wall across the path head.
        let spurNoise: f32 = 0.34*sin(0.51*p.y+0.27*x)+0.22*sin(1.43*p.y-0.31*p.z);
        let topRidge: f32 = 8.95+0.55*sin(0.45*x+0.3*p.z)+0.30*sin(1.1*x);
        let westSlope: f32 = -5.95+0.11*max(0.0,p.y-1.0)+0.06*max(0.0,-p.y)+0.36*spurNoise;
        var spur: f32 = max(max(p.z+13.45,-22.6-p.z),max(westSlope-x,max(x-3.1,max(p.y-topRidge,-13.8-p.y))));
        // Step the cliff brow back to z = -15.45 above the entablature so the upper tholos sits in a recessed alcove.
        let alcoveBack: f32 = max(-15.45-p.z,max(abs(x-archX)-3.65,5.48-p.y));
        spur = max(spur,-alcoveBack);

        // Carve deep vaulted central sanctuary portal into the rock spur (z = -13.45 to -16.65).
        let dx: f32 = x-archX;
        let portalArc: f32 = length(vec2f(dx,max(p.y-3.32,0.0)))-0.92;
        let portalCut: f32 = max(portalArc,max(1.18-p.y,max(p.z+13.15,-16.65-p.z)));
        spur = max(spur,-portalCut);

        // Recess the niches beside the arch.
        let sideDx: f32 = abs(dx)-1.92;
        let sideArc: f32 = length(vec2f(sideDx,max(p.y-3.12,0.0)))-0.46;
        let sideCut: f32 = max(sideArc,max(1.56-p.y,max(p.z+13.30,-14.18-p.z)));
        spur = max(spur,-sideCut);

        // Inner sacred altar stone inside the deep sanctuary chamber.
        let altar: f32 = box(vec3f(dx,p.y-1.52,p.z+15.95),vec3f(0.58,0.34,0.34))-0.025;
        let dSpur: f32 = spur*0.86;
        if (dSpur < dMin) { dMin = dSpur; mat = 7.25; key = 0.0; }

        // Carved architectural masonry of the Petra sanctuary facade (mat 8.0).
        var dArch: f32 = 99.0;
        var aKey: f32 = 0.0;
        if (altar < dArch) { dArch = altar; aKey = 0.0; }

        // Carved semicircular arch voussoir trim framing the central sanctuary portal.
        let ring: f32 = max(abs(portalArc-0.07)-0.085,max(1.18-p.y,abs(p.z+13.40)-0.16));
        dArch = min(dArch,ring);

        // Project the fluted columns from the facade.
        let colFBox: f32 = max(abs(p.z+13.02)-0.45,max(abs(dx)-3.12,max(0.86-p.y,p.y-5.05)));
        if (colFBox < dArch) {
            let c1: f32 = abs(dx)-1.20;
            let c2: f32 = abs(dx)-2.66;
            var cx: f32 = c1;
            if (abs(c2) < abs(c1)) { cx = c2; }
            let colF: vec2f = rearColumn(vec3f(cx,p.y-0.92,p.z+13.02),4.78);
            if (colF.x < dArch) { dArch = colF.x; aKey = colF.y; }
        }

        // Main Nabataean stepped entablature & projecting cornice (y in [4.78, 5.54]).
        let eCorn: f32 = abs(p.y-5.16);
        let zEnt: f32 = p.z+13.45;
        let entMain: f32 = box(vec3f(dx,eCorn,zEnt),vec3f(3.38+0.14*smoothstep(0.16,0.28,eCorn),0.38,0.82+0.14*smoothstep(0.16,0.28,eCorn)))-0.02;
        dArch = min(dArch,entMain);

        // Upper Petra broken-pediment wing pavilions & central cylindrical Tholos (y in [5.50, 8.65]).
        let upperBox: f32 = max(max(-15.10-p.z,p.z+12.70),max(abs(dx)-3.35,max(5.45-p.y,p.y-8.75)));
        if (upperBox < dArch) {
            let wingX: f32 = abs(dx)-2.22;
            let wingRoof: f32 = 6.42+0.52*sat((3.10-abs(dx))/1.65);
            let wing: f32 = max(box(vec3f(wingX,p.y-6.25,p.z+13.75),vec3f(0.92,0.82,0.68)),p.y-wingRoof);
            let wingTrim: f32 = box(vec3f(wingX,p.y-wingRoof+0.06,p.z+13.70),vec3f(0.99,0.10,0.75));
            dArch = min(dArch,min(wing,wingTrim));

            // Central cylindrical rock-cut Tholos (Petra Treasury rotunda) at (archX, z = -13.90).
            let tv: vec2f = vec2f(dx,p.z+13.90);
            let tr: f32 = length(tv);
            let drum: f32 = max(tr-0.84,max(5.52-p.y,p.y-7.36));
            // Ring the drum with fluted half-columns.
            let tAng: f32 = atan2(tv.y,tv.x+0.000001);
            let sAng: f32 = wrap(tAng,1.04719755);
            let cPos: vec2f = vec2f(tr*cos(sAng)-0.82,tr*sin(sAng));
            let miniCol: f32 = max(length(cPos)-0.135,max(5.56-p.y,p.y-7.30));
            // Stepped circular tholos cornice, conical roof (Lipschitz-normalized), and carved stone urn finial.
            let tCorn: f32 = max(tr-0.98,abs(p.y-7.46)-0.12);
            let coneR: f32 = max(0.0,0.94*(1.0-(p.y-7.58)/0.62));
            let tRoof: f32 = max((tr-coneR)*0.55,max(7.58-p.y,p.y-8.20));
            let urn: f32 = length(vec3f(tv.x,0.72*(p.y-8.36),tv.y))-0.18;
            let tholos: f32 = min(min(drum,miniCol),min(min(tCorn,tRoof),urn));
            dArch = min(dArch,tholos);
        }

        dArch = max(dArch,clipZ)*0.90;
        if (dArch < dMin) { dMin = dArch; mat = 8.0; key = aKey; }

        // Hanging brass oil-lamp inside the grand sanctuary portal (z = -13.55, y = 3.74).
        let pLampBox: f32 = max(abs(dx)-0.22,max(abs(p.z+13.55)-0.22,max(3.52-p.y,p.y-4.42)))*0.92;
        if (pLampBox < dMin) {
            let lp: vec3f = vec3f(dx,p.y-3.74,p.z+13.55);
            let pot: f32 = length(lp*vec3f(1.0,1.42,1.0))-0.185;
            let chain: f32 = max(length(lp.xz)-0.017,abs(lp.y-0.32)-0.32);
            let dLamp: f32 = min(pot,chain)*0.92;
            if (dLamp < dMin) { dMin = dLamp; mat = 9.0; key = lp.y; }
        }

        // Flanking votive stone bowls & flames at the portal threshold.
        let pBowlBox: f32 = max(abs(abs(dx)-0.98)-0.30,max(abs(p.z+12.75)-0.30,max(0.95-p.y,p.y-1.55)))*0.92;
        if (pBowlBox < dMin) {
            let bv: vec2f = vec2f(abs(dx)-0.98,p.z+12.75);
            let bowl: f32 = max(length(bv)-0.24-0.028*cos(p.y*35.0),abs(p.y-1.14)-0.14)*0.92;
            if (bowl < dMin) { dMin = bowl; mat = 8.0; key = 0.0; }
            let flame: f32 = length(vec3f(bv.x,0.65*(p.y-1.35),bv.y))-0.088;
            if (flame < dMin) { dMin = flame; mat = 9.5; key = p.y-1.35; }
        }

        // Inner altar candle cluster inside the glowing sanctuary chamber.
        let aBox: f32 = max(abs(dx)-0.22,max(abs(p.z+15.90)-0.20,abs(p.y-1.96)-0.22))*0.92;
        if (aBox < dMin) {
            let av: vec2f = vec2f(dx,p.z+15.90);
            let aFlame: f32 = length(vec3f(av.x*0.75,0.65*(p.y-1.96),av.y))-0.11;
            if (aFlame < dMin) { dMin = aFlame; mat = 9.5; key = p.y-1.96; }
        }
    }

    return vec3f(dMin,mat,key);
}

fn sdf(p: vec3f) -> vec3f {
    var x: f32 = p.x-faceX(p.z);
    var r: vec4f = strata(p.zy);
    var west: f32 = p.x-r.x;
    var bed: f32 = p.y+13.03;
    var rock: f32 = min(west,bed);
    var mat: f32 = 1.0;
    if (bed<west) { mat = 2.0; }
    var east: f32 = r.y-p.x;
    var key: f32 = 0.0;
    if (p.z<14.81) {
        var frame: f32 = max(5.813-p.z,max(-p.y-0.39,p.y-6.37));
        east = max(east,min(-frame,0.61-x));
        if (x<0.77 && p.z<12.97 && x> -9.91) {
            var path: vec4f = trailAt(vec2f(x,p.z));
            var ledge: f32 = max(-path.y,p.z-12.411);
            var trail: f32 = max(ledge,p.y-path.x);
            var base: f32 = max(max(ledge-0.31+0.111*p.y+0.146*(r.w-1.71),p.y-path.x+0.131),p.z-12.714);
            if (base<rock) { rock = base; mat = 1.125; }
            if (trail<rock) { rock = trail; mat = 3.0; key = path.z; }
        }
    }
    if (p.z<5.03) {
        east = min(east,5.43-p.z);
        var result: vec3f = vec3f(rock,mat,key);
        if (east<rock) { result = vec3f(east,1.0,0.0); }
        return rearShrine(p,result);
    }
    if (p.z>56.0 || p.y< -9.41 || p.y>11.041 || x< -19.11) {
        if (east<rock) { return vec3f(east,1.0,0.0); }
        return vec3f(rock,mat,key);
    }
    var b: vec4f = bay(x,p.y,p.z);
    var rn: vec2f = hall(p.z);
    var rim: f32 = max(rn.x-p.z,p.z-rn.y);
    var q: vec3f = vec3f(x-b.x,p.y-b.y,wrap(p.z-rn.x-0.391,b.w));
    var lid: f32 = abs(q.y - 0.5 * b.z) - 0.5 * b.z;
    var broad: f32 = max(rim - 0.617, lid - 0.591);
    east = min(east, max(broad, -q.x + 0.24));
    east = max(east, min(-broad, -q.x + 0.24));
    var cut: f32 = max(rim, max(lid, q.x - 4.75));
    east = max(east, -cut);
    var gap: f32 = abs(q.z) - 0.5 * b.w;
    var portal: f32 = length(vec2f(gap, max(q.y - 1.517, 0.0))) - 0.72;
    var niche: f32 = max(portal, max(q.x - 6.65, max(-q.y, rim)));
    east = max(east, -niche);
    // Let the stone under each gallery spread back into the cliff.
    var dropY: f32 = max(0.0, -(q.y + 0.24));
    var talus: f32 = smoothstep(0.0,1.541,dropY);
    var toe: f32 = 0.44 - dropY * 0.78 + 0.241*talus*(r.w-1.53);
    var corbelSlope: f32 = -q.x - toe;
    var corbel: f32 = max(rim - 0.58 + dropY*0.21, max(corbelSlope, max(q.y + 0.04, -q.y - 2.45)));
    east = min(east, corbel);
    if (east < rock) { rock = east; mat = 1.0; }
    rock = min(rock, max(0.761, max(-q.x - 0.691, broad)));
    if (broad > 0.641 || q.x < -1.91) { return vec3f(rock, mat, key); }
    var cornice: f32 = abs(q.y - b.z - 0.201);
    var entab: f32 = max(rim - 0.311, max(-q.x - 0.44 - 0.14 * smoothstep(0.257, 0.323, cornice), cornice - 0.33));
    var apron: f32 = max(rim - 0.56, max(-q.x - 0.46, abs(q.y + 0.22) - 0.24));
    var shelf: f32 = min(apron, entab);
    if (shelf < rock) { rock = shelf; mat = 4.0; key = 0.0; }
    if (q.x > 3.25 && rim < 0.0) {
        var carved: f32 = max(max(abs(portal - 0.087) - 0.079, abs(q.x - 4.68) - 0.14), -q.y);
        if (carved < rock) { rock = carved; mat = 4.0; }
    }
    // The wide carving and lintel are resolved above. Bound the
    // column, basin, and lantern together before carving the capital.
    var outer: f32 = max(rim,max(-q.x-0.713,q.x-1.011));
    if (outer>=rock) { return vec3f(rock,mat,key); }
    var capital: f32 = min(q.y,b.z-0.941-q.y);
    var radius: f32 = 0.229+0.063*sq(1.0-q.y/b.z);
    radius += 0.141*(1.0-smoothstep(0.114,0.42,capital));
    radius += 0.081*bell(25.71*(capital-0.339))+0.044*bell(36.31*(capital-0.467));
    var petal: f32 = 0.0;
    if (capital<0.891) {
        var rot: vec2f = q.xz/max(0.001,length(q.xz));
        for (var i: i32 = 0; i<4; i++) {
            rot = vec2f(sq(rot.x)-sq(rot.y),2.0*rot.x*rot.y);
        }
        var leaf: f32 = 0.5+0.5*rot.x;
        var foliage: f32 = smoothstep(0.131,0.357,capital)*(1.0-smoothstep(0.51,0.791,capital+0.079*leaf));
        var bud: f32 = bell((capital-0.614+0.097*leaf)*26.71);
        petal = foliage*(0.019+0.033*leaf)+0.023*bud;
    }
    var col: f32 = length(q.xz)-radius-petal;
    var foot: f32 = box(q-vec3f(0.0,0.09,0.0),vec3f(0.434,0.124,0.434))-0.021;
    var head: f32 = box(q-vec3f(0.0,b.z-1.021,0.0),vec3f(0.441,0.103,0.441))-0.029;
    var pillar: f32 = min(min(foot,head),max(col,-capital));
    var v: f32 = q.y-b.z+1.19;
    var barrel: f32 = length(vec2f(gap,max(v,0.0)));
    var arch: f32 = max(abs(q.x)-0.341,max(-v-0.041,0.391*b.w-barrel));
    arch = max(arch,q.y-b.z);
    var trim: f32 = max(abs(q.x)-0.421,max(abs(barrel-0.421*b.w)-0.047,-v));
    var shell: f32 = max(rim,min(pillar,min(arch,trim)));
    if (shell<rock) { mat = 4.0; rock = shell; key = capital; }
    var lamp: vec3f = vec3f(q.x-0.817,q.y-b.z+1.831,gap);
    var pot: f32 = length(lamp*vec3f(1.0,1.421,1.0))-0.184;
    var thread: f32 = max(length(lamp.xz)-0.017,abs(lamp.y-0.951)-0.931);
    var fire: f32 = max(rim,min(pot,thread));
    if (fire<rock) { rock = fire; mat = 5.0; key = lamp.y; }
    // Raised votive basins at the entry to each excavated bay.
    var bowl: vec2f = vec2f(q.x-0.431,gap+0.291);
    var basin: f32 = max(rim,max(length(bowl)-0.241-0.031*cos(q.y*37.0),abs(q.y-0.137)-0.149));
    if (basin<rock) { rock = basin; mat = 4.0; key = 0.0; }
    var wick: f32 = max(rim,length(vec3f(bowl.x,0.64*(q.y-0.361),bowl.y))-0.087);
    if (wick<rock) { rock = wick; mat = 6.0; key = q.y-0.361; }
    return vec3f(rock,mat,key);
}
fn sunMap(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(log((21.0+p.x)/16.0)/0.0064,(p.y+20.0)/0.194666667)-vec2f(0.5);
    q = clamp(q,vec2f(0.0),vec2f(382.99,226.99));
    var i: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var a: vec4f = mix(textureLoad(sunTex,i,0),textureLoad(sunTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(sunTex,i+vec2i(0,1),0),textureLoad(sunTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y);
}

// Behind the mapped valley, sample the same projected western rim
// along the sunbeam instead of extending the last shadow texel.
fn sundial(p: vec2f) -> vec4f {
    var mapped: vec4f = sunMap(vec2f(max(-5.0,p.x),p.y));
    if (p.x>= -5.0) { return mapped; }
    var sun: vec3f = keyLight();
    var slope: vec2f = sun.xy/sun.z;
    var rim: vec2f = vec2f(-500.0);
    for (var i: i32 = 0; i < 14; i++) {
        var f: f32 = f32(i);
        var reach: f32 = 0.41+0.751*f+0.241*f*f;
        var u: vec2f = vec2f(p.x+reach,p.y+slope.y*reach);
        if (u.y>21.31) { break; }
        var lipX: f32 = strata(u).x-slope.x*reach;
        rim = max(rim,vec2f(lipX,lipX-(0.049+0.043*uniforms.haze)*reach));
    }
    return mix(mapped,vec4f(rim,0.0,1.0),smoothstep(5.0,8.0,-p.x));
}

fn litAt(p: vec3f, width: f32) -> f32 {
    var bounds: vec2f = sundial(p.zy).xy;
    return 0.67*smoothstep(-width,width,p.x-bounds.x)+0.33*smoothstep(-width,width,p.x-bounds.y);
}

// The original view looks down the gorge. Keep its projection at rest
// and bring in the surrounding sky smoothly as the view opens or turns.
fn canyonOpening() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var bend: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,0.24,max(bend,rigFov()-1.0));
}

fn canyonClouds(p: vec2f, scale: vec2f, t: f32) -> vec2f {
    var g: f32 = fbm(p*scale+vec2f(0.071*sin(t),0.061*cos(t)));
    var n: f32 = fbm(p*14.671+vec2f(0.97*g));
    return vec2f(g,n);
}

// Sample each distant escarpment at its own elevation. The ledges rise
// in steps and thin beds follow the slopes under the eroded cap.
fn distantMesa(arc: vec2f, f: f32) -> vec2f {
    var az: f32 = arc.x+0.031*sin(arc.x*37.0);
    var terrace: f32 = fbm(vec2f(az*4.7,11.0+9.717*f));
    var spur: f32 = fbm(vec2f(arc.x*10.1+4.1*f,0.717+17.31*f));
    var cap: f32 = smoothstep(0.36,0.71,spur);
    var peak: f32 = 0.081+0.123*terrace-0.079*f+floor(terrace*6.0)*0.009;
    peak += 0.091*cap+0.021*noise2(vec2f(arc.x*47.1,9.1*f));
    var bed: f32 = arc.y+0.011*terrace+0.003*spur;
    var band: f32 = noise2(vec2f(az*4.1,bed*147.0+f));
    var flutes: f32 = noise2(vec2f(arc.x*81.0+f,bed*6.71));
    var grit: f32 = noise2(arc*vec2f(157.7,243.1));
    var shade: f32 = 0.461+0.207*band+0.239*flutes+0.171*grit+0.119*cap;
    shade += 0.137*bell(117.0*(peak-arc.y-0.003));
    return vec2f(peak,shade);
}

fn sky(d: vec3f, t: f32) -> vec3f {
    var opening: f32 = canyonOpening();
    var s: vec2f = d.xy/max(0.063,d.z);
    var radius: f32 = max(length(d.xz),0.00001);
    var side: f32 = opening*(1.0-smoothstep(0.39,0.74,d.z/radius));
    // The angular cut lies inside the forward projection, where the
    // surrounding chart contributes nothing. Overhead use the tangent
    // plane at the zenith instead of stretching longitude to a point.
    var arc: vec2f = vec2f(0.0,d.y/max(0.21,radius));
    if (side>0.0 && radius>0.00001) { arc.x = 6.41+atan2(d.x,-d.z); }
    var overhead: f32 = opening*smoothstep(0.39,0.73,d.y);
    var clouds: vec2f = vec2f(0.0);
    if (overhead<1.0) {
        if (side<1.0) { clouds = canyonClouds(s,vec2f(2.141,7.31),t); }
        if (side>0.0) {
            var farClouds: vec2f = canyonClouds(arc,vec2f(2.141,7.31),t);
            clouds = mix(clouds,farClouds,side);
        }
    }
    if (overhead>0.0) {
        var dome: vec2f = d.xz*(2.31/(1.0+d.y));
        clouds = mix(clouds,canyonClouds(dome,vec2f(3.27,4.11),t),overhead);
    }
    var g: f32 = clouds.x;
    var n: f32 = clouds.y;
    var sun: f32 = length(d-keyLight());
    var c: vec3f = mix(vec3f(0.913,0.461,0.287),vec3f(0.167,0.161,0.25),smoothstep(0.09,0.49,d.y));
    c *= 0.3+0.631*g+0.371*n;
    c += vec3f(0.817,0.347,0.131)*smoothstep(0.551,0.78,0.61*g+0.39*n);
    c += vec3f(0.381,0.261,0.091)*exp(-2.271*sun);
    c += vec3f(2.11,0.91,0.391)*exp(-7.611*sun);
    c += vec3f(43.7,35.7,21.71)*bell(sun*97.7);
    var sheet: vec2f = d.xz/max(d.y,0.061);
    var q: vec2f = sheet*1.871+vec2f(0.137*sin(t),0.144*cos(t));
    var cumulus: f32 = fbm(q+0.91*vec2f(g,n));
    var puff: f32 = fbm(q*3.41+vec2f(1.731*cumulus));
    var mass: f32 = smoothstep(0.313,0.701,cumulus*0.711+puff*0.291);
    var cover: f32 = mass*(1.0-bell(23.41*sun));
    var under: vec3f = mix(vec3f(0.076,0.039,0.091),vec3f(0.449,0.237,0.193),sat(2.17*puff-0.213));
    var rim: f32 = bell((mass-0.247)*5.11);
    c = mix(c,under,0.911*cover);
    c += vec3f(3.21,1.071,0.223)*rim*exp(-6.93*sun)*(0.56+0.79*puff);
    if (d.y>0.47) { return c; }
    var height: f32 = mix(s.y,arc.y,side);
    var az: f32 = s.x+0.031*sin(s.x*37.0);
    for (var ridge: i32 = 0; ridge < 4; ridge++) {
        var f: f32 = f32(ridge);
        var profile: vec2f = vec2f(0.0);
        if (side<1.0) {
            var terrace: f32 = fbm(vec2f(az*4.7,11.0+9.717*f));
            var peak: f32 = 0.091+0.046*terrace-0.079*f+floor(terrace*6.0)*0.009+terrace*0.073+0.031*abs(s.x);
            profile = vec2f(peak,0.71+0.24*noise2(s*71.7));
        }
        if (side>0.0) { profile = mix(profile,distantMesa(arc,f),side); }
        var veil: f32 = smoothstep(profile.x-0.002,profile.x+0.001,height);
        var rock: vec3f = vec3f(0.641,0.317,0.237)*(1.0-0.209*f);
        c = mix(rock*profile.y,c,veil);
    }
    // Downward views can see the distant canyon floor. Its rock grain
    // remains continuous as the view passes through the nadir.
    if (d.y< -0.51 && opening>0.0) {
        var floorUV: vec2f = d.xz/(-d.y);
        var scree: f32 = fbm(floorUV*9.17)+0.31*noise2(floorUV*141.0);
        var floorRock: vec3f = vec3f(0.641,0.317,0.237)*0.373*(0.53+0.46*scree);
        c = mix(c,floorRock,opening*smoothstep(0.51,0.92,-d.y));
    }
    return c;
}


fn normalAt(p: vec3f, e: f32) -> vec3f {
    var a: vec3f = vec3f(e,-e,-e);
    var n: vec3f = vec3f(0.0);
    for (var ni: i32 = 0; ni < 4; ni++) {
        var o: vec3f = select(select(select(vec3f(e), a.yyx, ni == 2), a.yxy, ni == 1), a, ni == 0);
        n += o*sdf(p+o).x;
    }
    return n/max(0.00001,length(n));
}
fn shadow(p: vec3f, n: vec3f, dist: f32) -> f32 {
    var l: vec3f = keyLight();
    var d: f32 = 0.157;
    var sh: f32 = 1.0;
    for (var i: i32 = 0; i<6; i++) {
        var v: vec3f = p+l*d+n*(0.041+0.00041*dist);
        var x: f32 = v.x-faceX(v.z);
        var h: f32 = 2.0;
        if (v.z<12.37 && x< -1.031) {
            var path: vec4f = trailAt(vec2f(x,v.z));
            h = max(v.y-path.x,-path.y);
        } else if (v.z<55.51 && v.y> -7.01 && v.y<10.97 && x> -17.33) {
            h = sdf(v).x;
        } else {
            h = strata(v.zy).y-v.x;
        }
        sh = min(sh,11.71*h/d);
        if (sh<0.001 || d>10.3) { break; }
        d += clamp(h,0.057,2.41);
    }
    return sat(sh);
}
fn river(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var q: vec2f = p.xz*vec2f(1.73,3.71);
    var ripple: vec2f = vec2f(cos(t),sin(t));
    var flow: f32 = fbm(q+1.71*ripple);
    var waterline: f32 = abs(p.x-meander(p.z));
    var wake: f32 = sq(smoothstep(0.971,1.83,waterline+0.33*flow));
    var glint: f32 = noise2(p.xz*vec2f(7.7,16.91)+vec2f(0.81*flow)+0.79*ripple);
    var beam: f32 = bell(9.311*(ray.x+0.591+0.134*(glint-0.5)));
    var water: vec3f = mix(vec3f(0.007,0.031,0.029),vec3f(0.079,0.161,0.191),flow);
    water *= 0.691+0.43*glint-0.34*wake;
    var sun: vec3f = vec3f(1.371,0.771,0.231)*sq(beam)*(0.119+1.27*smoothstep(0.431,0.769,flow+0.137*glint));
    sun *= 0.261+0.739*bell((ray.x+0.597)*14.61);
    return water+sun*(0.79+0.21*litAt(p,0.91));
}
fn warmPetraMasonryAlbedo(mat: vec3f, q: vec3f, b: vec4f, hitDist: f32, vStrata: f32, crust: f32) -> vec3f {
    var petraRose: vec3f = mix(vec3f(0.42, 0.165, 0.105), vec3f(1.18, 0.72, 0.43), smoothstep(0.28, 0.78, vStrata));
    var res: vec3f = mix(mat, petraRose * (0.58 + 0.42 * crust), 0.52);

    var collar: f32 = min(q.y, b.z - 0.941 - q.y);
    if (collar < 0.931 && collar > 0.091 && length(q.xz) < 0.64) {
        var rot: vec2f = q.xz / max(0.001, length(q.xz));
        for (var i: i32 = 0; i < 4; i++) {
            rot = vec2f(sq(rot.x) - sq(rot.y), 2.0 * rot.x * rot.y);
        }
        var leaf: f32 = 0.5 + 0.5 * rot.x;
        var ribs: f32 = sq(leaf) * smoothstep(0.051, 0.251, collar) * (1.0 - smoothstep(0.541, 0.881, collar));
        var emboss: f32 = bell((collar - 0.614 + 0.097 * leaf) * 32.0);
        res *= 0.82 + 0.88 * ribs + 0.62 * emboss;
        res += vec3f(0.19, 0.085, 0.025) * emboss;
    }
    var flute: f32 = cos(57.41 * q.z) * cos(57.41 * q.x);
    var arc: f32 = length(vec2f(abs(q.z) - b.w * 0.5, max(q.y - 1.517, 0.0)));
    var ring: f32 = bell((arc - 0.781) * 36.71);
    if (q.x > 3.2) { res *= 0.78 + 0.60 * ring; }
    var framing: f32 = min(q.y, b.z - 0.93 - q.y);
    var fret: f32 = (0.51 + 0.49 * cos(117.71 * q.z)) * bell(14.11 * (framing - 0.531));
    res *= 1.0 + 0.65 * fret + 0.28 * bell((framing - 0.661) * 64.7);
    res *= 1.12 + 0.11 * flute;
    var block: f32 = abs(wrap(q.y, 0.561));
    res *= 0.66 + 0.34 * smoothstep(0.0, 0.017 + 0.0004 * hitDist, block);
    return res;
}

fn templeShrineGlow(p: vec3f, q: vec3f, b: vec4f, fire: f32, t: f32) -> vec3f {
    if (p.z <= 5.0 || p.z >= 58.0 || q.x <= 1.2) { return vec3f(0.0); }
    var dish: f32 = abs(q.z) - b.w * 0.5;
    var innerWash: f32 = smoothstep(1.21, 2.78, q.x) * (1.0 - smoothstep(0.20, 2.85, abs(q.y - 1.15)));
    var archCenter: f32 = exp(-sq(dish * 1.45));
    var spill: vec3f = vec3f(1.65, 0.56, 0.09) * fire * innerWash * (0.38 + 0.62 * archCenter);

    var sillArea: f32 = smoothstep(4.25, 5.63, q.x);
    var pools: f32 = bell(4.20 * dish) * bell(3.40 * (q.y - 0.34));
    var votive: f32 = bell(15.0 * (q.y - 0.34)) * bell(dish * 3.45);
    var candles: f32 = pow(sat(cos(dish * 36.0 + 0.06 * sin(11.0 * t))), 3.0);
    var shrine: vec3f = sillArea * fire * (vec3f(6.4, 1.55, 0.14) * pools + vec3f(28.0, 9.2, 0.95) * votive * candles);
    // Fade the spill into the rock around the end bays.
    var rn: vec2f = hall(p.z);
    var interior: f32 = smoothstep(0.0,0.43,min(p.z-rn.x,rn.y-p.z));
    return (1.117*spill+shrine)*interior;
}

fn stone(p: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var e: f32 = 0.0087+hit.x*0.000811;
    var norm: vec3f = vec3f(0.0,1.0,0.0);
    var ao: f32 = 1.0;
    var occlusion: f32 = 1.0;
    if (hit.y==3.0) {
        var v: vec2f = vec2f(p.x-faceX(p.z),p.z);
        var ePath: f32 = 0.031;
        var rx: vec2f = vec2f(ePath,0.0);
        var rz: vec2f = vec2f(0.307*ePath,ePath);
        var dx: f32 = 0.0;
        var dz: f32 = 0.0;
        var ahead: f32 = 0.0;
        for (var ti: i32 = 0; ti < 5; ti++) {
            var off: vec2f = vec2f(0.13,0.161);
            if (ti == 0) { off = -rx; }
            else if (ti == 1) { off = rx; }
            else if (ti == 2) { off = -rz; }
            else if (ti == 3) { off = rz; }
            var tv: f32 = trailAt(v+off).x;
            if (ti == 0) { dx += tv; }
            else if (ti == 1) { dx -= tv; }
            else if (ti == 2) { dz += tv; }
            else if (ti == 3) { dz -= tv; }
            else { ahead = tv; }
        }
        norm = normalize(vec3f(dx,2.0*ePath,dz));
        ao = sat(1.0+1.31*(p.y-ahead));
        occlusion = 1.0-0.591*hit.z;
    } else if (hit.y==1.125) {
        var slope: f32 = 0.307+0.499*cos(p.z*0.841+0.33)+0.261*cos(p.z*1.78);
        norm = normalize(vec3f(-1.0,0.109+noise2(p.zy*8.41),slope));
        ao = 0.71;
        occlusion = 0.781;
    } else if (p.x-faceX(p.z)< -17.71 || p.z>56.71 || p.y>11.41) {
        var eps: f32 = 0.047+hit.x*0.0019;
        var rx: vec2f = vec2f(eps,0.0);
        var pos: vec2f = vec2f(0.0);
        var dz: vec2f = vec2f(0.0);
        var dy: vec2f = vec2f(0.0);
        var covePos: vec2f = vec2f(0.0);
        for (var si: i32 = 0; si < 6; si++) {
            var off: vec2f = vec2f(0.416,1.13);
            if (si == 0) { off = vec2f(0.0); }
            else if (si == 1) { off = -rx; }
            else if (si == 2) { off = rx; }
            else if (si == 3) { off = -rx.yx; }
            else if (si == 4) { off = rx.yx; }
            var sv: vec2f = strata(p.zy+off).xy;
            if (si == 0) { pos = sv; }
            else if (si == 1) { dz += sv; }
            else if (si == 2) { dz -= sv; }
            else if (si == 3) { dy += sv; }
            else if (si == 4) { dy -= sv; }
            else { covePos = sv; }
        }
        var dir: vec2f = vec2f(1.0,0.0);
        if (p.x>0.5*(pos.x+pos.y)) { dir = vec2f(0.0,-1.0); }
        norm = normalize(vec3f(2.0*eps*(dir.x+dir.y),dot(dir,dy),dot(dir,dz)));
        var cove: f32 = dot(dir,covePos-pos);
        ao = 0.281+0.719*smoothstep(-2.41,0.69,-cove);
    } else {
        norm = normalAt(p,e);
        for (var ai: i32 = 0; ai < 2; ai++) {
            var sVal: f32 = sdf(p+norm*select(0.871, 0.239, ai == 0)).x;
            if (ai == 0) { ao = sat(sVal*4.173); } else { occlusion = sat(sVal*1.117); }
        }
    }
    var x: f32 = p.x-faceX(p.z);
    var b: vec4f = bay(x,p.y,p.z);
    var start: f32 = hall(p.z).x;
    var q: vec3f = vec3f(x-b.x,p.y-b.y,wrap(p.z-start-0.391,b.w));
    var lantern: vec3f = vec3f(q.x-0.817,q.y-b.z+1.831,abs(q.z)-0.5*b.w);
    var d: f32 = length(lantern);
    // Attach flicker to the fixture. Blend the phase where adjacent
    // lamps contribute equally at the dividing column.
    var fixture: f32 = p.z-q.z+b.w*(smoothstep(-0.411,0.411,q.z)-0.5);
    var fire: f32 = uniforms.lamps*(0.79+0.097*sin(7.0*t+fixture)+0.091*cos(13.0*t+1.217*fixture));
    var borders: vec2f = hall(p.z);
    fire *= smoothstep(borders.x,borders.x+1.19,p.z)*(1.0-smoothstep(borders.y-0.79,borders.y,p.z));
    if (hit.y>5.5) {
        var ember: f32 = bell(13.71*hit.z);
        return vec3f(1.87,0.47,0.047)*fire+vec3f(11.9,4.29,0.41)*ember*fire;
    }
    if (hit.y > 4.5) {
        if (hit.z > -0.013 && hit.z < 0.137) {
            var wick: f32 = bell((hit.z-0.043)*23.7);
            var lattice: f32 = 0.24+0.76*smoothstep(0.0,0.71,abs(sin(lantern.x*41.711)));
            return vec3f(12.17,2.971,0.171)*fire*lattice*(0.31+wick);
        }
        return vec3f(0.861,0.291,0.071)*(0.671+0.591*norm.y)*fire;
    }
    var uv: vec2f = vec2f(0.831*p.z+p.x*0.371,p.y+p.x*0.171);
    if (hit.y > 2.5 && hit.y < 3.5) {
        uv = vec2f(p.x+0.117*p.y,p.z+0.911*p.y);
    }
    if (hit.y<1.5) {
        uv = vec2f(p.z+p.x*0.593,p.y+0.131*p.x+0.111*p.z);
    }
    var patchy: f32 = fbm(0.741*uv);
    var seams: f32 = fbm(vec2f(0.671*uv.x,7.11*(uv.y+0.471*patchy)));
    var crust: f32 = fbm(17.541*uv);
    var grain: f32 = mix(noise2(uv*111.1),0.51,smoothstep(2.31,14.0,hit.x));
    var veins: f32 = noise2(vec2f(8.31*uv.x,36.41*(uv.y+0.081*seams)));
    var n: vec3f = normalize(norm+vec3f(veins-0.5,crust-0.51,grain-0.5)*(0.107+0.421*uniforms.erosion));
    var v: f32 = 0.44*patchy+0.349*seams+0.251*crust;
    var pale: vec3f = vec3f(1.131,0.677,0.43);
    var red: vec3f = vec3f(0.213,0.072,0.059);
    var mat: vec3f = mix(red,pale,smoothstep(0.341,0.76,v));
    mat *= (0.331+0.471*veins+0.376*grain+0.317*crust);
    if (hit.y > 3.5) {
        mat = warmPetraMasonryAlbedo(mat,q,b,hit.x,v,crust);
    }
    if (hit.y > 2.5 && hit.y < 3.5) {
        mat = mix(mat,vec3f(0.873,0.471,0.307)*(0.437+0.881*crust),0.411);
        mat *= (1.19-0.391*hit.z);
    }
    var sun: vec3f = keyLight();
    var direct: f32 = sat(dot(n,sun)+0.091);
    if (hit.y==3.0) { direct = mix(direct,0.491,0.46); }
    var bounce: f32 = 0.173*sat(-n.y)+0.12*sat(-n.x)+0.211*sat(n.y);
    var ambient: vec3f = vec3f(0.467,0.341,0.441)*(0.441+0.636*sat(n.y))+vec3f(0.571,0.271,0.143)*bounce;
    var sh: f32 = 0.0;
    if (direct > 0.0) {
        var masonry: f32 = smoothstep(-7.17,-3.73,x);
        if (hit.y==1.125) { masonry = 0.0; }
        if (masonry < 1.0) {
            var shadeX: f32 = p.x-strata(p.zy+vec2f(1.31,0.91)).x;
            sh = smoothstep(0.87,1.741,shadeX)*smoothstep(-19.1,1.0,p.y);
        }
        if (masonry > 0.0) { sh = mix(sh,shadow(p,norm,hit.x),masonry); }
    }
    if (hit.y>3.5 && d>0.417) { sh = max(sh,0.41*sat(1.0-q.x*0.613)); }
    var facingSun: f32 = litAt(p,0.431+hit.x*0.013);
    sh *= 0.11+0.89*facingSun;
    var light: vec3f = vec3f(3.71,2.271,1.317)*direct*sh*uniforms.sunlight;
    if (hit.y<1.5) {
        var layer: f32 = noise2(vec2f(uv.x*1.77,uv.y*0.417));
        var gash: f32 = fbm(vec2f(uv.x*3.711+0.74*layer,uv.y*0.431));
        var band: f32 = abs(2.0*fract(uv.y*0.47+0.361*layer)-1.0);
        mat *= mix(vec3f(0.361,0.231,0.371),vec3f(1.39,1.13,0.99),smoothstep(0.11,0.741,0.67*gash+0.31*band));
        var crest: f32 = smoothstep(0.29,0.771,layer+0.217*crust)*sq(sat(-ray.z*norm.z+0.131))*smoothstep(15.21,39.81,hit.x);
        light += vec3f(2.31,0.931,0.441)*uniforms.sunlight*crest*facingSun;
    }
    var facing: f32 = sat(dot(n,-lantern/max(0.014,d)));
    var lamp: vec3f = vec3f(13.11,3.931,0.371)*fire*facing*exp(-d*0.861)/(0.097+d*d);
    if (hit.y>3.5) {
        var facingRim: f32 = pow(sat(1.0+dot(norm,ray)),3.0);
        light += vec3f(1.741,0.731,0.271)*facingRim*sat(-n.x+0.37)*uniforms.sunlight;
    }
    var cavity: f32 = 0.19+0.81*ao*(0.21+0.79*occlusion);
    var col: vec3f = mat*(ambient*cavity+light+lamp);
    col += templeShrineGlow(p,q,b,fire,t);
    var shrine: vec3f = vec3f(q.x-0.431,q.y-0.361,abs(q.z)-0.5*b.w+0.291);
    var spill: f32 = dot(shrine,shrine);
    var sideLight: f32 = sat(-dot(n,shrine)/sqrt(spill+0.003));
    col += vec3f(1.59,0.391,0.037)*fire*(0.29+0.71*sideLight)*exp(-spill*0.83)/(0.293+spill);

    col += vec3f(1.13,0.271,0.033)*fire*bell(d*2.23)*smoothstep(4.91,5.41,p.z);
    col += vec3f(2.91,1.33,0.381)*sh*pow(sat(dot(sun,reflect(ray,n))),21.0)*sat(grain-0.711);
    if (hit.y<1.5 && p.y< -7.1) {
        var gap: f32 = abs(p.x-meander(p.z));
        var apron: f32 = (1.0-smoothstep(2.9,8.11,gap))*smoothstep(7.1,12.41,-p.y);
        var bank: vec2f = vec2f(p.x+0.19*p.y,p.z-0.39*p.y);
        var brush: f32 = noise2(bank*vec2f(1.73,2.41));
        var clump: f32 = smoothstep(0.33,0.711,brush+0.177*grain);
        var leaf: vec3f = vec3f(0.081,0.107,0.039)*(0.27+0.71*crust+0.461*grain);
        col = mix(col,leaf*sq(0.49+0.57*ao),clump*apron);
        col *= 1.0-0.47*apron;
    }
    return col;
}

fn atmosphere(eye: vec3f, ray: vec3f, c: vec3f, dist: f32, t: f32) -> vec3f {
    var angle: f32 = length(ray-keyLight());
    var fog: vec3f = mix(vec3f(0.219,0.191,0.269),vec3f(0.461,0.239,0.176),exp(-2.79*angle));
    var depth: f32 = 1.0-exp(-max(0.0,dist-4.21)*(0.0031+0.009*uniforms.haze));
    var col: vec3f = mix(c,fog,depth);
    // Continue the same dust veil across the distant ridges and the
    // last measured section of the gorge. Leave the sun clear above it.
    var ridge: f32 = canyonOpening()*(1.0-smoothstep(-0.02,0.16,ray.y));
    if (dist>190.0) { col = mix(c,fog,ridge*0.81); }
    else { col = mix(col,fog,0.33*ridge*smoothstep(97.0,188.0,dist)); }
    var reach: f32 = min(dist,84.0);
    var opening: f32 = canyonOpening();
    var sunward: f32 = mix(1.0,smoothstep(0.0,0.23,ray.z-0.73*ray.x),opening);
    if (dist>7.19 && sunward>0.0) {
        var u: f32 = (ray.y+ray.x*0.411)/max(0.23,ray.z-0.73*ray.x);
        var v: f32 = ray.x-0.51*ray.y;
        var w: f32 = fbm(vec2f(u*113.91+0.131*sin(t),v*2.911+0.173*cos(t)));
        var integral: f32 = 0.0;
        for (var i: i32 = 0; i<8; i++) {
            var d: f32 = (f32(i)+0.5)*reach/8.0;
            var p: vec3f = eye+ray*d;
            // The logarithmic shadow atlas begins at the mouth of the
            // gorge. Stop sampling sunlight as the ray leaves the atlas.
            var sun: f32 = 0.0;
            if (p.z> -8.0) {
                sun = litAt(vec3f(p.xy,max(p.z,-5.0)),1.73)*smoothstep(-8.0,-5.0,p.z);
            }
            var thick: f32 = 0.89*bell((p.y-0.17)*0.147)+0.11;
            integral += thick*exp(-0.024*d)*sun;
        }
        var a: f32 = 0.53+1.03*w;
        var beam: f32 = 0.00691*integral*reach*sq(a)*smoothstep(6.71,21.1,dist);
        col += vec3f(0.791,0.281,0.079)*beam*uniforms.sunlight*exp(-3.761*angle)*bell((u+0.067)*11.17)*sunward;
    }
    var valley: f32 = smoothstep(28.0,94.0,reach)*bell((ray.y+0.047)*8.01);
    var rear: f32 = opening*(1.0-smoothstep(0.31,0.74,ray.z));
    if (rear>0.0 && reach>28.0) {
        var drift: f32 = fbm(ray.xz*3.51+vec2f(0.111*sin(t),0.127*cos(t)));
        var dust: f32 = smoothstep(28.0,94.0,reach)*bell((ray.y+0.091-0.119*drift)*6.71);
        valley = mix(valley,dust*(0.341+0.73*drift),rear);
    }
    col += valley*vec3f(0.349,0.177,0.083)*uniforms.sunlight;
    col += vec3f(0.231,0.141,0.091)*exp(-6.317*angle);
    return col;
}

// Shading for the rear rock-cut canyon sanctuary (hit.y >= 6.5).
// Matches stone()'s Petra sandstone albedo, stratification, sunlight, and warm sanctuary firelight.

fn rearShadow(p: vec3f, n: vec3f, dist: f32) -> f32 {
    let l: vec3f = keyLight();
    var d: f32 = 0.16;
    var sh: f32 = 1.0;
    for (var i: i32 = 0; i < 6; i++) {
        let v: vec3f = p+l*d+n*(0.042+0.00041*dist);
        let h: f32 = sdf(v).x;
        sh = min(sh,11.5*h/d);
        if (sh < 0.001 || d > 9.5) { break; }
        d += clamp(h,0.06,2.2);
    }
    return sat(sh);
}

fn rearLampLocal(k: i32) -> vec3f {
    // Returns (localX, y, z) in cliff-local coordinates for each sanctuary light source.
    if (k == 0) { return vec3f(0.18,3.88,-7.6); }
    if (k == 1) { return vec3f(0.18,3.88,-10.6); }
    if (k == 2) { return vec3f(-2.45,3.74,-13.55); }
    if (k == 3) { return vec3f(-2.45,2.05,-15.75); }
    if (k == 4) { return vec3f(-1.47,1.35,-12.75); }
    return vec3f(-3.43,1.35,-12.75);
}

fn rearStone(p: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    let e: f32 = 0.0087+hit.x*0.000811;
    let norm: vec3f = normalAt(p,e);
    var ao: f32 = 0.0;
    var occlusion: f32 = 0.0;
    for (var ai: i32 = 0; ai < 2; ai++) {
        var sVal: f32 = sdf(p+norm*select(0.871, 0.239, ai == 0)).x;
        if (ai == 0) { ao = sat(sVal*4.173); } else { occlusion = sat(sVal*1.117); }
    }
    let x: f32 = p.x-faceX(p.z);

    // Loop-exact sanctuary fire flicker tied to world z so adjacent fixtures vary organically.
    let fire: f32 = uniforms.lamps*(0.81+0.095*sin(7.0*t+p.z*0.73)+0.088*cos(13.0*t+p.z*1.17));

    // Emissive votive flames (mat 9.5) and hanging hammered-brass oil lamps (mat 9.0).
    if (hit.y > 9.25) {
        let ember: f32 = bell(13.71*hit.z);
        return vec3f(1.87,0.47,0.047)*fire+vec3f(11.9,4.29,0.41)*ember*fire;
    }
    if (hit.y > 8.5) {
        if (hit.z > -0.015 && hit.z < 0.137) {
            let wick: f32 = bell((hit.z-0.043)*23.7);
            let lattice: f32 = 0.24+0.76*smoothstep(0.0,0.71,abs(sin(x*41.711+p.z*19.3)));
            return vec3f(12.17,2.971,0.171)*fire*lattice*(0.31+wick);
        }
        return vec3f(0.861,0.291,0.071)*(0.671+0.591*norm.y)*fire;
    }

    // Sandstone UV & stratification matching stone() for path (7.0), cliff rock (7.25), and carved masonry (8.0).
    var uv: vec2f = vec2f(0.831*p.z+p.x*0.371,p.y+p.x*0.171);
    if (hit.y < 7.15) {
        uv = vec2f(p.x+0.117*p.y,p.z+0.911*p.y);
    } else if (hit.y < 7.5) {
        uv = vec2f(p.z+p.x*0.593,p.y+0.131*p.x+0.111*p.z);
    }

    let patchy: f32 = fbm(0.741*uv);
    let seams: f32 = fbm(vec2f(0.671*uv.x,7.11*(uv.y+0.471*patchy)));
    let crust: f32 = fbm(17.541*uv);
    let grain: f32 = mix(noise2(uv*111.1),0.51,smoothstep(2.31,14.0,hit.x));
    let veins: f32 = noise2(vec2f(8.31*uv.x,36.41*(uv.y+0.081*seams)));
    let n: vec3f = normalize(norm+vec3f(veins-0.5,crust-0.51,grain-0.5)*(0.107+0.421*uniforms.erosion));
    let v: f32 = 0.44*patchy+0.349*seams+0.251*crust;
    let pale: vec3f = vec3f(1.131,0.677,0.43);
    let red: vec3f = vec3f(0.213,0.072,0.059);
    var mat: vec3f = mix(red,pale,smoothstep(0.341,0.76,v));
    mat *= (0.331+0.471*veins+0.376*grain+0.317*crust);

    if (hit.y >= 7.5) {
        // Warm Petra rose-gold carved sandstone masonry with ashlar block courses & capital ribs.
        let petraRose: vec3f = mix(vec3f(0.42,0.165,0.105),vec3f(1.18,0.72,0.43),smoothstep(0.28,0.78,v));
        mat = mix(mat,petraRose*(0.58+0.42*crust),0.52);
        let cap: f32 = hit.z;
        if (cap > 0.09 && cap < 0.88) {
            let emboss: f32 = bell((cap-0.58)*24.0);
            let ribs: f32 = smoothstep(0.06,0.26,cap)*(1.0-smoothstep(0.52,0.84,cap));
            mat *= 0.88+0.46*ribs+0.42*emboss;
            mat += vec3f(0.18,0.08,0.024)*emboss;
        }
        let flute: f32 = cos(48.0*x)*cos(48.0*p.z);
        mat *= 1.08+0.09*flute;
        let blockY: f32 = abs(wrap(p.y-0.92,0.561));
        let blockX: f32 = abs(wrap(x+p.z*0.5+0.45*floor((p.y-0.92)/0.561),1.15));
        let mortar: f32 = min(blockY,blockX);
        mat *= 0.68+0.32*smoothstep(0.0,0.018+0.0004*hit.x,mortar);
    } else if (hit.y < 7.15) {
        // Worn sandstone flagstones on the ascending trail & forecourt.
        mat = mix(mat,vec3f(0.873,0.471,0.307)*(0.437+0.881*crust),0.411);
        let flagX: f32 = abs(wrap(x+0.31*sin(0.9*p.z),0.92));
        let flagZ: f32 = abs(wrap(p.z+0.12*sin(1.2*x),0.60));
        let crack: f32 = 1.0-smoothstep(0.012,0.055,min(flagX,flagZ));
        mat *= (1.16-0.36*crack);
    } else {
        // Stratified sandstone cliff spur & gorge apron matching stone()'s cliff strata.
        let layer: f32 = noise2(vec2f(uv.x*1.77,uv.y*0.417));
        let gash: f32 = fbm(vec2f(uv.x*3.711+0.74*layer,uv.y*0.431));
        let band: f32 = abs(2.0*fract(uv.y*0.47+0.361*layer)-1.0);
        mat *= mix(vec3f(0.361,0.231,0.371),vec3f(1.39,1.13,0.99),smoothstep(0.11,0.741,0.67*gash+0.31*band));
    }

    let sun: vec3f = keyLight();
    var direct: f32 = sat(dot(n,sun)+0.091);
    if (hit.y < 7.15) { direct = mix(direct,0.491,0.46); }
    let bounce: f32 = 0.173*sat(-n.y)+0.12*sat(-n.x)+0.211*sat(n.y);
    let ambient: vec3f = vec3f(0.467,0.341,0.441)*(0.441+0.636*sat(n.y))+vec3f(0.571,0.271,0.143)*bounce;

    var sh: f32 = 0.0;
    if (direct > 0.0) {
        sh = rearShadow(p,norm,hit.x);
    }
    let facingSun: f32 = litAt(p,0.431+hit.x*0.013);
    sh *= 0.16+0.84*facingSun;
    var light: vec3f = vec3f(3.71,2.271,1.317)*direct*sh*uniforms.sunlight;

    // Warm sanctuary firelight from hanging brass lamps, threshold votive bowls, and inner altar.
    var lampSum: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 6; k++) {
        let ll: vec3f = rearLampLocal(k);
        let lp: vec3f = vec3f(faceX(ll.z)+ll.x,ll.y,ll.z);
        let dl: vec3f = lp-p;
        let r2: f32 = dot(dl,dl);
        let d: f32 = sqrt(max(0.0004,r2));
        let facing: f32 = 0.24+0.76*sat(dot(n,dl/d));
        var gain: f32 = 1.0;
        if (k == 3) { gain = 1.65; }
        if (k >= 4) { gain = 0.55; }
        lampSum += vec3f(11.8,3.65,0.36)*fire*gain*facing*exp(-d*0.68)/(0.12+r2);
    }

    if (hit.y >= 7.5) {
        var facingRim: f32 = sat(1.0+dot(norm,ray));
        facingRim = facingRim*sq(facingRim);
        light += vec3f(1.55,0.68,0.25)*facingRim*sat(-n.x+0.35+0.25*n.z)*uniforms.sunlight;
    }

    let cavity: f32 = 0.21+0.79*ao*(0.24+0.76*occlusion);
    var col: vec3f = mat*(ambient*cavity+light+lampSum);

    // Warm golden sanctuary interior wash spilling out of the deep arched portal (z < -13.2).
    if (p.z < -12.8 && abs(x+2.45) < 1.35 && p.y > 0.9 && p.y < 4.8) {
        let depthIn: f32 = smoothstep(13.0,15.6,-p.z);
        let centerW: f32 = exp(-sq((x+2.45)*1.15))*exp(-sq((p.y-2.3)*0.65));
        col += vec3f(2.45,0.82,0.14)*fire*depthIn*(0.35+0.65*centerW);
    }

    // Subtle sunlit sandstone sparkle & canyon floor greenery matching stone().
    let spec: f32 = sat(dot(sun,reflect(ray,n)));
    let s2: f32 = sq(spec);
    let s4: f32 = sq(s2);
    let s8: f32 = sq(s4);
    let s16: f32 = sq(s8);
    col += vec3f(2.6,1.18,0.34)*sh*s16*s4*spec*sat(grain-0.711);

    if (hit.y >= 7.15 && hit.y < 7.5 && p.y < -7.1) {
        let gap: f32 = abs(p.x-meander(p.z));
        let apron: f32 = (1.0-smoothstep(2.9,8.11,gap))*smoothstep(7.1,12.41,-p.y);
        let bank: vec2f = vec2f(p.x+0.19*p.y,p.z-0.39*p.y);
        let brush: f32 = noise2(bank*vec2f(1.73,2.41));
        let clump: f32 = smoothstep(0.33,0.711,brush+0.177*grain);
        let leaf: vec3f = vec3f(0.081,0.107,0.039)*(0.27+0.71*crust+0.461*grain);
        col = mix(col,leaf*sq(0.49+0.57*ao),clump*apron);
        col *= 1.0-0.47*apron;
    }

    return col;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = tau();
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var extent: vec2i = vec2i(textureDimensions(hitTex,0));
    var hit: vec4f = textureLoad(hitTex,min(vec2i(uv*vec2f(extent)),extent-vec2i(1)),0);
    var p: vec3f = eye+ray*hit.x;
    var c: vec3f = vec3f(0.0);
    if (hit.y < 0.5) { c = sky(ray,t); }
    else if (hit.y > 1.5 && hit.y < 2.5) { c = river(p,ray,t); }
    else if (hit.y>=6.5) { c = rearStone(p,ray,hit,t); }
    else { c = stone(p,ray,hit,t); }
    return vec4f(atmosphere(eye,ray,c,hit.x,t),hit.x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
