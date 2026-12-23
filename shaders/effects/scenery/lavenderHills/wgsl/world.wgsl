// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var bushesTex: texture_2d<f32>;
@group(0) @binding(3) var depthTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var airTex: texture_2d<f32>;
@group(0) @binding(6) var mistTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn ribbon(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
}

@group(0) @binding(7) var pastureTex: texture_2d<f32>;
@group(0) @binding(8) var coverTex: texture_2d<f32>;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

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

fn rail() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = ribbon(z)+0.473+2.791*(uniforms.drift-0.5)+0.161*sin(2.0*t);
    var y: f32 = 1.577+0.976*(uniforms.altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3f(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
fn shotAxis(a: vec3f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    let xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    return vec3f(xz.x,a.y,xz.y);
}

fn camera() -> vec3f {
    let eye: vec3f = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)), 3.2);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.21*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    var yz: vec2f = turn(vec2f(p.y,1.046-0.179*tall),0.071+0.071*(uniforms.altitude-0.48)+0.011*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    let ray: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)));
}

fn mas() -> vec3f {
    var a: f32 = cp(rail().z);
    return vec3f(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
fn columnOffset() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var x: f32 = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
fn anchor() -> f32 {
    // The cache follows the view. Its origin moves by whole plant rows.
    var row: f32 = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    var z: f32 = viewRay(vec2f(0.5)).z;
    var share: f32 = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
fn fieldAt(p: vec2f) -> vec4f {
    let q = vec2f(p.x*32.0+576.0-columnOffset(),p.y*32.0-anchor());
    return textureSampleLevel(landTex,fieldSampler,clamp(q,vec2f(0.5),vec2f(1151.499,767.499))/vec2f(1152.0,768.0),0.0);
}
fn clouds(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p)*512.0-vec2f(0.5);
    if (min(uv.x,uv.y)>=0.0 && max(uv.x,uv.y)<511.0) { return textureSampleLevel(mistTex,fieldSampler,fract(p),0.0); }
    var a: vec2i = (vec2i(floor(uv))+vec2i(512))%vec2i(512);
    var b: vec2i = (a+vec2i(1))%vec2i(512);
    var x: vec4f = textureLoad(mistTex,a,0);
    var y: vec4f = textureLoad(mistTex,vec2i(b.x,a.y),0);
    var z: vec4f = textureLoad(mistTex,vec2i(a.x,b.y),0);
    var w: vec4f = textureLoad(mistTex,b,0);
    var f: vec2f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

// Integrate the scattering and transmission separately. The fine
// cirrus, sun halo, ridges and tree line stay on the main ray grid.
fn scatterAt(uv: vec2f) -> vec4f {
    var dim: vec2i = vec2i(textureDimensions(airTex,0));
    var st: vec2f = max(uv*vec2f(dim)-vec2f(0.5),vec2f(0.0));
    var i: vec2i = vec2i(st);
    var j: vec2i = min(i+vec2i(1),dim-vec2i(1));
    var a: vec4f = mix(textureLoad(airTex,i,0),textureLoad(airTex,vec2i(j.x,i.y),0),fract(st.x));
    var b: vec4f = mix(textureLoad(airTex,vec2i(i.x,j.y),0),textureLoad(airTex,j,0),fract(st.x));
    return mix(a,b,fract(st.y));
}

// Forward scattering around a sunset just beyond the edge of the frame.
fn skyLayer(rd: vec3f, uv: vec2f, x: f32) -> vec3f {
    var light: f32 = 0.58+0.65*uniforms.sunlight;
    var t: f32 = wave();
    var sun: vec3f = normalize(vec3f(-0.866,0.163,0.726));
    var cosine: f32 = sat(dot(rd,sun));
    var g: f32 = 0.68;
    var phase: f32 = (1.0-g*g)/(12.566*pow(max(0.0001,1.0+g*g-2.0*g*cosine),1.5));
    var h: f32 = rd.y/ max(0.35,length(rd.xz));
    var low: vec3f = mix(vec3f(0.573,0.413,0.436),vec3f(1.673,0.831,0.411)*light,sat(cosine*1.27));
    var top: vec3f = mix(vec3f(0.126,0.209,0.371),vec3f(0.471,0.392,0.461),cosine);
    var sky: vec3f = mix(low,top,smoothstep(0.057,0.417,h));
    sky += vec3f(1.433,0.969,0.511)*phase*light;
    if (h>0.047) {
        var wind: vec2f = vec2f(0.043*sin(t),0.021*cos(t))*uniforms.breeze;
        var coord: vec2f = vec2f(x,h)*vec2f(0.697,1.471);
        var cirrus: vec4f = clouds(coord*0.813+wind);
        if (rd.y>0.761) {
            cirrus = mix(cirrus,clouds(rd.xz*0.83+wind),smoothstep(0.761,0.953,rd.y));
        }
        sky += vec3f(0.211,0.173,0.171)*(cirrus.z-0.43+0.46*(cirrus.w-0.5));
        var cloud: vec4f = scatterAt(uv);
        sky = cloud.rgb+sky*cloud.a;
    }
    if (h<0.169) {
        var p: vec2f = vec2f(x,h);
        for (var i: i32 = 0; i<4; i++) {
            var k: f32 = f32(i);
            var ripple: vec4f = clouds(vec2f(0.176*x,0.329*k+0.318));
            var edge: f32 = 0.064-0.027*k+0.022*cos(x*4.677-2.961*k+2.67);
            edge += 0.053*(ripple.z-0.5)+0.029*(ripple.w-0.5);
            var rock: vec4f = clouds(p*vec2f(2.157,3.11)+vec2f(0.481*k,0.131));
            var valley: f32 = smoothstep(0.0,0.057,edge-h);
            edge += 0.006*(rock.w-0.5);
            var sunVal: f32 = sat(cosine*1.39);
            var ridge: vec3f = mix(vec3f(0.181,0.201,0.301),vec3f(0.59,0.361,0.271),sunVal);
            ridge *= 1.161-0.173*k+0.149*(rock.z-0.5)+0.379*(rock.w-0.5);
            ridge += vec3f(0.577,0.413,0.337)*uniforms.haze*(0.171+0.596*valley);
            if (i==3) {
                var trees: f32 = fbm(p*vec2f(77.31,53.71));
                var height: f32 = max(0.0,camera().y-2.35);
                var lift: f32 = smoothstep(0.0,6.2,height);
                if (lift>0.0) {
                    var farH: f32 = height/(100.0+height*7.0);
                    edge -= 0.47*farH;
                    trees = mix(trees,0.38+0.22*trees+0.12*(rock.w-0.5),lift);
                }
                edge += 0.024*(fbm(vec2f(77.31*x,3.911))-0.51);
                ridge = mix(vec3f(0.043,0.047,0.045),vec3f(0.231,0.197,0.064),smoothstep(0.411,0.849,trees+0.086*rock.w));
                ridge += vec3f(0.139,0.099,0.081)*uniforms.haze*(0.379+0.73*cosine);
                if (lift>0.0) { ridge = mix(ridge,vec3f(0.294,0.219,0.247),0.39*lift); }
            }
            sky = mix(sky,ridge,1.0-smoothstep(edge-0.001,edge+0.001,h));
        }
    }
    return sky;
}
// Two overlapping longitudes keep the cloud and mountain profiles
// continuous around the back of the panorama.
fn skyColor(rd: vec3f, uv: vec2f) -> vec3f {
    var x: f32 = atan2(rd.x,rd.z);
    var color: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1 && abs(x)<=2.66) { break; }
        var bearing: f32 = x;
        if (i==1) { bearing = x-6.28318530718*sign(x); }
        var layer: vec3f = skyLayer(rd,uv,bearing);
        if (i==1) { layer = mix(color,layer,smoothstep(2.66,3.62318530718,abs(x))); }
        color = layer;
    }
    return color;
}
fn estate(p: vec3f) -> vec3f {
    var q: vec3f = p-mas()-vec3f(0.0,0.0,rail().z);
    var r: vec2f = turn(q.xz,-0.391);
    return vec3f(r.x,q.y,r.y);
}

fn direction(rd: vec3f) -> vec3f {
    var r: vec2f = turn(rd.xz,-0.391);
    return vec3f(r.x,rd.y,r.y);
}

fn slab(span: vec2f, norm: f32, d: f32) -> vec2f {
    if (abs(d)<0.000001) {
        if (norm<0.0) { return vec2f(301.0,0.0); }
        return span;
    }
    if (d<0.0) { return vec2f(max(span.x,norm/d),span.y); }
    return vec2f(span.x,min(span.y,norm/d));
}

fn boxSpan(ro: vec3f, rd: vec3f, ext: vec3f) -> vec2f {
    var inv: vec3f = vec3f(1.0)/max(abs(rd),vec3f(0.000001));
    var center: vec3f = -ro*mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),rd))*inv;
    var size: vec3f = ext*inv;
    var nearT: vec3f = center-size;
    var farT: vec3f = center+size;
    return vec2f(max(max(nearT.x,nearT.y),nearT.z),min(min(farT.x,farT.y),farT.z));
}

