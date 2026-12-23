// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    lightning: f32,
    rain: f32,
    spines: f32,
    wind: f32,
    blossoms: f32,
    petals: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var tilesTex: texture_2d<f32>;
@group(0) @binding(4) var budsTex: texture_2d<f32>;
@group(0) @binding(5) var ribsTex: texture_2d<f32>;

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;
var<private> viewShift: f32;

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn flash() -> f32 {
    var t: f32 = tau();
    var a: f32 = pow(sat(0.5+0.5*cos(t)),41.0);
    var b: f32 = pow(sat(0.5+0.5*cos(t-2.74)),74.0);
    var c: f32 = pow(sat(0.5+0.5*cos(t-4.22)),35.0);
    return (a+0.83*b+0.51*c)*uniforms.lightning;
}
fn camera() -> vec3f {
    var t: f32 = tau();
    var x: f32 = 1.61*(uniforms.travel-0.5)+0.067*sin(2.0*t);
    var z: f32 = 1.88*(uniforms.approach-0.5)+0.118*cos(3.0*t);
    return vec3f(x,0.653+1.52*uniforms.altitude+0.027*sin(3.0*t),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var up: f32 = 1.0-smoothstep(0.56,1.43,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    p = turn(p,0.019*sin(2.0*t)-0.016*sin(t));
    var yz: vec2f = turn(vec2f(p.y,0.971-0.289*up),0.032+0.088*uniforms.altitude-0.014*cos(3.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.19*(uniforms.travel-0.5)-0.026*sin(t)-0.102*up);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
fn heading() -> vec3f {
    var angle: f32 = 0.19*(uniforms.travel-0.5)-0.026*sin(tau());
    return vec3f(-sin(angle),0.0,cos(angle));
}
fn steer(ray: vec3f) -> vec3f {
    var h: vec3f = heading();
    return rigDirection(ray,vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h);
}
fn station() -> vec3f {
    var h: vec3f = heading();
    return rigOrigin(camera(),vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h,5.0);
}
// Widen the far end of the fan for panoramic lenses.
fn fanSlope() -> f32 {
    return 0.0042+0.00284*max(0.0,uniforms.resolution.x/uniforms.resolution.y*rigFov()-1.86);
}
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The bed is a logarithmic fan. Rotate its axes under the eye,
// but sample relief and moisture at their world positions.
fn terrainAxis() -> vec2f {
    var f: vec3f = steer(vec3f(0.0,0.0,1.0));
    var u: vec3f = steer(vec3f(0.0,1.0,0.0));
    var h: vec2f = f.xz-f.y*u.xz;
    if (dot(h,h)<0.000001) { return vec2f(0.0,1.0); }
    return normalize(h);
}
fn reach() -> f32 {
    return 1.0+max(station().y-4.0,0.0)*0.125;
}
fn fanCenter() -> vec2f {
    var down: f32 = -steer(vec3f(0.0,0.0,1.0)).y;
    var setback: f32 = smoothstep(0.46,0.92,down)*max(0.0,station().y)*1.22*rigFov()/reach();
    return camera().xz+vec2f(0.0,setback);
}
fn inFan(v: vec2f) -> vec2f {
    var h: vec2f = terrainAxis();
    return vec2f(dot(v,vec2f(h.y,-h.x)),dot(v,h));
}
fn fanPoint(p: vec2f) -> vec2f {
    return fanCenter()+inFan(p-station().xz)/reach();
}
fn worldPoint(q: vec2f) -> vec2f {
    var h: vec2f = terrainAxis();
    var v: vec2f = (q-fanCenter())*reach();
    return station().xz+v.x*vec2f(h.y,-h.x)+v.y*h;
}
fn valley(z: f32) -> f32 {
    var u: f32 = abs(z+1.4);
    if (u<1.0) { return 0.5*(u*u+1.0)-1.4; }
    return u-1.4;
}
fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    return steer(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)));
}
fn film(p: vec3f) -> vec3f {
    if (!moved) { return p; }
    var x: vec3f = steer(vec3f(1.0,0.0,0.0));
    var y: vec3f = steer(vec3f(0.0,1.0,0.0));
    var z: vec3f = steer(vec3f(0.0,0.0,1.0));
    return vec3f(dot(p,x),dot(p,y),dot(p,z));
}

fn sun() -> vec3f { return normalize(vec3f(-0.263,0.052+0.061*uniforms.sunset,1.0)); }

fn bedSample(p: vec2f) -> vec4f {
    var g: vec2f = vec2f(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
    g = clamp(g,vec2f(0.0),vec2f(638.99,638.99));
    var a: vec2i = vec2i(floor(g));
    var f: vec2f = fract(g);
    var lo: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}
fn silt(p: vec2f) -> vec4f {
    if (!moved) { return bedSample(p); }
    var q: vec2f = fanPoint(p);
    q.y = max(-1.5,q.y);
    var field: vec4f = bedSample(q);
    field.x *= reach();
    return field;
}

fn desertHaze(color: vec3f, d: f32) -> vec3f {
    var air: f32 = sat(1.0-exp(-0.00037*sq(max(0.0,d-5.08))));
    return mix(color,vec3f(0.167,0.064,0.133)*(0.84+0.33*flash()),air);
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.

// Perspective-spaced columns and exponential rows are monotone along
// the view ray. Use their actual boundary times for empty-space skips.

fn wash(z: f32) -> f32 {
    return 0.73+0.159*z+(0.21+0.043*z)*sin(1.23*z-0.11)+0.291*sin(0.614*z+0.71)+0.084*sin(3.23*z+0.27);
}

fn giants(eye: vec3f, ray: vec3f, bg: vec4f) -> vec4f {
    var view: vec3f = film(ray);
    var tile: vec2i = clamp(vec2i(floor(32.0*view.xy/max(0.00001,view.z*rigFov())))+vec2i(48,40),vec2i(0),vec2i(95,79));
    var depth: f32 = bg.a;
    var local: vec3f = vec3f(0.0);
    var vegeAxis: vec3f = vec3f(0.0);
    var coord: f32 = 0.0;
    var fuzz: f32 = 0.0;
    var which: i32 = -1;
    var groups: i32 = 6;
    if (moved) { groups = 12; }
    for (var g: i32 = 0; g < groups; g++) {
        var halfIndex: i32 = g/6;
        var page: i32 = g+2*halfIndex;
        var mask: vec4f = textureLoad(tilesTex,tile+vec2i(96*page,0),0);
        for (var k: i32 = 0; k < 4; k++) {
            var bits: u32 = u32(mask[k]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = g*96+k*24+slot;
                var start: vec4f = textureLoad(ribsTex,vec2i(0,i),0);
                var end: vec4f = textureLoad(ribsTex,vec2i(1,i),0);
                var a: vec3f = start.xyz-eye;
                var axis: vec3f = end.xyz-start.xyz;
                var len: f32 = max(0.0001,length(axis));
                var dir: vec3f = axis/len;
                var cosine: f32 = dot(ray,dir);
                var axial: f32 = dot(dir,a);
                var along: f32 = dot(a,ray);
                var inv: f32 = 1.0/max(0.000001,1.0-cosine*cosine);
                var h: f32 = (cosine*along-axial)*inv;
                var height: f32 = clamp(h,0.0,len);
                var foot: vec3f = a+dir*height;
                var mid: f32 = dot(foot,ray);
                var rad: f32 = start.w;
                if (mid < 0.0 || mid-1.21*rad*sqrt(inv) > depth) { continue; }
                var sep: vec3f = ray*mid-foot;
                var d2: f32 = dot(sep,sep);
                if (d2 > sq(1.19*rad)) { continue; }
                var cap: f32 = sqrt(max(0.0,rad*rad-d2));
                var d: f32 = mid-cap;
                if (h >= 0.0 && h <= len) {
                    d = mid-cap*sqrt(inv);
                    var u: f32 = cosine*d-axial;
                    if (u < 0.0 || u > len) {
                        var pole: vec3f = a+dir*clamp(u,0.0,len);
                        var at: f32 = dot(ray,pole);
                        var v: vec3f = ray*at-pole;
                        d = at-sqrt(max(0.0,rad*rad-dot(v,v)));
                    }
                }
                if (d >= depth || d < 0.01 || (which>=0 && d>=depth-0.00002*depth)) { continue; }
                var u: f32 = clamp(cosine*d-axial,0.0,len);
                var normal: vec3f = (ray*d-a-u*dir)/rad;
                if (d2 > rad*rad) {
                    var gap: f32 = sqrt(d2)/rad;
                    var strand: f32 = noise2(vec2f((u+end.w)*162.19,64.1*normal.x+191.43*normal.y));
                    if (gap > 1.016+0.174*sq(strand)*uniforms.spines) { continue; }
                }
                fuzz = sat(19.07*(sqrt(d2)/rad-0.974));
                depth = d;
                local = normal;
                coord = u+end.w;
                vegeAxis = dir;
                which = i;
            }
        }
    }
    if (which < 0) { return bg; }
    var n: vec3f = normalize(local);
    var basis: vec3f = normalize(cross(vegeAxis,vec3f(-0.227,0.38,1.0)));
    var side: vec3f = cross(basis,vegeAxis);
    var a: f32 = 1.570796327*(2.0*step(0.0,dot(n,side))-1.0);
    if (abs(dot(n,basis)) > 0.0000001) { a = atan2(dot(n,side),dot(n,basis)); }
    var flute: f32 = 17.0*a+0.291*sin(coord*7.383);
    var rib: f32 = 0.5+0.5*cos(flute);
    var tangent: vec3f = cross(n,vegeAxis);
    var normal: vec3f = normalize(n+tangent*0.537*sin(flute));
    var pleat: f32 = noise2(vec2f(12.27*a,41.83*coord));
    var dotline: f32 = 0.5+0.5*cos(coord*167.27+sin(a*3.0));
    var bud: f32 = pow(rib,11.0)*sq(sq(dotline));
    var warm: f32 = sat(dot(normal,sun())+0.41);
    var edge: f32 = pow(1.0-sat(-dot(ray,n)),2.07);
    var jade: vec3f = vec3f(0.057,0.047,0.027)*(0.18+0.71*pleat+0.716*warm);
    jade += vec3f(0.056,0.131,0.023)*sq(rib)*warm;
    jade *= 0.115+0.867*sq(rib);
    jade += vec3f(0.461,0.237,0.051)*bud*uniforms.spines*(0.227+0.835*warm);
    jade += vec3f(1.713,0.848,0.211)*(edge+0.491*fuzz)*sq(warm)*(0.441+1.36*pleat);
    jade += vec3f(0.417,0.163,0.366)*flash()*(0.019+edge)*(0.101+0.23*pleat);
    return vec4f(desertHaze(jade,depth),depth);
}
// Solve the ray against a cupped corolla in its own moving frame.
// Evaluate both roots so a near notch can reveal the opposite petal.
fn poppy(eye: vec3f, ray: vec3f, tip: vec4f, pose: vec4f, back: vec4f, t: f32) -> vec4f {
    var axis: vec3f = pose.xyz;
    var right: vec3f = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
    var up: vec3f = cross(axis,right);
    var v: vec3f = eye-tip.xyz;
    var o: vec3f = vec3f(dot(v,right),dot(v,up),dot(v,axis))/tip.w;
    var d: vec3f = vec3f(dot(ray,right),dot(ray,up),dot(ray,axis));
    var cup: f32 = 1.14-0.483*uniforms.blossoms+0.11*sin(3.0*t+pose.w*7.1);
    var aa: f32 = max(0.000001,cup*dot(d.xy,d.xy));
    var ab: f32 = cup*dot(o.xy,d.xy)-0.5*d.z;
    var ac: f32 = cup*dot(o.xy,o.xy)-o.z;
    var det: f32 = ab*ab-aa*ac;
    var hit: vec4f = back;
    if (det > 0.0) {
        for (var j: i32 = 0; j < 2; j++) {
            var root: f32 = (-ab+(1.0-2.0*f32(j))*sqrt(det))/aa;
            if (root <= 0.01 || tip.w*root > hit.a) { continue; }
            var p: vec3f = o+d*root;
            // Tilt neighbouring petals and slide along the ray to the folded surface.
            var len: f32 = length(p.xy);
            if (len > 1.18) { continue; }
            var uv: vec2f = p.xy/max(0.001,len);
            var fluteZ: f32 = 0.057*sin(7.1*uv.x+5.71*uv.y+t)+0.041*cos(11.0*uv.y+pose.w*14.1);
            var jacobian: f32 = d.z-2.0*cup*dot(d.xy,p.xy);
            if (abs(jacobian) > 0.081) {
                root += clamp(fluteZ*len*len/jacobian,-0.083,0.083);
                if (root <= 0.01 || root*tip.w >= hit.a) { continue; }
                p = o+d*root;
            }
            var r: f32 = length(p.xy);
            if (r > 1.13) { continue; }
            var radial: vec2f = turn(p.xy/max(0.0001,r),pose.w*5.9+uniforms.wind*0.11*sin(3.0*t+11.0*pose.w));
            var lobe: f32 = sq(2.0*radial.x*radial.y);
            var flute: f32 = noise2(radial*17.0+vec2f(2.81*r));
            var flutter: f32 = 0.049*sin(11.1*radial.x+6.4*radial.y+2.0*t);
            var lip: f32 = 0.876+0.09*sqrt(sat(lobe))+0.088*flute+flutter-0.113*pow(sat(1.0-lobe),16.0);
            if (r > lip) { continue; }
            var crease: f32 = fbm(p.xy*5.9+radial*4.2);
            var silkUV: vec2f = radial+vec2f(0.064*crease,0.036*flute);
            var petal: vec2f = 0.76*p.xy+0.24*silkUV;
            var tissue: f32 = fbm(petal*6.31+p.xy*2.71);
            var wrinkle: f32 = noise2(petal*61.3+vec2f(2.73*crease));
            var strand: f32 = noise2(petal*82.1+vec2f(2.81*tissue+r*2.0));
            var groove: f32 = 1.0-smoothstep(0.003,0.036,lobe);
            var tangent: vec3f = right*radial.y-up*radial.x;
            var normal: vec3f = normalize(axis-2.0*cup*(right*p.x+up*p.y)+tangent*(0.51*(flute-0.5)+1.71*(crease-0.5)+0.417*(tissue-0.5)));
            var trans: f32 = sat(-dot(normal,sun()));
            var fold: f32 = (0.14+0.91*sq(trans)+0.43*sat(normal.y))*(0.41+1.27*crease);
            fold *= 0.54+0.64*lobe;
            var speck: f32 = sq(sat(1.0-abs(dot(ray,normal))));
            var edge: f32 = exp(-61.0*(lip-r));
            var silk: vec3f = mix(vec3f(0.331,0.019,0.001),vec3f(4.23,0.427,0.008),sq(r)*0.83+0.28*tissue);
            silk *= (0.502+1.17*sq(tissue)+0.21*sq(strand)+0.161*wrinkle)*fold*(1.0-0.63*groove);
            silk += vec3f(1.27,0.13,0.037)*(0.26*speck+edge*0.91+0.13*pow(wrinkle,4.0))*trans;
            silk *= 0.22+0.78*smoothstep(0.11,0.31,r+0.057*flute);
            var bead: vec2f = petal*8.19+vec2f(3.3*pose.w);
            var center: vec2f = fract(bead)-vec2f(0.5);
            var seedD: f32 = hashCell(vec2i(floor(bead)));
            center += 0.41*vec2f(seedD-0.5,hashCell(vec2i(floor(bead)+vec2f(71.0)))-0.5);
            var radiusD: f32 = 0.041+0.137*seedD;
            var lens: vec2f = center/radiusD;
            var drop: f32 = smoothstep(0.71,0.83,seedD)*(1.0-smoothstep(0.73,1.17,dot(lens,lens)));
            var dew: f32 = drop*(0.073+1.17*bell(3.1*length(lens-vec2f(-0.41,0.21))));
            silk *= 1.0+0.51*drop*lens.y;
            silk *= vec3f(1.0,0.491+1.137*pose.w,0.81);
            silk += vec3f(2.861,1.617,1.092)*dew*uniforms.rain;
            silk += vec3f(0.621,0.118,0.078)*flash()*sat(normal.y)*sq(crease);
            hit = vec4f(silk,root*tip.w);
        }
    }
    // Fluted capsule with a crown of anthers.
    var seed: vec3f = o-vec3f(0.0,0.0,0.139);
    var mid: f32 = -dot(seed,d);
    var projected: vec3f = seed+mid*d;
    var r2: f32 = dot(projected,projected);
    if (mid > 0.0 && mid*tip.w < hit.a && r2 < 0.081) {
        var rho: f32 = sqrt(r2);
        var dir: vec2f = projected.xy/max(length(projected.xy),0.0001);
        var pods: f32 = noise2(dir*31.0);
        var spikes: f32 = noise2(dir*79.0+vec2f(rho*6.1));
        var rim: f32 = 0.161+0.087*pods;
        if (rho < 0.127) {
            var cap: f32 = sqrt(0.016129-r2);
            var normal: vec3f = (projected-d*cap)/0.127;
            var flutes: f32 = 2.0*dir.x*dir.y;
            var ribs: f32 = sq(1.0-2.0*sq(flutes));
            var velvet: vec3f = vec3f(0.54,0.34,0.061)*(0.11+0.951*noise2(projected.xy*371.0)*pods+0.36*ribs)*(0.31+0.81*sat(normal.y-normal.x));
            velvet += vec3f(1.1,0.54,0.21)*pow(sat(-normal.x),6.0)*ribs;
            hit = vec4f(velvet,(mid-cap)*tip.w);
        } else if (rho < rim && spikes > 0.29) {
            var dust: f32 = smoothstep(rim-0.041,rim,rho)*sq(spikes);
            hit = vec4f(vec3f(0.019,0.006,0.004)+vec3f(2.61,1.24,0.16)*dust,mid*tip.w);
        }
    }
    return hit;
}

fn stalk(eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, behind: vec4f, width: f32, headZ: f32) -> vec4f {
    var seg: vec3f = b-a;
    var perp: vec3f = seg-ray*dot(seg,ray);
    var p: vec3f = a-eye;
    var u: f32 = sat(-dot(perp,p)/max(0.000001,dot(perp,perp)));
    var pos: vec3f = p+seg*u;
    var dist: f32 = dot(pos,ray);
    var separation: vec3f = ray*dist-pos;
    var r: f32 = length(separation);
    var pixel: f32 = max(0.0001,dist/uniforms.resolution.y);
    if (r > width+pixel || dist >= behind.a || dist < 0.12) { return behind; }
    var light: f32 = dot(separation,sun())/width;
    var hue: vec3f = mix(vec3f(0.011,0.024,0.001),vec3f(0.213,0.136,0.033),sq(sat(0.61+light)));
    var cover: f32 = 1.0-smoothstep(width-pixel,width+pixel,r);
    cover *= smoothstep(0.12,0.33,dist)*(1.0-smoothstep(7.4,9.41,headZ));
    return vec4f(mix(behind.rgb,hue,cover),mix(behind.a,dist,step(0.5,cover)));
}

fn lupine(eye: vec3f, ray: vec3f, tip: vec4f, joint: vec4f, behind: vec4f) -> vec4f {
    var result: vec4f = behind;
    // Project the whole flowering spike before intersecting individual
    // florets. Include the lateral offset and the longest petal axis.
    var top: vec3f = tip.xyz-eye;
    var span: vec3f = joint.xyz-tip.xyz;
    var lateral: vec3f = span-ray*dot(span,ray);
    var u: f32 = sat(-dot(lateral,top)/max(0.000000001,dot(lateral,lateral)));
    var offset: vec3f = top+span*u;
    var miss: vec3f = offset-ray*dot(offset,ray);
    if (dot(miss,miss)>sq(1.47*tip.w+0.0002)) { return result; }
    var dir: vec3f = normalize(tip.xyz-joint.xyz);
    var a: vec3f = normalize(cross(dir,vec3f(0.0,0.0,1.0)));
    var b: vec3f = cross(dir,a);
    var l: f32 = length(tip.xyz-joint.xyz);
    for (var i: i32 = 0; i < 21; i++) {
        var f: f32 = f32(i);
        var h: f32 = f*0.049;
        var theta: f32 = f*2.39996+joint.w*43.67;
        var side: vec3f = a*cos(theta)+b*sin(theta);
        var flower: vec3f = tip.xyz-dir*(h*l*0.893)+side*tip.w*(0.184+h*0.683);
        var rel: vec3f = flower-eye;
        var radius: f32 = tip.w*(0.133+0.173*h);
        var longV: vec3f = normalize(dir*0.977+side*0.674);
        var d: vec3f = ray-0.49*dot(ray,longV)*longV;
        var p: vec3f = rel-0.49*dot(rel,longV)*longV;
        var z: f32 = dot(p,d)/dot(d,d);
        var q: vec3f = d*z-p;
        var r: f32 = dot(q,q);
        if (r > sq(radius)) { continue; }
        z -= sqrt((sq(radius)-r)/dot(d,d));
        if (z < 0.0 || z > result.a) { continue; }
        var n: vec3f = normalize(d*z-p);
        var key: f32 = sat(0.32+dot(n,sun()));
        var rim: f32 = pow(1.0-sat(-dot(n,ray)),2.46);
        var v: f32 = hashCell(vec2i(vec2f(f,51.0)));
        var base: vec3f = mix(vec3f(0.86,0.547,0.23),vec3f(0.124,0.009,0.308),smoothstep(0.0,0.294,h));
        base *= 0.121+0.59*sat(dot(n,side))+1.08*key+0.336*v;
        base += vec3f(0.771,0.331,0.271)*rim*key;
        base += vec3f(0.437,0.193,0.481)*flash()*sat(n.y);
        var throat: f32 = pow(sat(dot(n,longV)+0.08),6.0);
        var vein: f32 = noise2(vec2f(33.7*n.x+9.14*n.z,17.11*n.y));
        base *= 0.551+0.694*vein;
        base += vec3f(0.538,0.279,0.171)*throat;
        base += vec3f(0.271,0.142,0.211)*pow(vein,6.0)*uniforms.rain;
        result = vec4f(base,z);
    }
    return result;
}

// Side-lit prickly pear pads with a waxy bloom and fruit on new growth.
fn pear(rel: vec3f, ray: vec3f, bg: vec4f, radius: f32, pose: vec4f, id: f32) -> vec4f {
    var hit: vec4f = bg;
    var up: vec3f = pose.xyz;
    var side: vec3f = normalize(cross(up,vec3f(0.57*sin(id*3.51),0.0,1.0)));
    var norm: vec3f = cross(side,up);
    var d: vec3f = vec3f(dot(side,ray),dot(up,ray),dot(norm,ray));
    var o: vec3f = vec3f(dot(side,rel),dot(up,rel),dot(norm,rel));
    for (var k: i32 = 0; k < 2; k++) {
        var scale: vec3f = vec3f(1.641,1.0,3.49);
        var p: vec3f = o;
        if (k > 0) {
            if (pose.w < 1.9 || sin(5.83*id) < -0.37) { break; }
            p.y += radius*1.139;
            scale = vec3f(6.19,4.1,6.19);
        }
        var dir: vec3f = d*scale;
        var pos: vec3f = p*scale;
        var len: f32 = dot(dir,dir);
        var z: f32 = dot(dir,pos)/len;
        var t: vec3f = z*dir-pos;
        var gap: f32 = radius*radius-dot(t,t);
        if (gap <= 0.0) { continue; }
        var dist: f32 = z-sqrt(gap/len);
        if (dist <= 0.0 || dist >= hit.a) { continue; }
        var q: vec3f = (dist*dir-pos)/radius;
        var n: vec3f = normalize(side*q.x*scale.x+up*q.y*scale.y+norm*q.z*scale.z);
        var rim: f32 = pow(sat(1.0+dot(n,ray)),1.2);
        var warm: f32 = sat(0.43+dot(n,sun()));
        var cell: vec2f = vec2f(4.83*q.x,7.726*q.y);
        cell.x += 0.5*floor(cell.y);
        var center: vec2f = fract(cell)-vec2f(0.5);
        var needle: f32 = exp(-26.0*dot(center,center));
        var fleck: f32 = noise2(q.xy*51.81);
        var jade: vec3f = mix(vec3f(0.021,0.018,0.006),vec3f(0.193,0.213,0.054),fleck*0.41+warm*0.57);
        if (k > 0) { jade = vec3f(0.713,0.008,0.122)*(warm+fleck*0.573); }
        jade += vec3f(0.731,0.39,0.129)*needle*(uniforms.spines*fleck+0.07);
        jade += vec3f(2.371,0.99,0.079)*rim*warm*(0.31+fleck);
        jade += vec3f(0.143,0.051,0.112)*flash()*sat(n.y);
        hit = vec4f(jade,dist);
    }
    return hit;
}
// Lanceolate rosette leaves. Match the swept bounds of the stem cluster.
fn rosette(eye: vec3f, ray: vec3f, root: vec3f, s: f32, t: f32, back: vec4f) -> vec4f {
    var result: vec4f = back;
    var rel: vec3f = root-eye+vec3f(0.0,0.136,0.0);
    if (dot(rel,rel)-sq(dot(rel,ray)) > 0.099) { return result; }
    var a: f32 = 43.1*s+0.491*uniforms.wind*sin(2.0*t+5.6*s);
    for (var k: i32 = 0; k < 3; k++) {
        a += 2.3999;
        var axis: vec3f = normalize(vec3f(cos(a),1.618-0.261*f32(k),sin(a)));
        var normal: vec3f = normalize(vec3f(-cos(a),1.0/axis.y-0.52,-sin(a)));
        var side: vec3f = cross(axis,normal);
        var l: f32 = dot(normal,ray);
        if (abs(l) < 0.009) { continue; }
        var dist: f32 = dot(root-eye,normal)/l;
        if (dist <= 0.0 || dist >= result.a) { continue; }
        var q: vec3f = eye+dist*ray-root;
        var h: f32 = dot(q,axis)/(0.241+0.116*s);
        if (h < 0.0 || h > 1.0) { continue; }
        var x: f32 = dot(side,q)*29.31;
        var width: f32 = sin(3.14159*h)*(0.777+0.149*sin(h*53.71+abs(x)*4.67));
        if (abs(x) > width) { continue; }
        var n: vec3f = normalize(normal-side*x);
        var warm: f32 = sat(dot(n,sun())+0.37);
        var ridge: f32 = bell(x*12.0);
        var sage: vec3f = vec3f(0.231,0.216,0.046)*(0.36+0.72*warm+0.49*ridge+0.414*noise2(vec2f(x*1.693,h*36.71)))*h;
        sage += vec3f(0.316,0.163,0.028)*bell((abs(x)-width)*6.51)*warm;
        result = vec4f(sage,dist);
    }
    return result;
}
fn wildflowers(eye: vec3f, ray: vec3f, behind: vec4f, t: f32) -> vec4f {
    var hit: vec4f = behind;
    if (ray.y > 0.521 && !moved) { return hit; }
    var view: vec3f = film(ray);
    var tile: vec2i = clamp(vec2i(floor(32.0*view.xy/max(0.00001,view.z*rigFov())))+vec2i(48,40),vec2i(0),vec2i(95,79));
    var groups: i32 = 2;
    if (moved) { groups = 4; }
    for (var g: i32 = 0; g < groups; g++) {
        var halfIndex: i32 = g/2;
        var page: i32 = g+6*halfIndex;
        var mask: vec4f = textureLoad(tilesTex,tile+vec2i(96*(page+6),0),0);
        for (var k: i32 = 0; k < 4; k++) {
            var bits: u32 = u32(mask[k]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = g*96+k*24+slot;
                var tip: vec4f = textureLoad(budsTex,vec2i(0,i),0);
                var rel: vec3f = tip.xyz-eye;
                var q: vec3f = vec3f(0.0);
                var center: vec3f = rel-vec3f(0.0,0.45,0.0);
                var nearT: f32 = dot(center,ray);
                if (nearT< -1.3 || nearT>hit.a+1.3 || dot(center,center)-nearT*nearT>1.69) { continue; }
                q = ray*dot(rel,ray)-rel;
                var flowerZ: f32 = tip.z;
                if (halfIndex>0) { flowerZ = -2.8-tip.z; }
                if (i-192*halfIndex >= 138) {
                    var orient: vec4f = textureLoad(budsTex,vec2i(1,i),0);
                    hit = pear(rel,ray,hit,tip.w,orient,f32(i));
                    continue;
                }
                var joint: vec4f = textureLoad(budsTex,vec2i(2,i),0);
                var root: vec4f = textureLoad(budsTex,vec2i(3,i),0);
                if (flowerZ < 3.51) { hit = rosette(eye,ray,root.xyz,root.w,t,hit); }
                hit = stalk(eye,ray,root.xyz,joint.xyz,hit,0.009,flowerZ);
                hit = stalk(eye,ray,joint.xyz,tip.xyz,hit,0.007,flowerZ);
                if (i-192*halfIndex < 108) {
                    if (dot(q,q) > sq(2.16*tip.w)) { continue; }
                    var pose: vec4f = textureLoad(budsTex,vec2i(1,i),0);
                    hit = poppy(eye,ray,tip,pose,hit,t);
                } else {
                    hit = lupine(eye,ray,tip,joint,hit);
                }
            }
        }
    }
    return hit;
}

// Wind bends the crown of each brittle bush while its feet follow the wet ground.
fn brushRows(eye: vec3f, ray: vec3f, back: vec4f, t: f32, lateral: bool) -> vec4f {
    var hit: vec4f = back;
    if (ray.y > 0.16) { return back; }
    var sense: f32 = 2.0*step(0.0,ray.z)-1.0;
    var along: f32 = max(0.001,abs(ray.z));
    var shift: f32 = viewShift;
    var tilt: f32 = smoothstep(0.42,0.98,-ray.y)*shift;
    var run: f32 = along-tilt*ray.y*0.43;
    var rows: i32 = 21;
    if (moved) { rows = 42; }
    for (var i: i32 = 0; i < rows; i++) {
        var row: f32 = (20.0-f32(i))*sense+min(sense,0.0);
        var j: f32 = max(row,-1.0-row);
        var z: f32 = 0.72+j*(0.21+j*0.0281);
        if (row<0.0) { z = -2.8-z; }
        var dist: f32 = sense*(z-eye.z)/along;
        if (tilt>0.0) {
            var approx: f32 = max(0.0,eye.y/max(0.01,-ray.y));
            dist = (sense*(z-eye.z)-tilt*0.43*ray.y*approx)/run;
        }
        if (dist < 0.13 || dist >= hit.a) { continue; }
        var depth: f32 = mix(valley(z),max(valley(z),dist),shift);
        if (depth>=17.1) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var at: f32 = eye.z+ray.z*dist;
        if (!moved) { at = z; }
        var site: vec2f = vec2f(p.x,at);
        if (lateral) { site = site.yx; }
        if (p.y > 1.312+0.17*abs(site.x)+0.019*valley(site.y)) { continue; }
        var soil: vec4f = silt(site);
        var h: f32 = p.y-soil.x;
        if (h < -0.06 || h > 0.526 || soil.y > 0.2) { continue; }
        var w: f32 = sin(p.x*1.73+z*2.81+2.0*t)*uniforms.wind;
        var wet: f32 = noise2(vec2f(1.43*p.x+0.087*z,1.162*z));
        var bush: f32 = sat((wet-0.25)*1.94-0.073*p.x);
        var cluster: f32 = sin(11.82*p.x+j*3.67);
        var hedge: f32 = 0.093+0.219*bush+0.031*cluster;
        var path: f32 = abs(site.x-wash(valley(site.y)));
        if (path < 0.118 && j < 12.0) { continue; }
        var y: f32 = h/max(0.035,hedge);
        if (y > 1.53) { continue; }
        var x: f32 = p.x+h*(h*(0.55*w+0.23*cluster)+0.137*sin(j*3.57));
        var u: f32 = x*47.0+2.23*j;
        var cell: vec2f = vec2f(floor(u),j);
        var a: f32 = hashCell(vec2i(cell));
        var b: f32 = hashCell(vec2i(cell+vec2f(12.0,41.0)));
        var top: f32 = 0.23+0.91*a+0.34*b;
        var v: f32 = y/top;
        var dx: f32 = (fract(u)-0.5)+(b-0.5)*0.991*v+0.204*sin(3.12*v+6.01*b);
        var foot: f32 = min(0.39,14.92*dist/uniforms.resolution.y);
        var leaflet: f32 = sin(14.71*v+3.16*b);
        dx += 0.112*(1.0-v)*leaflet;
        var width: f32 = (0.087+0.149*b+0.152*sq(leaflet))*sat(1.18-v)+0.047;
        var stem: f32 = (1.0-smoothstep(width-foot,width+foot,abs(dx)))*(1.0-smoothstep(0.89,1.12,v));
        var clusterLight: f32 = noise2(vec2f(0.69*p.x,0.28*z)+vec2f(0.381,0.71));
        var daisy: f32 = smoothstep(0.291,0.561,bush+0.25*(a-0.5))*step(0.36,b);
        daisy *= smoothstep(0.32,0.56,clusterLight+0.193*(wet-0.51));
        var disk: f32 = length(vec2f(dx,(v-1.0)*6.41));
        var flower: f32 = daisy*(1.0-smoothstep(0.263-foot,0.423+foot,disk+0.035*sin(v*136.1)));
        var side: f32 = sat(0.33+0.47*a+0.33*wet+0.129*w-dx);
        var light: f32 = (0.11+sq(side))*(0.16+0.92*sat(v))*(0.44+0.98*soil.w);
        var leaf: vec3f = mix(vec3f(0.037,0.051,0.008),vec3f(0.291,0.274,0.067),sq(b))*light;
        leaf += vec3f(0.461,0.237,0.057)*sq(sq(side))*sq(sat(v));
        var gold: vec3f = mix(vec3f(2.031,0.156,0.002),vec3f(2.09,0.919,0.006),a);
        if (wet > 0.69) { gold = vec3f(0.35,0.023,0.733); }
        var color: vec3f = mix(leaf,gold*(0.216+0.882*light*uniforms.blossoms),sat(flower*1.89));
        var cover: f32 = smoothstep(0.063,0.39,wet)*max(stem,flower)*smoothstep(0.381,1.28,dist)*(1.0-smoothstep(12.33,17.1,depth));
        cover *= smoothstep(-0.06,0.048,h)*smoothstep(0.112,0.552,path+0.21*wet+0.13*max(0.0,j-7.0));
        cover *= (1.0-smoothstep(0.156,0.2,soil.y))*(1.0-smoothstep(0.49,0.526,h));
        cover *= 1.0-smoothstep(1.44,1.53,y);
        if (j<12.0) { cover *= smoothstep(0.118,0.16,path); }
        hit = vec4f(mix(hit.rgb,color,cover),mix(hit.a,dist,step(0.591,cover)));
    }
    return hit;
}

// Two fixed sets of stems meet smoothly on the diagonals.
fn scrub(eye: vec3f, ray: vec3f, back: vec4f, t: f32) -> vec4f {
    var side: f32 = viewShift*smoothstep(-0.14,0.14,abs(ray.x)-abs(ray.z));
    var result: vec4f = back;
    if (side<1.0) { result = brushRows(eye,ray,back,t,false); }
    if (side>0.0) {
        var other: vec4f = brushRows(eye.zyx,ray.zyx,back,t,true);
        result = mix(result,other,side);
    }
    return result;
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var t: f32 = tau();
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var px: vec2i = vec2i(uv*vec2f(textureDimensions(basinTex,0)));
    if (moved && eye.y<silt(eye.xz).x) { return vec4f(0.012,0.004,0.009,0.0); }
    var hit: vec4f = giants(eye,ray,textureLoad(basinTex,px,0));
    hit = scrub(eye,ray,hit,t);
    hit = wildflowers(eye,ray,hit,t);
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
