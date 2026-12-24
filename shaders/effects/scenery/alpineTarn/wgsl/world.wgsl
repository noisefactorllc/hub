// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    snow: f32,
    clarity: f32,
    ripples: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rangeTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var groveTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

fn surveyColumn(angle: f32) -> f32 {
    if (abs(angle)<=1.05) { return 321.0+(angle/2.10+0.5)*1152.0; }
    return 897.0+sign(angle)*(576.0+(abs(angle)-1.05)*(320.0/(3.14159265-1.05)));
}

#include "shared/sceneryHash.wgsl"

fn tarnCenterX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

fn sunVector() -> vec3f {
    return normalize(vec3f(-0.76,0.28,-0.58));
}

// Directional radiance is shared between transmission through the air
// and specular lake rays. Angular coordinates keep sampling continuous at
// the vanishing line, including at portrait aspect ratios.
fn surveyOffset() -> vec3f {
    if (!rigChanged()) { return vec3f(0.0); }
    var t: f32 = fract(uniforms.time)*TAU;
    var scroll: f32 = fract(uniforms.travel)*24.0;
    var driftX: f32 = (uniforms.drift-0.5)*1.15+0.14*sin(t);
    var eye: vec3f = vec3f(tarnCenterX(scroll)+driftX,1.39+(uniforms.altitude-0.5)*0.62+0.025*cos(t),scroll);
    var lookAt: vec3f = vec3f(tarnCenterX(scroll+12.0)+driftX*0.35,1.38+(uniforms.altitude-0.5)*0.24,scroll+14.0);
    var fwd: vec3f = normalize(lookAt-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    return rigOrigin(vec3f(0.0),right,up,fwd,5.0);
}

fn cirqueUV(d: vec3f) -> vec2f {
    var bearing: f32 = atan2(d.x,d.z);
    var elevation: f32 = asin(clamp(d.y,-1.0,1.0));
    elevation += atan(max(0.0,surveyOffset().y)/60.0);
    return vec2f(surveyColumn(bearing),(sqrt(max(0.0,0.366025+2.30*(elevation+0.022)))-0.605)/1.15);
}

fn distantLight(d: vec3f) -> vec3f {
    if (d.y>0.9999) { return vec3f(0.017,0.050,0.159); }
    var pos: vec2f = clamp(cirqueUV(d)*vec2f(1.0,344.0)-vec2f(0.5),vec2f(0.0),vec2f(1792.999,342.999));
    var i: vec2i = vec2i(pos);
    var f: vec2f = fract(pos);
    var rangeLight: vec3f = mix(mix(textureLoad(rangeTex,i,0).rgb,textureLoad(rangeTex,i+vec2i(1,0),0).rgb,f.x),
               mix(textureLoad(rangeTex,i+vec2i(0,1),0).rgb,textureLoad(rangeTex,i+vec2i(1,1),0).rgb,f.x),f.y);
    var top = 0.985;
    if (rigChanged()) { top = sin(1.155-atan(max(0.0,surveyOffset().y)/60.0)); }
    var blendStart = 0.80;
    if (rigChanged()) { blendStart = top-0.115; }
    return mix(rangeLight,vec3f(0.017,0.050,0.159),smoothstep(blendStart,top,d.y));
}

fn outcrop(p: vec2f) -> vec2f {
    // Bend the survey back into the rocky shelf beyond the last firs.
    // Phase the turns along the lake so the two banks do not mirror.
    var span = abs(p.x)-14.28;
    if (!rigChanged() || span<=0.0) { return p; }
    var ramp = smoothstep(0.0,6.0,span);
    var drift = ramp*(0.61*sin(p.y*0.2617994)+0.22*sin(span*0.31+p.y*0.7853982));
    var x = 14.28-2.39*(1.0-cos(span/2.39+drift));
    var z = p.y+ramp*(0.37*p.x+2.48*sin(0.29*p.x+0.5235988*p.y));
    return vec2f(sign(p.x)*x,z);
}

fn bedSurvey(xz: vec2f) -> vec4f {
    var bank = outcrop(xz);
    var u: f32 = clamp((bank.x+14.4)/0.045-0.5,0.0,638.999);
    var v: f32 = clamp(wrapMod(bank.y/0.0375-0.5,640.0),0.0,639.99994);
    var ix: i32 = i32(u);
    var iy: i32 = i32(v);
    var jy: i32 = (iy+1)%640;
    return mix(mix(textureLoad(bedTex,vec2i(ix,iy),0),textureLoad(bedTex,vec2i(ix+1,iy),0),fract(u)),
               mix(textureLoad(bedTex,vec2i(ix,jy),0),textureLoad(bedTex,vec2i(ix+1,jy),0),fract(u)),fract(v));
}

fn traceBank(eye: vec3f, dir: vec3f, limit: f32, shortest: f32) -> f32 {
    var t: f32 = 0.008;
    var prev: f32 = 0.0;
    // Skip the empty space above the highest bank.
    if (rigChanged() && eye.y>5.4 && dir.y<0.0) {
        t = max(t,(eye.y-5.4)/(-dir.y));
        prev = t;
    }
    var startT: f32 = t-0.008;
    for (var i: i32 = 0; i < 68; i++) {
        if (t>=limit) { break; }
        var p: vec3f = eye+t*dir;
        if ((abs(p.x)>14.28 && (!rigChanged() || dir.y>=0.0)) || (p.y>5.4 && dir.y>=0.0)) { break; }
        var uvBank = outcrop(p.xz);
        var texel: vec2f = vec2f(clamp((uvBank.x+14.4)/0.045,0.0,639.0),clamp(wrapMod(uvBank.y/0.0375,640.0),0.0,639.99994));
        var h: f32 = textureLoad(bedTex,vec2i(texel),0).x;
        if (p.y-h < 0.18) { h = bedSurvey(p.xz).x; }
        var gap: f32 = p.y-h;
        if (gap<0.0) {
            var a: f32 = prev;
            var b: f32 = t;
            for (var j: i32 = 0; j < 6; j++) {
                var m: f32 = 0.5*(a+b);
                var testPoint: vec3f = eye+dir*m;
                if (testPoint.y<bedSurvey(testPoint.xz).x) { b = m; } else { a = m; }
            }
            return b;
        }
        prev = t;
        var axis: f32 = abs(p.x);
        if (axis<2.30) { axis = abs(p.x-tarnCenterX(p.z)); }
        var skip: f32 = max(0.0,1.38-axis)/max(0.055,abs(dir.x)+0.35*abs(dir.z));
        if (dir.y<0.0) { skip = min(skip,p.y/(-dir.y)); }
        t += max(skip,max(shortest+0.009*(t-startT),0.45*gap));
    }
    return limit;
}

// Wind-bent flower spikes rooted in the same relief as the granite.
// Clip each projected stem against the first rock on the view ray.
fn lupines(p: vec3f, dir: vec3f, depth: f32, base: vec3f) -> vec3f {
    if (p.y<0.025 || p.y>1.55 || depth>12.5) { return base; }
    var dotXZ: f32 = dot(dir.xz,dir.xz);
    var spread: f32 = smoothstep(0.36,0.71,nm_scenery_mapped_noise(p.xz*vec2f(0.92,0.875),21.0));
    if (spread<0.03) { return base; }
    var grid: vec2f = floor(p.xz*6.0);
    var aa: f32 = 0.002+0.00082*depth;
    var col: vec3f = base;
    var front: f32 = 0.05;
    for (var j: i32 = 0; j < 12; j++) {
        var cell: vec2f = grid+vec2f(f32(j%3)-1.0,1.0-f32(j/3));
        var id: vec2f = vec2f(cell.x,wrapMod(cell.y,144.0));
        var h: f32 = nm_scenery_hash(vec2i(round((id+vec2f(7.3,91.45))*100.0)));
        var k: f32 = nm_scenery_hash(vec2i(round((id+vec2f(17.14,26.63))*100.0)));
        if (k<0.28) { continue; }
        var center: vec2f = (cell+vec2f(0.04)+vec2f(h,k)*0.92)/6.0;
        var d: f32 = dot(center-p.xz,dir.xz)/max(dotXZ,0.01);
        if (d>front) { continue; }
        var off: vec2f = p.xz+dir.xz*d-center;
        if (dot(off,off)>0.0031) { continue; }
        var soil: vec4f = bedSurvey(center);
        if (soil.x<0.05 || soil.z<0.41) { continue; }
        var height: f32 = (0.058+0.19*h)*(0.65+0.47*k);
        var u: f32 = (p.y+dir.y*d-soil.x)/height;
        if (u<0.0 || u>=1.0) { continue; }
        var bend: f32 = (0.014*sin(2.0*fract(uniforms.time)*TAU+center.x*0.84+center.y*TAU*0.25)+0.016*(h-0.5))*u*u;
        var r: f32 = length(off-vec2f(bend,0.0));
        var petal: f32 = smoothstep(0.49,0.64,u)*(1.0-smoothstep(0.76,1.0,u));
        var lobe: f32 = 0.66+0.34*cos(73.0*u+13.0*k);
        var width: f32 = 0.002+0.020*petal*lobe;
        var cover: f32 = (1.0-smoothstep(width-aa,width+aa,r))*spread*(1.0-smoothstep(7.5,12.5,depth));
        var bloomCol: vec3f = mix(vec3f(0.052,0.025,0.094),vec3f(0.145,0.063,0.249),h*lobe);
        var stem: vec3f = mix(vec3f(0.035,0.068,0.010),bloomCol,smoothstep(0.48,0.60,u));
        col = mix(col,stem,cover);
        if (cover>0.62) { front = d; }
    }
    return col;
}

fn rockLight(p: vec3f, dir: vec3f, dist: f32) -> vec3f {
    var layer: vec4f = bedSurvey(p.xz);
    var epsilon: f32 = min(0.136,0.016+0.0021*dist);
    var edge: vec2f = vec2f(epsilon,0.0);
    var n: vec3f = normalize(vec3f(bedSurvey(p.xz-edge).x-bedSurvey(p.xz+edge).x,2.0*epsilon,
                           bedSurvey(p.xz-edge.yx).x-bedSurvey(p.xz+edge.yx).x));
    var q: vec2f = vec2f(2.8*p.x+0.92*p.y,p.z*3.0);
    var salt: f32 = nm_scenery_mapped_noise(q*10.0,720.0);
    var mica: f32 = nm_scenery_mapped_noise(q*26.0,1872.0);
    var grain: f32 = nm_scenery_mapped_noise(q*4.0,288.0);
    var fissure: f32 = nm_scenery_mapped_noise(q*vec2f(2.6,0.5)+vec2f(0.28*grain,0.0),36.0);
    var dust: f32 = nm_scenery_mapped_noise(vec2f(137.0*p.x+95.0*p.y,121.0*p.z),2904.0);
    var quartz: f32 = nm_scenery_mapped_noise(vec2f(29.0*p.x+11.0*p.y,53.0*p.z),1272.0);
    // Fade unresolved grit into the mean albedo as the viewing footprint grows.
    var footprint: f32 = dist/(max(1.0,min(uniforms.resolution.x,uniforms.resolution.y))*max(0.22,abs(dot(dir,n))));
    dust = mix(dust,0.5,smoothstep(0.002,0.009,footprint));
    mica = mix(mica,0.5,smoothstep(0.004,0.014,footprint));
    quartz = mix(quartz,0.5,smoothstep(0.006,0.022,footprint));
    salt = mix(salt,0.5,smoothstep(0.012,0.034,footprint));
    var joint: f32 = abs(2.0*nm_scenery_mapped_noise(vec2f(9.8*p.x-3.5*p.y,7.25*p.z+0.36*grain),174.0)-1.0);
    var mineral: f32 = (0.48+0.70*grain+0.56*salt)*(0.39+0.74*mica+0.43*dust);
    var tone: f32 = (0.35+layer.y*0.42+0.36*quartz)*min(1.58,mineral);
    var crack: f32 = mix(0.28,1.0,smoothstep(0.015,0.12,joint));
    tone *= crack;
    var inclusion: f32 = smoothstep(0.72,0.93,0.85*mica+0.15*grain);
    var band: f32 = 1.0-smoothstep(0.01,0.10,abs(fissure-0.62));
    var moisture: f32 = 1.0-smoothstep(0.0,0.088+0.039*grain,p.y);
    var moss: f32 = smoothstep(0.49,0.74,layer.z+0.21*grain-0.23*layer.w+0.12*n.y-0.21)*(1.0-moisture);
    var stone: vec3f = mix(vec3f(0.062,0.084,0.125),vec3f(0.265,0.251,0.229),smoothstep(0.4,0.95,layer.y));
    stone *= tone*(0.68+0.45*grain+0.70*inclusion+0.18*band);
    stone = mix(stone,vec3f(0.063,0.093,0.032)*(0.12+0.64*grain+0.62*dust)*mineral,moss);
    var lightDir: vec3f = sunVector();
    var ao: f32 = smoothstep(0.0,0.09,layer.w)*0.68+0.32;
    var concavity: f32 = 0.25*(bedSurvey(p.xz+vec2f(0.085,0.0)).x+bedSurvey(p.xz-vec2f(0.085,0.0)).x+
                            bedSurvey(p.xz+vec2f(0.0,0.085)).x+bedSurvey(p.xz-vec2f(0.0,0.085)).x)-p.y;
    ao *= 0.46+0.54*(1.0-smoothstep(-0.034,0.024,concavity));
    var over: f32 = bedSurvey(p.xz+lightDir.xz*0.39).x-p.y-0.39*lightDir.y;
    ao *= 0.44+0.56*(1.0-smoothstep(-0.13,0.15,over));
    var micro: vec3f = normalize(n+vec3f(salt-0.5,grain-0.5,mica-0.5)*(0.48-0.22*moisture));
    var lambert: f32 = sat(dot(micro,lightDir));
    var fill: vec3f = vec3f(0.20,0.285,0.41)*(0.33+0.67*sat(micro.y));
    var col: vec3f = stone*(fill+vec3f(0.26,0.19,0.125)*lambert)*(0.52+0.48*ao);
    var rim: f32 = 0.02+0.53*pow(1.0-sat(dot(micro,-dir)),4.0);
    var sky: vec3f = vec3f(0.078,0.129,0.21)*smoothstep(-0.1,0.58,reflect(dir,micro).y);
    if (p.y>0.0) { col = mix(col*(1.0-0.43*moisture),sky,moisture*rim); }
    else {
        var gritUV: vec2f = p.xz*vec2f(18.0,16.0);
        var noisy: f32 = nm_scenery_mapped_noise(gritUV*0.5,192.0);
        var size: f32 = smoothstep(0.60,0.94,noisy+0.18*grain);
        var ridge: f32 = smoothstep(0.02,0.062,layer.w);
        var bright: f32 = 0.13+0.84*layer.y+0.60*salt;
        var chips: vec3f = mix(vec3f(0.019,0.023,0.026),vec3f(0.11,0.103,0.094),size)*bright;
        col = mix(chips,col*(0.67+1.68*ao),0.32+0.68*ridge);
        col *= vec3f(1.12,1.04,0.89)*(0.36+0.85*ao);
    }
    if (p.y>0.0) { col = lupines(p,dir,dist,col); }
    return col;
}

// Integrate the closest half of each 3D crown, ordered front to back.
// The cylinder is clipped to the same terrain hit as the main view.
fn bankFirs(eye: vec3f, dir: vec3f, depth: f32, path: f32, back: vec3f) -> vec3f {
    var speed: f32 = abs(dir.x);
    if (speed<0.12 || path>17.0 || (dir.y>0.0 && eye.y>6.75)) { return back; }
    var bound: f32 = min(19.0-path,depth);
    var cur: f32 = max(0.0,(4.1-abs(eye.x))/speed);
    if (path<0.0 && eye.y>6.75) { cur = max(cur,(eye.y-6.75)/max(0.0001,-dir.y)); }
    if (cur>=bound) { return back; }
    var cell: vec2f = floor((eye.xz+dir.xz*cur)/1.50);
    var stepDir: vec2f = 2.0*step(vec2f(0.0),dir.xz)-vec2f(1.0);
    var stride: vec2f = vec2f(1.5)/max(vec2f(0.0001),abs(dir.xz));
    var edge: vec2f = (cell+max(vec2f(0.0),stepDir))*1.5;
    var nextEdge: vec2f = (edge-eye.xz)/(stepDir*max(abs(dir.xz),vec2f(0.0001)));
    var invD: f32 = 1.0/max(0.0001,dot(dir.xz,dir.xz));
    var trans: f32 = 1.0;
    var result: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j < 20; j++) {
        if (cur>=bound || trans<0.025 || cell.x < -9.0 || cell.x >= 9.0) { break; }
        var tree: vec4f = textureLoad(groveTex,vec2i(i32(cell.x)+9,i32(wrapMod(cell.y,16.0))),0);
        if (tree.w>0.0 && eye.y+dir.y*cur<tree.y+tree.w+1.65*abs(dir.y)) {
            var center: vec2f = tree.xz+vec2f(0.0,24.0*floor(cell.y/16.0));
            var delta: vec2f = center-eye.xz;
            var mid: f32 = dot(delta,dir.xz)*invD;
            var perp: vec2f = mid*dir.xz-delta;
            var shift: vec2f = abs(center-1.5*(cell+vec2f(0.5)));
            var rad: f32 = min(0.74-max(shift.x,shift.y),tree.w*0.205);
            var h2: f32 = rad*rad-dot(perp,perp);
            if (h2>0.0) {
                var chord: f32 = sqrt(h2*invD);
                var k: f32 = fract(tree.w*14.167);
                var fade: f32 = 1.0-smoothstep(12.0,19.0,path+mid);
                for (var i: i32 = 0; i < 4; i++) {
                    var travelD: f32 = mid+chord*(f32(i)-1.55)*0.50;
                    var y: f32 = eye.y+travelD*dir.y-tree.y;
                    if (travelD>=bound || y<0.0 || y>=tree.w) { continue; }
                    var height: f32 = y/tree.w;
                    var q: vec2f = dir.xz*travelD-delta;
                    var r: f32 = length(q);
                    var branch: f32 = y*4.65+1.87*r+2.4*k;
                    var rot: f32 = atan2(q.y,q.x+0.00001);
                    var lobe: f32 = 0.81+0.18*sin(7.0*rot+2.40*floor(branch));
                    var turf: f32 = nm_scenery_noise(vec2f(q.x*8.2+q.y*5.3,y*16.0+3.0*k));
                    var crown: f32 = lobe*rad*pow(1.0-height,0.73)*(1.0-0.38*fract(branch))+(turf-0.50)*0.14;
                    var width: f32 = max(0.027*(1.0-height),crown*smoothstep(0.0,0.16,height));
                    var alpha: f32 = (1.0-smoothstep(width-0.058,width+0.043,r))*fade;
                    var pine: vec3f = mix(vec3f(0.0017,0.004,0.006),vec3f(0.026,0.052,0.033),sat(0.12+0.32*turf+0.25*k+0.36*height));
                    var key: f32 = sat(dot(q,sunVector().xz)/max(0.01,r));
                    pine *= 0.32+0.44*turf+0.78*key*height;
                    result += pine*alpha*trans;
                    trans *= 1.0-alpha;
                }
            }
        }
        if (nextEdge.x<nextEdge.y) {
            cur = nextEdge.x;
            nextEdge.x += stride.x;
            cell.x += stepDir.x;
        } else {
            cur = nextEdge.y;
            nextEdge.y += stride.y;
            cell.y += stepDir.y;
        }
    }
    return result+back*trans;
}

