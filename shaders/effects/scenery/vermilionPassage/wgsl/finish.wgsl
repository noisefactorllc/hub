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
@group(0) @binding(1) var printTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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

fn sheet(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*(scaleFactor()/uniforms.resolution.y);
}

fn river() -> f32 {
    return -0.291-0.073*(uniforms.altitude-0.5);
}

fn stroke(d: f32, r: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(r-aa,r+aa,d);
}

fn twig(p: vec2f, a: vec2f, b: vec2f, ra: f32, rb: f32, aa: f32) -> f32 {
    var ax: vec2f = b-a;
    var t: f32 = clamp(dot(p-a,ax)/dot(ax,ax),0.0,1.0);
    return stroke(length(p-a-t*ax),mix(ra,rb,t),aa);
}

// Each broad bough forks into branchlets. A low, uneven crown of needles
// grows at the tips. The lighter marks follow the grain of the bent trunk.
fn trunk(y: f32, seed: f32, phase: f32) -> f32 {
    var bend: f32 = 0.24*sin(35.0*seed);
    var sway: f32 = 0.057*uniforms.breeze*sin(phase*3.0+seed*6.0);
    return bend*y+0.055*sin(y*8.0+seed*7.0)+0.012*sin(y*27.0+seed*5.0)+sway*y*y;
}

fn pad(q: vec2f, span: f32, aa: f32) -> f32 {
    var v: vec2f = q/vec2f(span,span*0.52);
    if (abs(v.x)>1.41 || abs(v.y)>1.32) { return 0.0; }
    var front: f32 = 0.435+0.119*cos(9.0*v.x)+0.071*cos(20.0*v.x+1.4);
    var canopy: f32 = length(vec2f(v.x,v.y-front*0.43));
    var dry: f32 = noise2(v*vec2f(17.0,10.0));
    var fine: f32 = noise2(v*vec2f(53.0,34.0));
    var edge: f32 = canopy+0.241*(dry-0.5)+0.105*(fine-0.5);
    var mass: f32 = min(front+0.49,0.91);
    var clipY: f32 = smoothstep(-0.46,-0.20,v.y+0.37*(fine-0.5));
    return stroke(edge,mass,aa/span)*clipY;
}

fn pine(p: vec2f, seed: f32, phase: f32, aa: f32) -> f32 {
    if (p.y < -0.04 || p.y>1.19 || abs(p.x)>0.86) { return 0.0; }
    var x: f32 = trunk(p.y,seed,phase);
    var width: f32 = 0.037*(1.0-p.y)+0.004;
    var tree: f32 = stroke(abs(p.x-x),width,aa)*stroke(p.y,1.0,aa);
    if (tree>0.0) {
        var bark: f32 = noise2(vec2f((p.x-x)*373.0,p.y*11.0));
        tree *= 1.0-0.22*smoothstep(0.64,0.91,bark);
    }
    for (var i: i32 = 0; i<8; i++) {
        var k: f32 = f32(i);
        var rnd: f32 = hashCell(vec2i(vec2f(k,seed*322.0)));
        var h: f32 = 0.24+0.098*k+0.055*(rnd-0.5);
        if (p.y<h-0.21 || p.y>h+0.27) { continue; }
        var d: f32 = 1.0-4.0*fract(0.5*k);
        if (seed<0.43) { d = -d; }
        var len: f32 = (0.081+0.48*(1.0-h))*(0.74+0.61*rnd);
        var lift: f32 = 0.03+0.069*sin(k*7.5+seed*24.0)+0.027*uniforms.breeze*sin(phase*3.0+11.0*seed+h);
        var q: vec2f = vec2f((p.x-trunk(h,seed,phase))*d,p.y-h);
        // Exclude points beyond the widest needle pad and the twig base.
        if (q.x < -0.104-aa || q.x>len+0.23*len+0.104+aa) { continue; }
        var rootJoint: vec2f = vec2f(0.0);
        var elbow: vec2f = vec2f(0.42*len,lift*0.74+0.026);
        var tip: vec2f = vec2f(len,lift);
        var fork: vec2f = vec2f(len*0.61,lift+0.071);
        var w: f32 = 0.0034+0.026*len;
        var bA = array<vec2f, 3>(rootJoint,elbow,elbow);
        var bB = array<vec2f, 3>(elbow,tip,fork);
        var bR = array<vec2f, 3>(vec2f(w,0.62*w),vec2f(w*0.65,0.002),vec2f(w*0.48,0.0015));
        var pC = array<vec2f, 3>(tip,fork,elbow);
        var pS = array<f32, 3>(0.073+0.16*len,0.04+0.15*len,0.031+0.11*len);
        for (var bi: i32 = 0; bi<3; bi++) {
            tree = max(tree,twig(q,bA[bi],bB[bi],bR[bi].x,bR[bi].y,aa));
            tree = max(tree,pad(q-pC[bi],pS[bi],aa));
        }
    }
    var crown: vec2f = vec2f(trunk(1.0,seed,phase),1.0);
    tree = max(tree,pad(p-crown,0.121,aa));
    return tree;
}
// Layered planes of warm granite. A single broken outline encloses
// the lighter top facet, iron seams and dark contact wash.
fn boulder(paper: vec3f, p: vec2f, pos: vec2f, scale: vec2f, seed: f32, aa: f32) -> vec3f {
    var q: vec2f = (p-pos)/scale;
    if (abs(q.x)>1.331 || abs(q.y)>1.331) { return paper; }
    var v: vec2f = q;
    v.x += (0.211-0.431*seed)*q.y;
    var f: f32 = strata(v*3.13+vec2f(13.7*seed));
    var n: f32 = noise2(v*17.71);
    var h: f32 = max(abs(v.x)*0.931+0.149*abs(v.y),abs(v.y)+0.171*abs(v.x));
    var d: f32 = max(h,0.771*abs(v.x-0.119)+0.73*abs(v.y));
    d += 0.231*(f-0.47)+0.037*(n-0.51)-0.947;
    var px: f32 = aa/scale.y;
    var crack: f32 = abs(v.x+0.317*v.y+0.379*seed+0.317*f-0.31);
    var ridge: f32 = q.y+0.217*q.x-0.119+0.541*(f-0.49);
    var stone: vec3f = mix(vec3f(0.229,0.237,0.199),vec3f(0.763,0.671,0.547),smoothstep(-0.611,0.371,ridge));
    stone *= 0.711+0.417*f+0.177*n;
    stone = mix(stone,vec3f(0.231,0.307,0.133),smoothstep(0.73,1.11,n+0.71*ridge)*0.81);
    var shadow: f32 = stroke(crack,0.011,px)*smoothstep(-0.27,0.19,ridge);
    var joinLine: f32 = stroke(abs(ridge),0.023,px)*smoothstep(0.17,0.61,f);
    stone *= (1.0-0.591*shadow)*(1.0-0.311*joinLine);
    var c: vec3f = mix(paper,vec3f(0.147,0.131,0.103),stroke(d,0.037,px));
    c = mix(c,stone,stroke(d,-0.031,px));
    return c;
}
fn blades(paper: vec3f, p: vec2f, seed: f32, phase: f32, px: f32) -> vec3f {
    if (abs(p.x)>0.047 || p.y<0.0 || p.y>0.069) { return paper; }
    var lean: f32 = 0.157*uniforms.breeze*sin(phase*3.0+seed);
    var mass: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        var id: f32 = f32(i);
        var a: f32 = (id-4.0)/4.0;
        var rand: f32 = hashCell(vec2i(vec2f(id,seed)));
        var lengthY: f32 = 0.017+0.037*(1.0-a*a)*(0.57+0.431*rand);
        var v: f32 = p.y/lengthY;
        if (v>=1.0) { continue; }
        var x: f32 = 0.043*lean*v*v+0.041*a*v*(0.411+0.41*v);
        var blade: f32 = stroke(abs(p.x-x),0.00161*(1.0-v),px);
        mass = max(mass,blade*(0.43+0.57*rand));
    }
    return mix(paper,vec3f(0.117,0.181,0.063),mass);
}
// Broken fans of needles. Measure distance to a radial stroke in paper
// units so the tips thin to a hairline even when the page is reduced.
fn tassel(p: vec2f, span: f32, seed: f32, aa: f32) -> f32 {
    var v: vec2f = p/vec2f(span,span*0.817);
    var r: f32 = length(v);
    if (r>1.24 || v.y< -0.27) { return 0.0; }
    var phi: f32 = atan2(v.x,v.y+0.00001);
    var count: f32 = 8.07+4.37*seed;
    var sweep: f32 = count*phi+seed*3.17+0.31*r*r;
    var n: f32 = floor(sweep+0.5);
    var s: f32 = hashCell(vec2i(vec2f(n,seed*311.0)));
    var theta: f32 = abs(sweep-n+0.179*(s-0.5));
    var fall: f32 = 1.0-0.3*pow(min(abs(phi)*0.63,1.0),2.0);
    var d: f32 = theta*r/count;
    var px: f32 = aa/span;
    var endR: f32 = (0.53+0.681*s)*fall;
    var tip: f32 = stroke(r,endR,px);
    var blade: f32 = stroke(d,0.041-0.028*r,px);
    var base: f32 = stroke(r,0.217+0.113*s,px);
    return max(0.59*base,blade*tip)*smoothstep(-0.22,-0.041,v.y);
}

