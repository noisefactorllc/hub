// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    dawn: f32,
    patina: f32,
    mist: f32,
    rings: f32,
    ripples: f32,
    petals: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var atlasTex: texture_2d<f32>;
@group(0) @binding(2) var chaseTex: texture_2d<f32>;
@group(0) @binding(3) var bedsTex: texture_2d<f32>;
@group(0) @binding(4) var reedsTex: texture_2d<f32>;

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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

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

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f((uniforms.travel-0.5)*1.72,0.638+0.29*(uniforms.altitude-0.5)+0.033*sin(3.0*t),1.96*(uniforms.approach-0.5));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var upright: f32 = 1.0-smoothstep(0.6,1.48,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.16),0.014*sin(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.989+0.028*upright),-0.096-0.068*upright+0.016*cos(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.084*(uniforms.travel-0.5)-0.205*upright+0.014*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
// Yaw defines the axes of the valley. The small pitch and roll
// still belong to the camera on board.
fn heading(forward: vec3f) -> vec3f {
    return normalize(vec3f(forward.x,0.0,forward.z));
}
fn station(eye: vec3f) -> vec3f {
    if (!rigChanged()) { return eye; }
    var ahead: vec3f = heading(viewRay(vec2f(0.5)));
    return rigOrigin(eye,vec3f(ahead.z,0.0,-ahead.x),vec3f(0.0,1.0,0.0),ahead,4.2);
}
fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var ahead: vec3f = heading(viewRay(vec2f(0.5)));
    var ray: vec3f = viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5));
    return rigDirection(ray,vec3f(ahead.z,0.0,-ahead.x),vec3f(0.0,1.0,0.0),ahead);
}

fn sunway() -> vec3f {
    return normalize(vec3f(-0.367,0.142+0.168*uniforms.dawn,1.0));
}

fn fieldAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(atlasTex,i,0),textureLoad(atlasTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(atlasTex,i+vec2i(0,1),0),textureLoad(atlasTex,i+vec2i(1,1),0),f.x),f.y);
}
fn summit(x: f32, width: f32) -> f32 {
    var d: f32 = abs(x)/width;
    return 1.0/sqrt(1.0+sq(sq(d)));
}

// A V of egrets crosses the pass. The outer primaries open behind the
// elbow on the downstroke, slightly out of phase from bird to bird.
fn feather(q: vec2f, a: vec2f, b: vec2f, r0: f32, r1: f32) -> f32 {
    var v: vec2f = b-a;
    var f: f32 = sat(dot(q-a,v)/max(0.00001,dot(v,v)));
    return length(q-a-f*v)-mix(r0,r1,f);
}

fn flight(base: vec3f, eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var result: vec3f = base;
    if (ray.z<=0.0 || ray.y < 0.071 || ray.y > 0.489) { return result; }
    for (var j: i32 = 0; j < 5; j++) {
        var k: f32 = f32(j);
        var side: f32 = 1.0-4.0*fract(0.5*k);
        var z: f32 = 27.0+1.61*k+4.17*sin(t+0.1);
        var d: f32 = (z-eye.z)/max(0.1,ray.z);
        var bird: vec3f = vec3f(-0.73+3.43*sin(t+0.016*k)-0.151*k,7.51+0.37*k+0.585*cos(t*2.0+0.44*k),z);
        bird.x += side*k*1.104;
        bird.y += side*0.537+0.068*sin(14.0*t+k);
        var q: vec2f = (eye.xy+d*ray.xy-bird.xy)*1.396;
        if (abs(q.x) > 1.19 || abs(q.y) > 1.11) { continue; }
        var beat: f32 = t*14.0+1.146*k+0.36*cos(t*2.0+k);
        var stroke: f32 = sin(beat);
        var v: vec2f = turn(q,0.15*sin(3.0*t+1.47*k));
        var a: vec2f = vec2f(abs(v.x),v.y);
        var elbow: vec2f = vec2f(0.464,0.137+0.27*stroke);
        var tip: vec2f = vec2f(1.004-0.28*sq(stroke),0.109+0.687*sin(beat-0.45));
        var wing: f32 = min(feather(a,vec2f(0.0),elbow,0.044,0.084),feather(a,elbow,tip,0.082,0.002));
        var body: f32 = length(q*vec2f(0.49,1.0))-0.112;
        var throat: f32 = feather(q,vec2f(0.0,0.025),vec2f(0.043,0.169),0.043,0.062);
        var beak: f32 = feather(q,vec2f(0.044,0.146),vec2f(0.253,0.124),0.033,0.004);
        var tail: f32 = feather(q,vec2f(-0.057,-0.029),vec2f(-0.347,0.003),0.067,0.021);
        var contour: f32 = min(min(min(body,throat),wing),min(beak,tail));
        var day: f32 = sat(0.42+1.6*v.y+0.27*stroke+0.19*v.x);
        var white: vec3f = mix(vec3f(0.531,0.362,0.224),vec3f(2.2,1.33,0.927),day);
        white += vec3f(0.476,0.322,0.154)*smoothstep(-0.06,0.0,contour);
        white *= mix(0.58,1.0,smoothstep(-0.019,0.044,q.y+0.029*stroke));
        var mask: f32 = 1.0-smoothstep(-0.041,0.041,contour);
        result = mix(result,white,mask*smoothstep(0.0,11.0,d));
    }
    return result;
}

// Camera and reflected rays use the same depth planes. A rounded summit
// breaks into almost vertical walls below the forest.
fn tower(x: f32, w: f32) -> f32 {
    var k: f32 = sq(x/w);
    return inverseSqrt(1.0+sq(k)*(0.71+0.29*k));
}

fn terrace(x: f32, j: i32) -> f32 {
    if (j==0) { return 0.099+0.183*summit(x+0.071,0.173)+0.391*summit(x-0.697,0.222); }
    if (j==1) { return 0.021+0.151*tower(x+0.127,0.178)+0.237*summit(x-0.074,0.211)+0.41*summit(x-0.717,0.158); }
    if (j==2) { return 0.029+0.377*tower(x-0.322,0.193)+0.17*summit(x-0.197,0.179)+0.337*tower(x-0.69,0.165); }
    if (j==3) { return 0.038+0.461*tower(x+0.804,0.217)+0.119*tower(x+0.883,0.121)+0.553*tower(x-0.97,0.33); }
    return -0.076+0.499*tower(x+0.998,0.352)+0.203*summit(x-0.016,0.194)+0.288*tower(x-0.582,0.315);
}

// The nearest crowns obscure the fluted limestone. Overlap lobes at the
// cell corners and use their upper envelope for light and self-shadow.
fn canopy(p: vec2f, relief: f32) -> vec3f {
    var i: vec2f = floor(p);
    var q: vec2f = p-i;
    var crown: f32 = -2.0;
    var d: vec2f = vec2f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var v: vec2f = vec2f(f32(k%2),f32(k/2));
        var r: f32 = hashCell(vec2i(i+v));
        var a: vec2f = q-v-0.31*(vec2f(r,fract(31.139*r))-vec2f(0.5));
        var ball: f32 = sq(0.431+0.319*r)-dot(a,a);
        if (ball>crown) { d = a; crown = ball; }
    }
    return vec3f(d,sqrt(max(0.0,crown+0.19*relief)));
}

fn bench(q: vec2f, j: i32, f: f32) -> f32 {
    var h: f32 = terrace(q.x,j);
    if (rigChanged() && abs(q.x)>2.29) {
        // Each limestone bench continues around the lake, with
        // independent spires at the inside of each distant bend.
        var spacing: f32 = 0.97+0.091*f;
        var section: f32 = floor(q.x/spacing-0.71*f);
        var rise: f32 = 0.0;
        for (var side: i32 = -1; side<=1; side++) {
            var cell: f32 = section+f32(side);
            var detail: vec4f = fieldAt(vec2f(0.593*cell,0.673*f+2.316));
            var crest: f32 = (cell+0.71*f+0.31+0.33*detail.z)*spacing;
            var width: f32 = 0.111+0.275*detail.w;
            var drum: f32 = tower(q.x-crest,width);
            var buttress: f32 = summit(q.x-crest-0.16,width*0.91);
            rise += (0.35+0.49*detail.y)*(drum+buttress*0.45);
        }
        h += leaving()*smoothstep(2.29,2.94,abs(q.x))*(rise-0.079*f);
    }
    if (j==3 && q.x<0.0) { h += 0.031*tower(q.x+0.674,0.092); }
    return h;
}

