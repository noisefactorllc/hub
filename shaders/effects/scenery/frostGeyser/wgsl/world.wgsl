// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunrise: f32,
    eruption: f32,
    wind: f32,
    steam: f32,
    frost: f32,
    clarity: f32,
    ripples: f32,
    flurries: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;
@group(0) @binding(2) var peaksTex: texture_2d<f32>;
@group(0) @binding(3) var cornersTex: texture_2d<f32>;
@group(0) @binding(4) var blockTex: texture_2d<f32>;
@group(0) @binding(5) var mistTex: texture_2d<f32>;

fn cellIndex(p: vec2f) -> vec2i {
    return vec2i(i32(p.x),i32(p.y));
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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2f(0.0,1.0))),hashCell(cellIndex(i+vec2f(1.0))),f.x),f.y);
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
fn bell(a: f32) -> f32 { return exp(-a*a); }


@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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
    return vec3f(3.16*(uniforms.travel-0.5)+0.34*sin(2.0*t),1.285+0.721*uniforms.altitude,1.49*(uniforms.approach-0.5)+0.066);
}
fn vistaShift() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),9.0);
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var yaw: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.5*length(vistaShift())+1.93*max(yaw,roll)+abs(rigFov()-1.0));
}

// Keep the central orbit at the authored focal distance, then ease
// the flight into the far terraces before reaching the edge of the map.
fn flight() -> vec3f {
    var anchor: vec3f = authoredEye();
    var drift: vec3f = vistaShift();
    var span: f32 = length(drift.xz);
    var tail: f32 = max(0.0,span-18.0);
    var rangeEnd: f32 = 23.0+12.0*smoothstep(0.71,0.986,drift.z/max(0.001,span));
    var reach: f32 = span-tail+tail/(1.0+tail/(rangeEnd-18.0));
    var shift: vec2f = drift.xz*(reach/max(0.000001,span));
    var up: f32 = max(0.0,drift.y);
    var down: f32 = min(0.0,drift.y);
    var y: f32 = anchor.y+up/sqrt(1.0+up*up/585.0)+down/(1.0-down/(anchor.y-0.62));
    return vec3f(anchor.x+shift.x,y,anchor.z+shift.y);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.56,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.36);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(t)-0.008*sin(t*3.0));
    var yz: vec2f = turn(vec2f(p.y,0.974-0.19*tall),0.097+0.113*uniforms.altitude+0.021*cos(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.193*(uniforms.travel-0.5)+0.044*sin(t)-0.261*tall);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}



// Keep the original fractional coordinates for interpolation. Offset the row
// only in integer texture space so the new ground cannot round the old grid.
fn terrainUV(p: vec2f) -> vec2f {
    var x: f32 = p.x-(5.0/6.0)*(min(p.x+9.152,0.0)+max(p.x-10.816,0.0));
    var z: f32 = p.y-(4.6/5.6)*max(p.y-13.312,0.0);
    if (p.y < -4.992) { z = -4.992+(p.y+4.992)/7.2; }
    return clamp(vec2f(x,z)/0.026+vec2f(608.0,64.0),vec2f(0.0,-512.0),vec2f(1278.999,1022.999));
}

fn terrainMargin(p: vec2f) -> f32 {
    return min(min(p.x+48.8,50.45-p.x),min(p.y+76.65,78.0-p.y));
}