// A low bough with a broken elbow. Short shoots grow on alternating sides.
fn sprays(p: vec2f, a: vec2f, b: vec2f, len: f32, seed: f32, aa: f32) -> vec2f {
    var delta: vec2f = b-a;
    if (abs(p.x-a.x)>abs(delta.x)+3.11*len || abs(p.y-a.y)>abs(delta.y)+2.37*len) { return vec2f(0.0); }
    var dir: f32 = 1.0;
    var olive: f32 = 0.0;
    if (delta.x<0.0) { dir = -1.0; }
    var mid: vec2f = 0.5*(a+b)+vec2f(0.0,0.039*(seed-0.38));
    var marks: f32 = max(twig(p,a,mid,0.009,0.006,aa),twig(p,mid,b,0.006,0.0023,aa));
    var side: vec2f = mid+vec2f(dir*0.079,-0.027);
    marks = max(marks,twig(p,mid,side,0.0043,0.001,aa));
    for (var i: i32 = 0; i<5; i++) {
        var k: f32 = f32(i);
        var f: f32 = hashCell(vec2i(vec2f(k,seed*227.0)));
        var stem: vec2f = mix(mid,b,0.25*k);
        var bud: vec2f = stem+vec2f(dir*len*(0.61*k-0.94),len*(0.387+0.431*f-0.141*(k-2.0)*(k-2.0)));
        if (abs(p.x-bud.x)>len*1.61 || abs(p.y-bud.y)>len*1.21) { continue; }
        marks = max(marks,twig(p,stem,bud,0.0047,0.0019,aa));
        var leaf: vec2f = p-bud;
        leaf.x -= leaf.y*(0.311*dir*(k-2.0)+0.51*(f-0.5));
        olive = max(olive,tassel(leaf-vec2f(len*(f-0.47),0.09*len),len*1.063,seed,aa));
        marks = max(marks,tassel(leaf,len*(0.701+0.337*f),f,aa));
    }
    return vec2f(marks,olive);
}

// Blend the tapered limbs before shading. A single grain field can now
// follow the bends of the trunk without an ink ring at every joint.
fn graft(hit: vec3f, p: vec2f, a: vec2f, b: vec2f, ra: f32, rb: f32) -> vec3f {
    var ax: vec2f = b-a;
    var t: f32 = clamp(dot(p-a,ax)/dot(ax,ax),0.0,1.0);
    var v: vec2f = p-a-t*ax;
    var w: f32 = mix(ra,rb,t);
    var d: f32 = length(v)-w;
    if (d>hit.x+0.016) { return hit; }
    var u: f32 = dot(v,vec2f(ax.y,-ax.x))/length(ax);
    var blend: f32 = clamp(0.5+31.25*(hit.x-d),0.0,1.0);
    var cp: vec3f = mix(hit,vec3f(d,u,w),blend);
    cp.x -= 0.016*blend*(1.0-blend);
    return cp;
}

fn bark(bg: vec3f, hit: vec3f, p: vec2f, aa: f32) -> vec3f {
    if (hit.x>0.027+aa) { return bg; }
    var u: f32 = hit.y;
    var knot: f32 = noise2(vec2f(117.0*u,13.77*p.y));
    var grainLine: f32 = noise2(vec2f(298.0*u+1.47*knot,39.31*p.y));
    var sd: f32 = hit.x+(knot-0.5)*0.014+0.004*(grainLine-0.5);
    var heart: vec3f = mix(vec3f(0.161,0.116,0.073),vec3f(0.691,0.561,0.397),0.36*grainLine+0.33*knot+0.219*u/hit.z);
    heart *= 1.0-0.59*smoothstep(0.61,0.87,grainLine);
    var hole: f32 = min(length((p-vec2f(0.048,0.119))*vec2f(1.0,0.51)),length((p-vec2f(0.173,0.384))*vec2f(1.0,0.47)));
    heart *= 1.0-0.81*stroke(hole+0.011*(grainLine-0.5),0.011,aa);
    var c: vec3f = mix(bg,vec3f(0.067,0.057,0.049),stroke(sd,0.004,aa));
    return mix(c,heart,stroke(sd,-0.003,aa));
}

