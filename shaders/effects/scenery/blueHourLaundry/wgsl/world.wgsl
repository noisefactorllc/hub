// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var loomTex: texture_2d<f32>;
@group(0) @binding(2) var extentTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;
@group(0) @binding(4) var shootTex: texture_2d<f32>;
@group(0) @binding(5) var sprigTex: texture_2d<f32>;
@group(0) @binding(6) var coverTex: texture_2d<f32>;
@group(0) @binding(7) var plasterTex: texture_2d<f32>;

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

@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;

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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0/rigFov(),1.0/rigFov(),-1.0);
}

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.16*(uniforms.travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(uniforms.altitude-0.5)+0.038*sin(3.0*t),0.681*(uniforms.approach-0.5)-0.521);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.2);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var plane: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    var focal: f32 = 0.892;
    if (rigChanged()) { focal /= rigFov(); }
    plane = turn(plane,0.016*cos(2.0*t));
    var yz: vec2f = turn(vec2f(plane.y,focal),0.032-0.034*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(plane.x,yz.y),-0.047+0.061*(uniforms.travel-0.5)-0.043*sin(t));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn delta(p: f32) -> f32 { return abs(fract(p+0.5)-0.5); }
fn honey() -> vec3f { return vec3f(1.87,0.66,0.12)*(0.35+uniforms.lamps); }
fn primary() -> vec3f { return vec3f(-0.876,2.321,2.825); }
fn gradeAt(z: f32) -> f32 { return -0.141*floor(max(0.0,z-2.83)/0.589); }
fn castLight(p: vec3f) -> vec3f {
    var d: vec3f = primary()-p;
    var fall: f32 = 0.409/(0.086+dot(d,d));
    var z: f32 = clamp(floor((p.z-2.01)/3.39+0.5),1.0,6.0)*3.39+2.01;
    var q: vec3f = vec3f(-1.01,gradeAt(z)+1.96,z)-p;
    return honey()*(fall+0.38/(0.041+dot(q,q)));
}
fn box(eye: vec3f, rd: vec3f, center: vec3f, size: vec3f) -> vec4f {
    var inv: vec3f = mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),rd))/max(abs(rd),vec3f(0.000001));
    var m: vec3f = (center-eye)*inv;
    var h: vec3f = size*abs(inv);
    var a: vec3f = m-h;
    var b: vec3f = m+h;
    var d: f32 = max(a.x,max(a.y,a.z));
    if (d < 0.001 || d > min(b.x,min(b.y,b.z))) { return vec4f(0.0,0.0,0.0,180.0); }
    var n: vec3f = -sign(rd)*step(vec3f(d),a);
    return vec4f(n,d);
}
fn line(eye: vec3f, rd: vec3f, a: vec3f, b: vec3f) -> vec3f {
    var axis: vec3f = b-a;
    var p: vec3f = a-eye;
    var d: vec3f = axis-rd*dot(rd,axis);
    var u: f32 = sat(-dot(p,d)/max(0.00000001,dot(d,d)));
    var q: vec3f = p+axis*u;
    var t: f32 = dot(q,rd);
    return vec3f(length(q-rd*t),u,t);
}
fn orb(eye: vec3f, rd: vec3f, center: vec3f, r: vec3f) -> vec4f {
    var p: vec3f = (eye-center)/r;
    var d: vec3f = rd/r;
    var l: f32 = dot(d,d);
    var h: f32 = -dot(p,d)/l;
    var v: vec3f = p+h*d;
    var det: f32 = (1.0-dot(v,v))/l;
    if (det <= 0.0 || h <= 0.0) { return vec4f(0.0,0.0,0.0,180.0); }
    var f: f32 = sqrt(det);
    return vec4f(normalize((v-d*f)/r),h-f);
}

// Keep the original shot and its small camera moves on the same chart.
// The other chart wraps the bay continuously across the rear meridian.
fn bayAmount() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var angle: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,0.24,max(angle,rigFov()-1.0));
}

fn bayHorizon(rd: vec3f, amount: f32) -> vec4f {
    var radius: f32 = length(rd.xz);
    var facing: f32 = rd.z/max(0.00001,radius);
    var wrap: f32 = amount*(1.0-smoothstep(0.39,0.86,facing));
    var slope: f32 = rd.x/max(0.07,rd.z);
    var height: f32 = rd.y/max(0.07,mix(rd.z,radius,wrap));
    var bearing: f32 = 0.0;
    if (wrap>0.0 && radius>0.00001) { bearing = 8.13+atan2(rd.x,-rd.z); }
    return vec4f(slope,height,bearing,wrap);
}

fn cirrusAt(u: vec2f) -> f32 {
    return smoothstep(0.46,0.68,fbm(u+vec2f(0.47*fbm(u*3.41))));
}

fn sky(rd: vec3f, t: f32, horizon: vec4f, amount: f32) -> vec3f {
    var h: f32 = horizon.y;
    var phase: f32 = 0.041*uniforms.twilight;
    var amber: vec3f = vec3f(1.39,0.514,0.247);
    var east: f32 = mix(horizon.x,rd.x/max(length(rd.xz),0.00001),horizon.w);
    var shore: vec3f = mix(vec3f(0.973,0.253,0.336),amber,sat(0.31+0.54*east));
    var violet: vec3f = mix(vec3f(0.414,0.256,0.54),vec3f(0.201,0.321,0.972),smoothstep(0.039,0.39,h));
    var col: vec3f = mix(shore,violet,smoothstep(0.0,0.29+phase,h));
    col = mix(col,vec3f(0.083,0.183,0.584),smoothstep(0.22,0.62,h));
    var breeze: vec2f = vec2f(sin(t)*0.21,cos(t)*0.076);
    var overhead: f32 = amount*smoothstep(0.36,0.74,rd.y);
    var cover: f32 = 0.0;
    if (overhead<1.0) {
        var cirrus: f32 = 0.0;
        if (horizon.w<1.0) { cirrus = cirrusAt(vec2f(horizon.x*4.8,h*69.0)+breeze); }
        if (horizon.w>0.0) {
            var distant: f32 = cirrusAt(vec2f(horizon.z*4.8,h*69.0)+breeze);
            cirrus = mix(cirrus,distant,horizon.w);
        }
        cover = cirrus*0.49*exp(-8.16*abs(h-0.069));
    }
    if (overhead>0.0) {
        // Across the zenith use a tangent plane, where longitude is singular.
        var high: vec2f = rd.xz*(12.0/(1.0+rd.y));
        cover = mix(cover,0.104*cirrusAt(high+breeze),overhead);
    }
    col = mix(col,vec3f(0.126,0.074,0.209),cover);
    if (rd.z>0.0) {
        var v: vec2f = rd.xy/max(0.07,rd.z);
        var d: f32 = length(v-vec2f(0.498,0.407));
        var e: f32 = length(v-vec2f(0.494,0.409));
        col += vec3f(1.91,1.81,1.39)*(1.0-smoothstep(0.0121,0.0147,d))*smoothstep(0.011,0.014,e);
        col += vec3f(0.47,0.36,0.21)*0.11*exp(-21.0*d);
    }
    return col*(0.82+0.69*uniforms.twilight);
}

// Interpolate the island silhouette before testing visibility. This keeps
// one horizon and one line of lights throughout the overlap.
fn islandProfile(bearing: f32, h: f32, k: f32, moved: f32) -> vec3f {
    var u: f32 = bearing*9.61+124.1*k;
    var edge: f32 = 0.013+0.041*(fbm(vec2f(u,11.0))-0.38)+0.008*(fbm(vec2f(7.0*u,61.0))-0.47)+0.016*sin(0.71*u);
    edge -= 0.021*k;
    var lampsAlong: f32 = hashCell(vec2i(vec2f(floor(u*34.0),k)));
    // The nearest lights in the original shot are already in the fog.
    // In the open bay put that row above the waterline on the island.
    let row = h+0.014*k+0.006*lampsAlong;
    let raised = row-0.010*step(1.5,k);
    let light = mix(1.0-step(0.0014,abs(row)),1.0-step(0.0014,abs(raised)),moved);
    if (lampsAlong<=0.84) { lampsAlong = 0.0; }
    lampsAlong *= light;
    return vec3f(edge,noise2(vec2f(u*4.1,h*197.0)),lampsAlong);
}

fn coast(eye: vec3f, rd: vec3f, t: f32) -> vec4f {
    var amount: f32 = bayAmount();
    let moved = max(amount,smoothstep(0.0,0.24,max(length(eye-authoredEye()),1.0-rigFov())));
    var horizon: vec4f = bayHorizon(rd,amount);
    var h: f32 = horizon.y;
    var col: vec3f = vec3f(0.0);
    if (h>-0.063) {
        col = sky(rd,t,horizon,amount);
        if (h>0.102) { return vec4f(col,159.0); }
        for (var j: i32 = 0; j < 3; j++) {
            var k: f32 = f32(j);
            var island: vec3f = vec3f(0.0);
            if (horizon.w<1.0) { island = islandProfile(horizon.x,h,k,moved); }
            if (horizon.w>0.0) { island = mix(island,islandProfile(horizon.z,h,k,moved),horizon.w); }
            if (h<island.x) {
                var blue: vec3f = mix(vec3f(0.194,0.146,0.316),vec3f(0.071,0.082,0.211),k*0.45);
                col = blue*(0.73+0.49*island.y);
                if (h<island.x-0.004) { col += honey()*island.z; }
            }
        }
    }
    if (h > -0.026) { return vec4f(col,149.0); }
    var dist: f32 = (-6.1-eye.y)/rd.y;
    var p: vec3f = eye+rd*dist;
    var swell: vec2f = vec2f(sin(t),cos(t)*1.31);
    var ripple: vec2f = vec2f(0.46*cos(t*2.0),0.61*sin(t*3.0));
    var wave: f32 = noise2(p.xz*vec2f(0.731,5.91)+swell);
    var glint: f32 = fbm(p.xz*vec2f(1.3,5.91)+ripple);
    // Both swells live on the sea plane. The transverse one resolves
    // detail when the view looks along the original wave crests.
    var across: f32 = amount*smoothstep(0.39,0.86,abs(rd.x));
    if (across>0.0) {
        wave = mix(wave,noise2(p.zx*vec2f(0.731,5.91)+swell),across);
        glint = mix(glint,fbm(p.zx*vec2f(1.3,5.91)+ripple),across);
    }
    var sea: vec3f = mix(vec3f(0.009,0.019,0.089),vec3f(0.041,0.149,0.416),wave*0.372+0.39*glint+0.147);
    sea += vec3f(0.21,0.11,0.263)*exp(13.7*h)*glint;
    var harbor: f32 = smoothstep(0.11,0.32,horizon.x)*(1.0-smoothstep(0.32,0.367,horizon.x+0.091*wave));
    sea += vec3f(0.041,0.063,0.127)*sq(wave)*exp(h*3.73);
    if (rd.z>0.0) {
        sea += honey()*harbor*sq(sq(glint))*smoothstep(-0.238,-0.115,h)*(0.36+0.42*sin(horizon.x*187.0+0.439*wave));
    }
    for (var j: i32 = 0; j < 6; j++) {
        var a: f32 = f32(j);
        var bx: f32 = 0.161+0.101*a+0.031*sin(a*13.01);
        var z: f32 = 41.0+18.0*cos(3.71*a+1.81);
        var q: vec3f = vec3f(bx*z,-6.1+0.121*sin(t*3.0+a),z);
        var s: f32 = (z-eye.z)/rigDivide(rd.z);
        if (s<=0.0) { continue; }
        var boat: vec3f = eye+s*rd-q;
        var dx: f32 = abs(boat.x);
        var beam: f32 = exp(-4.1*abs(boat.x+0.56*(wave-0.5)))*exp(-0.93*abs(boat.y));
        // The reflection falls on foreground water before the hull.
        // Taper it within the beam of the boat and stop at its waterline.
        let footprint = smoothstep(0.0,0.08,s-dist)*(1.0-smoothstep(0.68,0.91,dx));
        beam *= mix(1.0,footprint,moved);
        sea += honey()*beam*sq(glint)*step(boat.y,0.0);
        if (s > dist+0.61) { continue; }
        if (j==2 || j==4) {
            var sail: f32 = 1.0-boat.y*0.478;
            var foot: f32 = 0.329+0.29*abs(boat.x);
            if (dx<0.96*sail && boat.y>foot) {
                sea = vec3f(0.419,0.359,0.447)*(0.93+0.29*sin(4.81*boat.x)-0.38*step(0.0,boat.x));
            }
        }
        if (dx < 0.042 && boat.y < 2.17 && boat.y > 0.0) { sea = vec3f(0.047,0.031,0.039); }
        if (dx < 0.91+0.31*boat.y && boat.y > -0.081 && boat.y < 0.213+0.083*dx) {
            sea = vec3f(0.59,0.419,0.436)*(0.33+0.63*smoothstep(0.04,0.12,boat.y));
        }
        if (length(boat.xy-vec2f(0.0,0.31)) < 0.097) { sea += honey()*2.7; }
    }
    var fog: vec3f = mix(sea,col,smoothstep(-0.063,-0.026,h)*0.49);
    return vec4f(fog,min(138.0,dist));
}

// A tapering promontory, built in receding terraces of lime-washed roofs.
// Clip each row in world space. A ray along the row may cross several
// homes before reaching the sea, even when it never crosses its centre.
fn townInverse(rd: vec3f) -> vec3f {
    return mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),rd))/max(abs(rd),vec3f(0.000001));
}

fn townSpan(eye: vec3f, inv: vec3f, lower: vec3f, upper: vec3f, limit: f32) -> vec2f {
    var a: vec3f = (lower-eye)*inv;
    var b: vec3f = (upper-eye)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    return vec2f(max(0.0,max(lo.x,max(lo.y,lo.z))),min(limit,min(hi.x,min(hi.y,hi.z))));
}

