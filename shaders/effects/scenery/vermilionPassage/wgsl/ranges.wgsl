// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    solar: f32,
    mist: f32,
    torrent: f32,
    breeze: f32,
    flock: f32,
    petals: f32,
    focus: f32,
    ink: f32,
    grain: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// Keep the paper fibres and the silhouettes in register on both backends.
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

fn strata(origin: vec2f) -> f32 {
    var p: vec2f = origin;
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    for (var i: i32 = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn scaleFactor() -> f32 {
    return max(1.0,1.14*uniforms.resolution.y/uniforms.resolution.x);
}

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

fn sheet(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*(scaleFactor()/uniforms.resolution.y);
}

fn stroke(d: f32, r: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(r-aa,r+aa,d);
}

// A wet stroke can turn sharply at the joint and taper to a dry point.

fn brush(p: vec2f, a: vec2f, b: vec2f, ra: f32, rb: f32) -> f32 {
    var axis: vec2f = b-a;
    var along: f32 = clamp(dot(p-a,axis)/max(0.00001,dot(axis,axis)),0.0,1.0);
    return length(p-a-along*axis)-mix(ra,rb,along);
}

// The shoulder, wrist and tips follow the same stroke with a delay.
// The near and far wings separate in projection as the pair banks.
fn primaries(bg: vec3f, q: vec2f, side: f32, beat: f32, bank: f32, aa: f32) -> vec3f {
    var lead: f32 = sin(beat);
    var wrist: f32 = sin(beat-0.47);
    var curl: f32 = sin(beat-0.86);
    var tilt: f32 = side*bank;
    var lift: f32 = 0.46*lead+tilt;
    var joint: vec2f = vec2f(-0.084+0.16*side,0.25*lift);
    var shoulder: vec2f = vec2f(-0.053,0.015);
    var bend: vec2f = joint+vec2f(0.114+0.134*side-0.063*cos(beat),0.31*(0.78*wrist+tilt));
    var fore: f32 = brush(q,shoulder,joint,0.093,0.118);
    var arm: f32 = brush(q,joint,bend,0.118,0.082);
    var wing: f32 = min(fore,arm);
    var jet: vec3f = vec3f(0.024,0.043,0.047);
    var shadow: vec3f = vec3f(0.46,0.55,0.514);
    var feather: vec3f = mix(vec3f(0.824,0.84,0.746),vec3f(1.0,0.977,0.863),0.5+0.5*side);
    var plume: f32 = 2.0;
    var barbs: f32 = 2.0;
    var groove: f32 = 2.0;
    for (var i: i32 = 0; i<9; i++) {
        var f: f32 = f32(i)*0.125;
        var s: f32 = sin(3.14159265*f);
        var base: vec2f = mix(bend,joint,f*0.63)+vec2f(0.018-0.116*f,0.0);
        var tip: vec2f = bend+vec2f(0.20*side-0.548*f+0.038,0.52*(0.84*curl+tilt)*(1.0-0.46*f+0.19*s));
        tip += vec2f(-0.039,0.04*side)*sin(beat-0.91-f*0.3);
        var elbow: vec2f = mix(base,tip,0.55)+vec2f(0.019,0.025*lift);
        var shaft: f32 = min(brush(q,base,elbow,0.059,0.052),brush(q,elbow,tip,0.052,0.001));
        var rootFeather: vec2f = mix(shoulder,bend,0.74-0.63*f)+vec2f(0.047,0.017*lift);
        var quill: vec2f = mix(elbow,base,0.66);
        barbs = min(barbs,brush(q,rootFeather,quill,0.002,0.011));
        plume = min(plume,shaft);
        groove = min(groove,brush(q,base,elbow,0.012,0.002));
    }
    var tips: vec3f = mix(jet,shadow,0.47*stroke(groove,0.0,aa));
    var c: vec3f = mix(bg,tips,stroke(plume,0.0,aa));
    var aft: vec2f = joint+vec2f(-0.12,-0.011);
    var cover: f32 = min(wing,min(brush(q,aft,bend,0.079,0.069),brush(q,shoulder,aft,0.086,0.079)));
    c = mix(c,jet,stroke(cover,0.012,aa));
    var stripe: f32 = stroke(groove,0.0,aa)*smoothstep(-0.12,-0.029,cover);
    feather = mix(feather,shadow,0.47*stripe+0.22*smoothstep(-0.074,0.0,cover));
    feather = mix(feather,shadow,0.68*stroke(barbs,0.0,aa));
    return mix(c,feather,stroke(cover,-0.007,aa));
}

fn craneBody(bg: vec3f, p: vec2f, x: f32, companion: f32, phase: f32, aa: f32) -> vec3f {
    var glide: f32 = phase*2.0-0.68*companion;
    var beat: f32 = phase*(18.0+3.0*companion)+1.8*sin(glide)+0.97+1.61*companion;
    var y: f32 = 0.283+0.046*sin(glide)+0.017*cos(phase*3.0+companion)+0.073*companion-0.006*sin(beat-0.4);
    var span: f32 = (0.093+0.014*uniforms.flock)*(1.0-0.32*companion);
    var q: vec2f = (p-vec2f(x,y))/span;
    if (abs(q.x)>1.55 || abs(q.y)>1.55) { return bg; }
    var angle: f32 = 0.175*cos(glide)-0.104*sin(phase*3.0+companion);
    q = vec2f(q.x*cos(angle)+q.y*sin(angle),q.y*cos(angle)-q.x*sin(angle));
    var bank: f32 = 0.49+0.13*sin(phase+companion);
    var px: f32 = 0.78*aa/span;
    var c: vec3f = primaries(bg,q,1.0,beat,bank,px);
    var jet: vec3f = vec3f(0.021,0.043,0.052);
    var cream: vec3f = vec3f(1.0,0.976,0.859);
    // Trailing legs and hooked toes turn slightly with the breeze.
    for (var i: i32 = 0; i<2; i++) {
        var k: f32 = f32(i);
        var heel: vec2f = vec2f(-0.90-0.064*k,-0.075+0.048*k+0.027*sin(glide+0.55*k));
        var leg: f32 = brush(q,vec2f(-0.17,0.0),heel,0.014,0.007);
        var toe: f32 = brush(q,heel,heel-vec2f(0.09,0.038),0.015,0.002);
        c = mix(c,jet,stroke(min(leg,toe),0.0,px));
    }
    var body: f32 = min(brush(q,vec2f(-0.402,-0.016),vec2f(-0.022,0.0),0.022,0.117),
                     brush(q,vec2f(-0.022,0.0),vec2f(0.201,0.013),0.117,0.058));
    c = mix(c,jet,stroke(body,0.011,px));
    c = mix(c,mix(vec3f(0.655,0.72,0.69),cream,smoothstep(-0.092,-0.027,q.y)),stroke(body,-0.004,px));
    var head: vec2f = vec2f(0.729,0.116+0.031*sin(glide));
    var base: vec2f = vec2f(0.201,0.015);
    var bend: vec2f = vec2f(0.456,0.123);
    var bill: vec2f = head+vec2f(0.258,-0.018);
    var neck: f32 = min(brush(q,base,bend,0.051,0.027),brush(q,bend,head,0.027,0.031));
    var eye: f32 = length(q-head);
    c = mix(c,jet,stroke(min(neck,eye-0.048),0.004,px));
    c = mix(c,jet,stroke(brush(q,head,bill,0.021,0.0005),0.0,px));
    c = mix(c,cream,stroke(brush(q,bend+vec2f(0.0,0.017),head+vec2f(0.0,0.024),0.011,0.012),0.0,px));
    c = mix(c,vec3f(0.91,0.078,0.024),stroke(length((q-head-vec2f(-0.003,0.035))*vec2f(0.65,1.0)),0.03,px));
    c = mix(c,cream,stroke(eye,0.010,px));
    c = mix(c,vec3f(0.831,0.516,0.134),stroke(brush(q,head+vec2f(0.039,0.009),bill,0.008,0.0),0.0,px));
    return primaries(c,q,-1.0,beat,bank,px);
}

fn craneLeg(companion: f32, halfSpan: f32) -> f32 {
    var cycle: f32 = fract(uniforms.time);
    var passT: f32 = fract(cycle+0.5+(0.132-0.239*companion)/(2.0*halfSpan));
    return 2.0*passT-1.0;
}

fn crane(bg: vec3f, p: vec2f, companion: f32, phase: f32, aa: f32) -> vec3f {
    var halfSpan: f32 = 0.5*uniforms.resolution.x*aa+0.28;
    var x: f32 = craneLeg(companion,halfSpan)*halfSpan;
    return craneBody(bg,p,x,companion,phase,aa);
}

// The first wash sets broad, asymmetric outcrops. Break only the
// shoulders with smaller ledges, leaving the valley open to the light.
fn crown(x: f32, centre: f32, width: f32) -> f32 {
    var v: f32 = (x-centre)/width;
    return exp(-v*v*(0.39+v*v*0.43));
}

fn ridgePine(v: vec2f, seed: f32, aa: f32) -> f32 {
    if (abs(v.x)>0.79 || v.y< -0.19 || v.y>1.19) { return 0.0; }
    var x: f32 = v.x-0.31*(seed-0.5)*v.y-0.057*sin(7.77*v.y+12.93*seed);
    var d: f32 = max(abs(x)-0.041*(1.1-v.y),v.y-1.0);
    var height: f32 = v.y+0.119*abs(x);
    var indexY: f32 = floor(height*6.0);
    var h: f32 = abs(fract(height*6.0)-0.43)+0.251*(noise2(v*21.0)-0.5);
    var spread: f32 = (0.31+0.219*sin(indexY*18.37+seed*121.0))*(1.21-height);
    var width: f32 = abs(x-0.081*sin(17.41*indexY));
    var branch: f32 = max(0.161*(h-0.41),width-spread+0.217*h);
    branch = max(branch,max(0.211-height,height-1.09));
    return stroke(min(d,branch),0.0,aa);
}

fn ridgeHeight(x: f32, k: f32) -> f32 {
    var side: f32 = 2.0*step(0.0,x)-1.0;
    var reach: f32 = abs(x);
    var shoulder: f32 = smoothstep(0.127,0.471,reach-0.039*k);
    var high: f32 = 0.591-0.019*side+0.039*(k-3.0);
    var level: f32 = crown(reach,high,0.119);
    var ridge: f32 = strata(vec2f(x*4.117,21.71*k));
    var grit: f32 = noise2(vec2f(x*33.17,13.71*k));
    var height: f32 = -0.081-0.023*k+(0.197+0.016*k)*shoulder;
    height += 0.039*cos(17.0*x+4.71*k)+(ridge-0.47)*(0.149+0.151*shoulder);
    if (k>2.5) {
        var mass: f32 = 0.203*level+0.131*crown(reach,0.416,0.077)+0.107*crown(reach,0.833,0.129);
        height = -0.137+0.119*shoulder+mass*(0.901-0.15*side)+0.133*(ridge-0.49);
    }
    height += (grit-0.53)*0.031;
    return height;
}

fn mountain(p: vec2f, k: f32, phase: f32, aa: f32) -> vec4f {
    var shift: f32 = (uniforms.travel-0.5)*(0.039+0.077*k);
    var x: f32 = p.x+shift;
    var side: f32 = 2.0*step(0.0,x)-1.0;
    var reach: f32 = abs(x);
    var shoulder: f32 = smoothstep(0.127,0.471,reach-0.039*k);
    var high: f32 = 0.591-0.019*side+0.039*(k-3.0);
    var height: f32 = ridgeHeight(x,k);
    var d: f32 = height-p.y;
    if (d< -0.159) { return vec4f(0.0); }
    var skew: f32 = x+side*(0.137*p.y+0.217*p.y*p.y);
    var chisel: f32 = strata(vec2f(skew*18.1,p.y*13.17+21.0*k));
    var chip: f32 = noise2(vec2f(x*131.0,113.0*p.y));
    var contour: f32 = d+0.057*(chisel-0.417)+0.007*(chip-0.511);
    var edge: f32 = smoothstep(-aa,aa,contour);
    var copse: f32 = 0.0;
    if (k>1.5 && shoulder>0.1 && abs(d)<0.154) {
        var id: f32 = floor(x*8.0);
        var seed: f32 = hashCell(vec2i(vec2f(id,k+51.0)));
        var crownX: f32 = (id+0.41+0.17*seed)/8.0;
        var h: f32 = 0.033+0.026*seed;
        var rootY: f32 = ridgeHeight(crownX,k)-0.019;
        var b: vec2f = vec2f(x-crownX,p.y-rootY);
        copse = ridgePine(b/h,seed,aa/h)*smoothstep(0.071,0.457,shoulder);
    }
    if (edge+copse<=0.0) { return vec4f(0.0); }
    var uv: vec2f = vec2f(skew*13.0,3.7*p.y+11.37*k);
    var shelf: f32 = strata(vec2f(x*9.17,27.1*p.y+11.31*k));
    var folded: f32 = uv.x+0.691*(chisel-0.49)+0.361*shelf+0.131*sin(uv.y*7.0+5.31*noise2(uv));
    var tilt: f32 = fract(folded-0.31*side*uv.y);
    var plane: f32 = smoothstep(0.09,0.611,tilt)*(1.0-smoothstep(0.831,1.0,tilt));
    if (side>0.0) { plane = 1.0-plane; }
    var exposed: f32 = noise2(uv);
    var roll: f32 = 0.5-0.44*clamp((reach-high)*8.11,-1.0,1.0);
    var shade: f32 = smoothstep(0.287,0.731,0.103*plane+0.317*exposed+0.437*chisel+0.153*roll);
    var overlap: f32 = smoothstep(0.431,0.617,shelf);
    var slate: vec3f = mix(vec3f(0.237,0.257,0.217),vec3f(0.641,0.641,0.511),shade);
    var col: vec3f = mix(slate,vec3f(0.937,0.797,0.637),shade*(0.691+0.29*chisel));
    col *= 0.811+0.091*overlap+0.131*chip+0.179*chisel;
    var fault: f32 = stroke(abs(tilt-0.143),0.019,13.0*aa);
    var split: f32 = stroke(abs(shelf-0.457),0.023,0.037);
    col *= 1.0-0.593*fault*(1.0-smoothstep(0.29,0.63,chisel))-0.197*split*exposed;
    col = mix(col,vec3f(0.251,0.311,0.207),0.819*smoothstep(0.511,0.771,shelf+0.241*(chip-0.5))*smoothstep(0.451,0.617,chisel));
    col = mix(col,vec3f(0.167,0.201,0.146),copse*0.93);
    edge = max(edge,copse);
    // A split lip of pale water breaks into spray on the lower ledge.
    if (k>2.5 && abs(reach-0.467)<0.091) {
        var seam: f32 = reach-0.467-0.029*side;
        var fallY: f32 = 0.087-0.017*side;
        var stream: f32 = seam-0.0011*sin(47.1*p.y+k)-0.039*(p.y-fallY);
        var water: f32 = noise2(vec2f(517.0*stream+11.71*k,0.71));
        var span: f32 = 0.006+0.013*uniforms.torrent+0.0041*water;
        var fall: f32 = stroke(abs(stream),span,aa);
        var run: f32 = 0.811+0.189*sin(197.0*p.y+phase*11.0+9.0*water);
        var strand: f32 = 0.71+0.29*smoothstep(0.23,0.657,water);
        strand *= 1.0-0.371*stroke(abs(stream-0.317*span),0.0017,aa);
        fall *= smoothstep(-0.017,0.021,fallY-p.y+0.013*water);
        col = mix(col,vec3f(1.0,0.981,0.883),fall*run*strand);
    }
    var cloud: vec3f = vec3f(0.941,0.883,0.761);
    var drift: vec2f = vec2f(0.331*sin(phase+k),0.317*cos(phase));
    var smoke: f32 = strata(p*vec2f(5.11,27.1)+drift+vec2f(5.19*k));
    var fog: f32 = smoothstep(0.017,0.171,-p.y+0.026*k+0.137*(smoke-0.5));
    var fade: f32 = 0.209+0.209*k+0.211*shoulder;
    var strength: f32 = fade*(1.0-0.89*fog)*(1.0-0.371*uniforms.mist);
    var mistColor: vec3f = mix(cloud,vec3f(0.821,0.851,0.811),0.19+0.111*k);
    return vec4f(mix(mistColor,col,strength),edge);
}
fn skyPaint(p: vec2f, phase: f32, aa: f32, elevation: f32) -> vec3f {
    var sun: vec2f = vec2f(0.013-0.051*(uniforms.travel-0.5),0.223+0.093*(uniforms.solar-0.5));
    var paper: vec3f = vec3f(0.997,0.947,0.811);
    var n: f32 = strata(p*vec2f(2.4,13.0)+vec2f(sin(phase),0.32*cos(phase)));
    var c: vec3f = mix(paper,vec3f(0.803,0.671,0.491),smoothstep(0.017,0.661,elevation+0.151*(n-0.5)));
    var dist: f32 = length(p-sun);
    var radius: f32 = 0.181+0.051*uniforms.approach;
    var grainWash: f32 = strata(p*vec2f(27.1,33.1));
    var disc: f32 = stroke(dist+0.0027*(grainWash-0.41),radius,aa);
    var pool: f32 = smoothstep(-0.173,0.141,p.y-sun.y);
    var cinnabar: vec3f = mix(vec3f(1.0,0.727,0.51),vec3f(0.881,0.293,0.217),pool);
    cinnabar += vec3f(0.191,0.237,0.163)*(grainWash-0.511);
    c = mix(c,cinnabar,disc);
    var cloud: f32 = strata(p*vec2f(4.6,70.0)+vec2f(1.5*sin(phase),cos(phase)));
    var ribbon: f32 = exp(-47.0*(elevation-0.201)*(elevation-0.201));
    c = mix(c,paper,(0.231+0.59*ribbon)*smoothstep(0.503,0.781,0.46*n+0.54*cloud));
    c += vec3f(0.113*(n-0.5));
    // A distant flock wheels in front of the sun.
    var flight: vec2f = p-vec2f(0.458*cos(phase+1.1)-0.096,0.344+0.055*sin(phase));
    if (abs(flight.x)<0.31 && abs(flight.y)<0.24) {
        for (var i: i32 = 0; i<18; i++) {
            var k: f32 = f32(i);
            var seed: f32 = hashCell(vec2i(vec2f(k,71.0)));
            var v: f32 = (k-8.5)/8.5;
            var q: vec2f = flight-vec2f(v*0.24+0.023*sin(k+phase),-0.11*abs(v)+0.12*(seed-0.5)+0.06*sin(phase*2.0+v*1.9));
            var span: f32 = (0.005+0.011*seed)*(0.58+uniforms.flock);
            var u: f32 = abs(q.x)/span;
            if (u>=1.08) { continue; }
            var beat: f32 = sin(phase*11.0+7.0*seed);
            var f: f32 = q.y-span*(0.67*beat*u+0.34*sin(3.14*u)+0.14*q.x/span);
            var wing: f32 = stroke(abs(f),span*0.114*max(0.0,1.0-u),aa*0.66)*(1.0-smoothstep(0.78,1.08,u));
            c = mix(c,vec3f(0.045,0.068,0.063),wing);
        }
    }
    return c;
}

fn sky(p: vec2f, phase: f32, aa: f32) -> vec3f {
    return skyPaint(p,phase,aa,p.y);
}

// Rays point down -Z from the program camera. The waterline on the
// gate plane projects to the same height as in the original print.
fn printDirection(p: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz,p),dot(viewMatrix[1].xyz,p),dot(viewMatrix[2].xyz,p));
}

