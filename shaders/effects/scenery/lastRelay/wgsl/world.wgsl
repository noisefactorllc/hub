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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var landTex: texture_2d<f32>;
@group(0) @binding(3) var poseTex: texture_2d<f32>;
@group(0) @binding(4) var skyTex: texture_2d<f32>;
@group(0) @binding(5) var atlasTex: texture_2d<f32>;
@group(0) @binding(6) var partTex: texture_2d<f32>;
@group(0) @binding(7) var binTex: texture_2d<f32>;
@group(0) @binding(8) var stormTex: texture_2d<f32>;
@group(0) @binding(9) var grassTex: texture_2d<f32>;
@group(0) @binding(10) var depthTex: texture_2d<f32>;
@group(0) @binding(11) var coverTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }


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

fn shotEye() -> vec3f {
    var t: f32 = loopTime();
    return vec3f(-0.27+1.713*(uniforms.travel-0.5),1.113+0.484*(uniforms.altitude-0.5)+0.051*sin(t),-2.01+1.71*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    var front: f32 = max(0.0,eye.z);
    var side: f32 = max(0.0,abs(eye.x)-4.77-1.13*front);
    var reach: f32 = front+length(vec2f(max(0.0,-eye.z-2.9),0.88*side));
    var clearance: f32 = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.711,1.493,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.211);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    var yz: vec2f = turn(vec2f(film.y,1.011-0.061*portrait),-0.191+0.027*(uniforms.altitude-0.5)-0.039*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.072*(uniforms.travel-0.5)+0.317*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn stormDir() -> vec3f { return normalize(vec3f(0.47, 0.42, 0.82)); }

fn stormSurges(t: f32) -> vec2f {
    var s1: f32 = pow(sat(0.46 + 0.54 * sin(t - 0.45) + 0.24 * sin(3.0 * t + 0.55)), 2.8);
    var s2: f32 = pow(sat(0.42 + 0.58 * cos(2.0 * t + 1.05)), 3.6);
    return vec2f(s1, s2);
}

fn fieldAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(atlasTex,i,0),textureLoad(atlasTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(atlasTex,i+vec2i(0,1),0),textureLoad(atlasTex,i+vec2i(1,1),0),f.x),f.y);
}
fn relayView() -> f32 {
    var shift: f32 = max(length(camera()-shotEye()),abs(rigFov()-1.0));
    var angle: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

fn surveyedLand(p: vec2f) -> vec4f {
    let uv = vec2f(p.x/(2.619*max(0.0001,p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    let q = clamp(uv*vec2f(1024.0,704.0)-vec2f(0.5),vec2f(0.0),vec2f(1022.999,702.999));
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1,1),0),f.x),f.y);
}

// Return the projected marsh relief to either side of the basin. Keep
// the surveyed station pads and the whole forward runway in atlas space.
fn marshAt(p: vec2f, extent: f32) -> vec4f {
    if (extent<=0.0) { return surveyedLand(p); }
    var front: f32 = max(0.0,p.y);
    var side: f32 = max(0.0,abs(p.x)-4.77-1.13*front);
    var rear: f32 = max(0.0,-p.y-2.9);
    var run: f32 = length(vec2f(rear,0.88*side));
    if (run<=0.0 && p.y>=0.0 && p.y<=60.0) { return surveyedLand(p); }

    var reach: f32 = front+run;
    var bend: f32 = smoothstep(0.0,3.1,run);
    var x: f32 = p.x-0.61*flank(p.x)*side-0.307*rear+1.113*bend*sin(0.419*p.x+0.553*p.y);
    var z: f32 = reach-0.41*bend*(1.0+sin(0.321*p.x-0.41*p.y));
    var bed: vec4f = surveyedLand(vec2f(x,z));
    if (side>0.0) {
        // Turn the material frame along the side banks. Across the level
        // forecourt this keeps both axes of the eroded blocks in relief.
        var wing: f32 = smoothstep(0.0,3.31+0.47*abs(p.y),side);
        var across: f32 = 0.173*side-0.94*p.y+0.717*sin(0.31*p.x+0.617*p.y);
        var bank: vec2f = vec2f(flank(p.x)*across,reach-0.391*bend*(1.0+cos(0.391*p.x-0.29*p.y)));
        bed = mix(bed,surveyedLand(bank),wing);
    }
    if (p.y<0.0 && run<1.47) {
        var cover: f32 = smoothstep(0.0,0.67,-p.y)*(1.0-smoothstep(0.06,1.47,run));
        var turf: vec4f = surveyedLand(vec2f(0.837*p.x-0.41*p.y,9.57-p.y));
        bed = mix(bed,vec4f(bed.x,turf.y,turf.z,turf.w),cover);
    }
    if (side>0.0 && reach<18.0) {
        // Water gathers in the peaty cuts between basalt shoulders.
        var line: f32 = abs(p.x)-9.771+1.379*sin(0.41*p.y+0.231*p.x);
        var hollow: f32 = 1.0-smoothstep(0.57,2.541,abs(line)+0.56*bed.z+0.141*bed.w);
        var wet: f32 = hollow*smoothstep(0.0,3.21,side)*(1.0-smoothstep(4.0,18.0,reach));
        bed.x -= 0.661*wet*(1.0-0.43*bed.y);
    }
    if (reach>60.0) {
        // Beyond the atlas keep a world-space ridge instead of stretching
        // the last row along the horizon.
        var swell: f32 = noise2(p*0.103);
        var stone: f32 = noise2(p*0.417);
        var height: f32 = 3.21+0.971*sin(0.137*p.x-0.091*p.y)+1.891*swell+0.619*stone;
        bed = mix(bed,vec4f(height,0.0,swell,stone),smoothstep(60.0,68.0,reach));
    }
    if (extent>=1.0) { return bed; }
    return mix(surveyedLand(p),bed,extent);
}

fn landAt(p: vec2f) -> vec4f {
    return marshAt(p,relayView());
}