// Deep-set openings and a groin vault under a blue cupola.
fn church(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    var seat: vec3f = vec3f(0.69,-0.131,32.28);
    var local: vec3f = eye-seat;
    var span: vec2f = townSpan(local,townInverse(rd),vec3f(-0.91,-6.43,-0.94),vec3f(0.91,1.42,0.94),bg.a);
    if (span.y<=span.x) { return bg; }
    var hit: vec4f = bg;
    // The belfry footing passes through the neighbouring roofs into the rock.
    var foot: vec4f = box(local,rd,vec3f(0.0,-4.57,0.0),vec3f(0.89,1.84,0.92));
    if (foot.a<hit.a) {
        var base: vec3f = local+foot.a*rd;
        var stone: f32 = noise2(vec2f(base.x+base.z,base.y)*6.31);
        hit = vec4f(vec3f(0.17,0.134,0.236)*(0.61+0.39*stone+0.26*foot.y),foot.a);
    }
    var tower: vec4f = box(local,rd,vec3f(0.0,-1.36,0.0),vec3f(0.727,1.41,0.74));
    if (tower.a<hit.a) {
        var q: vec3f = local+tower.a*rd;
        var axis: f32 = q.x;
        if (abs(tower.x)>0.5) { axis = q.z; }
        var arch: f32 = length(vec2f(delta(1.49*axis)*0.671,max(q.y+0.417,0.0)))-0.182;
        var lime: vec3f = vec3f(0.516,0.52,0.724)*(0.36+0.56*sat(-tower.z));
        if (arch<0.0 && q.y> -1.218) {
            lime = mix(honey()*1.83,vec3f(0.021,0.018,0.037),smoothstep(-0.117,-0.046,arch));
        }
        if (q.y> -0.131 || abs(q.y+1.34)<0.037) { lime *= 1.39; }
        hit = vec4f(lime,tower.a);
    }
    var cap: vec4f = orb(local,rd,vec3f(0.0),vec3f(0.817,0.981,0.817));
    if (cap.a>0.001 && cap.a<hit.a && local.y+rd.y*cap.a>0.0) {
        var flutes: f32 = abs(sin(6.0*atan2(cap.z,cap.x)));
        var blue: vec3f = vec3f(0.049,0.167,0.431)*(0.32+0.76*cap.y+0.29*flutes);
        hit = vec4f(blue+vec3f(0.24,0.082,0.026)*sat(-cap.x),cap.a);
    }
    var finial: vec4f = box(local,rd,vec3f(0.0,1.13,0.0),vec3f(0.043,0.28,0.049));
    var bar: vec4f = box(local,rd,vec3f(0.0,1.25,0.0),vec3f(0.174,0.047,0.051));
    if (min(finial.a,bar.a)<hit.a) { hit = vec4f(0.234,0.149,0.041,min(finial.a,bar.a)); }
    return hit;
}
fn terraces(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    var inv: vec3f = townInverse(rd);
    var bounds: vec2f = townSpan(eye,inv,vec3f(-19.0,-6.62,14.41),vec3f(17.0,5.1,63.79),bg.a);
    // Uphill shelves connect the village to the back of the lane houses.
    var uphill: vec2f = townSpan(eye,inv,vec3f(-20.8,-6.62,-1.6),vec3f(-5.121,6.0,14.55),bg.a);
    var firstRow: i32 = 0;
    if (uphill.y>uphill.x) { firstRow = -6; }
    if (bounds.y<=bounds.x && firstRow==0) { return bg; }
    var hit: vec4f = bg;
    var normal: vec3f = vec3f(0.0);
    var uv: vec3f = vec3f(0.0);
    var tile: f32 = 0.0;
    for (var i: i32 = firstRow; i < 17; i++) {
        var k: f32 = f32(i);
        var z: f32 = 16.19+2.86*k;
        var shore: f32 = -1.41+0.34*k+0.118*sq(k-6.0)+1.33*sin(1.53*k);
        if (i < 4) { shore = -2.79; }
        var width: f32 = 8.1+0.91*sin(k*2.31);
        var west: f32 = min(shore-6.71-width,-16.1+0.168*sq(max(0.0,k-7.0))+0.47*sin(k*2.55));
        var east: f32 = shore-6.71+width;
        var rise: f32 = -0.0621*z-0.11*shore-1.21;
        if (k < 6.0) { rise -= 1.34; }
        var depth: f32 = 1.72;
        var setback: f32 = 0.0;
        if (i<0) {
            var row: f32 = k+6.0;
            z = -0.24+2.685*row;
            depth = 1.36;
            west = -12.6-1.016*row+0.58*sin(1.74*row);
            east = -5.121;
            shore = east-1.15;
            rise = -0.12-0.59*row;
            setback = 0.77+0.13*sin(1.87*row);
        } else if (i<4) {
            // Keep the basalt behind the stair edge at the downhill end.
            east = min(east,-1.793-0.041*(z+depth));
        }
        var span: vec2f = townSpan(eye,inv,vec3f(west-2.7,-6.62,z-depth),vec3f(east+0.72,6.0,z+depth+0.04),hit.a);
        if (span.y<=span.x) { continue; }
        // Interlocking basalt shelves reach below the waterline.
        var rock: vec3f = vec3f(0.5*(west+east),rise-3.31,z);
        var slab: vec4f = box(eye,rd,rock,vec3f(0.5*(east-west),3.31,depth));
        if (i<0) {
            // Break the exposed edge into rounded spurs at the water.
            var spur: vec3f = vec3f(west+0.24,min(-3.81,rise-3.03),z);
            var crag: vec4f = orb(eye,rd,spur,vec3f(2.23+0.51*sin(k*2.15),2.72,1.35));
            if (crag.a>0.001 && crag.a<slab.a) { slab = crag; }
        }
        if (slab.a < hit.a) {
            hit = vec4f(vec3f(0.0),slab.a);
            normal = slab.xyz;
            tile = -1.0;
        }
        var ends: vec2f = vec2f(eye.x+setback)+rd.x*span;
        var first: i32 = i32(ceil((min(ends.x,ends.y)-1.147)/2.29-0.49));
        var last: i32 = i32(floor((max(ends.x,ends.y)+1.147)/2.29-0.49));
        for (var j: i32 = first; j <= last; j++) {
            var col: f32 = f32(j);
            var key: vec2f = vec2f(k,col);
            var a: f32 = hashCell(vec2i(key));
            var b: f32 = hashCell(vec2i(key+vec2f(51.0,91.0)));
            var x: f32 = (col+0.49)*2.29-setback;
            var halfWidth: f32 = 0.91+0.236*b;
            if (x > shore || x-halfWidth < west || b < 0.071) { continue; }
            var h: f32 = -0.067*z-0.188*x+2.14*a+0.63+0.469*sin(x*1.59)+0.181*cos(2.09*z);
            if (k < 6.0) { h -= 2.94; }
            var offset: f32 = 0.36*b;
            var halfDepth: f32 = 1.26+0.131*a;
            if (i<0) {
                h = 3.87-0.354*(z+1.16)+0.147*(-x-5.12)+1.64*(a-0.36)+0.18*sin(x*1.59);
                offset = 0.16*(b-0.5);
                halfDepth = 1.07+0.19*a;
            }
            var center: vec3f = vec3f(x,h-3.19,z+offset);
            var house: vec4f = box(eye,rd,center,vec3f(halfWidth,3.19,halfDepth));
            if (house.a < hit.a) {
                normal = house.xyz;
                hit = vec4f(vec3f(0.0),house.a);
                uv = eye+house.a*rd-center;
                tile = a;
            }
            // Continue the high houses into the shelf with a masonry plinth.
            var top: f32 = h-6.34;
            if (top>rise && top> -6.1) {
                var bottom: f32 = min(-6.41,rise-0.11);
                var base: vec3f = vec3f(x,0.5*(top+bottom),center.z);
                var foot: vec4f = box(eye,rd,base,vec3f(halfWidth,0.5*(top-bottom),halfDepth));
                if (foot.a<hit.a) {
                    normal = foot.xyz;
                    hit = vec4f(vec3f(0.0),foot.a);
                    tile = -1.0;
                }
            }
        }
    }
    if (dot(normal,normal) > 0.49) {
        if (tile < 0.0) {
            var p: vec3f = eye+rd*hit.a;
            var u: vec2f = vec2f(p.x+0.71*p.z,p.y+0.13*p.x);
            if (normal.y > 0.5) { u = p.xz; }
            var fault: f32 = fbm(u*vec2f(2.7,1.3)+vec2f(noise2(u*7.4)));
            var rock: vec3f = mix(vec3f(0.067,0.041,0.097),vec3f(0.193,0.147,0.219),fault);
            rock *= 0.39+0.81*noise2(u*6.41)+0.51*normal.y;
            rock += vec3f(0.106,0.102,0.171)*(1.0-smoothstep(0.0,0.27,p.y+6.13));
            return vec4f(rock,hit.a);
        }
        var x: f32 = uv.x;
        if (abs(normal.x) > 0.5) { x = uv.z; }
        var p: vec3f = eye+rd*hit.a;
        var gap: f32 = 3.19-uv.y;
        var wash: f32 = noise2(p.xy*8.97)+noise2(p.zy*16.21)*0.32;
        if (normal.y>0.5) {
            var roof: f32 = noise2(p.xz*8.97)+noise2(p.zx*16.21)*0.32;
            wash = mix(wash,roof,smoothstep(0.17,0.44,-rd.y));
        }
        var wall: vec3f = mix(vec3f(0.257,0.269,0.431),vec3f(0.614,0.598,0.787),tile);
        wall *= (0.491+0.56*normal.y+0.33*sat(-normal.z))*(0.69+0.44*wash);
        if (normal.y < 0.5) {
            var lattice: vec2f = vec2f(x*(0.84+0.57*tile)+1.137*tile,(gap-0.692)*0.849);
            var q: vec2f = fract(lattice+vec2f(0.5))-vec2f(0.5);
            var key: vec2f = floor(lattice+vec2f(0.5))+vec2f(114.0*tile);
            var glow: f32 = smoothstep(0.378,0.569,hashCell(vec2i(key)));
            var arch: f32 = max(length(vec2f(q.x,max(-q.y-0.089,0.0)))-0.141,q.y-0.219);
            var lintel: f32 = max(abs(q.x)-0.213,abs(q.y-0.226)-0.024);
            var shade: f32 = 1.0-smoothstep(0.0,0.23,abs(gap-0.193));
            wall *= 1.0-0.39*shade;
            if (abs(q.x)<0.27 && abs(q.y)<0.217 && tile<0.59) { wall *= vec3f(0.136,0.229,0.44); }
            if (gap<0.103 || lintel<0.0) { wall += vec3f(0.194,0.167,0.243); }
            var emission: vec3f = honey()*glow*(1.35+2.34*hashCell(vec2i(key+vec2f(19.31))));
            wall += emission*(0.157*exp(-6.71*abs(arch))+0.216*exp(-7.91*length(q+vec2f(0.31,0.0))));
            if (arch < 0.0) { wall = vec3f(0.013,0.017,0.057)+emission*(0.41+0.59*smoothstep(0.01,0.041,abs(q.x))); }
        } else {
            wall *= 0.739+0.287*smoothstep(0.71,0.921,abs(uv.x));
            if (tile>0.72) { wall *= vec3f(0.812,0.524,0.48)*(0.69+0.28*sq(sin(p.x*39.0))); }
        }
        wall *= 0.59+0.41*smoothstep(-6.34,-4.61,p.y);
        hit = vec4f(mix(wall,vec3f(0.159,0.184,0.359),0.36*smoothstep(16.0,73.0,hit.a)),hit.a);
    }
    return hit;
}
// Rough lime and exposed aggregate. Light pooling follows the window and lantern positions.
fn recess(q: vec2f) -> vec4f {
    var u: vec2f = min(fract(q/2.33)*448.0,vec2f(447.99997));
    var i: vec2i = vec2i(u);
    var j: vec2i = (i+vec2i(1))%vec2i(448);
    var a: vec2f = fract(u);
    return mix(mix(textureLoad(plasterTex,i,0),textureLoad(plasterTex,vec2i(j.x,i.y),0),a.x),
               mix(textureLoad(plasterTex,vec2i(i.x,j.y),0),textureLoad(plasterTex,j,0),a.x),a.y);
}
fn lime(p: vec3f, n: vec3f, u: vec2f, corner: f32, rd: vec3f) -> vec3f {
    var east: vec3f = vec3f(0.0,0.0,1.0);
    var north: vec3f = vec3f(0.0,1.0,0.0);
    if (abs(n.z)>0.5 || n.y>0.5) { east = vec3f(1.0,0.0,0.0); }
    if (n.y>0.5) { north = vec3f(0.0,0.0,1.0); }
    var shiftUV: vec2f = vec2f(dot(rd,east),dot(rd,north))*(0.023/max(0.25,abs(dot(n,rd))));
    var start: vec2f = u+vec2f(0.013*sin(3.24*u.y),0.061*sin(u.x*1.63));
    var raw: vec4f = recess(start);
    var q: vec2f = start+shiftUV*raw.x;
    var mat: vec4f = recess(q);
    q = start+shiftUV*mix(raw.x,mat.x,0.62);
    mat = recess(q);
    var slope: vec2f = vec2f(recess(q+vec2f(0.0046,0.0)).x,recess(q+vec2f(0.0,0.0046)).x)-vec2f(mat.x);
    var relief: vec3f = normalize(n+6.23*(east*slope.x+north*slope.y));
    var hole: f32 = smoothstep(0.623,0.751,mat.a+0.076*corner);
    var grain: f32 = noise2(q*371.0);
    var dust: f32 = fbm(q*2.73+vec2f(0.641*mat.z));
    var facing: f32 = sat(0.52+0.49*dot(relief,normalize(vec3f(0.48,0.86,-0.24))));
    var base: vec3f = mix(vec3f(0.631,0.548,0.708),vec3f(0.261,0.143,0.073),max(mat.y,hole));
    var chalk: f32 = (0.267+0.92*mat.z+0.62*grain)*(1.39-0.54*dust-0.53*mat.x);
    var skyFill: f32 = (0.36+0.64*facing)*(0.54+0.52*uniforms.twilight);
    var primaryWeight: f32 = 1.0-smoothstep(2.91,5.82,p.z);
    var lamp: vec3f = normalize(mix(vec3f(-1.07,gradeAt(p.z)+1.84,p.z+0.371),primary(),primaryWeight)-p);
    var direct: vec3f = castLight(p)*(0.14+1.91*sat(dot(relief,lamp)));
    var sun: vec3f = honey()*(0.01+0.121*facing)*sq(mat.z);
    return (base*skyFill+sun+direct)*chalk*(1.0-0.11*corner);
}
fn wood(p: vec3f, q: vec2f) -> vec3f {
    var growth: f32 = fbm(q*vec2f(21.7,2.06));
    var flake: f32 = fbm(q*vec2f(64.0,23.1)+vec2f(growth));
    var chip: f32 = smoothstep(0.721,0.814,flake+0.211*growth);
    var enamel: vec3f = mix(vec3f(0.013,0.046,0.211),vec3f(0.46,0.28,0.119),chip);
    var dry: f32 = noise2(q*vec2f(191.0,67.0));
    enamel *= 0.35+1.19*dry;
    enamel += vec3f(0.059,0.054,0.039)*sq(dry)*sq(growth);
    return enamel*(0.513+1.43*sq(growth)+0.47*flake)+castLight(p)*(0.041+0.491*chip);
}
fn handle(p: vec3f, n: vec3f, rd: vec3f) -> vec3f {
    var r: vec3f = reflect(rd,n);
    var shine: f32 = pow(sat(dot(r,normalize(primary()-p))),17.0);
    var edge: f32 = sq(1.0-sat(-dot(n,rd)));
    return vec3f(0.193,0.097,0.036)*(0.26+0.65*sat(n.y))+honey()*(1.93*shine+0.27*edge+0.16*sq(sin(6.4*r.y)));
}
fn blueDoor(p: vec3f) -> vec3f {
    var q: vec2f = vec2f(p.z-1.99,p.y);
    var x: f32 = abs(q.x);
    var paint: vec3f = wood(p,q);
    var inset: f32 = min(0.379-x,0.471-delta((p.y-0.58)/1.201)*1.19);
    var frame: f32 = abs(inset-0.035);
    if (inset > 0.0) {
        paint *= 0.17+1.04*smoothstep(0.0,0.061,inset);
        if (inset > 0.083) { paint *= 0.31+0.69*smoothstep(0.0,0.049,delta(q.x*6.3)); }
        paint += vec3f(0.432,0.259,0.157)*exp(-167.0*frame);
    }
    paint *= 0.49+0.54*smoothstep(0.0,0.083,0.49-x);
    if (x > 0.491 || p.y > 2.461) { paint *= 0.6; }
    if (abs(x-0.501) < 0.008 || abs(p.y-2.46) < 0.013) { paint *= 0.11; }
    if (abs(q.x+0.324) < 0.046 && abs(p.y-1.29) < 0.183) {
        paint = vec3f(0.21,0.071,0.014)*(0.6+0.49*sq(sin(p.z*91.0)));
    }
    return paint;
}
// Project the plaster on the face that the ray entered, including the
// backs of the houses and the outside of the retaining wall.
fn wallUV(p: vec3f, normal: vec3f) -> vec2f {
    if (abs(normal.z)>0.5) { return p.xy; }
    if (abs(normal.y)>0.5) { return p.xz; }
    return p.zy;
}