// Rooted paper-space silhouette. Bow the whole skeleton in the wind
// before measuring the bark, fine twigs and combs of living needles.
fn blackPine(bg: vec3f, paper: vec2f, phase: f32, aa: f32) -> vec4f {
    var p: vec2f = paper;
    p.x -= p.y*p.y*uniforms.breeze*(0.029*sin(phase*3.0)+0.009*sin(phase*5.0+3.0*p.y));
    var grainTree: f32 = noise2(p*vec2f(39.0,57.0));
    p += vec2f(0.011*(grainTree-0.47),0.007*(noise2(p*71.0)-0.5));
    var c: vec3f = bg;
    if (p.y<0.19) {
        var bpP = array<vec2f, 3>(vec2f(-0.119,-0.082),vec2f(0.166,-0.057),vec2f(0.329,-0.109));
        var bpS = array<vec2f, 3>(vec2f(0.18,0.151),vec2f(0.227,0.137),vec2f(0.231,0.081));
        var bpK = array<f32, 3>(0.73,0.37,0.91);
        for (var bi: i32 = 0; bi<3; bi++) {
            c = boulder(c,p,bpP[bi],bpS[bi],bpK[bi],aa);
        }
        var blP = array<vec2f, 2>(vec2f(0.404,-0.067),vec2f(-0.081,0.019));
        var blK = array<vec2f, 2>(vec2f(0.291,133.0),vec2f(0.36,37.0));
        for (var bi: i32 = 0; bi<2; bi++) {
            c = blades(c,(p-blP[bi])*blK[bi].x,blK[bi].y,phase,aa*blK[bi].x);
        }
    }
    var fan: vec2f = vec2f(0.0);
    var spAB = array<vec4f, 11>(
        vec4f(0.397,0.324,0.647,0.307), vec4f(0.431,0.287,0.623,0.176),
        vec4f(0.637,0.181,0.893,0.079), vec4f(0.188,0.411,-0.127,0.399),
        vec4f(0.247,0.51,0.461,0.477), vec4f(0.371,0.587,0.62,0.579),
        vec4f(0.611,0.581,0.77,0.529), vec4f(0.331,0.72,0.042,0.603),
        vec4f(0.389,0.771,0.57,0.739), vec4f(0.382,0.775,0.219,0.736),
        vec4f(0.341,0.807,0.416,0.848)
    );
    var spP = array<vec2f, 11>(
        vec2f(0.078,0.41), vec2f(0.059,0.17), vec2f(0.087,0.89), vec2f(0.098,0.93),
        vec2f(0.051,0.47), vec2f(0.104,0.78), vec2f(0.067,0.29), vec2f(0.087,0.53),
        vec2f(0.081,0.31), vec2f(0.083,0.14), vec2f(0.086,0.71)
    );
    for (var i: i32 = 0; i<11; i++) {
        if ((i<4 && p.y<0.57) || (i>=4 && p.y>0.291)) {
            fan = max(fan,sprays(p,spAB[i].xy,spAB[i].zw,spP[i].x,spP[i].y,aa));
        }
    }
    c = mix(c,vec3f(0.307,0.361,0.191),fan.y*0.813);
    c = mix(c,mix(vec3f(0.037,0.052,0.043),vec3f(0.161,0.193,0.13),grainTree),fan.x);
    if (p.x<0.737) {
        var joint: vec3f = vec3f(1.0,0.0,0.01);
        var grAB = array<vec4f, 15>(
            vec4f(0.186,0.299,0.32,0.363), vec4f(0.32,0.363,0.42,0.294),
            vec4f(0.42,0.294,0.613,0.186), vec4f(0.308,0.611,0.475,0.573),
            vec4f(0.226,0.477,0.076,0.439), vec4f(-0.149,-0.13,0.012,0.077),
            vec4f(0.247,-0.129,0.037,0.034), vec4f(0.016,-0.013,0.06,0.137),
            vec4f(0.06,0.137,0.188,0.25), vec4f(0.188,0.25,0.178,0.417),
            vec4f(0.178,0.417,0.251,0.532), vec4f(0.251,0.532,0.336,0.574),
            vec4f(0.336,0.574,0.292,0.698), vec4f(0.292,0.698,0.397,0.738),
            vec4f(0.397,0.738,0.348,0.832)
        );
        var grR = array<vec2f, 15>(
            vec2f(0.024,0.014), vec2f(0.014,0.008), vec2f(0.008,0.003),
            vec2f(0.021,0.007), vec2f(0.013,0.005), vec2f(0.012,0.041),
            vec2f(0.011,0.049), vec2f(0.061,0.042), vec2f(0.042,0.029),
            vec2f(0.029,0.031), vec2f(0.031,0.021), vec2f(0.021,0.022),
            vec2f(0.022,0.017), vec2f(0.017,0.013), vec2f(0.013,0.007)
        );
        for (var i: i32 = 0; i<15; i++) {
            joint = graft(joint,p,grAB[i].xy,grAB[i].zw,grR[i].x,grR[i].y);
        }
        c = bark(c,joint,p,aa);
    }
    return vec4f(c,max(max(fan.x,fan.y),smoothstep(0.037,0.23,length(c-bg))));
}
// A pair of koi circles below the print's surface. Bend the spine with a
// travelling wave, then cut the fins, scales and forked tail in that frame.
fn carp(bg: vec3f, p: vec2f, phase: f32, k: f32, aa: f32, wave: f32) -> vec3f {
    var orbit: f32 = phase+0.971+0.829*k;
    var rangeX: f32 = (0.377+0.051*k)*min(1.0,0.657*uniforms.resolution.x*aa);
    var pond: vec2f = vec2f(rangeX*cos(orbit)+0.113-0.111*(uniforms.travel-0.5),
                     0.097+0.047*sin(orbit)-0.011*k);
    var v: vec2f = p-pond;
    if (abs(v.x)>0.27 || abs(v.y)>0.134) { return bg; }
    var swimDir: vec2f = normalize(vec2f(-rangeX*sin(orbit),0.147*cos(orbit)));
    v.y *= 2.11;
    var size: f32 = 0.111-0.027*k;
    var px: f32 = aa/size;
    var depth: f32 = 0.5+0.5*cos(phase*2.0+k*3.41);
    var shine: f32 = 0.47+0.51*depth;
    var q: vec2f = vec2f(dot(v,swimDir),dot(v,vec2f(-swimDir.y,swimDir.x)))/size;
    var wake: vec2f = q-vec2f(0.65,0.0);
    var cycle: f32 = fract(phase*0.63661977237+0.27*k+0.29);
    var crest: f32 = length(wake+vec2f(0.74*cycle,0.0))+0.105*wave;
    var arcs: f32 = stroke(abs(crest-0.22-cycle),0.017,px*2.0);
    arcs += 0.6*stroke(abs(crest-0.37-cycle),0.019,px*2.0);
    arcs *= 4.0*cycle*(1.0-cycle)*smoothstep(-0.9,0.68,wake.x);
    var edge: f32 = stroke(abs(crest-0.183-cycle),0.025,px*1.76)*cycle*(1.0-cycle)*3.6;
    var c: vec3f = mix(bg,vec3f(0.101,0.247,0.241),0.49*shine*edge);
    c = mix(c,vec3f(1.0,0.948,0.759),shine*0.91*arcs);
    if (abs(q.x)>1.40 || abs(q.y)>1.12) { return c; }
    var beat: f32 = phase*(8.0+k)+3.1*k;
    var tail: f32 = smoothstep(-0.21,1.28,-q.x);
    q.y += (0.045+0.31*tail)*sin(beat+3.1*q.x)+0.065*wave;
    var x: f32 = q.x;
    var y: f32 = abs(q.y);
    var spine: f32 = max(x,0.76*x);
    var body: f32 = length(vec2f((spine-0.075)*0.388,q.y))-0.245-0.114*x;
    var root: f32 = length(vec2f(0.35*(x+0.49),q.y))-0.067;
    body = min(body,root);
    var split: f32 = clamp((-x-0.42)*1.27,0.0,1.0);
    var fork: f32 = abs(y-0.294*split*split)-0.044-0.084*sin(split*3.14159265);
    fork = max(fork,max(x+0.38,-x-1.19));
    var fin: f32 = length(vec2f((x-0.22+0.81*y)*1.19,(y-0.243)*0.67))-0.136;
    var silhouette: f32 = min(body,min(fork,fin));
    var inkBlue: vec3f = vec3f(0.044,0.136,0.155);
    var rice: vec3f = vec3f(1.0,0.934,0.745);
    var opacity: f32 = (0.77+0.207*depth)*stroke(abs(wave),0.41,0.26);
    c = mix(c,inkBlue,stroke(silhouette,0.037,px*1.7)*opacity);
    var rays: f32 = 0.72+0.27*cos(46.0*(0.6*x-y));
    c = mix(c,rice,stroke(min(fork,fin),0.0,px*1.54)*opacity*rays);
    var dye: f32 = noise2(vec2f(x*5.7+6.0*k,8.0*q.y));
    var inkPatch: f32 = max(dye,1.0-2.5*length(q-vec2f(0.57,0.0)));
    var red: vec3f = vec3f(0.974,0.172+0.086*k,0.042);
    var pigment: vec3f = mix(rice,red,smoothstep(0.50,0.60,inkPatch));
    pigment = mix(pigment,inkBlue,smoothstep(0.76,0.82,dye)*stroke(x,0.32,px));
    pigment *= 0.65+0.35*smoothstep(-0.18,0.04,q.y);
    // Broken crescent scale impressions follow the curve of the back.
    var scales: f32 = abs(fract(x*8.7+0.5*floor(q.y*12.0))-0.5);
    var arc: f32 = fract(12.0*q.y)+0.92*scales*scales;
    pigment = mix(pigment,rice,0.29*stroke(abs(arc-0.72),0.06,px*9.0)*stroke(x,0.36,px));
    var gill: f32 = abs(x-0.402-1.31*q.y*q.y);
    pigment = mix(pigment,inkBlue,0.42*stroke(gill,0.012,px)*smoothstep(0.026,0.13,y));
    var eye: f32 = length(vec2f(x-0.61,y-0.15));
    pigment = mix(pigment,inkBlue,stroke(eye,0.037,px*1.02));
    return mix(c,pigment,stroke(body,0.0,px*1.31)*opacity);
}

// A single cut of the gouge tapers from a rounded heel to a sharp point.
// Mirror the side lobes to make a maple fan, leaving the veins unprinted.
fn lobe(p: vec2f, axis: vec2f, span: f32) -> f32 {
    var t: f32 = dot(p,axis)/span;
    var across: f32 = abs(dot(p,vec2f(axis.y,-axis.x)));
    var w: f32 = 0.24*min(0.50+2.0*t,1.0-t);
    w *= 0.90+0.10*sin(53.0*t);
    return max(across-w*span,-0.064-t);
}