fn cloudWindow(dir: vec2f) -> vec2f {
    var dy: f32 = max(0.0,dir.y-0.713);
    return vec2f(dir.x,min(dir.y,0.713)+dy/(1.0+dy*2.983));
}
fn lightning(dir: vec2f, t: f32) -> vec3f {
    if (dir.y< -0.061 || dir.y>0.71 || dir.x< -0.37 || dir.x>1.117) { return vec3f(0.0); }
    var surges: vec2f = stormSurges(t);
    var amp1: f32 = (0.24+0.82*uniforms.ion)*(0.751+1.617*surges.x);
    var amp2: f32 = (0.18+0.84*uniforms.ion)*(0.41+1.37*surges.y);
    var total: f32 = 0.0;
    var corona: f32 = 0.0;
    for (var j: i32 = 0; j<12; j++) {
        if ((dir.x< -0.071 && j<10) || (dir.x>0.084 && j>=10)) { continue; }
        var span: vec4f = textureLoad(stormTex,vec2i(768,j),0);
        var axis: vec2f = span.zw-span.xy;
        var q: f32 = dot(dir-span.xy,axis)/max(0.000001,dot(axis,axis));
        if (q< -0.23 || q>1.23) { continue; }
        var coarse: vec2f = dir-span.xy-axis*q;
        if (dot(coarse,coarse)>0.026) { continue; }
        var x: f32 = sat(q)*766.999;
        var uv: vec2i = vec2i(i32(x),j);
        var wave: vec4f = mix(textureLoad(stormTex,uv,0),textureLoad(stormTex,uv+vec2i(1,0),0),fract(x));
        var dist: f32 = length(wave.xy-dir);
        var w: f32 = wave.z;
        var pulse: f32 = amp1;
        if (j>=10) { pulse = amp2*0.831; }
        var taper: f32 = 1.0-smoothstep(0.73,1.013,q);
        if (j==0 || j==10) { taper = 1.0; }
        var power: f32 = w*(0.731+0.54*wave.w)*pulse*taper;
        total += power*exp(-dist/(0.000513+0.000721*w));
        var soft: f32 = 1.0-smoothstep(0.009,0.026,dot(coarse,coarse));
        soft *= smoothstep(-0.23,0.0,q)*(1.0-smoothstep(1.0,1.23,q));
        corona += power*soft*(0.151*exp(-dist/0.004)+0.039*exp(-dist/0.018));
    }
    var core: vec3f = vec3f(3.41,4.61,3.61);
    var arc: vec3f = vec3f(0.941,1.493,0.863);
    return arc*(total+corona)+core*sq(sat(total*0.781))*1.877;
}
fn stormSkyDome(ray: vec3f, t: f32) -> vec3f {
    let elev = ray.y;
    let horizLen = sqrt(max(0.000001, dot(ray.xz, ray.xz)));
    let dirXZ = ray.xz / horizLen;
    let turnU = atan2(dirXZ.x, dirXZ.y) * 0.15915494309;

    let surge = stormSurges(t);
    let wind = vec2f(cos(t), sin(t));
    let charge = (0.31 + 0.71 * uniforms.ion) * (0.7 + 0.97 * surge.x);
    let charge2 = (0.24 + 0.68 * uniforms.ion) * (0.45 + 1.15 * surge.y);

    // Primary forward electrical storm cell (aligned to stormDir) + distant rear sheet-lightning cell.
    let dirMain = stormDir();
    let dirRear = normalize(vec3f(-0.62, 0.34, -0.71));
    let halo = exp(-sq(length(ray - dirMain) / 0.34));
    let haloWide = exp(-sq(length(ray - dirMain) / 0.78));
    let haloRear = exp(-sq(length(ray - dirRear) / 0.42));
    let elevCurve = max(0.0, elev) / max(0.42, 0.42 + 0.58 * horizLen);

    let highCol = vec3f(0.042, 0.073, 0.071);
    let lowCol = vec3f(0.339, 0.463, 0.377);
    let sage = vec3f(0.621, 0.877, 0.679);
    var sky: vec3f = mix(lowCol, highCol, smoothstep(-0.066, 0.62, elevCurve));
    sky += sage * (charge * (0.58 * halo + 0.24 * haloWide) + charge2 * 0.28 * haloRear);

    // Seamless 360-degree horizon storm coords (exact integer multiples of fieldAt period 9.0)
    // blended smoothly into isotropic stereographic dome coords toward zenith (zero pole pinch).
    let domeUV = ray.xz / (max(elev, 0.0) + 0.48);
    let domeRot = vec2f(0.8 * domeUV.x - 0.6 * domeUV.y, 0.6 * domeUV.x + 0.8 * domeUV.y);
    let highMix = smoothstep(0.20, 0.66, elev);

    let cyl0 = vec2f(27.0 * turnU, elev * 5.2 + 0.292) + 0.169 * wind;
    let dom0 = domeUV * 2.15 + vec2f(3.141, 0.292) + 0.169 * wind;
    let shearC = fieldAt(vec2f(18.0 * turnU, (elev * 5.2 + 0.292) * 0.573) + 0.096837 * wind + vec2f(2.513, 0.411));
    let shearD = fieldAt(dom0 * 0.573 + vec2f(2.513, 0.411));
    let cylQ = cyl0 + (shearC.xy - vec2f(0.49)) * 0.56;
    let domQ = dom0 + (shearD.xy - vec2f(0.49)) * 0.56;

    let bankC = fieldAt(cylQ);
    let bankD = fieldAt(domQ);
    let bank = mix(bankC, bankD, highMix);

    let billowC = fieldAt(vec2f(54.0 * turnU, elev * 11.8) + 0.297 * bankC.zx + 0.171 * wind.yx);
    let billowD = fieldAt(domeRot * 4.85 + 0.297 * bankD.zx + 0.171 * wind.yx);
    let billow = mix(billowC, billowD, highMix);

    let lintC = fieldAt(vec2f(108.0 * turnU, elev * 24.0) + 0.473 * billowC.xy);
    let lintD = fieldAt(domQ * 5.8 + 0.473 * billowD.xy);
    let lint = mix(lintC, lintD, highMix);

    let depth0 = 0.714 * bank.x + 0.413 * billow.y + 0.211 * lint.x;
    let wall = 0.518 + 0.165 * halo + 0.085 * haloRear + 0.92 * max(0.0, 0.38 - elev);

    // 4 jitter-free volumetric scud layers matching sky.glsl's dark brooding anvil & backlit sage rims.
    var color: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    for (var k: i32 = 0; k < 4; k++) {
        let d = (f32(k) + 0.5) * 0.25;
        let scudOff = vec2f(0.46 * d, -0.11 * d + 0.211);
        let scudC = fieldAt(vec2f(27.0 * turnU, elev * 5.2 * (1.0 + 0.05 * d)) + (shearC.xy - vec2f(0.49)) * 0.56 + scudOff);
        let scudD = fieldAt(domQ * (1.0 + 0.05 * d) + scudOff);
        let scud = mix(scudC, scudD, highMix);

        let detC = fieldAt(vec2f(72.0 * turnU, elev * 13.6) + (scudC.zy - vec2f(0.47)) * 0.183 + vec2f(0.31 * d, 0.33) + wind.yx * 0.271);
        let detD = fieldAt(domeRot * 5.4 * (1.0 + 0.04 * d) + (scudD.zy - vec2f(0.47)) * 0.183 + vec2f(0.31 * d, 0.33) + wind.yx * 0.271);
        let detail = mix(detC, detD, highMix);

        let vapor = 0.653 * depth0 + 0.393 * scud.x + 0.319 * detail.y + 0.101 * scud.z;
        let limit = wall + 0.29 - 0.241 * d;
        let density = smoothstep(limit - 0.135, limit + 0.095, vapor) * smoothstep(-0.04, 0.24, elev);
        if (density < 0.001) { continue; }

        let topC = fieldAt(vec2f(27.0 * turnU + 0.11 * dirMain.x, elev * 5.2 + 0.14) + (shearC.xy - vec2f(0.49)) * 0.56 + scudOff);
        let topD = fieldAt(domQ * (1.0 + 0.05 * d) + vec2f(0.09, 0.07) + scudOff);
        let top = mix(topC, topD, highMix);

        let edge = sat((limit - vapor) * 4.5 + 0.61);
        let penumbra = exp(-5.6 * max(0.0, top.x + 0.21 * top.y - limit + 0.201));
        let rim = sat(0.731 + 1.15 * (scud.x - top.x)) * penumbra;
        let contrast = 0.411 * rim + 0.357 * d + 0.211 * detail.x + 0.33 * edge;
        let base = mix(vec3f(0.007, 0.014, 0.017), vec3f(0.153, 0.214, 0.169), sat(contrast));
        let stormPulse = (0.72 * halo + 0.32 * haloWide + 0.076 * surge.y) * charge + 0.46 * haloRear * charge2;
        let scatter = sage * (0.23 + 0.871 * rim) * stormPulse;
        let opacity = 1.0 - exp(-1.72 * density);
        color += (base + scatter * (0.18 + 0.463 * d * d + 0.159 * edge)) * (through * opacity);
        through *= 1.0 - opacity;
        if (through < 0.004) { break; }
    }
    sky = color + sky * through;

    // Loop-closed slanted distant rain sheets & misty low-horizon lift matching sky.glsl.
    let fall = fract(uniforms.time);
    let rainUV = vec2f(27.0 * turnU - 1.15 * elev, elev * 1.471);
    let sheet = mix(fieldAt(rainUV + vec2f(0.0, fall)).x, fieldAt(rainUV + vec2f(0.0, fall - 1.0)).x, smoothstep(0.0, 1.0, fall));
    let mist = smoothstep(0.237, 0.794, sheet) * (1.0 - smoothstep(-0.173, 0.237, elev));
    sky = mix(sky, vec3f(0.167, 0.217, 0.191), mist * 0.47);

    let opening = 1.0 - smoothstep(0.053, 0.381, elev + 0.11 * (billow.x - 0.5) + 0.19 * (bank.y - 0.45));
    let air = vec3f(0.254, 0.37, 0.319) * (0.70 + 0.471 * sheet);
    sky += air * (0.093 + 0.84 * opening + 0.141 * billow.z);
    sky += sage * (charge * 0.095 * haloWide + charge2 * 0.075 * haloRear) * (0.433 + 0.611 * lint.x);
    return sky;
}

fn skyBacklight(ray: vec3f, t: f32) -> vec3f {
    if (!rigChanged()) {
        let uv = cloudWindow(ray.xy / max(0.1, abs(ray.z))) / vec2f(2.847, 1.261) + vec2f(0.5, 0.137);
        let pixel = vec2i(clamp(uv * vec2f(576.0, 288.0), vec2f(0.0), vec2f(575.0, 287.0)));
        return textureLoad(skyTex, pixel, 0).rgb;
    }
    let absX = abs(ray.x) / max(0.001, ray.z);
    let w = mix(1.0,smoothstep(0.38, 0.72, ray.z) * (1.0 - smoothstep(0.88, 1.30, absX)) * (1.0 - smoothstep(0.50, 0.76, ray.y)),relayView());
    if (w <= 0.0001) {
        return stormSkyDome(ray, t);
    }
    let uv = cloudWindow(ray.xy / max(0.1, abs(ray.z))) / vec2f(2.847, 1.261) + vec2f(0.5, 0.137);
    let pixel = vec2i(clamp(uv * vec2f(576.0, 288.0), vec2f(0.0), vec2f(575.0, 287.0)));
    let texCol = textureLoad(skyTex, pixel, 0).rgb;
    if (w >= 0.9999) {
        return texCol;
    }
    return mix(stormSkyDome(ray, t), texCol, w);
}