fn landingEdge(k: f32, x: f32) -> f32 {
    var endZ: f32 = 3.419+0.589*k+0.081*sin(2.79*k)+0.088*sin(0.93*k);
    endZ += 0.029*sin(1.57*k)*x+0.064*(noise2(vec2f(x*3.41,k))-0.51);
    return endZ-0.026*sq(noise2(vec2f(x*21.31,k)));
}

fn seawall(p: vec3f, normal: vec3f, rd: vec3f) -> vec3f {
    var u: vec2f = wallUV(p,normal);
    var row: f32 = u.y*3.17+0.069*noise2(u*11.2);
    var joint: f32 = u.x*1.79+hashCell(vec2i(vec2f(floor(row),8.1)))+0.037*noise2(u*9.7);
    var course: f32 = smoothstep(0.018,0.085,min(delta(row),delta(joint)));
    var tone: f32 = hashCell(vec2i(floor(vec2f(joint,row))));
    var wall: vec3f = lime(p,normal,u,0.4,rd);
    var dry: f32 = smoothstep(-6.14,-5.61,p.y-0.11*noise2(u*2.1));
    var chalk: vec3f = mix(vec3f(0.116,0.127,0.213),vec3f(0.47,0.43,0.51),dry);
    return wall*chalk*(0.38+0.47*course+0.33*tone);
}

// Close the long sides of the descending stair flight to the water.
// Its risers meet the same irregular nosing as the wet treads.
fn supportLane(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    var result: vec4f = bg;
    var normal: vec3f = vec3f(0.0);
    var lateral: f32 = rd.x+0.041*rd.z;
    if (abs(lateral)>0.00001) {
        var side: f32 = -sign(lateral);
        var d: f32 = (side*1.793-eye.x-0.041*eye.z)/lateral;
        if (d>0.001 && d<result.a) {
            var p: vec3f = eye+rd*d;
            var k: f32 = max(0.0,floor((p.z-3.419)/0.589));
            if (p.z>landingEdge(k,p.x)) { k += 1.0; }
            if (p.z>landingEdge(k,p.x)) { k += 1.0; }
            if (p.z>= -1.6 && k<=37.0 && p.y<= -0.141*k && p.y>= -6.1) {
                result.a = d;
                normal = normalize(vec3f(side,0.0,side*0.041));
            }
        }
    }
    if (rd.z< -0.00001) {
        for (var j: i32 = 0; j<38; j++) {
            var k: f32 = 37.0-f32(j);
            var d: f32 = (3.419+0.589*k-eye.z)/rd.z;
            var pad: f32 = 0.35/(-rd.z);
            if (d+pad<0.0) { continue; }
            if (d-pad>result.a) { break; }
            var h: f32 = -0.141*k;
            var low: f32 = h-0.142;
            if (j==0) { low = -6.1; }
            var y: f32 = eye.y+d*rd.y;
            if (y-abs(rd.y)*pad>h || y+abs(rd.y)*pad<low) { continue; }
            for (var r: i32 = 0; r<3; r++) {
                var x: f32 = eye.x+rd.x*d;
                d = (landingEdge(k,x)-eye.z)/rd.z;
            }
            var p: vec3f = eye+rd*d;
            if (d>0.001 && d<result.a && abs(p.x+0.041*p.z)<=1.793 && p.y<=h && p.y>=low) {
                result.a = d;
                normal = vec3f(0.0,0.0,1.0);
            }
        }
    }
    if (result.a<bg.a) {
        var p: vec3f = eye+rd*result.a;
        result = vec4f(seawall(p,normal,rd),result.a);
    }
    return result;
}

// A camera inside a room sees the exit face instead of the street
// fixtures beyond the walls. The exterior keeps its exact intersections.
fn room(eye: vec3f, rd: vec3f, center: vec3f, size: vec3f) -> vec4f {
    var local: vec3f = eye-center;
    if (any(abs(local)>=size)) { return box(eye,rd,center,size); }
    var farSide: vec3f = (size-sign(rd)*local)/max(abs(rd),vec3f(0.000001));
    var d: f32 = min(farSide.x,min(farSide.y,farSide.z));
    return vec4f(sign(rd)*step(farSide,vec3f(d)),d);
}

// Trace a chipped bullnose along each landing. The edge radius
// changes along its length and the wet surface curls over the lip.
fn tread(eye: vec3f, rd: vec3f, k: f32) -> vec2f {
    var height: f32 = -0.141*k;
    var d: f32 = (height-eye.y)/rd.y;
    var p: vec3f = eye+rd*d;
    var endZ: f32 = 3.419+0.589*k+0.081*sin(2.79*k)+0.088*sin(0.93*k);
    if (d<=0.001 || p.z< -1.6 || p.z>endZ+0.175 || abs(p.x+0.041*p.z)>1.793) { return vec2f(180.0,0.0); }
    var r: f32 = 0.043+0.016*sin(0.381*k)+0.018*noise2(vec2f(p.x*7.81,k));
    endZ = landingEdge(k,p.x);
    if (p.z<endZ-r) { return vec2f(d,0.0); }
    var v: vec2f = rd.zy;
    var o: vec2f = vec2f(p.z-endZ+r,r);
    var mid: f32 = -dot(o,v)/dot(v,v);
    var q: vec2f = o+v*mid;
    var det: f32 = r*r-dot(q,q);
    if (det<0.0 || mid<0.0) { return vec2f(180.0,0.0); }
    var deltaT: f32 = mid-sqrt(det/dot(v,v));
    return vec2f(d+deltaT,sat((o.x+deltaT*v.x)/r));
}
fn walk(p: vec3f, rd: vec3f, t: f32, lip: f32) -> vec3f {
    var q: vec2f = p.xz*vec2f(2.513,3.96);
    q += 0.187*vec2f(noise2(q*3.4),noise2(q*4.3));
    var base: vec2f = floor(q);
    var first: f32 = 9.0;
    var second: f32 = 10.0;
    var id: f32 = 0.0;
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var key: vec2f = base+vec2f(f32(i),f32(j));
            var b: f32 = hashCell(vec2i(key));
            var diff: vec2f = q-key-vec2f(0.13)-vec2f(b,hashCell(vec2i(key+vec2f(71.0))))*0.74;
            var d: f32 = dot(diff,diff);
            if (d < first) { id = b; second = first; first = d; }
            else if (d < second) { second = d; }
        }
    }
    var w: f32 = sqrt(second)-sqrt(first);
    var stucco: vec4f = recess(p.xz);
    var curb: vec2f = p.xz+rd.xz*(stucco.x*0.018/max(abs(rd.y),0.18));
    var grit: f32 = recess(curb).x;
    var grain: f32 = noise2(q*69.0);
    var relief: f32 = fbm(q*2.71);
    var mortar: f32 = 1.0-smoothstep(0.021,0.121,w+0.081*(grain-0.5));
    var damp: f32 = smoothstep(0.018,0.61,uniforms.wetness*1.41-0.73*relief);
    var stone: vec3f = mix(vec3f(0.087,0.057,0.091),vec3f(0.436,0.294,0.334),id)*(0.23+0.86*relief+0.19*grain);
    var color: vec3f = mix(stone,vec3f(0.651,0.536,0.551)*(0.39+0.89*grain),mortar);
    var n: vec3f = normalize(vec3f(0.218*(grain-0.5)+0.29*(relief-0.47),1.0,0.29*(noise2(q*11.0)-0.5)));
    var slope: vec2f = vec2f(recess(curb+vec2f(0.0051,0.0)).x,recess(curb+vec2f(0.0,0.0051)).x)-vec2f(grit);
    n = normalize(n+vec3f(slope.x*1.231,-lip*0.161,lip+1.231*slope.y));
    color *= (1.28-0.786*grit)*(1.0+0.39*n.x-0.58*n.z);
    var r: vec3f = reflect(rd,n);
    var bounce: vec3f = vec3f(0.036,0.081,0.19)*(0.54+0.71*uniforms.twilight);
    for (var j: i32 = 0; j < 6; j++) {
        var z: f32 = f32(j)*3.39+2.01;
        var lamp: vec3f = vec3f(-1.01,gradeAt(z)+1.96,z);
        if (j == 0) { lamp = primary(); }
        var d: vec3f = lamp-p;
        var spec: f32 = pow(sat(dot(r,normalize(d))),143.0);
        bounce += honey()*spec*3.38/(1.0+0.047*dot(d,d));
    }
    var chipped: f32 = sq(sin(5.81*p.z+2.53*p.x));
    var stepAt: f32 = floor(-p.y/0.141+0.01);
    var zEdge: f32 = 3.419+0.589*stepAt+0.081*sin(2.79*stepAt)+0.088*sin(0.93*stepAt);
    var edge: f32 = zEdge-p.z+0.057*(grain-0.5);
    var worn: f32 = 1.0-smoothstep(0.029,0.111,edge);
    color += 0.73*vec3f(0.611,0.729,1.18)*sq(sat(abs(p.z-4.8)*0.316))*sq(1.0-abs(rd.y))*grain*(1.0-mortar);
    var ao: f32 = 0.27+0.73*smoothstep(0.0,0.419,min(1.29+p.x,1.04-p.x));
    color += castLight(p)*vec3f(0.67,0.44,0.29);
    color += bounce*damp*(1.0-mortar*0.81)*(0.37+1.01*grain);
    color += (0.3*grain+0.13*chipped)*worn*vec3f(0.921,0.724,0.639);
    color *= ao*(1.0-lip*0.81);
    color *= 0.51+0.49*smoothstep(0.0,0.111,edge);
    color += honey()*worn*grain*(0.151+0.219*sq(grain));
    var gap: f32 = p.z-(2.83+0.589*stepAt+0.081*sin(2.79*(stepAt-1.0))+0.088*sin(0.93*(stepAt-1.0)));
    if (stepAt>0.0) { color *= 0.24+0.76*smoothstep(0.0,0.341,gap); }
    var dt: vec2f = (p.xz-vec2f(-0.927,3.007))*vec2f(3.19,3.41);
    color *= 1.0-0.91*exp(-0.83*dot(dt,dt));
    color *= 1.0-0.41*exp(-1.11*dot(p.xz-vec2f(0.89,2.37),p.xz-vec2f(0.89,2.37)));
    var root: vec2f = p.xz-vec2f(0.827,1.789);
    var footprint: f32 = exp(-dot(root,root)*15.1);
    color *= 1.0-0.96*footprint;
    var petal: f32 = noise2(q*7.1);
    if (petal > 0.905 && abs(p.x) > 0.41) { color = vec3f(0.48,0.008,0.071)*(0.51+0.41*id); }
    return color;
}

