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
    shutter: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var poseTex: texture_2d<f32>;
@group(0) @binding(3) var boundsTex: texture_2d<f32>;
@group(0) @binding(4) var solarTex: texture_2d<f32>;
@group(0) @binding(5) var landTex: texture_2d<f32>;
@group(0) @binding(6) var binsTex: texture_2d<f32>;
@group(0) @binding(7) var vaporTex: texture_2d<f32>;

@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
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
fn binFrame(p: vec3f) -> vec3f {
    var v: vec3f = p.x*viewMatrix[0].xyz+p.y*viewMatrix[1].xyz-p.z*viewMatrix[2].xyz;
    return vec3f(v.xy,-v.z);
}
fn camera() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.373*(uniforms.travel-0.5)-0.19,1.564+0.357*(uniforms.altitude-0.5)+0.019*cos(4.0*t),0.811*(uniforms.approach-0.5)-0.241);
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.0);
}


fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var tall: f32 = 1.0-smoothstep(0.61,1.42,uniforms.resolution.x/uniforms.resolution.y);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.006*sin(2.0*t));
    var yz: vec2f = turn(vec2f(film.y,0.929-0.052*tall),-0.152-0.021*cos(t+0.69)-0.09*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.031-0.021*(uniforms.travel-0.5)+0.143*tall);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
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

