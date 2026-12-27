// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var cutTex: texture_2d<f32>;
@group(0) @binding(2) var peakTex: texture_2d<f32>;
@group(0) @binding(3) var ledgeTex: texture_2d<f32>;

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

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn saffronView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn lineZ() -> f32 {
    if (!rigChanged()) { return 48.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(uniforms.travel+advance/48.0);
}
fn curveX(z: f32) -> f32 {
    return 0.0043*z*z*(0.58+0.89*uniforms.curve);
}
fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    var sway: f32 = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3f(-0.218+0.38*(uniforms.approach-0.5)+sway,1.34+0.51*(uniforms.altitude-0.5)+0.013*sin(t*8.0),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    var dx: f32 = max(0.0,abs(eye.x)-0.79);
    var shoulder: f32 = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    var uphill: f32 = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.56,1.53,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.26);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.011*sin(4.0*t)+0.004*cos(6.0*t));
    var yz: vec2f = turn(vec2f(p.y,1.04-0.172*up),0.066+0.023*sin(2.0*t+0.36));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.15-0.116*up+0.048*sin(t)-0.06*(uniforms.approach-0.5));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn saw(p: f32, size: f32) -> f32 { return p-floor(p/size)*size; }
fn ridge(p: f32, width: f32) -> f32 { return exp(-sq(p/width)); }

fn periodic(p: vec2f, cells: f32) -> f32 {
    var q: vec2f = vec2f(p.x,p.y*cells/48.0);
    var f: vec2f = fract(q);
    f = f*f*(vec2f(3.0)-2.0*f);
    var a: vec2f = floor(q);
    var y: f32 = saw(a.y,cells);
    var z: f32 = saw(a.y+1.0,cells);
    return mix(mix(hashCell(vec2i(vec2f(a.x,y))),hashCell(vec2i(vec2f(a.x+1.0,y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,z))),hashCell(vec2i(vec2f(a.x+1.0,z))),f.x),f.y);
}

fn sunward() -> vec3f { return normalize(vec3f(-0.957,0.379,0.901)); }

// Ridged limestone spines and bowls with a high snow line. Displace
// the snow boundary down the shadowed gullies and expose bare crests.
fn alpineAzimuth(xz: vec2f) -> f32 {
    if (abs(xz.x)<0.0000001) { return 1.570796327*(step(0.0,xz.y)-step(xz.y,0.0)); }
    return atan2(xz.y,xz.x);
}

fn ringNoise1(u: f32, cells: f32, row: f32) -> f32 {
    var x: f32 = u*cells;
    var i: f32 = floor(x);
    var f: f32 = fract(x);
    f = f*f*(3.0-2.0*f);
    var a: f32 = saw(i,cells);
    var b: f32 = saw(i+1.0,cells);
    return mix(hashCell(vec2i(vec2f(a,row))),hashCell(vec2i(vec2f(b,row))),f);
}

// Seam-free periodic 2D value noise wrapped around exact integer cellsX over 2*PI.
fn ringNoise2(u: f32, y: f32, cellsX: f32, seed: f32) -> f32 {
    var x: f32 = u*cellsX;
    var ix: f32 = floor(x);
    var fx: f32 = fract(x);
    fx = fx*fx*(3.0-2.0*fx);
    var iy: f32 = floor(y);
    var fy: f32 = fract(y);
    fy = fy*fy*(3.0-2.0*fy);
    var ax: f32 = saw(ix,cellsX);
    var bx: f32 = saw(ix+1.0,cellsX);
    var n00: f32 = hashCell(vec2i(vec2f(ax,iy+seed)));
    var n10: f32 = hashCell(vec2i(vec2f(bx,iy+seed)));
    var n01: f32 = hashCell(vec2i(vec2f(ax,iy+1.0+seed)));
    var n11: f32 = hashCell(vec2i(vec2f(bx,iy+1.0+seed)));
    return mix(mix(n00,n10,fx),mix(n01,n11,fx),fy);
}

fn ringFbm4(u: f32, y: f32, cellsX: f32, seed: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var cx: f32 = cellsX;
    var py: f32 = y;
    for (var i: i32 = 0; i < 4; i++) {
        var shear: f32 = f32(select(-1,1,i%2 == 0))*0.11*py/max(1.0,cx);
        v += a*ringNoise2(fract(u+shear),py,cx,seed+f32(i)*37.0);
        cx *= 2.0;
        py = py*2.03+7.13;
        a *= 0.5;
    }
    return v;
}

fn alpineFbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.52;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn tarnShoreElev(uRing: f32, az: f32) -> f32 {
    var coves: f32 = 0.024*sin(2.0*az+0.85)+0.018*sin(3.0*az-0.42)+0.011*cos(5.0*az+1.31);
    var detail: f32 = 0.016*(ringNoise1(uRing,32.0,19.0)-0.5)+0.008*(ringNoise1(uRing,64.0,47.0)-0.5);
    return -0.132+coves+detail;
}

fn peakProfile(uRing: f32, az: f32, layerF: f32) -> f32 {
    // Broad glacial massifs around 360 degrees with deep passes and soaring horns.
    var ph: f32 = layerF*1.37;
    var mountainMass: f32 = 0.044*sin(2.0*az+0.72+ph)+0.036*sin(3.0*az-0.91+0.8*ph)
        +0.028*cos(5.0*az+1.64-0.6*ph)+0.019*sin(7.0*az-2.13+1.1*ph);
    var mass: f32 = 0.136-0.056*layerF+mountainMass;
    var jag1: f32 = abs(ringFbm4(uRing,layerF*3.7+1.2,32.0,11.0+layerF*53.0)-0.49);
    var jag2: f32 = abs(ringNoise1(uRing,64.0,71.0+layerF*29.0)-0.54);
    var crag: f32 = ringNoise1(uRing,128.0,113.0+layerF*19.0)-0.5;
    return mass+0.235*jag1-0.052+0.074*jag2+0.024*crag;
}

// Seam-free 360-degree Cartesian dome alpine sky and sunlit cumulus/cirrus deck.
fn alpineSkyDome(ray: vec3f, t: f32) -> vec3f {
    var sun: vec3f = sunward();
    var lobe: f32 = sat(dot(ray,sun));
    var elev: f32 = atan2(ray.y,max(0.0001,length(ray.xz)));
    var dome: vec2f = ray.xz/(0.26+max(0.0,ray.y));
    var wind: vec2f = 0.15*vec2f(sin(t),cos(t));
    var wind2: vec2f = 0.06*vec2f(cos(2.0*t),-sin(2.0*t));
    // High alpine cirrus wisps and sunlit mid-altitude cumulus banners on the 2D dome.
    var cirrusUV: vec2f = turn(dome,0.44)*vec2f(0.88,2.45)+wind*0.7;
    var cirrusWarp: f32 = alpineFbm4(cirrusUV*1.15-wind2);
    var cirrus: f32 = alpineFbm4(cirrusUV*2.35+vec2f(cirrusWarp*1.25,-cirrusWarp*0.7)+wind);
    var cumWarp: f32 = alpineFbm4(dome*0.92+wind*0.85);
    var cumUV: vec2f = dome*1.58+vec2f(cumWarp*0.95,-cumWarp*0.78)-wind*0.55;
    var cumDensity: f32 = alpineFbm4(cumUV);
    var sunXZ: vec2f = normalize(sun.xz);
    var cumSun: f32 = alpineFbm4(cumUV+sunXZ*0.20);
    var cloudLit: f32 = sat(0.52+2.35*(cumDensity-cumSun));
    var horizonFade: f32 = smoothstep(0.025,0.24,ray.y);
    var zenithBlue: vec3f = vec3f(0.017,0.178,0.725);
    var midBlue: vec3f = vec3f(0.148,0.475,1.22);
    var horizHaze: vec3f = vec3f(0.39,0.77,1.42);
    var sky: vec3f = mix(horizHaze,midBlue,smoothstep(0.01,0.24,elev));
    sky = mix(sky,zenithBlue,smoothstep(0.20,0.82,elev));
    // Warm golden solar sky scattering around sunward().
    sky += vec3f(0.24,0.19,0.12)*pow(lobe,5.0)*(0.55+0.45*uniforms.sunburst);
    var cumMask: f32 = smoothstep(0.47,0.80,0.58*cumDensity+0.42*cumWarp)*horizonFade;
    var cirrusMask: f32 = smoothstep(0.50,0.82,0.52*cirrus+0.48*cirrusWarp)*smoothstep(0.06,0.34,ray.y)*0.68;
    var cloudShade: vec3f = mix(vec3f(0.54,0.68,0.90),vec3f(1.16,1.15,1.12),cloudLit);
    cloudShade += vec3f(0.28,0.21,0.12)*pow(lobe,6.0)*cloudLit;
    sky = mix(sky,vec3f(0.98,1.04,1.14),cirrusMask*0.58);
    sky = mix(sky,cloudShade,cumMask*0.82);
    sky += vec3f(0.94,0.67,0.40)*pow(lobe,52.0);
    return sky;
}

// Fast reflected alpine horizon (sky + snowpeak silhouette reflection) for the glacial tarn.
fn tarnReflection(refl: vec3f, t: f32) -> vec3f {
    var col: vec3f = alpineSkyDome(refl,t);
    var rAz: f32 = alpineAzimuth(refl.xz);
    var rU: f32 = fract(rAz*0.15915494309+0.5);
    var rElev: f32 = atan2(refl.y,max(0.0001,length(refl.xz)));
    if (rElev < 0.36) {
        var hFar: f32 = peakProfile(rU,rAz,0.0);
        var hMid: f32 = peakProfile(rU,rAz,2.0);
        var hPeak: f32 = max(hFar,hMid);
        var mMask: f32 = 1.0-smoothstep(hPeak-0.015,hPeak+0.015,rElev);
        if (mMask > 0.001) {
            var snowBand: f32 = smoothstep(0.11+0.05*uniforms.snowline,0.20+0.05*uniforms.snowline,rElev);
            var forestBand: f32 = 1.0-smoothstep(0.01,0.09,rElev);
            var rockRefl: vec3f = mix(vec3f(0.11,0.23,0.34),vec3f(0.82,0.88,0.96),snowBand*0.82);
            rockRefl = mix(rockRefl,mix(vec3f(0.06,0.14,0.12),vec3f(0.38,0.28,0.09),uniforms.gold*0.55),forestBand*0.72);
            col = mix(col,rockRefl,mMask*0.88);
        }
    }
    return col;
}

