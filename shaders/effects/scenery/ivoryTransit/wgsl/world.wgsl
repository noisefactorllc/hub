// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sundial: f32,
    moon: f32,
    brine: f32,
    polish: f32,
    encounter: f32,
    exposureLevel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var chalkTex: texture_2d<f32>;
@group(0) @binding(2) var rimTex: texture_2d<f32>;
@group(0) @binding(3) var profileTex: texture_2d<f32>;
@group(0) @binding(4) var fanTex: texture_2d<f32>;
@group(0) @binding(5) var saltTex: texture_2d<f32>;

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
    // The four corners at once. Direct3D copies this into every place that calls it.
    var j: vec2f = i+vec2f(1.0);
    var h: vec4u = (vec4u(vec4i(vec4f(i.x,j.x,i.x,j.x)))*1597334677u) ^ (vec4u(vec4i(vec4f(i.y,i.y,j.y,j.y)))*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    var v: vec4f = vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn mile() -> f32 { return 144.0*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = phase();
    return vec3f(0.51*(uniforms.travel-0.5)+0.087*sin(4.0*t),1.473+0.57*(uniforms.altitude-0.5)+0.029*sin(8.0*t),mile());
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(uniforms.resolution.x*0.369,min(uniforms.resolution.y,uniforms.resolution.x*1.21));
    film = turn(film,0.008*sin(3.0*t)+0.009*(uniforms.travel-0.5));
    var yz: vec2f = turn(vec2f(film.y,0.982+0.09*uniforms.approach),0.027+0.027*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.406-0.105*(uniforms.travel-0.5)+0.079*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// Keep the observation car and train in railway coordinates.
// Only the eye and its angular culling table follow the rig.
fn heading(t: f32) -> vec3f {
    var angle: f32 = -0.406-0.105*(uniforms.travel-0.5)+0.079*sin(t);
    return vec3f(-sin(angle),0.0,cos(angle));
}
fn carriageEye() -> vec3f {
    var eye: vec3f = camera();
    if (!rigChanged()) { return eye; }
    var ahead: vec3f = heading(phase());
    var right: vec3f = vec3f(ahead.z,0.0,-ahead.x);
    return rigOrigin(eye,right,vec3f(0.0,1.0,0.0),ahead,2.4);
}
fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var ahead: vec3f = heading(phase());
    var right: vec3f = vec3f(ahead.z,0.0,-ahead.x);
    var ray: vec3f = viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5));
    return rigDirection(ray,right,vec3f(0.0,1.0,0.0),ahead);
}

fn wrap(x: f32, period: f32) -> f32 { return period*(fract(x/period+0.5)-0.5); }
fn stripe(x: f32, period: f32) -> f32 { return abs(wrap(x,period)); }
fn pulse(x: f32) -> f32 { return sq(sq(x)); }
fn sunRay() -> vec3f { return normalize(vec3f(-0.531,1.0,-0.681+0.37*(uniforms.sundial-0.5))); }

fn alloy(n: vec3f, rd: vec3f, gloss: f32) -> vec3f {
    var r: vec3f = reflect(rd, n);
    var key: f32 = sat(dot(r, sunRay()));
    var edge: f32 = pulse(1.0 - sat(-dot(rd, n)));
    // Bright stainless reflection: warm ivory concrete deck below, turquoise salt horizon, deep cobalt sky above.
    var deckRefl: vec3f = vec3f(0.68, 0.64, 0.58) * (0.55 + 0.45 * smoothstep(-0.85, -0.05, r.y));
    var skyRefl: vec3f = mix(vec3f(0.38, 0.68, 0.96), vec3f(0.06, 0.24, 0.64), smoothstep(0.05, 0.72, r.y));
    var c: vec3f = mix(deckRefl, skyRefl, smoothstep(-0.06, 0.08, r.y));
    c += vec3f(0.18, 0.62, 0.72) * uniforms.brine * exp(-18.0 * abs(r.y + 0.04));
    c += vec3f(1.55, 1.46, 1.32) * (0.48 * exp(-14.0 * abs(r.y - 0.02)) + 0.52 * smoothstep(0.62, 0.96, -r.y));
    return c * (0.56 + gloss * 0.52 + 0.48 * edge) + vec3f(24.0, 21.0, 16.5) * pow(key, 240.0);
}

fn box(eye: vec3f, rd: vec3f, center: vec3f, halfSize: vec3f) -> vec4f {
    var inv: vec3f = mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),rd))/max(abs(rd),vec3f(0.000001));
    var m: vec3f = (center-eye)*inv;
    var h: vec3f = halfSize*abs(inv);
    var a: vec3f = m-h;
    var b: vec3f = m+h;
    var d: f32 = max(a.x,max(a.y,a.z));
    if (d < 0.0001 || d > min(b.x,min(b.y,b.z))) { return vec4f(0.0,0.0,0.0,200.0); }
    return vec4f(-mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),rd))*step(vec3f(d),a),d);
}

// Clip a ray from the interior against nested profiles of the vault.
// The resulting interval spans the only possible pier crossings, including reflected rays.
fn bound(eye: vec2f, dir: vec2f, n: vec2f, k: f32, w: f32, pair: vec4f) -> vec4f {
    var hit: vec4f = pair;
    var d: f32 = dot(dir,n);
    if (d > 0.00001) {
        var a: f32 = (k-dot(eye,n))/d;
        if (a < hit.z) { hit = vec4f(-n,a,hit.w); }
        hit.w = min(hit.w,a+w/d);
    }
    return hit;
}
fn family(eye: vec3f, rd: vec3f, hit: vec4f, tilt: f32, offset: f32) -> vec4f {
    var x: f32 = eye.z-5.17-tilt*(eye.x-2.31)-offset;
    var k: f32 = rd.z-tilt*rd.x;
    var local: f32 = wrap(x+hit.z*k,12.0);
    if (abs(local) <= 0.497) { return vec4f(hit.xy,0.0,hit.z); }
    if (abs(k) < 0.00001) { return vec4f(0.0,0.0,0.0,200.0); }
    var reach: f32 = (12.0*step(0.0,local*k)-sign(k)*local-0.497)/abs(k);
    if (reach+hit.z > hit.w) { return vec4f(0.0,0.0,0.0,200.0); }
    return vec4f(normalize(vec3f(tilt,0.0,-1.0))*sign(k),hit.z+reach);
}
// Outside the soffit the ray can see the near rib and the opposite
// wall. Clip the outer profile, then subtract the clear inner span.
fn trimSpan(q: vec2f, dir: vec2f, n: vec2f, extent: f32, span: vec4f) -> vec4f {
    var speed: f32 = dot(dir,n);
    var gap: f32 = extent-dot(q,n);
    if (abs(speed)<0.000001) {
        if (gap<0.0) { return vec4f(0.0,0.0,200.0,-1.0); }
        return span;
    }
    var d: f32 = gap/speed;
    if (speed>0.0) { return vec4f(span.xyz,min(span.w,d)); }
    if (d>span.z) { return vec4f(n,d,span.w); }
    return span;
}
fn profileSpan(q: vec2f, dir: vec2f, extra: f32) -> vec4f {
    var h: vec4f = vec4f(0.0,0.0,-300.0,186.0);
    h = trimSpan(q,dir,vec2f(0.0,1.0),7.481+extra,h);
    h = trimSpan(q,dir,vec2f(0.0,-1.0),3.72,h);
    for (var j: i32 = 0; j<2; j++) {
        var side: f32 = 2.0*f32(j)-1.0;
        h = trimSpan(q,dir,vec2f(0.891*side,0.454),7.572+extra,h);
        if (h.z>h.w) { return h; }
        var pos: vec2f = q-vec2f(3.656*side,5.801);
        for (var i: i32 = 1; i<9; i++) {
            var theta: f32 = f32(i)*0.12216;
            var n: vec2f = vec2f(side*sin(theta),cos(theta));
            h = trimSpan(pos,dir,n,1.68+extra,h);
        }
    }
    return h;
}
fn acrossVault(eye: vec3f, rd: vec3f, span: vec4f) -> vec4f {
    if (span.z>span.w || span.z>=177.0) { return vec4f(0.0,0.0,0.0,200.0); }
    var a: vec4f = family(eye,rd,span,0.797,0.0);
    var b: vec4f = family(eye,rd,span,-0.869,5.18);
    if (b.a<a.a) { return b; }
    return a;
}