fn printEye() -> vec3f {
    return printDirection(-viewMatrix[3].xyz);
}

fn printRay(pixel: vec2f) -> vec3f {
    var xy: vec2f = (pixel*2.0-uniforms.resolution)*(viewTanHalfFov*scaleFactor()/uniforms.resolution.y);
    return normalize(printDirection(vec3f(xy,-1.0)));
}

fn viewWeight() -> f32 {
    var turn: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    var shift: f32 = length(printEye()-vec3f(0.0,0.0,5.0));
    return smoothstep(0.0,0.035,turn+0.2*shift+abs(viewTanHalfFov-0.5773502691896258));
}

fn waterLevel() -> f32 {
    return 5.77350269*(-0.291-0.073*(uniforms.altitude-0.5));
}

fn waterT(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y>=-0.00001 || eye.y<=waterLevel()) { return 1e6; }
    return min(1e6,(waterLevel()-eye.y)/ray.y);
}

// Long strokes at the shore become finer towards the horizon. The
// same ripple field reflects the distant hills and the near branches.
fn waterInk(hit: vec3f) -> vec2f {
    var cycle: f32 = 6.28318530718*fract(uniforms.time);
    var flow: vec2f = vec2f(0.52*sin(cycle),0.88*cos(cycle));
    var lake: vec2f = hit.xz*vec2f(0.17320508,0.043);
    var ripple: f32 = noise2(lake*vec2f(19.0,313.0)+flow);
    var drift: f32 = strata(lake*vec2f(8.1,102.0)+flow);
    return vec2f((ripple-0.5)*0.62+(drift-0.5)*0.96,drift);
}