fn landscape(eye: vec3f, ray: vec3f, t: f32, p: vec2f, stitch: f32) -> vec3f {
    var light: vec3f = sunway();
    var sep: f32 = length(ray-light);
    var air: f32 = exp(-sep*4.15);
    var weather: vec2f = vec2f(1.19*p.x+0.077*sin(t),3.19*p.y+0.091*cos(t));
    var bulk: vec4f = fieldAt(weather+vec2f(0.173,4.13));
    var curl: vec2f = weather*vec2f(1.22,1.87)+0.086*bulk.yx;
    var cloud: vec4f = fieldAt(curl);
    var billow: vec4f = fieldAt(curl+vec2f(0.001,-0.017));
    var edge: f32 = sat(0.471+4.31*(cloud.y-billow.y)+0.13*cloud.z);
    var vapor: f32 = 0.711*cloud.y+0.231*cloud.x+0.17*bulk.y+0.091*cloud.z;
    var high: f32 = smoothstep(0.171,0.587,p.y+0.087*(bulk.x-0.5));
    var sky: vec3f = mix(vec3f(2.19,0.419,0.117),vec3f(1.057,0.431,0.491),high);
    var clouds: vec3f = mix(vec3f(0.631,0.311,0.391),vec3f(1.59,0.547,0.342),edge);
    clouds += vec3f(0.571,0.244,0.16)*(cloud.z+0.81*sat(bulk.z-0.4));
    sky = mix(sky,clouds,0.96*smoothstep(0.424,0.767,vapor)*smoothstep(0.211,0.517,p.y));
    sky += vec3f(1.39,0.253,0.061)*air+vec3f(2.17,0.627,0.08)*exp(-25.0*sep);
    sky += vec3f(14.0,7.3,2.01)*(1.0-smoothstep(0.0151,0.0179,sep));
    if (p.y>0.91+0.4*leaving()) { return sky; }
    for (var j: i32 = 0; j<5; j++) {
        var f: f32 = f32(j);
        var z: f32 = 507.0/(1.0+0.534*f*f);
        if (z<=eye.z) { continue; }
        var q: vec2f = p*(1.0-eye.z/z)+eye.xy/z;
        var r: f32 = q.x+f*3.711;
        var y: f32 = q.y;
        var h: f32 = bench(q,j,f);
        if (stitch>0.0) {
            // Join the two ends of each ridge before testing its silhouette.
            var across: vec2f = q;
            across.x -= flank(p.x)*13.59662136*(1.0-eye.z/z);
            h = mix(h,bench(across,j,f),stitch);
        }
        if (y>h+0.146) { continue; }
        var proj: vec2f = vec2f(r,y);
        var outcrop: f32 = fieldAt(vec2f(4.171*r,1.71*f)).x;
        var notch: f32 = ridge(q.x+0.367,0.127);
        var grain: f32 = 0.132*(outcrop-0.492)-0.037*notch;
        if (stitch>0.0) {
            var otherR: f32 = r-flank(p.x)*13.59662136*(1.0-eye.z/z);
            grain = mix(grain,0.132*(fieldAt(vec2f(4.171*otherR,1.71*f)).x-0.492),stitch);
        }
        h += grain;
        var clump: vec4f = fieldAt(proj*vec2f(3.17,1.193));
        var offset: f32 = 0.153*sqrt(max(0.0,0.49*sat(h-y)))*(clump.x+0.4);
        var uv: vec2f = proj-p*offset;
        var flute: vec4f = fieldAt(uv*vec2f(12.39,1.974)+0.259*clump.zy);
        var cut: vec4f = fieldAt(uv*vec2f(19.17,6.872)+vec2f(0.037*flute.y+0.33*clump.x,flute.y*0.271));
        var foliage: vec4f = fieldAt(uv*vec2f(9.731,10.03)+vec2f(0.035*flute.z));
        var bough: vec3f = canopy(turn(uv*vec2f(37.7,35.1),0.731+0.31*f)+0.413*foliage.zy+clump.xy*1.7,foliage.z-0.5);
        var leaf: f32 = 0.391*foliage.z+0.591*foliage.w+0.113*cut.w;
        h += mix(0.016*clump.y+0.008*flute.z+smoothstep(0.5,2.9,f)*(0.028*bough.z+0.016*(leaf-0.5)),0.017,2.0*min(stitch,1.0-stitch));
        var bank: f32 = h-y;
        if (bank< -0.003) { continue; }
        var slope: f32 = sat(0.661-1.697*clump.y+0.871*flute.x+0.343*cut.x);
        var crack: f32 = smoothstep(0.358,0.497,cut.y*0.641+0.457*cut.x+0.097*cut.z);
        var ribs: f32 = sat(0.711*flute.x+0.391*cut.z+0.271*cut.y-0.149);
        var scar: f32 = slope+0.29*(1.0-cut.y)+0.27*flute.z;
        var rock: f32 = smoothstep(0.491,0.798,scar+0.377*(0.4-foliage.z));
        rock *= smoothstep(0.039,0.112,bank+0.06*(0.5-foliage.x)-0.131*bough.z);
        var cutaway: f32 = sat(rock*(1.0-smoothstep(0.31,0.64,bank)));
        var dusk: f32 = smoothstep(0.17,0.73,flute.x*0.6+clump.x*0.43);
        var warm: f32 = smoothstep(0.22,0.86,0.49+0.61*flute.y-0.41*cut.y);
        var limestone: vec3f = mix(vec3f(0.118,0.091,0.087),vec3f(0.738,0.561,0.407),sat(1.17*ribs*(0.119+0.881*crack)*(0.48+0.621*dusk)*(0.411+0.71*warm)));
        var bounce: f32 = sat(0.311+bough.y+0.381*bough.z+0.59*(leaf-0.49)+0.171*bough.x);
        var leaflets: f32 = sq(sat(1.7*leaf-0.271));
        var foliageLight: f32 = (0.071+0.929*bounce)*leaflets*(0.11+1.07*smoothstep(0.231,0.841,foliage.x+0.39*bough.z));
        var jungle: vec3f = vec3f(0.006,0.016,0.023)+foliageLight*vec3f(0.148,0.181,0.042);
        jungle += vec3f(0.141,0.104,0.031)*foliageLight*ridge(bank,0.017);
        var stone: vec3f = mix(jungle,limestone,cutaway);
        var waft: vec2f = proj*vec2f(1.971,4.771)+vec2f(0.122*cos(t+f),0.04*sin(t));
        var w: vec4f = fieldAt(waft+0.193*clump.xy);
        var steam: f32 = smoothstep(0.357,0.739,0.66*w.x+0.31*w.y+0.137*w.z-0.311*y);
        var extinction: f32 = (0.269+uniforms.mist)*(z*0.0077*(0.27+2.6*exp(-8.4*max(-0.035,y)))+1.11*steam+1.83*exp(-15.0*max(0.0,y)));
        var veil: vec3f = mix(vec3f(0.221,0.223,0.337),vec3f(1.013,0.441,0.344),exp(-max(-0.035,y)*6.5));
        veil += vec3f(1.115,0.351,0.069)*air;
        var mountain: vec3f = mix(veil,stone,exp(-extinction));
        mountain += vec3f(0.731,0.241,0.031)*air*air;
        sky = mix(sky,mountain,smoothstep(-0.0013,0.0013,bank)*smoothstep(0.0,10.0,z-eye.z));
    }
    var ground: f32 = exp(-max(0.0,ray.y)*38.0-fieldAt(p*vec2f(1.3,3.1)).x*0.61);
    sky = mix(sky,vec3f(0.941,0.453,0.313)+vec3f(0.59,0.173,0.037)*air,ground);
    return sky;
}
fn hills(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var p: vec2f = ray.xy/max(ray.z,0.1);
    var horizontal: f32 = length(ray.xz);
    var plain: bool = !rigChanged() || (ray.z>=0.4 && ray.y<=0.64);
    var axis: vec2f = ray.xz/max(horizontal,0.00001);
    var lateral: vec2f = vec2f(axis.y,-axis.x);
    var az: f32 = atan2(ray.x,ray.z+0.00000001);
    var angle: f32 = abs(az);
    var stepArc: f32 = max(0.0,angle-1.15927948);
    var stretch: f32 = 2.29128785+1.7*stepArc+1.1375*(1.0-exp(-4.0*stepArc));
    var distanceToAxis: f32 = max(0.4,axis.y);
    var focusEye: vec3f = vec3f(dot(eye.xz,lateral),eye.y,dot(eye.xz,axis));
    var nearArc: f32 = leaving()*smoothstep(0.0,0.19,stepArc);
    var anchor: vec3f = mix(eye,focusEye,nearArc);
    var x: f32 = axis.x/distanceToAxis;
    if (stepArc>0.0) { x = flank(az)*stretch; }
    p = mix(p,vec2f(x,ray.y/max(0.21,horizontal*distanceToAxis)),leaving());
    var stitch: f32 = 0.5*smoothstep(2.91,3.14159265,angle);
    if (plain) {
        anchor = eye;
        p = ray.xy/max(ray.z,0.1);
        stitch = 0.0;
    }
    // Both ends of the folded panorama are drawn by the same call. Direct3D
    // would write out a loop whose length it knows.
    var sky: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1 && (plain || angle<=2.91)) { break; }
        var q: vec2f = p;
        var share: f32 = stitch;
        if (i==1) {
            q.x = flank(az)*(stretch-13.59662136);
            share = 1.0-stitch;
        }
        var land: vec3f = landscape(anchor,ray,t,q,share);
        if (i==1) { land = mix(sky,land,stitch); }
        sky = land;
    }
    // Above the valley the cloud layer crosses the zenith.
    var y: f32 = max(0.0,ray.y);
    if (y>0.64 && !plain) {
        // Project a gently bowed dome. Shear the high wisps against
        // the lower billows, away from the atlas reflection axes.
        var site: vec2f = turn(ray.xz,0.473)/(y+0.18*dot(ray.xz,ray.xz));
        var flow: vec2f = vec2f(0.15*sin(t),0.093*cos(t));
        var base: vec2f = site*vec2f(1.43,1.16)+vec2f(2.14,2.35)+flow;
        var curl: vec4f = fieldAt(1.93*turn(site,0.721)-flow.yx+vec2f(2.05,2.69));
        var mass: vec4f = fieldAt(base+0.43*(curl.zx-vec2f(0.5)));
        var wisp: vec4f = fieldAt(site*5.17+mass.xz*0.28+vec2f(0.77,1.41));
        var vapour: f32 = smoothstep(0.25,0.82,0.82*mass.y+0.17*wisp.z+0.091*curl.y);
        var cloud: vec3f = mix(vec3f(0.311,0.218,0.382),vec3f(1.177,0.437,0.39),vapour);
        sky = mix(sky,cloud,leaving()*smoothstep(0.64,0.96,y));
    }
    return flight(sky,eye,ray,t);
}
fn bell(j: i32) -> vec4f {
    if (j == 0) { return vec4f(3.894,0.006,8.624,3.251); }
    if (j == 1) { return vec4f(-12.2,-0.12,20.54,2.989); }
    if (j == 2) { return vec4f(-9.31,-0.375,31.75,2.31); }
    if (j == 3) { return vec4f(-5.4,-0.42,47.0,1.82); }
    return vec4f(1.42,-0.24,43.8,1.69);
}