fn laneHit(eye: vec3f, rd: vec3f, t: f32, behind: vec4f) -> vec4f {
    var hit: vec4f = behind;
    var face: f32 = 0.0;
    var house: f32 = 0.0;
    var normal: vec3f = vec3f(0.0);
    var offset: f32 = 0.0;
    // The sloping lane is a stack of horizontal slabs. Start at the first reachable rise.
    if (rd.y < -0.001) {
        var visible: f32 = (3.749-eye.z+eye.y*rd.z/rd.y)/max(0.000001,0.589+0.141*rd.z/rd.y);
        var first: i32 = 0;
        if (rd.y < -0.241*rd.z) { first = i32(clamp(floor(-visible),0.0,38.0)); }
        for (var i: i32 = first; i < 38; i++) {
            var k: f32 = f32(i);
            if ((-eye.y-0.141*k)/rd.y>=hit.a) { break; }
            var stone: vec2f = tread(eye,rd,k);
            if (stone.x<hit.a) {
                hit = vec4f(vec3f(0.0),stone.x);
                offset = stone.y;
                face = 1.0;
                break;
            }
        }
    }
    for (var i: i32 = 0; i < 7; i++) {
        var j: f32 = f32(i);
        var z: f32 = 2.013+3.39*j;
        if (i>0 && z-2.51 > eye.z+max(0.0,rd.z)*hit.a) { break; }
        var rise: f32 = gradeAt(z+1.69);
        var x: f32 = -1.233-0.151*j-0.19*hashCell(vec2i(vec2f(j,67.0)));
        var top: f32 = rise+2.41+1.19*hashCell(vec2i(vec2f(j,7.0)));
        if (i == 0) { x = -1.289; top = 4.61; }
        // The nearest house wraps the landing and meets the uphill row.
        var centerZ: f32 = z;
        var halfDepth: f32 = 1.699;
        if (i==0) { centerZ = 1.056; halfDepth = 2.656; }
        var wall: vec4f = room(eye,rd,vec3f(x-1.916,top-3.41,centerZ),vec3f(1.916,3.41,halfDepth));
        if (eye.y<top-6.82 || eye.y+rd.y*hit.a<top-6.82) {
            var bottom: f32 = top-6.82;
            if (bottom> -6.1) {
                var block: vec4f = box(eye,rd,vec3f(x-1.916,(bottom-6.18)*0.5,centerZ),vec3f(1.916,(bottom+6.18)*0.5,halfDepth));
                if (block.a<hit.a) {
                    hit = vec4f(vec3f(0.0),block.a);
                    normal = block.xyz;
                    face = 7.0;
                }
            }
        }
        if (wall.a < hit.a) {
            normal = wall.xyz;
            face = 2.0;
            hit = vec4f(vec3f(0.0),wall.a);
            house = j;
            offset = x;
        }
    }
    for (var i: i32 = 0; i < 21; i++) {
        var z: f32 = 1.11+1.178*f32(i);
        var rise: f32 = gradeAt(z);
        if (i == 0) { rise = 0.0; }
        var x: f32 = 1.083-0.041*z+0.184*sin(0.671*z-1.163)+0.061*sin(1.917*z);
        var top: f32 = rise+0.664+0.118*sin(z*2.361)+0.184*cos(1.591*z);
        var dz: f32 = 0.592;
        var center: f32 = z;
        if (i==0) { center = 0.051; dz = 1.651; }
        var wall: vec4f = box(eye,rd,vec3f(x+0.237,top-1.94,center),vec3f(0.237,1.94,dz));
        if (wall.a>=hit.a) { continue; }
        // Replace the exposed arris with a quarter-cylinder clipped
        // to the same pair of end planes as the parapet block.
        var lip: f32 = 0.049+0.014*sin(3.11*z);
        var pivot: vec2f = vec2f(x+lip,top-lip);
        var intersection: vec3f = eye+rd*wall.a;
        var u: vec2f = intersection.xy-pivot;
        if (u.x<0.0 && u.y>0.0 && dot(u,u)>lip*lip) {
            var gain: f32 = dot(rd.xy,rd.xy);
            var proj: f32 = dot(rd.xy,u);
            var disc: f32 = proj*proj-gain*(dot(u,u)-lip*lip);
            if (proj>=0.0 || disc<0.0 || gain<0.0000001) { continue; }
            var ahead: f32 = (-proj-sqrt(disc))/gain;
            if (abs(intersection.z+ahead*rd.z-center)>dz) { continue; }
            wall = vec4f(normalize(u+rd.xy*ahead),0.0,wall.a+ahead);
        }
        if (wall.a < hit.a) {
            hit = vec4f(vec3f(0.0),wall.a);
            normal = wall.xyz;
            house = z;
            offset = x;
            face = 3.0;
        }
    }
    // Shallow stoops between the stairs and the recessed houses.
    for (var i: i32 = 0; i<9; i++) {
        var ji: f32 = f32(i);
        var z: f32 = 2.989+0.971*ji;
        if (z>eye.z+max(0.0,rd.z)*hit.a+0.51) { break; }
        var x: f32 = -0.659-ji*0.093+0.109*cos(1.36*ji);
        var y: f32 = 0.119+gradeAt(z)+0.139*sq(sin(ji*0.671));
        var stepBox: vec4f = box(eye,rd,vec3f(x-0.52,y-0.53,z),vec3f(0.52,0.53,0.487));
        if (stepBox.a<hit.a) {
            normal = stepBox.xyz;
            face = 6.0;
            hit = vec4f(vec3f(0.0),stepBox.a);
            offset = x;
            house = z;
        }
    }
    var door: vec4f = box(eye,rd,vec3f(-1.274,1.306,1.99),vec3f(0.069,1.296,0.558));
    if (door.a < hit.a) { hit = vec4f(vec3f(0.0),door.a); face = 4.0; normal = door.xyz; }
    for (var j: i32 = 0; j < 2; j++) {
        var y: f32 = 0.581+1.201*f32(j);
        for (var k: i32 = 0; k < 4; k++) {
            var size: vec3f = vec3f(0.025,0.031,0.417);
            var center: vec3f = vec3f(-1.201,y-0.49+0.98*f32(k),1.99);
            if (k > 1) {
                size = vec3f(0.026,0.463,0.031);
                center = vec3f(-1.201,y,1.601+0.778*f32(k-2));
            }
            var trim: vec4f = box(eye,rd,center,size);
            if (trim.a < hit.a) { hit = vec4f(vec3f(0.0),trim.a); face = 4.0; normal = trim.xyz; }
        }
    }
    var knob: vec4f = orb(eye,rd,vec3f(-1.136,1.322,1.774),vec3f(0.048,0.031,0.131));
    var shaft: vec4f = box(eye,rd,vec3f(-1.17,1.322,1.667),vec3f(0.067,0.028,0.029));
    if (shaft.a < knob.a) { knob = shaft; }
    if (knob.a < hit.a) { hit = vec4f(vec3f(0.0),knob.a); face = 5.0; normal = knob.xyz; }
    var p: vec3f = eye+rd*hit.a;
    var color: vec3f = hit.rgb;
    if (face == 1.0) { color = walk(p,rd,t,offset); }
    if (face == 2.0) {
        var z: f32 = 2.013+3.39*house;
        var h: f32 = p.y-gradeAt(z);
        var u: vec2f = wallUV(p,normal);
        var d: f32 = 1.696-abs(p.z-z);
        color = lime(p,normal,u,exp(-3.81*abs(d)),rd);
        var x: f32 = p.z-z-0.061;
        if (house == 0.0) {
            x = p.z-3.294;
            if (p.z<0.314) { x = p.z+0.673; }
        }
        var w: f32 = min(0.371-abs(x),0.553-abs(h-1.453));
        if (normal.x > 0.5 && w > -0.113) {
            color = wood(p,u);
            if (w > 0.0 && abs(x) > 0.031 && delta(h-1.453) > 0.029) {
                color = honey()*(0.17+0.81*noise2(vec2f(13.11*x,h*2.94)));
            }
            if (w > -0.051 && w < 0.027) { color *= 0.27; }
        }
        if (normal.z>0.5 || normal.x< -0.5) {
            // Set the sea-facing shutters into the plaster. The sill
            // follows the same floor height as the lane-side windows.
            var pane: f32 = p.x-offset+1.911;
            if (normal.x< -0.5) { pane = p.z-z; }
            var inner: f32 = abs(pane)-0.837;
            var local: vec2f = vec2f(inner,h-1.47);
            var edge: f32 = min(0.381-abs(inner),0.568-abs(local.y));
            if (edge> -0.082) {
                var paint: vec3f = wood(p,local);
                var slat: f32 = smoothstep(0.031,0.19,delta(local.y*13.4));
                color = paint*(0.33+0.67*slat);
                if (edge>0.018 && inner> -0.24 && abs(inner-0.072)>0.025 && abs(local.y)>0.023) {
                    color = honey()*(0.38+0.49*noise2(u*vec2f(11.7,3.94)));
                }
                color *= 0.43+0.57*smoothstep(-0.07,-0.031,edge);
            }
        }
        color *= 0.44+0.57*smoothstep(0.0,0.63,p.y-gradeAt(p.z));
    }
    if (face == 3.0) {
        var u: vec2f = wallUV(p,normal);
        var d: f32 = min(abs(abs(p.z-house)-0.592),abs(p.x-offset));
        color = lime(p,normal,u,sat(1.0-6.0*d),rd);
        var ivy: f32 = exp(-sq((p.z-2.81)*0.476));
        color *= 1.0-0.36*exp(-sq((p.z-1.889)*3.4))*sat(1.33-p.x);
        color *= 1.0-ivy*(0.21+0.58*fbm(p.xz*vec2f(9.1,6.7)));
        color *= 0.47+0.49*smoothstep(0.084,0.51,p.y-gradeAt(p.z));
    }
    if (face == 4.0) {
        color = blueDoor(p);
        var outer: f32 = max(abs(p.z-1.99)-0.383,abs(fract((p.y-0.581)/1.201+0.5)-0.5)*1.201-0.491);
        color *= 0.37+0.68*smoothstep(0.0,0.079,abs(outer+0.038));
        var relief: f32 = exp(-104.0*abs(outer+0.067))+exp(-168.0*abs(outer-0.021));
        color += vec3f(0.339,0.218,0.136)*relief*(0.41+0.97*noise2(p.zy*89.4));
        if (abs(normal.x) < 0.51) { color = wood(p,p.xy)*(0.47+0.96*sat(normal.y)); }
        if (p.x > -1.187) { color += vec3f(0.043,0.031,0.018)*smoothstep(0.41,0.766,noise2(p.zy*26.1)); }
    }
    if (face == 6.0) {
        var u: vec2f = wallUV(p,normal);
        var edge: f32 = max(1.0-smoothstep(0.0,0.061,abs(p.x-offset)),smoothstep(0.421,0.489,abs(p.z-house)));
        color = lime(p,normal,u,edge,rd)*(0.59+0.29*normal.y+0.19*edge);
        var potShade: vec2f = p.xz-vec2f(-0.934,3.017);
        color *= (1.0-0.843*exp(-8.51*dot(potShade,potShade)))*smoothstep(-0.16,0.15,p.y-gradeAt(p.z));
        if (normal.y<0.5) {
            var stone: f32 = delta(u.y*6.29+0.139*noise2(u*19.37));
            var end: f32 = delta(u.x*3.19+0.391*floor(6.29*u.y)+0.056*noise2(u*13.1));
            var gap: f32 = smoothstep(0.0,0.09,min(stone,end));
            color *= 0.21+0.64*gap;
        }
    }
    if (face == 7.0) { color = seawall(p,normal,rd); }
    if (face == 5.0) { color = handle(p,normal,rd); }
    return vec4f(color,hit.a);
}

fn lampHit(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    var hit: vec4f = bg;
    for (var k: i32 = 0; k < 6; k++) {
        var z: f32 = f32(k)*3.39+2.01;
        var lamp: vec3f = vec3f(-1.01-0.11*f32(k),gradeAt(z)+1.96,z);
        if (k == 0) { lamp = primary(); }
        var d: f32 = (lamp.z-eye.z)/rigDivide(rd.z);
        var proj: vec3f = eye+d*rd-lamp;
        // A ray parallel to the bracket plane can still strike the glass.
        var along: f32 = dot(lamp-eye,rd);
        var nearLamp: vec3f = eye+along*rd-lamp;
        var projected: bool = d>0.0 && d<=hit.a+0.94 && abs(proj.x)<=1.021 && abs(proj.y)<=1.073;
        var grazing: f32 = 1.0-smoothstep(0.21,0.70,abs(rd.z));
        if (!projected && (along< -0.78 || along>hit.a+0.78 || dot(nearLamp,nearLamp)>1.0)) { continue; }
        var size: f32 = 1.0;
        if (k > 0) { size = 0.76; }
        var q: vec3f = (eye-lamp)/size;
        var rt: vec3f = proj/size;
        var glowDistance: f32 = mix(length(rt.xy),length(nearLamp)/size,grazing);
        // Tapered glass housing, divided into panes by hammered brass ribs.
        var radius: f32 = 0.149+0.19*q.y;
        var a: f32 = dot(rd.xz,rd.xz)-sq(rd.y*0.19);
        var b: f32 = dot(rd.xz,q.xz)-radius*rd.y*0.19;
        var det: f32 = b*b-a*(dot(q.xz,q.xz)-radius*radius);
        if (det > 0.0 && a > 0.0001) {
            var t: f32 = (-b-sqrt(det))/a;
            var local: vec3f = q+rd*t;
            if (t>0.0 && t*size < hit.a && abs(local.y) < 0.176) {
                var normal: vec3f = normalize(vec3f(local.x,-0.014,local.z));
                var az: f32 = atan2(local.z,local.x)*1.27323954;
                var depth: f32 = glowDistance;
                var brass: vec3f = handle(lamp+local*size,normal,rd)*0.39;
                var pane: f32 = 0.61+0.39*noise2(vec2f(az*13.0,local.y*113.0));
                var bulb: vec3f = honey()*(0.78+0.036/(0.006+depth*depth))*pane;
                bulb += vec3f(5.14,4.27,1.96)*exp(-429.0*depth*depth);
                var frame: f32 = min(0.158-abs(local.y),delta(az)*0.102);
                hit = vec4f(mix(brass,bulb,smoothstep(0.006,0.011,frame)),t*size);
            }
        }
        var cap: vec4f = orb(q,rd,vec3f(0.0,0.183,0.0),vec3f(0.202,0.079,0.202));
        if (cap.a>0.0 && cap.a < 180.0 && cap.a*size < hit.a) {
            var col: vec3f = handle(eye+cap.a*size*rd,cap.xyz,rd);
            var spokes: f32 = sq(sin(8.0*atan2(cap.z,cap.x)));
            hit = vec4f(col*(0.13+0.56*spokes),cap.a*size);
        }
        for (var j: i32 = 0; j < 3; j++) {

            var height: f32 = -0.243;
            if (j == 1) { height = 0.263; }
            if (j == 2) { height = -0.18; }
            var r: f32 = 0.034+0.014*f32(j);
            if (j == 2) { r = 0.102; }
            var stud: vec4f = orb(q,rd,vec3f(0.0,height,0.0),vec3f(r,0.041,r));
            if (stud.a>0.0 && stud.a < 180.0 && stud.a*size < hit.a) {
                var metal: vec3f = handle(eye+rd*stud.a*size,stud.xyz,rd);
                hit = vec4f(metal*(0.39+0.32*sq(sin(13.0*stud.y))),stud.a*size);
            }
        }
        // The forged arm meets the wall even where the houses recede.
        var arm: f32 = 0.426;
        if (k>0) { arm = (lamp.x+1.233+0.151*f32(k)+0.19*hashCell(vec2i(vec2f(f32(k),67.0))))/size+0.023; }
        if (d>0.0 && d < hit.a && rt.x < 0.039 && rt.x> -arm) {
            var bar: f32 = max(abs(rt.y-0.361)-0.014,rt.x-0.011);
            var hook: f32 = max(abs(rt.x)-0.009,abs(rt.y-0.32)-0.09);
            var curl: f32 = abs(length(rt.xy-vec2f(-0.296,0.269))-0.051)-0.006;
            curl = min(curl,abs(length(rt.xy-vec2f(-0.323,0.424))-0.064)-0.008);
            var scroll: f32 = min(abs(length(rt.xy-vec2f(-0.271,0.251))-0.109),abs(length(rt.xy-vec2f(-0.126,0.41))-0.051))-0.008;
            var mount: f32 = max(abs(rt.x+0.381)-0.019,abs(rt.y-0.249)-0.219);
            if (k==0) {
                var bow: vec2f = rt.xy-vec2f(-0.193,0.269);
                var angle: f32 = atan2(bow.y,bow.x+0.000001);
                var roll: f32 = length(bow);
                var spiral: f32 = abs(roll-0.071-0.0098*angle)-0.0067;
                spiral = min(spiral,abs(roll-0.133-0.0098*angle)-0.0062);
                scroll = min(scroll,max(spiral,rt.y-0.361));
                scroll = min(scroll,max(abs(rt.x+0.397)-0.009,abs(rt.y-0.219)-0.298));
                var chain: f32 = abs(length(rt.xy-vec2f(-0.003,0.341))-0.034)-0.009;
                scroll = min(scroll,chain);
            }
            if (min(min(hook,bar),min(min(scroll,curl),mount)) < 0.0) {
                hit = vec4f(vec3f(0.021,0.011,0.004)*(0.49+sq(sin(209.0*rt.y))),d);
            }
        }
        if (grazing>0.0) {
            var rail: vec4f = box(q,rd,vec3f(-arm*0.5,0.361,0.0),vec3f(arm*0.5,0.014,0.012*grazing));
            var link: vec4f = box(q,rd,vec3f(0.0,0.321,0.0),vec3f(0.009,0.09,0.009*grazing));
            var metal: f32 = size*min(rail.a,link.a);
            if (metal<180.0*size && metal<hit.a) { hit = vec4f(0.029,0.016,0.006,metal); }
        }
        if (k==3 || k==4) {
            var anchor: vec4f = box(q,rd,vec3f(0.022-arm,0.097,0.0),vec3f(0.023,0.278,0.029));
            if (anchor.a<180.0 && anchor.a*size<hit.a) { hit = vec4f(0.029,0.016,0.006,anchor.a*size); }
        }
        if (!projected && (grazing<=0.0 || along<=0.0)) { continue; }
        var glare: f32 = exp(-6.8*glowDistance);
        var plane: f32 = mix(d,along,grazing);
        var fade: f32 = smoothstep(plane-0.39,plane+0.004,hit.a);
        hit = vec4f(hit.rgb+honey()*0.36*glare*fade,hit.a);
    }
    return hit;
}

