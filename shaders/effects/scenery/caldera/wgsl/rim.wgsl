// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;
@group(0) @binding(2) var crestTex: texture_2d<f32>;
@group(0) @binding(3) var prefixTex: texture_2d<f32>;
@group(0) @binding(4) var silhouetteTex: texture_2d<f32>;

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

var<private> moved: bool;
var<private> lensRatio: f32;
var<private> rimOrigin: vec3f;
var<private> sweep: f32;
var<private> observer: vec3f;

fn openArc() -> f32 {
    if (!moved) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(lensRatio-1.0));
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

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn lineDist(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    var v: vec2f = b-a;
    return length(p-a-v*sat(dot(p-a,v)/max(1e-9,dot(v,v))));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn summit(pixel: vec2f) -> vec2f {
    var lens: f32 = 1.0;
    if (moved) { lens = lensRatio; }
    return view(pixel)*lens/(0.85+0.34*uniforms.approach)+vec2f(0.279*(uniforms.travel-0.5),0.091*(uniforms.altitude-0.5)+0.076);
}
fn blast(t: f32) -> f32 {
    return 0.31+0.39*uniforms.eruption+0.45*sq(sq(0.5+0.5*cos(3.0*t-0.24)));
}

fn rimEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.178*(uniforms.travel-0.5)+0.026*sin(phase),0.244+0.057*(uniforms.altitude-0.5),0.147*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
fn depthAxis(d: vec3f, turn: f32) -> f32 {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
fn distanceScale(eye: vec3f) -> f32 {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
fn horizonGrid(turn: f32) -> vec3f {
    var baseEye: vec3f = rimOrigin;
    var k: f32 = mix(1.0/(1.0-baseEye.z),0.001,turn);
    var spread: f32 = mix(1.0,3.14159265359/atan2(703.5*k/493.0,1.0),turn);
    return vec3f(baseEye.x*(1.0-turn),k,spread);
}
fn radialRay(x: f32, turn: f32) -> vec2f {
    var chart: vec3f = horizonGrid(turn);
    var phi: f32 = atan2((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2f(sin(phi),cos(phi));
}

fn ventRay(film: vec2f) -> vec3f {
    var local: vec3f = normalize(vec3f(film,1.0)-rimOrigin);
    if (!moved) { return local; }
    return rigDirection(local,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Crack moving lava rafts along their Voronoi boundaries. Wrapping
// cell identities downstream keeps the flow continuous on every cycle.
fn rafts(q: vec2f) -> f32 {
    var cell: vec2f = floor(q);
    var st: vec2f = fract(q);
    var first: f32 = 9.0;
    var second: f32 = 9.0;
    for (var i: i32 = 0; i<9; i++) {
        var o: vec2f = vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var id: vec2f = cell+o;
        id.y = 4.0*fract(id.y*0.25);
        var jitter: vec2f = vec2f(hashCell(vec2i(id)),hashCell(vec2i(id+vec2f(0.0,239.0))));
        var u: vec2f = o+vec2f(0.07)+0.86*jitter-st;
        var d: f32 = dot(u,u);
        second = min(second,max(first,d));
        first = min(first,d);
    }
    return sqrt(second)-sqrt(first);
}
fn clinker(point: vec3f, n: vec3f, data: vec4f, t: f32, power: f32) -> vec3f {
    var q: vec2f = point.xz+vec2f(0.21,0.77)*point.y;
    var z: f32 = point.z;
    var radius: f32 = length(point.xz-vec2f(0.0,1.0));
    var cooled: f32 = noise2(q*137.0);
    var rock: f32 = fbm(q*241.0+vec2f(1.23*cooled));
    var grit: f32 = noise2(q*711.0);
    var fleck: f32 = noise2(q*vec2f(1231.0,941.0));
    var eye: vec3f = observer;
    var px: f32 = (z-eye.z)*scaleView()/((1.0-rimOrigin.z)*(0.85+0.34*uniforms.approach));
    if (moved) {
        var pitch: f32 = lensRatio*scaleView()/((1.0-rimOrigin.z)*(0.85+0.34*uniforms.approach));
        px = mix(px,length(eye-point)*pitch,sweep);
    }
    var footprint: f32 = px/max(0.24,abs(dot(n,normalize(eye-point))));
    grit = mix(grit,0.5,smoothstep(0.37,1.47,711.0*footprint));
    fleck = mix(fleck,0.5,smoothstep(0.31,1.27,1231.0*footprint));
    rock = mix(rock,0.51,0.71*smoothstep(0.43,1.36,241.0*footprint));
    var crust: f32 = 0.521*rock+0.264*grit+0.215*fleck;
    var normal: vec3f = normalize(n+vec3f(crust-0.61,0.196*(fleck-0.41),grit-0.57)*0.891);
    var key: f32 = sat(dot(normal,vec3f(0.461,0.774,-0.421)));
    var rim: f32 = sat(dot(normal,vec3f(0.271,0.519,0.81)));
    var flake: f32 = sq(sat(1.0-abs(2.0*rock-1.0)));
    var albedo: f32 = (0.039+0.961*sq(data.z))*(0.37+1.46*crust);
    var shade: vec3f = vec3f(0.019,0.023,0.041)*albedo*(0.142+key+0.71*rim);
    shade += vec3f(0.041,0.056,0.081)*sq(sq(key))*sq(crust)*flake;
    var band: f32 = z;
    if (moved) { band = mix(z,1.0-radius,sweep); }
    if (band<0.521) {
        var view: f32 = 1.0-smoothstep(0.31,0.496,band);
        var edge: f32 = sat(0.091+2.191*(crust-0.37));
        var hard: f32 = sq(sq(sat(dot(normal,vec3f(0.473,0.781,0.402)))));
        // The folded glassy faces pick up the vent at grazing angles.
        var toEye: vec3f = normalize(eye-point);
        var source: vec3f = normalize(vec3f(0.0,0.141,1.0)-point);
        var halfRay: vec3f = normalize(source+toEye);
        var incidence: f32 = sat(dot(normal,source));
        var fresnel: f32 = sq(1.0-sat(dot(normal,toEye)));
        var facet: f32 = sq(sq(sq(sat(dot(normal,halfRay)))));
        var gloss: f32 = mix(facet*facet,sq(facet*facet),sat(0.37+flake-0.73*grit));
        var basalt: vec3f = vec3f(0.031,0.042,0.069)*(0.39+0.79*key)*sq(data.z)*edge;
        basalt += vec3f(0.217,0.291,0.427)*sq(hard)*sq(edge)*sq(grit);
        basalt += vec3f(0.411,0.093,0.017)*power*incidence*gloss*(0.31+fresnel)*edge;
        shade = mix(shade,basalt,view);
    }
    var lava: f32 = data.y;
    var hot: f32 = glow(data.w,0.039);
    var spray: f32 = 1.0-smoothstep(0.029,0.141,radius);
    shade += vec3f(0.311,0.029,0.014)*pow(sat(1.0-radius*3.1),2.0)*power*sq(rock);
    shade += vec3f(0.031,0.006,0.001)*hot*sq(crust)*uniforms.river*smoothstep(0.0,0.091,1.0-z);
    if (lava>0.002) {
        var progression: f32 = 4.0*fract(uniforms.time);
        var bed: vec2f = vec2f(data.w*63.7,point.z*21.0+progression);
        var fold: f32 = sin(bed.y*3.14159265+2.47*cooled+bed.x*4.16);
        var face: f32 = rafts(bed+vec2f(0.43*fold+0.83*cooled,0.417*cooled+0.29*crust));
        var fissure: f32 = glow(face,0.023+0.041*uniforms.river)+0.67*glow(lava-0.43,0.147);
        var skin: f32 = 1.0-smoothstep(0.081,0.201,face-0.174*cooled+0.071*fold);
        var pulse: f32 = 0.561+0.439*sin(39.0*z+3.0*t+3.71*cooled);
        var heat: f32 = lava*(0.37+0.719*uniforms.river)*(0.061+0.18*skin+1.351*fissure)*(0.641+0.491*pulse);
        shade += vec3f(2.89,0.213,0.009)*heat+vec3f(1.297,0.91,0.133)*sq(heat);
    }
    var haze: f32 = smoothstep(0.36,1.93,mix(z,length(point-eye)/distanceScale(eye),sweep));
    shade = mix(shade,vec3f(0.008,0.011,0.024)*(0.86+0.341*cooled),0.91*haze);
    shade += vec3f(0.754,0.073,0.027)*spray*power*(0.269+crust);
    return shade;
}
fn rangeAt(row: f32) -> f32 {
    var u: f32 = row/447.0;
    return 0.131+0.45*u+1.284*u*u;
}
fn sectionDepth(row: f32) -> f32 {
    var origin: f32 = rimOrigin.z;
    var distant: f32 = rangeAt(max(0.0,row));
    if (row<0.0) { distant = mix(origin+0.00001,0.131,(row+64.0)/64.0); }
    return origin+(distant-origin)*distanceScale(observer);
}

fn sheet(film: vec2f) -> vec2f {
    if (!moved) { return film; }
    var turn: f32 = sweep;
    var ray: vec3f = ventRay(film);
    var chart: vec3f = horizonGrid(turn);
    var az: f32 = 0.0;
    if (dot(ray.xz,ray.xz)>0.000000001) { az = atan2(ray.x,ray.z); }
    var x: f32 = chart.x+tan(clamp(az/chart.z,-1.51,1.51))/chart.y;
    return vec2f(x,observer.y+ray.y*(1.0-rimOrigin.z)/depthAxis(ray,turn));
}
fn ashVeil(p: vec2f, t: f32) -> vec3f {
    var chop: f32 = fbm(p*vec2f(3.39,9.74)+unit(t)*0.263);
    // The ash veil shears up over the distant ridges.
    var loft: f32 = fbm(p*vec2f(6.19,7.41)+0.211*unit(t));
    var driftY: f32 = 0.029*(loft-0.5)+0.017*sin(3.07*p.x+1.3*chop);
    var streak: vec2f = vec2f(4.31*p.x,26.71*(p.y+driftY))+vec2f(1.13*chop,1.31*chop);
    var cirrus: f32 = fbm(streak+unit(t)*0.13);
    var h: f32 = p.y-0.117+0.69*driftY+0.031*(chop-0.5)+0.0027*sin(9.0*p.x);
    var sky: vec3f = mix(vec3f(0.091,0.141,0.279),vec3f(0.016,0.032,0.079),smoothstep(0.01,0.437,h));
    var mist: f32 = 0.43+0.69*smoothstep(0.341,0.749,cirrus+0.16*chop);
    sky = sky*mist+vec3f(0.186,0.221,0.313)*glow(h,0.071)*sq(cirrus);
    sky += vec3f(0.342,0.247,0.143)*glow(h-0.017,0.043)*sq(cirrus);
    return sky;
}

fn skyColor(screen: vec2f, t: f32) -> vec3f {
    var p: vec2f = screen+vec2f(-0.121*(uniforms.travel-0.5),0.0);
    var wrap: f32 = 0.0;
    var overhead: f32 = 0.0;
    var pole: vec2f = vec2f(0.0);
    if (moved) {
        var radial: vec2f = radialRay(screen.x,sweep);
        var elevation: f32 = atan2(screen.y-observer.y,1.0-rimOrigin.z);
        var arc: vec2f = vec2f(atan2(radial.x,radial.y),0.244+screen.y-observer.y);
        overhead = smoothstep(0.66,0.93,elevation)*sweep;
        if (overhead>0.0) {
            pole = radial*(cos(elevation)/(0.3+sin(elevation)))*vec2f(1.5,0.62)+vec2f(7.3,3.1);
        }
        wrap = 0.5*smoothstep(2.87,3.14159265,abs(arc.x));
        p = mix(p,arc,sweep);
    }
    // Crossfade radiance. Interpolating coordinates folds the cloud sheet at the pole.
    var sky: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var place: vec2f = p;
        var share: f32 = 1.0;
        if (i==1) {
            place = p-vec2f(sign(p.x)*6.28318530718*sweep,0.0);
            share = wrap;
        } else if (i==2) {
            place = pole;
            share = overhead;
        }
        if (share>0.0) {
            var veil: vec3f = ashVeil(place,t);
            if (i>0) { veil = mix(sky,veil,share); }
            sky = veil;
        }
    }
    for (var j: i32 = 0; j<3; j++) {
        var k: f32 = f32(j);
        var x: f32 = clamp(screen.x*493.0+703.5,0.0,1406.99);
        var horizon: vec2f = mix(textureLoad(silhouetteTex,vec2i(i32(x),j),0).xy,textureLoad(silhouetteTex,vec2i(i32(x)+1,j),0).xy,fract(x));
        var peak: f32 = horizon.x;
        var jag: f32 = horizon.y;
        var rock: vec3f = vec3f(0.033,0.049,0.097)*(1.36-0.48*k)*(0.76+0.47*jag);
        sky = mix(sky,rock,ink(p.y-peak,0.0039));
    }
    return sky;
}
// Height is stored in vent-centred projection. Recover the local
// world-space tangent using a pair of adjacent profile samples.
fn terrainPoint(eye: vec3f, i: f32, j: f32, elevation: f32) -> vec3f {
    if (moved) {
        var z: f32 = sectionDepth(j);
        var dz: f32 = z-rimOrigin.z;
        var axis: vec2f = radialRay((i-703.5)/493.0,sweep);
        var plan: vec2f = eye.xz+axis*(dz/depthAxis(vec3f(axis.x,0.0,axis.y),sweep));
        return vec3f(plan.x,eye.y+(elevation-eye.y)*dz/(1.0-rimOrigin.z),plan.y);
    }
    var z: f32 = rangeAt(j);
    var blend: f32 = (z-eye.z)/(1.0-rimOrigin.z);
    return vec3f(mix(eye.xy,vec2f((i-703.5)/493.0,elevation),blend),z);
}
fn terrain(p: vec2f, t: f32, power: f32) -> vec4f {
    var eye: vec3f = observer;
    var x: f32 = clamp(p.x*493.0+703.5,1.0,1405.99);
    var col: i32 = i32(x);
    var f: f32 = fract(x);
    if (p.y<0.371 || moved) {
        var start: i32 = 0;
        var stop: i32 = 32;
        for (var i: i32 = 0; i<5; i++) {
            if (start>=stop) { break; }
            var mid: i32 = (start+stop)/2;
            var l: vec4f = textureLoad(prefixTex,vec2i(col,mid/4),0);
            var r: vec4f = textureLoad(prefixTex,vec2i(col+1,mid/4),0);
            if (mix(l[mid%4],r[mid%4],f)<p.y) { start = mid+1; }
            else { stop = mid; }
        }
        // Find the crest first, then shade it once outside the loops.
        var row: i32 = -1;
        var lo: vec4f = vec4f(0.0);
        var hi: vec4f = vec4f(0.0);
        var data: vec4f = vec4f(0.0);
        for (var j: i32 = start; j<32 && row<0; j++) {
            var a: vec4f = textureLoad(crestTex,vec2i(col,j),0);
            var b: vec4f = textureLoad(crestTex,vec2i(col+1,j),0);
            var line: vec4f = mix(a,b,f)-vec4f(p.y);
            if (max(max(line.x,line.y),max(line.z,line.w))>=0.0) {
                for (var k: i32 = select(0,1,uniforms.resolution.x<0.0); k<16 && row<0; k++) {
                    if (line[k/4]>=0.0) {
                        lo = textureLoad(basinTex,vec2i(col,j*16+k),0);
                        hi = textureLoad(basinTex,vec2i(col+1,j*16+k),0);
                        data = mix(lo,hi,f);
                        if (data.x>=p.y) { row = j*16+k; }
                    }
                }
            }
        }
        if (row>=0) {
            if (row==0 && moved && data.x>=eye.y) { return vec4f(0.001,0.001,0.002,-1.0); }
            var prev: i32 = max(row-1,64);
            if (moved) { prev = max(row-1,0); }
            var l: vec4f = textureLoad(basinTex,vec2i(col,prev),0);
            var r: vec4f = textureLoad(basinTex,vec2i(col+1,prev),0);
            var old: vec4f = mix(l,r,f);
            var u: f32 = sat((p.y-old.x)/max(data.x-old.x,0.0000001));
            if (moved) {
                // A linear height segment is hyperbolic in projected elevation.
                var a0: f32 = sectionDepth(f32(prev)-64.0)-rimOrigin.z;
                var a1: f32 = sectionDepth(f32(row)-64.0)-rimOrigin.z;
                var along: f32 = u*a0/max(0.000001,mix(a1,a0,u));
                u = mix(u,along,sweep);
            }
            var surface: vec4f = mix(old,data,u);
            var y: f32 = max(-64.0,f32(row)-65.0+u);
            var point: vec3f = terrainPoint(eye,x,y,p.y);
            var side: vec3f = terrainPoint(eye,x,f32(row)-64.0,data.x)-terrainPoint(eye,x,f32(prev)-64.0,old.x);
            var east: vec3f = vec3f((point.z-eye.z)/((1.0-rimOrigin.z)*493.0),mix(r.x-l.x,hi.x-lo.x,u)*(point.z-eye.z)/(1.0-rimOrigin.z),0.0);
            if (moved) {
                var rise: f32 = mix(r.x-l.x,hi.x-lo.x,u);
                east = terrainPoint(eye,x+0.5,y,p.y+0.5*rise)-terrainPoint(eye,x-0.5,y,p.y-0.5*rise);
            }
            var n: vec3f = normalize(cross(side,east)+vec3f(0.0,0.000000001,0.0));
            var shade: vec3f = clinker(point,n,surface,t,power);
            if (moved) { return vec4f(shade,sectionDepth(y)); }
            return vec4f(shade,point.z);
        }
    }
    var farZ: f32 = 2.3;
    if (moved) { farZ = max(farZ,2.3*distanceScale(eye)); }
    return vec4f(skyColor(p,t),farZ);
}

// The alpha channel carries the first rock hit to the ash integrator.

fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    var film: vec2f = summit(pixel);
    var p: vec2f = sheet(film);
    var t: f32 = 6.2831853*fract(uniforms.time);
    var power: f32 = blast(t);
    var x: f32 = clamp(p.x*493.0+703.5,1.0,1405.99);
    var l: f32 = textureLoad(prefixTex,vec2i(i32(x),7),0).w;
    var r: f32 = textureLoad(prefixTex,vec2i(i32(x)+1,7),0).w;
    var dist: f32 = p.y-mix(l,r,fract(x));
    var aa: f32 = scaleView()/(0.85+0.34*uniforms.approach);
    if (moved) { aa *= lensRatio; }
    // The three samples of an edge take the same call. Direct3D would write
    // out a loop whose length it knows.
    var edge: bool = abs(dist)<aa+abs(r-l);
    var nearHit: vec4f = vec4f(0.0);
    var beside: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var place: vec2f = p;
        if (i>0) { place = sheet(film+aa*(3.0-2.0*f32(i))*vec2f(0.227,0.394)); }
        var hit: vec4f = terrain(place,t,power);
        if (i>0) {
            beside += hit.rgb;
        } else {
            nearHit = hit;
            if (hit.a<0.0 || !edge) { break; }
        }
    }
    if (edge && nearHit.a>=0.0) { nearHit = vec4f((beside+nearHit.rgb)*0.33333333,nearHit.a); }
    return nearHit;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