fn waterBounce(hit: vec3f, ray: vec3f) -> vec3f {
    var wave: vec2f = waterInk(hit);
    var chop: f32 = (0.019+0.047*uniforms.torrent)*smoothstep(0.0,0.28,-ray.y);
    var normal: vec3f = normalize(vec3f(chop*(wave.y-0.5),1.0,chop*wave.x));
    var bounced: vec3f = reflect(ray,normal);
    return normalize(vec3f(bounced.x,abs(bounced.y),bounced.z));
}

// Keep the painted outlines registered to their depth as a camera
// first leaves the authored view. The original shot keeps its exact UVs.
fn printPoint(pixel: vec2f, z: f32) -> vec2f {
    if (viewWeight()==0.0) { return sheet(pixel); }
    var eye: vec3f = printEye();
    var ray: vec3f = printRay(pixel);
    var hit: vec3f = eye+ray*((eye.z-z)/max(0.001,-ray.z));
    return hit.xy/(1.15470054*(5.0-z));
}

fn drawPrint(pixel: vec2f) -> vec4f {
    var p: vec2f = printPoint(pixel,-75.0);
    var aa: f32 = scaleFactor()/uniforms.resolution.y;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var waterline: f32 = -0.291-0.073*(uniforms.altitude-0.5);
    if (p.y<waterline-0.011-aa) { return vec4f(0.0,0.0,0.0,1.0); }
    var farWater: f32 = -0.131-0.031*(uniforms.altitude-0.5);
    var depth: f32 = max(0.0,farWater-p.y);
    var q: vec2f = p;
    var waves: f32 = 0.0;
    if (depth>0.0) {
        var flow: vec2f = vec2f(0.431*sin(phase),0.719*cos(phase));
        waves = strata(p*vec2f(9.17,157.71)+flow)-0.49;
        q += vec2f(0.053*waves,depth*(2.15+1.111*waves));
    }
    var land: vec2f = q*mix(1.05,0.92,uniforms.approach)+vec2f(0.0,0.03*(uniforms.altitude-0.5));
    var c: vec3f = vec3f(0.0);
    var clearPaper: f32 = 1.0;
    for (var i: i32 = 3; i>=0; i--) {
        var layer: vec4f = mountain(land,f32(i),phase,aa);
        c += layer.rgb*(clearPaper*layer.a);
        clearPaper *= 1.0-layer.a;
        if (clearPaper<=0.0) { break; }
    }
    if (clearPaper>0.0) { c += clearPaper*sky(q,phase,aa); }
    if (depth>0.0) {
        var reach: f32 = smoothstep(0.0,0.211,depth);
        c = mix(c,vec3f(0.471,0.571,0.531),0.141+0.417*reach);
        var glitter: f32 = exp(-19.0*(q.x+waves*0.117)*(q.x+waves*0.117));
        c = mix(c,vec3f(0.977,0.831,0.553),glitter*(0.39+waves));
        c += vec3f(0.37*waves+0.117*smoothstep(0.091,0.331,waves));
    }
    c = crane(c,p,1.0,phase,aa);
    c = crane(c,p,0.0,phase,aa);
    return vec4f(c,1.0);
}