// Barycentric thread coordinates stay on the cloth as the hem crosses itself.
fn sew(eye: vec3f, rd: vec3f, a: vec3f, b: vec3f, c: vec3f, limit: f32) -> vec4f {
    var ab: vec3f = b-a;
    var ac: vec3f = c-a;
    var p: vec3f = cross(rd,ac);
    var d: f32 = dot(ab,p);
    if (abs(d) < 0.00000001) { return vec4f(0.0,0.0,0.0,limit); }
    var o: vec3f = eye-a;
    var q: vec3f = cross(o,ab);
    var u: f32 = dot(o,p)/d;
    var v: f32 = dot(rd,q)/d;
    var t: f32 = dot(ac,q)/d;
    if (min(u,v) < -0.000001 || u+v > 1.000001 || t < 0.0 || t >= limit) {
        return vec4f(0.0,0.0,0.0,limit);
    }
    return vec4f(u,v,sign(d),t);
}

fn threadNormal(ij: vec2i, sheet: i32) -> vec3f {
    var start: i32 = sheet*25;
    var x: vec3f = textureLoad(loomTex,vec2i(min(48,ij.x+1),ij.y),0).xyz-textureLoad(loomTex,vec2i(max(0,ij.x-1),ij.y),0).xyz;
    var y: vec3f = textureLoad(loomTex,vec2i(ij.x,min(start+24,ij.y+1)),0).xyz-textureLoad(loomTex,vec2i(ij.x,max(start,ij.y-1)),0).xyz;
    return normalize(cross(x,y));
}

fn linen(eye: vec3f, rd: vec3f, behind: vec4f, t: f32) -> vec4f {
    var localDir: vec3f = rigFrame(rd);
    var slope: vec2f = localDir.xy/rigDivide(localDir.z);
    var tile: vec2i = clamp(vec2i(floor(slope*32.0))+vec2i(40,20),vec2i(0),vec2i(79,63));
    var limit: f32 = behind.a;
    var uv: vec2f = vec2f(0.0);
    var fabricID: i32 = -1;
    var groups: u32 = u32(textureLoad(coverTex,tile,0).y);
    for (var g: i32 = 0; g < 3; g++) {
        if (groups == 0u) { break; }
        var occupied: u32 = groups & 1u;
        groups = groups >> 1u;
        if (occupied == 0u) { continue; }
        var bins: vec4f = textureLoad(binsTex,tile+vec2i(g*80,0),0);
        for (var c: i32 = 0; c < 4; c++) {
            var bits: u32 = u32(bins[c]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var on: u32 = bits & 1u;
                bits = bits >> 1u;
                if (on == 0u) { continue; }
                var block: i32 = g*96+c*24+j;
                var y: i32 = block/12;
                var x: i32 = block-12*y;
                var sheet: i32 = y/6;
                var ext: vec4f = textureLoad(extentTex,vec2i(x,y),0);
                if (slope.x < ext.x || slope.x > ext.z || slope.y < ext.y || slope.y > ext.w) { continue; }
                for (var row: i32 = 0; row < 4; row++) {
                    var h: i32 = 4*(y-6*sheet)+row;
                    var index: vec2i = vec2i(4*x,h+25*sheet);
                    var a: vec3f = textureLoad(loomTex,index,0).xyz;
                    var b: vec3f = textureLoad(loomTex,index+vec2i(0,1),0).xyz;
                    for (var col: i32 = 0; col < 4; col++) {
                        index += vec2i(1,0);
                        var p: vec3f = textureLoad(loomTex,index,0).xyz;
                        var q: vec3f = textureLoad(loomTex,index+vec2i(0,1),0).xyz;
                        var aHit: vec4f = sew(eye,rd,a,p,b,limit);
                        var bHit: vec4f = sew(eye,rd,q,b,p,aHit.a);
                        if (bHit.a < limit || aHit.a < limit) {
                            var w: vec2f = aHit.xy;
                            if (bHit.a < aHit.a) { w = vec2f(1.0)-bHit.xy; }
                            uv = vec2f(f32(4*x+col),f32(h))+w;
                            limit = min(aHit.a,bHit.a);
                            fabricID = sheet;
                        }
                        a = p;
                        b = q;
                    }
                }
            }
        }
    }
    if (fabricID < 0) { return behind; }
    var ij: vec2i = min(vec2i(47,23),vec2i(uv));
    ij.y += 25*fabricID;
    var f: vec2f = fract(uv);
    var nx: vec3f = mix(threadNormal(ij,fabricID),threadNormal(ij+vec2i(1,0),fabricID),f.x);
    var ny: vec3f = mix(threadNormal(ij+vec2i(0,1),fabricID),threadNormal(ij+vec2i(1,1),fabricID),f.x);
    var n: vec3f = normalize(mix(nx,ny,f.y));
    var st: vec2f = uv/vec2f(48.0,24.0);
    var p: vec3f = eye+rd*limit;
    var spot: f32 = noise2(st*vec2f(224.0,127.0));
    var weave: f32 = noise2(st*vec2f(431.0,21.0))*0.61+0.39*noise2(st*vec2f(16.0,391.0));
    var crinkle: f32 = fbm(st*vec2f(27.0,9.31)+vec2f(0.31*weave));
    var front: f32 = abs(dot(rd,n));
    var sun: f32 = sat(dot(n,normalize(vec3f(0.87,0.21,-0.44)))+0.36);
    var rim: f32 = sq(1.0-front);
    var cloth: vec3f = vec3f(0.613,0.47,0.611)*(0.61+0.38*sun);
    cloth += vec3f(0.976,0.5,0.251)*sq(sun)*(0.46+0.61*uniforms.twilight);
    var trim: f32 = abs(st.y-0.723);
    if (fabricID == 0) {
        cloth = vec3f(0.018,0.041,0.183)*(0.31+0.79*sun);
        if (trim < 0.012 || abs(trim-0.024) < 0.005 || abs(trim-0.037) < 0.0029) {
            cloth += vec3f(0.39,0.263,0.191)*(0.39+0.81*sun);
        }
    }
    var warpEnd: f32 = st.x*32.0+0.21*sin(13.0*st.y+st.x*41.0+2.0*t);
    var knots: f32 = delta(warpEnd);
    var tuft: f32 = noise2(vec2f(st.x*299.0,2.0));
    var fringe: f32 = 0.921+0.046*tuft;
    if (fabricID==0) { fringe = 0.886+0.029*tuft+0.084*(1.0-smoothstep(0.019,0.147,knots)); }
    else { fringe += 0.033*sq(sin(st.x*211.0)); }
    var seam: f32 = min(abs(0.979-st.y),min(st.x,1.0-st.x));
    var edge: f32 = 1.0-smoothstep(0.0,0.009,seam);
    var thin: f32 = sat(0.26*spot+0.244*weave-0.039)*front;
    if (fabricID>0) { thin += (0.119+0.117*spot)*front; }
    cloth *= (0.29+0.63*crinkle+0.42*weave+0.314*spot)*(1.0-0.36*edge);
    cloth += vec3f(0.23,0.081,0.04)*rim*(0.193+0.71*sun);
    cloth += castLight(p)*0.031;
    var hem: f32 = abs(st.y-0.891);
    cloth *= 0.78+0.401*spot;
    cloth += vec3f(0.161,0.092,0.074)*(1.0-smoothstep(0.001,0.009,hem));
    cloth *= 0.69+0.649*weave;
    var gauze: f32 = sq(sin(91.0*st.x+1.34*crinkle));
    cloth += cloth*(0.279*gauze-0.131);
    cloth += vec3f(0.211,0.117,0.081)*sq(1.0-front)*smoothstep(0.51,0.711,crinkle);
    var opacity: f32 = (1.0-thin)*(1.0-smoothstep(fringe,fringe+0.016,st.y));
    if (opacity<0.004) { return behind; }
    return vec4f(mix(behind.rgb,cloth,opacity),limit);
}
fn hang(x: f32) -> f32 {
    return 3.071-0.22*sin(0.81*(x+1.19));
}

fn ropes(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    var hit: vec4f = bg;
    var d: f32 = (2.811+0.483*(eye.x+1.19)-eye.z)/rigDivide(rd.z-0.483*rd.x);
    var p: vec3f = eye+d*rd;
    var h: f32 = hang(p.x);
    var key: f32 = delta((p.x+0.83)/1.211);
    // The pole sits in an iron socket on a timber corbel set into
    // the seaward face of the steps. Its diagonal strut carries the load.
    var mast: vec4f = box(eye,rd,vec3f(2.921,0.293,4.797),vec3f(0.031,2.934,0.031));
    if (mast.a < hit.a) { hit = vec4f(vec3f(0.083,0.039,0.019),mast.a); }
    if (eye.y< -2.40 || rd.y<0.0) {
        var seat: vec4f = box(eye,rd,vec3f(2.22,-2.704,4.797),vec3f(0.83,0.091,0.112));
        var foot: vec3f = eye-vec3f(2.188,-3.259,4.797);
        var axis: vec3f = vec3f(0.787,0.617,0.0);
        var up: vec3f = vec3f(-axis.y,axis.x,0.0);
        var origin: vec3f = vec3f(dot(foot,axis),dot(foot,up),foot.z);
        var along: vec3f = vec3f(dot(rd,axis),dot(rd,up),rd.z);
        var brace: vec4f = box(origin,along,vec3f(0.0),vec3f(0.875,0.067,0.083));
        if (brace.a<seat.a) { seat = vec4f(brace.x*axis+brace.y*up+vec3f(0.0,0.0,brace.z),brace.a); }
        if (seat.a<hit.a) {
            var point: vec3f = eye+rd*seat.a;
            var fibre: f32 = noise2(vec2f(point.x*4.17,(point.y+point.z)*37.0));
            hit = vec4f(vec3f(0.146,0.071,0.038)*(0.56+0.39*seat.y+0.51*fibre),seat.a);
        }
        var shoe: vec4f = box(eye,rd,vec3f(2.921,-2.556,4.797),vec3f(0.063,0.092,0.063));
        if (shoe.a<hit.a) { hit = vec4f(vec3f(0.031,0.026,0.029)*(0.91+0.37*shoe.y),shoe.a); }
    }
    if (d > 0.0 && d < hit.a+0.027 && p.x > -1.38 && p.x < 2.931) {
        var strand: f32 = p.y-h;
        if (abs(strand) < 0.009) {
            hit = vec4f(vec3f(0.33,0.131,0.059)*(0.61+0.43*sin(151.0*p.x)+0.19*strand*97.0),d);
        }
        if (d>0.022 && key < 0.014 && p.x < 2.876 && abs(strand) < 0.094) {
            hit = vec4f(vec3f(0.239,0.078,0.013)*(0.39+0.81*step(0.002,key)),d-0.022);
        }
    }
    // At grazing incidence the line still has a round cross section.
    var side: f32 = 1.0-smoothstep(0.04,0.43,abs(rd.z-0.483*rd.x));
    if (side>0.0) {
        var a: vec3f = vec3f(-1.29,hang(-1.29),2.7627);
        for (var i: i32 = 1; i<=12; i++) {
            var x: f32 = -1.29+4.211*f32(i)/12.0;
            var b: vec3f = vec3f(x,hang(x),2.811+0.483*(x+1.19));
            var strand: vec3f = line(eye,rd,a,b);
            if (strand.z>0.0 && strand.z<hit.a && strand.x<0.008*side) {
                hit = vec4f(0.213,0.093,0.046,strand.z);
            }
            a = b;
        }
        for (var i: i32 = 0; i<4; i++) {
            var x: f32 = -0.83+1.211*f32(i);
            var pin: vec3f = vec3f(x,hang(x),2.811+0.483*(x+1.19));
            var peg: vec4f = box(eye,rd,pin,vec3f(0.015,0.094,0.016*side));
            if (peg.a<hit.a) { hit = vec4f(0.214,0.067,0.019,peg.a); }
        }
    }
    return hit;
}