fn field(p: vec2f) -> vec4f {
    var q: vec2f = terrainUV(p);
    var b: vec2i = vec2i(floor(q))+vec2i(0,512);
    var f: vec2f = fract(q);
    var lo: vec4f = mix(textureLoad(basinTex,b,0),textureLoad(basinTex,b+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(basinTex,b+vec2i(0,1),0),textureLoad(basinTex,b+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn surfaceHeight(p: vec2f) -> f32 {
    var t: vec2f = terrainUV(p);
    var h: vec4f = textureLoad(cornersTex,vec2i(floor(t))+vec2i(0,512),0);
    var f: vec2f = fract(t);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Use the upper envelope for air and the bare mineral floor for refracted rays.
fn trace(eye: vec3f, rd: vec3f, start: f32, maxD: f32, liquid: bool) -> f32 {
    var d: f32 = start;
    if (eye.y > 11.0) {
        if (rd.y >= 0.0 || eye.y+rd.y*maxD > 11.0) { return 160.0; }
        d = max(d,(eye.y-11.0)/(-rd.y));
    }
    var dx: f32 = 1.0/max(abs(rd.x),0.000001);
    var dz: f32 = 1.0/max(abs(rd.z),0.000001);
    var nearEdge: vec2f = step(vec2f(0.0),rd.xz);
    var invXZ: f32 = 1.0/max(0.1,max(abs(rd.x),abs(rd.z)));
    var slope: f32 = min(0.0,rd.y)*invXZ;
    var moved: bool = rigChanged();
    var budget: i32 = 384;
    if (moved) { budget = 3072; }
    for (var i: i32 = 0; i < budget; i++) {
        var p: vec3f = eye+rd*d;
        if (d > maxD || (p.y > 11.0 && rd.y >= 0.0) || terrainMargin(p.xz) < 0.0) { break; }
        var texel: vec2f = terrainUV(p.xz);
        // At an exact boundary, a reversed ray travels into the preceding
        // cell. Use its spacing and peak envelope, including at grid seams.
        var back: vec2f = vec2f(0.0);
        if (moved) { back = (vec2f(1.0)-nearEdge)*step(fract(texel),vec2f(0.0))*step(vec2f(1.0,-511.0),floor(texel)); }
        var vtx: vec2i = vec2i(floor(texel)-back)+vec2i(0,512);
        var cell: vec2i = vtx/vec2i(8);
        var high: f32 = 0.0;
        if (liquid) {
            var cap: vec4f = textureLoad(peaksTex,cell,0);
            var advance: f32 = 0.0;
            if (p.y+0.832*slope > cap.w) { advance = 0.832; }
            else if (p.y+0.416*slope > cap.z) { advance = 0.416; }
            else if (p.y+0.208*slope > cap.y) { advance = 0.208; }
            if (advance > 0.0) {
                d += advance*invXZ;
                continue;
            }
            high = cap.x;
        } else { high = textureLoad(blockTex,cell,0).y; }
        var mulX: f32 = 1.0;
        var mulZ: f32 = 1.0;
        if (vtx.x < 256 || vtx.x >= 1024) { mulX = 6.0; }
        if (vtx.y < 384) { mulZ = 7.2; }
        if (vtx.y >= 1088) { mulZ = 5.6; }
        var edgeF: vec2f = fract((texel-back)*0.125)+back*0.125;
        var skip: f32 = 0.208*min(abs(nearEdge.x-edgeF.x)*dx*mulX,abs(nearEdge.y-edgeF.y)*dz*mulZ);
        if (p.y+skip*min(0.0,rd.y) > high) {
            d += skip+0.000008;
            continue;
        }
        var a: vec2f = fract(texel)+back;
        var span: f32 = 0.026*min(abs(nearEdge.x-a.x)*dx*mulX,abs(nearEdge.y-a.y)*dz*mulZ);
        var v: vec2f = vec2f(rd.x/mulX,rd.z/mulZ)/0.026;
        var h: vec4f = textureLoad(cornersTex,vtx,0);
        if (!liquid) {
            h = vec4f(textureLoad(basinTex,vtx,0).x,textureLoad(basinTex,vtx+vec2i(1,0),0).x,
                     textureLoad(basinTex,vtx+vec2i(0,1),0).x,textureLoad(basinTex,vtx+vec2i(1),0).x);
        }
        var twist: f32 = h.w-h.z-h.y+h.x;
        var delta: vec2f = vec2f(h.y-h.x,h.z-h.x);
        var c: f32 = p.y-h.x-dot(a,delta)-twist*a.x*a.y;
        if (c <= 0.0) { return d; }
        var b: f32 = rd.y-dot(v,delta)-twist*(v.x*a.y+v.y*a.x);
        var discr: f32 = b*b+4.0*twist*v.x*v.y*c;
        if (discr >= 0.0) {
            var denom: f32 = sqrt(discr)-b;
            if (denom*span >= 2.0*c) {
                var hitD: f32 = d+2.0*c/max(0.0000001,denom);
                if (moved && (hitD>maxD || terrainMargin(eye.xz+rd.xz*hitD)<0.0)) { break; }
                return hitD;
            }
        }
        d += span+0.000008;
    }
    return 160.0;
}

fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var eye: vec3f = flight();
    var ledge: vec2f = vec2f(0.32,0.0);
    var height: f32 = surfaceHeight(eye.xz);
    var north: f32 = surfaceHeight(eye.xz+ledge.yx);
    var south: f32 = surfaceHeight(eye.xz-ledge.yx);
    var east: f32 = surfaceHeight(eye.xz+ledge);
    var west: f32 = surfaceHeight(eye.xz-ledge);
    var foot: f32 = max(height,max(max(north,south),max(east,west))-0.21);
    var clearance: f32 = max(0.0,foot+0.65-eye.y);
    return vec3f(eye.x,eye.y+clearance*vistaMotion(),eye.z);
}

fn sunDir() -> vec3f { return normalize(vec3f(-0.566,0.019+0.071*uniforms.sunrise,1.0)); }

fn sky(d: vec3f, t: f32) -> vec3f {
    var sun: vec3f = sunDir();
    var p: vec2f = d.xy/max(0.15,d.z);
    var q: vec2f = p-sun.xy/sun.z;
    var h: f32 = max(0.0,d.y);
    var flow: vec2f = vec2f(cos(t),sin(t));
    var domeBlend: f32 = 0.0;
    if (rigChanged()) {
        var front: f32 = smoothstep(0.54,0.82,d.z)*(1.0-smoothstep(0.42,0.70,d.y));
        domeBlend = (1.0-front)*vistaMotion();
    }
    if (domeBlend <= 0.0) {
        var radius: f32 = length(q);
        var skyHigh: vec3f = vec3f(0.029,0.043,0.113);
        var skyLow: vec3f = vec3f(0.99,0.247,0.349)+vec3f(1.44,0.34,0.063)*bell(2.21*q.x);
        var col: vec3f = mix(skyHigh,skyLow,exp(-12.4*h));
        var scatter: f32 = exp(-4.1*radius);
        var night: f32 = sat(0.67*smoothstep(-0.62,0.1,p.x)+0.84*smoothstep(0.133,0.29,h));
        for (var i: i32 = 0; i < 3; i++) {
            var k: f32 = f32(i);
            var stretch: f32 = 3.9-0.79*k;
            var s: vec2f = vec2f(p.x*stretch,0.89/(h+0.091)+0.26*sq(p.x+0.17));
            s += vec2f(13.7*k,8.6*k)+flow*(0.21+0.06*k);
            var curl: f32 = noise2(s*vec2f(0.93,0.71)+0.19*flow);
            s.y += 0.69*curl;
            var ash: f32 = fbm(s*vec2f(2.53,4.17)+vec2f(0.69*curl));
            var shape: f32 = 0.31*curl+0.77*ash+0.12*noise2(s*vec2f(3.4,17.71));
            var cover: f32 = smoothstep(0.473+0.031*k,0.661,shape);
            var limb: f32 = (1.0-smoothstep(0.51,0.79,shape))*smoothstep(0.29,0.44,shape);
            var light: f32 = (0.033+0.91*scatter)*(1.06-0.61*night);
            var shade: vec3f = mix(vec3f(0.129,0.063,0.117),vec3f(0.044,0.071,0.154),night);
            shade += vec3f(1.91,0.243,0.132)*light*(0.71+0.55*ash);
            shade += vec3f(5.31,0.94,0.14)*light*limb*exp(-6.19*abs(h-0.083));
            col = mix(col,shade,cover*0.77);
        }
        col += vec3f(1.16,0.265,0.114)*exp(-17.9*radius);
        col += vec3f(1.98,0.914,0.293)*bell(45.0*radius);
        col += vec3f(91.0,74.0,31.0)*(1.0-smoothstep(0.0081,0.0108,radius));
        if (p.y > 0.12) { return col; }
        // Overlapping ridgelines have their own snow apron and sun exposure.
        for (var i: i32 = 0; i < 3; i++) {
            var k: f32 = f32(i);
            var x: f32 = p.x*(16.4-1.51*k)+0.003*camera().x*k;
            var peak: f32 = fbm(vec2f(x,0.621+5.41*k));
            var edge: f32 = 0.004+0.051*peak+0.027*bell(21.0*(p.x+0.711))-0.016*k;
            edge -= 0.021*bell(22.0*q.x);
            if (p.y > edge) { continue; }
            var windward: f32 = fbm(vec2f(x*1.74,0.341+3.27*k))-0.41;
            var coord: vec2f = vec2f(174.31*p.x+186.3*p.y*windward*2.7,77.71*p.y);
            coord.x += 1.81*noise2(p*63.9+vec2f(4.0*k));
            var crag: f32 = fbm(coord+vec2f(0.0,k));
            var snowLine: f32 = smoothstep(0.247,0.57,crag-1.51*(edge-p.y)+0.41*windward);
            var snow: vec3f = mix(vec3f(0.036,0.025,0.072),vec3f(0.349,0.282,0.592),snowLine);
            snow += vec3f(0.92,0.263,0.147)*bell(179.0*(p.y-edge))*sat(0.26-1.4*windward);
            col = snow+vec3f(0.72,0.21,0.127)*scatter*(1.0-0.33*k);
        }
        return col;
    }

    var col: vec3f = vec3f(0.0);
    var scatter: f32 = 0.0;
    if (domeBlend < 1.0) {
        var radius: f32 = length(q);
        var skyHigh: vec3f = vec3f(0.029,0.043,0.113);
        var skyLow: vec3f = vec3f(0.99,0.247,0.349)+vec3f(1.44,0.34,0.063)*bell(2.21*q.x);
        col = mix(skyHigh,skyLow,exp(-12.4*h));
        scatter = exp(-4.1*radius);
        var night: f32 = sat(0.67*smoothstep(-0.62,0.1,p.x)+0.84*smoothstep(0.133,0.29,h));
        for (var i: i32 = 0; i < 3; i++) {
            var k: f32 = f32(i);
            var stretch: f32 = 3.9-0.79*k;
            var s: vec2f = vec2f(p.x*stretch,0.89/(h+0.091)+0.26*sq(p.x+0.17));
            s += vec2f(13.7*k,8.6*k)+flow*(0.21+0.06*k);
            var curl: f32 = noise2(s*vec2f(0.93,0.71)+0.19*flow);
            s.y += 0.69*curl;
            var ash: f32 = fbm(s*vec2f(2.53,4.17)+vec2f(0.69*curl));
            var shape: f32 = 0.31*curl+0.77*ash+0.12*noise2(s*vec2f(3.4,17.71));
            var cover: f32 = smoothstep(0.473+0.031*k,0.661,shape);
            var limb: f32 = (1.0-smoothstep(0.51,0.79,shape))*smoothstep(0.29,0.44,shape);
            var light: f32 = (0.033+0.91*scatter)*(1.06-0.61*night);
            var shade: vec3f = mix(vec3f(0.129,0.063,0.117),vec3f(0.044,0.071,0.154),night);
            shade += vec3f(1.91,0.243,0.132)*light*(0.71+0.55*ash);
            shade += vec3f(5.31,0.94,0.14)*light*limb*exp(-6.19*abs(h-0.083));
            col = mix(col,shade,cover*0.77);
        }
        col += vec3f(1.16,0.265,0.114)*exp(-17.9*radius);
        col += vec3f(1.98,0.914,0.293)*bell(45.0*radius);
        col += vec3f(91.0,74.0,31.0)*(1.0-smoothstep(0.0081,0.0108,radius));
    }

    var sunGap: f32 = length(d-sun);
    var dRadius: f32 = sunGap*1.23;
    var sunProj: f32 = dot(d.xz,vec2f(-0.492574,0.870271));
    var dawn: f32 = smoothstep(-0.75,0.30,sunProj);
    var sunBand: f32 = exp(-14.5*max(0.0,1.0-sunProj));
    var dHigh: vec3f = mix(vec3f(0.029,0.043,0.113),vec3f(0.016,0.025,0.076),smoothstep(0.45,0.98,h));
    var dLow: vec3f = mix(vec3f(0.24,0.13,0.27),vec3f(0.99,0.247,0.349),dawn)+vec3f(1.44,0.34,0.063)*sunBand;
    var dCol: vec3f = mix(dHigh,dLow,exp(-12.4*h));
    var dScatter: f32 = exp(-5.9*sunGap);
    var dNight: f32 = sat(0.67*(1.0-smoothstep(0.42,0.97,sunProj))+0.84*smoothstep(0.133,0.29,h));
    var domeP: vec2f = d.xz/(h+0.24);
    var horizonFade: f32 = smoothstep(-0.04,0.05,d.y);
    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var stretch: f32 = 0.96-0.18*k;
        var s: vec2f = domeP*stretch+vec2f(13.7*k,8.6*k)+flow*(0.14+0.04*k);
        var curl: f32 = noise2(s*0.93+0.19*flow);
        s += vec2f(0.42*curl,0.54*curl);
        var ash: f32 = fbm(s*2.85+vec2f(0.69*curl));
        var shape: f32 = 0.31*curl+0.77*ash+0.12*noise2(s*6.8+vec2f(1.7*curl));
        var cover: f32 = smoothstep(0.473+0.031*k,0.661,shape)*horizonFade;
        var limb: f32 = (1.0-smoothstep(0.51,0.79,shape))*smoothstep(0.29,0.44,shape);
        var light: f32 = (0.033+0.91*dScatter)*(1.06-0.61*dNight);
        var shade: vec3f = mix(vec3f(0.129,0.063,0.117),vec3f(0.044,0.071,0.154),dNight);
        shade += vec3f(1.91,0.243,0.132)*light*(0.71+0.55*ash);
        shade += vec3f(5.31,0.94,0.14)*light*limb*exp(-6.19*abs(h-0.083));
        shade += vec3f(0.045,0.052,0.102)*dNight*limb*(0.45+0.55*ash)*smoothstep(-0.2,0.5,h);
        dCol = mix(dCol,shade,cover*0.77);
    }
    dCol += vec3f(1.16,0.265,0.114)*exp(-17.9*dRadius);
    dCol += vec3f(1.98,0.914,0.293)*bell(45.0*dRadius);
    dCol += vec3f(91.0,74.0,31.0)*(1.0-smoothstep(0.0081,0.0108,dRadius));
    col = mix(col,dCol,domeBlend);

    if (d.y > 0.14) { return col; }
    var dirH: vec2f = d.xz/max(0.0001,length(d.xz));
    var tangH: vec2f = vec2f(-dirH.y,dirH.x);
    var elev: f32 = clamp(d.y,-0.35,0.14);
    var camPos: vec3f = camera();
    var camShift: vec2f = camPos.xz*0.0025;
    var sunRimWeight: f32 = 0.22+0.78*smoothstep(-0.35,0.65,sunProj);
    var ridgeHaze: vec3f = mix(vec3f(0.11,0.095,0.18),vec3f(0.72,0.21,0.127),smoothstep(-0.5,0.6,sunProj));
    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var ring: vec2f = dirH*(15.8-1.51*k)+vec2f(3.71*k,5.41*k)+camShift*k;
        var dPeak: f32 = fbm(ring);
        var ridgeScale: f32 = fbm(dirH*3.4+vec2f(2.1*k,-1.7*k));
        var dEdge: f32 = 0.006+0.052*dPeak+0.024*sq(ridgeScale)-0.016*k;
        dEdge -= 0.021*exp(-180.0*max(0.0,1.0-sunProj));
        var edge: f32 = dEdge;
        var aEdge: f32 = 0.0;
        var ax: f32 = 0.0;
        if (domeBlend < 1.0) {
            ax = p.x*(16.4-1.51*k)+0.003*camPos.x*k;
            var aPeak: f32 = fbm(vec2f(ax,0.621+5.41*k));
            aEdge = 0.004+0.051*aPeak+0.027*bell(21.0*(p.x+0.711))-0.016*k;
            aEdge -= 0.021*bell(22.0*q.x);
            edge = mix(aEdge*d.z,dEdge,domeBlend);
        }
        if (d.y > edge) { continue; }
        var dWind: f32 = fbm(ring*1.74+vec2f(0.341,3.27*k))-0.41;
        var dCoord: vec2f = dirH*(158.0+77.71*elev)+tangH*(145.0*elev*dWind);
        dCoord += vec2f(1.81*noise2(dirH*63.9+vec2f(4.0*k,elev*42.0)));
        var dCrag: f32 = fbm(dCoord+vec2f(0.0,k));
        var dSnowLine: f32 = smoothstep(0.247,0.57,dCrag-1.51*(dEdge-elev)+0.41*dWind);
        var dSnow: vec3f = mix(vec3f(0.036,0.025,0.072),vec3f(0.349,0.282,0.592),dSnowLine);
        dSnow += vec3f(0.92,0.263,0.147)*bell(179.0*(d.y-edge))*sat(0.26-1.4*dWind)*sunRimWeight;
        var mtn: vec3f = dSnow+ridgeHaze*(0.14+dScatter)*(1.0-0.33*k);
        if (domeBlend < 1.0) {
            var aWind: f32 = fbm(vec2f(ax*1.74,0.341+3.27*k))-0.41;
            var aCoord: vec2f = vec2f(174.31*p.x+186.3*p.y*aWind*2.7,77.71*p.y);
            aCoord.x += 1.81*noise2(p*63.9+vec2f(4.0*k));
            var aCrag: f32 = fbm(aCoord+vec2f(0.0,k));
            var aSnowLine: f32 = smoothstep(0.247,0.57,aCrag-1.51*(aEdge-p.y)+0.41*aWind);
            var aSnow: vec3f = mix(vec3f(0.036,0.025,0.072),vec3f(0.349,0.282,0.592),aSnowLine);
            aSnow += vec3f(0.92,0.263,0.147)*bell(179.0*(p.y-aEdge))*sat(0.26-1.4*aWind);
            var aMtn: vec3f = aSnow+vec3f(0.72,0.21,0.127)*scatter*(1.0-0.33*k);
            mtn = mix(aMtn,mtn,domeBlend);
        }
        col = mtn;
    }
    return col;
}

fn surge(t: f32) -> f32 {
    return 0.64+(0.317+0.149*sin(2.0*t+0.11))*uniforms.eruption+0.117*sin(t*7.0)+0.046*cos(t*13.0);
}



fn stones(p: vec3f, ray: vec3f, prop: vec4f, t: f32, depth: f32) -> vec3f {
    var q: vec2f = p.xz+vec2f(0.396,-0.721)*p.y;
    var e: f32 = 0.018+0.003*depth;
    var off: vec2f = vec2f(e,0.0);
    var slopes: vec2f = vec2f(surfaceHeight(p.xz-off)-surfaceHeight(p.xz+off),surfaceHeight(p.xz-off.yx)-surfaceHeight(p.xz+off.yx));
    var grit: f32 = noise2(q*279.7);
    var flecks: f32 = noise2(q*68.71);
    var folds: f32 = fbm(q*9.34);
    var mineral: f32 = fbm(q*2.631);
    var lump: vec2f = vec2f(grit+flecks-1.0,folds+0.571*grit-0.81);
    var macroN: vec3f = normalize(vec3f(slopes.x,2.0*e,slopes.y));
    var n: vec3f = normalize(macroN+vec3f(0.36*lump.x,0.47*(flecks-0.46),0.47*lump.y));
    var sun: vec3f = sunDir();
    var gold: f32 = sat(0.69*mineral+0.431*folds+0.27*flecks);
    var salt: f32 = smoothstep(0.397,0.573,0.671*folds+0.319*mineral+0.261*bell(3.0*prop.z)+0.086);
    var lava: f32 = smoothstep(0.13, 0.711, prop.w);
    if (prop.w > 1.041) {
        lava = 1.0 - smoothstep(0.62, 0.84, n.y + 0.22 * (mineral - 0.5));
    }
    salt *= min(1.0, 1.32 * uniforms.frost) * (1.0 - lava);

    var bed: vec3f = mix(vec3f(0.28, 0.14, 0.065), vec3f(1.42, 0.72, 0.24), sq(gold) * 0.78);
    bed = mix(bed, vec3f(1.52, 1.62, 1.82), salt);
    bed = mix(bed, vec3f(0.055, 0.052, 0.082), lava);
    var rim: f32 = bell(prop.z * 4.21);

    if (prop.w > 1.041) {

        var face: vec2f = vec2f(p.z * 0.85 + 0.14 * p.x, p.y * 0.92 + 0.08 * p.z);
        var s: f32 = fbm(face * vec2f(1.45, 2.15));
        var horizJoint: f32 = 1.0 - smoothstep(0.03, 0.14, abs(fract(p.y * 0.85 + 0.35 * prop.w) - 0.5));
        var colSeam: f32 = sat(prop.z);
        var snowCap: f32 = smoothstep(0.66, 0.86, n.y + 0.18 * (s - 0.5)) * uniforms.frost;
        var snowTalus: f32 = (1.0 - smoothstep(0.85, 2.95, p.y + 0.75 * s)) * smoothstep(0.32, 0.74, n.y + 0.25 * s) * uniforms.frost;
        var basaltDark: vec3f = vec3f(0.032, 0.036, 0.056) * (0.48 + 0.72 * s) * (1.0 - 0.62 * colSeam) * (1.0 - 0.32 * horizJoint);
        var cliffSnow: vec3f = vec3f(1.38, 1.54, 1.88);
        bed = mix(basaltDark, cliffSnow, clamp(snowCap + snowTalus * 0.88, 0.0, 1.0));
        n = normalize(n + vec3f(0.32 * (s - 0.5) - 0.28 * colSeam, 0.18 * horizJoint, 0.0));
    }
    if (prop.w < -0.061) {

        var h: f32 = noise2(p.xz * 61.51 + vec2f(0.613 * mineral));
        var flute: f32 = 0.5 + 0.5 * sin((p.x * 11.0 + p.z * 7.0) + 4.2 * mineral);
        var wet: f32 = 1.0 - smoothstep(0.091, 0.81, prop.z);
        bed = mix(bed, vec3f(1.62, 1.48, 1.24) * (0.52 + 0.72 * h + 0.28 * flute), wet * 0.86);
    }
    if (prop.w < 1.04) {
        bed = mix(bed, vec3f(1.78, 1.66, 1.42), rim * 0.90);
    }

    if (prop.w < 0.96 && prop.z > -0.143 && prop.z < 0.45) {
        var cell: vec2f = turn(q * 63.71, 0.671);
        var bump: vec2f = fract(cell + vec2f(1.316 * flecks, 0.891 * folds)) - vec2f(0.5);
        var bead: f32 = bell(2.91 * length(bump));
        n = normalize(n + 1.85 * rim * bead * vec3f(bump.x, 0.381, bump.y));
        bed += vec3f(0.42, 0.48, 0.56) * bead * rim;
    }

    if (prop.w >= 0.09 && prop.w <= 1.0) {
        var needle: f32 = noise2(q * 118.0 + vec2f(4.2 * folds));
        var cap: f32 = smoothstep(0.56, 0.88, 0.52 * n.y + 0.36 * folds + 0.42 * needle - 0.08 * prop.w);
        bed = mix(bed, vec3f(1.48, 1.72, 2.08), cap * uniforms.frost);
    }

    var shadow: f32 = 1.0;
    var m: f32 = 0.047;
    for (var i: i32 = 0; i < 8; i++) {
        var v: vec3f = p + sun * m;
        shadow = min(shadow, smoothstep(-0.061, 0.094, (v.y - surfaceHeight(v.xz) + 0.026) / m));
        m *= 1.961;
    }

    if (prop.w < 1.041 && prop.z > -0.101 && prop.z < 0.62) {
        var band: f32 = smoothstep(0.62, 0.86, mineral * 1.08 + 0.14 * folds) * (1.0 - smoothstep(0.18, 0.60, prop.z));
        bed = mix(bed, vec3f(1.52, 0.62, 0.09), band * (1.0 - lava) * (1.0 - rim) * 0.72);
    }

    var mineralRim: f32 = 1.0-smoothstep(0.17,0.713,abs(prop.z));
    var moved: f32 = vistaMotion();
    var fluting: f32 = 1.0-moved*smoothstep(0.24,0.82,macroN.y);
    var chimney: f32 = 0.5+0.5*cos(56.7*p.x+1.71*sin(p.x*33.7)+0.96*p.z+1.17*folds);
    if (prop.w < -0.1) {
        var ribs: f32 = smoothstep(0.24,0.73,chimney);
        n = normalize(n+fluting*vec3f(0.39*sin(p.x*56.7+1.71*sin(p.x*33.7)),0.14*grit,-0.09));
        bed *= mix(vec3f(1.0),mix(vec3f(0.68,0.491,0.264),vec3f(1.23,1.16,0.94),ribs),fluting);
    }
    if (prop.w >= 0.0 && prop.w < 1.02) {
        var wet: f32 = smoothstep(0.087,0.26,0.19-p.y+0.08*mineral);
        var iron: f32 = smoothstep(0.34,0.67,0.66*mineral+0.22*folds+0.18*grit);
        bed = mix(bed,vec3f(0.861,0.391,0.097)*(0.37+grit),wet*iron*(1.0-lava)*0.68);
        var crown: f32 = sat(0.69*macroN.y+0.63*folds+0.31*grit-0.42);
        bed += vec3f(0.74,0.92,1.01)*lava*uniforms.frost*sq(crown);
    }
    if (prop.w < 1.0) {
        var bloom: f32 = smoothstep(0.15,0.74,0.71*mineral+0.51*grit+0.37*flecks);
        var rind: f32 = sat(1.0-abs(prop.z)*0.84);
        bed += vec3f(0.89,0.85,0.78)*bloom*uniforms.frost*(0.15+0.69*sq(rind))*(1.0-lava);
    }
    var r: vec3f = reflect(ray,n);
    var direct: f32 = sat(dot(n, sun)) * shadow;
    var wipe: f32 = (1.0 - salt) * (1.0 - smoothstep(0.017, 0.103, p.y));
    var amb: vec3f = vec3f(0.24, 0.20, 0.31) * (0.29 + 0.63 * max(0.0,n.y));
    var albedo: vec3f = bed * (0.55 + 0.27 * folds + 0.44 * grit + 0.18 * flecks);
    var col: vec3f = (amb + vec3f(2.55, 0.86, 0.32) * direct) * albedo;
    var spec: f32 = pow(sat(dot(r,sun)),83.0)*shadow*(1.0-0.986*step(1.041,prop.w));
    col += vec3f(5.6, 2.45, 0.78) * spec * (0.16 + 0.92 * wipe + 0.28 * lava + 0.19 * grit);
    var fres: f32 = pow(1.0 - sat(dot(-ray, n)), 3.2);
    col += vec3f(0.32, 0.28, 0.48) * fres * (0.20 + 0.85 * lava + wipe);
    var ice: f32 = smoothstep(0.76, 1.08, 0.52 * grit + 0.38 * flecks + 0.32 * folds);
    col += vec3f(0.54, 0.60, 0.82) * ice * salt * sat(n.y) * sq(sq(0.72 + 0.30 * grit));
    if (prop.w < -0.1) {
        var filament: f32 = noise2(vec2f(p.x*42.7,p.y*9.31+0.71*p.z)+vec2f(0.071*sin(t),0.74*cos(t)));
        col *= mix(1.0,0.63+0.41*chimney,fluting);
        col += vec3f(0.18,0.37,0.43)*mineralRim*sq(filament)*(1.0-chimney)*fluting;
    } else if (prop.w < 1.041) {
        var channel: f32 = p.x+0.561*p.z+0.31*sin(p.z*1.47+0.59*folds);
        var wet: f32 = bell(channel*1.81)*sat(1.61-7.31*p.y)*(1.0-lava);
        col += vec3f(1.23,0.43,0.091)*wet*smoothstep(2.11,4.17,p.z)*(1.0-moved*smoothstep(14.0,26.0,p.z))*(0.37+1.23*grit)*sq(sat(1.16-abs(n.x)));
    }
    if (prop.w > 1.041) {
        var joint: f32 = fract(0.71*p.y+0.074*folds+0.37*prop.w);
        var fractured: f32 = 1.0-smoothstep(0.014,0.061,abs(joint-0.39));
        var crack: f32 = noise2(vec2f(3.71*p.z+1.73*p.x,p.y*1.07));
        col *= (0.57+0.86*crack)*(1.0-0.59*fractured);
        col *= 0.39+0.41*sat(n.y)+0.25*grit;
        col += vec3f(0.216,0.149,0.094)*sq(sat(-macroN.x))*(0.31+flecks)*fract(prop.w);
        col += vec3f(0.74,0.81,0.94)*smoothstep(0.59,0.84,n.y+0.13*folds)*uniforms.frost;
        col += vec3f(0.31,0.34,0.44)*uniforms.frost*fractured*sq(crack)*smoothstep(0.04,0.31,n.y);
    }
    return col;
}

// The displacement, slope and curvature share the same wave vectors.
// Curvature compresses the footprint of refracted sunlight on the bed.
fn ripple(p: vec2f, t: f32) -> vec2f {
    var a: vec2f = vec2f(5.614,15.611);
    var b: vec2f = vec2f(-15.41,20.316);
    var c: vec2f = vec2f(8.16,39.13);
    var u: f32 = dot(p,a)-2.0*t;
    var v: f32 = dot(p,b)+3.0*t;
    var w: f32 = dot(p,c)-5.0*t;
    return (0.00183*cos(u)*a+0.00123*cos(v)*b+0.00077*cos(w)*c)*uniforms.ripples;
}
fn curvature(p: vec2f, t: f32) -> vec3f {
    var a: vec2f = vec2f(5.614,15.611);
    var b: vec2f = vec2f(-15.41,20.316);
    var c: vec2f = vec2f(8.16,39.13);
    var h: vec3f = -0.00183*sin(dot(p,a)-2.0*t)*vec3f(a.x*a.x,a.y*a.y,a.x*a.y);
    h -= 0.00123*sin(dot(p,b)+3.0*t)*vec3f(b.x*b.x,b.y*b.y,b.x*b.y);
    h -= 0.00077*sin(dot(p,c)-5.0*t)*vec3f(c.x*c.x,c.y*c.y,c.x*c.y);
    return h*uniforms.ripples;
}
fn caustic(q: vec2f, depth: f32, t: f32) -> f32 {
    var st: vec2f = q+sunDir().xz*depth*1.08;
    var spread: f32 = depth*0.57;
    var uv: vec2f = st-spread*ripple(st,t);
    var jac: vec3f = curvature(uv,t)*spread;
    var area: f32 = abs((1.0+jac.x)*(1.0+jac.y)-jac.z*jac.z);
    return min(4.71,1.0/(0.129+area))*exp(-0.34*depth);
}
fn thermal(p: vec3f, ray: vec3f, prop: vec4f, t: f32, d: f32) -> vec3f {
    var st: vec2f = p.xz*vec2f(3.491,5.93);
    var shift: vec2f = vec2f(0.91*cos(t),0.713*sin(t));
    var k: f32 = noise2(st+shift);
    var b: f32 = noise2(st*1.71-shift);
    var f: f32 = noise2(st*4.93+shift*1.791);
    var a: f32 = noise2(st+vec2f(3.71*k)+shift*1.361);
    var intensity: f32 = 0.018+0.054*uniforms.ripples;
    var gradient: vec2f = ripple(p.xz,t);
    var n: vec3f = normalize(vec3f((k+0.71*f-0.837)*intensity-gradient.x,1.0,(a+0.39*b-0.717)*intensity-gradient.y));
    var r: vec3f = reflect(ray,n);
    var bent: vec3f = refract(ray,n,0.75);
    var z: f32 = min(4.61,trace(p,bent,0.01,4.631,false));
    var floorP: vec3f = p+bent*z;
    var raw: vec4f = field(floorP.xz);
    var q: vec2f = floorP.xz;
    var rock: f32 = noise2(q*13.715);
    var cracks: f32 = noise2(q*53.107);
    var slope: f32 = (raw.x-field(q+vec2f(0.056,-0.06)).x)*11.71;
    var sub: vec3f = mix(vec3f(0.639,0.237,0.061),vec3f(0.191,0.176,0.086),rock);
    sub *= (0.41+0.891*cracks)*clamp(0.81-slope,0.143,1.31);
    sub *= 0.371+0.711*rock+0.34*noise2(q*131.73);

    var sunlight: f32 = caustic(floorP.xz,max(0.0,p.y-floorP.y),t);
    sub *= vec3f(1.68,2.06,1.67)*(0.38+1.11*sunlight);

    var shallowPool: vec3f = vec3f(0.004,0.56,0.744) * (0.42 + uniforms.clarity);
    var deepPool: vec3f = vec3f(0.001,0.23,0.421) * (0.38 + uniforms.clarity);
    var pool: vec3f = mix(shallowPool, deepPool, smoothstep(0.45, 2.35, z));
    var color: vec3f = mix(pool, sub, exp(-z * vec3f(1.92,0.79,0.72)));
    color *= exp(-z * 0.34);
    color += vec3f(0.002,0.027,0.056);
    var fres: f32 = 0.14+0.66 * pow(1.0 - sat(-dot(ray, n)), 3.2);

    var bounced: vec3f = mix(vec3f(0.18, 0.24, 0.44), vec3f(4.11,0.841,0.27), bell(4.4*(r.x+0.21)));
    bounced += vec3f(1.34,0.53,0.24) * bell(6.0 * length(r.xy - sunDir().xy));
    var wall: f32 = smoothstep(0.18, 0.54, r.x);
    bounced *= (1.0 - 0.64 * wall);
    var moved: f32 = vistaMotion();
    var sunVisible: f32 = 1.0;
    var reflectedRay: vec3f = r;
    var shore: f32 = 160.0;
    if (moved>0.0) {
        // The escarpment, sun and jet share one reflected sight line.
        // Keep the return just above the surface on steep uniforms.ripples.
        reflectedRay = normalize(vec3f(r.x,max(0.006,r.y),r.z));
        // Only the mineral floor can occlude the return through a second pool.
        shore = trace(p,reflectedRay,0.043,52.0,false);
        var cover: f32 = 0.0;
        var ledge: vec3f = vec3f(0.0);
        if (shore<52.0) {
            var land: vec3f = p+shore*reflectedRay;
            var material: vec4f = field(land.xz);
            if (material.x>=material.y) {
                cover = smoothstep(0.04,0.17,shore)*(1.0-smoothstep(39.0,52.0,shore));
                cover *= smoothstep(0.12,9.21,terrainMargin(land.xz));
                ledge = stones(land,reflectedRay,material,t,d+shore);
                sunVisible -= moved*cover;
            }
        }
        var reflected: vec3f = ledge;
        if (cover<1.0) {
            var dome: vec3f = sky(reflectedRay,t);
            reflected = mix(dome/(vec3f(1.0)+dome*0.143),ledge,cover);
        }
        bounced = mix(bounced,reflected,moved);
    }
    var vent: vec3f = vec3f(9.071, 0.441, 16.411);
    var jet: vec2f = p.xy + (vent.z - p.z) * r.xy / max(0.141, r.z) - vent.xy;
    var shine: f32 = bell(jet.x * 1.48) * (1.0 - smoothstep(0.1, 1.0, jet.y / ((1.64 + 3.71 * uniforms.eruption) * surge(t))));
    if (moved>0.0) {
        // Reflect the finite jet axis, including the windward lean.
        var plumeAxis: vec3f = vec3f(0.217*uniforms.wind,(1.64+3.71*uniforms.eruption)*surge(t),0.0);
        var transverse: vec3f = plumeAxis-reflectedRay*dot(plumeAxis,reflectedRay);
        var fraction: f32 = sat(dot(p-vent,transverse)/max(0.000001,dot(transverse,transverse)));
        var toJet: vec3f = vent-p+fraction*plumeAxis;
        var distanceJet: f32 = dot(toJet,reflectedRay);
        var reflected: f32 = bell(1.48*length(toJet-distanceJet*reflectedRay))*(1.0-smoothstep(0.1,1.0,fraction));
        reflected *= smoothstep(0.0,0.16,distanceJet);
        if (reflected>0.001 && distanceJet>0.05) {
            var obstacle: f32 = shore;
            if (distanceJet>52.0 && shore>52.0) {
                obstacle = trace(p,reflectedRay,52.0,distanceJet,false);
            }
            reflected *= smoothstep(-0.11,0.0,obstacle-distanceJet);
        }
        shine = mix(shine,reflected,moved);
    }
    bounced += vec3f(1.21,0.82,0.69) * shine;
    var sunGlint: f32 = pow(sat(dot(mix(r,reflectedRay,moved), sunDir())), 120.0);
    sunGlint *= sunVisible;
    var flash: f32 = mix(1.0,sat(dot(r,sunDir())),moved)*sunVisible*bell((r.x + 0.54) * 5.8) * bell(5.2 * (r.y - 0.14));
    bounced += vec3f(0.67,0.24,0.11) * flash;
    var haze: f32 = exp(-1.171 * abs(p.x - 9.3)) * bell((p.z - 12.1) * 0.21);
    bounced *= 0.49+0.51*smoothstep(0.71,3.21,-prop.z);
    return mix(color,bounced,fres) + vec3f(3.17,0.81,0.219) * sunGlint + vec3f(0.62, 0.48, 0.52) * haze;
}


// Ballistic arcs are evaluated at the current loop phase. For each
// stream, invert height to locate nearby drops on both sides of its apex.
fn drops(eye: vec3f, ray: vec3f, depth: f32, height: f32, t: f32) -> vec3f {
    var root: vec3f = vec3f(9.071,0.487,16.411);
    var w: vec3f = root-eye;
    var along: f32 = w.z/rigDivide(ray.z);
    var delta: vec2f = eye.xy+ray.xy*along-root.xy;
    if (along > depth+2.86 || abs(delta.x) > 3.05 || delta.y < -0.37 || delta.y > 1.27*height+0.62) { return vec3f(0.0); }
    var glow: vec3f = vec3f(0.0);
    var px: f32 = max(0.0081,along/uniforms.resolution.y);
    for (var i: i32 = 0; i < 27; i++) {
        var k: f32 = f32(i);
        var u: f32 = hashCell(cellIndex(vec2f(k,23.0)));
        var seed: f32 = hashCell(cellIndex(vec2f(k,133.0)));
        var angle: f32 = k*2.39996+0.18*sin(t*2.0+k);
        var axis: vec2f = vec2f(cos(angle),sin(angle));
        var h: f32 = height*(0.16+0.97*sq(u));
        var spread: f32 = (0.52+0.8*seed)*(1.51-0.51*u);
        var reach: vec2f = spread*axis+vec2f(0.61*uniforms.wind,0.12);
        var y: f32 = delta.y+0.49*reach.y*ray.y/rigDivide(ray.z);
        var edge: f32 = 1.0-y/max(0.12,h);
        if (edge < -0.119 || edge > 1.18) { continue; }
        var f: f32 = 2.0*fract(uniforms.time)+seed;
        for (var j: i32 = 0; j < 2; j++) {
            var v: f32 = 0.5+(f32(j)-0.5)*sqrt(max(0.0,edge));
            var index: f32 = round((v-f)*57.0);
            var a: f32 = f+index/57.0;
            if (a < 0.0 || a > 1.0) { continue; }
            var id: f32 = index-57.0*floor(index/57.0);
            var r: vec2f = vec2f(hashCell(cellIndex(vec2f(id,k))),hashCell(cellIndex(vec2f(k,id+75.0))))-vec2f(0.5);
            var horizontal: vec2f = reach*a+vec2f(0.086*uniforms.wind*a*a,0.0)+r*(0.053+0.39*a);
            var center: vec3f = w+vec3f(horizontal.x,4.0*h*a*(1.0-a),horizontal.y);
            var d: f32 = dot(ray,center);
            if (d > depth) { continue; }
            var perp: vec3f = center-d*ray;
            var radius: f32 = 0.007+0.008*(r.x+0.5);
            var weight: f32 = exp(-dot(perp,perp)/(sq(radius)+0.44*sq(px)));
            weight *= smoothstep(0.0,0.12,a)*(1.0-smoothstep(0.74,1.0,a));
            glow += vec3f(3.51,2.71,1.91)*weight*sat(radius/px);
        }
    }
    return glow;
}
fn fountain(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var c: vec3f = hit.rgb;
    var dist: f32 = (16.411-eye.z)/rigDivide(ray.z);
    if (dist <= 0.0 || dist > hit.a+1.431) { return c; }
    var p: vec2f = eye.xy+dist*ray.xy-vec2f(9.071,0.431);
    var h: f32 = (1.64+3.71*uniforms.eruption)*surge(t);
    c += drops(eye,ray,hit.a,h,t);
    if (p.y < -0.11 || p.y > h+1.91 || abs(p.x) > 2.531) { return c; }
    for (var i: i32 = 0; i < 5; i++) {
        var f: f32 = f32(i);
        var seed: f32 = hashCell(cellIndex(vec2f(f,11.0)));
        var z: f32 = dist+(0.617-0.271*f)/rigDivide(ray.z);
        if (z > hit.a) { continue; }
        var q: vec2f = eye.xy+z*ray.xy-vec2f(9.071,0.431);
        var u: f32 = q.y/max(h,0.27);
        var jet: f32 = 1.0-0.037*sq(f-2.0)-0.157*seed;
        var center: f32 = 0.196*(f-2.0)*(1.47-u)+0.193*uniforms.wind*u*u;
        center += 0.103*sin(q.y*3.177-4.0*t+f);
        var width: f32 = 0.16+0.264*exp(-q.y*1.117);
        var uv: vec2f = vec2f((q.x-center)*5.641+f*47.11,q.y);
        var a: f32 = fbm(uv*2.711+vec2f(0.47*cos(t*5.0+f),1.317*sin(t*3.0)));
        var b: f32 = noise2(q*69.741+vec2f(7.89*f+3.01*sin(t),3.611*cos(4.0*t)));
        var edge: f32 = u-jet;
        var spray: f32 = 1.0-smoothstep(-0.96,0.34,(abs(q.x-center)-width)/width+edge*0.337+(a-0.5)*1.93);
        spray *= 1.0-smoothstep(-0.117,0.147,edge+0.269*(a-0.5));
        var sparkle: f32 = smoothstep(0.711,0.941,b)*bell((q.x-center)*1.891)*bell(edge*2.831);
        var lit: vec3f = mix(vec3f(0.201,0.241,0.441),vec3f(1.83,1.36,1.31),sat(0.34+1.34*(center-q.x)));
        c = mix(c,lit*(0.22+0.93*a+0.61*b),sat(spray*0.911));
        c += vec3f(1.39,0.91,0.67)*sparkle*(1.0-smoothstep(h+1.23,h+1.81,p.y));
    }
    var top: f32 = max(0.09,h);
    var u: f32 = p.y/top;
    var center: f32 = 0.217*uniforms.wind*u*u+0.057*sin(7.41*p.y-5.0*t);
    var grains: f32 = fbm(p*vec2f(17.31,3.41)+vec2f(0.314*sin(4.0*t),1.83*cos(t*5.0)));
    var envelope: f32 = abs(p.x-center)+(grains-0.53)*0.23;
    var mass: f32 = (1.0-smoothstep(0.081,0.31+0.24*exp(-2.47*max(0.0,p.y)),envelope))*(1.0-smoothstep(0.56,1.02,u));
    var light: vec3f = mix(vec3f(0.31,0.36,0.59),vec3f(1.82,1.81,2.04),sat(0.97*grains+0.241-1.7*p.x));
    return mix(c,light*(0.58+0.91*grains),mass*smoothstep(0.0,0.28,hit.a-dist+0.22));
}


fn vapor(p: vec3f) -> vec2f {
    var q: vec3f = (p-vec3f(-12.0,-0.58,7.0))/vec3f(0.2,0.145,0.5);
    if (q.x <= 0.0 || q.x >= 159.0 || q.y <= 0.0 || q.y >= 63.0 || q.z <= 0.0 || q.z >= 47.0) { return vec2f(0.0); }
    var z: i32 = i32(q.z);
    var base: vec2i = vec2i(q.xy)+vec2i(160*(z%8),64*(z/8));
    var f: vec3f = fract(q);
    var a: vec4f = mix(textureLoad(mistTex,base,0),textureLoad(mistTex,base+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(mistTex,base+vec2i(0,1),0),textureLoad(mistTex,base+vec2i(1,1),0),f.x);
    var c: vec4f = mix(a,b,f.y);
    return mix(c.xy,c.zw,f.z);
}
fn vents(eye: vec3f, ray: vec3f, hit: vec4f, t: f32, jitter: f32) -> vec3f {
    var begin: f32 = (7.0-eye.z)/rigDivide(ray.z);
    var stop: f32 = min(hit.a,(30.5-eye.z)/rigDivide(ray.z));
    if (rigChanged()) {
        begin = (7.0-eye.z)/rigDivide(ray.z);
        stop = (30.5-eye.z)/rigDivide(ray.z);
        if (ray.z < 0.0) {
            begin = (30.5-eye.z)/rigDivide(ray.z);
            stop = (7.0-eye.z)/rigDivide(ray.z);
        }
        begin = max(0.0,begin);
        stop = min(hit.a,stop);
    }
    if (stop <= begin || ray.y < -0.453) { return hit.rgb; }
    var stride: f32 = (stop-begin)/24.0;
    var throughput: f32 = 1.0;
    var col: vec3f = vec3f(0.0);
    var cold: vec3f = vec3f(0.181,0.137,0.291);
    var warm: vec3f = vec3f(3.24,1.03,0.63);
    for (var i: i32 = 0; i < 24; i++) {
        var p: vec3f = eye+(begin+(f32(i)+0.28+0.44*jitter)*stride)*ray;
        var density: vec2f = vapor(p);
        if (density.x <= 0.001) { continue; }
        var alpha: f32 = 1.0-exp(-1.49*uniforms.steam*density.x*stride);
        var lit: f32 = sat(density.y/density.x);
        var edge: f32 = noise2(p.xy*5.21+p.zy*0.83+vec2f(0.56*cos(t),0.41*sin(t)));
        col += mix(cold,warm,sq(lit)*mix(1.0,0.51,smoothstep(5.71,11.49,p.x)))*(0.69+0.58*edge)*alpha*throughput;
        throughput *= 1.0-alpha;
    }
    return col+throughput*hit.rgb;
}

// Clip each participating medium independently to the nearest solid.
fn plumeSpan(eye: vec3f, ray: vec3f, low: vec3f, high: vec3f, depth: f32) -> vec2f {
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var a: vec3f = (low-eye)*inv;
    var b: vec3f = (high-eye)*inv;
    var enter: vec3f = min(a,b);
    var leave: vec3f = max(a,b);
    return vec2f(max(max(enter.x,enter.y),max(0.001,enter.z)),min(min(leave.x,leave.y),min(depth,leave.z)));
}

// The columns spread from the original nozzles. Their radiance and
// extinction are integrated together, including the turbulent core.
fn plumeWater(p: vec3f, h: f32, t: f32) -> vec4f {
    var u: f32 = p.y/h;
    if (u>1.33 || p.y< -0.11) { return vec4f(0.0); }
    var energy: vec3f = vec3f(0.0);
    var density: f32 = 0.0;
    var width: f32 = 0.16+0.264*exp(-p.y*1.117);
    var st: vec2f = p.xy+vec2f(0.74,0.31)*p.z;
    var b: f32 = noise2(st*69.741+vec2f(3.01*sin(t),3.611*cos(4.0*t)));
    for (var i: i32 = 0; i<5; i++) {
        var f: f32 = f32(i);
        var seed: f32 = hashCell(cellIndex(vec2f(f,11.0)));
        var edge: f32 = u-(1.0-0.037*sq(f-2.0)-0.157*seed);
        var center: vec2f = vec2f(0.196*(f-2.0)*(1.47-u)+0.193*uniforms.wind*u*u,0.617-0.271*f);
        center += vec2f(0.103*sin(p.y*3.177-4.0*t+f),0.086*cos(3.1*p.y+f-2.0*t));
        var local: vec2f = p.xz-center;
        var radial: f32 = length(local);
        if (radial>2.71*width+0.13 || edge>0.35) { continue; }
        var uv: vec2f = vec2f((local.x+0.71*local.y)*5.641+f*47.11,p.y+0.38*local.y);
        var a: f32 = fbm(uv*2.711+vec2f(0.47*cos(t*5.0+f),1.317*sin(t*3.0)));
        var spray: f32 = 1.0-smoothstep(-0.96,0.34,(radial-width)/width+edge*0.337+(a-0.5)*1.93);
        spray *= 1.0-smoothstep(-0.117,0.147,edge+0.269*(a-0.5));
        var sparkle: f32 = smoothstep(0.711,0.941,b)*bell(radial*1.891)*bell(edge*2.831);
        var lit: vec3f = mix(vec3f(0.201,0.241,0.441),vec3f(1.83,1.36,1.31),sat(0.34-1.34*local.x+0.76*local.y));
        var amount: f32 = 3.49*spray+1.56*sparkle;
        density += amount;
        energy += amount*(lit*(0.22+0.93*a+0.61*b)+vec3f(1.39,0.91,0.67)*sparkle);
    }
    var spine: vec2f = vec2f(0.217*uniforms.wind*u*u+0.057*sin(7.41*p.y-5.0*t),0.048*sin(5.73*p.y+3.0*t));
    var grains: f32 = fbm(st*vec2f(17.31,3.41)+vec2f(0.314*sin(4.0*t),1.83*cos(t*5.0)));
    var envelope: f32 = length(p.xz-spine)+(grains-0.53)*0.23;
    var mass: f32 = (1.0-smoothstep(0.081,0.31+0.24*exp(-2.47*max(0.0,p.y)),envelope))*(1.0-smoothstep(0.56,1.02,u));
    var light: vec3f = mix(vec3f(0.31,0.36,0.59),vec3f(1.82,1.81,2.04),sat(0.97*grains+0.241-1.7*p.x+0.95*p.z));
    energy += 9.21*mass*light*(0.58+0.91*grains);
    density += 9.21*mass;
    return vec4f(energy/max(0.0001,density),density*smoothstep(-0.11,0.02,p.y));
}

// Project tangent segments of each ballistic arc onto the plane normal
// to the ray. The segment bound includes curvature, scatter and pixel blur.
fn plumeDrops(eye: vec3f, ray: vec3f, span: vec2f, loss: vec4f, height: f32, t: f32) -> vec3f {
    var w: vec3f = vec3f(9.071,0.487,16.411)-eye;
    var pixel: f32 = rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.36);
    var blur: f32 = 3.07*sqrt(sq(0.015)+0.44*sq(clamp(span.y*pixel,0.0081,0.17)));
    var glow: f32 = 0.0;
    for (var i: i32 = 0; i<27; i++) {
        var k: f32 = f32(i);
        var u: f32 = hashCell(cellIndex(vec2f(k,23.0)));
        var seed: f32 = hashCell(cellIndex(vec2f(k,133.0)));
        var angle: f32 = k*2.39996+0.18*sin(t*2.0+k);
        var axis: vec2f = vec2f(cos(angle),sin(angle));
        var h: f32 = height*(0.16+0.97*sq(u));
        var spread: f32 = (0.52+0.8*seed)*(1.51-0.51*u);
        var reach: vec2f = spread*axis+vec2f(0.61*uniforms.wind,0.12);
        var f: f32 = 2.0*fract(uniforms.time)+seed;
        var first: f32 = ceil(-57.0*f);
        for (var j: i32 = 0; j<8; j++) {
            var start: f32 = f32(j)*8.0;
            var halfSpan: f32 = min(7.0,56.0-start)/114.0;
            var mid: f32 = f+(first+start)/57.0+halfSpan;
            var point: vec3f = w+vec3f(reach.x*mid+0.086*uniforms.wind*mid*mid,4.0*h*mid*(1.0-mid),reach.y*mid);
            var tangent: vec3f = vec3f(reach.x+0.172*uniforms.wind*mid,4.0*h*(1.0-2.0*mid),reach.y);
            var off: vec3f = point-ray*dot(point,ray);
            var slope: vec3f = tangent-ray*dot(tangent,ray);
            var s: f32 = clamp(-dot(off,slope)/max(0.0000001,dot(slope,slope)),-halfSpan,halfSpan);
            var radius: f32 = blur+0.708*(0.053+0.39*(mid+halfSpan))+(4.0*h+0.086)*sq(halfSpan);
            if (length(off+s*slope)>radius) { continue; }
            for (var n: i32 = 0; n<8; n++) {
                if (start+f32(n)>56.0) { break; }
                var index: f32 = first+start+f32(n);
                var a: f32 = f+index/57.0;
                var id: f32 = index-57.0*floor(index/57.0);
                var r: vec2f = vec2f(hashCell(cellIndex(vec2f(id,k))),hashCell(cellIndex(vec2f(k,id+75.0))))-vec2f(0.5);
                var horizontal: vec2f = reach*a+vec2f(0.086*uniforms.wind*a*a,0.0)+r*(0.053+0.39*a);
                var center: vec3f = w+vec3f(horizontal.x,4.0*h*a*(1.0-a),horizontal.y);
                var d: f32 = dot(ray,center);
                if (d<span.x || d>span.y) { continue; }
                var perp: vec3f = center-d*ray;
                var px: f32 = clamp(d*pixel,0.0081,0.17);
                var rad: f32 = 0.007+0.008*(r.x+0.5);
                var dist2: f32 = dot(perp,perp)/(sq(rad)+0.44*sq(px));
                if (dist2>=9.0) { continue; }
                var weight: f32 = exp(-dist2)*sat(rad/px);
                weight *= smoothstep(0.0,0.12,a)*(1.0-smoothstep(0.74,1.0,a));
                var slot: f32 = 3.0*sat((d-span.x)/max(0.00001,span.y-span.x));
                var bin: i32 = i32(min(2.0,floor(slot)));
                var optical: f32 = mix(loss[bin],loss[bin+1],slot-f32(bin));
                glow += weight*exp(-optical)*smoothstep(0.0,0.21,d);
            }
        }
    }
    return vec3f(3.51,2.71,1.91)*glow;
}

// Merge the atlas and jet samples front to back. Save optical depth
// across the spray so drops behind the core do not shine through it.
fn plumeVolume(eye: vec3f, ray: vec3f, hit: vec4f, t: f32, jitter: f32) -> vec3f {
    var root: vec3f = vec3f(9.071,0.431,16.411);
    var h: f32 = (1.64+3.71*uniforms.eruption)*surge(t);
    var mist: vec2f = plumeSpan(eye,ray,vec3f(-12.0,-0.58,7.0),vec3f(19.8,8.555,30.5),hit.a);
    var jet: vec2f = plumeSpan(eye-root,ray,vec3f(-2.11,-0.11,-1.97),vec3f(2.11,1.33*h,1.97),hit.a);
    var spray: vec2f = plumeSpan(eye-root,ray,vec3f(-3.43,-0.34,-2.85),vec3f(3.43,1.13*h+0.47,2.85),hit.a);
    var airStep: f32 = (mist.y-mist.x)/32.0;
    var waterStep: f32 = (jet.y-jet.x)/28.0;
    var airT: f32 = 500.0;
    var waterT: f32 = 500.0;
    if (airStep>0.0 && uniforms.steam>0.0) { airT = mist.x+(0.28+0.44*jitter)*airStep; }
    if (waterStep>0.0) { waterT = jet.x+(0.38+0.24*jitter)*waterStep; }
    var loss: vec4f = vec4f(0.0);
    var color: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    for (var i: i32 = 0; i<60; i++) {
        var d: f32 = min(airT,waterT);
        if (d>=hit.a || through<0.0001) { break; }
        var p: vec3f = eye+d*ray;
        var light: vec3f = vec3f(0.0);
        var optical: f32 = 0.0;
        if (airT<waterT) {
            airT += airStep;
            if (airT>=mist.y) { airT = 500.0; }
            var density: vec2f = vapor(p);
            if (density.x<=0.001) { continue; }
            var fade: f32 = smoothstep(7.0,8.39,p.z)*(1.0-smoothstep(29.21,30.5,p.z));
            optical = 1.49*uniforms.steam*density.x*airStep*fade;
            var lit: f32 = sat(density.y/density.x);
            var edge: f32 = noise2(p.xy*5.21+p.zy*0.83+vec2f(0.56*cos(t),0.41*sin(t)));
            light = mix(vec3f(0.181,0.137,0.291),vec3f(3.24,1.03,0.63),sq(lit)*mix(1.0,0.51,smoothstep(5.71,11.49,p.x)))*(0.69+0.58*edge);
        } else {
            waterT += waterStep;
            if (waterT>=jet.y) { waterT = 500.0; }
            var jetLight: vec4f = plumeWater(p-root,h,t);
            light = jetLight.rgb;
            optical = jetLight.a*waterStep;
        }
        var transmittance: f32 = exp(-optical);
        color += through*(1.0-transmittance)*light;
        through *= transmittance;
        var slot: f32 = 3.0*(d-spray.x)/max(0.00001,spray.y-spray.x);
        loss += optical*clamp(vec4f(0.5,1.5,2.5,3.5)-vec4f(slot),vec4f(0.0),vec4f(1.0));
    }
    if (spray.y>spray.x) { color += plumeDrops(eye,ray,spray,loss,h,t); }
    return color+through*hit.rgb;
}

fn plume(eye: vec3f, ray: vec3f, hit: vec4f, t: f32, jitter: f32) -> vec3f {
    var amount: f32 = vistaMotion();
    var color: vec3f = hit.rgb;
    if (amount<1.0) {
        color = fountain(eye,ray,hit,t);
        color = vents(eye,ray,vec4f(color,hit.a),t,jitter);
    }
    if (amount<=0.0) { return color; }
    return mix(color,plumeVolume(eye,ray,hit,t,jitter),amount);
}

// Follow individual flakes through the sun shafts. Moving the lattice
// with the gust keeps the same flake in view through the whole loop.
fn iceFlurry(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var flow: vec3f = vec3f(0.39*sin(t),0.441*cos(t),0.32*sin(t+1.41));
    var pos: vec3f = (eye-flow)/0.97;
    var cell: vec3f = floor(pos);
    var axis: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var stride: vec3f = vec3f(0.97)/max(abs(ray),vec3f(0.000001));
    var nextT: vec3f = (vec3f(0.5)+axis*(vec3f(0.5)-fract(pos)))*stride;
    var energy: f32 = 0.0;
    var span: f32 = min(16.0,depth);
    for (var j: i32 = 0; j<32; j++) {
        var key: vec2f = cell.xy+cell.z*vec2f(113.0,223.0);
        var id: f32 = hashCell(cellIndex(key));
        var seed: vec3f = vec3f(id,hashCell(cellIndex(key+vec2f(3.0,27.0))),hashCell(cellIndex(key+vec2f(47.0,52.0))));
        var center: vec3f = cell+vec3f(0.5)+0.53*(seed-vec3f(0.5));
        center -= vec3f(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*31.0))*0.078;
        var delta: vec3f = center-pos;
        var along: f32 = dot(delta,ray);
        var dist: f32 = along*0.97;
        if (dist>0.25 && dist<span) {
            var r: f32 = length(delta-along*ray);
            if (r<0.148) {
                var blur: f32 = 0.000471*abs(dist-6.0*uniforms.focus-1.2);
                var rad: f32 = (0.0027+0.004*id+0.44*blur+dist*0.00074)/0.97;
                var a: f32 = sq(r/rad);
                var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,span-dist);
                energy += (exp(-a)+0.058*exp(-0.14*a))*(1.0-smoothstep(0.092,0.148,r))*fade*shine/(1.0+blur*82.0);
            }
        }
        var hop: f32 = min(nextT.x,min(nextT.y,nextT.z));
        if (hop>=span) { break; }
        var advance: vec3f = step(nextT,vec3f(hop));
        cell += advance*axis;
        nextT += advance*stride;
    }
    return vec3f(0.477,0.391,0.611)*energy*0.53*uniforms.flurries;
}