fn arcade(eye: vec3f, rd: vec3f) -> vec4f {
    var q: vec2f = eye.xy-vec2f(2.31,0.0);
    var inside: bool = true;
    if (rigChanged()) {
        var corner: vec2f = max(vec2f(abs(q.x)-3.656,q.y-5.801),vec2f(0.0));
        inside = q.y>= -3.72 && dot(corner,corner)<=2.77 && abs(q.x)*0.891+q.y*0.454<7.57;
    }
    // The stretches of the ray inside the shell: one from within, up to two from outside.
    var h: vec4f = vec4f(0.0,0.0,200.0,200.0);
    var second: vec4f = vec4f(0.0);
    var twice: bool = false;
    if (inside) {
        h = bound(q,rd.xy,vec2f(0.0,1.0),7.481,0.599,h);
        for (var j: i32 = 0; j < 2; j++) {
            var s: f32 = 2.0*f32(j)-1.0;
            h = bound(q,rd.xy,vec2f(s*0.891,0.454),7.572,0.599,h);
            // Exact tangent fillet between the inclined wall and the soffit.
            var delta: vec2f = q-vec2f(3.656*s,5.801);
            var vv: f32 = max(0.0000001,dot(rd.xy,rd.xy));
            var mid: f32 = -dot(delta,rd.xy)/vv;
            var foot: vec2f = delta+rd.xy*mid;
            for (var j2: i32 = 0; j2 < 2; j2++) {
                var r: f32 = 1.68+0.599*f32(j2);
                var disc: f32 = r*r-dot(foot,foot);
                if (disc < 0.0) { continue; }
                var at: f32 = mid+sqrt(disc/vv);
                var n: vec2f = (delta+rd.xy*at)/r;
                if (n.y <= 0.454 || n.x*s < 0.0 || at < 0.0) { continue; }
                if (j2 == 0 && at < h.z) { h = vec4f(-n,at,h.w); }
                if (j2 == 1) { h.w = min(h.w,at); }
            }
        }
        if (rd.y < -0.00001) { h.w = min(h.w,(-3.72-eye.y)/rd.y); }
    } else {
        // From outside: the outer profile, the inner one, and the inner one
        // from behind. Direct3D would write out a loop whose length it knows.
        var outer: vec4f = vec4f(0.0);
        var inner: vec4f = vec4f(0.0);
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
            var dir: vec2f = rd.xy;
            var extra: f32 = 0.0;
            if (i==0) { extra = 0.599; }
            if (i==2) { dir = -rd.xy; }
            var slice: vec4f = profileSpan(q,dir,extra);
            if (i==0) {
                outer = slice;
                h = vec4f(outer.xy,max(0.0,outer.z),outer.w);
                if (h.w<h.z) { break; }
            } else if (i==1) {
                inner = slice;
                if (inner.z>=inner.w || inner.w<=h.z || inner.z>=outer.w) { break; }
                // The ray crosses the shell twice, or starts below it.
                h.w = -1.0;
                if (inner.z>h.z) { h.w = inner.z; }
            } else {
                second = vec4f(-slice.xy,inner.w,outer.w);
                twice = true;
            }
        }
    }
    var found: vec4f = vec4f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1) {
            if (found.a<180.0 || !twice) { break; }
            h = second;
        }
        found = acrossVault(eye,rd,h);
    }
    return found;
}

fn casting(q: vec2f, span: f32, cone: f32) -> f32 {
    var silt: f32 = fbm(q * vec2f(12.37, 2.13));
    var pore: f32 = mix(noise2(q * 117.0),0.51,smoothstep(0.002,0.014,cone));
    var pit: f32 = 1.0 - smoothstep(0.021, 0.054, length(vec2f(stripe(q.x + 0.21, 0.651), stripe(q.y, 1.451))));
    var divide: f32 = 1.0 - smoothstep(0.001, 0.012, stripe(q.y + 0.144, 1.451));
    var age: f32 = (0.691 + 0.391 * silt + 0.259 * pore) * (1.0 - (0.58 * pit + 0.28 * divide)*(1.0-smoothstep(0.012,0.121,cone)));
    var hairline: f32 = 1.0 - smoothstep(0.0, 0.013, stripe(q.x, 0.463));
    var patina: f32 = noise2(13.0 * q + vec2f(0.49 * silt));
    var edge: f32 = 1.0 - smoothstep(0.0, 0.036, 0.501 - abs(span));
    age *= 0.794 + 0.396 * patina - 0.15 * hairline + edge * 0.14;
    age *= 1.0 - 0.34 * smoothstep(0.64, 0.791, silt * 0.61 + pore * 0.39);
    return age;
}

fn concrete(p: vec3f, n: vec3f, rd: vec3f) -> vec3f {
    var lift: f32 = p.y + 0.46 * abs(p.x - 2.31);
    // Cross the soffit fillet in material space without stretching the grain.
    if (abs(n.y)>=0.62) { lift = p.x; }
    var span: f32 = wrap(p.z - 5.17 - 0.797 * (p.x - 2.31), 12.0);
    if (abs(span) > 0.498) { span = wrap(p.z - 5.17 + 0.869 * (p.x - 2.31) - 5.18, 12.0); }
    var q: vec2f = vec2f(span, lift);
    if (abs(n.z) > 0.36) { q.x = abs(p.x - 2.31) + 0.47 * p.y; }
    var cone: f32 = length(p-carriageEye())*rigFov()/(uniforms.resolution.y*max(0.127,abs(dot(rd,n))));
    var lamp: f32 = sat(dot(n, sunRay()));
    var age: f32 = casting(q,span,cone);
    if (abs(n.y)>0.49 && abs(n.y)<0.62) {
        age = mix(age,casting(vec2f(q.x,p.x),span,cone),smoothstep(0.49,0.62,abs(n.y)));
    }
    // Crisp cool cobalt-sky shadow fill vs warm travertine sunlit faces & turquoise salt bounce.
    var under: vec3f = mix(vec3f(0.303, 0.347, 0.481), vec3f(0.661, 0.557, 0.477), sat(-n.y));
    under += vec3f(0.02, 0.14, 0.19) * uniforms.brine * sat(0.24 - n.y) * (1.0 - 0.45 * sat(0.14 * p.y));
    var col: vec3f = under + vec3f(2.181, 1.821, 1.64) * lamp;
    col *= vec3f(1.08,0.947,0.88);
    col *= 0.74 + 0.26 * smoothstep(-3.62, 0.34, p.y);
    return col * age * (0.94 + 0.14 * sat(1.0 + dot(n, rd)));
}

fn station() -> f32 {
    var u: f32 = fract(uniforms.time+0.5+0.059*(uniforms.encounter-0.5))-0.5;
    return 4.541-346.0*(u-0.153*sin(6.28318531*u));
}

fn air(rd: vec3f) -> vec3f {
    var h: f32 = max(rd.y,0.0);
    var c: vec3f = mix(vec3f(0.054,0.438,1.194),vec3f(0.002,0.082,0.351),smoothstep(0.014,0.381,h));
    c = mix(c,vec3f(0.003,0.033,0.153),smoothstep(0.381,0.89,h));
    c += vec3f(0.59,0.621,0.672)*exp(-41.0*h);
    return c;
}

// Ease the extra horizon into the reflections as the camera turns.
fn sweep(x: f32) -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))
        +length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(x-1.0));
}

fn mesas(rd: vec3f, softness: f32) -> vec3f {
    var h: f32 = rd.y;
    var c: vec3f = air(rd);
    // Translucent crescent moon in the deep azure sky (upper-right).
    var axis: vec3f = normalize(vec3f(1.253, 0.421, 1.0));
    c += vec3f(0.062, 0.11, 0.18) * uniforms.moon * pow(sat(dot(rd, axis)), 13.0);
    if (h > 0.15) {
        var orbit: vec3f = axis;
        var v: vec3f = rd - orbit * dot(orbit, rd);
        var radius: f32 = 0.036 + 0.051 * uniforms.moon;
        var d: f32 = dot(v, v) / (radius * radius);
        if (d < 1.0 && dot(orbit, rd) > 0.0) {
            var n: vec3f = normalize(v / radius - orbit * sqrt(1.0 - d));
            var phaseLit: f32 = smoothstep(-0.08, 0.42, dot(n, normalize(vec3f(-0.34, 0.746, 0.588))));
            var marble: f32 = fbm(n.xy * 7.21 + vec2f(fbm(n.yz * 19.0) * 2.61));
            var limb: f32 = 1.0 - smoothstep(0.955, 1.0, d);
            c += vec3f(0.536, 0.661, 0.91) * phaseLit * (0.34 + 1.15 * marble) * limb;
        }
        return c;
    }
    var angle: f32 = atan2(rd.x,rd.z);
    var skyBlend: f32 = 1.0;
    if (abs(angle-0.39)>1.22 && rigChanged()) {
        skyBlend = sweep(rigFov());
        var offset: f32 = wrap(angle-0.39,6.28318530718);
        angle = 0.39+sign(offset)*1.22*(3.14159265-abs(offset))/1.92159265;
    }
    if (abs(angle-0.39)>1.22 || h< -0.03) { return c; }
    var x: f32 = clamp((0.5+(angle-0.39)/2.44)*2048.0-0.5,0.0,2046.999);
    var col: i32 = i32(x);
    var f: f32 = fract(x);
    for (var j: i32 = 0; j<4; j++) {
        var maxH: vec4f = mix(textureLoad(rimTex,vec2i(col,j),0),textureLoad(rimTex,vec2i(col+1,j),0),f);
        for (var k: i32 = 0; k<4; k++) {
            if (maxH[k]<h) { continue; }
            var row: i32 = 32*j+8*k;
            for (var m: i32 = 0; m<=8; m++) {
                var id: i32 = row+m;
                var b: vec4f = textureLoad(chalkTex,vec2i(col,id),0);
                var d: vec4f = textureLoad(chalkTex,vec2i(col+1,id),0);
                var q: vec4f = mix(b,d,f);
                if (q.x<h) { continue; }
                var prev: i32 = max(id-1,0);
                var l: vec4f = textureLoad(chalkTex,vec2i(col,prev),0);
                var r: vec4f = textureLoad(chalkTex,vec2i(col+1,prev),0);
                var bottom: vec4f = mix(l,r,f);
                var rise: f32 = q.x-bottom.x;
                var v: f32 = sat((h-bottom.x)/max(0.00001,rise));
                var across: f32 = mix(r.x-l.x,d.x-b.x,v);
                var stone: vec4f = mix(bottom,q,v);
                var n: vec3f = normalize(vec3f(-across*399.0,1.0,-rise*164.0));
                var sunlight: vec3f = normalize(vec3f(-0.897,0.527,-0.181));
                var lambert: f32 = smoothstep(0.16,0.96,dot(n,sunlight));
                var fill: vec3f = vec3f(0.065,0.158,0.391)*mix(0.76,1.63,n.y);
                var gypsum: vec3f = fill+vec3f(1.691,1.663,1.553)*lambert;
                var layer: f32 = 0.5+0.5*cos(h*411.0+stone.z*2.13+sin(14.1*angle));
                var line: f32 = 0.89+0.14*layer+0.076*stone.w;
                gypsum *= line*stone.y;
                var haze: f32 = 0.049+0.227*f32(id)/128.0+0.25*softness;
                return mix(c,mix(gypsum,vec3f(0.381,0.714,1.0),haze),skyBlend);
            }
        }
    }
    return c;
}