fn attic(ro: vec3f, rd: vec3f, ext: vec3f, k: f32) -> vec2f {
    var span: vec2f = boxSpan(ro,rd,ext);
    span = slab(span,ext.y-ro.y-k*ro.z,rd.y+k*rd.z);
    return slab(span,ext.y-ro.y+k*ro.z,rd.y-k*rd.z);
}
fn stone(p: vec3f, ext: vec3f, slope: f32, wing: f32) -> vec3f {
    var west: bool = (abs(abs(p.x)-ext.x)<abs(abs(p.z)-ext.z));
    var u: f32 = p.x;
    var width: f32 = ext.x;
    var exposure: f32 = 0.157;
    var top: f32 = ext.y-slope*abs(p.z)-p.y;
    if (west) { u = p.z; width = ext.z; exposure = 0.966; }
    var h: f32 = p.y+ext.y;
    var pt: vec2f = vec2f(u,h);
    var grit: f32 = noise2(pt*139.0+vec2f(wing));
    var row: f32 = h*19.713+0.157*grit;
    var seed: f32 = hashCell(vec2i(vec2f(floor(row),wing)));
    var q: vec2f = vec2f(u*(7.091+5.71*seed)+0.177*grit+seed*4.83,row);
    var joint: vec2f = abs(fract(q)-vec2f(0.5));
    var mortar: f32 = smoothstep(0.377,0.5,max(joint.x,joint.y));
    var masonry: f32 = 0.68+0.43*hashCell(vec2i(floor(q)))+0.33*grit-0.27*mortar;
    var brick: vec3f = vec3f(0.646,0.477,0.321)*masonry;
    brick *= 0.59+0.59*noise2(pt*4.37);
    brick *= (1.0-0.379*bell((width-abs(u))*23.0))*(0.61+0.39*smoothstep(0.11,0.47,h));
    var bay: f32 = 0.677;
    if (wing>0.5) { bay = 0.821; }
    var paneX: f32 = (fract(u/bay+0.5)-0.5)*bay;
    var paneY: f32 = h-0.709;
    if (wing<0.5 && h>1.091) { paneY = h-1.581; }
    if (west && wing<0.5) { paneY = h-1.641; }
    if (wing<3.5 && abs(u)<width-0.193 && top>0.071) {
        if (abs(paneX)<0.173 && abs(paneY)<0.18) {
            brick *= 1.28;
            if (abs(paneX)<0.139 && abs(paneY)<0.147) {
                brick = vec3f(0.123,0.136,0.123)*(0.793+0.227*cos(189.0*h));
                if (abs(paneX)<0.081) {
                    brick = vec3f(0.427,0.319,0.213)*(0.147+0.437*smoothstep(0.021,0.069,paneX));
                    var returnX: f32 = paneX-0.021;
                    if (abs(returnX)<0.067 && abs(paneY)<0.133) {
                        brick = vec3f(0.02,0.023,0.029);
                        if (abs(returnX)>0.009 && abs(paneY)>0.011) {
                            brick += vec3f(0.179,0.163,0.171)*smoothstep(0.27,0.916,grit+0.7*paneY);
                        }
                    }
                }
            }
        }
    }
    if (wing>3.5) { return brick*vec3f(0.86,0.719,0.651)*(exposure+0.37); }
    var shade: f32 = smoothstep(0.043,0.181+0.061*grit,top);
    var sun: vec3f = vec3f(1.293,0.841,0.397)*(0.58+0.65*uniforms.sunlight);
    var col: vec3f = brick*(vec3f(0.207,0.249,0.334)+sun*exposure*shade);
    return col*(0.63+0.37*shade);
}