fn mapleLeaf(bg: vec3f, q: vec2f, lengthScale: f32, angle: f32, hue: f32, windPhase: f32, aa: f32) -> vec3f {
    if (dot(q,q)>1.16*lengthScale*lengthScale) { return bg; }
    var turn: f32 = angle+0.18*uniforms.breeze*sin(windPhase+13.0*hue);
    var axis: vec2f = vec2f(sin(turn),cos(turn));
    var v: vec2f = vec2f(dot(q,vec2f(axis.y,-axis.x)),dot(q,axis))/lengthScale;
    v.x += 0.081*v.y*v.y*sin(2.0*windPhase+4.0*hue);
    v.x = abs(v.x)*(1.0+0.41*abs(sin(windPhase+5.0*hue)));
    var lb = array<vec3f, 4>(
        vec3f(0.0,1.0,1.0), vec3f(0.565,0.825,0.86),
        vec3f(0.924,0.382,0.70), vec3f(0.969,-0.247,0.42)
    );
    var d: f32 = 1e6;
    for (var i: i32 = 0; i<4; i++) {
        d = min(d,lobe(v,lb[i].xy,lb[i].z));
    }
    var px: f32 = 0.81*aa/lengthScale;
    var vein: f32 = min(v.x,min(abs(0.825*v.x-0.565*v.y),abs(0.382*v.x-0.924*v.y)));
    var pigment: vec3f = mix(vec3f(0.559,0.123,0.071),vec3f(0.899,0.413,0.131),hue);
    pigment *= 0.82+0.22*v.y+0.13*v.x;
    pigment += vec3f(0.21,0.155,0.01)*stroke(vein,0.013,px)*stroke(v.y,0.65,0.16);
    var c: vec3f = mix(bg,vec3f(0.351,0.112,0.059),stroke(d,0.014,px));
    return mix(c,pigment,stroke(d,-0.004,px));
}

// Shear each moving lattice into the current and displace the petal
// independently. The lattice wraps by a whole hash period at the seam.
fn leaves(bg: vec3f, paperPoint: vec2f, phase: f32, brushWidth: f32, mask: f32, nearMask: f32, eye: vec3f, direction: vec3f, maxT: f32) -> vec3f {
    var c: vec3f = bg;
    if (uniforms.petals<=0.0) { return c; }
    for (var i: i32 = 0;i<6;i++) {
        var k: f32 = f32(i);
        var z: f32 = k/5.0;
        var pitch: f32 = 0.083+0.268*z*z;
        var p: vec2f = paperPoint;
        var aa: f32 = brushWidth;
        var density: f32 = 1.0;
        if (maxT>0.0) {
            // Tilt successive curtains of falling petals into the wind.
            // An edge-on curtain thins before its projection collapses.
            var angle: f32 = 2.39996323*k;
            var axisX: vec3f = vec3f(cos(angle),0.0,sin(angle));
            var normal: vec3f = normalize(vec3f(-axisX.z,0.25*cos(3.0*k),axisX.x));
            var slope: f32 = dot(normal,direction);
            if (abs(slope)<0.055) { continue; }
            var spacing: f32 = 3.0+0.75*k;
            var d: f32 = dot(eye-vec3f(0.0,0.0,2.5),normal)/spacing;
            var delta: f32 = floor(d)-d;
            if (slope>0.0) { delta += 1.0; }
            var t: f32 = spacing*delta/slope;
            if (t>=maxT || t<0.075 || t>20.0) { continue; }
            var hit: vec3f = eye+t*direction;
            var unit: f32 = 6.1-3.5*z;
            p = vec2f(dot(hit,axisX),hit.y)/unit;
            aa = min(0.015,brushWidth*1.15470054*t/unit);
            density = smoothstep(0.055,0.36,abs(slope))*smoothstep(0.075,0.6,t);
            density *= 1.0-smoothstep(9.0,20.0,t);
        }
        var q: vec2f = (p+vec2f((uniforms.travel-0.5)*(0.66+1.14*z),0.13*uniforms.altitude))/pitch;
        var cycle: f32 = phase*0.15915494309;
        q += vec2f(-7.0,5.0)*cycle;
        // Keep the current's shear bounded even on the nearest plane.
        var stream: vec2f = vec2f(0.61*sin(p.y*5.0+phase+k),0.56*cos(p.x*6.0-2.0*phase+k));
        q += stream*(0.71/(1.0+2.3*pitch));
        var cell: vec2f = floor(q);
        var id: vec2f = cell-vec2f(7.0,5.0)*floor(cell/vec2f(7.0,5.0))+vec2f(19.0*k);
        var seed: f32 = hashCell(vec2i(id));
        if (seed>uniforms.petals*0.73) { continue; }
        var a: f32 = hashCell(vec2i(id+vec2f(59.0,12.0)));
        var b: f32 = hashCell(vec2i(id+vec2f(87.0,31.0)));
        var twirl: f32 = phase*(3.0+floor(4.0*a))+23.0*b;
        var r: vec2f = (fract(q)-vec2f(0.5)-0.58*(vec2f(a,b)-vec2f(0.5))-0.059*vec2f(cos(twirl),sin(twirl)))*pitch;
        var size: f32 = pitch*(0.017+0.043*b);
        var blur: f32 = 0.53*abs(uniforms.focus-z)*size;
        if (length(r)>1.4*(size+blur+aa)) { continue; }
        var axis: vec2f = vec2f(cos(twirl),sin(twirl));
        var uv: vec2f = vec2f(dot(r,axis),dot(r,vec2f(-axis.y,axis.x)))/size;
        uv.y += 0.19*(uv.x*uv.x-0.31)*sin(3.0*phase+a*16.0);
        var d: f32 = length(vec2f(uv.x,uv.y*(1.74+1.09*abs(sin(phase*5.0+31.0*a)))))-0.8+0.24*uv.x;
        // A paired cleft at the outer tip of each plum petal.
        d += 0.21*stroke(abs(uv.y),0.089,0.073)*smoothstep(0.24,0.56,uv.x);
        var coverage: f32 = stroke(d*size,0.0,aa+blur)*smoothstep(seed,seed+0.07,uniforms.petals*0.73);
        coverage *= size*size/(size*size+blur*blur+0.18*aa*aa);
        if (k<2.0) { coverage *= 1.0-mask; }
        if (k<4.0) { coverage *= 1.0-nearMask; }
        var tint: vec3f = mix(vec3f(0.67,0.047,0.024),vec3f(1.0,0.492,0.065),a);
        var vein: f32 = stroke(abs(uv.y),0.022,aa/size);
        tint = mix(tint,vec3f(0.992,0.602,0.125),0.58*vein*z);
        tint = mix(tint,vec3f(0.933,0.681,0.457),0.681*b);
        if (k>2.0 && a<0.411) {
            var leaf: vec3f = mapleLeaf(c,r,1.131*size,twirl,a,phase*3.0,aa+blur);
            var weight: f32 = 0.681*smoothstep(seed,seed+0.07,uniforms.petals*0.73);
            if (k<4.0) { weight *= 1.0-nearMask; }
            c = mix(c,leaf,weight*density);
        } else {
            c = mix(c,tint,coverage*(0.41+0.31*z)*density);
        }
    }
    return c;
}