fn lean(j: i32) -> f32 {
    if (j == 0) { return -0.041; }
    if (j == 2) { return 0.263; }
    return 0.05*sin(4.0*f32(j));
}

// Cast bronze. The lip, shoulder, finial and lifting eye all participate
// in the silhouette of both the direct and water-reflected rays.
fn casting(p: vec3f) -> f32 {
    var r: f32 = length(p.xz);
    var d: f32 = (r+0.235*p.y-1.022)*0.96;
    d = min(d,max(r+0.235*p.y-1.035,abs(p.y-0.451)-0.014));
    d = min(d,max(r+0.235*p.y-1.035,abs(p.y-0.668)-0.012));
    {
        var shoulder: f32 = length(vec2f(max(0.0,r-0.234),max(0.0,p.y-0.617)))-0.636;
        shoulder -= 0.37*max(0.0,0.635-p.y);
        var shoulderMix: f32 = sat(0.5+0.5*(d-shoulder)/0.047);
        d = mix(shoulder,d,shoulderMix)+0.047*shoulderMix*(1.0-shoulderMix);
        d = min(d,length(max(vec2f(r-0.362,abs(p.y-1.225)-0.050),vec2f(0.0)))-0.006);
        d = min(d,length(max(vec2f(r-0.317,abs(p.y-1.262)-0.044),vec2f(0.0)))-0.006);
        if (p.y>0.61 && p.y<1.12) {
            // Fold the cast around the bell axis. In the nearest of the
            // eight sectors, resolve the bosses as raised bronze solids.
            var folded: vec2f = abs(turn(p.xz,0.441));
            var along: f32 = min(min(folded.x,folded.y),abs(folded.x-folded.y)*0.70710678);
            var across: f32 = sqrt(max(0.0,dot(folded,folded)-along*along));
            var column: f32 = 0.087*step(0.0435,along);
            var y: f32 = 0.861+0.092*clamp(floor((p.y-0.861)/0.092+0.5),-1.0,1.0);
            var profile: f32 = min(1.022-y*0.235,0.234+sqrt(0.404496-sq(y-0.617)));
            var dotP: vec3f = vec3f(along-column,p.y-y,across-profile+0.011+0.51*sq(column));
            var stud: f32 = length(dotP)-0.027;
            var mount: f32 = length(vec3f(dotP.xy,dotP.z*1.39+0.004))-0.033;
            d = min(d,min(stud,mount));
        }
        if (p.y>1.10) {
            var arch: vec2f = vec2f(p.x*0.884,p.y-1.454);
            var tube: vec2f = vec2f(length(arch)-0.177,p.z);
            var eye: f32 = length(tube)-0.049;
            var band: f32 = abs(p.x)-0.047;
            var collar: f32 = length(vec2f(max(band,0.0),max(0.0,length(tube)-0.052)))-0.009;
            eye = min(eye,collar);
            var coil: vec3f = vec3f(abs(p.x)-0.207,p.y-1.358,abs(p.z));
            var cuff: f32 = length((coil-vec3f(0.003,0.032,0.0))*vec3f(1.13,0.64,1.02))-0.083;
            var face: vec2f = turn(coil.xy,-0.42);
            var snout: f32 = length(vec3f(face.x*0.69,face.y,coil.z*1.2))-0.073;
            var brow: vec3f = vec3f(coil.x-0.03,coil.y-0.091,coil.z-0.044);
            var bead: f32 = length(brow)-0.028;
            var lid: f32 = length(vec2f(length(brow.xy)-0.031,brow.z+0.008))-0.011;
            var crest: f32 = length(vec3f(coil.x+0.011,0.89*(coil.y-0.131),coil.z))-0.064;
            var top: vec2f = coil.xy-vec2f(-0.047,0.17);
            var curl: f32 = length(vec2f(length(top)-0.052,coil.z-0.012))-0.017;
            var lip: vec2f = coil.xy-vec2f(-0.077,-0.003);
            var fang: f32 = length(vec2f(length(lip)-0.036,coil.z-0.058))-0.014;
            var whisker: f32 = length(vec2f(length(coil.xy-vec2f(0.04,0.022))-0.069,coil.z-0.038))-0.014;
            var dragon: f32 = min(min(min(cuff,snout),min(bead,lid)),min(min(crest,curl),min(whisker,fang)));
            d = min(d,min(eye,dragon));
        }
    }
    d = min(d,length(vec2f(max(0.0,r-1.001),p.y-0.042))-0.029);
    return d;
}

fn castNormal(p: vec3f) -> vec3f {
    var b: vec2f = vec2f(0.001,-0.001);
    return safeUnit(b.xyy*casting(p+b.xyy)+b.yyx*casting(p+b.yyx)+b.yxy*casting(p+b.yxy)+b.xxx*casting(p+b.xxx));
}