fn backgroundAuthored(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var dir: vec2f = ray.xy/max(0.163,abs(ray.z));
    var px: vec2f = clamp((cloudWindow(dir)/vec2f(2.847,1.261)+vec2f(0.5,0.137))*vec2f(576.0,288.0)-vec2f(0.5),vec2f(0.0),vec2f(574.99,286.99));
    var i: vec2i = vec2i(px);
    var f: vec2f = fract(px);
    var storm: vec4f = mix(mix(textureLoad(skyTex,i,0),textureLoad(skyTex,i+vec2i(1,0),0),f.x),
                     mix(textureLoad(skyTex,i+vec2i(0,1),0),textureLoad(skyTex,i+vec2i(1,1),0),f.x),f.y);
    var col: vec3f = storm.rgb+lightning(dir,t)*(1.291+0.387*storm.a);
    if (dir.y>0.211) { return col; }
    for (var h: i32 = 0; h<4; h++) {
        var k: f32 = f32(h);
        var z: f32 = 246.1/(1.0+0.23*k*k);
        var p: vec2f = eye.xy+dir*(z-eye.z);
        var crest: vec4f = fieldAt(vec2f(p.x*0.00673+1.27*k,0.971*k));
        var low: vec4f = fieldAt(p*0.081);
        var saddle: f32 = smoothstep(0.041,0.731,abs(p.x/z+0.141-0.093*k));
        var rel: f32 = 0.081+0.041*crest.x+0.046*saddle+0.019*sin(p.x*0.081+3.1*k)-0.014*k;
        var fade: f32 = p.y/z-rel-0.008*(low.y-0.5);
        var weight: f32 = 1.0-smoothstep(-0.003,0.003,fade);
        var slope: vec3f = vec3f(0.181,0.237,0.193)*(0.139+0.489*low.x+0.139*low.z);
        var mist: vec3f = vec3f(0.417,0.544,0.429)*(0.611+0.49*crest.x);
        col = mix(col,mix(mist,slope,(0.13+0.191*k)*smoothstep(-0.077,0.01,fade)),weight);
    }
    return col;
}

fn backgroundDome(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var col: vec3f = stormSkyDome(ray, t);
    let elev = ray.y;
    let aCyl = dot(ray.xz, ray.xz);

    // 4 concentric 360-degree cylindrical distant highland/moorland ridge rings (no flat planes).
    if (aCyl > 0.00001 && elev < 0.26) {
        let rEye2 = dot(eye.xz, eye.xz);
        let bCyl = dot(eye.xz, ray.xz);
        let invACyl = 1.0 / aCyl;
        for (var h: i32 = 0; h < 4; h++) {
            let k = f32(h);
            let rad = 246.1 / (1.0 + 0.23 * k * k);
            let disc = bCyl * bCyl - aCyl * (rEye2 - rad * rad);
            if (disc <= 0.0) { continue; }
            let dHit = (-bCyl + sqrt(disc)) * invACyl;
            if (dHit <= 1.0) { continue; }
            let hitXZ = eye.xz + ray.xz * dHit;
            let uXZ = hitXZ / sqrt(max(0.000001, dot(hitXZ, hitXZ)));
            let turnU = atan2(uXZ.x, uXZ.y) * 0.15915494309;
            let qy = (eye.y + ray.y * dHit) / rad;

            // Exact integer multiples of fieldAt period 9.0 -> zero seam across 180 degrees.
            let crest = fieldAt(vec2f(9.0 * 2.0 * turnU + 1.27 * k, 0.971 * k));
            let low = fieldAt(vec2f(9.0 * 14.0 * turnU + 0.73 * k, qy * 16.0 + 0.41 * k));
            let glenA = exp(-sq((1.0 - uXZ.y) * 3.8)) * exp(-sq((uXZ.x + 0.14 - 0.09 * k) * 2.6));
            let glenB = exp(-sq((1.0 + uXZ.y) * 4.2)) * exp(-sq((uXZ.x - 0.18 + 0.07 * k) * 2.4));
            let saddle = 1.0 - sat(glenA + 0.85 * glenB);
            let undulate = 0.017 * sin(turnU * 6.28318530718 * (8.0 + k) + 3.1 * k) + 0.009 * cos(turnU * 6.28318530718 * 15.0 - 1.9 * k);
            let rel = 0.080 + 0.042 * crest.x + 0.044 * saddle + undulate - 0.014 * k;
            let fade = qy - rel - 0.008 * (low.y - 0.5);
            let weight = (1.0 - smoothstep(-0.003, 0.003, fade)) * smoothstep(1.0, 10.0, dHit);
            let slope = vec3f(0.181, 0.237, 0.193) * (0.139 + 0.489 * low.x + 0.139 * low.z);
            let mist = vec3f(0.417, 0.544, 0.429) * (0.611 + 0.49 * crest.x);
            col = mix(col, mix(mist, slope, (0.13 + 0.191 * k) * smoothstep(-0.077, 0.01, fade)), weight);
        }
    }

    // Nadir-safe misty bog moorland fallback below the horizon if a ray misses ground/water.
    let belowMask = 1.0 - smoothstep(-0.14, 0.01, elev);
    if (belowMask > 0.001) {
        let dirXZ = ray.xz / sqrt(max(0.000001, aCyl));
        let bog = fieldAt(dirXZ * 2.2 + vec2f(0.05 * cos(t), 0.05 * sin(t)));
        let moorLow = mix(vec3f(0.042, 0.058, 0.040), vec3f(0.165, 0.215, 0.180), 0.35 + 0.40 * bog.x);
        col = mix(col, moorLow, belowMask * 0.78);
    }
    return col;
}

fn background(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    if (!rigChanged()) {
        return backgroundAuthored(eye, ray, t);
    }
    let absX = abs(ray.x) / max(0.001, ray.z);
    let xOk = smoothstep(0.38, 0.72, ray.z) * (1.0 - smoothstep(0.88, 1.30, absX));
    let yOk = 1.0 - smoothstep(0.50, 0.76, ray.y);
    let eyeOk = (1.0 - smoothstep(14.0, 32.0, abs(eye.z + 2.0))) * (1.0 - smoothstep(14.0, 32.0, abs(eye.x)));
    let authoredW = mix(1.0,xOk * yOk * eyeOk,relayView());
    if (authoredW >= 0.9999) {
        return backgroundAuthored(eye, ray, t);
    }
    if (authoredW <= 0.0001) {
        return backgroundDome(eye, ray, t);
    }
    return mix(backgroundDome(eye, ray, t), backgroundAuthored(eye, ray, t), authoredW);
}

struct Hit {
    t: f32,
    n: vec3f,
    kind: i32,
    tag: vec3f,
    lp: vec3f,
    cover: f32,
}
fn emptyHit(limit: f32) -> Hit {
    return Hit(limit,vec3f(0.0,1.0,0.0),0,vec3f(0.0),vec3f(0.0),1.0);
}

fn slab(eye: vec3f, ray: vec3f, halfSize: vec3f) -> vec4f {
    var inv: vec3f = vec3f(flank(ray.x),flank(ray.y),flank(ray.z))/max(abs(ray),vec3f(0.0000001));
    var a: vec3f = -eye*inv;
    var b: vec3f = halfSize*abs(inv);
    var front: vec3f = a-b;
    var back: vec3f = a+b;
    var dist: f32 = max(front.x,max(front.y,front.z));
    var n: vec3f = vec3f(0.0,0.0,-flank(ray.z));
    if (front.x==dist) { n = vec3f(-flank(ray.x),0.0,0.0); }
    if (front.y==dist) { n = vec3f(0.0,-flank(ray.y),0.0); }
    var exitT: f32 = min(back.x,min(back.y,back.z));
    if (dist>exitT) { return vec4f(0.0); }
    if (dist<=0.0 && exitT>0.0 && rigChanged()) {
        // The ray starts inside a footing. Surface it at the outgoing face.
        dist = exitT;
        n = vec3f(0.0,0.0,-flank(ray.z));
        if (back.x==dist) { n = vec3f(-flank(ray.x),0.0,0.0); }
        if (back.y==dist) { n = vec3f(0.0,-flank(ray.y),0.0); }
    }
    return vec4f(n,dist);
}