fn roof(p: vec3f, e: vec3f, k: f32) -> vec3f {
    var uv: vec2f = vec2f(p.x*26.191,abs(p.z)*11.317);
    var grid: vec2f = fract(uv);
    var grain: f32 = hashCell(vec2i(floor(uv)));
    var roundTile: f32 = pow(sat(1.0-abs(2.0*grid.x-1.0)),0.661);
    var seam: f32 = smoothstep(0.0,0.143,grid.y);
    var ridge: f32 = bell(p.z*21.0)+bell((abs(p.x)-e.x)*34.0);
    var tone: f32 = 0.207+0.493*roundTile+0.109*ridge+0.253*seam;
    if (p.y<e.y-k*abs(p.z)-0.003) { tone *= 0.291; }
    var clay: vec3f = mix(vec3f(0.131,0.081,0.071),vec3f(0.367,0.211,0.149),grain);
    return clay*tone*vec3f(1.13,1.02,1.041)+vec3f(0.077,0.066,0.067)*ridge;
}

// The tile cap and the masonry underneath share pitch and ridge,
// but the cap projects beyond the walls and has its own underside.
fn lodge(origin: vec3f, rd: vec3f, hit: vec4f, center: vec3f, extent: vec3f, pitch: f32, wing: f32) -> vec4f {
    var ro: vec3f = origin-center;
    var w: vec2f = attic(ro,rd,extent,pitch);
    var best: vec4f = hit;
    if (w.x<w.y && w.x<best.a) {
        best = vec4f(stone(ro+rd*w.x,extent,pitch,wing),w.x);
    }
    var e: vec3f = extent+vec3f(0.083,0.063,0.081);
    if (wing>3.5) { e = extent+vec3f(0.019,0.033,0.019); }
    var r: vec2f = attic(ro,rd,e,pitch);
    if (r.x<r.y && r.x<best.a) {
        var p: vec3f = ro+rd*r.x;
        if (p.y>e.y-pitch*abs(p.z)-0.077) {
            best = vec4f(roof(p,e,pitch),r.x);
        }
    }
    return best;
}

fn joinery(ro: vec3f, rd: vec3f, old: vec4f, center: vec3f, ext: vec3f, color: vec3f) -> vec4f {
    var span: vec2f = boxSpan(ro-center,rd,ext);
    if (span.x>span.y || span.x>old.a) { return old; }
    var p: vec3f = ro+span.x*rd-center;
    var side: f32 = smoothstep(ext.x-0.009,ext.x,abs(p.x));
    var dirt: f32 = noise2(p.xy*139.11+vec2f(center.x));
    return vec4f(color*(0.611+0.409*dirt+0.561*side+0.149*cos(p.y*193.31)),span.x);
}