fn bellRay(ro: vec3f, rd: vec3f, farD: f32) -> vec2f {
    var best: f32 = farD;
    var which: f32 = -1.0;
    for (var k: i32 = 0; k < 5; k++) {
        var b: vec4f = bell(k);
        var q: vec3f = (ro-b.xyz)/b.w;
        var v: vec3f = q-vec3f(0.0,0.406,0.0);
        var nearD: f32 = -dot(v,rd);
        var h: f32 = nearD*nearD+1.717-dot(v,v);
        if (h <= 0.0 || nearD < -1.311 || (nearD-sqrt(h))*b.w > best) { continue; }
        q = vec3f(turn(q.xy,-lean(k)),q.z);
        var dir: vec3f = vec3f(turn(rd.xy,-lean(k)),rd.z);
        var a: f32 = max(0.0,nearD-sqrt(h));
        var e: f32 = min(nearD+sqrt(h),best/b.w);
        // Clip to the bronze flare. In the local frame the crown, raised
        // bosses and rolled lip all fit inside this cone. Near its axis the
        // quadratic degenerates so keep the outer sphere alone.
        var slope: f32 = 0.226;
        var r: f32 = 1.067-slope*q.y;
        var dr: f32 = slope*dir.y;
        var aa: f32 = dot(dir.xz,dir.xz)-dr*dr;
        var bb: f32 = dot(q.xz,dir.xz)+r*dr;
        var cc: f32 = dot(q.xz,q.xz)-r*r;
        if (aa > 0.07) {
            var disc: f32 = bb*bb-aa*cc;
            if (disc<=0.0) { continue; }
            var halfChord: f32 = sqrt(disc);
            a = max(a,(-bb-halfChord)/aa);
            e = min(e,(-bb+halfChord)/aa);
        }
        for (var i: i32 = 0; i < 336; i++) {
            if (a > e) { break; }
            var pos: vec3f = q+a*dir;
            var d: f32 = casting(pos);
            if (pos.y>0.57 && pos.y<1.24 && length(pos.xz)<1.1) { d = min(d,0.063); }
            if (d < 0.00048) {
                best = a*b.w;
                which = f32(k);
                break;
            }
            // Test the clipped waterline once before ending a grazing ray.
            if (a>=e) { break; }
            // Approach the hit envelope conservatively, including the
            // narrow part of a limb where two surfaces almost touch.
            var stride: f32 = max(0.00023,(d-0.000371)*0.81);
            // A ray skimming the broad round shoulder can still meet
            // the handle behind it. Clear the tangent before testing it.
            if (pos.y>1.061 && pos.y<1.199 && length(pos.xz)>0.393) {
                stride = max(stride,0.00069);
            }
            a = min(e,a+stride);
        }
    }
    return vec2f(best,which);
}

fn carving(p: vec2f) -> vec4f {
    let q = vec2f(0.5+fract(p.x*4.0)*768.0,clamp(p.y*480.0,0.0,670.99));
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(chaseTex,i,0),textureLoad(chaseTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(chaseTex,i+vec2i(0,1),0),textureLoad(chaseTex,i+vec2i(1,1),0),f.x),f.y);
}
fn emboss(uv: vec2f) -> f32 { return carving(uv).x; }
fn bronze(point: vec3f, ray: vec3f, dist: f32, j: i32) -> vec3f {
    var b: vec4f = bell(j);
    var q: vec3f = (point - b.xyz) / b.w;
    var p: vec3f = vec3f(turn(q.xy, -lean(j)), q.z);
    var n: vec3f = castNormal(p);
    var a: f32 = atan2(p.x, -p.z) * 0.159154943;
    var uv: vec2f = vec2f(a, p.y);
    var v: vec3f = vec3f(turn(ray.xy, -lean(j)), ray.z);
    if (p.y > 0.104 && p.y < 1.16 && dist < 24.0) {
        var stop: f32 = -dot(n, v);
        var limit: f32 = smoothstep(0.16, 0.47, stop) / max(0.25, stop);
        var driftUV: vec2f = vec2f(dot(v.xz, vec2f(-p.z, p.x)) / (6.2831853 * max(0.08, dot(p.xz, p.xz))), v.y);
        driftUV *= -limit;
        var top: f32 = 0.036;
        for (var k: i32 = 0; k < 7; k++) {
            var delta: f32 = top - emboss(uv + driftUV * top);
            top -= 0.59 * clamp(delta, -0.004, 0.011);
        }
        var weight: f32 = smoothstep(0.104,0.134,p.y)*(1.0-smoothstep(1.13,1.16,p.y));
        uv += driftUV * top * weight * (1.0-smoothstep(21.0,24.0,dist));
    }
    var r: f32 = length(p.xz);
    var footprint: f32 = dist;
    if (rigChanged()) { footprint *= rigFov(); }
    var e: f32 = clamp(0.00079 * footprint / b.w, 0.00183, 0.0112);
    var da: vec2f = vec2f(e / (6.28318 * max(r, 0.18)), 0.0);
    var dh: vec2f = vec2f(0.0, e);
    var trim: vec4f = carving(uv);
    var g: f32 = trim.x;
    var neck: f32 = max(0.0,p.y-0.617);
    var form: f32 = min(1.022-0.235*p.y,0.234+sqrt(max(0.0,0.404496-neck*neck)));
    var dome: f32 = smoothstep(0.001,0.019,r-form)*smoothstep(0.688,0.716,p.y)*(1.0-smoothstep(0.995,1.051,p.y));
    var handle: f32 = smoothstep(1.269,1.338,p.y);
    var polish: f32 = max(dome,0.61*handle);
    var line: f32 = sat(trim.y);
    var grad: vec2f = vec2f(emboss(uv + da) - emboss(uv - da), emboss(uv + dh) - emboss(uv - dh)) / (2.0 * e);
    var tangent: vec3f = normalize(vec3f(-p.z, 0.0, p.x) + vec3f(0.0001, 0.0, 0.0001));
    var metal: vec2f = vec2f(uv.x*5.7+f32(j)*7.2,uv.y);
    var rust: vec4f = fieldAt(1.77*metal+vec2f(0.766,0.191));
    var stain: f32 = 0.731*rust.x+0.269*rust.y;
    var pit: f32 = fieldAt(3.791*metal+vec2f(0.13*rust.z,0.27*stain)).z;
    var grain: f32 = noise2(metal * vec2f(407.0, 183.0));
    // Cross the longitude seam in both weathering charts.
    if (abs(a)>0.47) {
        var other: vec2f = metal-vec2f(5.7*sign(a),0.0);
        var blend: f32 = 0.5*smoothstep(0.47,0.5,abs(a));
        var oxideField: vec4f = fieldAt(1.77*other+vec2f(0.766,0.191));
        var film: f32 = 0.731*oxideField.x+0.269*oxideField.y;
        var fleck: f32 = fieldAt(3.791*other+vec2f(0.13*oxideField.z,0.27*film)).z;
        rust = mix(rust,oxideField,blend);
        stain = mix(stain,film,blend);
        pit = mix(pit,fleck,blend);
        grain = mix(grain,noise2(other*vec2f(407.0,183.0)),blend);
    }
    // Weathering settles in hollows. Wear exposes the boss caps and raised ornament.
    var crevice: f32 = 1.0 - sat(g * 22.0);
    var oxide: f32 = smoothstep(0.767 - 0.255 * uniforms.patina, 0.974 - 0.255 * uniforms.patina, stain * 0.68 + pit * 0.34 + 0.109 * crevice + 0.07 * grain - 0.23*polish + 0.067*trim.z + 0.061*(rust.w-0.5));
    var wear: f32 = sat((pit - 0.24) * 1.65 + 0.42 * grain + g * 11.0 + 0.41*line + 0.62*polish);
    var chip: f32 = smoothstep(0.64, 0.83, pit) * 0.62;
    var rim: f32 = sat(length(grad) * 1.24) * (1.0 - 0.42 * smoothstep(13.0, 24.0, footprint));
    var scar: vec2f = vec2f(grain - 0.5, pit - 0.5);
    grad += scar * (0.14 + chip * 0.28);
    var cut: vec3f = tangent * grad.x + vec3f(0.0, grad.y, 0.0);
    n = normalize(n - (0.94 - 0.38 * smoothstep(11.5, 26.0, footprint)) * (cut - n * dot(n, cut)));
    n = vec3f(turn(n.xy, lean(j)), n.z);
    var refl: vec3f = reflect(ray, n);
    var sun: vec3f = sunway();
    var diff: f32 = max(0.0, dot(n, sun));
    var fres: f32 = 1.0 - sat(dot(-ray, n));
    var fleck: f32 = pow(sat(dot(refl, sun)), 48.0);
    var glint: f32 = pow(sat(dot(refl, sun)), 116.0);
    var warmth: f32 = sat(0.35 + 0.65 * n.y);
    // A worn alloy catches the bright edge of the dawn.
    var umber: vec3f = mix(vec3f(0.027, 0.023, 0.021), vec3f(0.153, 0.107, 0.057), wear * wear);
    var verdigris: vec3f = vec3f(0.061, 0.275, 0.204) * (0.48 + 1.15 * pit);
    var alloy: vec3f = mix(umber, verdigris, oxide * 0.96);
    var boss: f32 = smoothstep(0.697,0.736,p.y)*(1.0-smoothstep(0.981,1.025,p.y));
    var gild: f32 = (0.24 + wear * 0.67 + rim * 0.27 + 0.39*polish + 0.22*line) * (1.0 - 0.82 * oxide);
    var col: vec3f = alloy * (vec3f(0.36, 0.41, 0.48) + warmth * vec3f(0.42, 0.36, 0.26) + vec3f(2.55, 1.32, 0.34) * diff);
    col += vec3f(1.38, 0.72, 0.22) * ((0.039*rim+0.097*line+0.107*polish)*warmth + 3.8 * fleck + 3.91 * glint + 2.61 * diff * diff) * gild;
    col += vec3f(0.081, 0.065, 0.043) * sat(refl.y) * (0.11 + 0.53*gild + 0.65*polish);
    col += vec3f(0.68, 0.38, 0.18) * pow(fres, 2.8) * (0.64 + 1.65 * diff);
    var skyKey: f32 = pow(sat(dot(refl,normalize(vec3f(-0.61,0.70,-0.56)))),39.0);
    col += (0.023+0.65*boss*polish)*gild*vec3f(1.44,0.85,0.393)*skyKey;
    col += vec3f(0.039,0.054,0.07)*sat(refl.y+0.271)*(1.0-0.31*wear);
    var curl: f32 = sat(-n.x*1.21+0.037)*smoothstep(0.201,0.663,fres+0.671*diff);
    col += vec3f(1.071,0.286,0.047)*curl*gild*(0.521+0.47*pit);
    var petalsBand: f32 = smoothstep(0.097,0.121,p.y)*(1.0-smoothstep(0.407,0.437,p.y));
    col += vec3f(0.037,0.021,0.011)*petalsBand*sat(1.4*pit-0.239);
    col *= 1.0-0.273*handle;
    col *= 0.78 + 0.24 * grain + 0.15 * wear;
    col *= mix(0.73, 1.0, smoothstep(-0.01, 0.20, point.y));
    var fog: f32 = (0.54 + uniforms.mist) * (0.00038 * dist * dist) * (0.55 + 1.42 * exp(-1.65 * max(0.0, point.y)));
    var haze: vec3f = vec3f(0.90, 0.54, 0.38) + vec3f(0.82, 0.34, 0.10) * exp(-length(ray - sun) * 6.5);
    return mix(haze, col, exp(-fog));
}