// Solve in the plane perpendicular to a tube. The closest point
// avoids losing a narrow strut's radius in a distant discriminant.
fn tube(eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, r: f32) -> vec4f {
    var axis: vec3f = b-a;
    var rel: vec3f = eye-a;
    var scaled: vec3f = axis/max(dot(axis,axis),0.0000001);
    var p: vec3f = rel-scaled*dot(axis,rel);
    var v: vec3f = ray-scaled*dot(axis,ray);
    var inv: f32 = 1.0/max(0.0000001,dot(v,v));
    if (rigChanged()) { inv = 1.0/max(1.0e-13,dot(v,v)); }
    var t: f32 = -dot(v,p)*inv;
    var foot: vec3f = p+t*v;
    var disc: f32 = r*r-dot(foot,foot);
    if (rigChanged() && dot(p,p)<=r*r) {
        var axial: f32 = dot(scaled,rel);
        if (axial>=0.0 && axial<=1.0) {
            var slope: f32 = dot(scaled,ray);
            var exitT: f32 = t+sqrt(max(0.0,disc)*inv);
            if (abs(slope)>0.000001) {
                var endT: f32 = (step(0.0,slope)-axial)/slope;
                if (endT<exitT || dot(v,v)<1.0e-13) {
                    return vec4f(-flank(slope)*safeUnit(axis),endT);
                }
            }
            return vec4f(-safeUnit(p+exitT*v),exitT);
        }
    }
    if (disc>=0.0) {
        var dist: f32 = t-sqrt(disc*inv);
        var section: f32 = dot(scaled,rel+ray*dist);
        if (section>=0.0 && section<=1.0) { return vec4f(safeUnit(p+dist*v),dist); }
    }
    var den: f32 = dot(scaled,ray);
    if (abs(den)>0.000001) {
        var cap: f32 = 0.0;
        if (den<0.0) { cap = 1.0; }
        var dist: f32 = (cap-dot(scaled,rel))/den;
        var point: vec3f = p+dist*v;
        if (dot(point,point)<r*r) { return vec4f(-flank(den)*safeUnit(axis),dist); }
    }
    return vec4f(0.0);
}
// Slope bins are local to a station. Reflection uses a virtual
// camera beneath the bog and an independently projected set of bins.
fn stationWindow(eye: vec3f, d: i32) -> vec3f {
    var base: vec4f = textureLoad(poseTex,vec2i(3,d),0);
    var q: vec3f = base.xyz-eye;
    var scale: f32 = base.w/0.316;
    q.z = max(0.00001,abs(q.z));
    return vec3f((q.xy+vec2f(0.0,1.13*scale))/q.z,scale/q.z);
}
fn support(eye: vec3f, ray: vec3f, d: i32, r: f32, base: vec3f, panel: i32, earlier: Hit) -> Hit {
    var best: Hit = earlier;
    var origin: vec3f = (eye-base)/r;
    var tr: vec2f = turn(origin.xz,-0.231);
    var vr: vec2f = turn(ray.xz,-0.231);
    var local: vec3f = vec3f(tr.x,origin.y,tr.y);
    var v: vec3f = vec3f(vr.x,ray.y,vr.y);
    var axisGap: vec3f = local-vec3f(0.0,0.376,0.0);
    var edgeGap: vec3f = axisGap-v*dot(axisGap,v);
    if (dot(edgeGap,edgeGap)<0.81) {
        for (var i: i32 = 0; i<7; i++) {
            var x: vec4f = vec4f(0.0);
            var kind: i32 = 3;
            if (i<2) {
                var center: vec3f = vec3f(0.0,0.061,0.0);
                var box: vec3f = vec3f(0.449,0.233,0.449);
                if (i==1) { center.y = 0.299; box = vec3f(0.467,0.017,0.467); }
                x = slab(local-center,v,box);
            } else {
                var low: f32 = 0.316;
                var high: f32 = 0.769;
                var radius: f32 = 0.177;
                if (i==3) { low = 0.63; high = 0.786; radius = 0.237; }
                if (i==4) { low = 0.782; high = 0.817; radius = 0.264; }
                if (i==5) { low = 0.413; high = 0.437; radius = 0.201; }
                if (i==6) { low = 0.729; high = 1.091; radius = 0.143; }
                x = tube(local,v,vec3f(0.0,low,0.0),vec3f(0.0,high,0.0),radius);
                kind = 7;
            }
            if (x.w>0.001 && x.w*r<best.t) {
                var norm: vec2f = turn(x.xz,0.231);
                var p: vec3f = local+v*x.w;
                best = Hit(x.w*r,vec3f(norm.x,x.y,norm.y),kind,vec3f(p.x+p.z,p.y*r,f32(d)),p*r,1.0);
            }
        }
    }
    var window: vec3f = stationWindow(eye,d);
    var slopeZ: f32 = max(0.001,abs(ray.z));
    if (rigChanged()) { slopeZ = max(0.0000001,abs(ray.z)); }
    var coord: vec2f = (ray.xy/slopeZ-window.xy)/(window.z*0.09167)+vec2f(24.0);
    var shifted: bool = rigChanged() && panel==12;
    var cell: vec2i = vec2i(clamp(floor(coord),vec2f(0.0),vec2f(47.0)));
    for (var layer: i32 = 0; layer<2; layer++) {
        var words: vec4f = textureLoad(binTex,cell+vec2i(0,48*(layer+d*2+panel)),0);
        // Rippled reflections no longer share a single eye. Use a segment
        // bound below in place of the projected mask for those rays.
        if (shifted) { words = vec4f(1048575.0); }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 160*d+80*layer+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(partTex,vec2i(0,i),0);
                var b: vec4f = textureLoad(partTex,vec2i(1,i),0);
                if (shifted) {
                    var center: vec3f = 0.5*(a.xyz+b.xyz)-eye;
                    var span: vec3f = 0.5*(b.xyz-a.xyz);
                    var along: f32 = clamp(dot(center,ray),0.0,best.t);
                    var miss: vec3f = center-along*ray;
                    if (dot(miss,miss)>dot(span,span)+sq(a.w+0.001)) { continue; }
                }
                var hit: vec4f = tube(eye,ray,a.xyz,b.xyz,a.w);
                if (hit.w>0.0 && hit.w<best.t) {
                    var p: vec3f = eye+ray*hit.w-base;
                    best = Hit(hit.w,hit.xyz,i32(b.w),vec3f(f32(i),p.y,f32(d)),p,1.0);
                }
            }
        }
    }
    return best;
}
// Resolve both branches of the paraboloid on both sides of the truss.
// The rolled edges of the purlins catch the light at grazing angles.
fn bowl(eye: vec3f, ray: vec3f, d: i32, hub: vec4f, aim: vec4f, clipped: f32, prior: Hit) -> Hit {
    var right: vec3f = textureLoad(poseTex,vec2i(2,d),0).xyz;
    var up: vec3f = cross(aim.xyz,right);
    var rel: vec3f = (eye-hub.xyz)/hub.w;
    var p: vec3f = vec3f(dot(rel,right),dot(rel,up),dot(rel,aim.xyz));
    var v: vec3f = vec3f(dot(ray,right),dot(ray,up),dot(ray,aim.xyz));
    var k: f32 = hub.w/(4.0*aim.w);
    var a: f32 = k*dot(v.xy,v.xy);
    var b: f32 = 2.0*k*dot(p.xy,v.xy)-v.z;
    var best: Hit = prior;
    // Folded lip between the skins. This closes the rim even where
    // an almost tangential line of sight slips between the two shells.
    var inv: f32 = 1.0/max(0.0000001,dot(v.xy,v.xy));
    var lip: f32 = 0.013;
    if (rigChanged()) {
        inv = 1.0/max(1.0e-13,dot(v.xy,v.xy));
        lip += 0.031*relayView();
    }
    var center: f32 = -dot(p.xy,v.xy)*inv;
    var rim: vec2f = p.xy+center*v.xy;
    var peak: f32 = (1.0-dot(rim,rim))*inv;
    if (peak>=0.0) {
        var chord: f32 = sqrt(peak);
        for (var j: i32 = 0; j<2; j++) {
            var t: f32 = center+chord*(f32(j)*2.0-1.0);
            var lp: vec3f = p+v*t;
            if (t<=0.0 || t*hub.w>=best.t || min(abs(lp.z-k),abs(lp.z-k+0.087))>lip) { continue; }
            var n: vec3f = safeUnit(right*lp.x+up*lp.y);
            if (dot(n,ray)>0.0) { n = -n; }
            best = Hit(t*hub.w,n,1,vec3f(lp.xy,f32(d)),lp*hub.w,1.0);
        }
    }
    for (var s: i32 = 0; s<2; s++) {
        var c: f32 = k*dot(p.xy,p.xy)-p.z-0.087*f32(s);
        var h: f32 = b*b-4.0*a*c;
        if (h<0.0) { continue; }
        var q: f32 = -0.5*(b+flank(b)*sqrt(h));
        for (var j: i32 = 0; j<2; j++) {
            var t: f32 = q/max(0.0000001,a);
            if (j==1) { t = c*flank(q)/max(0.0000001,abs(q)); }
            if (t<0.0 || t*hub.w>=best.t || (rigChanged() && t<=0.000001)) { continue; }
            var lp: vec3f = p+v*t;
            var r: f32 = length(lp.xy);
            if (r>1.0 || r<0.159) { continue; }
            var angular: f32 = atan2(lp.y,lp.x)*3.819718634;
            var angle: f32 = angular;
            if (s==1) { angle += 0.5; }
            var rings: f32 = r*6.037;
            var rib: f32 = 0.2617994*r*(fract(angle+0.5)-0.5);
            var ring: f32 = (fract(rings+0.5)-0.5)/6.037;
            var screen: f32 = min(0.0237,t*0.601/min(uniforms.resolution.x*1.211,uniforms.resolution.y));
            if (rigChanged()) {
                screen = clamp((t+clipped/hub.w)*0.601*rigFov()/min(uniforms.resolution.x*1.211,uniforms.resolution.y),0.000001,0.0237);
            }
            var ribW: f32 = 0.0093;
            if (s==1) { ribW = 0.0059; }
            if (abs(fract(angle/6.0+0.5)-0.5)<0.036) { ribW *= 1.49; }
            var cover: f32 = 1.0;
            var ringW: f32 = 0.0081+0.004*smoothstep(0.79,0.97,r);
            var radial: vec2f = lp.xy/r;
            var across: vec2f = vec2f(-radial.y,radial.x);
            var bevel: vec2f = vec2f(0.0);
            var kind: i32 = 0;
            var side: f32 = abs(rib)-ribW;
            var hoop: f32 = abs(ring)-ringW;
            if (min(side,hoop)<screen*0.833) {
                cover = 1.0-smoothstep(-screen,screen,min(side,hoop));
                kind = 1;
                bevel = across*clamp(rib/ribW,-1.0,1.0);
                if (hoop<side) { bevel = radial*clamp(ring/ringW,-1.0,1.0); }
            } else if (s==1) {
                var diagonal: f32 = (fract(angle+rings*flank(sin(angle*0.7853982))+0.5)-0.5)*0.16;
                if (abs(diagonal)<0.00383+0.641*screen) {
                    kind = 1;
                    bevel = (across+radial)*clamp(diagonal*134.0,-0.73,0.73);
                    cover = 1.0-smoothstep(-screen,screen,abs(diagonal)-0.00383);
                }
            } else {
                var tile: f32 = hashCell(vec2i(vec2f(floor(angle)+f32(d)*31.0,floor(rings))));
                var hole: f32 = fieldAt(lp.xy*2.71+vec2f(1.419,f32(d))).y;
                if (tile+0.41*(hole-0.5)+0.13*lp.x>0.663 || r<0.233) { kind = 2; }
            }
            if (kind==0) { continue; }
            var n: vec3f = vec3f(lp.xy*(2.0*k),-1.0);
            if (dot(n,v)>0.0) { n = -n; }
            n += vec3f(bevel,0.0)*1.21;
            var normal: vec3f = safeUnit(right*n.x+up*n.y+aim.xyz*n.z);
            best = Hit(t*hub.w,normal,kind,vec3f(lp.xy,f32(d)+0.25*f32(s)),lp*hub.w,cover);
        }
    }
    return best;
}