// Axillary shoots follow the curvature of the longer branch.
// Paired palmate leaves open under it at different stages of autumn.
fn mapleShoot(bg: vec3f, p: vec2f, a: vec2f, b: vec2f, seed: f32, phase: f32, aa: f32) -> vec3f {
    if (abs(p.x-a.x)>abs(b.x-a.x)+0.117 || abs(p.y-a.y)>abs(b.y-a.y)+0.113) { return bg; }
    var m: vec2f = mix(a,b,0.511)+vec2f(-0.011,0.061*(seed-0.53));
    var limb: f32 = max(twig(p,a,m,0.0037,0.0021,aa),twig(p,m,b,0.0021,0.0007,aa));
    var c: vec3f = mix(bg,vec3f(0.211,0.129,0.087),limb);
    for (var j: i32 = 0; j<6; j++) {
        var k: f32 = f32(j);
        var r: f32 = hashCell(vec2i(vec2f(k,seed*323.0)));
        var hue: f32 = hashCell(vec2i(vec2f(171.0*seed,k)));
        var stem: vec2f = mix(a,m,k*0.381);
        if (j>2) { stem = mix(m,b,(k-2.0)/3.0); }
        var s: f32 = 1.0-4.0*fract(k*0.5);
        var angle: f32 = s*(0.417+1.013*r)+0.617*(hue-0.5);
        var bud: vec2f = stem+vec2f(sin(angle),cos(angle))*(0.023+0.027*hue);
        c = mix(c,vec3f(0.331,0.167,0.069),twig(p,stem,bud,0.0013,0.0007,aa));
        var len: f32 = 0.031+0.028*r;
        var leaf: vec3f = mapleLeaf(c,p-bud,len,0.74*angle+0.671*sin(k+phase+seed*11.0),hue,phase+seed,aa);
        c = mix(c,leaf,0.57+0.341*seed);
    }
    return c;
}
fn maple(bg: vec3f, p: vec2f, phase: f32, aa: f32) -> vec3f {
    // Lift the bough as each crane re-enters from the left.
    var halfSpan: f32 = 0.5*uniforms.resolution.x*aa+0.28;
    var clearWing: f32 = 0.0;
    for (var j: i32 = 0; j<2; j++) {
        var companion: f32 = f32(j);
        var cycle: f32 = fract(uniforms.time);
        var passT: f32 = fract(cycle+0.5+(0.132-0.239*companion)/(2.0*halfSpan));
        var margin: f32 = 2.0*passT*halfSpan-0.597;
        clearWing = max(clearWing,1.0-smoothstep(0.237,0.591,abs(margin)));
    }
    var sweep: f32 = 0.127*(uniforms.travel-0.035)+0.094*(uniforms.approach-0.56);
    var weight: f32 = 1.0-smoothstep(1.09,1.411,scaleFactor());
    var lift: f32 = weight*(0.291*clearWing+0.119*max(0.0,1.47-uniforms.resolution.x*aa));
    sweep += weight*0.457*clearWing;
    var q: vec2f = vec2f(p.x+0.5*uniforms.resolution.x*aa+sweep,0.5*uniforms.resolution.y*aa-p.y+lift);
    q = q/(0.83+0.37*uniforms.approach);
    if (q.x>0.817 || q.y>0.433) { return bg; }
    q.y += 0.082*(uniforms.altitude-0.5)+0.019*sweep;
    // The bend travels out along the woody arm before the leaf tips flutter.
    var gust: f32 = 3.0*phase;
    q.y += 0.11*uniforms.breeze*q.x*q.x*sin(gust-6.0*q.x);
    var px: f32 = aa/(0.83+0.37*uniforms.approach);
    var a: vec2f = vec2f(-0.27,-0.043);
    var b: vec2f = vec2f(0.051,0.057);
    var c: vec2f = vec2f(0.112,0.046);
    var d: vec2f = vec2f(0.236,0.088);
    var e: vec2f = vec2f(0.336,0.067);
    var f: vec2f = vec2f(0.422,0.103);
    var g: vec2f = vec2f(0.117,0.120);
    var h: vec2f = vec2f(0.226,0.143);
    var j: vec2f = vec2f(0.295,0.032);
    var m: vec2f = vec2f(0.18,0.015);
    var twA = array<vec2f, 9>(a,b,c,d,e,b,d,e,c);
    var twB = array<vec2f, 9>(b,c,d,e,f,g,h,j,m);
    var twR = array<vec2f, 9>(
        vec2f(0.024,0.008), vec2f(0.009,0.0068), vec2f(0.007,0.0037),
        vec2f(0.0046,0.0022), vec2f(0.0024,0.00054), vec2f(0.0039,0.00061),
        vec2f(0.0029,0.00074), vec2f(0.0019,0.0006), vec2f(0.003,0.0006)
    );
    var limb: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        limb = max(limb,twig(q,twA[i],twB[i],twR[i].x,twR[i].y,px));
    }
    var shA = array<vec2f, 10>(b,d,c,b,j,b,e,f,h,g);
    var shB = array<vec2f, 10>(
        vec2f(0.268,0.011), vec2f(0.443,0.071), vec2f(0.351,0.017), vec2f(-0.013,0.204),
        vec2f(0.571,0.013), vec2f(0.159,0.169), vec2f(0.619,0.117), vec2f(0.471,0.261),
        vec2f(0.417,0.211), vec2f(0.073,0.209)
    );
    var shS = array<f32, 10>(0.41,0.71,0.13,0.34,0.31,0.61,0.52,0.67,0.79,0.69);
    var under: vec3f = bg;
    for (var i: i32 = 0; i<10; i++) {
        under = mapleShoot(under,q,shA[i],shB[i],shS[i],gust,px);
    }
    var outCol: vec3f = mix(under,vec3f(0.112,0.069,0.054),limb);
    var lfP = array<vec2f, 9>(c,g,g,h,j,m,e,e,f);
    var lfD = array<vec3f, 9>(
        vec3f(0.049,-0.18,0.53), vec3f(0.066,-0.42,0.18), vec3f(0.049,0.89,0.65),
        vec3f(0.057,0.36,0.36), vec3f(0.038,-1.32,0.57), vec3f(0.054,1.18,0.25),
        vec3f(0.057,-0.34,0.067), vec3f(0.046,0.99,0.81), vec3f(0.044,0.59,0.29)
    );
    for (var i: i32 = 0; i<9; i++) {
        outCol = mapleLeaf(outCol,q-lfP[i],lfD[i].x,lfD[i].y,lfD[i].z,gust,px);
    }
    return outCol;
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

// A reflected point on the gate plane has to be looked up through the
// same camera that painted the gate in the preceding pass.
fn mirrorPoint(q: vec2f, aa: f32) -> vec2f {
    if (viewWeight()==0.0) { return q/aa+0.5*uniforms.resolution; }
    var cameraPoint: vec4f = viewMatrix*vec4f(q*5.77350269,0.0,1.0);
    return 0.5*uniforms.resolution+cameraPoint.xy*(0.5*uniforms.resolution.y/(viewTanHalfFov*scaleFactor()*max(0.001,-cameraPoint.z)));
}

fn drawPrint(pixel: vec2f) -> vec4f {
    var p: vec2f = printPoint(pixel,0.0);
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var aa: f32 = scaleFactor()/uniforms.resolution.y;
    var depth: f32 = river()-p.y;
    var printed: vec4f = textureLoad(printTex,vec2i(pixel),0);
    var c: vec3f = printed.rgb;
    var nearMask: f32 = 0.0;

    if (depth>0.0) {
        var flow: vec2f = vec2f(0.52*sin(phase),0.88*cos(phase));
        var ripples: f32 = noise2(p*vec2f(19.0,313.0)+flow);
        var turbulence: f32 = strata(p*vec2f(8.1,102.0)+flow);
        var waves: f32 = (ripples-0.5)*0.62+(turbulence-0.5)*0.96;
        var q: vec2f = p+vec2f(0.029*waves,depth*(2.12+0.66*waves)+0.004*waves);
        var hi: vec2i = vec2i(textureDimensions(printTex,0))-vec2i(1);
        var uv: vec2i = vec2i(clamp(mirrorPoint(q,aa),vec2f(0.0),vec2f(hi)));
        var mirrored: vec3f = textureLoad(printTex,uv,0).rgb;
        c = mix(mirrored,vec3f(0.493,0.537,0.461),0.239+0.417*smoothstep(0.017,0.281,depth));
        c = mix(c,vec3f(0.931,0.819,0.597),0.217+0.281*exp(-41.0*q.x*q.x));
        c += vec3f(waves*0.179);
        var u: f32 = q.x/(0.887+0.221*uniforms.approach)+((uniforms.travel-0.5)*0.349+0.007)/scaleFactor();
        var wet: f32 = smoothstep(0.147,0.217,abs(u))*(1.0-smoothstep(0.311,0.427,abs(u)));
        var line: f32 = 0.004+0.017*turbulence+0.004*waves;
        c *= 1.0-0.47*wet*stroke(depth,line,aa);
        c = mix(c,vec3f(0.923,0.847,0.639),wet*stroke(abs(depth-line),0.0013,aa));
        c = boulder(c,vec2f(u,0.013-depth),vec2f(-0.317,0.0),vec2f(0.041,0.017),0.75,aa);
        c = boulder(c,vec2f(u,0.013-depth),vec2f(0.451,0.007),vec2f(0.031,0.011),0.31,aa);
        var warmPath: f32 = exp(-43.0*u*u-4.23*depth)*smoothstep(0.29,0.691,turbulence+0.61*waves);
        c = mix(c,vec3f(1.0,0.899,0.651),0.73*warmPath);
        if (depth>0.0 && depth<0.223) {
            var pond: vec2f = vec2f(p.x,depth);
            for (var ci: i32 = 0; ci<2; ci++) {
                c = carp(c,pond,phase,1.0-f32(ci),aa,waves);
            }
        }
        // Broken strokes of gold follow the lantern reflections downstream.
        var dock: f32 = q.x/(0.887+0.221*uniforms.approach)+((uniforms.travel-0.5)*0.349+0.007)/scaleFactor();
        var dx: f32 = abs(dock)-0.229+0.035*waves;
        var flare: f32 = exp(-1040.0*dx*dx-7.0*abs(depth-0.13));
        var cuts: f32 = smoothstep(0.18,0.5,abs(waves)+0.18*turbulence);
        c += vec3f(0.79,0.372,0.086)*flare*cuts;
        c = mix(c,vec3f(1.0,0.921,0.692),smoothstep(0.42,0.63,waves));
    }

    // Foreground pines pass faster than the garden beyond the water.
    if (p.y<0.031*scaleFactor()) {
        var extent: f32 = 0.5*uniforms.resolution.x*aa;
        var base: f32 = -0.5*scaleFactor();
        for (var i: i32 = 0; i<4; i++) {
            var k: f32 = f32(i);
            var seed: f32 = hashCell(vec2i(vec2f(k,168.0)));
            var ht: f32 = 0.127+0.179*seed+0.18*(scaleFactor()-1.0);
            var x: f32 = extent+0.311+0.141*k;
            if (i>1) { x = -x+0.123; }
            var v: vec2f = vec2f(p.x-x+(uniforms.travel-0.5)*0.711,p.y-base+0.025)/ht;
            var a: f32 = pine(v,seed,phase,aa/ht);
            nearMask = max(nearMask,a);
            c = mix(c,vec3f(0.159,0.171,0.139),a);
        }
        var size: f32 = (0.391+0.091*uniforms.approach)*min(scaleFactor(),extent*1.23);
        var drift: f32 = (0.073-0.243*uniforms.travel)*size/0.431;
        var tree: vec2f = vec2f(p.x+extent-drift,p.y-base)/size-vec2f(0.0,0.151);
        if (tree.x> -0.501 && tree.x<1.237 && tree.y<1.211) {
            var pineInk: vec4f = blackPine(c,tree,phase,aa/size);
            nearMask = max(nearMask,pineInk.a);
            c = pineInk.rgb;
        }
    }
    c = leaves(c,p,phase,aa,clamp(printed.a,0.0,1.0),nearMask,vec3f(0.0),vec3f(0.0),0.0);
    c = maple(c,p,phase,aa);
    var fleck: f32 = hashCell(vec2i(floor(pixel)))-0.5;
    var fibre: f32 = noise2(p*vec2f(64.0,650.0))-0.5;
    var wash: f32 = strata(p*14.0)-0.5;
    var paper: vec3f = vec3f(0.985,0.954,0.865);
    c = mix(paper,c,0.82+0.24*uniforms.ink);
    c += (0.042*fleck+0.043*fibre+0.069*wash)*vec3f(uniforms.grain);
    return vec4f(clamp(c,vec3f(0.0),vec3f(1.0)),1.0);
}