fn sediment(pos: vec2f) -> vec4f {
    var q: vec2f = pos-576.0*floor(pos/576.0);
    return textureLoad(saltTex,vec2i(q),0);
}

// Traverse the crust from the highest shelf down to the brine plane.
// Within each cell the height along a ray is a quadratic.
fn shoreHit(eye: vec3f, ray: vec3f, plane: f32) -> vec4f {
    var d: f32 = plane-0.355/(-ray.y);
    var v: vec2f = ray.xz*4.0;
    var inv: vec2f = vec2f(1.0)/max(vec2f(0.0000001),abs(v));
    var side: vec2f = step(vec2f(0.0),v);
    var base: vec2f = eye.xz*4.0;
    var cell: vec2f = floor(base+d*v);
    for (var i: i32 = 0; i<102; i++) {
        var uv: vec2f = base+v*d-cell;
        var leave: vec2f = abs(side-uv)*inv;
        var span: f32 = min(leave.x,leave.y);
        var a: vec4f = sediment(cell);
        var b: vec4f = sediment(cell+vec2f(1.0,0.0));
        var c: vec4f = sediment(cell+vec2f(0.0,1.0));
        var f: vec4f = sediment(cell+vec2f(1.0));
        var bend: f32 = f.x-c.x-b.x+a.x;
        var g: vec2f = vec2f(b.x,c.x)-vec2f(a.x);
        var y: f32 = ray.y*(d-plane)-a.x-dot(uv,g)-bend*uv.x*uv.y;
        var slope: f32 = ray.y-dot(g,v)-bend*dot(uv,v.yx);
        var disc: f32 = slope*slope+4.0*y*bend*v.x*v.y;
        var den: f32 = sqrt(max(0.0,disc))-slope;
        if (y<=0.0 || (disc>=0.0 && den*span>=2.0*y) || d+span>=plane) {
            var t: f32 = 0.0;
            if (y>0.0) { t = min(plane-d,2.0*y/max(0.0000001,den)); }
            var u: vec2f = clamp(uv+t*v,vec2f(0.0),vec2f(1.0));
            var field: vec4f = mix(mix(a,b,u.x),mix(c,f,u.x),u.y);
            return vec4f(min(d+t,plane),4.0*(g+bend*u.yx),field.y);
        }
        cell += step(leave,leave.yx)*sign(v);
        d += span;
    }
    return vec4f(plane,0.0,0.0,0.0);
}

fn brineCoord(p: vec2f) -> vec2f {
    var theta: f32 = p.y*0.0436332313;
    return vec2f(0.12*p.x+2.74*sin(theta),2.74*cos(theta)+0.041*p.x);
}
fn lake(p: vec3f, rd: vec3f, bank: vec4f) -> vec3f {
    var q: vec2f = brineCoord(p.xz);
    var tide: f32 = bank.w;
    var wav: vec2f = vec2f(0.73*sin(phase()),0.32*cos(phase()));
    var wave: f32 = noise2(q*vec2f(13.4,68.1)+wav);
    var fine: f32 = fbm(q*19.7);
    var wet: f32 = p.y+3.68;
    var edge: f32 = smoothstep(0.506,0.651,tide);
    var waterN: vec3f = normalize(vec3f(0.019*(fine-0.5),1.0,0.023*(wave-0.5)));
    var r: vec3f = reflect(rd,waterN);
    var env: vec3f = mesas(r,0.63);
    var water: vec3f = mix(vec3f(0.004,0.231,0.384),vec3f(0.061,0.918,0.989),sat(0.281*uniforms.brine+0.69*edge+0.06*fine));
    water *= 0.789+0.44*wave;
    var fresnel: f32 = 0.047+0.501*pulse(1.0+rd.y);
    water = mix(water,env,fresnel);
    var n: vec3f = normalize(vec3f(-bank.y,1.0,-bank.z));
    var light: f32 = sat(dot(n,sunRay()));
    var stripeEdge: f32 = 0.76+0.24*smoothstep(0.021,0.044,stripe(wet+fine*0.02,0.071));
    var crystal: f32 = noise2(q*231.0);
    var salt: vec3f = vec3f(0.311,0.551,0.701)+vec3f(2.4,2.11,1.81)*light;
    salt *= (0.44+0.49*fine+0.631*crystal)*stripeEdge;
    salt = mix(vec3f(0.023,0.347,0.39),salt,smoothstep(0.009,0.087,wet+0.012*crystal));
    water += vec3f(0.026,0.291,0.348)*sq(edge);
    var shadow: f32 = 0.38+0.62*smoothstep(2.71,5.11,abs(p.x-3.71));
    return mix(water,salt,smoothstep(0.006,0.019,wet))*shadow;
}
fn panorama(eye: vec3f, rd: vec3f) -> vec4f {
    var above: bool = rd.y>=-0.021;
    var d: f32 = 0.0;
    if (!above) { d = (-3.68-eye.y)/rd.y; }
    // Lift the extinction range with the eye. At grazing angles keep the
    // salt pans below the mesas instead of cutting to an opaque veil.
    var lift: f32 = smoothstep(3.0,11.0,eye.y);
    var span: f32 = 1.0+0.071*max(0.0,eye.y-3.0);
    var hazy: bool = lift>0.0 && d>121.0*span;
    var rim: vec3f = vec3f(0.0);
    if (above || hazy) { rim = mesas(vec3f(rd.x,max(-0.021,rd.y),rd.z),0.0); }
    if (above) { return vec4f(rim,186.0); }
    var shore: vec4f = shoreHit(eye,rd,d);
    var p: vec3f = eye+shore.x*rd;
    var sea: vec3f = lake(p,rd,shore);
    var haze: vec3f = vec3f(0.69,0.791,0.991);
    if (hazy) { haze = mix(haze,rim,lift*smoothstep(-0.091,-0.021,rd.y)); }
    sea = mix(sea,haze,smoothstep(121.0*span,225.0*span,d));
    return vec4f(sea,min(183.0,shore.x));
}

// Clip the box entry to a circular fillet in its cross-section.
// The exposed shoulders use the cylinder normal for the mirror ray.
fn eased(eye: vec2f, ray: vec2f, center: vec2f, radius: vec2f, bevel: f32, initial: vec4f) -> vec4f {
    var a: vec2f = eye-center;
    var at: vec2f = a+initial.a*ray;
    var inner: vec2f = radius-vec2f(bevel);
    if (abs(at.x)<=inner.x || abs(at.y)<=inner.y) { return initial; }
    var delta: vec2f = a-sign(at)*inner;
    var vv: f32 = max(dot(ray,ray),0.0000001);
    var mid: f32 = -dot(delta,ray)/vv;
    var q: vec2f = delta+ray*mid;
    var discr: f32 = bevel*bevel-dot(q,q);
    if (discr<0.0) { return vec4f(0.0,0.0,0.0,200.0); }
    var d: f32 = mid-sqrt(discr/vv);
    if (d<0.0) { return vec4f(0.0,0.0,0.0,200.0); }
    return vec4f(normalize(delta+ray*d),0.0,d);
}