fn coverAt(eye: vec3f, ray: vec3f) -> vec3f {
    if (eye.y<=0.0 && rigChanged()) { return vec3f(65535.0); }
    var ix: vec2f = floor((ray.xy/max(ray.z,0.00001)+vec2f(1.2,0.4))*80.0);
    if (ray.z<0.01 || ix.x<0.0 || ix.y<0.0 || ix.x>=192.0 || ix.y>=96.0) { return vec3f(65535.0); }
    if (eye.y<0.0) { ix.y += 96.0; }
    return textureLoad(coverTex,vec2i(ix),0).xyz;
}

fn stations(eye: vec3f, ray: vec3f, limit: f32, panel: i32) -> Hit {
    // Begin a shifted reflected ray at the water, preserving its total
    // optical path length for the dish filter and the returned depth.
    var clipped: f32 = 0.0;
    var start: vec3f = eye;
    if (panel==12 && rigChanged() && eye.y<0.0) {
        if (ray.y<=0.0) { return emptyHit(limit); }
        clipped = -eye.y*relayView()/ray.y;
        if (clipped>=limit) { return emptyHit(limit); }
        start += ray*clipped;
    }
    var best: Hit = emptyHit(limit-clipped);
    var antennas: u32 = u32(coverAt(eye,ray).z) & 63u;
    if (panel==12 && rigChanged()) { antennas = 63u; }
    for (var it: i32 = 0; it<6; it++) {
        if (antennas==0u) { break; }
        var d: i32 = i32(bitcast<u32>(f32(antennas & (~antennas+1u)))>>23u)-127;
        antennas = antennas & (antennas-1u);
        var hub: vec4f = textureLoad(poseTex,vec2i(0,d),0);
        var base: vec4f = textureLoad(poseTex,vec2i(3,d),0);
        var q: vec3f = base.xyz+vec3f(0.0,hub.w,0.0)-start;
        var near: f32 = dot(q,ray);
        var gap: vec3f = q-ray*near;
        var radius: f32 = 1.471*hub.w;
        if (near-radius>best.t || near+radius<0.0 || dot(gap,gap)>radius*radius) { continue; }
        var aim: vec4f = textureLoad(poseTex,vec2i(1,d),0);
        var center: vec3f = hub.xyz-start;
        var limb: vec3f = center-ray*dot(ray,center);
        if (dot(limb,limb)<1.132*hub.w*hub.w) {
            best = bowl(start,ray,d,hub,aim,clipped,best);
        }
        best = support(start,ray,d,hub.w,base.xyz,panel,best);
    }
    if (best.kind==0) { return emptyHit(limit); }
    best.t += clipped;
    return best;
}

fn shadeStructure(p: vec3f, ray: vec3f, h: Hit, t: f32) -> vec3f {
    var surges: vec2f = stormSurges(t);
    var flash: f32 = (0.32 + 0.72 * uniforms.ion) * (0.45 + 1.42 * surges.x + 0.50 * surges.y);
    var lDir: vec3f = stormDir();
    var stormLight: vec3f = vec3f(0.70, 1.04, 0.66) * (0.68 + 1.18 * flash);
    var ambSky: vec3f = vec3f(0.317, 0.373, 0.359) * (0.86 + 0.40 * flash);

    if (h.kind == 4) {
        var pulse: f32 = 0.72 + 0.28 * sin(2.0 * t + h.tag.z * 1.9);
        var centerGlow: f32 = 0.58 + 0.42 * sat(abs(dot(h.n, ray)));
        return vec3f(23.0, 0.27, 0.09) * pulse * centerGlow;
    }

    var nDotL: f32 = sat(dot(h.n, lDir));
    var backRim: f32 = sat(dot(-h.n, lDir)) * 0.34;
    var fres: f32 = sq(sq(1.0 - sat(abs(dot(h.n, ray)))));
    var refl: vec3f = reflect(ray, h.n);
    var spec: f32 = pow(sat(dot(refl, lDir)), 44.0);

    var sp: vec3f = h.lp;
    var micro: f32 = fbm4(sp.xy * 4.4 + sp.zy * 3.6);
    var rust: f32 = smoothstep(0.32, 0.72, fbm4(sp.xz * 2.6 + vec2f(sp.y * 3.2, h.tag.z * 5.0)));
    var wet: f32 = 0.42 + 0.58 * noise2(sp.xy * 22.0 + vec2f(sp.z * 8.0));

    var col: vec3f = vec3f(0.0);
    if (h.kind == 1 || h.kind == 5 || h.kind == 7) {
        // Wet rain-slicked dark iron space-frame ribs streaked with burnt-umber rust.
        var darkSteel: vec3f = vec3f(0.056, 0.068, 0.062);
        var rustIron: vec3f = vec3f(0.28, 0.118, 0.042);
        var base: vec3f = mix(darkSteel, rustIron, 0.37 * rust) * (0.48 + 0.78 * micro);
        var skyHemi: f32 = 0.44 + 0.44 * sat(h.n.y) + 0.24 * sat(-h.n.z);
        col = base * (ambSky * skyHemi + stormLight * (0.14 + 0.88 * nDotL + backRim));
        col += stormLight * (0.059 * fres + 0.246 * spec * wet) * (0.38 + 0.62 * micro);
        if (h.kind==7) {
            var strip: vec2f = vec2f(atan2(h.n.x,h.n.z+0.000001)*4.77465,sp.y*2.17);
            var rivet: f32 = length(fract(strip)-vec2f(0.5));
            var band: f32 = ridge(fract(strip.y)-0.49,0.113);
            col *= 0.81+0.44*band;
            col += vec3f(0.089,0.071,0.047)*band*ridge(rivet,0.109)*wet;
        }
    } else if (h.kind == 2) {
        var galv: vec3f = vec3f(0.279, 0.296, 0.273);
        var rustPatch: vec3f = vec3f(0.285, 0.125, 0.046);
        var corrug: f32 = 0.841+0.27*noise2(sp.xy*17.3)+0.11*noise2(sp.zy*31.7);
        var base: vec3f = mix(galv, rustPatch, 0.66 * rust) * corrug * (0.50 + 0.78 * micro);
        var mossEdge: f32 = smoothstep(0.50, 0.80, fbm4(sp.xy * 4.8 + vec2f(3.2))) * sat(-h.tag.y + 0.36);
        base = mix(base, vec3f(0.11, 0.165, 0.042), 0.65 * mossEdge);
        var skyHemi: f32 = 0.46 + 0.44 * sat(h.n.y) + 0.24 * sat(-h.n.z);
        col = base * (ambSky * skyHemi + stormLight * (0.15 + 0.90 * nDotL));
        col += stormLight * (0.16 * fres + 0.47 * spec * wet);
    } else if (h.kind == 3) {
        var bands: f32 = 0.74 + 0.26 * smoothstep(0.04, 0.13, abs(fract(sp.y * 1.45) - 0.5));
        var streak: f32 = smoothstep(0.36, 0.76, fbm4(vec2f(h.tag.x * 10.0, sp.y * 0.75)));
        var concrete: vec3f = vec3f(0.31, 0.325, 0.295) * bands * (0.54 + 0.72 * micro);
        concrete = mix(concrete, vec3f(0.27, 0.11, 0.04), 0.391 * streak * smoothstep(0.25, 1.0, h.tag.y));
        var baseMoss: f32 = (1.0 - smoothstep(0.04, 0.66, h.tag.y)) * smoothstep(0.24, 0.70, micro);
        var topMoss: f32 = smoothstep(0.52, 0.90, h.n.y) * smoothstep(0.20, 0.66, micro);
        var mossCol: vec3f = vec3f(0.125, 0.175, 0.045) * (0.62 + 0.74 * micro);
        var base: vec3f = mix(concrete, mossCol, sat(baseMoss * 0.88 + topMoss * 0.92));
        var groundAO: f32 = 0.36 + 0.64 * smoothstep(0.0, 0.52, h.tag.y);
        var frontFill: f32 = 0.56 * sat(-h.n.z) + 0.24 * sat(h.n.x);
        col = base * groundAO * (ambSky * (0.68 + 0.44 * sat(h.n.y) + frontFill) + stormLight * (0.12 + 0.86 * nDotL));
        col += stormLight * 0.14 * fres * wet;
        var edge: f32 = smoothstep(0.21,0.24,abs(fract(sp.x*1.63+sp.z*1.041)*0.5-0.25));
        var joint: f32 = ridge(fract(sp.y*2.37)-0.5,0.036);
        var cement: f32 = noise2(sp.xy*31.0+sp.zy*19.0);
        col *= (0.71+0.51*cement)*(1.0-0.391*edge)*(1.0-0.411*joint);
        col += vec3f(0.031,0.056,0.014)*sq(micro)*baseMoss;
        var patina: vec4f = fieldAt(vec2f(1.446*(sp.x+sp.z),sp.y*0.181));
        var run: f32 = smoothstep(0.361,0.86,patina.x+0.381*patina.z);
        col *= mix(vec3f(1.0),vec3f(0.539,0.381,0.271),run*sat(h.tag.y*1.117));
    } else {
        var moss: vec3f = mix(vec3f(0.021, 0.037, 0.011), vec3f(0.121, 0.139, 0.047), micro);
        col = moss * (ambSky * 0.96 + stormLight * (0.26 + 0.78 * nDotL + 0.38 * fres));
    }

    var di: i32 = i32(floor(h.tag.z + 0.01));
    var r0: vec4f = textureLoad(poseTex, vec2i(0, di), 0);
    var r1: vec4f = textureLoad(poseTex, vec2i(1, di), 0);
    var beaconPos: vec3f = r0.xyz + r1.xyz * (r1.w + 0.145 * r0.w);
    var bDist: f32 = length(p - beaconPos);
    var pulse: f32 = 0.72 + 0.28 * sin(2.0 * t + f32(di) * 1.9);
    col += vec3f(0.62, 0.028, 0.010) * pulse * exp(-2.2 * bDist) * (0.25 + 0.75 * sat(dot(h.n, safeUnit(beaconPos - p))));
    var lichen: f32 = ridge(length(h.tag.xy)-0.961,0.134)*smoothstep(0.37,0.83,micro);
    if ((h.kind==1 || h.kind==2) && h.tag.y<0.0) {
        col = mix(col,vec3f(0.053,0.089,0.019)*micro,lichen);
    }
    if (h.cover<0.999) {
        var backlight: vec3f = skyBacklight(ray,t);

        col = mix(backlight*0.741,col,0.24+0.76*h.cover);
    }
    return col;
}