// Water and its reflections see the same low stone banks. Intersect the
// rounded outcrops in local coordinates without rescaling ray distance.
fn bankStone(field: vec4f, origin: vec3f, velocity: vec3f, center: vec3f, radius: vec3f, seed: f32, aa: f32) -> vec4f {
    var q: vec3f = (origin-center)/radius;
    var v: vec3f = velocity/radius;
    var a: f32 = dot(v,v);
    var b: f32 = dot(q,v);
    var disc: f32 = b*b-a*(dot(q,q)-1.0);
    if (disc<=0.0) { return field; }
    var d: f32 = (-b-sqrt(disc))/a;
    if (d<=0.0) { d = (-b+sqrt(disc))/a; }
    if (d<=0.0 || d>=field.a || origin.y+d*velocity.y<0.0) { return field; }

    var hit: vec3f = q+v*d;
    var normal: vec3f = normalize(hit/radius);
    var f: vec2f = vec2f(hit.x+0.31*hit.z,hit.y+0.217*hit.x-0.47*hit.z);
    var grainLine: f32 = noise2(f*17.71);
    var grainWash: f32 = strata(3.13*f+vec2f(13.7*seed));
    var ridge: f32 = f.y-0.37+0.541*(grainWash-0.49);
    var crack: f32 = abs(f.x+0.317*f.y+0.379*seed+0.317*grainWash-0.31);
    var px: f32 = clamp(aa*d/radius.x,0.001,0.23);
    var stone: vec3f = mix(vec3f(0.229,0.237,0.199),vec3f(0.763,0.671,0.547),smoothstep(-0.611,0.371,ridge));
    stone *= 0.711+0.417*grainWash+0.177*grainLine;
    stone = mix(stone,vec3f(0.231,0.307,0.133),smoothstep(0.73,1.11,grainLine+0.71*ridge)*0.81);
    var seam: f32 = max(stroke(crack,0.011,px),stroke(abs(ridge),0.023,px)*smoothstep(0.17,0.61,grainWash));
    var rim: f32 = stroke(abs(dot(normal,normalize(velocity))),0.113,px);
    stone = mix(stone,vec3f(0.147,0.131,0.103),max(rim,0.61*seam));
    return vec4f(stone,d);
}

fn nearBank(field: vec4f, eye: vec3f, ray: vec3f, root: vec3f, unit: f32, seed: f32, aa: f32) -> vec4f {
    var offset: vec3f = eye-root;
    var along: f32 = clamp(-dot(offset,ray),0.0,field.a);
    var separation: vec3f = offset+along*ray;
    if (dot(separation,separation)>0.091*unit*unit) { return field; }
    var p: vec3f = offset/unit;
    var v: vec3f = ray/unit;
    var width: f32 = 1.15470054*aa/unit;
    var bsC = array<vec3f, 5>(
        vec3f(0.003,-0.006,0.0), vec3f(-0.091,0.0,0.017), vec3f(0.061,0.0,-0.011),
        vec3f(-0.163,-0.004,-0.031), vec3f(0.187,-0.003,0.013)
    );
    var bsR = array<vec3f, 5>(
        vec3f(0.199,0.027,0.101), vec3f(0.084,0.033,0.063), vec3f(0.097,0.034,0.071),
        vec3f(0.061,0.019,0.039), vec3f(0.041,0.017,0.037)
    );
    var bsS = array<f32, 5>(seed,0.67*seed,1.0-0.51*seed,0.37,0.81);
    var hit: vec4f = field;
    for (var i: i32 = 0; i<5; i++) {
        hit = bankStone(hit,p,v,bsC[i],bsR[i],bsS[i],width);
    }
    return hit;
}

fn bankReeds(bg: vec3f, p: vec2f, seed: f32, phase: f32, aa: f32) -> vec3f {
    var c: vec3f = blades(bg,(p-vec2f(-0.132,0.021))*1.71,seed,phase,aa*1.71);
    return blades(c,(p-vec2f(0.129,0.017))*1.51,seed+7.0,phase,aa*1.51);
}

// Graft the wind-bent end of the printed bough onto a rooted trunk.
// The fork stays planted as the outer shoot lifts to clear the cranes.
fn mapleTrunk(bg: vec3f, p: vec2f, tip: vec2f, endGrain: vec2f, span: f32, phase: f32, aa: f32) -> vec3f {
    if (p.x< -0.617 || p.x>max(0.59,endGrain.x+0.089) || p.y< -0.181) { return bg; }
    var height: f32 = scaleFactor();
    var ankle: vec2f = vec2f(0.061,0.171*height);
    var knee: vec2f = vec2f(-0.021,0.331*height);
    var knot: vec2f = vec2f(0.107,0.513*height);
    var fork: vec2f = vec2f(0.079,0.731*height);
    var shoulder: vec2f = mix(fork,tip,0.39)+vec2f(0.023,0.097);
    var crook: vec2f = mix(shoulder,tip,0.53)+vec2f(0.0,0.077);
    var crown: vec2f = fork+vec2f(-0.137,0.228);
    var spur: vec2f = knot+vec2f(-0.211,0.143);
    var elbow: vec2f = spur+vec2f(-0.149,-0.013);
    var branch: vec2f = crown+vec2f(0.071,0.174);
    var c: vec3f = bg;
    var flip: vec2f = vec2f(1.0,-1.0);
    var gust: f32 = 3.0*phase;
    var msA = array<vec2f, 8>(elbow,elbow,spur,crown,crown,branch,branch,shoulder);
    var msD = array<vec2f, 8>(
        vec2f(-0.221,0.091), vec2f(-0.179,-0.121), vec2f(-0.101,0.141), vec2f(-0.261,0.047),
        vec2f(-0.207,0.163), vec2f(0.217,0.101), vec2f(-0.181,0.091), vec2f(0.113,-0.141)
    );
    var msS = array<f32, 8>(0.31,0.71,0.17,0.81,0.37,0.73,0.23,0.59);
    for (var i: i32 = 0; i<8; i++) {
        c = mapleShoot(c,p*flip,msA[i]*flip,(msA[i]+msD[i])*flip,msS[i],gust,aa);
    }
    var joint: vec3f = vec3f(1.0,0.0,0.01);
    var grA = array<vec2f, 14>(
        vec2f(-0.219,-0.053), vec2f(0.197,-0.051), vec2f(0.0,-0.014), ankle,
        knee, knot, knot, spur, fork, crown, fork, shoulder, crook, tip
    );
    var grB = array<vec2f, 14>(
        vec2f(0.017,0.047), vec2f(0.017,0.047), ankle, knee,
        knot, fork, spur, elbow, crown, branch, shoulder, crook, tip, endGrain
    );
    var grR = array<vec2f, 14>(
        vec2f(0.009,0.067), vec2f(0.013,0.063), vec2f(0.081,0.059), vec2f(0.059,0.049),
        vec2f(0.051,0.046), vec2f(0.046,0.041), vec2f(0.023,0.009), vec2f(0.009,0.0037),
        vec2f(0.027,0.017), vec2f(0.017,0.0041), vec2f(0.039,0.029), vec2f(0.029,0.026),
        vec2f(0.026,0.024*span), vec2f(0.024*span,0.012*span)
    );
    // Carry the grain down the first brush stroke. Its tapered end fits
    // inside the original limb, with no transverse line at the graft.
    for (var i: i32 = 0; i<14; i++) {
        joint = graft(joint,p,grA[i],grB[i],grR[i].x,grR[i].y);
    }
    var etched: vec3f = bark(c,joint,p,aa);
    var u: f32 = (p.x-tip.x)/(0.321*span);
    var gap: f32 = abs(p.y-tip.y+0.312*(p.x-tip.x));
    var along: f32 = smoothstep(0.0,0.31,u)*(1.0-smoothstep(0.057,0.113,gap));
    return mix(etched,c,along);
}