// Intersect both shoulders of a flared concrete shoe. The cap and
// the shaft share a pitch and narrow toward the bearing plate.
fn buttress(p: vec3f, rd: vec3f, ext: vec2f, span: f32, slope: f32, initial: vec4f) -> vec4f {
    var hit: vec4f = initial;
    for (var j: i32 = 0; j<2; j++) {
        var s: f32 = 2.0*f32(j)-1.0;
        var n: vec3f = vec3f(s,slope,0.0);
        var outside: f32 = dot(n,p)-ext.x+abs(slope)*ext.y;
        var rate: f32 = dot(n,rd);
        if (outside+rate*hit.a<=0.0) { continue; }
        if (rate>=-0.000001) { return vec4f(0.0,0.0,0.0,200.0); }
        hit = vec4f(normalize(n),-outside/rate);
    }
    var q: vec3f = abs(p+rd*hit.a);
    if (q.y>ext.y+0.00002 || q.z>span+0.00002 || q.x>ext.x+0.00002) { return vec4f(0.0,0.0,0.0,200.0); }
    return hit;
}

fn tube(p: vec2f, v: vec2f, radius: f32, initial: vec4f) -> vec4f {
    var point: vec2f = p+v*initial.a;
    if (dot(point,point)<=radius*radius && abs(initial.z)>0.5) { return initial; }
    var vv: f32 = max(dot(v,v),0.0000001);
    var mid: f32 = -dot(p,v)/vv;
    var foot: vec2f = p+v*mid;
    var delta: f32 = radius*radius-dot(foot,foot);
    if (delta<=0.0) { return vec4f(0.0,0.0,0.0,200.0); }
    var d: f32 = mid-sqrt(delta/vv);
    if (d<initial.a-0.0001) { return vec4f(0.0,0.0,0.0,200.0); }
    return vec4f(normalize(p+v*d),0.0,d);
}

