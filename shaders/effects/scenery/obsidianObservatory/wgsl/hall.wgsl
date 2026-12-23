// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;
@group(0) @binding(4) var moonTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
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

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }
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
fn clockPhase() -> f32 { return TAU*fract(uniforms.time); }

fn meridian() -> f32 { return 1.023-0.493*(uniforms.track-0.5); }
fn radial(az: f32) -> vec3f { return vec3f(sin(az),0.0,cos(az)); }
fn tangentAt(az: f32) -> vec3f { return vec3f(cos(az),0.0,-sin(az)); }
fn moonAxis() -> vec3f { return normalize(0.95*radial(meridian())+vec3f(0.0,1.0,0.0)); }
fn footprintAt(p: vec3f) -> vec2f {
    var a: vec3f = moonAxis();
    return p.xz-p.y*a.xz/a.y;
}
fn wallExit(eye: vec3f, ray: vec3f, r: f32) -> f32 {
    var a: f32 = max(0.0000001,dot(ray.xz,ray.xz));
    var b: f32 = dot(eye.xz,ray.xz);
    return (sqrt(max(0.0,b*b+a*(r*r-dot(eye.xz,eye.xz))))-b)/a;
}

// Both the wall lining and the furniture use the same wrapped bay index.
fn chartBay(bay: f32) -> f32 {
    var k: f32 = bay-16.0*floor(bay/16.0+0.5);
    return 1.0-step(0.5,abs(abs(k)-3.0));
}

fn camera() -> vec3f {
    var ang: f32 = 0.74*(uniforms.orbit-0.5);
    return -6.52*radial(-ang)+vec3f(0.0,2.29+0.83*(uniforms.altitude-0.5)+0.051*sin(clockPhase()),0.0);
}

fn ahead(eye: vec3f) -> vec3f {
    return normalize(vec3f(0.0,3.294+0.24*(uniforms.altitude-0.5),0.0)-eye);
}
fn mount(eye: vec3f) -> vec3f {
    var facing: vec3f = normalize(ahead(eye)*vec3f(1.0,0.0,1.0));
    var x: vec3f = normalize(vec3f(facing.z,0.0,-facing.x));
    return rigOrigin(eye,x,cross(facing,x),facing,5.6);
}
fn rotateMount(v: vec3f, eye: vec3f) -> vec3f {
    var facing: vec3f = normalize(ahead(eye)*vec3f(1.0,0.0,1.0));
    var x: vec3f = normalize(vec3f(facing.z,0.0,-facing.x));
    return rigDirection(v,x,cross(facing,x),facing);
}


fn focalLength() -> f32 {
    return 0.61+0.077*smoothstep(0.62,1.46,uniforms.resolution.x/uniforms.resolution.y);
}

fn viewRay(uv: vec2f) -> vec3f {
    var forward: vec3f = ahead(camera());
    var right: vec3f = normalize(vec3f(forward.z,0.0,-forward.x));
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    return normalize(forward*focalLength()+right*film.x+cross(forward,right)*film.y);
}
fn departure() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var shift: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    shift += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,shift+abs(rigFov()-1.0));
}