// Full 360-degree high-alpine snowfields, glacial tarn with glints/shore, and dome sky.
fn alpine360(ray: vec3f, t: f32) -> vec3f {
    var sun: vec3f = sunward();
    var az: f32 = alpineAzimuth(ray.xz);
    var uRing: f32 = fract(az*0.15915494309+0.5);
    var elev: f32 = atan2(ray.y,max(0.0001,length(ray.xz)));
    var coast: f32 = tarnShoreElev(uRing,az);
    var result: vec3f = vec3f(0.0);
    var transmission: f32 = 1.0;

    // 1. Dimensional 3D glacial tarn below the far shoreline.
    if (elev < coast+0.004) {
        var eye: vec3f = camera();
        var dropY: f32 = max(6.0,eye.y+42.0);
        var tLake: f32 = dropY/max(0.025,-ray.y);
        var lakePos: vec2f = eye.xz+ray.xz*tLake;
        var wDir: vec2f = vec2f(sin(t),cos(t));
        var wDir2: vec2f = vec2f(cos(2.0*t),-sin(2.0*t));
        var distFade: f32 = 1.0/(1.0+0.0018*tLake);
        // Multi-scale wind-driven alpine lake swells and capillary ripples on the 3D water plane.
        var swellUV: vec2f = lakePos*0.075+0.26*wDir;
        var capUV: vec2f = lakePos*0.34-0.38*wDir+0.19*wDir2;
        var w0: f32 = alpineFbm4(swellUV)+0.46*alpineFbm4(capUV);
        var wx: f32 = alpineFbm4(swellUV+vec2f(0.08,0.0))+0.46*alpineFbm4(capUV+vec2f(0.14,0.0));
        var wz: f32 = alpineFbm4(swellUV+vec2f(0.0,0.08))+0.46*alpineFbm4(capUV+vec2f(0.0,0.14));
        var amp: f32 = (0.15+0.14*uniforms.windage)*(0.35+0.65*distFade);
        var wn: vec3f = normalize(vec3f((w0-wx)*amp*4.8,1.0,(w0-wz)*amp*4.8));
        var refl: vec3f = reflect(ray,wn);
        refl.y = max(0.012,refl.y);
        var envCol: vec3f = tarnReflection(refl,t);
        var ndv: f32 = sat(dot(-ray,wn));
        var fresnel: f32 = 0.055+0.84*pow(1.0-ndv,3.8);
        // Glacial flour turquoise basin depth, mineral shallows, shore foam, and reflected bank shadow.
        var shoreGap: f32 = max(0.0,coast-elev);
        var bankShadow: f32 = exp(-shoreGap*9.5);
        var shallowBand: f32 = exp(-shoreGap*34.0);
        var shoreFoam: f32 = exp(-sq(shoreGap/0.0038))*(0.45+0.55*ringNoise1(uRing,96.0,61.0));
        var basinVar: f32 = alpineFbm4(lakePos*0.016+vec2f(3.1,7.4));
        var deepJade: vec3f = vec3f(0.022,0.345,0.485);
        var brightJade: vec3f = vec3f(0.044,0.615,0.745);
        var shallowTurq: vec3f = vec3f(0.145,0.675,0.685);
        var waterBody: vec3f = mix(deepJade,brightJade,0.45+0.45*basinVar);
        waterBody = mix(waterBody,shallowTurq,shallowBand*0.62);
        waterBody *= 1.0-0.52*bankShadow*(1.0-shallowBand*0.55);
        var lakeCol: vec3f = mix(waterBody,envCol,fresnel*0.72);
        // Rocky littoral shoreline rim and subtle lapping froth.
        lakeCol = mix(lakeCol,vec3f(0.64,0.74,0.76),shoreFoam*0.42);
        // True 3D solar glitter path across wind-rippled water (zero planar clamp seam).
        var hSun: vec3f = normalize(sun-ray);
        var specDot: f32 = sat(dot(wn,hSun));
        var sunTrail: f32 = pow(specDot,44.0)*0.48+pow(specDot,240.0)*(1.35+0.95*distFade);
        var sparkle: f32 = pow(sat(0.52+0.48*sin(lakePos.x*2.7+lakePos.y*2.3+t)),6.0);
        lakeCol += vec3f(1.42,1.22,0.90)*(sunTrail*(0.65+0.35*sparkle))*(0.55+0.70*uniforms.sunburst)*(1.0-0.65*bankShadow);
        // Soft atmospheric alpine distance veil near the far shore.
        lakeCol = mix(lakeCol,vec3f(0.22,0.50,0.74),0.20*bankShadow);
        var cover: f32 = smoothstep(0.0,0.0035,coast-elev);
        result += cover*lakeCol;
        transmission = 1.0-cover;
        if (transmission <= 0.001) { return result; }
    }

    // 2. Four 360-degree high-alpine limestone & snowfield ranges (nearest f=3 to highest f=0).
    for (var i: i32 = 0; i < 4; i++) {
        if (elev > 0.44) { break; }
        var f: f32 = f32(3-i);
        var h: f32 = peakProfile(uRing,az,f);
        var d: f32 = h-elev;
        if (d < -0.0025) { continue; }
        // Ridge tangent slope along azimuth for 3D directional alpine sun lighting.
        // Trace descending spurs and couloirs away from the crest.
        var skirt: f32 = smoothstep(0.0,0.16,d);
        var seam: f32 = ringFbm4(fract(uRing+elev*0.039),elev*8.91,93.0,303.0+f*27.0);
        var bendFace: f32 = min(d,0.22)*(0.053*sin(11.0*az+1.7*f)+0.092*(seam-0.5));
        var du: f32 = 0.0011+0.0013*skirt;
        var hR: f32 = peakProfile(fract(uRing+bendFace+du),az+(bendFace+du)*6.2831853,f);
        var hL: f32 = peakProfile(fract(uRing+bendFace-du),az+(bendFace-du)*6.2831853,f);
        var slopeAz: f32 = (hR-hL)/(2.0*du*6.2831853);
        var tanAz: vec3f = normalize(vec3f(-ray.z,0.0,ray.x)+vec3f(0.00001,0.0,0.0));
        var radIn: vec3f = normalize(vec3f(-ray.x,0.0,-ray.z)+vec3f(0.00001,0.0,0.0));
        var cliffY: f32 = elev*7.5+f*2.1;
        var bed: f32 = ringFbm4(uRing,cliffY*3.2,48.0,23.0+f*41.0);
        var ice: f32 = ringFbm4(fract(uRing+0.008*d),elev*16.0+bed*1.35,64.0,59.0+f*31.0);
        var cut: f32 = ringFbm4(fract(uRing-0.006*d),elev*22.0+ice*0.75,96.0,97.0+f*17.0);
        var fissure: f32 = ringNoise2(uRing,elev*88.0+bed*2.4,192.0,131.0+f*13.0);
        var mNorm: vec3f = normalize(radIn*0.62+vec3f(0.0,0.58,0.0)-tanAz*(slopeAz*mix(1.13,0.43,skirt)+(cut-0.5)*2.11+(fissure-0.5)*0.97+(ice-0.49)*1.38));
        var sunFace: f32 = sat(dot(mNorm,sun)*1.25+0.12*(ice-0.5));
        var glint: f32 = sat((sunFace*0.82+ice*0.42+cut*0.36-0.62)*3.1);
        var forest: f32 = ringFbm4(uRing,elev*38.0,128.0,167.0+f*23.0);
        // Snowfields fill shadowed couloirs and cling to upper peaks above snowline.
        var snowBias: f32 = elev+0.155*(ice-0.49)+0.115*(cut-0.5)+0.075*sat(2.4*d)-0.082*f+uniforms.snowline*0.078;
        var glacier: f32 = smoothstep(0.125,0.162,snowBias);
        var shade: vec3f = mix(vec3f(0.056,0.124,0.222),vec3f(0.135,0.238,0.285),f*0.26);
        var sunlit: vec3f = vec3f(0.86,0.66,0.44)*(0.28+cut*1.12);
        var granite: vec3f = mix(shade,sunlit,glint)*(0.68+0.56*fissure);
        var snow: vec3f = mix(vec3f(0.21,0.36,0.64),vec3f(1.76,1.68,1.50),smoothstep(0.36,0.62,sunFace*0.61+cut*0.47+0.3*(fissure-0.5)));
        var spall: f32 = ringFbm4(fract(uRing+0.015*elev),elev*56.0-d*75.0+ice*4.2,160.0,211.0+f*11.0);
        var veil: f32 = smoothstep(0.10,0.23,elev);
        var rock: vec3f = mix(granite,snow,glacier*smoothstep(0.18,0.54,spall+0.16*veil));
        rock *= 0.66+0.68*spall;
        // Steep limestone bedding strata and shadowed gullies.
        var strata: f32 = ringFbm4(fract(uRing-0.012*elev),elev*118.0-d*95.0+ice*2.8,144.0,251.0+f*7.0);
        var chasm: f32 = smoothstep(0.0,0.13,abs(strata+0.16*cut-0.57));
        rock *= (0.88+0.26*strata)*(1.0-0.46*(1.0-chasm)*smoothstep(0.02,0.11,d));
        // Subalpine dark spruce and golden autumn larch belt descending to the tarn shore.
        var woods: f32 = sat((0.068-elev)*12.5+(forest-0.58)*2.35);
        var spruce: vec3f = vec3f(0.030,0.094,0.082);
        var larch: vec3f = mix(vec3f(0.27,0.24,0.09),vec3f(0.56,0.34,0.06),uniforms.gold*0.75);
        rock = mix(rock,mix(spruce,larch,glint*forest),woods);
        rock += vec3f(0.46,0.27,0.055)*sq(glint)*smoothstep(0.46,0.82,forest)*woods*(0.65+0.55*uniforms.gold);
        // Sunlit alpine meadow terraces and glacial meltwater threads above the shore.
        var terrace: f32 = smoothstep(0.52,0.72,forest+0.29*cut-0.11)*ridge(elev-coast-0.068,0.048);
        var river: f32 = abs(elev-coast-0.058-0.026*sin(9.0*az)-0.024*forest);
        var farms: f32 = ringNoise2(uRing,elev*320.0+bed*2.4,256.0,293.0+f*5.0);
        rock = mix(rock,vec3f(0.41,0.46,0.17)*(0.32+farms),terrace*woods*0.74);
        rock += vec3f(0.58,0.56,0.34)*ridge(river,0.0020)*woods*forest;
        rock += vec3f(0.76,0.60,0.45)*smoothstep(0.76,0.96,farms)*terrace;
        // Crisp valley aerial perspective haze.
        var haze: f32 = (0.255-0.038*f)+0.135*exp(-sq((elev+0.055)*5.4));
        rock = mix(rock,vec3f(0.165,0.405,0.695),haze);
        var cover: f32 = smoothstep(-0.0018,0.0018,d);
        result += transmission*cover*rock;
        transmission *= 1.0-cover;
        if (transmission <= 0.001) { return result; }
    }

    // 3. Seamless 360-degree dome sky above the peaks.
    return result+transmission*alpineSkyDome(ray,t);
}