// The print's maple moves aside when the cranes pass. Recover its
// origin at a given stroke width so zoom only changes the ink width.
fn mapleOrigin(aa: f32) -> vec2f {
    var halfSpan: f32 = 0.5*uniforms.resolution.x*aa+0.28;
    var clearWing: f32 = 0.0;
    for (var j: i32 = 0; j<2; j++) {
        var companion: f32 = f32(j);
        var cycle: f32 = fract(uniforms.time);
        var passT: f32 = fract(cycle+0.5+(0.132-0.239*companion)/(2.0*halfSpan));
        var margin: f32 = 2.0*passT*halfSpan-0.597;
        clearWing = max(clearWing,1.0-smoothstep(0.237,0.591,abs(margin)));
    }
    var sweep: f32 = 0.127*(uniforms.travel-0.035)+0.094*(uniforms.approach-0.56);
    var weight: f32 = 1.0-smoothstep(1.09,1.411,scaleFactor());
    var lift: f32 = weight*(0.291*clearWing+0.119*max(0.0,1.47-uniforms.resolution.x*aa));
    sweep += weight*0.457*clearWing;
    var rise: f32 = (0.83+0.37*uniforms.approach)*(0.082*(uniforms.altitude-0.5)+0.019*sweep);
    return vec2f(-0.5*uniforms.resolution.x*aa-sweep,0.5*uniforms.resolution.y*aa+lift+rise);
}

fn mapleJoint(q: vec2f, phase: f32) -> vec2f {
    var bend: f32 = 0.11*uniforms.breeze*q.x*q.x*sin(3.0*phase-6.0*q.x);
    return (0.83+0.37*uniforms.approach)*vec2f(q.x,bend-q.y);
}

fn foregroundMaple(bg: vec3f, p: vec2f, root: vec2f, phase: f32, aa: f32) -> vec3f {
    if (p.x<root.x-0.63) { return bg; }
    var origin: vec2f = mapleOrigin(scaleFactor()/uniforms.resolution.y);
    var joint: vec2f = vec2f(-0.27,-0.043);
    var tip: vec2f = origin+mapleJoint(joint,phase);
    var endGrain: vec2f = origin+mapleJoint(mix(joint,vec2f(0.051,0.057),0.33),phase);
    var c: vec3f = bankReeds(bg,vec2f(p.x-root.x,p.y-root.y+0.046)/1.41,0.87,phase,aa/1.41);
    if (p.x>=tip.x-0.057) {
        c = maple(c,p+(mapleOrigin(aa)-origin),phase,aa);
    }
    return mapleTrunk(c,p-root,tip-root,endGrain-root,0.83+0.37*uniforms.approach,phase,aa);
}

fn sidePines(bg: vec3f, p: vec2f, facing: f32, phase: f32, aa: f32) -> vec3f {
    var c: vec3f = bankReeds(bg,p,0.5+0.31*facing,phase,aa);
    for (var i: i32 = 0; i<2; i++) {
        var k: f32 = f32(i)+1.0-facing;
        var seed: f32 = hashCell(vec2i(vec2f(k,168.0)));
        var ht: f32 = 0.127+0.179*seed+0.18*(scaleFactor()-1.0);
        var v: vec2f = vec2f(p.x-facing*(f32(i)-0.5)*0.141,p.y-0.03)/ht;
        var foot: vec2f = vec2f(v.x-trunk(0.0,seed,phase),v.y)*ht;
        var width: f32 = min(0.016,0.041*ht);
        var roots: f32 = twig(foot,vec2f(0.0),vec2f(-0.041,-0.051),width,0.0017,aa);
        roots = max(roots,twig(foot,vec2f(0.0),vec2f(0.031,-0.047),width,0.0021,aa));
        var tree: f32 = pine(v,seed,phase,aa/ht);
        c = mix(c,vec3f(0.159,0.171,0.139),max(roots,tree));
    }
    return c;
}

// Curve a stand away from its bank. Along a ray from the original
// lens, p = hit.xy / u is invariant. Giving u a slope across the
// branches leaves their original projection intact. Substituting the
// viewing ray into u = unit + dot(bend, unit*p - root.xy) gives the
// quadratic below. Oblique rays can cross the crown twice.
fn standHits(eye: vec3f, ray: vec3f, root: vec3f, unit: f32, bend: vec2f, projection: f32, maxT: f32) -> vec2f {
    var start: f32 = (5.0-eye.z)*projection;
    var delta: f32 = -ray.z*projection;
    var offset: f32 = unit-dot(bend,root.xy);
    var a: f32 = delta*delta;
    var b: f32 = delta*(2.0*start-offset)-unit*dot(bend,ray.xy);
    var c: f32 = start*(start-offset)-unit*dot(bend,eye.xy);
    var crossings: vec2f = vec2f(0.0);
    if (a<0.0000000001) {
        if (abs(b)>0.0000001) { crossings.x = -c/b; }
    } else {
        var disc: f32 = b*b-4.0*a*c;
        if (disc<=0.0) { return crossings; }
        var q: f32 = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(disc));
        crossings = vec2f(q/a,c/q);
    }
    for (var j: i32 = 0; j<2; j++) {
        var t: f32 = crossings[j];
        if (t<=0.0 || t>=maxT || start+t*delta<0.0001 || eye.y+t*ray.y<root.y) {
            crossings[j] = 0.0;
        }
    }
    return crossings;
}