fn skylightAt(p: vec3f) -> f32 {
    var q: vec2f = (footprintAt(p)*0.05+vec2f(0.5))*vec2f(640.0,384.0);
    var shaft: f32 = 1.0-smoothstep(0.713,1.561,abs(dot(p,tangentAt(meridian()))));
    var light: f32 = 0.0;
    for (var k: i32 = 0; k<5; k++) {
        var a: f32 = f32(k)*2.39996;
        var u: vec2f = q+vec2f(cos(a),sin(a))*sqrt(f32(k))*0.87;
        var top: f32 = textureLoad(moonTex,clamp(vec2i(u),vec2i(0),vec2i(639,383)),0).r;
        light += smoothstep(-0.126,-0.028,p.y-top);
    }
    return (0.296+0.704*shaft)*0.2*light;
}
fn reciprocal(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
}
fn clipSlabs(o: vec3f, d: vec3f, ext: vec3f, span: vec2f) -> vec2f {
    var inv: vec3f = reciprocal(d);
    var a: vec3f = (-ext-o)*inv;
    var b: vec3f = (ext-o)*inv;
    var enter: vec3f = min(a,b);
    var leave: vec3f = max(a,b);
    return vec2f(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

// A finite circular groove leaves its inner rim visible through the bore.
fn surface(o: vec3f, d: vec3f, size: vec3f, kind: i32, start: f32, limit: f32) -> f32 {
    var cut: vec2f = clipSlabs(o,d,size,vec2f(-100.0,100.0));
    if (cut.x>=min(cut.y,limit) || cut.y<=start) { return limit; }
    if (kind==5) {
        var q: vec3f = vec3f((o.x+o.z)*0.707106781,o.y,(o.x-o.z)*0.707106781);
        var v: vec3f = vec3f((d.x+d.z)*0.707106781,d.y,(d.x-d.z)*0.707106781);
        cut = clipSlabs(q,v,size,cut);
    } else if (kind==4) {
        var m: f32 = -dot(o,d);
        var delta: vec3f = o+m*d;
        var disc: f32 = sq(size.x)-dot(delta,delta);
        if (disc<0.0) { return limit; }
        cut = vec2f(m-sqrt(disc),m+sqrt(disc));
    } else if (kind>=2) {
        var a: f32 = max(0.00000001,dot(d.xz,d.xz));
        var m: f32 = -dot(o.xz,d.xz)/a;
        var delta: vec2f = o.xz+m*d.xz;
        var b: f32 = dot(delta,delta);
        var disc: f32 = sq(size.x)-b;
        if (disc<0.0) { return limit; }
        var span: f32 = sqrt(disc/a);
        cut = vec2f(max(m-span,cut.x),min(m+span,cut.y));
        if (kind==3) {
            var gap: f32 = sq(size.x*0.906)-b;
            if (gap>0.0) {
                var inner: f32 = sqrt(gap/a);
                if (cut.x>=m-inner && cut.x<m+inner) { cut.x = m+inner; }
            }
        }
    }
    if (cut.x>start && cut.x<cut.y) { return min(cut.x,limit); }
    return limit;
}
fn closest(eye: vec3f, ray: vec3f, uv: vec2f, row: i32, start: f32, limit: f32) -> vec2f {
    var best: vec2f = vec2f(limit,-1.0);
    var cell: vec2i = clamp(vec2i(uv*vec2f(80.0,48.0)),vec2i(0),vec2i(79,47));
    for (var g: i32 = 0; g<8; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(80*g,row),0);
        if (dot(bits,vec4f(1.0))<0.5) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var mask: u32 = u32(bits[lane]);
            for (var j: i32 = 0; j<24; j++) {
                if (mask==0u) { break; }
                var first: u32 = mask & (~mask+1u);
                mask = mask & (mask-1u);
                var i: i32 = 96*g+24*lane+i32(bitcast<u32>(f32(first))>>23u)-127;
                var center: vec4f = textureLoad(boundsTex,vec2i(0,i),0);
                var rel: vec3f = eye-center.xyz;
                var box: vec3f = textureLoad(boundsTex,vec2i(1,i),0).xyz;
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(start,best.x));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                // The round sleeves of each newel overlap. Intersect their shared
                // cylinder in one basis so equal depths keep the same material.
                if ((i>=216 && i<240) || (i>=360 && i<384)) {
                    o = rel;
                    d = ray;
                }
                var t: f32 = surface(o,d,vec3f(u.w,v.w,w.w),i32(center.w)/10,start,best.x);
                if (t<best.x) { best = vec2f(t,f32(i)); }
            }
        }
    }
    return best;
}
fn lampSite(p: vec3f) -> vec3f {
    var a: f32 = atan2(p.x,p.z+0.00001);
    var az: f32 = (floor(a*16.0/TAU)+0.5)*TAU/16.0;
    return 7.093*radial(az)+vec3f(0.0,2.274,0.0);
}

fn skylight() -> vec3f {
    return normalize(radial(meridian())*0.79+vec3f(0.0,0.618,0.0));
}

fn lampPower() -> vec3f {
    return vec3f(1.0,0.581,0.289)*(0.31+0.74*uniforms.lamps);
}

fn incident(p: vec3f, n: vec3f) -> vec3f {
    var toLamp: vec3f = lampSite(p)-p;
    var d: f32 = length(toLamp);
    var face: f32 = sat(dot(n,toLamp/max(d,0.0001)));
    var indirect: f32 = 0.138+0.087*n.y;
    var starlit: f32 = 0.49+0.51*dot(n,skylight());
    return vec3f(0.29,0.382,0.546)*starlit*(0.51+0.67*uniforms.starlight)
         + lampPower()*(indirect+(0.254+0.861*face)/(0.36+sq(d)));
}

// The broad copper reflection of the balcony and the slit in the dome
// move across the spun metal with the eye.
fn environment(p: vec3f, r: vec3f, rough: f32) -> vec3f {
    var strip: f32 = dot(r,tangentAt(meridian()));
    var slit: f32 = exp(-sq(strip/(0.137+rough*0.71)))*smoothstep(0.03,0.7,r.y);
    var belt: f32 = exp(-sq((r.y-0.12+0.115*(p.y-3.0))/(0.038+rough*0.49)));
    var arc: f32 = atan2(r.x,r.z+0.00001);
    var row: f32 = exp(-sq((fract(arc*16.0/TAU)-0.5)/(0.022+rough*0.41)));
    var glint: f32 = exp(-sq((r.y+0.194)/(0.041+rough*0.44)));
    var cool: vec3f = vec3f(0.61,0.78,1.0)*(0.026+0.29*sat(r.y)+2.43*slit);
    var amber: vec3f = lampPower()*(0.076+0.77*belt+row*(0.16+3.27*glint));
    return cool*(0.46+0.69*uniforms.starlight)+amber;
}