fn roundover(kind: f32) -> f32 {
    if (kind==4.0) { return 0.019; }
    if (kind==3.0) { return 0.063; }
    return 0.115;
}
// Bevel the fired clay at the rim. Intersect sloping sides of the earthen towers.
fn masonry(o: vec3f, d: vec3f, e: vec3f, span: vec2f, key: f32) -> vec2f {
    var bounds: vec2f = span;
    var r: f32 = roundover(floor(key));
    var slope: f32 = 0.0;
    if (key<2.0 || key>=14.0) { slope = 0.037*min(min(e.x,e.z)/e.y,1.0); }
    for (var k: i32 = 0; k<2; k++) {
        var s: f32 = 2.0*f32(k)-1.0;
        var a: vec3f = vec3f(o.y+s*o.x,o.y+s*o.z,o.x+s*o.z);
        var b: vec3f = vec3f(d.y+s*d.x,d.y+s*d.z,d.x+s*d.z);
        var l: vec3f = vec3f(e.y+e.x,e.y+e.z,e.x+e.z)-vec3f(r);
        var inv: vec3f = reciprocal(b);
        var enter: vec3f = (-l-a)*inv;
        var exitT: vec3f = (l-a)*inv;
        var nearT: vec3f = min(enter,exitT);
        var farT: vec3f = max(enter,exitT);
        bounds = vec2f(max(bounds.x,max(nearT.x,max(nearT.y,nearT.z))),min(bounds.y,min(farT.x,min(farT.y,farT.z))));
        if (slope>0.0) {
            var dw: vec2f = s*d.xz+vec2f(slope*d.y);
            var dist: vec2f = (e.xz-s*o.xz-vec2f(slope*(o.y+e.y)))*reciprocal(vec3f(dw,1.0)).xy;
            if (dw.x<0.0) { bounds.x = max(bounds.x,dist.x); } else { bounds.y = min(bounds.y,dist.x); }
            if (dw.y<0.0) { bounds.x = max(bounds.x,dist.y); } else { bounds.y = min(bounds.y,dist.y); }
        }
    }
    return bounds;
}
fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var along: vec3f = ray;
    if (moved) { along = binFrame(ray); }
    var slope: vec2f = along.xy/max(vec2f(0.000001),abs(along.xy)+vec2f(max(along.z,0.0)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    if (row == 64) { cell = sunCell; }
    for (var g: i32 = 0; g<20; g++) {
        if (!moved && g>=10) { break; }
        if (g==12 || g==19) { continue; }
        // Later groups start beyond the foreground stalls, terraces and keep.
        // A closer solid already masks the whole remaining depth interval.
        if (!moved && row==0 && ray.z>0.0 && g>=3) {
            var z: f32 = eye.z+ray.z*best.x;
            if (z<3.61 || (g>=5 && z<5.37) || (g>=7 && z<16.71) || (g>=8 && z<37.41) || (g==9 && z<47.61)) { break; }
        }
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
        if (along.z<=0.0 && row<64) { bits = vec4f(16777215.0); }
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
                var slab: vec2f = clipSlabs(o,d,vec3f(u.w,v.w,w.w),vec2f(-1000.0,1000.0));
                if (slab.x>=min(slab.y,best.x)) { continue; }
                if (center.w<5.0 || center.w>=14.0 || floor(center.w)==8.0) {
                    slab = masonry(o,d,vec3f(u.w,v.w,w.w),slab,center.w);
                }
                // A thin curved sheet with deep cuts between the palm leaflets.
                if (floor(center.w)==10.0) {
                    var dim: vec3f = vec3f(u.w,v.w,w.w);
                    var a: vec3f = o/dim;
                    var b: vec3f = d/dim;
                    var aa: f32 = 0.89*b.y*b.y;
                    var bb: f32 = 0.89*a.y*b.y-0.5*b.z;
                    var cc: f32 = 0.89*(a.y*a.y-1.0)-a.z;
                    var disc: f32 = bb*bb-aa*cc;
                    if (disc<=0.0) { continue; }
                    var safe: f32 = -bb-(step(0.0,bb)*2.0-1.0)*sqrt(disc);
                    for (var root: i32 = 0; root<2; root++) {
                        var dist: f32 = safe/max(0.00000001,aa);
                        if (root==1) { dist = cc/safe; }
                        if (dist<=start || dist>=best.x || dist<slab.x-0.001 || dist>slab.y+0.001) { continue; }
                        var pt: vec3f = (o+dist*d)/dim;
                        var cut: f32 = 1.0-sq(pt.y);
                        var rib: f32 = fract(11.271*pt.y-1.431*abs(pt.x)+0.079*sin(17.0*pt.y));
                        if (center.w>=10.81) { cut *= 0.151+0.849*smoothstep(0.063,0.407,rib); }
                        if (sq(pt.x)<cut) { best = vec3f(dist,f32(i),0.007); }
                    }
                    continue;
                }
                if (center.w>=9.0 && center.w<12.0) {
                    var extent: vec3f = vec3f(u.w,v.w,w.w);
                    var a: vec3f = o/extent;
                    var b: vec3f = d/extent;
                    var aa: f32 = max(0.0000001,dot(b,b));
                    var mid: f32 = -dot(a,b)/aa;
                    var radial: vec3f = a+mid*b;
                    var gap: f32 = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/aa);
                    slab = vec2f(mid-dt,mid+dt);
                }
                if (center.w>=12.0 && center.w<14.0) {
                    var aa: f32 = dot(d.xz,d.xz);
                    var mid: f32 = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    var radial: vec2f = o.xz+mid*d.xz;
                    var gap: f32 = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/max(0.0000001,aa));
                    slab = vec2f(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3f(slab.x,f32(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(-0.51,0.217,1.0)); }
fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}
fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let f = textureSampleLevel(vaporTex,fieldSampler,(coord+vec2f(0.5))/520.0,0.0);
    return mix(f.xz,f.yw,fract(q.z));
}
// Sheared cellular folds in the lower deck and a faster ragged underlayer.
fn deck(p: vec3f) -> f32 {
    var uv: vec3f = p*vec3f(0.193,0.373,0.217)+vec3f(0.579,0.413,0.769);
    var base: vec2f = volumeAt(uv+vec3f(0.171,0.0,-0.117)*p.y);
    var scud: vec2f = volumeAt(uv*3.27+vec3f(0.134*base.x,0.0,-0.091*base.x));
    var center: f32 = 1.49+0.28*(base.x-0.5);
    var depth: f32 = 0.457+0.66*base.x;
    var loft: f32 = 1.0-sq((p.y-center)/depth);
    return sat(0.71*loft+2.77*(base.x-0.511)+0.81*(scud.x-0.51)+0.021*base.y);
}

// Integrate storm cells along each camera ray. The low break reveals direct sun below the rain shelf.
fn ridgeChart(ray: vec3f, cutoff: f32, side: f32) -> vec2f {
    var horizontal: f32 = length(ray.xz);
    if (horizontal < 0.00001) { return vec2f(0.0,ray.y/cutoff); }
    if (!moved || ray.z>=0.40848744*horizontal) { return ray.xy/max(cutoff,ray.z); }
    var angle: f32 = atan2(abs(ray.x),ray.z);
    var u: f32 = angle-1.15;
    var span: f32 = tan(1.15)+1.2*u+(1.0/sq(cos(1.15))-1.2)*0.15*(1.0-exp(-u/0.15));
    var magnify: f32 = 1.1+(1.0/cos(1.15)-1.1)*exp(-u*4.0);
    var east: f32 = 1.0;
    if (ray.x<0.0) { east = -1.0; }
    return vec2f(span*east*side,ray.y/max(cutoff,horizontal/magnify));
}
fn rainShelf(rd: vec3f, side: f32) -> vec4f {
    var slope: vec2f = ridgeChart(rd,0.08,side);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var el: f32 = max(0.0,rd.y);
    var az: f32 = slope.x;
    var mu: f32 = sat(dot(sun(),rd));
    var gap: f32 = exp(-sq((az+0.487)*3.091));
    var falloff: f32 = exp(-sq((slope.y-0.213)*10.721));
    var rag: f32 = fbm(slope*vec2f(12.371,36.61)+vec2f(0.517*cos(t),0.343*sin(t)));
    var lace: f32 = fbm(slope*vec2f(31.17,57.23)+vec2f(2.713*rag,0.651*sin(t)));
    var light: f32 = gap*falloff*(0.281+1.319*lace);
    var phase: f32 = 0.081/pow(1.4489-1.34*mu,1.5);
    var sky: vec3f = mix(vec3f(0.361,0.411,0.449),vec3f(0.034,0.134,0.197),sat(slope.y*1.793));
    sky += vec3f(2.11,0.686,0.077)*light*(0.21+1.21*rag);
    sky += vec3f(3.21,1.61,0.34)*gap*exp(-sq((slope.y-0.216)*45.9));
    var tau: f32 = 1.0;
    var clouds: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<14; i++) {
        var s: f32 = (f32(i)+0.5)/14.0;
        var dist: f32 = (0.488+1.881*s)/(el+0.03);
        var q: vec3f = rd*dist+vec3f(0.211*sin(t),0.0,0.173*cos(t));
        var rho: f32 = deck(q);
        if (rho<=0.001) { continue; }
        var d: f32 = 0.653*deck(q+sun()*0.213)+0.347*deck(q+sun()*0.61);
        var shield: f32 = exp(-4.71*d-0.93*rho);
        var stepA: f32 = 1.0-exp(-rho*0.811/(0.11+el));
        var ambient: vec3f = mix(vec3f(0.009,0.043,0.064),vec3f(0.327,0.503,0.673),sat(0.36+0.77*(q.y-1.21)-0.471*rho));
        var gold: vec3f = vec3f(1.0,0.443,0.179)*(0.046+0.297*phase)*shield*(0.293+gap);
        clouds += tau*stepA*(ambient+gold+vec3f(0.037,0.084,0.103)*shield);
        tau *= 1.0-stepA;
        if (tau<0.007) { break; }
    }
    var torn: f32 = 0.131*(rag-0.5)+0.17*(fbm(slope*vec2f(3.2,11.7))-0.5);
    var lid: f32 = smoothstep(0.127,0.183,slope.y-0.113*gap+torn);
    var skyField: vec3f = mix(sky,clouds+tau*sky,lid);
    skyField += vec3f(0.961,0.316,0.073)*light*lid;
    return vec4f(skyField*(0.293+0.613*rag+0.551*lace),1.0);
}
fn foothills(eye: vec3f, ray: vec3f, side: f32) -> vec3f {
    var sky: vec3f = rainShelf(ray,side).rgb;
    var dir: vec2f = ridgeChart(ray,0.09,side);
    var slit: f32 = exp(-sq((dir.x+0.51)*3.719));
    for (var k: i32 = 0; k < 4; k++) {
        var layer: f32 = f32(k);
        var farZ: f32 = 143.0-21.0*layer;
        var a: vec2f = (eye.xy+dir*(farZ-eye.z))/farZ;
        var x: f32 = a.x*(6.1+layer*0.881)+61.71*layer;
        var peak: f32 = fbm(vec2f(x,8.23+layer));
        var h: f32 = 0.087+0.137*peak-0.043*layer;
        var below: f32 = h-a.y;
        if (below > 0.0) {
            var crag: f32 = fbm(vec2f(12.0*x,21.0*below+32.0*peak));
            var ridgeCol: vec3f = vec3f(0.159,0.107,0.089)*(0.389+1.13*crag);
            var hazeCol: vec3f = mix(vec3f(0.23,0.29,0.336),vec3f(0.891,0.419,0.17),slit);
            sky = mix(ridgeCol,hazeCol,0.1+(3.0-layer)*0.136+0.221*sat(below*11.0));
        }
    }
    return sky;
}
fn horizon(eye: vec3f, ray: vec3f) -> vec3f {
    var base: vec3f = foothills(eye,ray,1.0);
    if (moved && ray.z<0.0 && abs(ray.x)<-0.2*ray.z) {
        var weight: f32 = 0.5*(1.0-smoothstep(0.0,-0.2*ray.z,abs(ray.x)));
        return mix(base,foothills(eye,ray,-1.0),weight);
    }
    return base;
}