// Front gallery. Intersect the wall, then cut round-headed openings
// all the way through it. A ray through an arch sees its stone return.
fn loggia(eye: vec3f, rd: vec3f, old: vec4f) -> vec4f {
    var ro: vec3f = eye-vec3f(-0.151,0.0,-1.471);
    var hit: vec4f = old;
    var wall: vec2f = boxSpan(ro-vec3f(0.0,0.359,0.0),rd,vec3f(0.961,0.533,0.104));
    if (wall.x<wall.y && wall.x<hit.a) {
        var p: vec3f = ro+rd*wall.x;
        var bx: f32 = clamp(floor(p.x/0.591+0.5),-1.0,1.0)*0.591;
        var local: vec2f = vec2f(p.x-bx,max(p.y-0.343,0.0));
        var radius: f32 = 0.237;
        var arc: f32 = length(local);
        var course: f32 = noise2(p.xy*19.71);
        var voussoir: f32 = 0.981+0.211*abs(sin(atan2(local.x,max(local.y,0.001))*13.0));
        if (arc>=radius) {
            var lintel: f32 = 1.0-smoothstep(0.283,0.309,arc);
            hit = vec4f(vec3f(0.271,0.201,0.139)*(0.37+0.71*course)*(1.0+0.63*lintel*voussoir),wall.x);
        } else {
            var back: vec3f = ro+rd*wall.y;
            if (length(vec2f(back.x-bx,max(0.0,back.y-0.343)))>radius) {
                var a: f32 = wall.x;
                var b: f32 = wall.y;
                for (var i: i32 = 0; i<5; i++) {
                    var u: f32 = 0.5*(a+b);
                    var q: vec3f = ro+u*rd;
                    if (length(vec2f(q.x-bx,max(0.0,q.y-0.343)))>radius) { b = u; }
                    else { a = u; }
                }
                hit = vec4f(vec3f(0.091,0.067,0.049)*(0.41+course),b);
            }
        }
    }
    hit = joinery(ro,rd,hit,vec3f(0.0,0.811,-0.217),vec3f(1.041,0.041,0.061),vec3f(0.061,0.039,0.029));
    hit = joinery(ro,rd,hit,vec3f(0.0,0.019,-0.117),vec3f(1.017,0.039,0.217),vec3f(0.379,0.289,0.191));
    return hit;
}

fn village(origin: vec3f, rd: vec3f, hit: vec4f) -> vec4f {
    var result: vec4f = lodge(origin,rd,hit,vec3f(0.0,0.814,0.0),vec3f(1.233,1.127,0.823),0.469,0.0);
    result = lodge(origin,rd,result,vec3f(-1.417,0.294,-0.381),vec3f(0.891,0.807,0.931),0.341,1.0);
    result = lodge(origin,rd,result,vec3f(1.683,0.321,-0.071),vec3f(0.617,0.947,0.719),0.427,2.0);
    result = lodge(origin,rd,result,vec3f(0.829,1.864,-0.093),vec3f(0.063,0.251,0.067),0.0,4.0);
    for (var j: i32 = -1; j<=1; j++) {
        var c: vec3f = vec3f(f32(j)*0.677,1.268,-0.838);
        result = joinery(origin,rd,result,c-vec3f(0.0,0.167,0.0),vec3f(0.143,0.023,0.053),vec3f(0.396,0.323,0.23));
        for (var i: i32 = -1; i<=1; i+=2) {
            var offset: vec3f = vec3f(0.123*f32(i),0.0,-0.017);
            result = joinery(origin,rd,result,c+offset,vec3f(0.034,0.149,0.026),vec3f(0.067,0.087,0.074));
        }
    }
    return loggia(origin,rd,result);
}
fn limb(p: vec3f, ray: vec3f, start: vec3f, end: vec3f, width: f32) -> f32 {
    var v: vec3f = end-start;
    var q: vec3f = p-start;
    var offset: vec3f = q-ray*dot(q,ray);
    var span: vec3f = v-ray*dot(v,ray);
    var u: f32 = sat(dot(span,offset)/max(0.000001,dot(span,span)));
    var point: vec3f = v*u-q;
    var distance: f32 = dot(point,ray);
    if (length(ray*distance-point)>width*(1.0-0.61*u)) { return 209.0; }
    return distance;
}

fn crown(origin: vec3f, ray: vec3f, hit: vec4f, center: vec3f, size: vec3f, key: f32, silver: f32) -> vec4f {
    var ro: vec3f = (origin-center)/size;
    var dir: vec3f = ray/size;
    var t: f32 = -dot(ro,dir)/dot(dir,dir);
    var off: vec3f = ro+dir*t;
    var d: f32 = dot(off,off);
    if (d>1.69 || t>hit.a+max(size.x,size.y)*1.3) { return hit; }
    var point: vec3f = origin+ray*t;
    var plane: vec2f = vec2f(point.x-0.633*point.z,point.y)+vec2f(key);
    var clusters: f32 = noise2(plane*11.33);
    var leaf: f32 = noise2(plane*73.91);
    var twigs: f32 = noise2(plane*163.63);
    var radius: f32 = 0.387+0.51*clusters+0.371*leaf+0.36*twigs;
    if (d>radius*radius) { return hit; }
    var nearT: f32 = t-sqrt(max(radius*radius-d,0.0)/dot(dir,dir));
    if (nearT<=0.0 || nearT>hit.a) { return hit; }
    var n: vec3f = normalize((ro+dir*nearT)/size);
    var facing: f32 = sat(dot(n,vec3f(-0.919,0.371,0.099))*0.787+0.249);
    var golden: f32 = sat(0.91*leaf+0.56*twigs+0.381*clusters-0.443);
    var edge: f32 = smoothstep(0.457,1.05,d);
    var keyLight: f32 = (0.139+facing+0.33*edge)*golden*golden;
    var glint: f32 = sat(-off.x+off.y*0.293)*edge*(0.193+0.771*leaf);
    var woody: vec3f = vec3f(0.016,0.027,0.01)+silver*vec3f(0.041,0.041,0.037);
    var brush: vec3f = mix(vec3f(0.279,0.291,0.043),vec3f(0.331,0.313,0.217),silver);
    return vec4f(woody+vec3f(0.376,0.193,0.023)*glint+brush*keyLight*(0.61+0.66*uniforms.sunlight),nearT);
}