fn peat(p: vec3f, ray: vec3f, dist: f32, t: f32) -> vec3f {
    var material: vec4f = landAt(p.xz);
    var dx: f32 = 0.011+0.0021*dist;
    var stepX: vec2f = vec2f(dx,0.0);
    var stepZ: vec2f = stepX.yx;
    var slope: vec2f = vec2f(landAt(p.xz-stepX).x-landAt(p.xz+stepX).x,landAt(p.xz-stepZ).x-landAt(p.xz+stepZ).x);
    var n: vec3f = normalize(vec3f(slope.x,dx*2.0,slope.y));
    var uv: vec2f = p.xz+vec2f(0.537,0.839)*p.y;
    var grit: vec4f = fieldAt(uv*1.713);
    var moss: vec4f = fieldAt(uv*6.731+grit.xy*0.113);
    var fade: f32 = smoothstep(4.0,16.0,dist);
    moss.w = mix(moss.w,0.49,fade);
    grit.w = mix(grit.w,0.47,smoothstep(7.0,26.0,dist));
    var rock: f32 = sat(material.y+0.72*(0.371-n.y)+0.713*(grit.x-0.49));
    var mat: f32 = smoothstep(0.31,0.81,material.z*0.711+0.31*grit.x+0.273*moss.z);
    var nn: vec2f = (moss.yw-vec2f(0.517))*(0.491+0.571*mat);
    n = safeUnit(n+vec3f(nn.x,0.01,nn.y));
    var crack: f32 = ridge(grit.y+0.14*moss.y-0.649,0.047);
    var bed: f32 = sat(0.377+0.247*grit.y+0.657*grit.w-0.223*crack);
    var basalt: vec3f = mix(vec3f(0.009,0.014,0.017),vec3f(0.108,0.121,0.119),bed*bed);
    var green: vec3f = mix(vec3f(0.089,0.063,0.034),vec3f(0.271,0.271,0.077),mat);
    green *= (0.31+0.97*moss.x+0.473*moss.w)*(0.273+0.951*grit.z);
    var surface: vec3f = mix(green,basalt,rock);
    var diffuse: f32 = sat(dot(n,stormDir()));
    var charge: f32 = (0.441+0.559*uniforms.ion)*(0.571+0.931*stormSurges(t).x);
    var reflectDir: vec3f = reflect(ray,n);
    var specular: f32 = pow(sat(dot(reflectDir,stormDir())),31.0);
    var fresnel: f32 = sq(1.0-sat(dot(-ray,n)));
    var wet: f32 = max(rock,1.0-smoothstep(0.0,0.149,p.y));
    var valley: f32 = landAt(p.xz+vec2f(0.19,0.24)).r+landAt(p.xz-vec2f(0.19,0.24)).r-2.0*p.y;
    var ao: f32 = 1.0-0.691*smoothstep(0.0,0.56,valley);
    var sunlit: f32 = smoothstep(-0.19,0.149,p.y+0.371-landAt(p.xz+vec2f(0.464,0.676)).x);
    var lightningTint: vec3f = vec3f(0.841,1.113,0.93);
    var color: vec3f = surface*(vec3f(0.393,0.423,0.417)*(0.464+0.617*sat(n.y))+lightningTint*charge*diffuse*sunlit);
    color += lightningTint*wet*(0.117*fresnel*sat(reflectDir.y)+0.927*specular*charge*sunlit)*(0.13+0.817*grit.w);
    color += vec3f(0.087,0.094,0.037)*sq(mat)*sq(moss.w)*diffuse;
    var reflected: vec3f = vec3f(0.141,0.189,0.171)*rock*sat(reflectDir.y)*wet;
    color += reflected*(0.27+0.61*grit.y+0.26*moss.w);
    var soil: vec4f = fieldAt(p.xz*0.627);
    var moor: vec3f = mix(vec3f(0.031,0.039,0.019),vec3f(0.149,0.141,0.084),soil.x*soil.y);
    color = mix(color*ao,moor*(0.53+0.61*soil.w),smoothstep(18.0,46.0,dist));
    return color;
}
fn reedBlade(result: vec4f, local: vec2f, h: f32, d: f32, key: f32, i: i32, j: i32, t: f32, root: vec3f, spatial: bool) -> vec4f {
    var y: f32 = local.y;
    if (y<0.0 || y>1.0) { return result; }
    var wind: f32 = -0.291-0.291*key+0.211*cos(3.0*t+root.x*1.217+root.z);
    var width: f32 = 0.291+0.521*y+0.469*sq(y);
    var fan: f32 = (local.x-wind*sq(y)-0.141*y*key)/width;
    fan -= 0.193*sq(y)*sin(fan*4.71);
    if (abs(fan)>1.0) { return result; }
    var bend: f32 = sin(fan*7.0+key*17.33)+0.71*sin(fan*19.481+key*5.31+y*3.71);
    var blade: f32 = fan*(21.33+13.7*key)+key+1.417*bend*y+0.623*sin(13.771*fan+key*51.3)*sq(y);
    var id: f32 = floor(blade);
    var seed: f32 = hashCell(vec2i(vec2f(117.0*key+id,f32(j)+f32(i)*193.0)));
    var len: f32 = (0.193+0.793*fract(31.43*seed))*(1.0-0.643*sq(fan));
    if (y>len) { return result; }
    var tip: f32 = y/len;
    var span: f32 = abs(fract(blade)-0.181-0.591*fract(seed*19.91));
    var r: f32 = (0.639-0.521*tip)*(0.747+0.27*seed);
    var aa: f32 = min(0.411,7.3*d/(uniforms.resolution.y*h*width));
    if (spatial) { aa = clamp(7.3*rigFov()*d/(uniforms.resolution.y*h*width),0.00001,0.411); }
    var cov: f32 = (1.0-smoothstep(r-aa,r+aa,span))*(1.0-smoothstep(0.91,1.0,tip));
    if (cov<0.07) { return result; }
    var gold: f32 = sat(0.093*key+0.437*fract(173.41*seed)+0.417*tip);
    var straw: vec3f = mix(vec3f(0.064,0.097,0.037),vec3f(0.281,0.203,0.073),gold);
    straw *= (0.233+0.831*y)*(0.44+0.691*sq(seed));
    straw += vec3f(0.161,0.187,0.157)*sq(seed)*sq(tip)*sq(key);
    return vec4f(mix(result.rgb,straw,cov),d);
}
fn shotRushes(eye: vec3f, ray: vec3f, scene: vec4f, t: f32) -> vec4f {
    var result: vec4f = scene;
    if (ray.y>0.093 && eye.y>0.0) { return result; }
    var inv: f32 = flank(ray.z)/max(0.01,abs(ray.z));
    var limit: f32 = min(14.8,eye.z+ray.z*scene.a+0.541);
    var dx: f32 = ray.x*inv;
    var cover: vec3f = coverAt(eye,ray);
    var rows: u32 = u32(cover.x) | (u32(cover.y)<<16u);
    for (var it: i32 = 0; it<32; it++) {
        if (rows==0u) { break; }
        var j: i32 = i32(bitcast<u32>(f32(rows & (~rows+1u)))>>23u)-127;
        rows = rows & (rows-1u);
        var z: f32 = 0.577+0.439*f32(j);
        if (ray.z>0.0 && z>limit) { break; }
        if (ray.z<0.0 && z<eye.z+ray.z*scene.a-0.541) { continue; }
        var y0: f32 = eye.y+(z-eye.z+0.771)*(ray.y*inv);
        if (eye.y<0.0 && y0< -0.127) { continue; }
        var mid: f32 = eye.x+(z+0.171-eye.z)*dx;
        var ix: i32 = i32(floor(mid/0.719+24.0));
        for (var s: i32 = -1; s<=1; s++) {
            var i: i32 = ix+s;
            if (i<0 || i>=48) { continue; }
            var root: vec4f = textureLoad(grassTex,vec2i(i,j),0);
            var h: f32 = root.w;
            if (h<0.077) { continue; }
            var d: f32 = (root.z-eye.z)*inv;
            var u: f32 = eye.x+ray.x*d-root.x;
            var yGap: f32 = eye.y+ray.y*d-root.y;
            var margin: f32 = abs(ray.y)*h*1.441;
            if (abs(u)>h*1.53 || yGap< -margin || yGap>h+margin) { continue; }
            var key: f32 = hashCell(vec2i(vec2f(f32(i),f32(j))));
            var turnAmt: f32 = key*0.579-0.291;
            d += turnAmt*u*flank(ray.z)/max(0.31,abs(ray.z-turnAmt*ray.x));
            if (d<=0.0 || d>=result.a) { continue; }
            var local: vec2f = (eye.xy+ray.xy*d-root.xy)/h;
            result = reedBlade(result,local,h,d,key,i,j,t,root.xyz,false);
        }
    }
    return result;
}
// Extend the planting grid through the negative rows. Use the root
// offsets already in the atlas, with the surface height at the new site.
fn marshRoot(root: vec4f, i: i32, j: i32, key: f32) -> vec4f {
    if (j>=0 && abs(root.x)<4.77+1.13*root.z) { return root; }
    var bed: vec4f = landAt(root.xz);
    var index: vec2f = vec2f(f32(i),f32(j));
    var cluster: f32 = noise2(root.xz*1.09);
    var density: f32 = smoothstep(0.211,0.731,0.463*cluster+0.319*bed.z+0.473*key);
    var h: f32 = (0.11+0.431*density)*(1.0-0.84*bed.y)*smoothstep(-0.061,0.017,bed.x);
    h *= 0.533+0.517*hashCell(vec2i(index+vec2f(7.0,13.0)));
    h *= 1.0+0.263*(1.0-smoothstep(3.0,6.3,abs(root.z)))*smoothstep(0.67,2.37,abs(root.x));
    return vec4f(root.x,bed.x-0.046,root.z,h);
}