// Project the sun and distant flock onto their original bearing.
// Overhead the fibres cross a plane so the wash has no pole.
fn worldSky(ray: vec3f, phase: f32, aa: f32) -> vec3f {
    var gust: vec2f = vec2f(sin(phase),0.32*cos(phase));
    var wind: vec2f = vec2f(1.5*gust.x,cos(phase));
    var paper: vec3f = vec3f(0.997,0.947,0.811);
    var ochre: vec3f = vec3f(0.803,0.671,0.491);
    var cap: f32 = smoothstep(0.53,0.68,ray.y);
    var overhead: vec3f = vec3f(0.0);
    if (cap>0.0) {
        var fibre: vec2f = ray.xz/(ray.y+0.23);
        var wash: f32 = strata(fibre*vec2f(2.4,13.0)+gust);
        var wisp: f32 = strata(fibre*vec2f(4.6,70.0)+wind);
        var veil: f32 = smoothstep(0.503,0.781,0.46*wash+0.54*wisp);
        overhead = mix(ochre,paper,0.231*veil)+vec3f(0.113*(wash-0.5));
        if (cap>=1.0) { return overhead; }
    }
    var front: f32 = smoothstep(0.47,0.65,-ray.z);
    var sunward: vec3f = vec3f(0.0);
    if (front>0.0) {
        sunward = skyPaint(ray.xy*(0.8660254/(-ray.z)),phase,aa/(-ray.z),0.94*ray.y);
        if (front>=1.0) { return mix(sunward,overhead,cap); }
    }
    var high: vec2f = vec2f(ray.x+0.27*ray.z,ray.y+0.17*ray.z);
    var low: vec2f = vec2f(ray.z-0.39*ray.x,ray.y-0.083*ray.x);
    var n: f32 = strata(high*vec2f(2.41,13.0)+gust);
    var cloud: f32 = strata(low*vec2f(4.6,70.0)+wind);
    var height: f32 = 0.94*ray.y;
    var ribbon: f32 = exp(-47.0*(height-0.201)*(height-0.201));
    var c: vec3f = mix(paper,ochre,smoothstep(0.017,0.661,height+0.151*(n-0.5)));
    c = mix(c,paper,(0.231+0.59*ribbon)*smoothstep(0.503,0.781,0.46*n+0.54*cloud));
    return mix(mix(c+vec3f(0.113*(n-0.5)),sunward,front),overhead,cap);
}