fn tree(ro: vec3f, ray: vec3f, old: vec4f, base: vec3f, h: f32, id: f32, narrow: bool) -> vec4f {
    var width: f32 = 1.036;
    if (narrow) { width = 0.196; }
    var bound: vec2f = boxSpan(ro-base-vec3f(0.0,0.529*h,0.0),ray,h*vec3f(width,0.773,width));
    if (bound.x>bound.y || bound.x>old.a) { return old; }
    var hit: vec4f = old;
    var trunk: f32 = limb(ro,ray,base-vec3f(0.0,0.227,0.0),base+vec3f(0.011,0.449,0.0)*h,0.029*h);
    if (trunk<hit.a && trunk<90.0) { hit = vec4f(0.043,0.031,0.021,trunk); }
    var t: f32 = wave();
    var seed: f32 = hashCell(vec2i(vec2f(id,31.0)));
    var silver: f32 = 0.17;
    if (id==4.0) { silver = 0.677; }
    for (var j: i32 = 0; j<12; j++) {
        var i: f32 = f32(j);
        var a: f32 = 2.399*i+seed*8.01;
        var s: f32 = hashCell(vec2i(vec2f(i,id)));
        var radius: f32 = sqrt((i+0.5)/12.0);
        var q: vec3f = vec3f(0.669*radius*cos(a),0.781-0.271*radius+0.317*s,0.43*radius*sin(a));
        var b: vec3f = vec3f(0.239,0.207,0.241)*(0.699+0.587*s);
        if (id==5.0) {
            if (j==8 || j==11) { q = vec3f(0.337+0.379*s,0.533+0.159*s,0.189); }
            if (j==7) { q = vec3f(-0.617,0.517,0.177); }
            b *= 0.869+0.223*s;
        }
        if (narrow) {
            q = vec3f(0.014*cos(a),0.18+0.0667*i,0.027*sin(a));
            b = vec3f(0.061,0.144,0.062)*(0.963+0.417*s)*(1.0-0.691*pow(i/11.0,2.7));
        } else {
            var branch: f32 = limb(ro,ray,base+vec3f(0.017,0.189+0.267*s,0.0)*h,base+q*h,h*(0.009+0.009*s));
            if (branch<hit.a && branch<90.0) { hit = vec4f(0.044,0.031,0.017,branch); }
        }
        q.x += 0.017*uniforms.breeze*sin(a+2.0*t)*q.y;
        hit = crown(ro,ray,hit,base+q*h,b*h,id*19.1+i,silver);
    }
    return hit;
}

fn orchard(ro: vec3f, rd: vec3f, scene: vec4f) -> vec4f {
    var v: vec4f = village(ro,rd,scene);
    v = tree(ro,rd,v,vec3f(-3.097,0.0,0.197),2.177,1.0,true);
    v = tree(ro,rd,v,vec3f(-2.377,0.0,0.061),1.96,2.0,true);
    v = tree(ro,rd,v,vec3f(2.589,0.0,0.241),2.747,3.0,true);
    v = tree(ro,rd,v,vec3f(-0.061,-0.047,-1.971),1.161,4.0,false);
    v = tree(ro,rd,v,vec3f(4.117,0.0,-0.691),2.141,5.0,false);
    v = tree(ro,rd,v,vec3f(-3.431,0.0,-0.391),0.716,6.0,false);
    // At the hedge, bound horizontal travel over the whole crown
    // depth interval. Only test shrubs whose volume crosses that span.
    if (abs(rd.z)<0.0001) { return v; }
    var middle: f32 = ro.x+rd.x*(-1.917-ro.z)/rd.z;
    var pad: f32 = 0.607+0.689*abs(rd.x/rd.z);
    var first: i32 = max(-8,i32(ceil((middle-pad)/0.547)));
    var last: i32 = min(8,i32(floor((middle+pad)/0.547)));
    for (var i: i32 = first; i<=last; i++) {
        var x: f32 = f32(i);
        var h: f32 = hashCell(vec2i(vec2f(x,5.0)));
        if (x> -1.9 && x<1.1) { continue; }
        var center: vec3f = vec3f(0.547*x,-0.079+0.106*h,-2.063+0.293*h);
        v = crown(ro,rd,v,center,vec3f(0.463,0.177+0.207*h,0.413),x*17.01,0.151);
    }
    return v;
}