// Intersect a continuous extrusion, then select the next support along its length.
fn beam(eye: vec3f, rd: vec3f, c: vec2f, radius: vec2f, repeatZ: f32, halfSpan: f32) -> vec4f {
    var bar: vec4f = box(eye,rd,vec3f(c,eye.z),vec3f(radius,186.0));
    if (bar.a >= 186.0 || repeatZ < 0.01) { return bar; }
    var z: f32 = eye.z+rd.z*bar.a;
    var at: f32 = wrap(z,repeatZ);
    if (abs(at) <= halfSpan) { return bar; }
    return box(eye,rd,vec3f(c,z-at+repeatZ*(step(0.0,at)-step(0.000001,-rd.z))),vec3f(radius,halfSpan));
}
fn railbed(eye: vec3f, rd: vec3f, other: vec4f) -> vec4f {
    if (rd.y >= 0.0 && eye.y > 1.185) { return other; }
    var hit: vec4f = other;
    var n: vec3f = vec3f(0.0);
    var surface: i32 = 0;
    if (dot(rd.xy,rd.xy)<0.0000001) { return other; }
    var angle: f32 = atan2(rd.x,-rd.y);
    var column: i32 = i32(clamp((angle/6.28318530718+0.5)*2048.0,0.0,2047.0));
    var bits: vec4f = textureLoad(fanTex,vec2i(column,0),0);
    var mask: u32 = u32(bits.x) | (u32(bits.y)<<16u);
    while (mask!=0u) {
        var bit: u32 = mask & (~mask+1u);
        var k: i32 = i32(bitcast<u32>(f32(bit))>>23u)-127;
        mask ^= bit;
        var profileData: vec4f = textureLoad(profileTex,vec2i(k,0),0);
        var c: vec2f = profileData.xy;
        var r: vec2f = profileData.zw;
        var repeatData: vec2f = textureLoad(profileTex,vec2i(k,1),0).xy;
        var pitch: f32 = repeatData.x;
        var halfSpan: f32 = repeatData.y;
        // One way through the loop. A miss is a hit at 200, which the last test
        // refuses. A continue for every miss makes the compile time explode.
        var beamHit: vec4f = vec4f(0.0,0.0,0.0,200.0);
        if (!(rd.y < 0.0 && eye.y+rd.y*hit.a > c.y+r.y+0.00001)) {
            var origin: vec3f = eye;
            if (k > 13 && k <= 20) { origin.z = eye.z-mile(); }
            beamHit = beam(origin,rd,c,r,pitch,halfSpan);
            if (k > 13 && k <= 20 && abs(eye.z-mile()+beamHit.a*rd.z) > 5.863) { beamHit.a = 200.0; }
        }
        if (beamHit.a < hit.a) {
            if (k == 17) {
                var rel: vec2f = eye.xy-c;
                var den: f32 = max(0.000001,dot(rd.xy,rd.xy));
                var at: f32 = -dot(rel,rd.xy)/den;
                var q: vec2f = rel+at*rd.xy;
                var det: f32 = r.x*r.x-dot(q,q);
                beamHit.a = 200.0;
                if (det >= 0.0) {
                    beamHit.a = at-sqrt(det/den);
                    beamHit = vec4f(normalize(rel+beamHit.a*rd.xy),0.0,beamHit.a);
                    if (beamHit.a > hit.a || abs(eye.z-mile()+beamHit.a*rd.z) > 5.863) { beamHit.a = 200.0; }
                }
            } else if (k == 14 || k == 16) {
                beamHit = eased(eye.xy,rd.xy,c,r,0.048,beamHit);
                if (abs(eye.z-mile()+beamHit.a*rd.z)>5.863) { beamHit.a = 200.0; }
            } else if (k == 26) {
                beamHit = box(vec3f(eye.xy,eye.z-mile()),rd,vec3f(c,2.299),vec3f(r,0.167));
                if (beamHit.a < hit.a) {
                    var seat: vec4f = eased(vec2f(eye.y,eye.z-mile()),rd.yz,vec2f(c.y,2.299),vec2f(r.y,0.167),0.114,vec4f(beamHit.yzx,beamHit.a));
                    if (abs(eye.x+seat.a*rd.x-c.x)>r.x) { seat.a = 200.0; }
                    beamHit = vec4f(seat.zxy,seat.a);
                }
            } else if (k == 15 || k == 19) {
                var along: f32 = pitch*floor((eye.z-mile()+beamHit.a*rd.z)/pitch+0.5);
                var post: vec4f = tube(vec2f(eye.x-c.x,eye.z-mile()-along),rd.xz,r.x,vec4f(beamHit.xzy,beamHit.a));
                if (abs(eye.y+post.a*rd.y-c.y)>r.y+0.00001) { post.a = 200.0; }
                beamHit = vec4f(post.xzy,post.a);
            } else if (k==10 || k==30 || k==31) {
                var zc: f32 = eye.z+rd.z*beamHit.a;
                var tilt: f32 = 0.083;
                if (k==30) { tilt = 0.393; }
                if (k==31) { tilt = -0.481; }
                beamHit = buttress(eye-vec3f(c,zc-wrap(zc,pitch)),rd,r,halfSpan,tilt,beamHit);
            } else if ((k == 6 || k == 7 || k == 3 || k==9 || k==24 || k==25 || k == 21 || k == 22 || k == 27 || k == 28 || k==29) && abs(beamHit.z)<0.5) {
                beamHit = eased(eye.xy,rd.xy,c,r,min(0.039,r.y*0.73),beamHit);
                if (pitch>0.0 && abs(wrap(eye.z+beamHit.a*rd.z,pitch))>halfSpan) { beamHit.a = 200.0; }
            }
        }
        if (beamHit.a < hit.a) {
            n = beamHit.xyz;
            surface = k+1;
            hit.a = beamHit.a;
        }
    }
    if (surface == 0) { return other; }
    var p: vec3f = eye+rd*hit.a;
    // The vault towards the sun, then in the polish, by one call.
    // Direct3D would write out a loop whose length it knows.
    var polished: bool = surface==4 || surface==7 || surface==8 || (surface>=15 && surface<=19 && surface!=16) || surface==22 || surface==23;
    var mirrored: vec4f = vec4f(0.0);
    var solar: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1 && !polished) { break; }
        var way: vec3f = sunRay();
        if (i==1) { way = reflect(rd,n); }
        mirrored = arcade(p,way);
        if (i==0) { solar = smoothstep(121.0,169.0,mirrored.a); }
    }
    if (surface==11 || surface==31 || surface==32) {
        var lit: vec3f = p+sunRay()*((-0.326-p.y)/sunRay().y);
        var gap: f32 = max(abs(lit.x-5.18)-1.462,stripe(lit.z,2.25)-0.183);
        solar *= 0.387+0.613*smoothstep(-0.052,0.044,gap);
    }
    if (p.x > 3.1 && p.y < 0.51) {
        var s: vec3f = sunRay();
        var caster: vec3f = p+s*((1.671-p.y)/s.y);
        var zDist: f32 = abs(wrap(caster.z-mile()-station()-56.0,346.0));
        solar *= smoothstep(-0.039,0.019,max(abs(caster.x-5.18)-1.387,zDist-54.681));
    }
    var z: f32 = wrap(p.z,144.0);
    if ((surface >= 15 && surface <= 21) || surface==27) { z = p.z-mile(); }
    var uv: vec2f = vec2f(p.x+p.y,z);
    // Fade to the next length of rail at the wrap. Repeat only the
    // grain lookups inside the overlap, keeping fasteners in rail space.
    var joinWeight: f32 = smoothstep(68.0,72.0,z);
    var endFace: f32 = smoothstep(0.41,0.59,abs(n.z));
    if (endFace>=1.0) { uv = p.xy; }
    var across: vec2f = vec2f(p.x+p.y,z-144.0);
    var brushed: f32 = noise2(uv*vec2f(191.0,0.37));
    var cone: f32 = hit.a*rigFov()/max(0.15,abs(dot(n,rd)))/uniforms.resolution.y;
    if (joinWeight>0.0 && endFace<1.0) { brushed = mix(brushed,noise2(across*vec2f(191.0,0.37)),joinWeight); }
    if (endFace>0.0 && endFace<1.0) { brushed = mix(brushed,noise2(p.xy*vec2f(191.0,0.37)),endFace); }
    brushed = mix(brushed,0.5,smoothstep(0.001,0.03,cone));
    var sand: f32 = noise2(uv*131.0);
    if (joinWeight>0.0 && endFace<1.0) { sand = mix(sand,noise2(across*131.0),joinWeight); }
    if (endFace>0.0 && endFace<1.0) { sand = mix(sand,noise2(p.xy*131.0),endFace); }
    sand = mix(sand,0.5,smoothstep(0.002,0.021,cone));
    var pinRow: f32 = stripe(z,1.125);
    var sidePin: f32 = 1.0-smoothstep(0.009,0.021,length(vec2f(stripe(p.x+p.y,0.221),pinRow)));
    var facePin: f32 = 1.0-smoothstep(0.009,0.021,length(vec2f(stripe(p.x,0.221),pinRow)));
    var pin: f32 = mix(sidePin,facePin,endFace);
    var steel: vec3f = alloy(n,rd,0.81);
    var color: vec3f = steel*(0.71+0.49*brushed);
    if (surface == 1 || surface == 14) {
        var joint: f32 = min(stripe(uv.x,0.71),stripe(z,2.25));
        var seam: f32 = smoothstep(0.001,0.013,joint);
        var aging: f32 = fbm(uv*vec2f(3.0,2.41));
        if (joinWeight>0.0 && endFace<1.0) { aging = mix(aging,fbm(across*vec2f(3.0,2.41)),joinWeight); }
        if (endFace>0.0 && endFace<1.0) { aging = mix(aging,fbm(p.xy*vec2f(3.0,2.41)),endFace); }
        var concreteColor: vec3f = vec3f(1.53,1.34,1.169)*(0.26+0.93*aging+0.52*sand);
        color = concreteColor*(0.199+0.801*seam);
        if (p.x > 1.19 && surface == 1) {
            color = steel*(0.041+0.076*mix(smoothstep(0.002,0.011,stripe(z,0.03125)),0.67,smoothstep(1.9,6.9,hit.a)));
        }
        if (abs(p.x-0.223) < 0.039 && surface == 1) { color *= mix(0.17+0.56*smoothstep(0.004,0.014,stripe(z,0.03125)),0.42,smoothstep(1.3,5.61,hit.a)); }
        color *= 0.47+0.53*sat(n.y);
    } else if (surface == 15 || surface == 17 || surface == 19) {
        var polishRay: vec3f = reflect(rd,n);
        var frame: vec4f = mirrored;
        var reflectedSpan: vec3f = air(polishRay)*0.47;
        if (frame.a<120.0) {
            reflectedSpan = vec3f(1.04,0.91,0.84)*(0.19+1.493*sat(dot(sunRay(),frame.xyz)));
        }
        var gloss: f32 = 0.029+0.341*pulse(1.0-sat(-dot(n,rd)));
        var enamel: vec3f = vec3f(0.593,0.009,0.011)*(0.228+0.401*sand+0.617*n.y);
        color = enamel+gloss*reflectedSpan;
        color += vec3f(1.23,0.861,0.73)*pow(sat(dot(n,vec3f(0.821,0.571,0.0))),44.0);
        color *= 0.54+0.46*smoothstep(0.0,0.013,stripe(z,1.41));
        if (abs(p.y-0.837)<0.003) { color *= 0.08; }
        if (p.y<0.82 && surface!=19) { color *= vec3f(0.72,0.206,0.161);
            var strip: f32 = smoothstep(0.79,0.997,cos(13.41*p.y-1.61*polishRay.y));
            var lacquer: vec3f = vec3f(0.427,0.021,0.018)*(0.37+0.54*sand);
            color += (0.47+0.46*strip)*lacquer+vec3f(0.046,0.021,0.018)*strip; }
        if (surface==19) { color *= 0.16+0.17*sat(n.y); }
    } else if (surface==27) {
        var seat: vec2f = vec2f(p.x,z-2.299);
        var grain: f32 = noise2(seat*397.0);
        var thread: f32 = min(abs(abs(seat.y)-0.093),abs(seat.x+0.743));
        var welt: f32 = exp(-261.0*thread);
        var stitch: f32 = (1.0-smoothstep(0.0011,0.0032,thread))*step(0.003,stripe(seat.x,0.013));
        color = vec3f(0.501,0.071,0.047)*(0.361+0.941*grain)*(0.23+0.77*n.y);
        color *= 1.0-0.71*welt;
        color += stitch*vec3f(1.071,0.618,0.27);
        color += vec3f(0.231,0.053,0.021)*exp(-10731.0*sq(thread-0.011));
        color += vec3f(0.67,0.439,0.316)*pow(sat(dot(n,normalize(vec3f(0.0,0.776,-0.62)))),27.0);
    } else {
        if (surface == 10 || surface == 26 || surface == 9 || surface == 13) { color *= 0.36; }
        if (stripe(z,4.5) < 0.016) { color *= 0.113; }
        if (surface < 15 && n.y < 0.01) { color *= 0.711+0.19*mix(sq(sin(91.0*p.y)),0.5,smoothstep(0.004,0.034,cone)); }
    }
    var fastener: f32 = length(vec2f(p.y-0.031,stripe(z,1.125)));
    if (surface == 4 && fastener < 0.059) {
        color = vec3f(0.048)*(0.69+2.13*step(0.041,fastener));
    }
    if (surface == 14) {
        var bandZ: f32 = stripe(z,4.5);
        var side: vec2f = vec2f(p.x+bandZ,p.y);
        var run: f32 = fbm(side*vec2f(19.0,1.79));
        color *= 0.981+0.37*noise2(51.0*side)-0.67*smoothstep(0.411,0.741,run);
        color *= 1.0-0.39*exp(-7.3*abs(p.y+0.847));
    }
    if (surface == 4 || surface == 6 || surface == 7 || (surface >= 22 && surface!=27)) {
        color *= 0.721+0.51*mix(mix(noise2(vec2f(78.3*p.y,2.1*z)),noise2(vec2f(78.3*p.y,2.1*across.y)),joinWeight),0.5,smoothstep(0.003,0.036,cone));
        color *= 1.0-0.36*exp(-247.0*stripe(z,1.125));
        var lamp: f32 = pow(sat(dot(rd,normalize(vec3f(4.09,-1.44,3.2+0.71*sin(phase()))))),97.0);
        color += vec3f(1.371,1.201,1.01)*lamp*sq(brushed);
    }
    if (surface == 4 || surface == 7 || surface == 8 || surface == 22 || surface == 23) {
        var track: f32 = abs(stripe(p.x-4.161,2.038));
        var groove: f32 = 1.0-smoothstep(0.029,0.041,track);
        var r: vec3f = reflect(rd,n);
        var canopy: vec4f = mirrored;
        var sky: vec3f = air(r);
        if (canopy.a<148.0) { sky = mix(vec3f(0.481,0.41,0.311)*(0.42+sat(dot(sunRay(),canopy.xyz))),sky,smoothstep(56.0,148.0,canopy.a)); }
        color = 0.224*color+0.389*mix(sky,vec3f(dot(sky,vec3f(0.21,0.61,0.18))),0.536);
        color *= (0.31+0.782*smoothstep(0.0,0.41,abs(n.y)))*(1.0-0.89*groove);
        var rust: f32 = noise2(vec2f(p.y*29.0,z*2.431));
        if (joinWeight>0.0) { rust = mix(rust,noise2(vec2f(p.y*29.0,across.y*2.431)),joinWeight); }
        color *= 0.56+0.56*rust+0.41*brushed;
        var shine: f32 = sat(dot(n,normalize(vec3f(-0.776,0.67,0.0))));
        color += vec3f(1.6,1.29,1.12)*pow(shine,38.0);
    }
    if (surface == 28 || surface == 29) {
        var base: vec2f = vec2f(p.y-0.101,stripe(z,2.25));
        if (surface==29) { base.x += 0.37; }
        var bolt: f32 = max(abs(base.x),abs(base.x)*0.5+0.866*base.y);
        color *= vec3f(0.287,0.279,0.271)*(0.46+sand);
        color *= 0.18+0.82*smoothstep(0.031,0.051,bolt);
        if (bolt<0.022) { color = vec3f(0.476,0.461,0.439)*(0.71+brushed); }
    }
    if (surface == 2 || surface == 3 || surface == 13 || surface==10 || surface==26) {
        color *= 0.16+0.37*smoothstep(0.02,0.14,n.y);
        color *= vec3f(1.0,0.887,0.762);
        var row: f32 = stripe(z,1.125);
        var bead: f32 = length(vec2f(row,abs(p.y-0.073)));
        color *= 0.22+0.78*smoothstep(0.014,0.026,bead);
        if (bead<0.013) { color += vec3f(0.431,0.398,0.353); }
    }
    if (surface==11 || surface==31 || surface==32) {
        var height: f32 = p.y+1.051;
        var joint: f32 = min(stripe(height-0.097,0.473),stripe(p.x+0.13,0.636));
        var cap: f32 = stripe(z,4.5);
        var st: vec2f = vec2f(cap+p.x,p.y);
        var fluting: f32 = fbm(st*vec2f(31.0,1.761));
        var streak: f32 = smoothstep(0.393,0.735,fluting);
        var slurry: f32 = noise2(st*57.0);
        var bedding: f32 = stripe(p.y-0.071,0.061);
        var screw: f32 = length(vec2f(stripe(st.x,0.294),stripe(p.y+0.023,0.363)));
        var scale: f32 = (0.72+0.36*slurry+0.22*sand-0.51*streak);
        var occlusion: f32 = 0.421+0.521*smoothstep(0.0,0.391,abs(height+0.151));
        var wear: f32 = 0.461+0.539*smoothstep(0.0,0.007,joint);
        wear *= 0.287+0.71*smoothstep(0.012,0.021,screw);
        wear *= 0.73+0.27*smoothstep(0.0,0.006,bedding);
        color = vec3f(1.521,1.248,0.993)*scale*wear*occlusion*(0.46+0.89*sat(dot(n,sunRay())));
        color += vec3f(0.048,0.126,0.148)*uniforms.brine;
    }
    if (surface==10 || surface==25 || surface==26 || surface==30) {
        var zeta: f32 = wrap(z,4.5);
        var bolt: f32 = length(vec2f(stripe(zeta-0.06,0.158),p.y+0.581));
        var treads: f32 = 0.5+0.5*cos(p.y*131.0);
        color *= vec3f(0.231,0.238,0.249)*(0.48+0.79*brushed+0.19*treads);
        var cutEdge: f32 = 1.0-smoothstep(0.002,0.016,abs(abs(zeta)-0.296));
        color += vec3f(0.271,0.287,0.321)*(cutEdge+pow(sat(dot(n,normalize(vec3f(-0.811,0.58,0.0)))),21.0));
        if (surface==30) { color *= 0.17+0.52*treads; }
        if (bolt<0.041) { color *= 0.146; }
        if (bolt<0.022) { color = steel*(0.16+0.21*n.y); }
    }
    if (surface == 18) {
        color += vec3f(0.631,0.564,0.389)*pow(sat(dot(n,normalize(vec3f(0.69,0.721,0.0)))),27.0);
    }
    if (surface == 21) {
        var screw: f32 = length(vec2f(p.y-0.791,stripe(z,1.41)));
        color = mix(steel*0.48,vec3f(0.146,0.006,0.014),smoothstep(0.018,0.024,screw));
        if (screw<0.011) { color = vec3f(0.023); }
    }
    if (surface == 16 || surface == 20) {
        var bounce: vec3f = reflect(rd,n);
        var panel: vec3f = mix(vec3f(0.042,0.023,0.027),vec3f(0.513,0.257,0.214),smoothstep(0.09,0.41,bounce.x));
        panel += vec3f(0.46,0.513,0.719)*smoothstep(0.761,0.826,abs(bounce.z));
        color = panel+vec3f(2.7,2.36,2.13)*exp(-46.0*abs(bounce.x+0.518));
        color *= 0.41+0.64*smoothstep(0.913,0.971,p.y);
    }
    if (surface == 18) {
        var rr: vec3f = reflect(rd,n);
        var span: vec4f = mirrored;
        var bright: f32 = 0.34+1.47*sat(dot(span.xyz,sunRay()));
        if (span.a < 111.0) { color = mix(color,vec3f(1.0,0.93,0.85)*bright,0.761); }
        color *= 0.53+0.91*smoothstep(0.28,0.51,abs(rr.y));
        color += vec3f(4.0,3.619,3.142)*pow(sat(dot(n,normalize(vec3f(0.921,0.41,0.0)))),97.0);
    }
    color *= mix(vec3f(0.154,0.191,0.289),vec3f(1.0),max(solar,0.341*step(14.99,f32(surface))*step(f32(surface),20.01)));
    if (surface == 1 && p.x>1.19) {
        var joint: f32 = min(stripe(p.x+0.044,0.351),stripe(z,1.125));
        var rib: f32 = smoothstep(0.002,0.005,joint);
        color *= 0.46+0.79*mix(sand,brushed,0.36);
        color += vec3f(0.066,0.053,0.045)*(1.0-rib);
    }
    color *= 1.0-0.69*pin;
    if (surface >= 4 && surface <= 14) { color *= 0.56+0.44*smoothstep(-0.79,0.32,p.y); }
    return vec4f(color,hit.a);
}