fn lakeNormal(p: vec3f, t: f32) -> vec3f {
    var flow: vec2f = p.xz*vec2f(0.964,2.53);
    var adv: vec2f = vec2f(0.624*cos(t),0.96*sin(t));
    var chop: f32 = fbm(flow*1.49+adv);
    var run: f32 = fbm(flow*3.42-adv+vec2f(0.38*chop));
    var tilt: vec2f = vec2f((chop-0.48)*0.592,run-0.50);
    for (var j: i32 = 0; j < 3; j++) {
        var b: vec4f = bell(j);
        var outward: vec2f = p.xz-b.xz;
        var x: f32 = length(outward)-b.w;
        var pulse: f32 = 0.59+0.41*cos(t*2.0-f32(j)*3.0-x*2.3);
        tilt += outward*inverseSqrt(max(dot(outward,outward),0.000001))*cos(19.0*x-6.0*t+chop)*pulse*exp(-abs(x)*1.24)*(0.09+uniforms.rings*0.46);
    }
    var catspaw: f32 = noise2(12.0*flow+adv*2.04);
    tilt += vec2f(catspaw-0.5,noise2(20.0*flow-adv)-0.5)*0.135/(1.0+sq(p.z*0.17));
    tilt *= (0.027+0.107*uniforms.ripples)/(1.0+max(0.0,p.z)*0.019);
    return normalize(vec3f(tilt.x,1.0,tilt.y));
}