// The most distant hills meet the water at the horizon. Set their
// silhouettes by bearing so the openings between ridges continue behind us.
fn distantHills(skyColor: vec3f, ray: vec3f, phase: f32, aa: f32) -> vec3f {
    if (ray.y>0.22) { return skyColor; }
    var run: f32 = max(0.001,length(ray.xz));
    var bearing: vec2f = ray.xz/run;
    var elevation: f32 = ray.y/run;
    var opening: f32 = smoothstep(0.90,1.0,-bearing.y);
    var haze: vec3f = vec3f(0.912,0.861,0.739);
    var c: vec3f = skyColor;
    for (var i: i32 = 0; i<2; i++) {
        var k: f32 = f32(i);
        var axis: vec2f = bearing*vec2f(7.3,9.1)+vec2f(18.37*k,-11.51*k);
        var fold: f32 = strata(axis);
        var grit: f32 = strata(axis*4.31);
        var height: f32 = 0.034+0.129*fold+0.043*(grit-0.5)-0.041*k;
        height *= 1.0-0.64*opening;
        var cover: f32 = smoothstep(-aa*1.25,aa*1.25,height-elevation);
        if (cover<=0.0) { continue; }
        var slope: vec2f = vec2f(0.31,0.72)*elevation;
        var crag: f32 = strata(3.3*axis+18.13*slope);
        var vapor: f32 = strata(0.43*axis+vec2f(0.33*sin(phase),elevation*51.7));
        var wash: f32 = smoothstep(0.18,0.83,0.63*crag+0.37*grit);
        var rock: vec3f = mix(vec3f(0.493,0.523,0.457),vec3f(0.919,0.827,0.681),wash);
        var reveal: f32 = smoothstep(-0.026,0.103,elevation+0.061*(vapor-0.5));
        var weight: f32 = (0.21+0.23*k)*(1.0-0.38*uniforms.mist)*(0.14+0.86*reveal);
        c = mix(c,mix(haze,rock,weight),cover);
    }
    return c;
}