fn foliage(eye: vec3f, rd: vec3f, bg: vec4f, t: f32) -> vec4f {
    var hit: vec4f = bg;
    var localDir: vec3f = rigFrame(rd);
    var slope: vec2f = localDir.xy/rigDivide(localDir.z);
    var tile: vec2i = clamp(vec2i(floor(slope*32.0))+vec2i(40,20),vec2i(0),vec2i(79,63));
    var normal: vec3f = vec3f(0.0);
    var kind: f32 = -1.0;
    var shade: f32 = 0.0;
    var ring: f32 = 0.0;
    var seed: f32 = 0.0;
    var vein: f32 = 0.0;
    var groups: u32 = u32(textureLoad(coverTex,tile,0).x);
    for (var g: i32 = 0; g < 16; g++) {
        if (groups == 0u) { break; }
        var occupied: u32 = groups & 1u;
        groups = groups >> 1u;
        if (occupied == 0u) { continue; }
        var bins: vec4f = textureLoad(sprigTex,tile+vec2i(g*80,0),0);
        for (var c: i32 = 0; c < 4; c++) {
            var bits: u32 = u32(bins[c]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var on: u32 = bits & 1u;
                bits = bits >> 1u;
                if (on == 0u) { continue; }
                var i: i32 = g*96+c*24+j;
                var extent: vec4f = textureLoad(shootTex,vec2i(2,i),0);
                if (slope.x < extent.x || slope.x > extent.z || slope.y < extent.y || slope.y > extent.w) { continue; }
                var a: vec4f = textureLoad(shootTex,vec2i(0,i),0);
                var b: vec4f = textureLoad(shootTex,vec2i(1,i),0);
                var axis: vec3f = normalize(b.xyz-a.xyz);
                var center: vec3f = b.xyz;
                var radius: f32 = a.w;
                if (b.w < 0.5) {
                    var foot: vec3f = line(eye,rd,a.xyz,b.xyz);
                    if (foot.x > radius || foot.z-radius*2.0-length(b.xyz-a.xyz) >= hit.a) { continue; }
                    // Solve the cylindrical body first, then the nearer spherical end if needed.
                    var start: vec3f = eye-a.xyz;
                    var vSide: vec3f = rd-axis*dot(rd,axis);
                    var oSide: vec3f = start-axis*dot(start,axis);
                    var den: f32 = max(0.0000001,dot(vSide,vSide));
                    var mid: f32 = -dot(oSide,vSide)/den;
                    var nearSide: vec3f = oSide+mid*vSide;
                    var d: f32 = mid-sqrt(max(0.0,(radius*radius-dot(nearSide,nearSide))/den));
                    var along: f32 = dot(start+d*rd,axis);
                    var len: f32 = length(b.xyz-a.xyz);
                    foot.y = sat(along/len);
                    if (along < 0.0 || along > len) {
                        var end: vec3f = mix(a.xyz,b.xyz,foot.y)-eye;
                        var span: f32 = dot(end,rd);
                        var offset: vec3f = end-rd*span;
                        var edge: f32 = radius*radius-dot(offset,offset);
                        if (edge < 0.0) { continue; }
                        d = span-sqrt(edge);
                    }
                    if (d<=0.0 || d >= hit.a) { continue; }
                    var n: vec3f = normalize(eye+rd*d-mix(a.xyz,b.xyz,foot.y));
                    hit = vec4f(vec3f(0.0),d);
                    normal = n;
                    kind = 0.0;
                    continue;
                }
                var stem: vec3f = line(eye,rd,a.xyz,b.xyz);
                if (stem.z>0.0 && stem.z < hit.a && stem.x < 0.0041+0.00039*stem.z) {
                    hit = vec4f(vec3f(0.0),stem.z);
                    normal = normalize(eye+rd*stem.z-mix(a.xyz,b.xyz,stem.y)+vec3f(0.000001));
                    kind = 0.0;
                }
                var d: f32 = dot(center-eye,rd);
                var q: vec3f = eye+rd*d-center;
                if (dot(q,q) > radius*radius || d-radius > hit.a) { continue; }
                var left: vec3f = normalize(cross(axis,vec3f(0.0,1.0,0.0)));
                var up: vec3f = cross(axis,left);
                var u: vec3f = vec3f(dot(q,left),dot(q,up),dot(q,axis));
                var v: vec3f = vec3f(dot(rd,left),dot(rd,up),dot(rd,axis));
                var size: vec3f = vec3f(0.651,0.201,1.0)*radius;
                if (b.w > 1.5) { size = vec3f(0.97,1.0,0.379)*radius; }
                var ray: vec3f = v/size;
                var p: vec3f = u/size;
                var h: f32 = -dot(p,ray)/dot(ray,ray);
                var offset: vec3f = p+ray*h;
                var det: f32 = 1.0-dot(offset,offset);
                if (det < 0.0) { continue; }
                // Carve bracts radially from the closest approach, retaining the solid core.
                var face: f32 = hashCell(vec2i(vec2f(f32(i),46.0)));
                var lobe: f32 = 0.0;
                var span: f32 = 1.0;
                if (b.w > 1.5) {
                    var param: f32 = atan2(offset.y,offset.x+0.000001)+face*6.28318531;
                    lobe = sin(3.0*param);
                    span = 0.778+0.181*lobe+0.041*sin(13.0*param);
                    det = span*span-dot(offset,offset);
                    if (det < 0.0) { continue; }
                }
                var deltaT: f32 = h-sqrt(det/dot(ray,ray));
                d += deltaT;
                if (d<=0.0 || d >= hit.a) { continue; }
                var n: vec3f = (p+ray*deltaT)/span;
                var rr: f32 = length(n.xy);
                var bent: vec3f = normalize(n/size);
                normal = left*bent.x+up*bent.y+axis*bent.z;
                if (b.w < 1.5) { normal = normalize(normal+0.39*left*sin(n.z*23.0+abs(n.x)*7.0)); }
                if (b.w>1.5) {
                    normal = normalize(normal+left*(0.53*lobe-0.17*sin(11.81*n.y))+up*(0.37*sin(13.1*n.x)+0.24*n.y));
                }
                kind = b.w;
                shade = lobe;
                seed = face;
                ring = rr;
                vein = abs(n.x);
                hit = vec4f(vec3f(0.0),d);
            }
        }
    }
    if (kind < 0.0) { return bg; }
    var p: vec3f = eye+hit.a*rd;
    var key: vec3f = normalize(vec3f(-0.81,0.73,0.49));
    var wrap: f32 = sat(0.28+0.83*dot(normal,key));
    var rim: f32 = sq(1.0-sat(-dot(normal,rd)));
    var bounce: vec3f = castLight(p);
    var col: vec3f = vec3f(0.0);
    if (kind == 0.0) {
        var uv: vec2f = vec2f((p.x-0.53*p.y)*124.0+p.z*37.0,16.0*p.y+p.z*12.0);
        uv += vec2f(2.83*noise2(uv*0.097),1.23*noise2(uv*0.24));
        var grain: f32 = fbm(uv+vec2f(2.41*noise2(uv*0.26)));
        var furrow: f32 = pow(sat(1.0-abs(grain-0.48)*2.0),4.0);
        col = mix(vec3f(0.067,0.031,0.023),vec3f(0.48,0.249,0.117),sq(grain));
        col *= (0.27+1.88*wrap+1.46*rim)*(0.161+1.01*furrow+0.34*noise2(uv*2.731));
        var fissure: f32 = 1.0-smoothstep(0.009,0.091,abs(grain+0.161*noise2(uv*4.63)-0.513));
        var ridge: f32 = 1.0-smoothstep(0.0,0.039,abs(grain-0.391));
        col *= 1.0-0.861*fissure;
        col += vec3f(0.398,0.241,0.156)*(0.16+0.31*wrap)*ridge;
        col += vec3f(0.39,0.176,0.039)*sq(rim)*wrap;
    } else if (kind < 1.5) {
        col = vec3f(0.051,0.119,0.034)*(0.23+0.99*wrap+0.41*rim)*(0.31+seed);
        col += vec3f(0.17,0.113,0.019)*wrap*(0.31*exp(-57.0*vein)+sq(rim));
    } else {
        var core: f32 = 1.0-smoothstep(0.059,0.189,ring);
        var fleck: f32 = noise2(vec2f(shade*7.1,ring*21.0));
        var bract: vec3f = mix(vec3f(0.32,0.001,0.071),vec3f(0.981,0.003,0.207),seed);
        if (kind > 2.5) { bract = vec3f(1.13,0.059,0.026)*(0.64+0.64*seed); }
        col = bract*(0.29+0.99*wrap+0.38*rim)*(0.46+0.27*shade+0.57*fleck);
        var seam: f32 = 1.0-smoothstep(0.013,0.102,abs(shade+0.23*fleck));
        col *= (0.71+0.51*sq(fleck)+0.29*rim)*(1.0-0.36*seam*ring);
        col += vec3f(0.393,0.036,0.096)*sq(rim)*(0.29+0.73*fleck);
        col += vec3f(1.93,1.197,0.41)*core*seed;
    }
    var shadow: f32 = 0.219+0.781*smoothstep(-0.011,0.28,p.y);
    return vec4f((col+col*bounce*0.81)*shadow,hit.a);
}

fn urn(eye: vec3f, rd: vec3f, bg: vec4f) -> vec4f {
    var hit: vec4f = bg;
    var pot: vec3f = vec3f(-0.934,0.457,3.017);
    var q: vec3f = eye-pot;
    var belly: vec4f = orb(q,rd,vec3f(0.0),vec3f(0.273,0.396,0.271));
    // Truncate the belly under a thrown clay lip with a recessed bed of soil.
    if (belly.a<=0.0 || q.y+rd.y*belly.a > 0.261) { belly.a = 180.0; }
    var neck: vec4f = vec4f(0.0,0.0,0.0,180.0);
    var den: f32 = max(0.000001,dot(rd.xz,rd.xz));
    var mid: f32 = -dot(rd.xz,q.xz)/den;
    var closest: vec2f = q.xz+rd.xz*mid;
    for (var j: i32 = 0; j < 2; j++) {
        var signSide: f32 = 1.0-2.0*f32(j);
        var radius: f32 = 0.222+0.026*signSide;
        var disc: f32 = radius*radius-dot(closest,closest);
        if (disc <= 0.0) { continue; }
        var d: f32 = mid-signSide*sqrt(disc/den);
        var loc: vec3f = q+rd*d;
        if (d > 0.0 && d < neck.a && loc.y >= 0.246 && loc.y <= 0.329) {
            var n: vec2f = normalize(loc.xz)*signSide;
            var bevel: f32 = 0.69*smoothstep(0.313,0.329,loc.y)-0.46*(1.0-smoothstep(0.246,0.257,loc.y));
            neck = vec4f(normalize(vec3f(n.x,bevel,n.y)),d);
        }
    }
    if (rd.y < -0.00001) {
        var rim: f32 = (0.329-q.y)/rd.y;
        var r: f32 = length(q.xz+rd.xz*rim);
        if (r <= 0.248 && r >= 0.196 && rim > 0.0 && rim < neck.a) { neck = vec4f(0.0,1.0,0.0,rim); }
        var depth: f32 = (0.296-q.y)/rd.y;
        var at: vec2f = q.xz+rd.xz*depth;
        if (length(at) <= 0.196 && depth > 0.0 && depth < hit.a) {
            var soil: vec3f = vec3f(0.061,0.026,0.019)*(0.24+sq(noise2(at*127.0)));
            hit = vec4f(soil,depth);
        }
    }
    var foot: vec4f = orb(q,rd,vec3f(0.0,-0.281,0.0),vec3f(0.22,0.061,0.22));
    if (neck.a < belly.a) { belly = neck; }
    if (foot.a>0.0 && foot.a < belly.a) { belly = foot; }
    if (belly.a < hit.a) {
        var p: vec3f = eye+rd*belly.a;
        var uv: vec2f = vec2f(atan2(p.z-pot.z,p.x-pot.x)*0.63661977,p.y);
        if (belly.y > 0.99) { uv = p.xz; }
        var salts: f32 = fbm(uv*vec2f(9.0,47.0));
        var chip: f32 = smoothstep(0.565,0.659,salts+0.111*(fbm(uv*5.11)-0.419));
        var grain: f32 = noise2(p.xy*246.0);
        var ring: f32 = 0.71+0.23*sq(sin(407.0*p.y+3.67*salts));
        var lit: f32 = 0.41+1.12*sat(belly.x*0.61+0.49*belly.y-0.77*belly.z);
        if (dot((p-pot).xz,belly.xz) < 0.0) { lit *= 0.29; }
        var clay: vec3f = mix(vec3f(0.418,0.101,0.033),vec3f(0.781,0.617,0.531),chip);
        var color: vec3f = clay*(vec3f(lit)+castLight(p))*ring*(0.47+0.661*grain);
        color += vec3f(0.053,0.042,0.071)*sat(-belly.z);
        hit = vec4f(color,belly.a);
    }
    return hit;
}

// A second small line between the houses halfway down the flight.
fn backyard(eye: vec3f, rd: vec3f, bg: vec4f, t: f32) -> vec4f {
    var hit: vec4f = bg;
    var d: f32 = (8.32-eye.z)/rigDivide(rd.z);
    var p: vec3f = eye+d*rd;
    var post: vec4f = box(eye,rd,vec3f(-0.501,-0.224,8.32),vec3f(0.017,1.32,0.022));
    if (post.a < hit.a) { hit = vec4f(vec3f(0.073,0.046,0.021)*(0.71+0.31*post.z),post.a); }
    if (d<=0.0 || p.x < -1.96 || p.x > -0.491 || p.y < -0.41 || p.y > 2.14 || d > hit.a+0.31) { return hit; }
    var height: f32 = 0.817+0.241*sq(p.x+1.21);
    if (d < hit.a && abs(p.y-height) < 0.014) { hit = vec4f(vec3f(0.053,0.026,0.014),d); }
    var v: f32 = height-p.y;
    var u: f32 = (p.x+1.644-v*(0.19+0.096*uniforms.wind*sin(t*2.0+v*7.1)))/0.304;
    var k: f32 = floor(u);
    if (k < 0.0 || k > 2.0) { return hit; }
    u = fract(u);
    var fold: f32 = 12.7*u+t*2.0+4.76*v+1.41*sin(t+4.1*v+k);
    var h: f32 = 0.631+0.154*k+0.06*sin(fold);
    if (v > 0.0 && v < h && u > 0.046 && u < 0.954 && d < hit.a) {
        var linen: vec3f = vec3f(0.449,0.357,0.471)*(0.71+0.29*sin(fold));
        if (k == 2.0 && abs(abs(v/h-0.69)-0.033) < 0.019) { linen *= vec3f(0.027,0.071,0.231); }
        hit = vec4f(linen+0.23*castLight(p),d);
    }
    return hit;
}

// Uphill continuation of the hilltop lane for z < -1.6.
// Keep the rear structures outside the original view.

fn rearCenterX(z: f32) -> f32 { return -0.041*z; }

fn rearGrade(z: f32) -> f32 {
    if (z >= -2.25) { return 0.0; }
    if (z <= -11.35) { return 1.974; }
    return 0.141*clamp(floor((-2.25-z)/0.65)+1.0,0.0,14.0);
}

fn rearWallUV(p: vec3f, n: vec3f) -> vec2f {
    if (abs(n.y) > 0.5) { return p.xz; }
    if (abs(n.z) > 0.5) { return p.xy; }
    return p.zy;
}

fn rearLampPos(k: i32) -> vec3f {
    if (k == 0) { return vec3f(-0.98,2.24,-3.85); }
    if (k == 1) { return vec3f(-0.74,3.16,-8.65); }
    if (k == 2) { return vec3f(rearCenterX(-13.45),4.34,-13.45); }
    return vec3f(rearCenterX(-15.55)-0.68,3.96,-15.55);
}

fn rearLampLight(p: vec3f, n: vec3f) -> vec3f {
    var acc: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 4; k++) {
        let lp: vec3f = rearLampPos(k);
        let d: vec3f = lp-p;
        let r2: f32 = dot(d,d);
        let att: f32 = 0.42/(0.09+r2);
        let dir: vec3f = d/sqrt(max(0.0001,r2));
        let facing: f32 = 0.16+1.65*sat(dot(n,dir));
        acc += honey()*att*facing;
    }
    return acc;
}

fn rearBasalt(p: vec3f, n: vec3f) -> vec3f {
    var u: vec2f = vec2f(p.x+0.71*p.z,p.y+0.13*p.x);
    if (abs(n.y) > 0.5) { u = p.xz; }
    let fault: f32 = fbm(u*vec2f(2.7,1.3)+vec2f(noise2(u*7.4)));
    let strata: f32 = noise2(vec2f(u.x*1.9,p.y*4.3+fault*1.4));
    var rock: vec3f = mix(vec3f(0.067,0.041,0.097),vec3f(0.193,0.147,0.219),fault*0.75+0.25*strata);
    rock *= 0.39+0.81*noise2(u*6.41)+0.48*sat(n.y)+0.16*sat(-n.z);
    rock += vec3f(0.106,0.102,0.171)*(1.0-smoothstep(0.0,0.31,p.y+6.13));
    rock += rearLampLight(p,n)*vec3f(0.12,0.09,0.08);
    return rock;
}

fn rearWindow(p: vec3f, u: vec2f, lx: f32, ly: f32, wHalf: f32, hHalf: f32, base: vec3f) -> vec3f {
    let w: f32 = min(wHalf-abs(lx),hHalf-abs(ly));
    if (w <= -0.105) { return base; }
    var col: vec3f = wood(p,u);
    if (w > 0.0 && abs(lx) > 0.028 && abs(ly) > 0.028) {
        col = honey()*(0.24+0.78*noise2(vec2f(12.3*lx+p.z*1.7,ly*3.4+p.x*1.1)));
    }
    if (w > -0.048 && w < 0.025) { col *= 0.27; }
    return col;
}