// The bow pitches about the seat. Both gunwales meet a short cap over
// the stem. Side planks, ribs and boards use their own grain directions.
fn prow(ro: vec3f, ray: vec3f, t: f32) -> vec4f {
    var plan: vec2f = turn(ray.xz,-0.117+0.037*sin(t));
    var pitch: vec2f = turn(vec2f(ray.y,plan.y),0.013*sin(2.0*t));
    var rd: vec3f = vec3f(plan.x,pitch.x,pitch.y);
    var z: f32 = 2.123;
    var height: f32 = -0.436+0.013*cos(3.0*t);
    var thickness: f32 = 0.033;
    var hit: f32 = 10000.0;
    var face: f32 = 0.0;
    var rib: f32 = 0.0;
    var crossbar: f32 = 0.0;
    var side: f32 = 1.0;
    var x: f32 = 0.0;
    var p: vec3f = vec3f(0.0);
    var shift: vec3f = ro-camera();
    if (dot(shift,shift)<0.000000001 && rd.z>0.0) {
        if (rd.y>= -0.058 || rd.z<=0.0) { return vec4f(0.0); }
        var lip: f32 = height/(rd.y-0.029*rd.z);
        side = flank(rd.x);
        var slope: f32 = abs(rd.x)+0.283*rd.z;
        var bow: f32 = z-lip*rd.z;
        x = 0.283*z-slope*lip-0.035*bow*bow;
        if (x<0.0 || bow<0.047+9.6*sq(rd.x*lip)) { return vec4f(0.0); }
        var deck: f32 = (height-0.098)/rd.y;
        var speed: f32 = slope-0.044*(rd.y-0.029*rd.z);
        // Solve the curved side plank in its local frame. Use the
        // conjugate root to avoid cancellation at the outer gunwale.
        var offset: f32 = 0.283*z-thickness-0.044*height-0.035*z*z;
        var axial: f32 = speed-0.07*rd.z*z;
        var wall: f32 = 2.0*offset/(axial+sqrt(axial*axial+0.14*rd.z*rd.z*offset));
        hit = min(wall,deck);
        if (wall<deck) { face = 1.0; }
        if (x<thickness || bow<0.153) { hit = lip; face = 2.0; }
        for (var j: i32 = 0; j<3; j++) {
            var start: f32 = 0.893+0.251*f32(j);
            var h: f32 = max((height-0.087)/rd.y,start/rd.z);
            if (h<hit && h*rd.z<start+0.057) {
                hit = h;
                rib = 1.0;
                face = 0.0;
                crossbar = start;
            }
        }
        p = hit*rd;
    } else {
        // Resolve both sides of the curved gunwale in the frame of
        // the skiff. The rig changes the observer, not the waterline.
        var basePlan: vec2f = turn(shift.xz,-0.117+0.037*sin(t));
        var basePitch: vec2f = turn(vec2f(shift.y,basePlan.y),0.013*sin(2.0*t));
        var o: vec3f = vec3f(basePlan.x,basePitch.x,basePitch.y);
        var stern: f32 = -1.127;
        var dy: f32 = flank(rd.y)/max(abs(rd.y),0.000001);
        var dz: f32 = flank(rd.z)/max(abs(rd.z),0.000001);
        var fall: f32 = rd.y-0.029*rd.z;
        var lip: f32 = (height+0.029*o.z-o.y)*flank(fall)/max(abs(fall),0.000001);
        var atLip: vec3f = o+rd*lip;
        var bow: f32 = z-atLip.z;
        var inset: f32 = bow*(0.283-0.035*bow)-abs(atLip.x);
        if (lip>0.0 && atLip.z>=stern && inset>=0.0 && bow>=0.047+9.6*sq(atLip.x) &&
            (inset<thickness || bow<0.153 || atLip.z<stern+0.053)) {
            hit = lip;
            face = 2.0;
        }
        var deck: f32 = (height-0.098-o.y)*dy;
        var floorPos: vec3f = o+rd*deck;
        var d: f32 = z-floorPos.z;
        if (deck>0.0 && deck<hit && floorPos.z>=stern && d>0.047 && abs(floorPos.x)<d*(0.283-0.035*d)) {
            hit = deck;
            face = 0.0;
        }
        var aft: f32 = (stern-o.z)*dz;
        var rear: vec3f = o+rd*aft;
        if (aft>0.0 && aft<hit && abs(rear.x)<(z-stern)*(0.283-0.035*(z-stern)) &&
            rear.y<=height+0.029*stern && rear.y>height-0.39) {
            hit = aft;
            face = 1.0;
        }
        // Each plank cuts the ray in a quadratic. Test the inboard
        // and outboard faces and retain only roots below the lip.
        var along: f32 = z-o.z;
        var a: f32 = 0.035*rd.z*rd.z;
        for (var k: i32 = 0; k<4; k++) {
            var hand: f32 = 2.0*f32(k%2)-1.0;
            var inner: f32 = step(1.5,f32(k));
            var c: f32 = hand*o.x-along*(0.283-0.035*along)+inner*thickness+0.044*(height+0.029*o.z-o.y);
            var b: f32 = hand*rd.x+rd.z*(0.283-0.07*along)-0.044*fall;
            var disc: f32 = b*b-4.0*a*c;
            if (disc<0.0) { continue; }
            var q: f32 = -0.5*(b+flank(b)*sqrt(disc));
            for (var j: i32 = 0; j<2; j++) {
                var h: f32 = q/max(a,0.000000001);
                if (j==1) { h = c*flank(q)/max(0.000000001,abs(q)); }
                if (h<=0.0 || h>=hit) { continue; }
                var pointAt: vec3f = o+h*rd;
                var submergence: f32 = height+0.029*pointAt.z-pointAt.y;
                if (pointAt.z<stern || pointAt.z>z-0.047 || pointAt.x*hand<0.0 || submergence<0.0 ||
                    pointAt.y<height-0.39) { continue; }
                hit = h;
                face = 1.0;
            }
        }
        for (var j: i32 = 0; j<3; j++) {
            var start: f32 = 0.893+0.251*f32(j);
            var lo: f32 = (start-o.z)*dz;
            var hi: f32 = (start+0.057-o.z)*dz;
            var h: f32 = max((height-0.087-o.y)*dy,min(lo,hi));
            var pointAt: vec3f = o+h*rd;
            var rem: f32 = z-pointAt.z;
            if (h>0.0 && h<hit && h<max(lo,hi) && pointAt.y>height-0.098 && pointAt.y<=height-0.08699 &&
                abs(pointAt.x)<rem*(0.283-0.035*rem)) {
                hit = h;
                rib = 1.0;
                face = 0.0;
                crossbar = start;
            }
        }
        if (hit>=10000.0) { return vec4f(0.0); }
        p = o+hit*rd;
        side = flank(p.x);
        x = (z-p.z)*(0.283-0.035*(z-p.z))-abs(p.x);
    }
    var rim: f32 = step(1.9,face);
    var y: f32 = height+0.029*p.z-p.y;
    var u: f32 = p.x;
    var v: f32 = p.z;
    if (face==1.0) { u = y+side*1.2; v = p.z; }
    if (face==2.0) { u = x+side*3.03; v = p.z; }
    if (rib>0.5) { u = p.z-0.47*p.y; v = p.x+2.0*crossbar; }
    var grainId: f32 = u*11.391+0.5;
    var board: f32 = floor(grainId);
    var edge: f32 = abs(fract(grainId)-0.5);
    var join: f32 = smoothstep(0.431,0.486,edge)*(1.0-rib)*(1.0-rim);
    var plank: vec2f = vec2f(u,v);
    var wave: vec4f = fieldAt(plank*vec2f(6.21,1.331));
    var cedar: vec4f = fieldAt(plank*vec2f(19.39,2.17)+vec2f(0.21*wave.y,0.319*wave.x));
    var groove: f32 = 0.5+0.5*cos(u*831.0+9.41*wave.x+1.91*cedar.y);
    var tone: f32 = sat(0.33*wave.y+0.32*wave.x+0.191*cedar.x+0.17*hashCell(vec2i(vec2f(board,5.0)))+0.15*cedar.z);
    var scar: f32 = smoothstep(0.65,0.88,cedar.z)*(1.0-0.67*groove);
    var color: vec3f = mix(vec3f(0.013,0.007,0.009),vec3f(0.317,0.113,0.049),tone*tone);
    color *= (0.779+0.144*groove+0.321*cedar.w)*(1.0-0.53*scar);
    var bevel: f32 = ridge(edge-0.41,0.031)*(1.0-rim);
    var wet: f32 = smoothstep(0.381,0.741,0.29*wave.y+0.51*cedar.y+0.316*cedar.w);
    var contact: f32 = sat((0.283*(z-p.z)-0.035*sq(z-p.z)-abs(p.x)-thickness)*21.0);
    var shine: f32 = wet*wet;
    if (face<0.5) {
        var distanceRib: f32 = abs(fract((p.z-0.922)/0.251+0.5)-0.5);
        var occlusion: f32 = mix(1.0,0.36,ridge(distanceRib,0.198)*(1.0-rib));
        color *= (0.39+0.67*contact)*occlusion;
        color += vec3f(0.477,0.228,0.226)*shine*(0.241+0.711*contact)*occlusion;
        color += vec3f(0.265,0.133,0.041)*bevel;
        if (rib>0.5) {
            color *= 0.71+0.37*smoothstep(0.001,0.006,p.z-crossbar);
            color += vec3f(0.31,0.149,0.074)*ridge(p.z-crossbar-0.003,0.002);
        }
    } else if (face<1.5) {
        color *= (0.49+0.93*smoothstep(0.0,0.096,p.y-height+0.098))*(0.91+side*0.291);
        color += vec3f(0.19,0.094,0.038)*(bevel+shine)*(0.53+0.41*side);
        color *= 1.0-0.46*ridge(y-0.016,0.017);
    } else {
        var bevelLip: f32 = ridge(x-0.005,0.0031)+ridge(x-thickness+0.005,0.003);
        var bevelCap: f32 = ridge(p.z-z+0.071,0.006)+ridge(p.z-z+0.213,0.007);
        color *= 1.0+0.471*cedar.z;
        color += vec3f(1.84,0.654,0.199)*(0.341-0.26*side)*(0.173+shine+bevelLip+bevelCap);
        color += vec3f(1.16,0.376,0.104)*bevelLip*(0.31+wet);
        color *= mix(0.47,1.0,smoothstep(0.0,0.008,x));
    }
    color *= 1.0-0.74*join;
    var nail: vec2f = vec2f((fract(grainId)-0.5)*0.088,(fract((v-0.059)/0.247)-0.5)*0.247);
    if (face>1.5) { nail = vec2f(x-0.024,0.218*(fract(v/0.218)-0.5)); }
    var bead: f32 = length(nail);
    color *= 0.34+0.66*smoothstep(0.0049,0.008,bead);
    color += vec3f(0.31,0.16,0.076)*ridge(bead-0.004,0.0011);
    color += vec3f(0.89,0.717,0.47)*ridge(length(nail+vec2f(0.002)),0.0014);
    return vec4f(color,hit);
}
// Every petal is an inclined ellipsoid. The spiralling whorls shade
// each other from the calyx outward. A closed bud rises on a green stem.
fn blossom(to: vec3f, rd: vec3f, size: f32, a: f32, t: f32, limit: f32) -> vec4f {
    var best: vec4f = vec4f(0.0,0.0,0.0,limit);
    var scale: f32 = abs(size);
    var origin: vec3f = to+vec3f(0.0,0.061*scale,0.0);
    if (size<0.0) {
        origin.y += 0.193*scale;
        var crossRay: vec2f = vec2f(-rd.z,rd.x);
        var l: f32 = length(crossRay);
        var h: f32 = dot(to.xz,rd.xz)/max(1.0e-6,l*l);
        var y: f32 = h*rd.y-to.y;
        if (y>0.0 && y<0.237*scale && h<limit && h>0.0) {
            var k: f32 = dot(crossRay,to.xz)/max(0.0001,l);
            if (abs(k)<0.006) { best = vec4f(vec3f(0.101,0.111,0.017)*(0.71+101.0*k),h); }
        }
    }
    var testD: f32 = dot(origin,rd);
    if (testD<0.0 || testD>limit+0.148*scale || length(origin-testD*rd)>0.148*scale) { return best; }
    for (var k: i32 = 0; k<21; k++) {
        var f: f32 = f32(k);
        var turnA: f32 = f*2.39996+a;
        var incline: f32 = 0.171+0.059*f+0.111*cos(2.0*t+a+0.11*f);
        if (size<0.0) { incline = 1.177+0.0163*f; }
        var side: vec3f = vec3f(cos(turnA),0.0,sin(turnA));
        var axis: vec3f = side*cos(incline)+vec3f(0.0,sin(incline),0.0);
        var across: vec3f = vec3f(side.z,0.0,-side.x);
        var norm: vec3f = cross(across,axis);
        var base: vec3f = origin+(0.064-0.001*f)*scale*axis;
        var radii: vec3f = scale*vec3f(0.023+0.006*abs(sin(turnA)),0.009,0.073-0.0007*f);
        var w: vec3f = vec3f(dot(base,across),dot(base,norm),dot(base,axis))/radii;
        var v: vec3f = vec3f(dot(rd,across),dot(rd,norm),dot(rd,axis))/radii;
        var b: f32 = dot(w,v)/dot(v,v);
        var c: vec3f = w-b*v;
        var hh: f32 = 1.0-dot(c,c);
        if (hh>0.0) {
            var d: f32 = b-sqrt(hh/dot(v,v));
            if (d>0.0 && d<best.a) {
                var q: vec3f = d*v-w;
                var core: f32 = smoothstep(-0.91,0.77,q.z);
                var band: f32 = 0.93+0.07*cos(17.0*q.x+1.131*q.z);
                var petal: vec3f = mix(vec3f(0.517,0.167,0.027),vec3f(2.171,1.641,1.121),core);
                var blush: f32 = smoothstep(0.43,0.91,q.z)*smoothstep(0.061,0.711,sin(turnA*4.0));
                petal *= vec3f(1.0,1.0-0.18*blush,1.0-0.16*blush);
                if (size<0.0) { petal = mix(vec3f(0.089,0.131,0.017),vec3f(1.49,0.61,0.417),core); }
                var longEdge: f32 = 0.63+0.37*sq(q.x)+0.23*q.z;
                var light: f32 = (0.49+0.37*hh+0.36*sat(dot(sunway(),axis)))*band;
                best = vec4f(petal*light*longEdge,d);
            }
        }
    }
    return best;
}