// Intersect a periodic capillary wave field before tracing the reflected bank
// and the refracted gravel. Derivatives come from the same displaced surface.
fn rippleField(p: vec2f, t: f32) -> vec3f {
    var t1: f32 = dot(vec2f(1.43,TAU*0.5),p)-t;
    var t2: f32 = dot(vec2f(-5.81,TAU*1.25),p)+t*2.0;
    var t3: f32 = dot(vec2f(14.6,TAU*2.125),p)+t*3.0;
    var t4: f32 = dot(vec2f(-9.2,TAU*3.625),p)-t*4.0;
    var phase: vec4f = vec4f(t1,t2,t3,t4);
    var a: vec4f = vec4f(0.0035,0.00081,0.00034,0.00029)*(0.050+0.53*uniforms.ripples);
    var grad: vec4f = a*cos(phase);
    return vec3f(dot(a,sin(phase)),dot(grad,vec4f(1.43,-5.81,14.6,-9.2)),dot(grad,TAU*vec4f(0.5,1.25,2.125,3.625)));
}

// The lake from the ray it mirrors and the gravel under it. Both carry in
// alpha how far their ray went.
fn waterLight(p: vec3f, dir: vec3f, d: f32, t: f32, n: vec3f, shore: vec4f, gravel: vec4f) -> vec3f {
    var reflected: vec3f = reflect(dir,n);
    var env: vec3f = distantLight(reflected);
    if (shore.a<17.0-d) { env = mix(shore.rgb,env,smoothstep(8.0,17.0,d+shore.a)); }
    env = bankFirs(p+0.006*n,reflected,shore.a,d,env);
    var deep: vec3f = vec3f(0.005,0.031,0.032);
    var body: vec3f = deep;
    var clarityAmt: f32 = 0.63+sat(uniforms.clarity);
    if (d<12.8) {
        var q: vec3f = p+gravel.a*refract(dir,n,0.75019);
        var convergence: f32 = nm_scenery_mapped_noise(vec2f(3.1*q.x+0.12*cos(t),3.0*q.z+0.08*sin(t)),72.0);
        var focus: f32 = sq(1.0-smoothstep(0.014,0.128,abs(convergence-0.54)));
        var absorb: vec3f = exp(-vec3f(1.14,0.58,0.67)*gravel.a/clarityAmt);
        body = mix(deep,gravel.rgb*(0.79+0.24*focus),absorb);
    }
    var nv: f32 = sat(dot(-dir,n));
    var fresnel: f32 = 0.0204+0.9796*pow(1.0-nv,5.0);
    var mirror: f32 = smoothstep(3.0,6.7,d);
    var reflectedLight: vec3f = env*vec3f(0.57,0.68,0.66);
    return mix(body,reflectedLight,mix(0.38*fresnel,max(fresnel,0.83),mirror));
}