// Clip the ray against the marsh and then each padded row. A side view
// can cross an entire row without changing its Z coordinate at all.
fn marshRushes(eye: vec3f, ray: vec3f, scene: vec4f, t: f32) -> vec4f {
    var result: vec4f = scene;
    var inv: vec3f = vec3f(flank(ray.x),flank(ray.y),flank(ray.z))/max(abs(ray),vec3f(0.0000001));
    var slab0: vec3f = (vec3f(-18.2,0.0,-14.3)-eye)*inv;
    var slab1: vec3f = (vec3f(18.2,3.6,15.3)-eye)*inv;
    var lo: vec3f = min(slab0,slab1);
    var hi: vec3f = max(slab0,slab1);
    var first: f32 = max(0.0,max(lo.x,max(lo.y,lo.z)));
    var last: f32 = min(scene.a,min(hi.x,min(hi.y,hi.z)));
    if (first>=last) { return result; }
    var nearZ: f32 = eye.z+first*ray.z;
    var farZ: f32 = eye.z+last*ray.z;
    var lowRow: i32 = max(-32,i32(ceil((min(nearZ,farZ)-0.746-0.84)/0.439)));
    var highRow: i32 = min(31,i32(floor((max(nearZ,farZ)-0.746+0.84)/0.439)));
    var invXZ: f32 = 1.0/max(0.000000001,dot(ray.xz,ray.xz));
    for (var row: i32 = 0; row<=highRow-lowRow; row++) {
        var j: i32 = lowRow+row;
        if (ray.z<0.0) { j = highRow-row; }
        var dz: f32 = 0.746+0.439*f32(j)-eye.z;
        var a: f32 = (dz-0.84)*inv.z;
        var b: f32 = (dz+0.84)*inv.z;
        var enter: f32 = max(first,min(a,b));
        var leave: f32 = min(min(last,result.a),max(a,b));
        if (leave<=enter) { continue; }
        var x0: f32 = eye.x+ray.x*enter;
        var x1: f32 = eye.x+ray.x*leave;
        var lowCol: i32 = max(0,i32(ceil(23.515+(min(x0,x1)-1.14)/0.719)));
        var highCol: i32 = min(47,i32(floor(23.515+(max(x0,x1)+1.14)/0.719)));
        for (var col: i32 = 0; col<=highCol-lowCol; col++) {
            var i: i32 = lowCol+col;
            if (ray.x<0.0) { i = highCol-col; }
            var site: vec2i = vec2i(i,j);
            if (j<0) { site = vec2i(47-i,-1-j); }
            var root: vec4f = textureLoad(grassTex,site,0);
            if (j<0) { root = vec4f(-root.x,root.y,1.053-root.z,root.w); }
            var offset: vec2f = root.xz-eye.xz;
            var nearT: f32 = clamp(dot(ray.xz,offset)*invXZ,enter,leave);
            var gap: vec2f = offset-ray.xz*nearT;
            if (dot(gap,gap)>0.87) { continue; }
            var key: f32 = hashCell(vec2i(vec2f(f32(i),f32(j))));
            root = marshRoot(root,i,j,key);
            if (root.w<0.077 || dot(gap,gap)>sq(1.29*root.w)) { continue; }
            var rel: vec3f = eye-root.xyz;
            var turnAmt: f32 = key*0.579-0.291;
            // Intersect two leaning fans through the same root. The
            // shorter cross-fan carries the silhouette around the side.
            for (var part: i32 = 0; part<2; part++) {
                var n: vec3f = vec3f(-turnAmt,-0.12-0.073*key,1.0);
                var h: f32 = root.w;
                var seed: f32 = key;
                if (part==1) {
                    n = vec3f(1.0,0.18,-turnAmt);
                    h *= 0.717;
                    seed = fract(key+0.479);
                }
                var den: f32 = dot(n,ray);
                if (abs(den)<0.000001) { continue; }
                var d: f32 = -dot(rel,n)/den;
                if (d<=0.00001 || d>=result.a || eye.y+d*ray.y<0.0) { continue; }
                var p: vec3f = (rel+ray*d)/h;
                if (p.y<0.0 || p.y>1.0) { continue; }
                var local: vec2f = p.xy;
                if (part==1) { local = p.zy; }
                if (abs(local.x)>1.17) { continue; }
                result = reedBlade(result,local,h,d,seed,i,j,t,root.xyz,true);
            }
        }
    }
    return result;
}