fn blade(q: vec2f, l: f32, az: f32, edge: f32, seed: f32, normal: vec3f, rd: vec3f) -> vec3f {
    var split: f32 = az+0.017*sin(5.19*l+seed);
    var angle: f32 = 9.0*split;
    var capillary: f32 = ridge(sin(angle),0.107);
    var twig: f32 = ridge(sin(55.0*l+2.51*abs(sin(angle))+0.31*sin(8.0*split)),0.227);
    var tissue: vec4f = fieldAt(q*vec2f(0.531,0.639)+vec2f(seed,0.311*seed));
    var wax: f32 = 0.467*tissue.y+0.43*tissue.x+0.189*tissue.z;
    var rim: f32 = smoothstep(edge-0.071,edge-0.008,l);
    var decay: f32 = smoothstep(0.401,0.887,tissue.y+0.29*rim+0.11*tissue.w);
    var vein: f32 = 0.141*capillary+0.044*twig;
    var glow: f32 = sat(0.359+0.107*cos(angle*2.0)+0.671*wax-0.309*l+vein);
    var leaf: vec3f = mix(vec3f(0.012,0.034,0.011),vec3f(0.337,0.451,0.086),glow*glow);
    leaf = mix(leaf,vec3f(0.286,0.117,0.021)*(wax+0.09),0.391*decay);
    var facing: f32 = sat(0.5+0.5*dot(normal,-rd));
    var sunlight: f32 = sat(dot(normal,sunway()));
    leaf *= (0.269+0.91*facing+0.73*sunlight)*(0.69+0.57*fract(seed*131.731));
    leaf += vec3f(0.837,0.451,0.171)*(0.037*capillary+0.131*rim+0.114*ridge(l,0.097));
    leaf += vec3f(1.39,0.717,0.271)*pow(sat(dot(reflect(rd,normal),sunway())),49.0)*tissue.y;
    var tile: vec2f = q*11.0+vec2f(seed);
    var id: f32 = hashCell(vec2i(floor(tile)));
    var local: vec2f = fract(tile)-vec2f(0.191+0.56*fract(id*31.716),0.251+0.54*fract(id*101.1));
    var dropSize: f32 = 0.057+0.146*sq(id);
    var lens: vec2f = local/dropSize;
    var radius: f32 = length(lens);
    if (id>0.583 && radius<1.391) {
        var dotLight: f32 = ridge(length(lens-vec2f(-0.342,0.319)),0.331);
        var dew: f32 = (1.0-smoothstep(0.63,1.18,radius))*smoothstep(0.583,0.677,id);
        leaf *= 1.0-0.61*ridge(radius-0.94,0.213);
        var c: vec3f = leaf*(0.41+1.7*sat(-lens.y))+vec3f(0.94,0.731,0.477)*(2.93*dotLight+0.321*ridge(radius-0.78,0.117));
        leaf = mix(leaf,c,dew);
    }
    return leaf;
}
// Intersect each leaf's tilted paraboloid along the view ray. Both
// roots matter where an upturned edge obscures the far side of a pad.
fn lilies(ro: vec3f, rd: vec3f, water: vec3f, t: f32) -> vec4f {
    if (rd.y*ro.y>=0.0 || (rd.z<=0.0 && ro.z<0.51)) { return vec4f(0.0); }
    var slope: vec2f = vec2f(rd.x,abs(rd.y))/max(0.000001,rd.z);
    var lookup: vec2f = (slope+vec2f(2.0,0.0))*vec2f(32.0,64.0);
    var words: vec4f = vec4f(1048575.0);
    if (rd.z>0.0 && lookup.x>=0.0 && lookup.x<128.0 && lookup.y<96.0) {
        words = textureLoad(reedsTex,vec2i(lookup),0);
    }
    var best: vec4f = vec4f(0.0,0.0,0.0,1000.0);
    var shadow: f32 = 0.0;
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = u32(words[lane]);
        for (var j: i32 = 0; j<20; j++) {
            if (bits==0u) { break; }
            var i: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
            bits = bits & (bits-1u);
            var bed: vec4f = textureLoad(bedsTex,vec2i(0,i),0);
            var shape: vec4f = textureLoad(bedsTex,vec2i(1,i),0);
            var to: vec3f = bed.xyz-ro;
            if (shape.w!=0.0) {
                var flower: vec4f = blossom(to,rd,shape.w,shape.x,t,best.a);
                if (flower.a<best.a) { best = flower; }
            }
            var r: f32 = bed.w;
            var horizontal: vec2f = to.xz;
            var z: f32 = dot(horizontal,rd.xz)/max(0.000001,dot(rd.xz,rd.xz));
            var v: vec2f = rd.xz/r;
            var base: vec2f = (rd.xz*z-horizontal)/r;
            if (dot(base,base)>1.591) { continue; }
            var distancePad: f32 = length(water.xz-bed.xz)/r;
            shadow = max(shadow,1.0-smoothstep(0.656,1.261,distancePad));
            var tilt: vec2f = shape.y*vec2f(cos(shape.x),sin(shape.x));
            var a: f32 = shape.z*dot(v,v);
            var b: f32 = 0.5*(dot(tilt,v)-rd.y)+shape.z*dot(v,base);
            var c: f32 = to.y-z*rd.y+dot(tilt,base)+shape.z*dot(base,base);
            var discrim: f32 = b*b-a*c;
            if (discrim<=0.0) { continue; }
            var root: f32 = -b-flank(b)*sqrt(discrim);
            for (var which: i32 = 0; which<2; which++) {
                var shift: f32 = root/max(a,0.00000001);
                if (which==1) { shift = c*flank(root)/max(0.00000001,abs(root)); }
                var d: f32 = z+shift;
                if (d<=0.0 || d>=best.a || ro.y+rd.y*d<0.0) { continue; }
                var q: vec2f = base+shift*v;
                var l: f32 = length(q);
                if (l>1.091) { continue; }
                var az: f32 = atan2(q.y,q.x+0.00000001)+shape.x;
                var cut: f32 = 1.0-0.901*smoothstep(0.976,0.996,cos(az));
                var lip: f32 = cut+0.039*cos(13.0*az)+0.024*sin(27.0*az+shape.x)+0.011*sin(54.0*az);
                if (l>=lip) { continue; }
                var grad: vec2f = (tilt+2.0*shape.z*q)/r;
                grad += 0.066*vec2f(-q.y,q.x)*sin(13.0*az);
                var normal: vec3f = normalize(vec3f(-grad.x,1.0,-grad.y));
                best = vec4f(blade(q,l,az,lip,f32(i)+0.3,normal,rd),d);
            }
        }
    }
    if (best.a<990.0) { return best; }
    return vec4f(shadow,0.0,0.0,0.0);
}
// Exclude the lake surface and floating leaves inside the moving hull.
fn insideBow(p: vec3f, t: f32) -> bool {
    var shift: vec3f = p-camera();
    var plan: vec2f = turn(shift.xz,-0.117+0.037*sin(t));
    var pitch: vec2f = turn(vec2f(shift.y,plan.y),0.013*sin(2.0*t));
    var bow: f32 = 2.123-pitch.y;
    var drop: f32 = -0.436+0.013*cos(3.0*t)+0.029*pitch.y-pitch.x;
    return pitch.y>=-1.127 && bow>=0.047 && abs(plan.x)<=bow*(0.283-0.035*bow)-0.044*max(0.0,drop);
}
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = clockPhase();
    var ro: vec3f = station(camera());
    var rd: vec3f = gaze(uv);
    if (ro.y<=0.0) { return vec4f(0.003,0.011,0.014,0.0); }
    var boat: vec4f = prow(ro,rd,t);
    if (!rigChanged() && boat.a>0.0) { return boat; }
    var dist: f32 = 184.0;
    if (rd.y < -0.001) { dist = min(dist,-ro.y/rd.y); }
    var object: vec2f = bellRay(ro,rd,dist);
    // A zero-length hit puts the eye in the bronze.
    if (object.y>=0.0 && object.x<=0.0) { return vec4f(0.003,0.011,0.014,0.0); }
    var p: vec3f = ro+rd*dist;
    if (boat.a>=dist && dist<184.0 && object.y<0.0 && insideBow(p,t)) { return boat; }
    var leaf: vec4f = lilies(ro,rd,p,t);
    if (leaf.a>0.0 && insideBow(ro+rd*leaf.a,t)) { leaf = vec4f(0.0); }
    if (boat.a>0.0 && boat.a<object.x && (leaf.a<=0.0 || boat.a<leaf.a)) { return boat; }
    if (leaf.a > 0.0 && leaf.a < object.x) { return leaf; }
    // The mirror image in the lake and the view itself look at the bells and
    // the hills by the same call.
    var lake: bool = object.y<0.0 && dist<184.0;
    var high: bool = lake && ro.y>1.1 && dist>92.0;
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var bounce: vec3f = rd;
    var mirrored: vec2f = vec2f(0.0,-1.0);
    if (lake) {
        n = lakeNormal(p,t);
        bounce = reflect(rd,n);
        bounce = normalize(vec3f(bounce.x,max(0.001,bounce.y),bounce.z));
        mirrored = bellRay(p,bounce,185.0);
    }
    var color: vec3f = vec3f(0.0);
    var direct: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var mirror: bool = i==0;
        if ((mirror && lake) || (!mirror && (!lake || high))) {
            var origin: vec3f = ro;
            var along: vec3f = rd;
            var bell: vec2f = object;
            var before: f32 = 0.0;
            if (mirror) {
                origin = p;
                along = bounce;
                bell = mirrored;
                before = dist;
            }
            var seen: vec3f = vec3f(0.0);
            if (bell.y>=0.0) {
                seen = bronze(origin+along*bell.x,along,before+bell.x,i32(bell.y));
            } else {
                if (mirror) {
                    // At the back of the lake the folded panorama belongs to the
                    // reflected eye, not to a moving point on a distant wave.
                    var arc: f32 = 1.0-smoothstep(-0.43,0.35,bounce.z);
                    origin = mix(p,vec3f(ro.x,-ro.y,ro.z),0.9*leaving()*arc);
                }
                seen = hills(origin,along,t);
            }
            if (mirror) { color = seen; } else { direct = seen; }
        }
    }
    if (object.y>=0.0) { return vec4f(direct,object.x); }
    if (dist>=184.0) { return vec4f(direct,dist); }
    var shadowPad: f32 = 0.0;
    if (dist<8.7) {
        var virtualEye: vec3f = vec3f(ro.x,-ro.y,ro.z);
        var virtualRay: vec3f = normalize(vec3f(rd.x+0.21*n.x,-rd.y+0.13*n.z,rd.z));
        var pad: vec4f = lilies(virtualEye,virtualRay,p,t);
        if (pad.a>0.0 && pad.a<dist+mirrored.x) {
            var reflectPad: f32 = 1.0-smoothstep(7.31,8.7,dist);
            color = mix(color,pad.rgb,reflectPad);
            shadowPad = reflectPad;
        }
    }
    var fres: f32 = 0.294+0.703*pow(1.0-sat(dot(-rd,n)),2.55);
    var tide: vec3f = vec3f(0.011,0.062,0.046)*(0.76+0.45*noise2(p.xz));
    color = mix(tide,color,fres);
    // The unresolved short waves broaden the reflection down the lake.
    var sun: vec3f = sunway();
    var crossSun: f32 = bounce.x*sun.z-bounce.z*sun.x;
    var width: f32 = 0.0169+0.072*abs(rd.y);
    var flow: vec2f = vec2f(1.67*p.x+0.23*sin(t),8.13*p.z+0.49*cos(2.0*t));
    var crest: vec4f = fieldAt(flow);
    var crestLight: f32 = smoothstep(0.527,0.77,0.42*crest.y+0.547*crest.x+0.153*crest.z+2.91*(n.z+n.x));
    var gleam: f32 = ridge(crossSun,width)*ridge(bounce.y-sun.y,0.271);
    var trail: f32 = ridge(crossSun,width*3.671);
    var visible: f32 = (1.0-step(-0.5,mirrored.y))*(1.0-shadowPad);
    if (rigChanged()) { visible *= smoothstep(0.0,0.1,dot(bounce.xz,sun.xz)); }
    color += visible*(vec3f(0.637,0.119,0.031)*trail*(0.35+crestLight)+vec3f(11.6,4.1,0.919)*gleam*crestLight);
    color += visible*vec3f(1.11,0.417,0.11)*pow(sat(dot(sun,bounce)),1189.0);
    // Detached petal boats with small menisci, carried by the breeze.
    var flotsam: vec2f = p.xz*vec2f(1.66,1.73)+vec2f(0.32*cos(t),0.44*sin(t));
    var tile: vec2f = floor(flotsam);
    var seed: f32 = hashCell(vec2i(tile));
    if (seed > 0.472 && dist < 12.0) {
        var pos: vec2f = fract(flotsam)-vec2f(0.235+0.54*fract(seed*81.3),0.219+0.556*fract(seed*31.7));
        pos = turn(pos,seed*57.36+0.42*sin(2.0*t+seed));
        var fold: f32 = length(vec2f(pos.x,pos.y*1.65+0.016*cos(pos.x*34.0)));
        var edge: f32 = 1.0-smoothstep(0.057,0.078,fold);
        var contact: f32 = ridge(fold-0.069,0.034)*(1.0-smoothstep(6.0,12.0,dist))*uniforms.petals;
        color *= 1.0-0.67*contact;
        var blush: vec3f = mix(vec3f(1.85,0.574,0.394),vec3f(2.12,1.77,1.14),sat(pos.x*9.0+0.5));
        blush *= 0.61+0.391*ridge(pos.y+0.019,0.011)+0.41*smoothstep(0.013,0.053,fold);
        color = mix(color,blush,edge*(1.0-smoothstep(6.0,12.0,dist))*uniforms.petals);
    }
    // At altitude the limit of the reflection trace falls below the
    // horizon. Let the same valley mist take over on both sides.
    if (high) {
        color = mix(color,direct,smoothstep(1.1,3.4,ro.y)*smoothstep(92.0,181.0,dist));
    }
    return vec4f(color*(1.0-0.66*leaf.x),dist);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