fn rearWalk(p: vec3f, rd: vec3f, t: f32, lip: f32, zFront: f32, zBack: f32, isStep: f32) -> vec3f {
    let xc: f32 = rearCenterX(p.z);
    var pWalk: vec3f = vec3f(p.x-(xc-0.0656),0.0,p.z);
    if (isStep < 0.5) { pWalk = vec3f(p.x,0.0,p.z); }
    var col: vec3f = walk(pWalk,rd,t,lip);
    if (isStep > 0.5) {
        let q: vec2f = p.xz*vec2f(2.513,3.96);
        let grain: f32 = noise2(q*69.0);
        let edge: f32 = zFront-p.z+0.045*(grain-0.5);
        let worn: f32 = 1.0-smoothstep(0.022,0.105,edge);
        let backGap: f32 = p.z-zBack;
        col += (0.24*grain+0.09)*worn*vec3f(0.921,0.724,0.639);
        col *= 0.58+0.42*smoothstep(0.0,0.095,edge);
        col *= 0.34+0.66*smoothstep(0.0,0.22,backGap);
    }
    let lampBlend: f32 = smoothstep(1.6,2.25,-p.z);
    col += rearLampLight(p,vec3f(0.0,1.0,0.0))*vec3f(0.46,0.31,0.21)*lampBlend;
    return col;
}