// Receding bands of umbrella pines. Their canopies occupy separate
// patches of the ridge rather than sharing a single silhouette.
fn groves(eye: vec3f, ray: vec3f, old: vec4f) -> vec4f {
    // The orchards only grow on the two facing slopes. At grazing
    // bearings their planting planes run far beyond the surveyed land.
    // Let the distant wooded ridge take over before the soil ends.
    if (abs(ray.z)<0.1) { return old; }
    var sg: f32 = sign(ray.z);
    var rear: f32 = step(ray.z,0.0);
    var bearing: vec3f = vec3f(ray.xy,abs(ray.z));
    // Even the earliest crown is behind the land on foreground rays.
    var shiftZ: f32 = sg*(rail().z-eye.z);
    var nearest: f32 = 16.84+shiftZ-2.7*rear;
    if (old.a*bearing.z<nearest) { return old; }
    // At the edge of a side view a ray can still see the orchard.
    // Use the same continuous footprint as the terrain cache, before
    // snapping it to whole rows, to keep the trees above planted soil.
    var axis: f32 = 1.0;
    if (rigChanged()) { axis = viewRay(vec2f(0.5)).z/max(1.0,rigFov()); }
    var edge: f32 = smoothstep(0.555,0.677,abs(ray.z));
    var slopeCover: f32 = mix(edge,1.0,smoothstep(0.81,0.94,abs(axis)));
    var support: f32 = 23.7*sat(0.5+0.671*sg*axis)-shiftZ;
    slopeCover *= smoothstep(17.8-3.2*rear,20.9-3.2*rear,support);
    if (slopeCover<=0.0) { return old; }
    var hit: vec4f = old;
    for (var j: i32 = 0; j<3; j++) {
        var g: f32 = f32(j);
        var z: f32 = 19.147+g*6.917+shiftZ-2.7*rear;
        // Project the entire canopy slab before rejecting this row.
        // Its angular height depends on the eye, including on approach.
        var reach: f32 = 1.93*(1.19+0.31*g);
        var nearRow: f32 = max(0.0,(z-reach)/bearing.z);
        var farRow: f32 = min(hit.a,(z+0.791+reach)/bearing.z);
        if (nearRow>=farRow) { continue; }
        var y0: f32 = eye.y+bearing.y*nearRow;
        var y1: f32 = eye.y+bearing.y*farRow;
        if (min(y0,y1)>1.71+reach || max(y0,y1)< -0.1-reach) { continue; }
        var x0: f32 = eye.x+z*bearing.x/bearing.z;
        var unit: f32 = 1.19+0.31*g;
        var cell: f32 = floor(x0/unit);
        for (var i: i32 = -2; i<=2; i++) {
            var id: f32 = cell+f32(i)+rear*97.0;
            var a: f32 = hashCell(vec2i(vec2f(id,31.0+g)));
            var b: f32 = hashCell(vec2i(vec2f(id,55.0+g)));
            var x: f32 = (cell+f32(i)+0.361+0.417*b)*unit;
            if ((x>0.631 && x<11.3 && j==0 && rear<0.5) || (b<0.317 && j==1)) { continue; }
            var h: f32 = (0.429+0.683*a)*unit;
            var y: f32 = 0.38+0.159*g+0.419*sin(0.313*x+2.0*g)+0.161*b;
            if (j==0) { y = 0.52+0.277*sin(x*0.619)+0.143*b; }
            if (x>9.0) { y += 0.21+0.183*cos(x*0.711); }
            var center: vec3f = vec3f(x,y+0.31*h,z+0.791*b);
            var width: f32 = h*(0.583+0.271*b);
            var leaf: vec4f = crown(vec3f(eye.xy,0.0),bearing,hit,center,vec3f(width,h*0.679,width),x+g,0.037);
            if (leaf.a<hit.a) {
                var air: f32 = 0.039+0.069*g+0.17*rear;
                hit = vec4f(leaf.rgb*vec3f(0.79,0.63,0.77)*(0.817+0.427*a)+vec3f(0.916,0.733,0.649)*air*uniforms.haze,leaf.a);
            }
        }
    }
    return vec4f(mix(old.rgb,hit.rgb,slopeCover),hit.a);
}
// A broken limestone surface in the tractor tracks. Build each stone
// around its own centre, leaving a narrow contact shadow underneath.
fn grit(q: vec2f, soil: vec3f, dist: f32) -> vec3f {
    var uv: vec2f = q*vec2f(17.43,17.0);
    var cell: vec2f = floor(uv);
    var key: vec2f = vec2f(cell.x,cell.y-408.0*floor(cell.y/408.0));
    var seed: f32 = hashCell(vec2i(key));
    var gritY: f32 = hashCell(vec2i(key+vec2f(13.0,87.0)));
    var centre: vec2f = vec2f(0.5)+0.389*(vec2f(seed,gritY)-vec2f(0.5));
    var p: vec2f = turn(fract(uv)-centre,31.0*seed);
    var size: f32 = 0.083+0.211*fract(seed*117.17);
    var a: vec2f = p*vec2f(1.0,1.04+0.79*gritY)/size;
    var r: f32 = max(length(a),0.87*abs(a.x)+0.561*abs(a.y));
    var aa: f32 = clamp(dist*0.0137/size,0.09,1.7);
    var light: f32 = sat(0.69-0.53*a.x+0.27*a.y);
    var stone: vec3f = mix(vec3f(0.024,0.017,0.011),vec3f(0.327,0.234,0.171),light*(0.31+0.69*gritY));
    var mask: f32 = (1.0-smoothstep(1.0-aa,1.0+aa,r))*smoothstep(0.29,0.59,seed);
    var shadow: vec3f = soil*(1.0-0.291*bell((r-0.87)*1.29)*smoothstep(0.29,0.59,seed));
    return mix(soil,mix(shadow,stone,mask),1.0-smoothstep(3.17,6.39,dist));
}