// Once the bed is known, intersect a small neighborhood of anchored
// rime sprays. The film footprint widens the finest tips continuously.
fn crystals(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (hit.a > 7.4 || uniforms.frost < 0.001) { return hit; }
    var p: vec3f = eye+ray*hit.a;
    var rock: vec4f = field(p.xz);
    var moved: f32 = vistaMotion();
    if (moved>=1.0 && rock.w>1.041) { return hit; }
    if (rock.y > rock.x+0.047 || (rock.w < 0.031 && abs(rock.z) > 0.57)) { return hit; }
    var pitch: f32 = 0.068;
    var center: vec2f = floor(p.xz/pitch);
    var closest: f32 = hit.a;
    var color: vec3f = hit.rgb;
    var pixel: f32 = max(0.00041,hit.a/uniforms.resolution.y);
    var reach: f32 = (1.0-smoothstep(5.0,7.4,hit.a))*uniforms.frost;
    for (var i: i32 = 0; i < 9; i++) {
        var id: vec2f = center+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var seed: f32 = hashCell(cellIndex(id));
        var form: f32 = hashCell(cellIndex(id+vec2f(93.0,11.0)));
        var a: vec2f = (id+vec2f(0.21)+vec2f(seed,form)*0.58)*pitch;
        var base: vec4f = field(a);
        if (base.y > base.x || (base.w < 0.097 && abs(base.z) > 0.253)) { continue; }
        var size: f32 = (0.039+0.051*seed)*uniforms.frost*(0.52+0.48*smoothstep(0.08,0.67,base.w));
        if (moved>0.0) {
            var steep: f32 = smoothstep(0.037,0.137,abs(base.x-p.y));
            var cliff: f32 = max(steep,step(1.041,max(rock.w,base.w)));
            size *= 1.0-moved*cliff;
            if (size<0.0001) { continue; }
        }
        var origin: vec3f = vec3f(a.x,base.x-0.012,a.y);
        var w: vec3f = origin-eye;
        var to: vec3f = w-ray*dot(w,ray);
        if (dot(to,to) > sq(size+0.014)) { continue; }
        var radial: vec2f = vec2f(cos(form*6.283),sin(form*6.283));
        var fade: f32 = 1.0-smoothstep(0.058,0.089,length(a-p.xz));
        for (var j: i32 = 0; j < 7; j++) {
            var k: f32 = f32(j);
            radial = vec2f(-0.73737*radial.x+0.67549*radial.y,-0.67549*radial.x-0.73737*radial.y);
            var spread: f32 = 0.27+0.117*k;
            var axis: vec3f = normalize(vec3f(radial.x*spread,1.0-0.064*k,radial.y*spread));
            var len: f32 = size*(1.0-0.073*k);
            var dir: vec3f = axis-ray*dot(ray,axis);
            var s: f32 = clamp(-dot(to,dir)/max(dot(dir,dir),0.00001),0.0,len);
            var z: f32 = dot(w+axis*s,ray);
            if (z >= closest || z <= 0.01) { continue; }
            var width: f32 = (0.0014+0.0044*sq(1.0-s/len))*uniforms.frost;
            var d: f32 = length(to+s*dir);
            var cover: f32 = sat(0.5+(width-d)/pixel)*sat(2.0*width/pixel);
            if (cover < 0.015) { continue; }
            var needle: vec3f = mix(vec3f(0.21,0.183,0.32),vec3f(1.32,1.66,2.37),sat(s/len));
            needle += vec3f(2.31,1.06,0.362)*sq(sat(0.27+dot(axis,sunDir())));
            var alpha: f32 = cover*reach*fade*(0.44+0.553*form);
            if (alpha > 0.5) { closest = z; }
            color = mix(color,needle,alpha);
        }
    }
    return vec4f(color,closest);
}