fn gritAt(q: vec2f) -> vec4f {
    var s: vec2f = q*512.0;
    var i: vec2i = vec2i(floor(fract(q)*512.0));
    var j: vec2i = (i+vec2i(1)) & vec2i(511);
    var f: vec2f = fract(s);
    var a: vec4f = mix(textureLoad(landTex,i,0),textureLoad(landTex,vec2i(j.x,i.y),0),f.x);
    var b: vec4f = mix(textureLoad(landTex,vec2i(i.x,j.y),0),textureLoad(landTex,j,0),f.x);
    return mix(a,b,f.y);
}

fn star(uv: vec2f, blur: f32) -> f32 {
    var a: vec2f = abs(uv);
    var b: vec2f = abs(vec2f(uv.x+uv.y,uv.x-uv.y))*0.707107;
    var shaft: f32 = abs(min(min(a.x,a.y),min(b.x,b.y)));
    var border: f32 = min(max(a.x,a.y),max(b.x,b.y));
    var bar: f32 = min(shaft,abs(border-0.381));
    var diamond: f32 = abs(max(max(a.x,a.y),max(b.x,b.y))-0.313);
    var spoke: f32 = abs(shaft-0.119);
    return smoothstep(0.009,0.043+blur,min(min(diamond,bar),spoke));
}