// Ridged limestone spines and bowls with a high snow line. Displace
// the snow boundary down the shadowed gullies and expose bare crests.
fn alpineAuthored(ray: vec3f, t: f32) -> vec3f {
    var scaleZ: f32 = max(0.36,abs(ray.z));
    if (!rigChanged()) { scaleZ = ray.z; }
    var x: f32 = ray.x/scaleZ-0.083*cos(t)+0.013*sin(t*2.0);
    var y: f32 = ray.y/scaleZ;
    var sun: vec3f = sunward();
    var lobe: f32 = sat(dot(ray,sun));
    var p: vec2f = vec2f(x,y);
    var wind: vec2f = 0.18*vec2f(sin(t),cos(t));
    // Accumulate only the visible strata, from the lake toward the sky.
    var result: vec3f = vec3f(0.0);
    var transmission: f32 = 1.0;
    var coast: f32 = -0.133-0.084*ridge(x+0.531,0.233)+0.019*(fbm(vec2f(x*36.0,4.3))-0.46);
    if (y < coast) {
        var water: vec2f = ray.xz/max(0.06,-ray.y);
        var glimmer: f32 = fbm(water*vec2f(15.23,48.13)+wind);
        var stripe: f32 = fbm(vec2f(24.91*x,1.3+4.211*y)+wind*0.3);
        var bank: f32 = exp((y-coast)*9.3);
        var jade: vec3f = mix(vec3f(0.035,0.559,0.713),vec3f(0.026,0.167,0.182),bank);
        jade += vec3f(0.18,0.424,0.577)*stripe*stripe*bank;
        jade *= 0.73+0.456*glimmer;
        jade += vec3f(1.346,1.165,0.876)*sq(glimmer)*ridge(x+0.979,0.146);
        var cover: f32 = smoothstep(0.0,0.003,coast-y);
        result += cover*jade;
        transmission = 1.0-cover;
        if (transmission == 0.0) { return result; }
    }
    for (var i: i32 = 0; i < 4; i++) {
        if (y > 0.451) { break; }
        var f: f32 = f32(3-i);
        var u: f32 = x-0.014*f*cos(t);
        var pos: f32 = u*5.44+f*16.38;
        var mass: f32 = 0.14-0.057*f+0.079*ridge((u+0.3-0.082*f),0.169);
        mass += 0.059*ridge(u-0.169,0.093)-0.099*ridge(u+0.563,0.211)*smoothstep(1.0,3.0,f);
        if (y > mass+0.219) { continue; }
        var jag: f32 = abs(fbm(vec2f(pos,f))-0.493);
        var h: f32 = mass+0.221*jag-0.061+0.079*abs(noise2(vec2f(pos*1.793,f+0.032))-0.57);
        h += 0.037*(fbm(vec2f(pos*7.41,3.51))-0.5);
        h += 0.029*ridge(u+0.254,0.029);
        var d: f32 = h-y;
        if (d < -0.002) { continue; }
        var cliff: vec2f = vec2f(pos,y*6.77);
        var bed: f32 = fbm(cliff*4.41);
        var ice: f32 = fbm(vec2f(4.3*pos+27.41*d,y*15.81)+vec2f(bed*1.46));
        var cut: f32 = fbm(vec2f(pos-d*4.17,2.65*y)*8.12+vec2f(ice*0.63));
        var fissure: f32 = noise2(vec2f(pos-d*7.8,y*4.629)*21.62);
        var glint: f32 = sat((ice*0.991+cut*0.76-0.81)*3.81);
        var forest: f32 = fbm(vec2f(61.31*u,42.73*y));
        var glacier: f32 = smoothstep(0.131,0.163,y+0.167*(ice-0.497)+0.13*(cut-0.5)+0.086*sat(2.518*d)-0.089*f+uniforms.snowline*0.071);
        var shade: vec3f = mix(vec3f(0.059,0.121,0.208),vec3f(0.131,0.231,0.271),f*0.27);
        var sunlit: vec3f = vec3f(0.847,0.651,0.434)*(0.27+cut*1.18);
        var granite: vec3f = mix(shade,sunlit,glint)*(0.69+0.574*fissure);
        var snow: vec3f = mix(vec3f(0.217,0.357,0.627),vec3f(1.78,1.68,1.49),smoothstep(0.449,0.581,cut+0.071*glint+0.191*(fissure-0.5)));
        var spall: f32 = fbm(vec2f(213.0*u+124.0*y,61.0*y-91.0*d)+vec2f(ice*7.3));
        var veil: f32 = smoothstep(0.11,0.23,y);
        var rock: vec3f = mix(granite,snow,glacier*smoothstep(0.19,0.56,spall+0.14*veil));
        rock *= 0.641+0.73*spall;
        var strata: f32 = fbm(vec2f(101.7*u-49.8*y,287.9*y-122.3*d)+vec2f(ice*3.21));
        var chasm: f32 = smoothstep(0.0,0.13,abs(strata+0.17*cut-0.583));
        rock *= (0.89+0.284*strata)*(1.0-0.51*(1.0-chasm)*smoothstep(0.021,0.117,d));
        var woods: f32 = sat((0.074-y)*12.0+(forest-0.6)*2.44);
        rock = mix(rock,mix(vec3f(0.032,0.093,0.084),vec3f(0.272,0.243,0.094),glint*forest),woods);
        rock += vec3f(0.446,0.265,0.057)*sq(glint)*smoothstep(0.48,0.83,forest)*woods;
        var terrace: f32 = smoothstep(0.52,0.71,forest+0.31*cut-0.116)*ridge(y-coast-0.071,0.048);
        var river: f32 = abs(y-coast-0.062-0.031*sin(14.1*u)-0.029*forest);
        var farms: f32 = noise2(vec2f(u*253.0,y*571.0)+vec2f(3.17*bed));
        rock = mix(rock,vec3f(0.413,0.47,0.17)*(0.29+farms),terrace*woods*0.79);
        rock += vec3f(0.591,0.561,0.321)*ridge(river,0.0019)*woods*forest;
        rock += vec3f(0.79,0.611,0.47)*smoothstep(0.761,0.961,farms)*terrace;
        var haze: f32 = (0.259-0.037*f)+0.144*exp(-sq((y+0.06)*5.3));
        rock = mix(rock,vec3f(0.155,0.388,0.675),haze);
        var cover: f32 = smoothstep(-0.0015,0.0015,d);
        result += transmission*cover*rock;
        transmission *= 1.0-cover;
        if (transmission == 0.0) { return result; }
    }
    var vapor: f32 = fbm(p*vec2f(2.53,12.5)+wind);
    var streak: f32 = fbm(p*vec2f(6.8,34.1)+vec2f(vapor*1.97)+wind);
    var sky: vec3f = mix(vec3f(0.271,0.711,1.53),vec3f(0.019,0.199,0.731),smoothstep(0.061,0.451,y));
    var cloud: f32 = smoothstep(0.46,0.841,0.57*vapor+0.49*streak);
    sky = mix(sky,vec3f(1.03,1.08,1.15),0.79*cloud);
    sky += vec3f(0.92,0.65,0.391)*pow(lobe,57.0);
    return result+transmission*sky;
}

fn alpine(ray: vec3f, t: f32) -> vec3f {
    var motion: f32 = saffronView();
    var authored: vec3f = vec3f(0.0);
    if (motion < 1.0) { authored = alpineAuthored(ray,t); }
    if (motion <= 0.0) { return authored; }
    var full: vec3f = alpine360(ray,t);
    if (motion >= 1.0) { return full; }
    return mix(authored,full,motion);
}