// Superelliptic cross-sections. The lower chine arrives first, then the cab rises
// into a rounded roof. Matching caps let the last coach clear the same loading gauge.
fn hull(q: vec3f) -> f32 {
    var s: f32 = min(q.z,112.0-q.z);
    var shoulder: f32 = smoothstep(-0.66,6.41,s);
    var radius: f32 = sqrt(max(0.00001,1.0-sq(1.0-sat(s*0.364))));
    var width: f32 = (1.151+0.334*shoulder)*radius;
    var height: f32 = (0.363+1.194*shoulder)*radius;
    var y: f32 = q.y-0.831-1.148*shoulder;
    var x: f32 = abs(q.x)/(width+0.004);
    var h: f32 = abs(y)/(height+0.004);
    // Ease the circular prow into the coach cross-section without a
    // change of tangent at the glazing or at the end of the taper.
    var roundGauge: f32 = sqrt(x*x+h*h);
    var sideGauge: f32 = sqrt(sqrt(pulse(x)+pulse(h)));
    var d: f32 = (mix(roundGauge,sideGauge,shoulder)-1.0)*min(width,height);
    return max(-s,d);
}
fn hullNormal(p: vec3f) -> vec3f {
    var k: vec2f = vec2f(0.0031,0.0);
    return normalize(vec3f(hull(p+k.xyy)-hull(p-k.xyy),hull(p+k.yxy)-hull(p-k.yxy),hull(p+k.yyx)-hull(p-k.yyx)));
}

fn reflected(p: vec3f, rd: vec3f, n: vec3f, vault: vec4f) -> vec3f {
    var r: vec3f = reflect(rd, n);
    var hue: f32 = smoothstep(-0.03, 0.067, r.y);
    var env: vec3f = mix(mix(vec3f(0.32, 0.34, 0.40), vec3f(0.10, 0.58, 0.78), uniforms.brine), air(r), hue);
    env += vec3f(0.94, 0.86, 0.74) * smoothstep(0.02, 0.24, abs(r.y)) * step(0.0, -r.y);
    if (vault.a < 132.0) {
        // Crisp bright sunlit ivory-white concrete arch ribbons wrapping smoothly over the crimson nose.
        var archLit: f32 = 0.58 + 1.05 * sat(dot(vault.xyz, sunRay()));
        env = mix(vec3f(1.52, 1.38, 1.22) * archLit, env, smoothstep(58.0, 132.0, vault.a));
    } else if (abs(r.y) < 0.145) {
        env = mix(env, mesas(r, 0.11), 0.90);
    }
    if (r.y < -0.031 && vault.a>=132.0) {
        var road: vec3f = p+r*(-p.y/r.y);
        var rib: f32 = stripe(road.z,2.25);
        var edge: f32 = 1.0-smoothstep(0.011,0.074,rib);
        var sill: vec3f = vec3f(0.171,0.127,0.093)*(0.23+0.62*smoothstep(0.007,0.031,stripe(road.x,0.199)));
        var deck: f32 = 1.0-smoothstep(1.191,1.26,road.x);
        var pigment: vec3f = mix(sill,vec3f(1.09,0.971,0.927),deck);
        pigment *= 1.0-0.72*edge;
        env = mix(env,pigment,smoothstep(0.031,0.146,-r.y)*smoothstep(-1.71,-1.22,road.x));
    }
    return env;
}