// Rain on each exposed stone tread. The light streak runs through the lantern's reflected position.
fn pavement(p: vec3f, ray: vec3f, n: vec3f, local: vec3f, extent: vec3f, t: f32, lit: f32) -> vec3f {
    var uv: vec2f = vec2f(p.x,p.z+p.y*0.711);
    var s: vec4f = gritAt(uv*0.214);
    var f: vec4f = gritAt(uv*0.791);
    var joint: f32 = abs(fract(p.x*1.369+0.31*floor(p.z*2.21)+s.y*0.017)-0.5);
    var nosing: f32 = 1.0-smoothstep(0.008,0.054,min(extent.y-local.y,extent.z+local.z));
    var puddle: f32 = smoothstep(0.35,0.654,s.x*0.71+f.x*0.29+0.137);
    var grid: vec2f = p.xz*2.14;
    var drop: f32 = hashCell(vec2i(floor(grid)));
    var cycle: f32 = fract(4.0*fract(uniforms.time)+drop);
    var dp: vec2f = fract(grid)-vec2f(0.5);
    var dist: f32 = length(dp);
    var ring: f32 = sin(114.0*dist-47.0*cycle)*exp(-sq((dist-cycle*0.439)*14.0))*(1.0-cycle);
    var tilt: vec2f = (s.yz+0.461*f.yz)*(0.29-0.211*puddle)+dp*0.19*ring;
    var normal: vec3f = normalize(n+vec3f(tilt.x,0.167*nosing,tilt.y));
    var fres: f32 = 0.041+0.959*pow(1.0-sat(-dot(normal,ray)),3.2);
    var mud: vec3f = mix(vec3f(0.087,0.043,0.027),vec3f(0.342,0.199,0.132),s.x);
    mud *= (0.623+0.716*f.w)*(0.326+0.351*lit+0.21*n.y)*(1.0-0.393*puddle);
    var front: f32 = smoothstep(0.003,0.051,extent.y-local.y);
    var reflected: vec3f = reflect(ray,normal);
    var lane: f32 = reflected.x/max(0.04,reflected.z);
    var lamp: f32 = exp(-sq((lane-0.229+0.21*(s.x-0.5))*28.9))+0.23*exp(-sq((lane-0.371)*41.0));
    var gold: vec3f = vec3f(6.91,2.43,0.196)*lamp*(0.211+0.869*uniforms.lamps);
    var teal: vec3f = vec3f(0.143,0.246,0.343)*(0.591+0.731*s.x);
    var gleam: vec3f = (teal+gold)*(0.29+0.88*fres)*(0.36+0.63*puddle);
    mud += gleam*(0.073+0.927*n.y)*(0.761+0.329*ring);
    mud += (teal+gold)*nosing*(0.064+0.686*sq(f.w))*(1.0-0.8*front);
    return mud*(0.21+0.79*smoothstep(0.0,0.039,joint));
}