fn rearLane(eye: vec3f, rd: vec3f, t: f32, behind: vec4f) -> vec4f {
    if (!rigChanged()) { return behind; }
    if (eye.z > -1.598 && rd.z >= 0.0) { return behind; }
    if (eye.z > -1.598 && (-1.598-eye.z)/rd.z >= behind.a) { return behind; }

    var hit: vec4f = behind;
    var normal: vec3f = vec3f(0.0);
    var kind: i32 = 0;
    var aux: vec4f = vec4f(0.0);

    // The landing continues the level stretch behind the cottage.
    let entry: vec4f = box(eye,rd,vec3f(0.0656,-0.14,-1.925),vec3f(1.793,0.14,0.325));
    if (entry.a < hit.a) {
        hit = vec4f(vec3f(0.0),entry.a);
        normal = entry.xyz;
        kind = 1;
        aux = vec4f(-1.6,-2.25,0.0,0.0);
    }

    // Each stair overlaps the riser below it.
    for (var i: i32 = 0; i < 14; i++) {
        let fi: f32 = f32(i);
        let top: f32 = 0.141*(fi+1.0);
        let zFront: f32 = -2.25-0.65*fi+0.024*sin(2.41*fi);
        let zBack: f32 = -2.25-0.65*(fi+1.0)-0.06;
        let zMid: f32 = 0.5*(zFront+zBack);
        let dz: f32 = 0.5*(zFront-zBack);
        let xc: f32 = rearCenterX(zMid);
        let stepBox: vec4f = box(eye,rd,vec3f(xc-0.06,top-0.225,zMid),vec3f(1.38,0.225,dz));
        if (stepBox.a < hit.a) {
            hit = vec4f(vec3f(0.0),stepBox.a);
            normal = stepBox.xyz;
            kind = 2;
            aux = vec4f(zFront,zBack,top,fi);
        }
    }

    // Belvedere terrace and courtyard floor.
    let topXC: f32 = rearCenterX(-14.0);
    let terrace: vec4f = box(eye,rd,vec3f(topXC-0.28,1.974-0.18,-14.08),vec3f(2.34,0.18,2.75));
    if (terrace.a < hit.a) {
        hit = vec4f(vec3f(0.0),terrace.a);
        normal = terrace.xyz;
        kind = 3;
        aux = vec4f(-11.33,-16.83,1.974,0.0);
    }

    // Round the inner edge of the sea parapet.
    for (var i: i32 = 0; i < 10; i++) {
        let fi: f32 = f32(i);
        let zc: f32 = -2.175-1.15*fi;
        var dz: f32 = 0.578;
        if (i == 0) { dz = 0.575; }
        let xc: f32 = rearCenterX(zc);
        let baseY: f32 = rearGrade(zc);
        let widen: f32 = 0.56*smoothstep(10.6,12.6,-zc);
        let xInner: f32 = xc+1.12+0.065*sin(0.67*zc)+widen;
        let top: f32 = baseY+0.72+0.075*sin(1.91*zc)+0.065*cos(1.13*zc);
        let halfH: f32 = 0.5*(top-(baseY-1.65));
        let midY: f32 = 0.5*(top+(baseY-1.65));
        var wall: vec4f = box(eye,rd,vec3f(xInner+0.24,midY,zc),vec3f(0.24,halfH,dz));
        if (wall.a < hit.a) {
            let lip: f32 = 0.049+0.012*sin(2.9*zc);
            let pivot: vec2f = vec2f(xInner+lip,top-lip);
            let inter: vec3f = eye+rd*wall.a;
            let u: vec2f = inter.xy-pivot;
            var ok: bool = true;
            if (u.x < 0.0 && u.y > 0.0 && dot(u,u) > lip*lip) {
                let gain: f32 = dot(rd.xy,rd.xy);
                let proj: f32 = dot(rd.xy,u);
                let disc: f32 = proj*proj-gain*(dot(u,u)-lip*lip);
                if (proj >= 0.0 || disc < 0.0 || gain < 0.0000001) { ok = false; }
                else {
                    let ahead: f32 = (-proj-sqrt(disc))/gain;
                    if (abs(inter.z+ahead*rd.z-zc) > dz) { ok = false; }
                    else { wall = vec4f(normalize(u+rd.xy*ahead),0.0,wall.a+ahead); }
                }
            }
            if (ok && wall.a < hit.a) {
                hit = vec4f(vec3f(0.0),wall.a);
                normal = wall.xyz;
                kind = 4;
                aux = vec4f(zc,xInner,baseY,dz);
            }
        }
    }

    // The uphill cottages follow the grade of the lane.
    for (var i: i32 = 0; i < 4; i++) {
        let fi: f32 = f32(i);
        let z0: f32 = -1.6-2.875*fi;
        let z1: f32 = z0-2.875;
        let zc: f32 = 0.5*(z0+z1);
        var dz: f32 = 1.439;
        if (i == 0) { dz = 1.4375; }
        var xFace: f32 = rearCenterX(zc)-1.31-0.06*sin(1.7*fi);
        if (i == 0) { xFace = -1.289; }
        let baseY: f32 = rearGrade(zc);
        let top: f32 = 4.46+0.68*fi+0.18*sin(2.1*fi);
        let halfH: f32 = 0.5*(top+6.3);
        let midY: f32 = 0.5*(top-6.3);
        let hBox: vec4f = box(eye,rd,vec3f(xFace-2.05,midY,zc),vec3f(2.05,halfH,dz));
        if (hBox.a < hit.a) {
            hit = vec4f(vec3f(0.0),hBox.a);
            normal = hBox.xyz;
            kind = 5;
            aux = vec4f(zc,baseY,top,fi);
        }
    }

    // Small stepped stone stoops along the uphill house bases.
    for (var i: i32 = 0; i < 3; i++) {
        let fi: f32 = f32(i);
        let zc: f32 = -3.35-3.45*fi;
        let baseY: f32 = rearGrade(zc);
        let xEdge: f32 = rearCenterX(zc)-0.94;
        let stoop: vec4f = box(eye,rd,vec3f(xEdge-0.46,baseY-0.28,zc),vec3f(0.46,0.42,0.58));
        if (stoop.a < hit.a) {
            hit = vec4f(vec3f(0.0),stoop.a);
            normal = stoop.xyz;
            kind = 4;
            aux = vec4f(zc,xEdge,baseY,0.58);
        }
    }

    // Vault the gatehouse over the top of the stairs.
    let archX: f32 = rearCenterX(-13.9);
    let rArch: f32 = 0.96;
    let ySpring: f32 = 3.74;
    let yCrown: f32 = ySpring+rArch;
    let zFrontArch: f32 = -13.1;
    let zBackArch: f32 = -14.7;
    let zMidArch: f32 = -13.9;
    let archTop: f32 = 6.48;

    // Left pier (-x side of archway).
    let lMidX: f32 = 0.5*((archX-2.75)+(archX-rArch));
    let lHalfX: f32 = 0.5*((archX-rArch)-(archX-2.75));
    let lPier: vec4f = box(eye,rd,vec3f(lMidX,0.5*(archTop-6.3),zMidArch),vec3f(lHalfX,0.5*(archTop+6.3),0.8));
    if (lPier.a < hit.a) {
        hit = vec4f(vec3f(0.0),lPier.a);
        normal = lPier.xyz;
        kind = 6;
        aux = vec4f(archX,ySpring,archTop,0.0);
    }

    // Right pier (+x side of archway).
    let rMidX: f32 = 0.5*((archX+rArch)+(archX+2.35));
    let rHalfX: f32 = 0.5*((archX+2.35)-(archX+rArch));
    let rPier: vec4f = box(eye,rd,vec3f(rMidX,0.5*(archTop-6.3),zMidArch),vec3f(rHalfX,0.5*(archTop+6.3),0.8));
    if (rPier.a < hit.a) {
        hit = vec4f(vec3f(0.0),rPier.a);
        normal = rPier.xyz;
        kind = 6;
        aux = vec4f(archX,ySpring,archTop,1.0);
    }

    // Upper story spanning across the top of the arch crown.
    let upperArch: vec4f = box(eye,rd,vec3f(archX,0.5*(archTop+yCrown),zMidArch),vec3f(rArch,0.5*(archTop-yCrown),0.8));
    if (upperArch.a < hit.a) {
        hit = vec4f(vec3f(0.0),upperArch.a);
        normal = upperArch.xyz;
        kind = 6;
        aux = vec4f(archX,ySpring,archTop,2.0);
    }

    // Flat spandrel front/back faces around the semicircular arch opening.
    for (var s: i32 = 0; s < 2; s++) {
        var zPlane: f32 = zFrontArch;
        var nz: f32 = 1.0;
        if (s == 1) { zPlane = zBackArch; nz = -1.0; }
        if (rd.z*nz < -0.00001) {
            let d: f32 = (zPlane-eye.z)/rd.z;
            if (d > 0.001 && d < hit.a) {
                let p: vec3f = eye+rd*d;
                let dv: vec2f = vec2f(p.x-archX,p.y-ySpring);
                if (abs(dv.x) <= rArch+0.002 && dv.y >= -0.002 && dv.y <= rArch+0.002 && dot(dv,dv) >= rArch*rArch) {
                    hit = vec4f(vec3f(0.0),d);
                    normal = vec3f(0.0,0.0,nz);
                    kind = 6;
                    aux = vec4f(archX,ySpring,archTop,3.0);
                }
            }
        }
    }

    // Concave cylindrical barrel-vault soffit inside the archway.
    let qv: vec2f = eye.xy-vec2f(archX,ySpring);
    let vv: vec2f = rd.xy;
    let av: f32 = dot(vv,vv);
    if (av > 0.000001) {
        let bv: f32 = dot(qv,vv);
        let cv: f32 = dot(qv,qv)-rArch*rArch;
        let disc: f32 = bv*bv-av*cv;
        if (disc > 0.0) {
            let dVault: f32 = (-bv+sqrt(disc))/av;
            if (dVault > 0.001 && dVault < hit.a) {
                let p: vec3f = eye+rd*dVault;
                if (p.y >= ySpring && p.z >= zBackArch && p.z <= zFrontArch) {
                    hit = vec4f(vec3f(0.0),dVault);
                    normal = -normalize(vec3f(p.x-archX,p.y-ySpring,0.0));
                    kind = 7;
                    aux = vec4f(archX,ySpring,rArch,0.0);
                }
            }
        }
    }

    // Turning courtyard house beyond the archway (seen warmly through the vault).
    let courtWall: vec4f = box(eye,rd,vec3f(archX-0.55,0.5*(7.35-6.3),-17.65),vec3f(3.15,0.5*(7.35+6.3),1.05));
    if (courtWall.a < hit.a) {
        hit = vec4f(vec3f(0.0),courtWall.a);
        normal = courtWall.xyz;
        kind = 8;
        aux = vec4f(archX,1.974,7.35,0.0);
    }

    // Small Cycladic blue-domed chapel bell-turret crowning the seaward (+x) gatehouse corner.
    let capBase: vec3f = vec3f(archX+1.28,archTop,-13.92);
    let belfry: vec4f = box(eye,rd,capBase+vec3f(0.0,0.54,0.0),vec3f(0.56,0.54,0.56));
    if (belfry.a < hit.a) {
        hit = vec4f(vec3f(0.0),belfry.a);
        normal = belfry.xyz;
        kind = 6;
        aux = vec4f(archX,ySpring,archTop+1.08,4.0);
    }
    let dome: vec4f = orb(eye-capBase-vec3f(0.0,1.06,0.0),rd,vec3f(0.0),vec3f(0.58,0.68,0.58));
    if (dome.a < hit.a && (eye.y+rd.y*dome.a) >= capBase.y+1.04) {
        hit = vec4f(vec3f(0.0),dome.a);
        normal = dome.xyz;
        kind = 12;
        aux = vec4f(capBase,0.0);
    }
    let crossV: vec4f = box(eye,rd,capBase+vec3f(0.0,1.85,0.0),vec3f(0.032,0.18,0.035));
    let crossH: vec4f = box(eye,rd,capBase+vec3f(0.0,1.91,0.0),vec3f(0.115,0.032,0.035));
    let dCross: f32 = min(crossV.a,crossH.a);
    if (dCross < hit.a) {
        hit = vec4f(vec3f(0.0),dCross);
        normal = vec3f(0.0,0.0,1.0);
        kind = 13;
        aux = vec4f(0.0);
    }

    // Set the hill village into the ridge behind the lane.
    for (var i: i32 = 0; i < 8; i++) {
        let row: i32 = i/4;
        let col: i32 = i-row*4;
        let fr: f32 = f32(row);
        let fc: f32 = f32(col);
        let zc: f32 = -3.45-4.15*fc-0.65*fr;
        let xc: f32 = -6.65-3.65*fr-0.45*sin(1.9*fc+fr);
        let top: f32 = 5.45+1.25*fr+0.62*fc+0.55*hashCell(vec2i(vec2f(fc+11.0,fr+3.0)));
        let wx: f32 = 1.85+0.32*hashCell(vec2i(vec2f(fc,fr+19.0)));
        var wz: f32 = 2.08+0.28*hashCell(vec2i(vec2f(fc+7.0,fr)));
        if (zc+wz > -1.6) { wz = -1.6-zc; }
        let backHouse: vec4f = box(eye,rd,vec3f(xc,0.5*(top-6.3),zc),vec3f(wx,0.5*(top+6.3),wz));
        if (backHouse.a < hit.a) {
            hit = vec4f(vec3f(0.0),backHouse.a);
            normal = backHouse.xyz;
            kind = 9;
            aux = vec4f(zc,xc,top,f32(i));
        }
    }

    // Basalt promontory below the stairs.
    // Set the rock below the lowest tread at the downhill edge.
    for (var i: i32 = 0; i < 5; i++) {
        let fi: f32 = f32(i);
        let z0: f32 = -1.6-3.45*fi;
        let z1: f32 = z0-3.55;
        let zc: f32 = 0.5*(z0+z1);
        let dz: f32 = 0.5*(z0-z1);
        let xc: f32 = rearCenterX(zc);
        var topY: f32 = min(rearGrade(z0)-0.24,1.62);
        if (i == 0) { topY = -0.22; }
        let seaEdge: f32 = xc+1.84+0.18*sin(1.7*fi)+0.42*smoothstep(1.0,4.0,fi);
        let leftEdge: f32 = -12.6;
        let halfX: f32 = 0.5*(seaEdge-leftEdge);
        let midX: f32 = 0.5*(seaEdge+leftEdge);
        let cliff: vec4f = box(eye,rd,vec3f(midX,0.5*(topY-6.3),zc),vec3f(halfX,0.5*(topY+6.3),dz));
        if (cliff.a < hit.a) {
            hit = vec4f(vec3f(0.0),cliff.a);
            normal = cliff.xyz;
            kind = 10;
            aux = vec4f(zc,topY,0.0,fi);
        }
        // Lower volcanic rock shoulder stepping slightly out into the water.
        let lowTop: f32 = -2.35+0.45*sin(2.3*fi);
        let lowSea: f32 = seaEdge+0.48+0.24*cos(1.9*fi);
        let lhx: f32 = 0.5*(lowSea-leftEdge);
        let lmx: f32 = 0.5*(lowSea+leftEdge);
        let shoulder: vec4f = box(eye,rd,vec3f(lmx,0.5*(lowTop-6.3),zc),vec3f(lhx,0.5*(lowTop+6.3),dz));
        if (shoulder.a < hit.a) {
            hit = vec4f(vec3f(0.0),shoulder.a);
            normal = shoulder.xyz;
            kind = 10;
            aux = vec4f(zc,lowTop,1.0,fi);
        }
    }

    // Brass lanterns and glass shades along the lane and arch.
    for (var k: i32 = 0; k < 4; k++) {
        let lp: vec3f = rearLampPos(k);
        let bulb: vec4f = orb(eye-lp,rd,vec3f(0.0),vec3f(0.11,0.14,0.11));
        if (bulb.a < hit.a) {
            hit = vec4f(vec3f(0.0),bulb.a);
            normal = bulb.xyz;
            kind = 11;
            aux = vec4f(lp,0.0);
        }
        let cap: vec4f = orb(eye-lp,rd,vec3f(0.0,0.145,0.0),vec3f(0.155,0.062,0.155));
        if (cap.a < hit.a) {
            hit = vec4f(vec3f(0.0),cap.a);
            normal = cap.xyz;
            kind = 11;
            aux = vec4f(lp,1.0);
        }
        let finial: vec4f = orb(eye-lp,rd,vec3f(0.0,-0.148,0.0),vec3f(0.068,0.032,0.068));
        if (finial.a < hit.a) {
            hit = vec4f(vec3f(0.0),finial.a);
            normal = finial.xyz;
            kind = 11;
            aux = vec4f(lp,1.0);
        }
        if (k < 2) {
            let arm: vec4f = box(eye,rd,lp+vec3f(-0.18,0.17,0.0),vec3f(0.18,0.018,0.018));
            if (arm.a < hit.a) {
                hit = vec4f(vec3f(0.0),arm.a);
                normal = arm.xyz;
                kind = 11;
                aux = vec4f(lp,1.0);
            }
        } else if (k == 2) {
            let rod: vec4f = box(eye,rd,lp+vec3f(0.0,0.24,0.0),vec3f(0.016,0.22,0.016));
            if (rod.a < hit.a) {
                hit = vec4f(vec3f(0.0),rod.a);
                normal = rod.xyz;
                kind = 11;
                aux = vec4f(lp,1.0);
            }
        }
    }

    if (kind == 0) { return behind; }

    let p: vec3f = eye+rd*hit.a;
    var color: vec3f = vec3f(0.0);

    if (kind == 1) {
        if (normal.y > 0.5) {
            color = rearWalk(p,rd,t,0.0,aux.x,aux.y,0.0);
        } else {
            color = rearBasalt(p,normal);
        }
    } else if (kind == 2) {
        if (normal.y > 0.5) {
            color = rearWalk(p,rd,t,0.0,aux.x,aux.y,1.0);
        } else {
            let u: vec2f = rearWallUV(p,normal);
            let seam: f32 = 1.0-smoothstep(0.0,0.04,abs(p.y-aux.z));
            color = lime(p,normal,u,seam*0.6,rd)*0.72;
            let mortar: f32 = smoothstep(0.0,0.08,delta(u.x*2.4+0.35*aux.w));
            color *= 0.66+0.34*mortar;
            color *= 0.55+0.45*smoothstep(0.0,0.12,p.y-(aux.z-0.141));
            color += rearLampLight(p,normal)*vec3f(0.32,0.22,0.15);
        }
    } else if (kind == 3) {
        if (normal.y > 0.5) {
            color = rearWalk(p,rd,t,0.0,aux.x,aux.y,0.0);
        } else {
            color = rearBasalt(p,normal);
        }
    } else if (kind == 4) {
        let u: vec2f = rearWallUV(p,normal);
        let d: f32 = min(abs(abs(p.z-aux.x)-aux.w),abs(p.x-aux.y));
        color = lime(p,normal,u,sat(1.0-6.0*d),rd);
        color *= 0.52+0.48*smoothstep(0.04,0.48,p.y-aux.z);
        color += rearLampLight(p,normal)*vec3f(0.38,0.26,0.18);
    } else if (kind == 5) {
        let u: vec2f = rearWallUV(p,normal);
        let d: f32 = 1.44-abs(p.z-aux.x);
        color = lime(p,normal,u,exp(-3.81*abs(d)),rd);
        if (normal.y > 0.5) {
            let parapetEdge: f32 = smoothstep(0.0,0.32,min(abs(p.z-aux.x-1.44),abs(p.z-aux.x+1.44)));
            color *= 0.84+0.16*parapetEdge;
        } else if (normal.x > 0.5) {
            let ly: f32 = p.y-(aux.y+1.82);
            let lx: f32 = p.z-(aux.x-0.18);
            color = rearWindow(p,u,lx,ly,0.36,0.52,color);
        }
        color *= 0.48+0.52*smoothstep(-0.2,0.55,p.y-aux.y);
        color += rearLampLight(p,normal)*vec3f(0.42,0.29,0.20);
    } else if (kind == 6) {
        let u: vec2f = rearWallUV(p,normal);
        let edge: f32 = exp(-4.2*abs(p.y-aux.z));
        color = lime(p,normal,u,edge,rd);
        if (normal.y > 0.5) {
            color *= 0.86;
        } else if (abs(normal.z) > 0.5) {
            // Raised lime arch trim around the semicircular vault opening.
            let dv: vec2f = vec2f(p.x-aux.x,p.y-aux.y);
            if (dv.y >= -0.05) {
                let ring: f32 = abs(length(dv)-rArch-0.065);
                if (ring < 0.065) { color *= 1.14-0.28*smoothstep(0.035,0.065,ring); }
            }
            // Twin glowing mullioned upper windows on the gatehouse facade.
            if (aux.w < 3.5) {
                color = rearWindow(p,u,p.x-(aux.x-0.68),p.y-5.58,0.27,0.41,color);
                color = rearWindow(p,u,p.x-(aux.x+0.68),p.y-5.58,0.27,0.41,color);
            } else {
                // Arched bell opening on the hilltop belfry.
                let bp: vec2f = vec2f(p.x-(aux.x+1.28),p.y-(aux.z-0.54));
                let bell: f32 = max(length(vec2f(bp.x,max(bp.y-0.05,0.0)))-0.16,-bp.y-0.24);
                if (bell < 0.0) { color = vec3f(0.035,0.042,0.092)+honey()*0.25; }
            }
        }
        color *= 0.52+0.48*smoothstep(1.75,2.45,p.y);
        color += rearLampLight(p,normal)*vec3f(0.44,0.31,0.21);
    } else if (kind == 7) {
        let ang: f32 = atan2(p.y-aux.y,p.x-aux.x);
        let u: vec2f = vec2f(ang*aux.z,p.z);
        let mat: vec4f = recess(u);
        let grain: f32 = noise2(u*320.0);
        let dust: f32 = fbm(u*2.73+vec2f(0.641*mat.z));
        let base: vec3f = mix(vec3f(0.631,0.548,0.708),vec3f(0.261,0.143,0.073),mat.y);
        let chalk: f32 = (0.28+0.88*mat.z+0.54*grain)*(1.34-0.51*dust-0.48*mat.x);
        let amb: f32 = 0.24*(0.54+0.52*uniforms.twilight);
        let direct: vec3f = rearLampLight(p,normal);
        color = (base*amb+direct*0.62)*chalk;
    } else if (kind == 8) {
        let u: vec2f = rearWallUV(p,normal);
        color = lime(p,normal,u,0.08,rd);
        if (normal.z > 0.5) {
            // Deep blue arched courtyard door framed inside the archway vista.
            let dp: vec2f = vec2f(p.x-(aux.x+0.08),p.y-2.96);
            var dDoor: f32 = max(abs(dp.x)-0.48,dp.y-0.96);
            let archTopD: f32 = length(vec2f(dp.x,max(dp.y-0.52,0.0)))-0.48;
            if (dp.y > 0.52) { dDoor = archTopD; }
            if (dp.y > -0.98 && dDoor < 0.04) {
                color = wood(p,dp);
                if (dDoor < 0.0) {
                    let panel: f32 = min(0.35-abs(dp.x),0.36-delta((dp.y+0.1)/0.85)*0.85);
                    if (panel > 0.0) { color *= 0.35+0.65*smoothstep(0.0,0.05,panel); }
                } else {
                    color *= 0.42;
                }
            }
            color = rearWindow(p,u,p.x-(aux.x-0.92),p.y-5.45,0.30,0.44,color);
            color = rearWindow(p,u,p.x-(aux.x+0.88),p.y-5.45,0.30,0.44,color);
        }
        color *= 0.56+0.44*smoothstep(1.85,2.55,p.y);
        color += rearLampLight(p,normal)*vec3f(0.45,0.32,0.22);
    } else if (kind == 9) {
        // Distant hillside village houses harmonized with terraces() Cycladic limewash & arched windows.
        let tile: f32 = hashCell(vec2i(vec2f(aux.w,29.0)));
        let gap: f32 = aux.z-p.y;
        let wash: f32 = noise2(p.xy*8.97)+noise2(p.zy*16.21)*0.32;
        var wall: vec3f = mix(vec3f(0.32,0.31,0.47),vec3f(0.64,0.61,0.78),tile);
        wall *= (0.49+0.52*sat(normal.y)+0.30*sat(normal.z)+0.22*sat(normal.x))*(0.70+0.42*wash);
        if (normal.y < 0.5) {
            var span: f32 = p.x-aux.y;
            if (abs(normal.x) > 0.5) { span = p.z-aux.x; }
            let lat: vec2f = vec2f(span*(0.72+0.28*tile)+tile*1.13,(gap-0.78)*0.68);
            let q: vec2f = fract(lat+vec2f(0.5))-vec2f(0.5);
            let key: vec2f = floor(lat+vec2f(0.5))+vec2f(47.0*aux.w);
            let glow: f32 = smoothstep(0.28,0.52,hashCell(vec2i(key)));
            let arch: f32 = max(length(vec2f(q.x,max(-q.y-0.08,0.0)))-0.145,q.y-0.22);
            let lintel: f32 = max(abs(q.x)-0.21,abs(q.y-0.225)-0.024);
            wall *= 1.0-0.34*(1.0-smoothstep(0.0,0.22,abs(gap-0.19)));
            if (gap < 0.11 || lintel < 0.0) { wall += vec3f(0.18,0.16,0.23); }
            if (gap > 0.35 && gap < 5.2) {
                let em: vec3f = honey()*glow*(1.15+1.85*hashCell(vec2i(key+vec2f(19.31))));
                wall += em*(0.13*exp(-6.5*abs(arch)));
                if (arch < 0.0) {
                    wall = vec3f(0.014,0.019,0.058)+em*(0.42+0.58*smoothstep(0.01,0.041,abs(q.x)));
                }
            }
        } else {
            wall *= 0.76+0.24*smoothstep(0.68,0.94,abs(p.x-aux.y)/2.1);
            if (tile > 0.58) { wall *= vec3f(0.812,0.524,0.48)*(0.70+0.26*sq(sin(p.x*34.0))); }
        }
        color = wall*(0.58+0.42*smoothstep(-6.3,-3.8,p.y));
    } else if (kind == 10) {
        color = rearBasalt(p,normal);
    } else if (kind == 11) {
        if (aux.w < 0.5) {
            let core: f32 = sat(dot(-rd,normal));
            let az: f32 = atan2(normal.z,normal.x)*1.27323954;
            let rib: f32 = smoothstep(0.04,0.09,delta(az));
            let glass: vec3f = honey()*(0.82+2.3*sq(core))+vec3f(2.6,2.1,1.0)*sq(sq(core));
            let brass: vec3f = handle(p,normal,rd)*0.34;
            color = mix(brass,glass,rib);
        } else {
            color = handle(p,normal,rd)*0.36;
        }
    } else if (kind == 12) {
        let flutes: f32 = abs(sin(6.0*atan2(normal.z,normal.x)));
        let blue: vec3f = vec3f(0.049,0.167,0.431)*(0.34+0.74*sat(normal.y)+0.28*flutes);
        color = blue+vec3f(0.24,0.082,0.026)*sat(-normal.x);
    } else if (kind == 13) {
        color = vec3f(0.234,0.149,0.041);
    }

    // Soft dusk aerial perspective matching terraces() at long range.
    color = mix(color,vec3f(0.159,0.184,0.359),0.36*smoothstep(16.0,73.0,hit.a));

    // Gentle optical glare around visible uphill lanterns.
    for (var k: i32 = 0; k < 4; k++) {
        let lp: vec3f = rearLampPos(k);
        let s: f32 = dot(lp-eye,rd);
        if (s > 0.0 && s < hit.a+0.25) {
            let sep: f32 = length(eye+rd*s-lp);
            let fade: f32 = smoothstep(s-0.35,s+0.02,hit.a);
            color += honey()*0.28*exp(-6.8*sep)*fade;
        }
    }

    return vec4f(color,hit.a);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var rd: vec3f = viewRay(uv);
    var eye: vec3f = camera();
    var hit: vec4f = laneHit(eye,rd,t,vec4f(0.0,0.0,0.0,180.0));
    hit = supportLane(eye,rd,hit);
    hit = rearLane(eye,rd,t,hit);
    if (hit.a >= 180.0) { hit = coast(eye,rd,t); }
    hit = lampHit(eye,rd,hit);
    hit = terraces(eye,rd,hit);
    hit = church(eye,rd,hit);
    hit = backyard(eye,rd,hit,t);
    hit = urn(eye,rd,hit);
    hit = foliage(eye,rd,hit,t);
    hit = linen(eye,rd,hit,t);
    hit = ropes(eye,rd,hit);
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