fn draw(uv: vec2f) -> vec4f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var t: f32 = fract(uniforms.time)*TAU;
    var scroll: f32 = fract(uniforms.travel)*PERIOD_Z;
    var driftX: f32 = (uniforms.drift-0.5)*1.15+0.14*sin(t);
    var eye: vec3f = vec3f(tarnCenterX(scroll)+driftX,1.39+(uniforms.altitude-0.5)*0.62+0.025*cos(t),scroll);
    var lookAt: vec3f = vec3f(tarnCenterX(scroll+12.0)+driftX*0.35,1.38+(uniforms.altitude-0.5)*0.24,scroll+14.0);
    var fwd: vec3f = normalize(lookAt-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var dir: vec3f = normalize(fwd*0.94+right*film.x+up*film.y);
    var railY: f32 = eye.y;
    var under: bool = false;
    var upward: f32 = 0.0;
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,5.0);
        dir = normalize(rigDirection(fwd*0.94+rigFov()*(right*film.x+up*film.y),right,up,fwd));
        under = eye.y<rippleField(eye.xz,t).x;
        if (under) {
            // Under the surface the interface is visible only within
            // the refraction cone. Outside it the gravel reflects back.
            upward = min(80.0,-min(eye.y,-0.0001)/max(0.0001,dir.y));
            if (dir.y>0.0001) {
                upward = max(0.0,(rippleField(eye.xz+dir.xz*upward,t).x-eye.y)/dir.y);
            }
        } else if (eye.y<bedSurvey(eye.xz).x) { return vec4f(0.005,0.010,0.016,1.0); }
    }
    // Measure fading from the rail altitude on descent. The rock,
    // water and needles must all cross the same visibility interval.
    var extra: f32 = 0.0;
    if (rigChanged() && dir.y<0.0) { extra = max(0.0,eye.y-railY)/max(0.05,-dir.y); }
    var plane: f32 = max(0.0,eye.y)/max(-dir.y,0.001);
    if (plane<32.0 && dir.y< -0.0001) {
        var q: vec3f = eye+dir*plane;
        plane = max(0.0,(eye.y-rippleField(q.xz,t).x)/(-dir.y));
    }
    var limit: f32 = min(plane,17.0+extra);
    var shortest: f32 = 0.032;
    var before: f32 = -extra;
    if (under) {
        limit = min(upward,17.0);
        shortest = 0.018;
        before = 0.0;
    }
    // The view, then what the lake mirrors and the gravel under it: each one a
    // walk over the banks and a look at the rock, by one call. Under water the
    // second ray is the one that the surface throws back. Direct3D would write
    // out a loop whose length it knows.
    var start: vec3f = eye;
    var way: vec3f = dir;
    var p: vec3f = eye;
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var away: f32 = 0.0;
    var solid: f32 = 0.0;
    var land: bool = false;
    var twice: bool = false;
    var rock: vec3f = vec3f(0.0);
    var shore: vec4f = vec4f(0.0);
    var gravel: vec4f = vec4f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var hit: f32 = traceBank(start,way,limit,shortest);
        var met: bool = hit<limit;
        var seen: vec4f = vec4f(0.0,0.0,0.0,hit);
        if (met || i==2 || (i==1 && under)) { seen = vec4f(rockLight(start+way*hit,way,max(0.0,before+hit)),hit); }
        if (i==0) {
            solid = hit;
            land = met;
            rock = seen.rgb;
            before = hit;
            if (under) {
                twice = !met && dir.y>0.0 && upward<17.0;
                if (!twice) { break; }
                p = eye+dir*upward;
                var wave: vec3f = rippleField(p.xz,t);
                n = normalize(vec3f(wave.y,-1.0,wave.z));
                start = p;
                way = reflect(dir,n);
                limit = 3.0;
                shortest = 0.015;
            } else {
                twice = dir.y<0.0 && (!land || solid>8.0+extra);
                if (!twice) { break; }
                var d: f32 = min(plane,128.0+extra);
                p = eye+d*dir;
                away = max(0.0,d-extra);
                var ripple: vec3f = rippleField(p.xz,t);
                var attenuation: f32 = 1.0-0.86*smoothstep(2.0,10.0,away);
                n = normalize(vec3f(-ripple.y*attenuation,1.0,-ripple.z*attenuation));
                start = p+0.006*n;
                way = reflect(dir,n);
                limit = max(0.0,17.0-away);
                shortest = 0.044;
                before = away;
            }
        } else if (i==1) {
            shore = seen;
            if (under || away>=12.8) { break; }
            start = p;
            way = refract(dir,n,0.75019);
            limit = 1.45;
            shortest = 0.015;
        } else { gravel = seen; }
    }
    if (under) {
        var light: vec3f = rock;
        if (twice) {
            light = 0.47*shore.rgb;
            var skyRay: vec3f = refract(dir,n,1.333);
            if (dot(skyRay,skyRay)>0.5) {
                light = mix(light,distantLight(skyRay),0.98*(1.0-pow(1.0-clamp(skyRay.y,0.0,1.0),5.0)));
            }
        }
        var filterLight: vec3f = exp(-vec3f(0.76,0.27,0.17)*solid);
        return vec4f(mix(vec3f(0.004,0.037,0.046),light,filterLight),1.0);
    }
    var col: vec3f = vec3f(0.0);
    if (!land || solid>8.0+extra) {
        if (dir.y<0.0) {
            var d: f32 = min(plane,128.0+extra);
            col = waterLight(p,dir,away,t,n,shore,gravel);
            if (d>20.0+extra) {
                var haze: f32 = smoothstep(20.0,120.0,d-extra)*uniforms.mist;
                col = mix(col,distantLight(vec3f(dir.x,0.0001,dir.z)),0.54*haze);
            }
        } else { col = distantLight(dir); }
    }
    if (land) { col = mix(rock,col,smoothstep(8.0,17.0,solid-extra)); }
    col = bankFirs(eye,dir,solid,-extra,col);
    if (extra>0.0) {
        // Project the cirque down to its foot. Let the lake and the
        // descending forest meet it through the same aerial perspective.
        let lift = max(0.0,eye.y-railY);
        let depression = atan(lift/60.0);
        let angle = asin(clamp(-dir.y,0.0,1.0));
        let band = smoothstep(0.0,3.0,lift);
        let reach = min(plane,solid)*length(dir.xz);
        let veil = smoothstep(15.0,86.0,reach)*band;
        let air = mix(vec3f(0.46,0.58,0.68),vec3f(0.26,0.36,0.42),smoothstep(0.08,0.76,angle));
        col = mix(col,air,0.58*veil);
        if (angle<depression+0.021) {
            let edge = smoothstep(0.38*depression,depression+0.021,angle);
            col = mix(col,distantLight(dir),band*(1.0-edge));
        }
    }
    return vec4f(max(col,vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