// Follow the print across the front of the lake. Beyond the margins
// the birds bank around the back, meeting at equal speed across the loop.
fn flyingCrane(bg: vec3f, eye: vec3f, ray: vec3f, limit: f32, companion: f32, phase: f32, aa: f32) -> vec3f {
    var halfSpan: f32 = 0.5*uniforms.resolution.x*(scaleFactor()/uniforms.resolution.y)+0.28;
    var leg: f32 = craneLeg(companion,halfSpan);
    var start: f32 = min(0.84,1.0-0.18/halfSpan);
    var bank: f32 = max(0.0,(abs(leg)-start)/(1.0-start));
    var heading: f32 = 3.14159265359*sign(leg)*bank*bank*(2.0-bank);
    var x: f32 = leg*halfSpan*(1.0-smoothstep(0.0,1.0,bank));
    var radius: f32 = 7.13+1.16*companion;
    var normal: vec3f = vec3f(sin(heading),0.0,-cos(heading));
    var cosine: f32 = dot(ray,normal);
    if (abs(cosine)<0.00001) { return bg; }
    var offset: vec3f = eye-vec3f(0.0,0.0,5.0);
    var t: f32 = (radius-dot(offset,normal))/cosine;
    if (t<=0.0 || t>=limit) { return bg; }
    var hit: vec3f = offset+ray*t;
    var p: vec2f = vec2f(dot(hit.xz,vec2f(-normal.z,normal.x)),hit.y)*(0.8660254/radius);
    return craneBody(bg,p,x,companion,phase,aa*t/radius);
}