fn shadeExpressFinish(shell: vec3f, p: vec3f, q: vec3f, rd: vec3f, n: vec3f, z: f32, u: f32, high: f32, glass: f32, enamel: f32, mullion: f32, light: f32, coupling: f32, vault: vec4f) -> vec3f {
    var sun: vec3f = sunRay();
    var diffuse: f32 = sat(dot(sun, n));
    var r: vec3f = reflect(rd, n);
    var facing: f32 = sat(-dot(n, rd));
    // Stronger automotive clearcoat Fresnel & deep candy-carmine richness.
    var edge: f32 = 0.015 + 0.492 * pow(1.0 - facing, 3.8);
    var coat: f32 = 0.28 + 0.78 * uniforms.polish;
    var deepRed: vec3f = mix(shell * vec3f(0.62, 0.58, 0.76), shell * vec3f(1.01, 0.80, 0.86), sat(0.22 + 0.78 * diffuse));
    var bodyCol: vec3f = mix(deepRed, shell, glass);
    var env: vec3f = reflected(p, rd, n, vault);
    var glint: f32 = sat(dot(sun, r));
    var bounce: vec3f = normalize(vec3f(0.36, 0.78, 0.51));
    var catchlight: f32 = sat(dot(bounce, r));
    var spark: f32 = pow(glint, 640.0);
    // Soften harsh awning shadow clip on the nose while preserving crisp vault light rhythm.
    var c: vec3f = bodyCol * (0.107 + 0.07 * n.y + 0.817 * diffuse * (0.28 + 0.72 * light));
    c += env * (edge + 0.013 + glass * 0.068) * coat * (1.0 - 0.80 * mullion) * (0.50 + 0.50 * enamel);
    // Smoked panoramic windshield optical starburst flare.
    if (glass > 0.4 && z < 5.71) {
        var glare: vec2f = vec2f(q.x+0.371,0.741*(z-3.35));
        var starAng: f32 = atan2(glare.y,glare.x+0.00001);
        var spikes: f32 = pow(abs(cos(3.0 * starAng)), 16.0);
        var starCore: f32 = pow(catchlight,241.0)*0.17;
        var dist: f32 = dot(glare,glare);
        starCore += (30.0*exp(-719.0*dist)+exp(-27.0*dist)*(0.89+3.1*spikes))*pow(sat(rd.z),5.0);
        c += vec3f(1.55, 1.62, 1.78) * starCore * glass;
    }
    var pinstripe: f32 = abs(high-0.864-0.023*cos(z*2.4));
    if (z > 3.0 && pinstripe < 0.023) { c += vec3f(0.206,0.167,0.129)*light; }
    if (z < 5.7) {
        var joint: f32 = abs(z-0.869-0.171*high*high+0.226*u);
        c *= 1.0-0.74*(1.0-smoothstep(0.002,0.011,joint))*(1.0-smoothstep(1.47,1.61,high));
        var wipe: f32 = abs(z-2.66-0.07*u-0.19*sq(u));
        if (wipe < 0.021 && glass > 0.5) { c *= 0.14; }
        if (wipe < 0.029 && wipe > 0.021 && glass > 0.5) { c += vec3f(0.081)*light; }
    }
    if (z<6.38) {
        var clear: f32 = 1.0-smoothstep(4.96,6.38,z);
        var bevel: f32 = sat((high-0.72)*0.791);
        var glaze: f32 = smoothstep(0.24,0.83,n.y);
        var tint: vec3f = vec3f(0.96,0.094,0.073);
        var fire: f32 = exp(-26.0*abs(r.y+0.009+0.086*r.z));
        var peak: f32 = pow(sat(dot(r,normalize(vec3f(-0.17,0.31,-0.937)))),93.0);
        var chrome: f32 = 0.11+0.92*smoothstep(0.39,1.31,env.x);
        c *= 1.0-clear*(1.0-glass)*(0.29+0.24*glaze-0.143*bevel);
        c += clear*(1.0-glass)*((0.037+0.184*glaze)*chrome*env*tint+vec3f(0.091,0.027,0.011)*fire);
        c += clear*(vec3f(0.73,0.238,0.137)*peak+vec3f(0.51,0.025,0.022)*pow(sat(dot(r,normalize(vec3f(-0.36,0.777,-0.51)))),51.0));
    }
    if (z<3.81) {
        var gleam: f32 = sq((high-1.031-0.176*z)*6.17)+sq((z-0.564)*2.49)+sq((q.x+0.199)*2.01);
        var flare: f32 = sq((high-1.181-0.182*z)*35.21)+sq((z-0.563)*20.13)+sq((q.x+0.213)*7.9);
        var sparkRed: vec3f = vec3f(2.71,1.281,1.111)*exp(-flare);
        c += (sparkRed+vec3f(0.961,0.072,0.045)*exp(-gleam))*(0.41+0.76*light);
    }
    var shoulder: f32 = sat(dot(normalize(vec3f(-0.57, 0.28, -0.84)), r));
    c += vec3f(1.82, 1.04, 0.72) * (3.9 * pow(shoulder, 520.0) + 0.20 * pow(shoulder, 48.0));
    c += vec3f(1.15, 1.04, 0.88) * (0.35 + 0.65 * light) * (34.0 * spark + 0.48 * pow(glint, 42.0));
    c *= 0.10 + 0.90 * smoothstep(0.48, 1.28, high);
    if (coupling < 0.126 && z > 8.0) {
        c *= 0.031 + 0.21 * sq(sin(coupling * 169.0));
    }
    // Crisp glowing white micro-LED headlight dots along the lower nose bevel.
    if (z < 3.31) {
        var y: f32 = high - 0.616 - 0.277 * z;
        var strip: f32 = length(vec2f(y, max(0.0, abs(z - 2.161) - 0.441)));
        if (strip < 0.074 && u > 0.709) {
            c *= 0.04;
            var dotDist: f32 = length(vec2f(y, stripe(z - 0.017, 0.214)));
            c += vec3f(5.2, 6.2, 7.4) * (1.0 - smoothstep(0.017, 0.040, dotDist));
        }
        c += vec3f(0.10, 0.19, 0.29) * exp(-10.5 * strip) * step(0.81, u);
    }
    return c;
}