fn rushes(eye: vec3f, ray: vec3f, scene: vec4f, t: f32) -> vec4f {
    var motion: f32 = relayView();
    if (motion<=0.0) { return shotRushes(eye,ray,scene,t); }
    var spatial: vec4f = marshRushes(eye,ray,scene,t);
    if (motion>=1.0) { return spatial; }
    return mix(shotRushes(eye,ray,scene,t),spatial,motion);
}

fn waterNormal(p: vec2f, t: f32) -> vec3f {
    var flow: vec2f = vec2f(0.45 * cos(2.0 * t), 0.35 * sin(2.0 * t));
    var w1: f32 = fbm4(p * vec2f(2.6, 3.8) + flow);
    var w2: f32 = noise2(p * vec2f(7.5, 11.2) - flow * 1.3 + vec2f(w1 * 1.4));
    var rip: vec2f = vec2f(w1 - 0.5, w2 - 0.5) * vec2f(0.024, 0.036);

    var cell: vec2f = floor(p * 1.35);
    var loc: vec2f = fract(p * 1.35) - vec2f(0.5);
    var id: f32 = hashCell(vec2i(cell));
    var dropC: vec2f = (vec2f(id, hashCell(vec2i(cell + vec2f(17.0, 43.0)))) - vec2f(0.5)) * 0.55;
    var age: f32 = fract(fract(uniforms.time) * 2.0 + id);
    var dv: vec2f = loc - dropC;
    var dist: f32 = length(dv);
    var ring: f32 = sin((dist - age * 0.211) * 117.0) * exp(-abs(dist - age * 0.211) * 28.0) * (1.0 - age) * smoothstep(0.0, 0.08, age);
    rip += dv/max(0.0001,dist) * (1.0-smoothstep(0.187,0.223,dist)) * ring * 0.026 * uniforms.motes;
    return normalize(vec3f(rip.x, 1.0, rip.y));
}
fn shadeWater(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var lData: vec4f = landAt(p.xz);
    var waterDepth: f32 = max(0.0, -lData.r);
    var wn: vec3f = waterNormal(p.xz, t);
    var bounce: vec3f = reflect(ray, wn);
    bounce.y = max(0.008, bounce.y);
    bounce = normalize(bounce);

    var eye: vec3f = camera();
    var mirror: vec3f = vec3f(eye.x,-eye.y,eye.z);
    var moved: f32 = relayView();
    if (moved>0.0) { mirror = mix(mirror,p-bounce*length(p-eye),moved); }
    var rh: Hit = stations(mirror,bounce,68.0,12);
    var skyRefl: vec3f = background(mirror,bounce,t);
    var reflCol: vec3f = skyRefl;
    if (rh.kind > 0) {
        var rp: vec3f = mirror + bounce * rh.t;
        var dCol: vec3f = shadeStructure(rp, bounce, rh, t);
        var rFog: f32 = 1.0 - exp(-max(0.0, rh.t - 6.0) * (0.012 + 0.020 * uniforms.veil));
        reflCol = mix(dCol, skyRefl, rFog);
    }

    for (var d: i32 = 0; d < 6; d++) {
        var r0: vec4f = textureLoad(poseTex, vec2i(0, d), 0);
        var r1: vec4f = textureLoad(poseTex, vec2i(1, d), 0);
        var bPos: vec3f = r0.xyz + r1.xyz * (r1.w + 0.145 * r0.w);
        var toB: vec3f = safeUnit(bPos - mirror);
        var diff: vec2f = vec2f((bounce.x - toB.x) * 19.16, (bounce.y - toB.y) * 1.53);
        // A reflection must point at the beacon in azimuth as well as
        // elevation. Test its sight line against the first station hit.
        if (moved>0.0) {
            var separation: f32 = length(bounce.xz-toB.xz);
            var slope: f32 = max(0.01,length(bounce.xz)+length(toB.xz));
            var azimuth: f32 = 2.0*abs(bounce.x*toB.z-bounce.z*toB.x)/slope;
            var lateral: f32 = max(azimuth,0.43*separation);
            var clearance: f32 = max(0.0,length(bPos-mirror)-rh.t-0.09*r0.w);
            diff.x = mix(abs(diff.x),19.16*lateral+0.86*clearance,moved);
        }
        var pulse: f32 = 0.72 + 0.28 * sin(2.0 * t + f32(d) * 1.9);
        var atten: f32 = 1.0 / (1.0 + 0.005 * dot(bPos - p, bPos - p));
        reflCol += vec3f(1.711, 0.034, 0.013) * pulse * atten * exp(-dot(diff, diff) * 44.0);
    }

    var sedge: vec4f = rushes(mirror,bounce,vec4f(reflCol,rh.t),t);
    reflCol = sedge.rgb;
    var nDotV: f32 = sat(dot(wn, -ray));
    var fres: f32 = mix(0.12, 0.95, pow(1.0 - nDotV, 3.2));
    var bogBottom: vec3f = vec3f(0.010, 0.018, 0.010) * (0.65 + 0.35 * exp(-waterDepth * 6.0));
    var col: vec3f = mix(bogBottom, reflCol, fres * smoothstep(0.0, 0.045, waterDepth + 0.018));

    var shore: f32 = 1.0 - smoothstep(0.0, 0.04, waterDepth);
    col = mix(col, vec3f(0.018, 0.032, 0.014), shore * 0.45);
    return col;
}

fn applyAtmosphere(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32) -> vec3f {
    var surges: vec2f = stormSurges(t);
    var flash: f32 = (0.30 + 0.70 * uniforms.ion) * (0.42 + 1.35 * surges.x + 0.48 * surges.y);
    var d: f32 = max(0.0, min(depth, 70.0) - 12.1);

    var lowMist: f32 = exp(-max(0.0, ray.y) * 7.8) * fbm4(vec2f(ray.x * 5.2 + 0.22 * cos(t), ray.y * 8.5 + 0.18 * sin(t)));
    var tau: f32 = d*(0.013+0.031*uniforms.veil)*(0.63+0.84*lowMist)*(1.0-smoothstep(0.0,0.381,ray.y));
    var fogCol: vec3f = mix(vec3f(0.174, 0.213, 0.197), vec3f(0.406, 0.549, 0.433), 0.35 + 0.45 * sat(flash * 0.55));
    var wall: f32 = 0.34+0.66*smoothstep(8.0,26.0,d);
    tau *= (1.0-smoothstep(70.0,141.0,depth))*wall;
    var arcGlow: f32 = exp(-2.8 * length(ray - stormDir()));
    fogCol += vec3f(0.29, 0.37, 0.31) * arcGlow * (0.20 + 0.52 * flash);
    var outCol: vec3f = mix(col, fogCol, 1.0 - exp(-tau));

    // Crisp compact ruby obstruction beacon halos (scale-witness detail).
    for (var i: i32 = 0; i < 6; i++) {
        var r0: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
        var r1: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
        var bPos: vec3f = r0.xyz + r1.xyz * (r1.w + 0.145 * r0.w);
        var toB: vec3f = bPos - eye;
        var bDist: f32 = length(toB);
        var bDir: vec3f = toB / max(0.001, bDist);
        var angDist: f32 = length(ray - bDir) * bDist;
        var vis: f32 = smoothstep(bDist - 0.55, bDist - 0.02, depth);
        if (angDist>r0.w*1.16) { continue; }
        var pulse: f32 = 0.72 + 0.28 * sin(2.0 * t + f32(i) * 1.9);
        var radScale: f32 = 0.047 * r0.w;
        var halo: f32 = exp(-angDist / max(0.045, radScale * 0.35)) * 1.65 + 0.18 * exp(-angDist / max(0.14, radScale * 1.6));
        outCol += vec3f(2.441, 0.037, 0.018) * pulse * halo * vis * (0.65 + 0.55 * uniforms.veil);
    }

    var horizon: f32 = relayView()*smoothstep(65.0,135.0,depth);
    if (depth<140.0 && horizon>0.0) {
        outCol = mix(outCol,background(eye,ray,t),horizon);
    }
    return outCol;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);

    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(depthTex,0)));
    var surface: vec4f = textureLoad(depthTex,pixel,0);
    var landT: f32 = surface.x;
    var dishHit: Hit = stations(eye,ray,landT,0);
    var hitWater: bool = surface.y>0.5 && dishHit.kind==0;
    var depth: f32 = 160.0;
    var col: vec3f = vec3f(0.0);
    if (hitWater) {
        depth = landT;
        col = shadeWater(eye + ray * landT, ray, t);
    } else if (dishHit.kind==0 && (landT<67.8 || (surface.z>0.5 && landT<140.0))) {
        depth = landT;
        col = peat(eye+ray*landT,ray,landT,t);
    } else if (dishHit.kind > 0) {
        depth = dishHit.t;
        col = shadeStructure(eye + ray * dishHit.t, ray, dishHit, t);
    } else {
        depth = 160.0;
        col = background(eye,ray,t);
    }

    var sedge: vec4f = rushes(eye,ray,vec4f(col,depth),t);
    depth = sedge.a;
    col = applyAtmosphere(eye, ray, sedge.rgb, depth, t);
    return vec4f(max(col, vec3f(0.0)), depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