fn patina(p: vec3f) -> f32 {
    return 0.61*noise2(p.xy*13.1+p.z*vec2f(7.1,4.3))+0.39*noise2(p.yz*57.0+p.x*vec2f(29.0,-13.1));
}
fn metal(p: vec3f, ray: vec3f, i: i32) -> vec3f {
    var c: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var kind: i32 = i32(c.w)/10;
    var mat: i32 = i32(c.w)%10;
    var rel: vec3f = p-c.xyz;
    var q: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var s: vec3f = 2.0*step(vec3f(0.0),q)-vec3f(1.0);
    var gap: vec3f = size-abs(q);
    var edge: f32 = 0.0049;
    if (i>=96 && i<192) { edge = 0.011; }
    var local: vec3f = s*(vec3f(1.0)-smoothstep(vec3f(0.0),vec3f(edge),gap));
    if (kind==5) {
        var d: f32 = size.x-(abs(q.x)+abs(q.z))*0.707106781;
        local += s*vec3f(0.70710678,0.0,0.70710678)*(1.0-smoothstep(0.0,edge,d));
    }
    if (kind==4) { local = q; }
    if (kind==2 || kind==3) {
        var radius: f32 = length(q.xz);
        var shell: f32 = size.x-radius;
        var side: f32 = 1.0;
        if (kind==3 && radius<0.953*size.x) {
            side = -1.0;
            shell = radius-0.906*size.x;
        }
        var ring: f32 = side*(1.0-smoothstep(0.0002,edge,shell))/max(radius,0.00001);
        local = vec3f(q.x*ring,local.y,q.z*ring);
    }
    var n: vec3f = normalize(u.xyz*local.x+v.xyz*local.y+w.xyz*local.z-ray*0.000001);
    var paint: vec3f = vec3f(0.047,0.036,0.031);
    var rough: f32 = 0.412;
    var tarnish: f32 = patina(q+vec3f(0.119*f32(i)));
    var grain: f32 = noise2(q.xz*311.0+q.y*vec2f(263.0,-573.0));
    var line: f32 = 0.5+0.5*sin(q.y*554.0);
    var scale: f32 = 0.031;
    if (mat==4) {
        var diffuse: f32 = sat(-dot(ray,n));
        return (0.74+1.17*diffuse+0.19*grain)*vec3f(1.87,1.43,0.79)*(0.29+1.36*uniforms.lamps);
    }
    if (mat==2) {
        paint = mix(vec3f(0.166,0.089,0.049),vec3f(0.51,0.289,0.144),sat(0.23+0.73*uniforms.brass+0.41*(tarnish-0.5)));
        rough = 0.092+0.149*tarnish;
        scale = 0.209+0.24*uniforms.brass;
    }
    if (mat==3) {
        paint = vec3f(0.071,0.067,0.069);
        rough = 0.094+0.11*tarnish;
        scale = 0.146;
    }
    if (mat==5) { paint = vec3f(0.12,0.048,0.025)*(0.62+0.59*line); scale = 0.009; }
    if (mat==6) {
        var ink: f32 = step(0.73,fract(q.z*69.0))*step(abs(q.x),0.118)*step(abs(q.z),0.149);
        paint = vec3f(0.627,0.506,0.331)*(1.0-ink*0.48);
        scale = 0.021;
    }
    var ao: f32 = smoothstep(0.0,0.321,p.y)*0.39+0.61;
    if (i>=96 && i<120) {
        var panel: vec2f = vec2f(min(abs(q.x),abs(q.z)),wrapMod(p.y-0.49,1.431));
        var bevel: f32 = min(0.273-panel.x,min(panel.y-0.161,1.273-panel.y));
        paint *= (0.62+0.61*smoothstep(-0.013,0.017,bevel))*(0.79+0.21*step(0.0,bevel));
        paint += vec3f(0.161,0.079,0.039)*exp(-sq(bevel*63.0));
        scale *= 0.37;
    }
    if (i>=192 && i<480) { paint *= 0.61; scale *= 0.61; }
    var r: vec3f = reflect(ray,n);
    var fres: f32 = pow(1.0-sat(-dot(n,ray)),4.0);
    var env: vec3f = environment(p,r,rough);
    if (mat==2) { env *= vec3f(0.83,0.43,0.196); }
    var specWeight: f32 = scale+fres*min(0.124,scale*0.63);
    var spec: vec3f = env*specWeight*(0.48+0.59*tarnish+0.12*line);
    var diffuse: vec3f = incident(p,n)*paint*(0.59+0.83*tarnish);
    if (i>=576) { spec *= 0.196; }
    if (i<96 && mat==3) {
        var stripe: f32 = pow(sat(dot(n,normalize(vec3f(0.09,0.721,-0.631)))),12.0);
        spec += vec3f(0.171,0.197,0.236)*stripe*(0.31+0.69*tarnish);
    }
    if (i>=96 && i<192) {
        var lampFill: vec3f = vec3f(0.031,0.021,0.013)*(0.42+0.86*tarnish);
        diffuse += lampFill*sat(-n.z+0.16);
    }
    if (i>=192 && i<480) {
        spec *= 0.53;
        var s: f32 = dot(n,normalize(vec3f(0.21,0.63,-0.73)));
        diffuse += vec3f(0.029,0.031,0.034)*sat(s)*(0.61+0.64*tarnish);
        var rim: f32 = pow(1.0-sat(-dot(n,ray)),2.0);
        spec += vec3f(0.083,0.092,0.109)*rim*sat(n.y+0.37);
        if (kind==2 && size.x<0.04) {
            spec += vec3f(0.137,0.083,0.048)*sat(0.54+0.46*n.y)*pow(sat(-n.z),6.0);
        }
    }
    if (mat==5) {
        return diffuse*0.826+spec*0.243+paint*(0.053+0.091*sat(n.y))+vec3f(0.046,0.036,0.021)*fres;
    }
    if (mat==7) {
        return (0.43+0.47*grain+0.27*tarnish)*incident(p,n)*vec3f(0.161,0.141,0.107);
    }
    return (diffuse+spec)*ao*(0.777+0.37*grain);
}
fn fbm4Clean(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

fn skyChart(baseSky: vec3f, az: f32, el: f32, t: f32, sBoost: f32) -> vec3f {
    var sky: vec3f = baseSky;
    var gUV: vec2f = turn(vec2f(az - 0.491, el - 0.42), -0.36);

    var band: f32 = exp(-sq((gUV.x + 0.10 * sin(gUV.y * 2.8)) * 4.1));
    var c1: f32 = fbm4Clean(gUV * vec2f(5.4, 3.8) + vec2f(1.9, -0.6));
    var c2: f32 = fbm4Clean(gUV * vec2f(13.5, 9.2) + vec2f(c1 * 1.9, -c1 * 1.3));
    var rift: f32 = smoothstep(0.30, 0.70, c2) * exp(-sq(gUV.x * 7.6));

    var coreMask: f32 = exp(-dot(vec2f(gUV.x * 3.1, (gUV.y + 0.14) * 2.5), vec2f(gUV.x * 3.1, (gUV.y + 0.14) * 2.5)));
    var dustCol: vec3f = mix(vec3f(0.043, 0.157, 0.418), vec3f(0.311, 0.191, 0.129), sat(coreMask * 1.18 + smoothstep(0.46, 0.84, c1) * 0.45));
    sky += dustCol * band * (0.23 + 0.74 * c1) * (1.0 - 0.97 * rift) * sBoost * 0.239;
    sky += vec3f(0.42, 0.30, 0.24) * coreMask * (0.42 + 0.68 * c1) * (1.0 - 0.58 * rift) * 0.022 * sBoost;

    var s1: vec2f = vec2f(az * 56.0, el * 56.0);
    var i1: vec2f = floor(s1);
    var f1: vec2f = fract(s1) - vec2f(0.5);
    var h1: f32 = hashCell(vec2i(i1));
    if (h1 > 0.72) {
        var j1: vec2f = (vec2f(hashCell(vec2i(i1 + vec2f(3.7))), hashCell(vec2i(i1 + vec2f(9.2)))) - vec2f(0.5)) * 0.68;
        var tw: f32 = 0.80 + 0.20 * sin(t * 2.0 + h1 * 47.0);
        var st: f32 = exp(-dot(f1 - j1, f1 - j1) * 175.0) * smoothstep(0.81, 0.998, h1) * tw;
        var stCol: vec3f = mix(vec3f(0.76, 0.90, 1.24), vec3f(1.24, 0.98, 0.74), fract(h1 * 19.0));
        sky += stCol * st * 1.52 * sBoost;
    }

    var s2: vec2f = vec2f(az * 132.0, el * 132.0);
    var i2: vec2f = floor(s2);
    var f2: vec2f = fract(s2) - vec2f(0.5);
    var h2: f32 = hashCell(vec2i(i2 + vec2f(41.0, 17.0)));
    if (h2 > 0.68) {
        var j2: vec2f = (vec2f(hashCell(vec2i(i2 + vec2f(5.1))), hashCell(vec2i(i2 + vec2f(12.8)))) - vec2f(0.5)) * 0.64;
        var st2: f32 = exp(-dot(f2 - j2, f2 - j2) * 155.0) * smoothstep(0.68, 0.99, h2) * (0.38 + 1.05 * band);
        sky += vec3f(0.86, 0.92, 1.12) * st2 * 0.81 * sBoost;
    }
    var fine: vec2f = vec2f(az,el)*271.0;
    var h: f32 = hashCell(vec2i(floor(fine)));
    var point: vec2f = fract(fine)-vec2f(0.5);
    var star: f32 = smoothstep(0.819,0.986,h)*exp(-dot(point,point)*36.0);
    return sky*(0.71+0.44*noise2(fine*0.571))+vec3f(0.19,0.27,0.43)*star*(band+0.16)*sBoost;
}
fn galaxy(rd: vec3f, t: f32) -> vec3f {
    var sBoost: f32 = 0.42 + 1.18 * sat(uniforms.starlight);
    var elev: f32 = sat(rd.y);
    var sky: vec3f = mix(vec3f(0.002, 0.004, 0.013), vec3f(0.002, 0.007, 0.017), pow(elev, 0.72));

    var az: f32 = atan2(rd.x, max(rd.z, 0.001));
    var el: f32 = asin(clamp(rd.y, -1.0, 1.0));
    var amount: f32 = departure();
    if (amount==0.0) { return skyChart(sky,az,el,t,sBoost); }
    var source: vec3f = sky;
    if (amount<1.0) { source = skyChart(sky,az,el,t,sBoost); }
    var longitude: f32 = 0.0;
    var radius: f32 = length(rd.xz);
    if (radius>0.00001) { longitude = atan2(rd.x,rd.z); }
    var cap: f32 = smoothstep(0.85,1.05,el);
    var low: vec3f = sky;
    if (cap<1.0) {
        low = skyChart(sky,longitude,el,t,sBoost);
        if (abs(longitude)>PI-0.03) {
            var other: vec3f = skyChart(sky,longitude-sign(longitude)*TAU,el,t,sBoost);
            low = mix(low,other,0.5*smoothstep(PI-0.03,PI,abs(longitude)));
        }
    }
    if (cap>0.0) {
        var pole: vec2f = rd.xz*((0.5*PI-el)/max(0.00001,radius));
        low = mix(low,skyChart(sky,pole.x,1.45-pole.y,t,sBoost),cap);
    }
    return mix(source,low,amount);
}

// The slit and the clockwork drive rotate with the polar mount.
// Trace the lattice at the inside and outside radius of each rib.
fn roof(eye: vec3f, ray: vec3f) -> vec4f {
    var center: vec3f = vec3f(0.0,4.759,0.0);
    var rel: vec3f = eye-center;
    var side: vec3f = tangentAt(meridian());
    var b: f32 = dot(rel,ray);
    var c: f32 = dot(rel,rel);
    var t: f32 = -b+sqrt(max(0.0,b*b-c+64.0));
    var radius: f32 = 8.0;
    var p: vec3f = rel+ray*t;
    var az: f32 = 0.0;
    var lat: f32 = 0.0;
    var rib: f32 = 0.0;
    var seam: f32 = 0.0;
    var slit: f32 = 0.0;
    var flange: f32 = 0.0;
    for (var j: i32 = 0; j<3; j++) {
        radius = 7.727+0.137*f32(j);
        t = -b+sqrt(max(0.0,b*b-c+radius*radius));
        p = rel+ray*t;
        slit = abs(dot(side,p))-1.403;
        az = atan2(p.x,p.z+0.00001)-meridian();
        lat = asin(clamp(p.y/radius,-1.0,1.0));
        var pitch: f32 = max(0.061,length(p.xz))*TAU/32.0;
        var x: f32 = (fract(az*32.0/TAU+0.5)-0.5)*pitch;
        var z: f32 = lat*radius;
        var diagonal: f32 = abs(abs(fract(z/0.493)-0.5)*0.381-abs(x));
        rib = abs(x);
        seam = abs(fract(z/1.492)-0.5)*1.492;
        if (slit>=0.0 && slit<0.194) { flange = 1.0; break; }
        if (slit<0.0) { continue; }
        if (j==0 && (rib<0.036 || (diagonal<0.021 && abs(x)<0.18 && abs(wrapMod(az+PI/8.0,PI/4.0)-PI/8.0)<0.07))) { break; }
        if (j==1 && (rib<0.078 || seam<0.037)) { break; }
    }
    if (slit<0.0) { return vec4f(galaxy(ray,clockPhase()),41.0); }
    var n: vec3f = -p/radius;
    var uv: vec2f = vec2f(az*11.0,lat*19.0);
    var stain: f32 = fbm(uv+vec2f(3.17,0.63));
    var oxide: f32 = noise2(uv*41.0);
    var longitude: f32 = az+meridian();
    if (abs(longitude)>PI-0.2) {
        var across: vec2f = uv-vec2f(sign(longitude)*TAU*11.0,0.0);
        var join: f32 = 0.5*departure()*smoothstep(PI-0.2,PI,abs(longitude));
        stain = mix(stain,fbm(across+vec2f(3.17,0.63)),join);
        oxide = mix(oxide,noise2(across*41.0),join);
    }
    var wear: f32 = 0.28+0.92*stain+0.37*oxide;
    var lower: f32 = exp(-abs(p.y)*0.81);
    var lamplight: f32 = exp(-abs(p.y)*0.54)*pow(sat(0.5-0.5*cos((az+meridian())*16.0)),6.0);
    var windowLight: f32 = 0.462+0.91*exp(-slit*0.671)+0.111*cos(az*3.0);
    var diffuse: vec3f = vec3f(0.113,0.091,0.071)*wear;
    var light: vec3f = vec3f(0.547,0.603,0.694)*uniforms.starlight*windowLight+lampPower()*(0.12+0.36*lower+0.61*lamplight);
    var ao: f32 = (0.27+0.73*smoothstep(0.021,0.26,rib))*(0.61+0.39*smoothstep(0.0,0.12,seam));
    var color: vec3f = light*diffuse*ao*(0.67+0.61*stain);
    var bolt: f32 = length(vec2f(rib,wrapMod(lat*radius+0.107,0.214)-0.107));
    if (radius<7.99) {
        color = vec3f(0.037,0.029,0.031)*wear*light;
        color += vec3f(0.047,0.052,0.058)*(1.0-smoothstep(0.011,0.026,bolt));
        color += vec3f(0.033,0.031,0.028)*exp(-sq((rib-0.034)*133.0));
    }
    if (flange>0.5) {
        var stud: f32 = length(vec2f(slit-0.117,wrapMod(lat*radius+0.135,0.27)-0.135));
        var rail: f32 = min(abs(slit-0.02),abs(slit-0.171));
        color = vec3f(0.21,0.236,0.287)*(0.21+0.53*wear)*(0.39+0.61*uniforms.starlight);
        color += vec3f(0.41,0.55,0.831)*exp(-sq(116.0*rail));
        color *= 0.13+0.87*smoothstep(0.024,0.043,stud);
    }
    return vec4f(color,t);
}
// The back of each alcove carries a celestial map or timber bookshelves.
fn library(p: vec3f, x: f32, bay: f32) -> vec3f {
    var y: f32 = p.y;
    var uv: vec2f = vec2f(x,y);
    var picture: f32 = chartBay(bay);
    var varnish: f32 = noise2(uv*vec2f(73.0,4.0))+0.54*noise2(uv*vec2f(147.0,1.74));
    var oak: vec3f = vec3f(0.238,0.093,0.039)*(0.44+0.61*varnish);
    var color: vec3f = vec3f(0.022,0.021,0.026);
    if (y<1.098) {
        var field: f32 = abs(wrapMod(x+0.294,0.588)-0.294);
        var raised: f32 = min(0.219-field,0.334-abs(y-0.571));
        var knob: f32 = length(vec2f(field-0.164,y-0.81));
        color = oak*(0.431+0.371*smoothstep(-0.083,-0.053,raised));
        color += vec3f(0.227,0.099,0.054)*exp(-sq(raised*57.0));
        color *= 1.0-0.793*exp(-sq((raised+0.025)*81.0));
        color += vec3f(0.611,0.388,0.184)*(1.0-smoothstep(0.014,0.026,knob));
        if (y<0.134 || y>1.027) { color = oak*1.13; }
    } else if (y<2.591 && picture<0.5) {
        var wood: vec2f = vec2f(x/0.621,(y-1.09)/0.368);
        var seam: vec2f = abs(fract(wood)-vec2f(0.5));
        var u: f32 = x*14.47+0.49*floor(wood.y);
        var key: f32 = hashCell(vec2i(vec2f(floor(u),floor(wood.y))+vec2f(bay)));
        var r: f32 = hashCell(vec2i(vec2f(floor(u)+bay*17.0,floor(wood.y))));
        var h: f32 = fract(wood.y);
        var edge: f32 = fract(u);
        if (r>0.274 && h<0.41+0.469*r && edge>0.12) {
            var leather: vec3f = mix(vec3f(0.049,0.116,0.082),vec3f(0.337,0.116,0.041),key);
            if (key<0.174) { leather = vec3f(0.038,0.061,0.137); }
            if (key>0.812) { leather = vec3f(0.249,0.034,0.033); }
            color = 0.43*leather*(0.431+0.94*r)*(0.56+0.48*sin(edge*PI));
            color += vec3f(0.22,0.146,0.066)*(1.0-smoothstep(0.011,0.041,abs(h-0.219)));
        }
        if (seam.x>0.456 || seam.y>0.437) { color = oak; }
        if (seam.x>0.486 || seam.y>0.486) { color *= 1.151; }
    } else if (picture>0.5) {
        var q: vec2f = uv-vec2f(0.0,1.941);
        var frame: f32 = max(abs(q.x)-0.812,abs(q.y)-0.536);
        if (frame<0.0) {
            var globe: f32 = length(vec2f(abs(q.x)-0.362,q.y));
            var dial: f32 = min(abs(globe-0.33),abs(globe-0.289));
            var arcs: vec2f = abs(fract(q*vec2f(8.5,7.5)+vec2f(0.61*q.y*q.y,0.07*q.x))-vec2f(0.5));
            var marks: f32 = max(exp(-sq(dial*133.0)),smoothstep(0.48,0.493,max(arcs.x,arcs.y)));
            color = mix(vec3f(0.39,0.28,0.156),vec3f(0.019,0.038,0.047),step(2.0,wrapMod(bay,4.0)));
            var ink: vec3f = mix(vec3f(0.084,0.061,0.039),vec3f(0.251,0.197,0.093),step(2.0,wrapMod(bay,4.0)));
            color = mix(color,ink,0.61*marks);
            color *= 0.59+0.76*fbm(uv*11.0);
        }
        if (abs(frame)<0.063) { color = vec3f(0.451,0.237,0.081)*(0.413+0.614*cos(frame*107.0)); }
    }
    if (y>=2.57) {
        var center: vec2f = uv-vec2f(0.0,2.997);
        var gear: f32 = abs(length(center)-0.269);
        var star: f32 = abs(sin(atan2(center.x,center.y+0.00001)*4.0))*length(center);
        if (gear<0.018 || (star<0.036 && length(center)<0.356)) { color = vec3f(0.089,0.054,0.021); }
    }
    return color;
}

// Concentric courses of carved stone are cut by vaults in each bay.
fn arcade(eye: vec3f, ray: vec3f) -> vec4f {
    var d: f32 = 0.0;
    var arch: f32 = 0.0;
    var bay: f32 = 0.0;
    var x: f32 = 0.0;
    var r: f32 = 0.0;
    var p: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<=6; j++) {
        r = 7.467+f32(j)*0.093;
        if (j==6) { r = 8.27; }
        d = wallExit(eye,ray,r);
        p = eye+d*ray;
        var u: f32 = atan2(p.x,p.z)*16.0/TAU;
        bay = floor(u+0.5);
        x = (u-bay)*r*TAU/16.0;
        if (bay==8.0) { bay = -8.0; }
        arch = length(vec2f(x,max(0.0,p.y-2.392)));
        if (arch>1.158+0.132*exp(-sq((f32(j)-0.15)*0.81))) { break; }
        if (p.y<1.096 && j==3) { break; }
    }
    var n: vec3f = -normalize(vec3f(p.x,0.0,p.z));
    var oxide: f32 = patina(p);
    var rise: f32 = abs(p.y-2.412);
    var light: vec3f = incident(p,n);
    var stone: vec3f = vec3f(0.296,0.251,0.201)*(0.53+0.74*oxide+0.37*noise2(p.xz*1.19+vec2f(p.y)));
    var cover: f32 = sat(2.31*(4.162-p.y))*sat(3.7*p.y);
    var base: vec3f = stone*(0.31+0.69*cover);
    if (r>8.0 || (r>7.69 && p.y<1.096 && arch<1.158)) {
        base = library(p,x,bay)*(0.72+0.38*oxide);
        light *= 0.441+0.41*exp(-sq((p.y-1.41)*1.38));
        if (p.y>1.12) { light += lampPower()*(0.263+0.947*exp(-sq((p.y-2.32)*3.72)-sq(x*1.53))); }
    } else {
        var joint: f32 = abs(wrapMod(p.y,0.531)-0.261);
        if (p.y>2.39) { joint = abs(wrapMod(atan2(x,p.y-2.388),0.19634954)-0.09817); }
        base *= 0.421+0.579*smoothstep(0.0,0.008,joint);
        var ring: f32 = min(abs(arch-1.189),abs(arch-1.311));
        base *= 0.73+0.33*smoothstep(0.0,0.061,ring)+0.39*exp(-sq((ring-0.029)*82.0));
        if (rise<0.126 || p.y<0.214) {
            base *= 0.71+0.36*cos(3.0+63.0*rise);
        }
        if (arch>1.324 && p.y>2.64) {
            var corner: vec2f = vec2f(abs(x)-1.302,p.y-3.761);
            var scroll: f32 = abs(length(corner)-0.129);
            base *= 0.21+0.08*exp(-sq(scroll*39.0));
        }
        if (r>7.61) { base *= 0.56; }
    }
    var lamp: vec3f = lampSite(p);
    var edge: f32 = length(p-lamp);
    var color: vec3f = base*light*(0.68+0.34*oxide);
    color += lampPower()*0.318*exp(-sq(edge*1.94));
    return vec4f(color,d);
}
fn gallery(eye: vec3f, ray: vec3f) -> vec4f {
    var d: f32 = wallExit(eye,ray,6.724);
    var p: vec3f = eye+d*ray;
    var a: f32 = atan2(p.x,p.z);
    var n: vec3f = -normalize(vec3f(p.x,0.0,p.z));
    var x: f32 = abs(wrapMod(a*256.0/TAU+0.5,1.0)-0.5)*0.164;
    var post: f32 = abs(wrapMod(a*32.0/TAU+0.5,1.0)-0.5);
    var h: f32 = p.y-4.33;
    var y: f32 = abs(h-0.487);
    var landing: f32 = abs(abs(a)-0.582);
    var thickness: f32 = 0.009+0.013*exp(-sq((y-0.264)*53.0))+0.021*exp(-sq(post*27.0));
    if (h>=-0.248 && h<=1.031 && (landing>0.132 || h<0.0)) {
        var band: f32 = min(abs(h-0.881),abs(h-0.113));
        if (x<thickness || band<0.021 || h>0.964 || h<0.021) {
            var bright: f32 = step(0.964,h);
            var gleam: f32 = exp(-sq((x-0.007)*137.0));
            var color: vec3f = vec3f(0.008,0.008,0.011)+vec3f(0.084,0.084,0.091)*gleam;
            if (h<0.0) { color = vec3f(0.021,0.019,0.019)*(0.796+0.58*patina(p)+0.36*cos(82.0*h)); }
            color += vec3f(0.046,0.039,0.029)*bright;
            color *= 0.81+0.67*patina(p);
            return vec4f(color,d);
        }
    }
    if (p.y<4.082 && ray.y>0.0) {
        var underside: f32 = (4.082-eye.y)/ray.y;
        var q: vec3f = eye+ray*underside;
        var r: f32 = length(q.xz);
        var az: f32 = atan2(q.x,q.z);
        if (r>6.724 && r<7.95 && abs(abs(az)-0.582)>0.129) {
            var b: f32 = fract(az*32.0/TAU+0.5);
            var timber: vec3f = vec3f(0.072,0.032,0.013)*(0.34+0.79*noise2(vec2f(az*74.0,r*3.21)));
            timber *= 0.19+0.81*smoothstep(0.063,0.073,abs(b-0.5));
            timber *= (vec3f(0.191,0.146,0.129)+incident(q,vec3f(0.0,-1.0,0.0)))*(1.0-0.57*smoothstep(6.71,7.91,r));
            return vec4f(timber,underside);
        }
    }
    var wall: f32 = wallExit(eye,ray,7.485);
    var q: vec3f = eye+ray*wall;
    if (q.y<4.087) { return arcade(eye,ray); }
    if (q.y<4.972) {
        var phi: f32 = atan2(q.x,q.z);
        var s: f32 = abs(fract(phi*16.0/TAU)-0.5);
        var spot: f32 = exp(-sq(s*9.8)-sq((q.y-4.813)*3.79));
        var base: vec3f = vec3f(0.112,0.098,0.091)*(0.73+0.68*patina(q)+0.31*cos(46.0*q.y));
        return vec4f(base+lampPower()*spot*0.208,wall);
    }
    return roof(eye,ray);
}
// Fold the primary at the polished plane only after all foreground
// intersections. Share the same shading path and geometry on either side.
// Intersect the wall cylinder and the upper dome before tracing the interior.
fn roomEntry(eye: vec3f, ray: vec3f) -> f32 {
    var h: f32 = 4.972;
    var rel: vec3f = eye-vec3f(0.0,4.759,0.0);
    var dome: f32 = 7.72*7.72;
    var ring: f32 = 7.45*7.45;
    if (eye.y>=0.0 && eye.y<=h && dot(eye.xz,eye.xz)<=ring) { return 0.0; }
    if (eye.y>=h && dot(rel,rel)<=dome) { return 0.0; }
    var best: f32 = 1e5;
    var b: f32 = dot(rel,ray);
    var delta: f32 = b*b-dot(rel,rel)+dome;
    if (delta>0.0) {
        var nearSphere: f32 = -b-sqrt(delta);
        if (nearSphere>=0.0 && eye.y+nearSphere*ray.y>=h) { best = nearSphere; }
    }
    var a: f32 = dot(ray.xz,ray.xz);
    b = dot(eye.xz,ray.xz);
    delta = b*b+a*(ring-dot(eye.xz,eye.xz));
    if (a>0.00000001 && delta>0.0) {
        var nearWall: f32 = (-b-sqrt(delta))/a;
        var y: f32 = eye.y+nearWall*ray.y;
        if (nearWall>=0.0 && y>=0.0 && y<=h) { best = min(best,nearWall); }
    }
    if (ray.y>0.000001) {
        if (eye.y<0.0) {
            var bottom: f32 = -eye.y/ray.y;
            var q: vec2f = eye.xz+bottom*ray.xz;
            if (dot(q,q)<ring) { best = min(best,bottom); }
        }
        if (eye.y<h) {
            var lip: f32 = (h-eye.y)/ray.y;
            var q: vec3f = rel+lip*ray;
            if (dot(q,q)<=dome) { best = min(best,lip); }
        }
    }
    return best+0.0001;
}
fn walkDepth(eye: vec3f, ray: vec3f) -> f32 {
    if (eye.y<=4.33 || ray.y>=-0.000001) { return 100.0; }
    var d: f32 = (4.33-eye.y)/ray.y;
    var p: vec2f = eye.xz+d*ray.xz;
    var r: f32 = length(p);
    if (r<6.724 || r>7.485 || abs(abs(atan2(p.x,p.y))-0.582)<0.129) { return 100.0; }
    return d;
}
fn upperWalk(q: vec3f, d: f32) -> vec4f {
    var a: f32 = atan2(q.x,q.z);
    var r: f32 = length(q.xz);
    var grain: vec2f = vec2f(fract(a/TAU)*256.0,r*3.21);
    var plank: f32 = abs(fract(a*128.0/TAU+0.5)-0.5);
    var timber: vec3f = vec3f(0.121,0.062,0.029)*(0.54+0.79*noise2(grain));
    timber *= (0.33+0.67*smoothstep(0.011,0.049,plank))*(1.0-0.61*smoothstep(6.97,7.48,r));
    return vec4f(timber*(vec3f(0.37,0.32,0.29)+incident(q,vec3f(0.0,1.0,0.0))),d);
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    if (rigChanged()) {
        ray = rotateMount(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),eye);
        eye = mount(eye);
    }
    var entry: f32 = 0.0;
    if (rigChanged()) {
        entry = roomEntry(eye,ray);
        if (entry>50000.0) { return vec4f(0.0); }
        eye += ray*entry;
    }
    var deck: f32 = walkDepth(eye,ray);
    var floorT: f32 = eye.y/max(0.00001,-ray.y);
    var limit: f32 = 43.0;
    if (ray.y<0.0 && floorT<wallExit(eye,ray,7.45)) { limit = floorT; }
    limit = min(deck,limit);
    var hit: vec2f = closest(eye,ray,uv,0,0.0,limit);
    var mirrored: bool = hit.y<0.0 && limit<31.0 && limit<deck;
    if (mirrored) {
        eye.y = -eye.y;
        ray.y = -ray.y;
        hit = closest(eye,ray,uv,48,limit,43.0);
    }
    var p: vec3f = eye+ray*hit.x;
    var front: vec4f = vec4f(0.0,0.0,0.0,100.0);
    if (hit.y<0.0 || length(p.xz)>6.713) { front = gallery(eye,ray); }
    if (!mirrored && deck<front.w) { front = upperWalk(eye+ray*deck,deck); }
    if (hit.y>=0.0 && hit.x<front.w+0.001) {
        front = vec4f(metal(p,ray,i32(hit.y)),hit.x);
    }
    var col: vec3f = front.rgb;
    if (front.w<32.0) {
        var point: vec3f = eye+ray*front.w;
        var moon: f32 = skylightAt(point);
        var center: f32 = 1.0-smoothstep(1.731,3.91,length(point.xz));
        col *= vec3f(0.823,0.836,0.864)+(0.263+0.41*center)*moon*vec3f(0.73,0.851,1.0);
    }
    if (mirrored) { return vec4f(col,-(limit+entry)); }
    return vec4f(max(col,vec3f(0.0)),front.w+entry);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