// The inner and outer cylinders bound the width of each range. Divide
// the chord at its closest uniforms.approach so the crossings stay in depth order.
fn ridgeSpan(eye: vec3f, ray: vec3f, radius: f32, side: f32, lake: f32) -> vec2f {
    var offset: vec2f = eye.xz-vec2f(0.0,5.0);
    var nearT: f32 = 0.0;
    var farT: f32 = lake;
    var top: f32 = 0.81*radius;
    if (ray.y>0.000001) { farT = min(farT,(top-eye.y)/ray.y); }
    if (ray.y< -0.000001) { nearT = max(nearT,(top-eye.y)/ray.y); }
    if (eye.y<waterLevel()) {
        if (ray.y<=0.0) { return vec2f(0.0); }
        nearT = max(nearT,(waterLevel()-eye.y)/ray.y);
    }
    if (nearT>=farT) { return vec2f(0.0); }
    var a: f32 = dot(ray.xz,ray.xz);
    var inner: f32 = 0.82*radius;
    var outer: f32 = 1.18*radius;
    if (a<0.00000001) {
        var reach: f32 = length(offset);
        if (side<0.0 || reach<inner || reach>outer) { return vec2f(0.0); }
    } else {
        var along: f32 = dot(offset,ray.xz);
        var crossD: f32 = offset.x*ray.z-offset.y*ray.x;
        var outerD: f32 = a*outer*outer-crossD*crossD;
        if (outerD<=0.0) { return vec2f(0.0); }
        var hi: f32 = sqrt(outerD);
        var lo: f32 = sqrt(max(0.0,a*inner*inner-crossD*crossD));
        var mid: f32 = 0.5*side*(hi+lo)-along;
        var halfLen: f32 = 0.5*(hi-lo);
        nearT = max(nearT,(mid-halfLen)/a);
        farT = min(farT,(mid+halfLen)/a);
    }
    return vec2f(nearT,farT);
}

// Stagger neighbouring valleys. Overlap adjacent strokes where they meet.
fn ridgeArc(hit: vec3f, k: f32) -> vec4f {
    var across: vec2f = hit.xz-vec2f(0.0,5.0);
    var reach: f32 = length(across);
    var unit: vec2f = across/reach;
    var turn: f32 = atan2(unit.x,-unit.y);
    var opening: f32 = 1.0+unit.y;
    turn += opening*(0.082*(3.0-k)+0.093*sin(2.0*turn+1.83*k));
    var interval: f32 = 2.09439510239;
    var arc: f32 = interval*(fract(turn/interval+0.5)-0.5);
    var lift: f32 = opening*(0.037*sin(5.0*turn+3.7*k)+0.041*cos(3.0*turn-1.23*k));
    var overlap: f32 = 0.5*smoothstep(0.88,0.5*interval,abs(arc));
    return vec4f(arc,0.8660254*hit.y/reach,lift,overlap);
}

fn ridgePoint(info: vec4f, adjacent: f32) -> vec2f {
    var arc: f32 = info.x-adjacent*sign(info.x)*2.09439510239;
    var x: f32 = 0.8660254*arc*(1.0+0.34*arc*arc);
    var y: f32 = info.y*(1.0+0.47*arc*arc)-info.z;
    return vec2f(x,y)*mix(1.05,0.92,uniforms.approach)+vec2f(0.0,0.03*(uniforms.altitude-0.5));
}

// The painted crest gives the height along the spine. Both slopes
// fall to the water in a rounded profile across it.
fn ridgeGap(hit: vec3f, radius: f32, k: f32) -> f32 {
    var across: f32 = (length(hit.xz-vec2f(0.0,5.0))-radius)/(0.18*radius);
    var info: vec4f = ridgeArc(hit,k);
    var p: vec2f = ridgePoint(info,0.0);
    var shift: f32 = (uniforms.travel-0.5)*(0.039+0.077*k);
    var gap: f32 = ridgeHeight(p.x+shift,k)-p.y;
    if (info.w>0.0) {
        var q: vec2f = ridgePoint(info,1.0);
        gap = mix(gap,ridgeHeight(q.x+shift,k)-q.y,info.w);
    }
    return gap-across*across;
}