// The lens can look beyond the fine relief. Continue the valley on
// a snowfield whose uniforms.wind scours stay fixed to the ground as we fly.
fn outlyingSnow(eye: vec3f, ray: vec3f, t: f32, moved: f32) -> vec3f {
    var ground: f32 = select(moved*smoothstep(0.003,0.074,-ray.y), 0.0, moved<=0.0 || ray.y>=-0.003);
    var skyCol: vec3f = vec3f(0.0);
    if (ground < 1.0) { skyCol = sky(ray,t); }
    if (moved<=0.0 || ray.y>=-0.003) { return skyCol; }
    var d: f32 = min(490.0,(eye.y-0.08)/max(0.001,-ray.y));
    var q: vec2f = eye.xz+ray.xz*d;
    var glow: f32 = bell(2.6*(ray.x+0.51))*max(0.0,ray.z);
    var hill: f32 = fbm(q*0.061);
    var windward: f32 = fbm(q*vec2f(0.417,0.192)+vec2f(hill*2.71));
    var gravel: f32 = noise2(q*2.31);
    var snow: f32 = smoothstep(0.39,0.69,0.47*hill+0.38*windward+0.36*gravel);
    var stone: vec3f = vec3f(0.123,0.081,0.168)*(0.67+0.56*gravel);
    var ice: vec3f = vec3f(0.316,0.228,0.337)*(0.59+0.78*windward);
    var plain: vec3f = mix(stone,ice,snow);
    var facets: f32 = noise2(q*5.03+vec2f(hill,windward));
    plain += vec3f(0.29,0.251,0.35)*sq(facets)*uniforms.frost*(1.0-smoothstep(52.0,129.0,d));
    plain += vec3f(0.86,0.29,0.14)*glow*(0.17+0.38*windward+0.11*gravel);
    var fog: vec3f = vec3f(0.221,0.162,0.259)+vec3f(0.62,0.197,0.093)*glow;
    plain = mix(plain,fog,smoothstep(63.0,271.0,d));
    if (ground>=1.0) { return plain; }
    return mix(skyCol,plain,ground);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = tau();
    var moved: f32 = vistaMotion();
    var reachD: f32 = mix(93.0,145.0,moved);
    var d: f32 = trace(eye,ray,mix(0.41,0.023,moved),reachD,true);
    var c: vec3f = vec3f(0.0);
    var hitGround: bool = (d < reachD+4.0);
    var air: f32 = 0.0;
    if (hitGround) {
        var p: vec3f = eye+d*ray;
        var a: vec4f = field(p.xz);
        var wet: f32 = 0.0;
        if (a.y <= a.x) {
            c = stones(p,ray,a,t,d);
            if (moved>0.0) {
                // The traced envelope interpolates the higher of rock and
                // water at each corner. Keep that water over the bed.
                var film: f32 = smoothstep(0.001,0.021,surfaceHeight(p.xz)-a.x);
                var wash: f32 = 1.0-smoothstep(0.0,0.042,a.x-a.y);
                wet = moved*max(film,wash);
            }
        }
        if (a.y > a.x || wet > 0.0) {
            var therm: vec3f = thermal(p,ray,a,t,d);
            c = select(mix(c,therm,wet), therm, a.y > a.x);
        }
        var fog: vec3f = vec3f(0.271,0.167,0.236)+vec3f(0.721,0.139,0.063)*bell((ray.x+0.51)*2.71);
        var west: f32 = bell(2.21*(ray.x+0.51))*max(0.0,ray.z);
        var dawn: vec3f = vec3f(0.197,0.147,0.237)+vec3f(0.791,0.171,0.064)*west;
        fog = mix(fog,dawn,moved);
        c = mix(c,fog,smoothstep(3.0,69.0,d)*0.417);
        if (moved>0.0) {
            var valley: vec2f = (p.xz-vec2f(0.825,0.675))/vec2f(49.625,77.325);
            var gap: f32 = 49.625*(1.0-length(valley));
            var fringe: f32 = 1.0-smoothstep(0.21,17.71+4.0*noise2(p.xz*0.109),gap);
            var fade: f32 = smoothstep(reachD-27.0,reachD-2.0,d);
            air = max(fringe,fade);
        }
    }
    if (!hitGround || (moved>0.0 && air>0.0)) {
        var farCol: vec3f = outlyingSnow(eye,ray,t,moved);
        if (!hitGround) {
            c = farCol;
        } else {
            c = mix(c,farCol,moved*air);
            d = mix(d,160.0,moved*air);
        }
    }
    var rime: vec4f = crystals(eye,ray,vec4f(c,d));
    d = rime.a;
    c = rime.rgb;
    c = plume(eye,ray,vec4f(c,d),t,hashCell(cellIndex(floor(uv*uniforms.resolution))));
    if (moved>0.0 && uniforms.flurries>0.0) { c += moved*iceFlurry(eye,ray,d,t); }
    var sight: f32 = mix(1.0,smoothstep(reachD+0.5,159.9,d),moved);
    c += vec3f(0.74,0.123,0.043)*bell(length(ray-sunDir())*11.31)*sight;
    var q: vec2f = ray.xy-sunDir().xy;
    if (moved>0.0) {
        var lightAxis: vec3f = sunDir();
        var tangent: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),lightAxis));
        var vertical: vec3f = cross(lightAxis,tangent);
        var angular: vec2f = vec2f(dot(ray,tangent),dot(ray,vertical));
        q = mix(q,angular,moved);
        sight *= mix(1.0,smoothstep(0.51,0.99,dot(ray,lightAxis)),moved);
    }
    var beams: f32 = 0.0;
    var axis: vec2f = turn(q,-0.044);
    for (var i: i32 = 0; i < 6; i++) {
        beams += bell(axis.y/(0.00071+0.013*abs(axis.x)))*exp(-36.0*abs(axis.x));
        axis = vec2f(0.8660254*axis.x-0.5*axis.y,0.5*axis.x+0.8660254*axis.y);
    }
    c += vec3f(1.83,0.67,0.123)*beams*step(0.0,ray.z)*sight;
    return vec4f(c,d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