fn garden(p: vec3f, ray: vec3f, dist: f32) -> vec3f {
    var q: vec2f = p.xz;
    var field: vec4f = fieldAt(q);
    var e: f32 = 0.034;
    var dx: f32 = fieldAt(q-vec2f(e,0.0)).x-fieldAt(q+vec2f(e,0.0)).x;
    var dz: f32 = fieldAt(q-vec2f(0.0,e)).x-fieldAt(q+vec2f(0.0,e)).x;
    var normal: vec3f = normalize(vec3f(dx,2.0*e,dz));
    var grain: f32 = tile(q*vec2f(29.743,36.0),vec2f(1296.0,864.0));
    var detail: f32 = tile(q*vec2f(81.318,84.0),vec2f(3456.0,2016.0));
    // Use height and distance along the row where flat projection
    // would paint a vertical stripe over the whole face of the bank.
    var steep: f32 = (1.0-smoothstep(0.29,0.917,normal.y))*(1.0-smoothstep(5.1,8.1,dist));
    if (steep>0.0) {
        var side: vec2f = vec2f(p.y+0.211*p.x,p.z+0.37*p.x);
        grain = mix(grain,tile(side*vec2f(27.13,41.0),vec2f(1296.0,984.0)),steep);
        detail = mix(detail,tile(side*vec2f(67.51,71.0),vec2f(3456.0,1704.0)),steep);
    }
    var pebble: f32 = smoothstep(0.673,0.94,grain*0.71+detail*0.39);
    var soil: vec3f = mix(vec3f(0.064,0.033,0.023),vec3f(0.264,0.163,0.093),grain*0.73+detail*0.27);
    soil = mix(soil,vec3f(0.324,0.243,0.196),0.571*pebble);
    soil *= (0.711+0.331*detail)*(0.707+0.414*grain);
    if (field.y<0.347 && dist<6.39) { soil = grit(q,soil,dist); }
    soil *= 1.0-0.63*steep;
    var alpha: f32 = smoothstep(0.021,0.271,field.y);
    var light: f32 = 0.58+0.65*uniforms.sunlight;
    var direct: f32 = sat(dot(normal,normalize(vec3f(-0.911,0.366,0.49)))*0.843+0.21);
    var sky: f32 = sat(field.y*0.919+0.095);
    var depth: f32 = sat(0.51+0.687*(grain-0.5)+0.891*(detail-0.5)+0.079*field.w);
    var dark: vec3f = mix(vec3f(0.014,0.022,0.014),vec3f(0.059,0.022,0.094),0.53*sky+0.31*uniforms.lavender);
    var violet: vec3f = mix(vec3f(0.091,0.056,0.091),vec3f(0.287,0.153,0.329),0.19+0.79*uniforms.lavender);
    var shrub: vec3f = mix(dark,violet,sky*depth);
    shrub *= vec3f(0.369,0.419,0.519)+vec3f(1.136,0.739,0.459)*direct*light;
    shrub += vec3f(0.118,0.076,0.067)*sky*direct*light*depth;
    shrub *= 0.53+0.533*sky;
    var leaves: vec3f = mix(vec3f(0.014,0.023,0.013),vec3f(0.159,0.218,0.064),depth*depth);
    leaves *= 0.811+0.73*direct+0.41*sky;
    leaves *= 1.0-0.537*steep;
    // Brush the earth-facing edge with shorter leaf shadows. The
    // height and direction track the bank all the way to the path.
    if (steep>0.0 && field.y<0.687) {
        var stride: f32 = p.x-1.73*field.z*p.y;
        var fold: f32 = tile(vec2f(183.0*stride+29.0*p.y,41.0*p.z),vec2f(2048.0,984.0));
        leaves *= 1.0+steep*(fold-0.57)*1.07;
    }
    shrub = mix(leaves,shrub,smoothstep(1.83,9.31,dist)*0.811+0.061);
    var edge: f32 = sat(1.371*field.z+0.283);
    var reach: f32 = smoothstep(3.77,11.0,dist);
    shrub *= 1.0-0.819*edge*reach;
    shrub += vec3f(0.139,0.082,0.079)*sat(-field.z*3.0)*sky*reach*light;
    var albedo: vec3f = mix(soil,shrub,alpha);
    albedo += vec3f(0.073,0.041,0.017)*smoothstep(6.0,15.0,dist)*sat(0.37-ray.x)*sky;
    var hill: vec3f = mas();
    var gap: vec2f = (q-vec2f(hill.x,hill.z+rail().z))*vec2f(0.183,0.427);
    var meadow: f32 = 1.0-smoothstep(0.527,1.397,length(gap));
    var grass: vec3f = mix(vec3f(0.047,0.073,0.027),vec3f(0.361,0.273,0.083),depth*depth);
    albedo = mix(albedo,grass,meadow);
    var air: f32 = (1.0-exp(-0.000691*dist*dist))*uniforms.haze;
    return mix(albedo,vec3f(0.37,0.233,0.211),air);
}
// Reconstruct the checkerboard using opposite pairs. Weight each by
// local variation, preserving the edges of very thin diagonal shoots.
fn borders(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(depthTex,0));
    var pixel: vec2i = vec2i(uv*size);
    var hinge: i32 = i32(floor(size.y*0.129));
    if (pixel.y<=hinge) { return textureLoad(bushesTex,pixel,0); }
    var last: i32 = i32(textureDimensions(bushesTex,0).y)-1;
    var rel: i32 = pixel.y-hinge;
    var j: i32 = hinge+(rel+pixel.x%2)/2;
    var p: vec2i = vec2i(pixel.x,min(last,j));
    var a: vec4f = textureLoad(bushesTex,p,0);
    if ((rel+pixel.x)%2==0) { return a; }
    var b: vec4f = textureLoad(bushesTex,vec2i(p.x,min(last,j+1)),0);
    var k: i32 = min(last,hinge+(rel+1)/2);
    var c: vec4f = textureLoad(bushesTex,vec2i(max(0,p.x-1),k),0);
    var d: vec4f = textureLoad(bushesTex,vec2i(min(i32(size.x)-1,p.x+1),k),0);
    var dv: vec4f = abs(b-a);
    var dh: vec4f = abs(d-c);
    var w: vec4f = vec4f(1.0,1.0,1.0,0.13);
    var vx: f32 = 0.057+dot(dv,w);
    var hx: f32 = 0.331+dot(dh,w);
    var up: vec4f = textureLoad(bushesTex,vec2i(p.x,min(last,j+2)),0);
    var down: vec4f = textureLoad(bushesTex,vec2i(p.x,max(0,j-1)),0);
    var mid: vec4f = clamp(0.577*(a+b)-0.077*(up+down),min(a,b),max(a,b));
    return mix(mid,0.5*(c+d),vx/(hx+vx));
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var d: f32 = textureLoad(depthTex,vec2i(uv*vec2f(textureDimensions(depthTex,0))),0).x;
    var col: vec3f = vec3f(0.0);
    var attenuation: f32 = 0.0;
    var woodOpacity: f32 = 0.0;
    var pasture: vec4f = vec4f(0.0);
    var cover: vec4f = vec4f(0.0);
    if (rigChanged()) {
        attenuation = smoothstep(0.3,3.0,distance(eye,rail()));
        if (attenuation>0.0) {
            pasture = textureLoad(pastureTex,vec2i(uv*vec2f(textureDimensions(pastureTex,0))),0);
            cover = textureLoad(coverTex,vec2i(uv*vec2f(textureDimensions(coverTex,0))),0);
            woodOpacity = cover.z;
        }
    }
    if (woodOpacity>0.0) {
        col = pasture.rgb;
        d = cover.x;
    } else {
        // Beyond the land there is only sky.
        var fade: f32 = 1.0;
        if (d<91.0) {
            col = garden(eye+d*ray,ray,d);
            // Keep the planted bank all the way to the tree line. Beyond
            // the survey its far flank softens into a mottled violet field.
            var hit: vec2f = eye.xz+d*ray.xz;
            if (abs(hit.x-columnOffset()/32.0)>17.95 && abs(ray.z)<0.71) {
                var grain: f32 = tile(hit*vec2f(13.3,14.0),vec2f(512.0,336.0));
                var rows: f32 = sin(5.83*hit.x+1.1*sin(cp(hit.y))+2.0*grain);
                var pasture: vec3f = mix(vec3f(0.057,0.042,0.041),vec3f(0.211,0.135,0.202),0.53+0.24*rows+0.39*grain);
                var edge: f32 = smoothstep(17.95,20.4,abs(hit.x-columnOffset()/32.0))*(1.0-smoothstep(0.25,0.71,abs(ray.z)));
                col = mix(col,pasture*vec3f(1.04,0.93,0.97)+vec3f(0.04,0.026,0.031)*uniforms.haze,edge);
            }
            var rowsBack: f32 = (floor(eye.z*32.0)-anchor())/32.0;
            var extent: f32 = mix(rowsBack,23.7-rowsBack,step(0.0,ray.z));
            fade = smoothstep(max(0.0,extent-4.0),max(0.01,extent),d*abs(ray.z))*smoothstep(0.0,5.4,d);
            // Once the field extends past the cache, the last real bank
            // is in front of the horizon, even where it rises above the eye.
            fade *= 1.0-attenuation;
        }
        if (fade>0.0) { col = mix(col,skyColor(ray,uv),fade); }
        if (attenuation>0.0) {
            col = mix(col*cover.y,pasture.rgb,pasture.a);
            d = cover.x;
        }
    }
    var soilDepth: f32 = d;
    var ro: vec3f = estate(eye);
    var rd: vec3f = direction(ray);
    var range: vec2f = boxSpan(ro-vec3f(0.0,1.0,0.0),rd,vec3f(6.671,1.973,2.814));
    if (range.y>0.0 && range.x<range.y && range.x<d) {
        var hit: vec4f = orchard(ro,rd,vec4f(col,d));
        if (hit.a<d) { col = hit.rgb+vec3f(0.023,0.017,0.027)*uniforms.haze; d = hit.a; }
    }
    var woods: vec4f = groves(eye,ray,vec4f(col,d));
    col = woods.rgb;
    d = woods.a;
    // Beyond the main integration range borders contains just the
    // near tips. They can cross even the silhouette of a solid.
    var nearTips: bool = eye.y<0.812 && soilDepth>=10.63 && d>=1.26;
    if ((d>=soilDepth || nearTips) && ((d<10.63 && (ray.y<0.031 || eye.y<1.28)) || eye.y<0.812)) {
        var flowers: vec4f = borders(uv)*max(1.0-smoothstep(4.37,10.63,d),1.0-smoothstep(0.361,0.812,eye.y));
        flowers *= 1.0-woodOpacity;
        col = flowers.rgb+(1.0-flowers.a)*col;
    }
    return vec4f(col,d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