fn objectLightRefined(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
    var u: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
    var v: vec4f = textureLoad(poseTex, vec2i(2, i), 0);
    var w: vec4f = textureLoad(poseTex, vec2i(3, i), 0);
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = vec3f(u.w, v.w, w.w);
    var key: f32 = origin.w;

    var edge: vec3f = size - abs(q);
    var kind: f32 = floor(key);
    if (key<2.0 || key>=14.0) {
        var taper: f32 = 0.037*min(min(size.x,size.z)/size.y,1.0)*(q.y+size.y);
        edge -= vec3f(taper,0.0,taper);
    }
    var normal: vec3f = u.xyz * mix(-1.0, 1.0, step(0.0, q.x));
    if (edge.y < edge.x) { normal = v.xyz * mix(-1.0, 1.0, step(0.0, q.y)); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * mix(-1.0, 1.0, step(0.0, q.z)); }

    if (key<5.0 || key>=14.0 || kind==8.0) {
        var r: f32 = roundover(kind);
        var corner: vec3f = max(vec3f(0.0),vec3f(r*1.33)-edge)*(2.0*step(vec3f(0.0),q)-vec3f(1.0));
        if (dot(corner,corner)>0.000001) { normal = normalize(corner.x*u.xyz+corner.y*v.xyz+corner.z*w.xyz); }
    }
    if (kind==4.0) { return pavement(p,ray,normal,q,size,t,sunlit); }
    if (kind>=9.0 && kind<12.0) {
        var axis: vec3f = q/(size*size);
        normal = normalize(u.xyz*axis.x+v.xyz*axis.y+w.xyz*axis.z);
    } else if (kind==12.0 || kind==13.0) {
        if (edge.y>0.00015) { normal = normalize(q.x*u.xyz+q.z*w.xyz); }
    }
    var wall: vec2f = vec2f(q.x+q.z,p.y);
    if (normal.y>0.89) { wall = p.xz; }
    var a: vec4f = gritAt(wall*0.127);
    var b: vec4f = gritAt(wall*0.473+vec2f(a.x,-a.x)*0.037);
    var c: vec4f = gritAt(wall*vec2f(0.913,0.054));
    var rainRun: f32 = c.x;
    var clay: f32 = a.x;
    var plaster: f32 = b.x;
    var grit: f32 = mix(b.w,0.43,smoothstep(3.41,14.21,hit.x));
    var wet: vec3f = normalize(normal+vec3f(a.y+0.81*b.y,a.z+0.71*b.z,c.y)*0.237);
    var view: vec3f = reflect(ray,wet);
    var spec: f32 = smoothstep(0.149,0.731,view.y);
    var fres: f32 = pow(1.0-sat(-dot(wet,ray)),3.0);
    var gloss: vec3f = vec3f(0.361,0.527,0.737)*(0.117+1.03*fres)*spec;
    gloss += vec3f(0.661,0.929,1.39)*sq(sq(sat(dot(view,normalize(vec3f(-0.61,0.641,0.31))))))*fres;
    if (kind==11.0) {
        if (key==11.0) { return vec3f(0.143,0.061,0.027)+vec3f(0.241,0.257,0.273)*spec; }
        var pearl: vec3f = mix(vec3f(0.249,0.107,0.073),vec3f(0.357,0.371,0.407),smoothstep(0.04,0.27,fract(key)));
        return pearl*(0.751+0.79*fres)+vec3f(0.83,0.661,0.419)*sq(spec);
    }
    if (kind==9.0 || kind==13.0) {
        var lathe: f32 = 0.963+0.037*cos(p.y*83.0);
        var stripe: f32 = abs(fract(4.71*p.y)-0.41);
        var drip: f32 = exp(-sq((c.x-0.621)*21.0))*sat(c.y+0.56);
        var motif: f32 = abs(fract(atan2(q.x,q.z+0.00001)*7.639)-0.5);
        var band: f32 = exp(-sq((p.y-1.321)*21.0));
        gloss += vec3f(0.53,0.711,0.811)*(0.107+0.833*spec)*drip;
        var relief: f32 = 0.811+0.189*smoothstep(0.013,0.093,stripe);
        var glaze: vec3f = vec3f(0.479,0.157,0.051)*relief*lathe*(0.231+0.679*a.x+0.717*b.w);
        gloss += vec3f(0.161,0.224,0.281)*smoothstep(0.17,0.83,wet.y)*smoothstep(0.34,0.79,-wet.z);
        glaze *= 1.0-0.811*band*(1.0-smoothstep(0.07,0.19,abs(motif-abs(p.y-1.321)*7.0)));
        return glaze*(0.276+0.517*sat(wet.y)+0.73*sat(-wet.x))+gloss*(0.241+1.319*sq(b.x));
    }
    if (kind==10.0) {
        var x: f32 = q.x/size.x;
        var y: f32 = q.y/size.y;
        var rib: f32 = exp(-sq(x*19.0));
        var pin: f32 = abs(fract(y*12.1-abs(x)*1.57)-0.5);
        var green: f32 = 0.19+0.479*abs(wet.y)+0.471*a.x+0.161*b.w;
        normal = normalize(v.xyz*(y*1.13)-w.xyz+u.xyz*x);
        var flash: f32 = pow(sat(dot(normal,normalize(vec3f(-0.041,0.93,-0.41)))),17.0);
        var leaf: vec3f = mix(vec3f(0.021,0.049,0.009),vec3f(0.074,0.149,0.023),fract(key));
        return leaf*green*(0.441+0.461*pin+0.67*rib)+vec3f(0.113,0.161,0.221)*flash+gloss*0.29;
    }
    if (kind==6.0 || kind==12.0) {
        var grain: f32 = noise2(vec2f((q.x+q.z)*131.0,q.y*4.07));
        return vec3f(0.161,0.077,0.031)*(0.19+0.49*grain+0.531*a.x)+gloss*0.511;
    }
    if (kind==7.0) {

        var stripe: f32 = fract(q.z * 2.83);
        var redStripe: f32 = smoothstep(0.18, 0.24, stripe) * (1.0 - smoothstep(0.56, 0.62, stripe));
        var darkStripe: f32 = smoothstep(0.76, 0.80, stripe) * (1.0 - smoothstep(0.90, 0.94, stripe));
        var cloth: vec3f = mix(vec3f(0.68, 0.48, 0.30), vec3f(0.42, 0.048, 0.032), redStripe);
        cloth = mix(cloth, vec3f(0.06, 0.04, 0.03), darkStripe);
        var weave: f32 = 0.72 + 0.36 * noise2(vec2f(q.x * 38.0, q.z * 38.0));
        return cloth * weave * (0.21 + 0.47 * sunlit + 0.241 * rainRun);
    }

    if (kind==5.0) {
        var st: vec2f = vec2f(q.x/size.x+q.z/size.z,q.y/size.y);
        var mesh: f32 = star(fract(st*vec2f(0.917,1.871))-vec2f(0.5),0.021);
        return vec3f(0.089,0.031,0.012)+vec3f(7.81,3.36,0.561)*uniforms.lamps*mesh*(0.671+0.61*grit);
    }
    // Warm sun-baked terracotta ochre mud-plaster darkened by monsoon rain streaks
    var deepOchre: vec3f = vec3f(0.16, 0.068, 0.028);
    var warmAdobe: vec3f = vec3f(0.68, 0.32, 0.135);
    var wetSheen: vec3f = vec3f(0.12, 0.22, 0.28);
    var mud: vec3f = mix(deepOchre, warmAdobe, sat(clay * 0.62 + plaster * 0.38 + 0.14 * fract(key)));
    // Carved geometric mud-brick diamond frieze along top parapet course
    var topBand: f32 = smoothstep(size.y - 0.42, size.y - 0.18, q.y) * (1.0 - smoothstep(size.y - 0.10, size.y, q.y));
    if (kind!=1.0 && kind!=14.0) { topBand = 0.0; }
    var frieze: f32 = abs(fract(wall.x * 7.5 + wall.y * 7.5) - 0.5) + abs(fract(wall.x * 7.5 - wall.y * 7.5) - 0.5);
    var scar: f32 = abs(b.y)+0.787*abs(b.z);
    var chips: f32 = 1.0-0.493*smoothstep(0.519,0.739,scar);
    var ledge: f32 = 1.0-smoothstep(0.017,0.121,abs(q.y-size.y+0.639));
    var socket: f32 = abs(fract(wall.x*2.141)-0.5);
    var cut: f32 = smoothstep(0.097,0.066+0.079,socket);
    if (kind==1.0 || kind==14.0 || kind==8.0) {
        chips *= (1.0-0.83*ledge*(1.0-cut))*(1.0-0.231*ledge);
    }
    mud *= chips*(0.819+0.433*grit)*(0.39+1.13*clay);
    var carve: f32 = 1.0 - 0.25 * topBand * (1.0-abs(normal.y)) * smoothstep(0.45, 0.72, frieze);

    var color: vec3f = mud * carve * (0.62 + 0.48 * rainRun) * (0.419 + 0.581 * sunlit + 0.65 * max(0.0, normal.y));
    color += wetSheen * pow(rainRun * grit, 3.2) * (0.28 + 0.72 * sq(normal.y));

    color += vec3f(0.131,0.214,0.321)*pow(max(0.0,wet.y),7.0)*grit;
    color += gloss*(0.197+1.09*sq(grit))*(0.617+0.383*step(1.0,key));
    color *= mix(vec3f(0.917,0.927,1.051),vec3f(1.181,0.963,0.813),sat(0.531-0.39*normal.x+0.12*sunlit));
    if (kind==0.0 || kind==3.0 || kind==2.0) {
        var drip: f32 = smoothstep(0.461,0.793,rainRun+0.104*c.y);
        return color*(1.0-0.38*drip);
    }
    if (kind==14.0) {
        var torch: f32 = fract(0.291*(p.x+0.31*p.z))-0.51;
        var cone: f32 = p.y-23.619-0.739*sin(p.z*1.39);
        var flood: f32 = exp(-sq(cone*0.671)-sq(torch*4.31/(1.0+0.4*max(cone,0.0))));
        flood += 1.77*exp(-sq(cone*3.41)-sq(torch*28.43));
        color += vec3f(2.49,0.921,0.131)*flood*uniforms.lamps;
        color += vec3f(0.721,0.331,0.109)*sat(-normal.x)*(0.21+0.79*clay);
    }
    // Ornate Moroccan arched mashrabiya star-lattice windows casting warm amber lantern light onto wet walls
    var grid: vec2f = wall / vec2f(1.83, 2.31) + vec2f(fract(key), 0.36);
    var cell: vec2f = fract(grid) - vec2f(0.5);
    var salt: f32 = hashCell(vec2i(floor(grid) + vec2f(floor(31.0 * key))));
    var crown: f32 = length(vec2f(cell.x, max(0.0, cell.y - 0.092) * 1.3));
    var arch: f32 = max(crown, -cell.y * 0.88);
    var reveal: f32 = min(size.x + size.z - abs(q.x) - abs(q.z), size.y - abs(q.y));
    var frame: f32 = smoothstep(0.281, 0.423, reveal) * step(0.121+0.223*smoothstep(14.0,26.0,hit.x), salt) * step(abs(normal.y), 0.4);

    var emit: f32 = smoothstep(0.541,0.837,salt);
    var edgeGlow: f32 = exp(-9.5 * abs(arch - 0.169));
    color += vec3f(0.311, 0.107, 0.019) * edgeGlow * frame * uniforms.lamps * emit;
    if (frame > 0.05 && arch < 0.159) {
        // 8-point Moroccan geometric star-rosette lattice
        var screen: f32 = mix(star(fract(cell*vec2f(4.51,5.71))-vec2f(0.5),0.043),0.48,smoothstep(8.0,28.0,hit.x));
        var gate: f32 = smoothstep(0.10, 0.15, 0.50 + cell.x - uniforms.shutter * 0.24 - salt * 0.28);
        var plank: f32 = fract(wall.x*8.29);
        var groove: f32 = smoothstep(0.043,0.17,min(plank,1.0-plank));
        var crosspiece: f32 = smoothstep(0.39,0.47,abs(fract(2.971*wall.y)-0.5));
        var strip: f32 = 0.291+0.671*groove+0.571*crosspiece;
        var warmth: f32 = strip*(0.61+0.39*rainRun)*(0.636+0.511*grit);
        var cedar: vec3f = vec3f(0.087,0.039,0.021)*warmth+vec3f(0.093,0.057,0.024)*sq(sat(-cell.x*6.91));
        color = mix(color*0.661,cedar,smoothstep(0.0,0.031,0.159-arch));
        color += vec3f(3.4, 1.25, 0.167) * uniforms.lamps * gate * screen * frame * emit * (0.45 + 0.55 * salt) * smoothstep(0.0, 0.055, 0.153 - arch);
    }
    return color;
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var eye: vec3f = station();
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = trace(eye,ray,0,0.001,161.0,vec2i(0));
    var t: f32 = 6.28318530718*fract(uniforms.time);
    if (hit.y<0.0) { return vec4f(horizon(eye,ray),hit.x); }
    var p: vec3f = eye+ray*hit.x;
    var lit: f32 = transmission(p);
    var color: vec3f = objectLightRefined(p,ray,hit,t,lit);
    var rain: f32 = noise2(p.xz*0.046+vec2f(sin(t),cos(t))*0.19);
    var air: f32 = 1.0-exp(-hit.x*(0.0049+0.0091*uniforms.veil)*(0.78+0.44*rain));
    var gold: f32 = exp(-sq(length(ray-sun())*3.081));
    var haze: vec3f = mix(vec3f(0.163,0.187,0.204),vec3f(1.137,0.447,0.131),gold);
    var valley: f32 = exp(-sq((p.y-4.3)*0.166))*smoothstep(7.1,28.0,hit.x)*(0.061+0.199*rain);
    color = mix(color,vec3f(0.559,0.311,0.174),valley);
    var litStone: vec3f = mix(color,haze,air);
    return vec4f(litStone,hit.x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