// Place each stand at the depth where its original base meets the
// lake. The units convert print coordinates to world distances.
fn foreground(bg: vec3f, eye: vec3f, ray: vec3f, maxT: f32, phase: f32, aa: f32) -> vec3f {
    if (maxT<=0.0) { return bg; }
    var water: f32 = waterLevel();
    var page: f32 = scaleFactor();
    var extent: f32 = 0.5*uniforms.resolution.x*(page/uniforms.resolution.y);
    var base: f32 = -0.5*page;
    var size: f32 = (0.391+0.091*uniforms.approach)*min(page,extent*1.23);
    var drift: f32 = (0.073-0.243*uniforms.travel)*size/0.431;
    var shift: f32 = (uniforms.travel-0.5)*0.711;
    var left: f32 = -extent-0.5405-shift;
    var right: f32 = extent+0.3815-shift;
    var mapleFoot: vec2f = vec2f(-extent-1.091+0.113*(uniforms.travel-0.5),base-0.043);
    var unit: vec3f = vec3f(water)/(vec3f(base)-vec3f(0.024,0.055,0.089));
    var plane: vec3f = vec3f(5.0)-unit*(5.0/5.77350269);
    var oldPine: vec3f = vec3f((-extent+drift+0.093*size)*unit.x,water,plane.x);
    var west: vec3f = vec3f(left*unit.y,water,plane.y);
    var east: vec3f = vec3f(right*unit.y,water,plane.y);
    var mapleRock: vec3f = vec3f(mapleFoot.x*unit.z,water,plane.z);

    var nbP = array<vec3f, 4>(oldPine,west,east,mapleRock);
    var nbU = array<f32, 4>(unit.x*size*1.91,unit.y,unit.y,unit.z*1.41);
    var nbS = array<f32, 4>(0.73,0.19,0.81,0.87);
    var field: vec4f = vec4f(bg,maxT);
    for (var i: i32 = 0; i<4; i++) {
        field = nearBank(field,eye,ray,nbP[i],nbU[i],nbS[i],aa);
    }
    var c: vec3f = field.rgb;
    var projection: f32 = 5.77350269/5.0;
    var black: vec2f = standHits(eye,ray,oldPine,unit.x,vec2f(0.641,-0.197/page),projection,field.a);
    var westPines: vec2f = standHits(eye,ray,west,unit.y,vec2f(0.523,-0.147/page),projection,field.a);
    var eastPines: vec2f = standHits(eye,ray,east,unit.y,vec2f(-0.523,-0.147/page),projection,field.a);
    var red: vec2f = standHits(eye,ray,mapleRock,unit.z,vec2f(0.589,-0.147/page),projection,field.a);
    var first: vec4f = vec4f(black.x,westPines.x,eastPines.x,red.x);
    var second: vec4f = vec4f(black.y,westPines.y,eastPines.y,red.y);

    // Interleave the ink in ray order. A gap between leaves can expose
    // either another tree or the back of the same curved surface.
    for (var i: i32 = 0; i<8; i++) {
        var depths: vec4f = max(first,second);
        var t: f32 = max(max(depths.x,depths.y),max(depths.z,depths.w));
        if (t<=0.0) { break; }
        var layer: i32 = 3;
        if (t==depths.x) { layer = 0; }
        else if (t==depths.y) { layer = 1; }
        else if (t==depths.z) { layer = 2; }
        if (t==first[layer]) { first[layer] = 0.0; }
        else { second[layer] = 0.0; }
        var hit: vec3f = eye+ray*t;
        var u: f32 = (5.0-hit.z)*projection;
        var p: vec2f = hit.xy/u;
        var px: f32 = clamp(aa*1.15470054*t/u,0.00001,0.017);
        if (layer==0) {
            var tree: vec2f = vec2f(p.x+extent-drift,p.y-base)/size-vec2f(0.0,0.151);
            if (tree.x> -0.501 && tree.x<1.237 && tree.y<1.211) {
                c = blackPine(c,tree,phase,px/size).rgb;
            }
        } else if (layer==3) {
            if (p.x<1.11-extent) { c = foregroundMaple(c,p,mapleFoot,phase,px); }
        } else {
            var reach: f32 = 0.43+0.19*(page-1.0);
            var sideX: f32 = select(right,left,layer==1);
            var sideFacing: f32 = select(1.0,-1.0,layer==1);
            if (abs(p.x-sideX)<reach) {
                c = sidePines(c,vec2f(p.x-sideX,p.y-base+0.055),sideFacing,phase,px);
            }
        }
    }
    return c;
}

// The gate, pools of lantern light and carp share lake coordinates.
// Water and trees reflect even when their source is outside the frame.
fn riverInk(reflected: vec3f, hit: vec3f, ray: vec3f, phase: f32, aa: f32) -> vec3f {
    var inkFlow: vec2f = waterInk(hit);
    var waves: f32 = inkFlow.x;
    var reach: f32 = smoothstep(0.0,0.56,-ray.y);
    var softness: f32 = smoothstep(0.63,0.99,-ray.y);
    var c: vec3f = mix(reflected,vec3f(0.493,0.537,0.461),0.18+0.35*reach+0.14*softness);
    c = mix(c,vec3f(0.931,0.819,0.597),0.18);
    c += vec3f(waves*(0.153+0.043*uniforms.torrent))*smoothstep(0.0,0.15,-ray.y);

    var zoom: f32 = 0.887+0.221*uniforms.approach;
    var u: f32 = hit.x/(5.77350269*zoom)+((uniforms.travel-0.5)*0.349+0.007)/scaleFactor();
    var z: f32 = hit.z;
    var depth: f32 = abs(z)*0.073;
    var band: f32 = ray.x-0.013+0.103*waves;
    var warm: f32 = exp(-38.0*band*band)*smoothstep(0.33,0.81,-ray.z);
    var glitter: f32 = smoothstep(0.29,0.691,inkFlow.y+0.61*waves);
    c = mix(c,vec3f(1.0,0.899,0.651),warm*(0.22+0.46*glitter));
    var dx: f32 = abs(u)-0.229+0.035*waves;
    var flare: f32 = exp(-1040.0*dx*dx-7.0*abs(depth-0.13));
    flare *= exp(-0.39*z*z)*smoothstep(0.32,0.79,abs(ray.z));
    var cuts: f32 = smoothstep(0.18,0.5,abs(waves)+0.18*inkFlow.y);
    c += vec3f(0.79,0.372,0.086)*flare*cuts;
    c = mix(c,vec3f(1.0,0.921,0.692),smoothstep(0.42,0.63,waves));

    if (abs(u)<0.89 && z>0.0 && z<3.55) {
        var pond: vec2f = vec2f(hit.x*0.17320508,z*0.067);
        var pixelSize: f32 = scaleFactor()/uniforms.resolution.y;
        for (var ci: i32 = 0; ci<2; ci++) {
            c = carp(c,pond,phase,1.0-f32(ci),pixelSize,waves);
        }
    }
    return c;
}

fn drawWorld(pixel: vec2f) -> vec4f {
    var eye: vec3f = printEye();
    var ray: vec3f = printRay(pixel);
    var printed: vec4f = textureLoad(printTex,vec2i(pixel),0);
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var aa: f32 = 1.73205081*viewTanHalfFov*scaleFactor()/uniforms.resolution.y;
    var lakeT: f32 = waterT(eye,ray);
    var maxT: f32 = lakeT;
    var c: vec3f = printed.rgb;
    // The shrine layer stores positive distance for direct hits,
    // negative distance beyond the lake for reflections, zero for sky.
    var doRefl: bool = false;
    var hit: vec3f = vec3f(0.0);
    var mirror: vec3f = vec3f(0.0);
    var stopT: f32 = 1e6;
    if (printed.a>0.0) {
        maxT = printed.a;
    } else if (lakeT<1e6) {
        doRefl = true;
        hit = eye+lakeT*ray;
        hit.y = waterLevel();
        mirror = waterBounce(hit,ray);
        if (printed.a<0.0) { stopT = -printed.a; }
    }
    for (var fgPass: i32 = 0; fgPass<2; fgPass++) {
        if (fgPass==0 && !doRefl) { continue; }
        var fgEye: vec3f = select(eye,hit,fgPass==0);
        var fgRay: vec3f = select(ray,mirror,fgPass==0);
        var fgMax: f32 = select(maxT,stopT,fgPass==0);
        c = foreground(c,fgEye,fgRay,fgMax,phase,aa);
        if (fgPass==0) {
            var horizon: f32 = smoothstep(0.0,0.041,-ray.y);
            c = mix(printed.rgb,riverInk(c,hit,ray,phase,aa),horizon);
        }
    }
    var p: vec2f = sheet(pixel);
    c = leaves(c,p,phase,aa,0.0,0.0,eye,ray,maxT);
    var fleck: f32 = hashCell(vec2i(floor(pixel)))-0.5;
    var fibre: f32 = noise2(p*vec2f(64.0,650.0))-0.5;
    var wash: f32 = strata(p*14.0)-0.5;
    var paper: vec3f = vec3f(0.985,0.954,0.865);
    c = mix(paper,c,0.82+0.24*uniforms.ink);
    c += (0.042*fleck+0.043*fibre+0.069*wash)*vec3f(uniforms.grain);
    return vec4f(clamp(c,vec3f(0.0),vec3f(1.0)),1.0);
}

fn draw(pixel: vec2f) -> vec4f {
    var weight: f32 = viewWeight();
    var printed: vec4f = vec4f(0.0);
    if (weight<1.0) { printed = drawPrint(pixel); }
    if (weight==0.0) { return printed; }
    var world: vec4f = drawWorld(pixel);
    if (weight==1.0) { return world; }
    return mix(printed,world,weight);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