fn ridgeT(eye: vec3f, ray: vec3f, span: vec2f, radius: f32, k: f32) -> f32 {
    var steps: f32 = ceil(4.0+13.0*(span.y-span.x)/radius);
    var best: f32 = -0.08;
    var nearest: f32 = -1.0;
    var stepT: f32 = (span.y-span.x)/steps;
    var previous: f32 = ridgeGap(eye+ray*span.x,radius,k);
    for (var j: i32 = 1; j<=32; j++) {
        if (f32(j)>steps) { break; }
        var t: f32 = span.x+f32(j)*stepT;
        var gap: f32 = ridgeGap(eye+ray*t,radius,k);
        // Only a crossing into the rock is a front face. An eye inside
        // the range clears the current slope before seeing the next one.
        if (previous<0.0 && gap>=0.0) {
            var lo: f32 = t-stepT;
            var hi: f32 = t;
            for (var b: i32 = 0; b<4; b++) {
                var mid: f32 = 0.5*(lo+hi);
                if (ridgeGap(eye+ray*mid,radius,k)>=0.0) { hi = mid; }
                else { lo = mid; }
            }
            return hi;
        }
        if (gap>previous && gap>best && gap<0.0) {
            best = gap;
            nearest = t;
        }
        previous = gap;
    }
    // Allow the pine tips and chipped silhouette to extend above the rock.
    return nearest;
}

fn cliffFace(hit: vec3f, radius: f32, k: f32, phase: f32, aa: f32) -> vec4f {
    var info: vec4f = ridgeArc(hit,k);
    var across: f32 = (length(hit.xz-vec2f(0.0,5.0))-radius)/(0.18*radius);
    var slope: f32 = across*across;
    var gap: f32 = ridgeGap(hit,radius,k);
    var fringe: f32 = slope*(1.0-smoothstep(-0.013,0.0,gap));
    var layer: vec4f = vec4f(0.0);
    for (var s: i32 = 0; s<2; s++) {
        if (s==1 && info.w<=0.0) { break; }
        var pt: vec2f = ridgePoint(info,f32(s));
        var m: vec4f = mountain(pt+vec2f(0.0,fringe),k,phase,aa);
        if (s==0) {
            layer = m;
        } else {
            var cover: f32 = mix(layer.a,m.a,info.w);
            var paint: vec3f = mix(layer.rgb*layer.a,m.rgb*m.a,info.w);
            layer = vec4f(paint/max(cover,0.00001),cover);
        }
    }
    return layer;
}

fn drawWorld(pixel: vec2f) -> vec4f {
    var eye: vec3f = printEye();
    var ray: vec3f = printRay(pixel);
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var aa: f32 = 1.73205081*viewTanHalfFov*scaleFactor()/uniforms.resolution.y;
    var lake: f32 = waterT(eye,ray);
    var result: vec3f = vec3f(0.0);
    var transmission: f32 = 1.0;
    var initialLake: f32 = lake;
    var directLimit: f32 = lake;
    for (var bounce: i32 = 0; bounce<2; bounce++) {
        var c: vec3f = vec3f(0.0);
        var clearPaper: f32 = 1.0;
        var limit: f32 = lake;
        // Traverse each slope in depth order, including the far bank.
        for (var i: i32 = 0; i<8; i++) {
            var k: f32 = f32(i);
            var side: f32 = -1.0;
            if (i>=4) { k = f32(7-i); side = 1.0; }
            var radius: f32 = 67.0+(3.0-k)*(25.0+8.9*(3.0-k));
            var span: vec2f = ridgeSpan(eye,ray,radius,side,lake);
            if (span.y<=span.x) { continue; }
            var t: f32 = ridgeT(eye,ray,span,radius,k);
            if (t<=0.0) { continue; }
            var layer: vec4f = cliffFace(eye+t*ray,radius,k,phase,aa*t/radius);
            c += layer.rgb*(clearPaper*layer.a);
            clearPaper *= 1.0-layer.a;
            if (layer.a>0.5) { limit = min(limit,t); }
            if (clearPaper<=0.0) { break; }
        }
        if (lake>=1e6 && clearPaper>0.0) {
            c += clearPaper*distantHills(worldSky(ray,phase,aa),ray,phase,aa);
            clearPaper = 0.0;
        }
        if (bounce==0) {
            directLimit = limit;
        } else {
            for (var ci: i32 = 0; ci<2; ci++) {
                c = flyingCrane(c,eye,ray,limit,1.0-f32(ci),phase,aa);
            }
        }
        result += transmission*c;
        transmission *= clearPaper;
        if (transmission<=0.0) { break; }
        eye += lake*ray;
        eye.y = waterLevel();
        ray = waterBounce(eye,ray);
        lake = 1e6;
    }
    var directEye: vec3f = printEye();
    var directRay: vec3f = printRay(pixel);
    for (var ci: i32 = 0; ci<2; ci++) {
        result = flyingCrane(result,directEye,directRay,directLimit,1.0-f32(ci),phase,aa);
    }
    var distanceToRock: f32 = 0.0;
    if (directLimit<initialLake) { distanceToRock = min(4096.0,directLimit); }
    return vec4f(result,distanceToRock);
}

fn draw(pixel: vec2f) -> vec4f {
    var weight: f32 = viewWeight();
    var printed: vec4f = vec4f(0.0);
    if (weight<1.0) { printed = drawPrint(pixel); }
    if (weight==0.0) { return printed; }
    var world: vec4f = drawWorld(pixel);
    if (weight==1.0) { return world; }
    return vec4f(mix(printed.rgb,world.rgb,weight),world.a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