fn paint(p: vec3f, q: vec3f, rd: vec3f) -> vec3f {
    var n: vec3f = hullNormal(q);
    var lobe: f32 = stripe(q.z-7.0,14.0);
    var panel: f32 = sin(3.14159265*q.z);
    var kink: f32 = exp(-223.0*sq(lobe-5.67))-exp(-174.0*sq(lobe-6.66));
    var trim: f32 = 0.11*exp(-sq((q.y-0.831)*21.71))-0.061*exp(-sq((q.y-0.974)*13.3));
    var bend: f32 = smoothstep(5.91,6.41,min(q.z,112.0-q.z));
    n = normalize(n+vec3f(0.0,trim+0.0009*panel,0.0021*panel+0.029*kink)*bend);
    var z: f32 = min(q.z,112.0-q.z);
    var u: f32 = abs(q.x);
    var high: f32 = 0.418+(q.y-0.418)*1.09;
    var pitch: f32 = wrap(q.z-7.0,14.0);
    var coupling: f32 = 7.0-abs(pitch);
    var seam: f32 = stripe(pitch,2.0);
    var sill: f32 = 1.802+0.041*sin(0.317*pitch);
    var belt: f32 = min(high-sill,2.791-high);
    var lengthwise: f32 = min(z-6.42,coupling-0.91);
    var mask: f32 = min(belt,lengthwise)-0.061*exp(-7.0*min(abs(belt),abs(lengthwise)));
    var glass: f32 = smoothstep(-0.011,0.021,mask);
    var brow: f32 = z-2.131-0.791*sq(u);
    var pane: f32 = min(min(high-1.665-0.271*u,3.881-high),min(brow,5.97-z));
    glass = max(glass,smoothstep(-0.041,0.019,pane));
    // The vault towards the sun, then in the paint, by one call.
    var light: f32 = 0.0;
    var vault: vec4f = vec4f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var way: vec3f = sunRay();
        if (i==1) { way = reflect(rd,n); }
        vault = arcade(p,way);
        if (i==0) { light = smoothstep(121.0,169.0,vault.a); }
    }
    var facing: f32 = sat(-dot(n,rd));
    // Integrate the clearcoat grain when its projected wavelength drops below one pixel.
    var footprint: f32 = length(p-carriageEye())*rigFov()/(max(0.13,facing)*uniforms.resolution.y);
    var flake: f32 = noise2(vec2f(z+q.y,q.y+u*0.43)*117.0);
    var fleck: f32 = 0.5+(flake-0.5)*(1.0-smoothstep(0.0021,0.014,footprint));
    var ruby: vec3f = vec3f(0.661,0.0016,0.008)*(0.889+0.199*fleck);
    var tinted: vec3f = vec3f(0.001,0.007,0.016);
    if (glass > 0.01) {
        var frame: f32 = min(abs(seam-0.95),min(abs(mask),abs(pane)));
        tinted += vec3f(0.013,0.019,0.037)*smoothstep(0.0,0.411,high-1.71);
        if (z > 6.19) {
            tinted += vec3f(0.063,0.061,0.051)*exp(-6.61*abs(high-2.133))*sq(sin(3.14159265*z));
            var cabin: f32 = z+0.31*rd.z/max(0.047,abs(rd.x));
            var headrest: f32 = length(vec2f(stripe(cabin,1.0),max(0.0,high-2.073)));
            tinted += vec3f(0.083,0.057,0.037)*(1.0-smoothstep(0.111,0.153,headrest));
            if (frame < 0.054) { tinted *= 0.093; }
        } else {
            if (u > 1.04 && z < 4.96 && abs(high-2.86) < 0.031) { tinted *= 0.13; }
        }
    }
    var shell: vec3f = mix(ruby,tinted,glass);
    var jamb: f32 = min(abs(seam-0.953),abs(lengthwise-0.124));
    var visor: f32 = smoothstep(0.061,0.144,mask);
    var mullion: f32 = (1.0-smoothstep(0.011,0.034,jamb))*visor;
    var enamel: f32 = smoothstep(0.009,0.024,min(abs(mask),abs(pane)));
    var studs: f32 = length(vec2f(stripe(q.z,0.214),high-0.714));
    if (studs < 0.021) { shell *= 0.117; }
    shell *= (0.221+0.779*enamel)*(1.0-0.87*mullion);
    var bevel: f32 = min(abs(high-0.791-0.673*smoothstep(0.011,6.11,z)),abs(high-0.813));
    var access: f32 = min(abs(coupling-1.37),abs(coupling-0.29));
    var service: f32 = min(min(high-0.81,2.979-high),z-6.8);
    if (access < 0.021 && service > 0.0) { shell *= 0.17; }
    if (access < 0.041 && service > 0.0) { shell *= 1.27; }
    if (bevel < 0.019 || (abs(coupling-1.531) < 0.014 && z>6.8) || abs(pane) < 0.037 || abs(mask) < 0.047) { shell *= 0.21; }
    if (bevel < 0.043 && bevel > 0.019) { shell *= 1.31; }
    return shadeExpressFinish(shell,p,q,rd,n,z,u,high,glass,enamel,mullion,light,coupling,vault);
}

// The coach is a constant fourth-power cross-section. Its derivative along the
// ray has one root. Split there and bisect the decreasing half for the first hit.
fn section(a: vec2f) -> f32 { return pulse(a.x)+pulse(a.y); }
fn carriage(eye: vec3f, rd: vec3f, first: f32, last: f32) -> f32 {
    var p: vec2f = (eye.xy-vec2f(0.0,1.979))/vec2f(1.489,1.561);
    var v: vec2f = rd.xy/vec2f(1.489,1.561);
    var weight: vec2f = sign(v)*pow(abs(v),vec2f(0.33333333333));
    var closest: f32 = -dot(weight,p)/max(0.00000001,dot(weight,v));
    var lo: f32 = first;
    var hi: f32 = clamp(closest,first,last);
    if (section(p+v*hi) > 1.0) { return 200.0; }
    for (var j: i32 = 0; j < 15; j++) {
        var mid: f32 = 0.5*(lo+hi);
        if (section(p+v*mid) > 1.0) { lo = mid; }
        else { hi = mid; }
    }
    return hi;
}
fn express(eye: vec3f, rd: vec3f, other: vec4f) -> vec4f {
    var front: f32 = station();
    if (rigChanged()) {
        // Pick the same passing express on either side of the loop seam.
        front = front-(eye.z-mile());
        if (rd.z>=0.0) { front -= 346.0*floor((front+112.0)/346.0); }
        else { front -= 346.0*ceil(front/346.0); }
        if ((5.18-eye.x)*rd.x<=0.0 && abs(5.18-eye.x)>1.497) { return other; }
    } else if (rd.x <= 0.0 || front < -113.0) { return other; }
    if (front > 159.0) { return other; }
    var origin: vec3f = vec3f(5.18,0.0,eye.z+front);
    var q: vec3f = eye-origin;
    var bounds: vec4f = box(q,rd,vec3f(0.0,1.979,56.0),vec3f(1.497,1.57,56.0));
    var d: f32 = bounds.a;
    if (abs(q.x)<1.497 && abs(q.y-1.979)<1.57 && abs(q.z-56.0)<56.0) {
        // The coach is hollow. Cull the outside skin from within it.
        if (hull(q)<0.0) { return other; }
        d = 0.0001;
    }
    var stop: f32 = min(other.a,160.0);
    var car: vec4f = box(q,rd,vec3f(0.0,0.571,56.0),vec3f(1.071,0.181,53.701));
    stop = min(stop,car.a);
    var along: f32 = rd.z;
    if (abs(along)<0.000001) { along = 0.000001; }
    var fore: f32 = (6.41-q.z)/along;
    var aft: f32 = (105.59-q.z)/along;
    var beginCabin: f32 = min(fore,aft);
    var endCabin: f32 = max(fore,aft);
    var found: f32 = -1.0;
    for (var i: i32 = 0; i < 200; i++) {
        if (d >= stop) { break; }
        if (d >= beginCabin && d < endCabin) {
            var nearHit: f32 = carriage(q,rd,d,min(endCabin,stop));
            if (nearHit < stop) {
                found = nearHit;
                break;
            }
            d = endCabin;
            if (d >= stop) { break; }
        }
        var at: vec3f = q+rd*d;
        if ((rd.z>0.0 && at.z>112.0) || (rd.z<0.0 && at.z<0.0)) { break; }
        var stepSize: f32 = hull(at);
        if (stepSize < 0.001+0.00014*d) {
            found = d;
            break;
        }
        var advance: f32 = max(0.00071,0.69*stepSize);
        if (d < beginCabin) { d = min(beginCabin,d+advance); }
        else { d += advance; }
    }
    if (found >= 0.0) { return vec4f(paint(eye+rd*found,q+rd*found,rd),found); }
    if (car.a < other.a && car.a < 159.0) {
        var place: vec3f = q+car.a*rd;
        var skirting: vec3f = vec3f(0.023,0.024,0.036)*(0.371+sq(sin(53.71*place.z)));
        if (stripe(place.z,14.0) < 0.341) { skirting *= 0.19; }
        return vec4f(skirting,car.a);
    }
    return other;
}

fn trace(uv: vec2f) -> vec4f {
    var eye: vec3f = carriageEye();
    var rd: vec3f = gaze(uv);
    if (eye.y< -3.68) { return vec4f(0.021,0.053,0.059,0.0); }
    var rib: vec4f = arcade(eye,rd);
    if (rib.a<=0.0) { return vec4f(0.017,0.013,0.019,0.0); }
    var hit: vec4f = railbed(eye,rd,vec4f(0.0,0.0,0.0,rib.a));
    var fixedDepth: f32 = hit.a;
    hit = express(eye,rd,hit);
    var low: bool = eye.y+hit.a*rd.y< -3.32;
    var fading: bool = hit.a<fixedDepth && hit.a>150.0 && fixedDepth>=180.0;
    var beyond: vec4f = vec4f(0.0);
    if (hit.a >= 180.0 || low || fading) { beyond = panorama(eye,rd); }
    if (hit.a >= 180.0 || (low && beyond.a<hit.a)) { return beyond; }
    if (hit.a == rib.a) { hit = vec4f(concrete(eye+rd*rib.a,rib.xyz,rd),rib.a); }
    var veil: vec3f = vec3f(0.683,0.777,1.097);
    var extinction: f32 = smoothstep(41.0,155.0,hit.a);
    var col: vec3f = mix(hit.rgb,veil,extinction);
    if (fading) { col = mix(col,beyond.rgb,smoothstep(150.0,159.0,hit.a)); }
    return vec4f(col,hit.a);
}

fn draw(uv: vec2f) -> vec4f {
    // Rotated pair of subpixel rays to integrate sleepers and the moving arch silhouettes.
    var offset: vec2f = vec2f(0.264,-0.213)/uniforms.resolution;
    // One copy of trace for both rays: the compiler inlines every call.
    var first: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<2; j++) {
        var a: vec4f = trace(uv+offset*(1.0-2.0*f32(j)));
        if (j==1) { return vec4f(0.5*(first.rgb+a.rgb),min(first.a,a.a)); }
        if (a.a >= 181.0) { return a; }
        first = a;
    }
    return first;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