fn slopeData(x: f32, z: f32) -> vec4f {
    var g: vec2f = vec2f(clamp(x/0.047+271.5,0.0,638.99),16.0*(z+lineZ())-0.5);
    var f: vec2f = fract(g);
    var y: i32 = i32(saw(floor(g.y),768.0));
    var a: vec2i = vec2i(i32(g.x),y);
    var b: vec2i = vec2i(i32(g.x),(y+1)%768);
    var c: vec4f = mix(textureLoad(cutTex,a,0),textureLoad(cutTex,a+vec2i(1,0),0),f.x);
    var d: vec4f = mix(textureLoad(cutTex,b,0),textureLoad(cutTex,b+vec2i(1,0),0),f.x);
    return mix(c,d,f.y);
}
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
fn cutPatch(h: vec4f, uv: vec2f, vel: vec2f, height: f32, dy: f32, span: f32) -> f32 {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    var sl: vec2f = h.yz-vec2f(h.x);
    var twist: f32 = h.x-h.y-h.z+h.w;
    var c: f32 = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    var m: f32 = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    var q: f32 = -twist*vel.x*vel.y;
    var disc: f32 = m*m-4.0*q*c;
    if (disc>=0.0) {
        var denom: f32 = sqrt(disc)-m;
        if (denom>0.0000001) {
            var root: f32 = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

fn corners(cell: vec2i, index: i32) -> vec4f {
    var j: i32 = (cell.y%768+768)%768;
    var k: i32 = (j+1)%768;
    var i: i32 = cell.x;
    return vec4f(textureLoad(cutTex,vec2i(i,j),0)[index],textureLoad(cutTex,vec2i(i+1,j),0)[index],
                textureLoad(cutTex,vec2i(i,k),0)[index],textureLoad(cutTex,vec2i(i+1,k),0)[index]);
}

// Grid X follows the parabolic rail cut. Solve the exit on either
// side of its apex, then intersect a short chord in the finest cell.
fn exitSpan(g: vec2f, speed: vec2f, bend: f32, size: f32) -> f32 {
    var block: vec2f = floor(g/size);
    var z: f32 = 1000.0;
    if (abs(speed.y)>0.000001) { z = (size*(block.y+step(0.0,speed.y))-g.y)/speed.y; }
    var dx: f32 = g.x-block.x*size;
    var disc: f32 = speed.x*speed.x-4.0*bend*(size-dx);
    var span: f32 = 0.0;
    if (bend<0.00000001) {
        if (abs(speed.x)<0.000001) { return z; }
        return min(z,(step(0.0,speed.x)*size-dx)/speed.x);
    }
    if (speed.x > 0.0 && disc > 0.0) {
        span = 2.0*(size-dx)/(speed.x+sqrt(disc));
    } else {
        var v: f32 = sqrt(speed.x*speed.x+4.0*bend*dx);
        if (speed.x > 0.0) { span = 0.5*(speed.x+v)/bend; }
        else { span = 2.0*dx/max(0.000001,v-speed.x); }
    }
    return min(z,span);
}

fn hillside(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y>=1.17*max(0.0,ray.x)) { return 134.0; }
    var bend: f32 = curveX(ray.z)/0.047;
    var speed: vec2f = vec2f(ray.x/0.047,16.0*ray.z);
    var origin: vec2f = vec2f(eye.x/0.047+271.5,16.0*lineZ()-0.5);
    var a: f32 = 0.0;
    var coarse: f32 = 0.0;
    var fine: f32 = 0.0;
    for (var i: i32 = 0; i < 520; i++) {
        if (a > 74.0) { break; }
        var t: f32 = a+0.000021;
        var g: vec2f = origin+t*vec2f(speed.x-bend*t,speed.y);
        var v: vec2f = vec2f(speed.x-2.0*bend*t,speed.y);
        if (g.x < 1.0 || g.x >= 639.0) { break; }
        var y: f32 = eye.y+a*ray.y;
        if (g.x<292.0 && y>0.48 && ray.y>=0.0 && v.x<=0.0) { break; }
        if (t >= coarse) {
            coarse = t+exitSpan(g,v,bend,16.0);
            var tile: vec2i = vec2i(i32(g.x)/16,((i32(floor(g.y))+1536)%768)/16);
            var top: f32 = textureLoad(peakTex,tile,0).x;
            if (min(y,eye.y+ray.y*coarse)>top+0.0001) {
                a = coarse;
                continue;
            }
        }
        if (t >= fine) {
            fine = t+exitSpan(g,v,bend,4.0);
            var tile: vec2i = vec2i(i32(g.x)/4,((i32(floor(g.y))+1536)%768)/4);
            var top: f32 = textureLoad(ledgeTex,tile,0).x;
            if (min(y,eye.y+ray.y*fine)>top+0.0001) {
                a = fine;
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var b: f32 = t+exitSpan(g,v,bend,1.0);
        var h: vec4f = corners(vec2i(cell),0);
        var uv: vec2f = origin+a*vec2f(speed.x-bend*a,speed.y)-cell;
        var chord: vec2f = vec2f(speed.x-bend*(a+b),speed.y);
        var root: f32 = cutPatch(h,uv,chord,y,ray.y,b-a);
        if (root < 99.0) { return a+root; }
        a = b;
    }
    return 134.0;
}
fn sunlight(p: vec3f) -> f32 {
    var x: f32 = p.x-curveX(p.z);
    var z: f32 = p.z+lineZ()+0.547*x+0.166*p.y;
    var sun: f32 = periodic(vec2f(0.51*x,z),13.0);
    var leaf: f32 = periodic(vec2f(2.17*x,z),136.0);
    var bole: f32 = ridge(saw(z-0.43,8.0)-4.0,0.17);
    var mast: f32 = ridge(saw(p.z+lineZ()+0.732*(x+1.654)-4.1,12.0)-6.0,0.116);
    return 1.0-0.87*sat(smoothstep(0.591,0.841,sun+leaf*0.273)+bole+mast);
}

// The fallen needles lie at different angles on the ballast and sleepers.
fn litter(base: vec3f, x: f32, z: f32, d: f32) -> vec3f {
    if (d>15.0 || abs(x)>1.81) { return base; }
    var cover: f32 = periodic(vec2f(1.83*x,z),41.0);
    if (cover < 0.32) { return base; }
    var grid: vec2f = vec2f(17.0*x,16.0*z);
    var cell: vec2f = vec2f(floor(grid.x),saw(floor(grid.y),768.0));
    var p: vec2f = fract(grid)-vec2f(0.5);
    var id: f32 = hashCell(vec2i(cell));
    var a: vec2f = turn(p,16.41*id);
    var b: vec2f = turn(p+vec2f(0.091,-0.042),29.1*id);
    var gap: f32 = min(max(abs(a.x)-0.023,abs(a.y)-0.31),max(abs(b.x)-0.033,abs(b.y)-0.36));
    var aa: f32 = clamp(9.1*d/min(uniforms.resolution.y,1.26*uniforms.resolution.x),0.018,0.331);
    var coverTip: f32 = 1.0-smoothstep(-aa,aa,gap);
    var seeds: f32 = smoothstep(0.39,0.78,cover+0.24*id);
    return mix(base,vec3f(1.19,0.51,0.027)*(0.39+0.71*id),uniforms.gold*seeds*coverTip*(1.0-smoothstep(5.0,15.0,d)));
}

fn gravel(p: vec3f, rd: vec3f, dist: f32) -> vec3f {
    var x: f32 = p.x-curveX(p.z);
    var z: f32 = p.z+lineZ();
    var cell: vec4f = slopeData(x,p.z);
    var h: f32 = 0.033+0.0013*dist;
    var dx: f32 = slopeData(x+h,p.z).x-slopeData(x-h,p.z).x;
    var dz: f32 = slopeData(x,p.z+h).x-slopeData(x,p.z-h).x;
    var n: vec3f = normalize(vec3f(-dx,h*2.0,-dz));
    var grit: f32 = periodic(vec2f(x*25.13+2.9*p.y,z),1311.0);
    var shard: f32 = periodic(vec2f(x*63.3-23.79*p.y,z),2719.0);
    var line: f32 = periodic(vec2f(12.1*x-32.0*p.y,z),531.0);
    var silt: f32 = 0.38*cell.y+0.58*cell.w+0.63*grit;
    var sun: f32 = sunlight(p);
    var key: f32 = sat(dot(n,sunward())+0.33*shard);
    var gloss: f32 = pow(sat(dot(reflect(rd,n),sunward())),9.0);
    var mineral: vec3f = mix(vec3f(0.059,0.036,0.029),vec3f(0.649,0.545,0.498),sat(silt-0.192));
    var dry: f32 = smoothstep(0.49,0.717,cell.z+grit*0.211);
    var edge: f32 = smoothstep(1.07,2.61,abs(x));
    mineral = mix(mineral,vec3f(0.654,0.314,0.042)*(0.3+line),dry*edge*0.43);
    mineral *= 0.338+0.64*line+0.68*shard;
    var fall: f32 = smoothstep(0.721,0.919,grit+shard*0.2);
    mineral = mix(mineral,vec3f(1.163,0.474,0.038),fall*uniforms.gold*0.79);
    var steel: f32 = abs(abs(x-0.129)-0.738);
    var timber: f32 = abs(saw(z+0.32,0.60)-0.3);
    sun *= 1.0-0.86*max(ridge(steel,0.157),ridge(x-0.09,0.108));
    mineral *= 1.0-0.793*(1.0-smoothstep(0.087,0.209,timber))*(1.0-smoothstep(1.017,1.16,abs(x)));
    if (x > 1.12) {
        // Oblique bedding planes intersect the cut. Shadow the undercut
        // and break the upper faces with a fine silvery mica grain.
        // Blocks split along the rake and across a second joint set.
        // Project the smaller seams across the escarpment and its ledges.
        var rake: f32 = x*0.98+z*0.25+0.34*cell.y+0.096*cell.z;
        var rift: f32 = -x*0.41+z*0.625+0.31*cell.y+0.041*cell.w;
        var tilt: f32 = 1.71*p.y-0.93*x+0.375*z+0.23*cell.y+0.037*grit;
        var fissure: f32 = abs(fract(tilt+0.083*cell.w)-0.5);
        var crack: f32 = min(abs(fract(rake+0.024*grit+0.41)-0.5),abs(fract(rift+0.034*line)-0.5));
        var joint: f32 = smoothstep(0.004,0.062,crack)*smoothstep(0.0,0.069,fissure);
        var layer: f32 = periodic(vec2f(9.3*p.y-4.21*x,z+0.11*p.y),297.0);
        var speck: f32 = periodic(vec2f(67.37*p.y-30.71*x,z+0.17*p.y),2513.0);
        var grain: f32 = periodic(vec2f(117.39*x+81.3*p.y,z+0.37*x),5324.0);
        var jointLight: f32 = ridge(crack-0.067,0.013)*(0.19+layer);
        var face: f32 = sat(0.17+0.61*cell.y+0.47*layer-0.21*cell.w);
        var shardLight: f32 = smoothstep(0.31,0.73,0.61*cell.z+0.48*fract(tilt));
        var mica: f32 = pow(sat(0.67*grain+0.55*line),12.0);
        var rock: vec3f = mix(vec3f(0.091,0.099,0.117),vec3f(0.73,0.68,0.61),sq(face));
        rock *= (0.251+0.47*speck+0.69*grain)*(0.16+0.94*joint)*(0.48+0.84*shardLight);
        rock += vec3f(0.21,0.19,0.159)*jointLight+vec3f(0.31,0.27,0.21)*mica*grit;
        var mat: f32 = smoothstep(0.49,0.91,cell.z+0.14*grit)*smoothstep(0.04,0.81,n.y);
        rock = mix(rock,vec3f(0.61,0.264,0.039)*sq(layer+0.31*line),mat);
        mineral = mix(mineral,rock,smoothstep(1.17,1.99,x));
        var ledge: f32 = slopeData(x-0.271,p.z+0.249).x;
        var bank: f32 = slopeData(x-0.72,p.z+0.67).x;
        sun *= mix(1.0,0.13+0.87*smoothstep(-0.071,0.067,min(p.y+0.097-ledge,p.y+0.263-bank)),smoothstep(1.41,2.41,x));
    }
    if (abs(x) < 1.99 && dist < 16.1) {
        // Nearest two centres give a broken stone face with a recessed
        // joint. Wrap the lattice at the same spacing as the ballast.
        var pts: vec2f = vec2f(x*22.93,z*23.0);
        var anchor: vec2f = floor(pts);
        var rel: vec2f = fract(pts);
        var a: f32 = 4.0;
        var b: f32 = 4.0;
        var axis: vec2f = vec2f(0.0);
        var graniteMix: f32 = 0.0;
        for (var j: i32 = 0; j < 9; j++) {
            var cellId: vec2f = vec2f(f32(j%3),f32(j/3))-vec2f(1.0);
            var tile: vec2f = anchor+cellId;
            tile = vec2f(tile.x,saw(tile.y,1104.0));
            var m: f32 = hashCell(vec2i(tile));
            var grain: vec2f = vec2f(m,hashCell(vec2i(tile+vec2f(2437.0,17.0))));
            var dr: vec2f = rel-cellId-vec2f(0.166)-grain*0.668;
            var r2: f32 = dot(dr,dr);
            if (r2 < a) {
                b = a;
                a = r2;
                axis = dr;
                graniteMix = m;
            } else {
                b = min(b,r2);
            }
        }
        var face: f32 = sat(0.51+0.384*shard+dot(axis,vec2f(-0.97,0.59)));
        var gap: f32 = smoothstep(0.0,0.225,b-a);
        var pebble: vec3f = mix(vec3f(0.081,0.076,0.061),vec3f(0.629,0.543,0.491),sq(graniteMix));
        pebble *= (0.16+0.93*gap)*(0.173+1.12*face);
        pebble += vec3f(1.29,0.583,0.061)*sq(face)*smoothstep(0.678,0.928,shard+0.24*graniteMix)*uniforms.gold;
        mineral = mix(mineral,pebble,0.698*(1.0-smoothstep(4.71,16.1,dist))*(1.0-smoothstep(1.23,1.99,abs(x))));
    }
    mineral = litter(mineral,x,z,dist);
    var diffuse: vec3f = vec3f(0.163,0.198,0.261)+vec3f(2.31,1.743,1.294)*sun*key;
    var color: vec3f = mineral*diffuse+vec3f(0.46,0.301,0.21)*gloss*grit*sun;
    return mix(color,vec3f(0.29,0.42,0.587),smoothstep(8.0,78.0,dist)*0.72);
}

// Rail, rail head, rack, fastenings and ties each have their own depth.
// Fade tooth and sleeper contrast before the gaps go subpixel.
fn trackSurface(eye: vec3f, ray: vec3f, below: vec4f) -> vec4f {
    if (ray.y >= -0.012) { return below; }
    var hit: vec4f = below;
    for (var k: i32 = 0; k < 5; k++) {
        var h: f32 = 0.197;
        if (k == 1) { h = 0.151; }
        if (k == 2) { h = 0.107; }
        if (k == 3) { h = 0.081; }
        if (k == 4) { h = 0.057; }
        var d: f32 = (h-eye.y)/ray.y;
        if (d >= hit.a || d > 72.0) { break; }
        var p: vec3f = eye+d*ray;
        var x: f32 = p.x-curveX(p.z);
        if (abs(x) > 1.16) { continue; }
        var z: f32 = p.z+lineZ();
        var side: f32 = abs(x)-0.738;
        var gauge: f32 = abs(side);
        var u: f32 = abs(saw(z+0.3,0.60)-0.3);
        var teeth: f32 = saw(z,0.125);
        var albedo: vec3f = vec3f(0.0);
        var spec: f32 = 0.0;
        if (k == 0 && gauge < 0.041) {
            var bevel: f32 = 1.0-smoothstep(0.029,0.041,gauge);
            albedo = mix(vec3f(0.103,0.048,0.024),vec3f(0.201,0.193,0.171),bevel);
            spec = 0.041+0.61*ridge(side-0.029,0.004)+0.29*ridge(side+0.023,0.009);
        } else if (k == 1 && abs(x) < 0.054) {
            // Intersect the near vertical face of the next tooth when the
            // ray passes through a gap. Distance to that face is in rail space.
            var recess: f32 = smoothstep(0.042,0.057,teeth);
            var advance: f32 = recess*(0.125-teeth)/max(0.00001,abs(ray.z));
            var travelD: f32 = min(advance,-0.035/ray.y);
            d += travelD;
            p = eye+d*ray;
            var wearMask: f32 = 1.0-smoothstep(5.0,18.0,d);
            var lip: f32 = ridge(teeth-0.007,0.005);
            var front: f32 = 1.0-smoothstep(0.0,0.021,-ray.y*travelD);
            var top: f32 = mix(0.48,1.0-recess,wearMask);
            albedo = vec3f(0.024,0.016,0.013)+vec3f(0.211,0.153,0.115)*top;
            albedo *= 0.59+0.41*front;
            spec = (0.084*top+0.238*lip*wearMask+0.091*ridge(abs(x)-0.049,0.004))*front;
        } else if (k == 2 && gauge < 0.152 && u < 0.072) {
            var r: f32 = length(vec2f(gauge-0.104,u));
            var nut: f32 = 1.0-smoothstep(0.019,0.024,r);
            albedo = vec3f(0.042,0.025,0.014)*(0.81+nut+0.39*ridge(r-0.037,0.004));
            spec = 0.237*ridge(r-0.021,0.003)+0.172*nut+0.059*ridge(u-0.066,0.004);
        } else if (k == 3 && (gauge < 0.068 || abs(x) < 0.068)) {
            albedo = vec3f(0.032,0.017,0.011);
            spec = 0.039*ridge(gauge-0.061,0.005);
        } else if (k == 4 && u < 0.108 && abs(x) < 1.084) {
            var fiber: f32 = periodic(vec2f(x*5.2,z),2381.0);
            var split: f32 = periodic(vec2f(x*1.9,z),5143.0);
            albedo = mix(vec3f(0.106,0.051,0.029),vec3f(0.443,0.328,0.251),fiber*split);
            albedo *= (0.231+0.77*smoothstep(0.0,0.031,0.109-u))*(0.218+smoothstep(0.031,0.145,gauge));
            albedo = litter(albedo,x,z,d);
            albedo = mix(albedo,below.rgb,0.72*smoothstep(13.0,45.0,d));
        } else { continue; }
        var sun: f32 = sunlight(p);
        var wear: f32 = periodic(vec2f(x*39.0,z),79.0);
        var speck: f32 = periodic(vec2f(59.12*x,z),2124.0);
        albedo *= 0.39+0.537*wear+0.586*speck;
        spec *= 0.637+0.56*speck;
        if (k == 0) {
            var grazing: f32 = ridge(d-6.33-1.87*sin(2.0*clockPhase()+(2.0*step(0.0,x)-1.0)),0.684);
            spec += grazing*(0.274+0.457*speck);
        }
        var lit: vec3f = albedo*(vec3f(0.214,0.26,0.343)+vec3f(1.881,1.32,0.688)*sun);
        lit += spec*vec3f(1.047,0.985,0.929)*(0.43+sun)*(0.676+wear);
        hit = vec4f(mix(lit,vec3f(0.27,0.389,0.57),smoothstep(14.0,69.0,d)*0.86),d);
        break;
    }
    return hit;
}

// Clip a straight ray against a curved strip in rail coordinates.
// Between the two sides of its apex x(t) is monotone. Once it has
// entered a strip, the next signed periodic face is the only candidate
// needed on that interval, even for a ray parallel to a sleeper.
fn railStrip(best: vec4f, eye: vec3f, ray: vec3f, parabola: vec3f, section: vec4f, repeatZ: vec3f, key: f32) -> vec4f {
    var first: f32 = (section.w-eye.y)/ray.y;
    var last: f32 = min((section.z-eye.y)/ray.y,best.x);
    if (first>=last) { return best; }
    var bend: f32 = parabola.z;
    var apex: f32 = clamp(0.5*parabola.y/max(0.00000001,bend),first,last);
    var offset: f32 = parabola.x-section.x;
    for (var branch: i32 = 0; branch<2; branch++) {
        var a: f32 = first;
        var b: f32 = apex;
        if (branch==1) { a = apex; b = last; }
        if (b<=a) { continue; }
        var x0: f32 = offset+a*(parabola.y-bend*a);
        var x1: f32 = offset+b*(parabola.y-bend*b);
        if (min(x0,x1)>section.y || max(x0,x1)< -section.y) { continue; }
        var d: f32 = a;
        var face: f32 = 0.0;
        if (abs(x0)>section.y) {
            var delta: f32 = clamp(x0,-section.y,section.y)-x0;
            var speed: f32 = parabola.y-2.0*bend*a;
            var disc: f32 = max(0.0,speed*speed-4.0*bend*delta);
            var divisor: f32 = speed+sign(delta)*sqrt(disc);
            if (abs(divisor)<0.00000001) { continue; }
            d += 2.0*delta/divisor;
            face = sign(x0);
        }
        if (repeatZ.x>0.0) {
            var z: f32 = eye.z+ray.z*d+lineZ();
            var u: f32 = saw(z-repeatZ.y+0.5*repeatZ.x,repeatZ.x)-0.5*repeatZ.x;
            if (abs(u)>repeatZ.z) {
                if (abs(ray.z)<0.00000001) { continue; }
                var gap: f32 = saw(-sign(ray.z)*u-repeatZ.z,repeatZ.x);
                d += gap/abs(ray.z);
                face = -2.0*sign(ray.z);
            }
        }
        if (d>b || d>=best.x || d<first) { continue; }
        if (abs(offset+d*(parabola.y-bend*d))>section.y+0.000007) { continue; }
        return vec4f(d,key,face,section.w);
    }
    return best;
}

fn solidTrack(eye: vec3f, ray: vec3f, below: vec4f) -> vec4f {
    if (ray.y>=-0.000001) { return below; }
    var endD: f32 = min(72.0,below.a);
    if ((0.197-eye.y)/ray.y>=endD) { return below; }
    var parabola: vec3f = vec3f(eye.x-curveX(eye.z),ray.x-2.0*curveX(1.0)*eye.z*ray.z,curveX(ray.z));
    var best: vec4f = vec4f(endD,-1.0,0.0,0.0);
    var continuous: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<2; i++) {
        var baseX: f32 = (2.0*f32(i)-1.0)*0.738;
        best = railStrip(best,eye,ray,parabola,vec4f(baseX,0.041,0.148,0.197),continuous,0.0);
        best = railStrip(best,eye,ray,parabola,vec4f(baseX,0.015,0.081,0.148),continuous,5.0);
        best = railStrip(best,eye,ray,parabola,vec4f(baseX,0.068,0.057,0.081),continuous,3.0);
        best = railStrip(best,eye,ray,parabola,vec4f(baseX,0.152,0.057,0.107),vec3f(0.6,0.0,0.072),2.0);
    }
    best = railStrip(best,eye,ray,parabola,vec4f(0.0,0.054,0.116,0.151),vec3f(0.125,0.02475,0.02475),1.0);
    best = railStrip(best,eye,ray,parabola,vec4f(0.0,0.054,0.081,0.116),continuous,6.0);
    best = railStrip(best,eye,ray,parabola,vec4f(0.0,0.068,0.057,0.081),continuous,3.0);
    best = railStrip(best,eye,ray,parabola,vec4f(0.0,1.084,-0.061,0.057),vec3f(0.60,0.0,0.108),4.0);
    if (best.y<0.0) { return below; }
    var d: f32 = best.x;
    var k: i32 = i32(best.y);
    var p: vec3f = eye+ray*d;
    var x: f32 = p.x-curveX(p.z);
    var z: f32 = p.z+lineZ();
    var side: f32 = abs(x)-0.738;
    var gauge: f32 = abs(side);
    var u: f32 = abs(saw(z+0.3,0.60)-0.3);
    var drop: f32 = max(0.0,best.w-p.y);
    var edge: f32 = 1.0-smoothstep(0.0,0.009,drop);
    var n: vec3f = vec3f(0.0,1.0,0.0);
    if (abs(best.z)==1.0) { n = normalize(vec3f(1.0,0.0,-2.0*curveX(1.0)*p.z))*best.z; }
    if (abs(best.z)==2.0) { n = vec3f(0.0,0.0,0.5*best.z); }
    var albedo: vec3f = vec3f(0.032,0.017,0.011);
    var spec: f32 = 0.0;
    if (k==0) {
        var bevel: f32 = 1.0-smoothstep(0.029,0.041,gauge);
        albedo = mix(vec3f(0.103,0.048,0.024),vec3f(0.201,0.193,0.171),bevel);
        spec = 0.041+0.61*ridge(side-0.029,0.004)+0.29*ridge(side+0.023,0.009);
        var grazing: f32 = ridge(d-6.33-1.87*sin(2.0*clockPhase()+(2.0*step(0.0,x)-1.0)),0.684);
        spec += grazing*(0.274+0.457*periodic(vec2f(59.12*x,z),2124.0));
    } else if (k==1 || k==6) {
        var wearMask: f32 = 1.0-smoothstep(5.0,18.0,d);
        var tooth: f32 = abs(saw(z+0.03775,0.125)-0.0625);
        var lip: f32 = ridge(tooth-0.01775,0.005);
        var top: f32 = mix(0.48,edge*step(f32(k),1.0),wearMask);
        albedo = vec3f(0.024,0.016,0.013)+vec3f(0.211,0.153,0.115)*top;
        spec = 0.084*top+0.238*lip*wearMask+0.091*ridge(abs(x)-0.049,0.004);
    } else if (k==2) {
        var r: f32 = length(vec2f(gauge-0.104,u));
        var nut: f32 = 1.0-smoothstep(0.019,0.024,r);
        albedo = vec3f(0.042,0.025,0.014)*(0.81+nut+0.39*ridge(r-0.037,0.004));
        spec = 0.237*ridge(r-0.021,0.003)+0.172*nut+0.059*ridge(u-0.066,0.004);
    } else if (k==4) {
        var fiber: f32 = periodic(vec2f(x*5.2,z+0.51*drop),2381.0);
        var split: f32 = periodic(vec2f(x*1.9,z+0.29*drop),5143.0);
        albedo = mix(vec3f(0.106,0.051,0.029),vec3f(0.443,0.328,0.251),fiber*split);
        albedo *= (0.231+0.77*smoothstep(0.0,0.031,0.109-u))*(0.218+smoothstep(0.031,0.145,gauge));
        if (best.z==0.0) { albedo = litter(albedo,x,z,d); }
        albedo = mix(albedo,below.rgb,0.72*smoothstep(13.0,45.0,d));
    } else {
        spec = 0.039*ridge(gauge-0.061,0.005);
        if (k==5) {
            albedo += vec3f(0.041,0.018,0.009)*(0.33+0.67*ridge(p.y-0.113,0.026));
            spec += 0.028*ridge(p.y-0.087,0.007);
        }
    }
    var sun: f32 = sunlight(p);
    var wear: f32 = periodic(vec2f(x*39.0+drop*9.0,z),79.0);
    var speck: f32 = periodic(vec2f(59.12*x+drop*39.0,z),2124.0);
    if (best.z!=0.0) {
        var gap: f32 = p.y-slopeData(x,p.z).x;
        albedo *= (0.52+0.48*smoothstep(0.0,0.053,gap))*(0.72+0.28*edge);
        sun *= 0.29+0.71*sat(dot(n,sunward())+0.13);
        spec *= 0.12+0.88*edge;
    }
    albedo *= 0.39+0.537*wear+0.586*speck;
    spec *= 0.637+0.56*speck;
    var lit: vec3f = albedo*(vec3f(0.214,0.26,0.343)+vec3f(1.881,1.32,0.688)*sun);
    lit += spec*vec3f(1.047,0.985,0.929)*(0.43+sun)*(0.676+wear);
    var color: vec3f = mix(lit,vec3f(0.27,0.389,0.57),smoothstep(14.0,69.0,d)*0.86);
    return vec4f(mix(color,below.rgb,smoothstep(46.0,69.0,d)),d);
}

fn track(eye: vec3f, ray: vec3f, below: vec4f) -> vec4f {
    var motion: f32 = saffronView();
    var surface: vec4f = vec4f(0.0);
    if (motion<1.0) { surface = trackSurface(eye,ray,below); }
    if (motion<=0.0) { return surface; }
    var spatial: vec4f = solidTrack(eye,ray,below);
    if (motion>=1.0) { return spatial; }
    return mix(surface,spatial,motion);
}

fn outline(q: vec2f, b: vec2f) -> f32 {
    var s: vec2f = abs(q)-b;
    return length(max(s,vec2f(0.0)))+min(0.0,max(s.x,s.y));
}

// The stem, insulators and cast trim turn around the vertical axis.
// The openwork support is framed on the tangent plane of the mast.
fn mastDistance(p: vec3f, breadth: f32) -> f32 {
    var q: vec2f = p.xy;
    var deep: f32 = abs(p.z);
    var radial: f32 = length(p.xz);
    var width: f32 = 0.053+0.041*sat(1.0-p.y/4.91);
    var stem: f32 = max(radial-width,abs(p.y-2.557)-2.25);
    var ring: f32 = min(abs(p.y-4.547),min(abs(p.y-0.641),abs(p.y-3.584)));
    var collar: f32 = max(radial-width-0.044,ring-0.043);
    var dome: f32 = length(vec2f(radial,p.y-4.825))-0.082;
    var e: f32 = max(min(stem,min(dome,collar)),deep-0.14*breadth);
    var plinth: f32 = max(max(abs(q.x)-0.226,deep-0.226*breadth),abs(q.y+0.145)-0.527);
    e = min(e,plinth);
    if (q.y<3.3) { return min(e,3.5-q.y); }
    var horiz: f32 = max(outline(q-vec2f(0.814,4.38),vec2f(0.941,0.033)),deep-0.037*breadth);
    e = min(e,horiz);
    var hoop: f32 = abs(length(q-vec2f(0.88,3.5))-0.837)-0.019;
    hoop = min(hoop,abs(length(q-vec2f(0.216,4.148))-0.133)-0.012);
    hoop = min(hoop,abs(length(q-vec2f(0.121,3.898))-0.058)-0.008);
    hoop = max(hoop,max(max(-q.x,q.x-0.883),max(3.50-q.y,q.y-4.38)));
    e = min(e,max(hoop,deep-0.019*breadth));
    var c: f32 = min(abs(q.x-0.216),abs(q.x-0.907));
    var glass: f32 = max(length(vec2f(c,p.z))-0.038-0.016*cos(74.0*q.y),abs(q.y-4.393)-0.114);
    e = min(e,max(glass*0.636,deep-0.055*breadth));
    var endRod: f32 = outline(q-vec2f(1.712,4.247),vec2f(0.022,0.151));
    var tie: f32 = max(abs(q.y-4.291+0.115*q.x)-0.012,max(0.204-q.x,q.x-1.712));
    e = min(e,max(min(endRod,tie*0.99),deep-0.022*breadth));
    return e;
}

fn mastHit(eye: vec3f, ray: vec3f, invRay: vec3f, limit: f32, breadth: f32) -> f32 {
    var mid: vec3f = (vec3f(0.76,2.12,0.0)-eye)*invRay;
    var halfRun: vec3f = abs(invRay)*vec3f(0.99,2.8,0.228*breadth);
    var lo: vec3f = mid-halfRun;
    var hi: vec3f = mid+halfRun;
    var d: f32 = max(0.002,max(lo.x,max(lo.y,lo.z)));
    var stop: f32 = min(limit,min(hi.x,min(hi.y,hi.z)));
    if (d>=stop) { return 1000.0; }
    for (var j: i32 = 0; j<52; j++) {
        var p: vec3f = eye+ray*d;
        var gap: f32 = mastDistance(p,breadth);
        if (gap<0.00029+0.000019*d) { return d; }
        d += gap*0.976;
        if (d>=stop) { break; }
    }
    return 1000.0;
}

fn linePass(eye: vec3f, ray: vec3f, bg: vec4f, motion: f32) -> vec4f {
    var hit: vec4f = bg;
    var oz: f32 = lineZ()-10.1;
    var stepZ: f32 = 12.0;
    var z0: f32 = -saw(oz,stepZ);
    var invRay: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    if (abs(ray.z)<0.00001 && motion<=0.0) { return hit; }
    if (ray.z<0.0) { stepZ = -stepZ; z0 += 12.0; }
    for (var k: i32 = 0; k < 8; k++) {
        if (k==0 && motion<=0.0) { continue; }
        var z: f32 = z0+f32(k)*stepZ;
        var x0: f32 = curveX(z)-1.712;
        var d: f32 = 0.0;
        if (motion>0.0) {
            var axial: f32 = z*(2.0*step(0.0,ray.z)-1.0);
            if (axial-0.23>abs(ray.z)*min(hit.a,74.0)) { break; }
            if (axial< -0.23) { continue; }
            var origin: vec3f = eye-vec3f(x0,0.0,z);
            d = mastHit(origin,ray,invRay,min(hit.a,74.0),motion);
            if (d>=min(hit.a,74.0)) { continue; }
        } else {
            d = z/ray.z;
            if (d > hit.a+0.49 || d > 74.0) { break; }
        }
        var q: vec2f = eye.xy+ray.xy*d-vec2f(x0,0.0);
        var width: f32 = 0.053+0.041*sat(1.0-q.y/4.91);
        if (q.x < -0.381 || q.x > 1.961 || q.y < -0.78 || q.y > 5.01) { continue; }
        var brass: bool = false;
        var lens: bool = false;
        var rock: bool = false;
        var e: f32 = max(abs(q.x)-width,abs(q.y-2.557)-2.25);
        var horiz: f32 = outline(q-vec2f(0.814,4.38),vec2f(0.941,0.033));
        e = min(e,horiz);
        var dome: f32 = length(q-vec2f(0.0,4.825))-0.082;
        e = min(e,dome);
        if (dome < 0.0) { brass = true; }
        var ring: f32 = min(abs(q.y-4.547),min(abs(q.y-0.641),abs(q.y-3.584)));
        var collar: f32 = max(abs(q.x)-width-0.044,ring-0.043);
        e = min(e,collar);
        if (collar < 0.0) { brass = true; }
        var plinth: f32 = outline(q-vec2f(0.0,-0.145),vec2f(0.226,0.527));
        e = min(e,plinth);
        if (plinth <= 0.0) { rock = true; }
        if (q.y > 3.50) {
            if (q.x > 0.0 && q.x < 0.883 && q.y < 4.38) {
                var hoop: f32 = abs(length(q-vec2f(0.88,3.5))-0.837)-0.019;
                e = min(e,hoop);
                e = min(e,abs(length(q-vec2f(0.216,4.148))-0.133)-0.012);
                e = min(e,abs(length(q-vec2f(0.121,3.898))-0.058)-0.008);
            }
            var c: f32 = min(abs(q.x-0.216),abs(q.x-0.907));
            var glass: f32 = max(c-0.038-0.016*cos(74.0*q.y),abs(q.y-4.393)-0.114);
            if (glass < 0.0) { lens = true; }
            e = min(e,glass);
            e = min(e,outline(q-vec2f(1.712,4.247),vec2f(0.022,0.151)));
            if (q.x > 0.204 && q.x < 1.712) {
                e = min(e,abs(q.y-4.291+0.115*q.x)-0.012);
            }
        }
        if ((e < 0.0 || motion>0.0) && d < hit.a) {
            var glint: f32 = ridge(q.x+0.031,0.017);
            var sheen: f32 = 0.014+0.049*ridge(q.y-4.407,0.01)+0.57*glint+0.063*ridge(q.x-0.045,0.021);
            var iron: vec3f = vec3f(0.034,0.024,0.027)+vec3f(0.671,0.482,0.367)*max(0.0,sheen);
            iron += vec3f(0.247,0.214,0.183)*ridge(e,0.007);
            if (brass) { iron = iron*2.68+vec3f(0.163,0.073,0.01); }
            if (rock) {
                var granite: f32 = fbm(q*14.11)+0.34*noise2(q*131.47);
                iron = vec3f(0.318,0.263,0.218)*sq(granite)*(0.531+1.84*ridge(q.x+0.166,0.036));
                iron += vec3f(0.698,0.428,0.171)*ridge(q.y-0.369,0.01);
            }
            if (lens) { iron = vec3f(0.16,0.837,0.626)*(0.696+0.64*sin(q.y*87.0)); }
            if (motion>0.0) {
                var offset: f32 = eye.z+ray.z*d-z;
                var around: f32 = length(vec2f(q.x,offset));
                var sideLight: f32 = sat((-q.x-0.19*offset)/max(0.001,around));
                if (rock || q.y<0.383) {
                    var grainPoint: vec2f = vec2f(q.x+offset*0.63,q.y+0.21*offset);
                    var fleck: f32 = fbm(grainPoint*14.11)+0.34*noise2(grainPoint*131.47);
                    var stone: vec3f = vec3f(0.318,0.263,0.218)*sq(fleck)*(0.531+0.54*sideLight);
                    stone += vec3f(0.698,0.428,0.171)*ridge(q.y-0.369,0.01);
                    iron = mix(iron,stone,motion*smoothstep(0.09,0.225,abs(offset)));
                } else if (!lens) {
                    iron *= 1.0+motion*(0.52*sideLight-0.16)*smoothstep(0.007,0.044,abs(offset));
                }
            }
            var fog: f32 = smoothstep(6.0,86.0,d);
            hit = vec4f(mix(iron,vec3f(0.308,0.402,0.566),fog),d);
        }
    }
    if (motion>0.0) {
        if (max(eye.y,eye.y+ray.y*min(hit.a,69.0))<3.6 || min(eye.y,eye.y+ray.y*min(hit.a,69.0))>4.9) { return hit; }
        var footprint: f32 = rigFov()/max(100.0,min(uniforms.resolution.y,uniforms.resolution.x*1.26));
        // Orthogonal projection keeps the catenary finite even straight
        // across the line. Split at the turn of a nearly end-on span.
        for (var k: i32 = -1; k<7; k++) {
            var a: f32 = z0+f32(k)*stepZ;
            if (k<0 && abs(a+stepZ)>0.51) { continue; }
            if (abs(a)>69.0 || a*sign(stepZ)>hit.a*abs(ray.z)+0.51) { break; }
            var startPoint: vec3f = vec3f(curveX(a),4.09,a)-eye;
            var chord: vec3f = vec3f(curveX(a+stepZ)-curveX(a),0.0,stepZ);
            var line: vec3f = chord-ray*dot(chord,ray);
            var origin: vec3f = startPoint-ray*dot(startPoint,ray);
            var u0: f32 = sat(-dot(origin,line)/max(0.000001,dot(line,line)));
            if (length(origin+u0*line)>0.86) { continue; }
            var lift: vec3f = vec3f(0.0,1.0,0.0)-ray*ray.y;
            for (var i: i32 = 0; i<2; i++) {
                var level: f32 = 0.29*f32(i);
                var sag: f32 = 0.06+0.56*f32(i);
                var start: vec3f = origin+level*lift;
                var best: f32 = 10.0;
                var dist: f32 = 0.0;
                for (var m: i32 = 0; m<3; m++) {
                    var u: f32 = sat(-dot(start,line)/max(0.000001,dot(line,line)));
                    if (m>0) {
                        if (dot(line,line)>4.0*sag*sag) { break; }
                        u = f32(m-1);
                    }
                    for (var j: i32 = 0; j<5; j++) {
                        var tangent: vec3f = line+sag*(2.0*u-1.0)*lift;
                        var offset: vec3f = start+u*line-(sag*u*(1.0-u))*lift;
                        u = sat(u-dot(tangent,offset)/max(0.0000001,dot(tangent,tangent)));
                    }
                    var rise: f32 = level-sag*u*(1.0-u);
                    var d: f32 = dot(startPoint+u*chord,ray)+rise*ray.y;
                    var gap: f32 = length(origin+u*line+rise*lift);
                    if (d>0.015 && d<min(hit.a,68.0) && gap<best) {
                        best = gap;
                        dist = d;
                    }
                }
                if (dist<=0.0) { continue; }
                var px: f32 = max(0.0001,0.67*footprint*dist);
                var mask: f32 = (1.0-smoothstep(0.011-px,0.011+px,best))*min(1.0,0.023/px);
                if (mask>0.0) {
                    var tint: vec3f = mix(vec3f(0.035,0.025,0.017),vec3f(0.42,0.54,0.761),smoothstep(12.0,67.0,dist));
                    hit = vec4f(mix(hit.rgb,tint,mask),dist);
                }
            }
        }
    }
    if (motion>=1.0 || abs(ray.z)<0.00001) { return hit; }
    if (ray.y > 0.028 || (rigChanged() && eye.y>3.7)) {
        // Find the nearest point on each sagging wire in the plane
        // transverse to the view. A height solve alone misses nearly
        // tangent rays when the far wire crosses the horizon.
        var slope: vec2f = ray.xy/ray.z;
        var footprint: f32 = 1.0/max(100.0,min(uniforms.resolution.y,uniforms.resolution.x*1.26));
        for (var k: i32 = 0; k < 7; k++) {
            var a: f32 = z0+f32(k)*stepZ;
            if (abs(a) > 68.0 || a*(2.0*step(0.0,ray.z)-1.0) > hit.a*abs(ray.z)) { break; }
            var origin: vec2f = vec2f(curveX(a),4.09)-eye.xy-slope*a;
            var delta: vec2f = vec2f(curveX(a+stepZ)-curveX(a),0.0)-slope*stepZ;
            if (max(origin.y,origin.y+delta.y)< -0.42 || min(origin.y,origin.y+delta.y)>0.35) { continue; }
            if (abs(origin.x) > abs(delta.x)+0.38) { continue; }
            for (var i: i32 = 0; i < 2; i++) {
                var start: vec2f = origin+vec2f(0.0,0.29*f32(i));
                var sag: f32 = 0.06+0.56*f32(i);
                var u: f32 = sat(-dot(start,delta)/max(0.0001,dot(delta,delta)));
                for (var j: i32 = 0; j < 3; j++) {
                    var tangent: vec2f = delta+vec2f(0.0,sag*(2.0*u-1.0));
                    var offset: vec2f = start+u*delta-vec2f(0.0,sag*u*(1.0-u));
                    u = sat(u-dot(tangent,offset)/max(0.0001,dot(tangent,tangent)));
                }
                var d: f32 = (a+u*stepZ)/ray.z;
                if (d <= 0.1 || d > 68.0 || d > hit.a) { continue; }
                var gap: f32 = length(start+u*delta-vec2f(0.0,sag*u*(1.0-u)));
                var px: f32 = 0.67*footprint*d;
                var mask: f32 = 1.0-smoothstep(0.011-px,0.011+px,gap);
                if (mask > 0.0) {
                    var tint: vec3f = mix(vec3f(0.035,0.025,0.017),vec3f(0.42,0.54,0.761),smoothstep(12.0,67.0,d));
                    hit = vec4f(mix(hit.rgb,tint,mask),d);
                }
            }
        }
    }
    return hit;
}

// The ironwork has a finite cross-section even at small view angles.
// Preserve the authored thin lines as the camera approaches its home.
fn powerline(eye: vec3f, ray: vec3f, bg: vec4f) -> vec4f {
    var amount: f32 = saffronView();
    var line: vec4f = bg;
    for (var lp: i32 = 0; lp < 2; lp++) {
        var run: bool = select(amount > 0.0, amount < 1.0, lp == 0);
        if (run) {
            var passCol: vec4f = linePass(eye,ray,bg,f32(lp));
            line = select(mix(line,passCol,amount), passCol, lp == 0);
        }
    }
    return line;
}

fn verge(eye: vec3f, ray: vec3f, bg: vec4f, t: f32) -> vec4f {
    var motion: f32 = saffronView();
    var clipped: bool = ray.y>0.21 || (ray.x<0.0 && ray.y>0.0);
    if (clipped && motion<=0.0) { return bg; }
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var bend: f32 = curveX(ray.z);
    var dist: f32 = bg.a;
    var color: vec3f = bg.rgb;
    // On a bend the ray can enter the same bank again. Composite the
    // descending and ascending portions of the parabola back to front.
    for (var k: i32 = 0; k<36; k++) {
        var f: f32 = f32(8-k);
        var farRoot: bool = k<18;
        if (motion>0.0) {
            var slot: i32 = k%18;
            if (!farRoot) { slot = 17-slot; }
            f = abs(f32(slot)-8.5)-0.5;
            side = 2.0*step(9.0,f32(slot))-1.0;
        } else if (k>=9) { break; }
        var x: f32 = side*(1.191+0.079*f+0.017*f*f);
        var dx: f32 = x-eye.x;
        var disc: f32 = ray.x*ray.x-4.0*bend*dx;
        if (disc < 0.0) { continue; }
        var d: f32 = 2.0*abs(dx)/max(0.0001,abs(ray.x)+sqrt(disc));
        if (motion>0.0) {
            var r: f32 = sqrt(disc);
            if (farRoot) {
                if (ray.x<0.0) { d = 2.0*dx/(ray.x-r); }
                else if (bend>1e-10) { d = (ray.x+r)/(2.0*bend); }
                else { continue; }
            } else {
                if (ray.x>0.0) { d = 2.0*dx/(ray.x+r); }
                else { continue; }
            }
            if (d<=0.001 || d>16.0) { continue; }
        }
        if (d > bg.a || d>16.0) { continue; }
        var p: vec3f = eye+d*ray;
        var z: f32 = p.z+lineZ();
        var grid: f32 = z*6.0+2.43*f;
        var rootZ: f32 = p.z+(0.5-fract(grid))/6.0;
        var bank: vec4f = slopeData(x,rootZ);
        var y: f32 = p.y-bank.x;
        if (y<0.0 || y>0.49) { continue; }
        var seed: f32 = periodic(vec2f(x*3.77,rootZ+lineZ()),47.0);
        var mass: f32 = smoothstep(0.31,0.68,0.81*seed+0.36*bank.z);
        var reach: f32 = mass*(0.139+0.023*f)*smoothstep(0.11,0.41,bank.z);
        if (y>reach || reach<0.013) { continue; }
        var v: f32 = y/reach;
        var sway: f32 = uniforms.windage*sin(3.0*t+0.91629786*z+0.53*f);
        var row: f32 = grid;
        var tuft: f32 = hashCell(vec2i(vec2f(saw(floor(row),288.0),f)));
        var lateral: f32 = fract(row)-0.5;
        var phase: f32 = lateral*(19.0-12.11*v)+tuft*7.35+(2.9*sway+2.1*seed-1.0)*v*v;
        var h: f32 = 0.61+0.39*cos(floor(phase)*4.37+tuft*6.1);
        var lengthMask: f32 = 1.0-smoothstep(0.69,1.02,v*(1.0+0.51*abs(lateral))/max(0.19,h));
        var width: f32 = 0.34*(1.0-v*0.83);
        var aa: f32 = clamp(41.0*d/min(uniforms.resolution.y,uniforms.resolution.x*1.26),0.08,0.47);
        var tip: f32 = 1.0-smoothstep(width-aa,width+aa,abs(fract(phase)-0.5));
        var stem: f32 = mix(tip,width*2.0,smoothstep(0.26,0.47,aa));
        var opacity: f32 = stem*lengthMask*(1.0-smoothstep(0.31,0.5,abs(lateral)))*(1.0-smoothstep(9.0,16.0,d));
        opacity *= smoothstep(0.013,0.061,reach);
        if (motion>0.0) {
            if (clipped || side*ray.x<0.0 || (farRoot && ray.x>0.0)) { opacity *= motion; }
            var transverse: f32 = abs(ray.x-2.0*bend*d);
            opacity *= mix(1.0,smoothstep(0.0,0.015,transverse),motion);
        }
        if (opacity<0.019) { continue; }
        var foliage: vec3f = mix(vec3f(0.123,0.139,0.041),vec3f(1.39,0.593,0.049),sat(uniforms.gold*tuft+0.71*v));
        foliage *= (0.23+1.18*v)*(0.31+0.81*sunlight(p))*(0.41+0.91*h);
        color = mix(color,foliage,opacity);
        if (opacity>0.41) { dist = d; }
    }
    return vec4f(color,dist);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = clockPhase();
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var d: f32 = hillside(eye,ray);
    var hit: vec4f = vec4f(0.0);
    var motion: f32 = saffronView();
    var p: vec3f = vec3f(0.0);
    var base: vec3f = vec3f(0.0);
    var x: f32 = 0.0;
    var shoulder: f32 = 0.0;
    var needAlpine: bool = (d >= 120.0);
    if (d < 120.0) {
        p = eye+ray*d;
        base = gravel(p,ray,d);
        if (d > 46.0) { needAlpine = true; }
        if (motion>0.0) {
            x = p.x-curveX(p.z);
            var laurel: f32 = 1.0-smoothstep(-12.58,-7.81,x);
            var crest: f32 = smoothstep(10.01,17.16,x);
            shoulder = motion*max(laurel,crest);
            if (shoulder>0.0) { needAlpine = true; }
        }
    }
    var skyCol: vec3f = vec3f(0.0);
    if (needAlpine) { skyCol = alpine(ray,t); }
    if (d < 120.0) {
        if (d > 46.0) { base = mix(base,skyCol,smoothstep(46.0,69.0,d)); }
        if (shoulder>0.0) {
            var fractured: f32 = periodic(vec2f(0.73*p.y,p.z+lineZ()),39.0);
            var glint: f32 = ridge(x+10.91+fractured,0.91);
            base = mix(base,skyCol,smoothstep(0.0,1.0,shoulder));
            base += vec3f(0.101,0.193,0.181)*glint*motion;
        }
        hit = vec4f(base,d);
    } else {
        hit = vec4f(skyCol,d);
    }
    hit = track(eye,ray,hit);
    hit = verge(eye,ray,hit,t);
    hit = powerline(eye,ray,hit);
    var lobe: f32 = pow(sat(dot(ray,sunward())),59.0);
    if (lobe<0.00001) { return hit; }
    var q: vec2f = ray.xy/ray.z-sunward().xy/sunward().z;
    var gleam: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        var v: vec2f = turn(q,0.523598776*f32(i)+0.07);
        gleam += ridge(v.x,0.003+0.031*abs(v.y))*ridge(v.y,0.123);
    }
    var core: f32 = ridge(length(q),0.023)+0.17*ridge(length(q),0.093);
    hit = vec4f(hit.rgb+vec3f(8.11,5.31,2.27)*uniforms.sunburst*(core+0.14*gleam)*smoothstep(3.0,13.0,hit.a),hit.a);
    hit = vec4f(hit.rgb+vec3f(0.21,0.13,0.056)*lobe*uniforms.sunburst,hit.a);
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
