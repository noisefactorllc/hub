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
@group(0) @binding(1) var rangeTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

fn bar(v: vec2f, extent: vec2f, aa: f32) -> f32 {
    var d: vec2f = abs(v)-extent;
    return stroke(max(d.x,d.y),0.0,aa);
}

fn twig(p: vec2f, a: vec2f, b: vec2f, ra: f32, rb: f32, aa: f32) -> f32 {
    var ax: vec2f = b-a;
    var t: f32 = clamp(dot(p-a,ax)/dot(ax,ax),0.0,1.0);
    return stroke(length(p-a-t*ax),mix(ra,rb,t),aa);
}

// Tapered posts, scarf joints, a rope with suspended paper offerings,
// and the swept silhouette of the black coping.
fn torii(bg: vec3f, p: vec2f, aa: f32, phase: f32) -> vec3f {
    if (abs(p.x)>0.31 || p.y<0.0 || p.y>0.46) { return bg; }
    var red: vec3f = vec3f(0.779,0.311,0.197);
    var umber: vec3f = vec3f(0.417,0.131,0.071);
    var black: vec3f = vec3f(0.151,0.141,0.119);
    var gold: vec3f = vec3f(0.96,0.674,0.295);
    var c: vec3f = bg;
    // Shorter posts stand behind the uprights in pairs.
    var x: f32 = abs(p.x);
    var brace: f32 = x-0.193;
    var postB: f32 = x-0.129;
    if (p.y<0.241) {
        var shaft: f32 = bar(vec2f(brace,p.y-0.089),vec2f(0.011,0.103),aa);
        var rear: f32 = bar(vec2f(postB,p.y-0.079),vec2f(0.008,0.083),aa);
        var rail: f32 = min(abs(p.y-0.046),abs(p.y-0.131));
        var tie: f32 = bar(vec2f(x-0.163,rail),vec2f(0.047,0.009),aa);
        c = mix(c,black,max(max(shaft,rear),tie));
        var paint: f32 = bar(vec2f(brace,p.y-0.091),vec2f(0.0087,0.098),aa);
        paint = max(paint,bar(vec2f(postB,p.y-0.084),vec2f(0.0057,0.073),aa));
        paint = max(paint,bar(vec2f(x-0.163,rail),vec2f(0.043,0.006),aa));
        c = mix(c,mix(umber,red,max(smoothstep(-0.013,0.004,brace),stroke(rail,0.005,aa))),paint);
        c = mix(c,black,bar(vec2f(brace,p.y-0.193+0.21*abs(brace)),vec2f(0.019,0.008),aa));
        c = mix(c,black,bar(vec2f(postB,p.y-0.157),vec2f(0.014,0.006),aa));
        c = mix(c,gold,bar(vec2f(brace,p.y-0.191),vec2f(0.013,0.001),aa));
    }
    var post: f32 = x-0.149+0.037*p.y;
    var span: f32 = 0.0179-0.012*p.y;
    var beam: f32 = stroke(abs(post),span,aa)*stroke(p.y,0.37,aa);
    var lacquer: vec3f = mix(umber,red,smoothstep(-0.62,-0.24,post/span));
    lacquer += vec3f(0.134,0.092,0.044)*stroke(abs(post-0.71*span),0.0015,aa);
    var grainLine: f32 = noise2(vec2f(616.0*post,p.y*13.0));
    lacquer *= 0.86+0.22*grainLine;
    c = mix(c,black,stroke(abs(post),span+0.002,aa)*stroke(p.y,0.37,aa));
    c = mix(c,lacquer,beam);
    var foot: f32 = bar(vec2f(post,p.y-0.046),vec2f(0.024,0.037),aa);
    foot = max(foot,bar(vec2f(post,p.y-0.009),vec2f(0.032,0.01),aa));
    foot = max(foot,bar(vec2f(post,p.y-0.083),vec2f(0.027,0.003),aa));
    c = mix(c,black,foot);
    c = mix(c,gold,beam*stroke(abs(p.y-0.091),0.0016,aa));
    c = mix(c,black,bar(vec2f(post,p.y-0.346),vec2f(0.029,0.009),aa));
    c = mix(c,umber,bar(vec2f(post,p.y-0.359),vec2f(0.036,0.006),aa));
    c = mix(c,umber,bar(vec2f(x,p.y-0.288),vec2f(0.204,0.013),aa));
    c = mix(c,red,bar(vec2f(x,p.y-0.291),vec2f(0.205,0.010),aa));
    c = mix(c,black,bar(vec2f(x-0.192,p.y-0.289),vec2f(0.005,0.013),aa));
    c = mix(c,gold,bar(vec2f(x,p.y-0.331),vec2f(0.026,0.045),aa));
    c = mix(c,black,bar(vec2f(x,p.y-0.331),vec2f(0.022,0.041),aa));

    // Highlights gather on the engraved caps of the posts.
    var metal: f32 = bar(vec2f(post,p.y-0.077),vec2f(0.022,0.0038),aa);
    metal = max(metal,bar(vec2f(post,p.y-0.019),vec2f(0.022,0.0014),aa));
    c = mix(c,vec3f(0.74,0.391,0.134),metal);
    c = mix(c,gold,stroke(length(vec2f(post,p.y-0.05)),0.0035,aa));
    var arch: f32 = p.y-0.374-0.033*pow(x/0.284,3.0);
    c = mix(c,red,bar(vec2f(x,arch),vec2f(0.25,0.013),aa));
    c = mix(c,black,bar(vec2f(x,arch-0.017),vec2f(0.286,0.011+0.016*x),aa));
    c = mix(c,gold,bar(vec2f(x,arch-0.029-0.016*x),vec2f(0.286,0.001),aa)*0.89);
    var rib: f32 = sin(x*377.0);
    var tile: f32 = bar(vec2f(x,arch-0.018),vec2f(0.263,0.009),aa)*smoothstep(0.51,0.87,rib);
    c = mix(c,vec3f(0.291,0.331,0.273),tile);
    var roof: f32 = arch-0.028-0.017*x;
    c = mix(c,vec3f(0.239,0.301,0.267),bar(vec2f(x,roof),vec2f(0.289,0.0061),aa));
    c = mix(c,black,bar(vec2f(x,roof-0.007),vec2f(0.291,0.0017),aa));
    c = mix(c,gold,bar(vec2f(x,roof-0.004),vec2f(0.29,0.00071),aa)*0.591);
    c = mix(c,black,bar(vec2f(x,arch-0.018),vec2f(0.053,0.017),aa));
    c = mix(c,red,bar(vec2f(x,arch-0.016),vec2f(0.049,0.011),aa));
    // A scalloped band carved into the underside of the lacquered roof.
    var scallop: f32 = length(vec2f((fract(x*63.0)-0.5)/63.0,arch+0.001));
    var lip: f32 = bar(vec2f(x,arch+0.006),vec2f(0.25,0.006),aa);
    c = mix(c,umber,0.84*lip);
    c = mix(c,gold,0.371*lip*stroke(abs(scallop-0.0063),0.00084,aa));
    // Gilded plum blossom crest recessed in the lintel.
    var seal: vec2f = p-vec2f(0.0,0.328);
    if (length(seal)<0.023) {
        var dist: f32 = length(seal);
        var blossom: f32 = abs(dist-0.017);
        for (var i: i32 = 0; i<5; i++) {
            var a: f32 = 1.25663706*f32(i);
            blossom = min(blossom,length(seal-0.0072*vec2f(sin(a),cos(a)))-0.0030);
        }
        c = mix(c,gold,stroke(blossom,0.00105,aa));
    }
    // Copper heads on the ends of the lintel and on the top rail.
    c = mix(c,gold,stroke(length(vec2f(x-0.146,p.y-0.292)),0.004,aa));
    c = mix(c,gold,bar(vec2f(x-0.268,arch-0.017),vec2f(0.0022,0.014),aa));
    // Twist the strands along the catenary. A fold in each paper strip
    // reverses the direction of its edge and catches the pale sky.
    var line: f32 = p.y-0.222-2.811*x*x;
    if (x<0.143 && p.y>0.137 && p.y<0.314) {
        var a: f32 = p.x+0.049*(p.x*19.7)*x*x;
        var cord: f32 = fract(57.71*(a+line*0.417));
        var w: f32 = 0.0081+0.0013*cos(6.283185*cord);
        c = mix(c,black,stroke(abs(line),w+0.00171,aa));
        var flax: f32 = 0.377+0.411*cos(4.71*(cord-0.417))+0.13*cos(line*411.0);
        var straw: vec3f = mix(vec3f(0.417,0.237,0.107),vec3f(0.997,0.871,0.579),flax);
        c = mix(c,straw,stroke(abs(line),w,aa));
        var knot: f32 = floor((p.x+0.019)/0.038);
        var dy: f32 = p.y-0.222-2.811*knot*knot*0.038*0.038;
        var dx: f32 = p.x-0.038*knot+dy*0.23*uniforms.breeze*sin(phase*4.0+knot);
        var pleat: f32 = -dy*63.0;
        var val: f32 = fract(pleat);
        var stripe: f32 = fract(floor(pleat)*0.5);
        if (abs(knot)==1.0) {
            var zig: f32 = dx+(val-0.5)*(0.011-0.047*stripe);
            var strip: vec2f = vec2f(zig,dy+0.031);
            c = mix(c,black,bar(strip,vec2f(0.0067,0.026),aa));
            var ivory: vec3f = mix(vec3f(0.997,0.967,0.871),vec3f(0.717,0.691,0.577),stripe+0.331*val);
            c = mix(c,ivory,bar(strip,vec2f(0.0051,0.0247),aa));
        } else if (abs(knot)<2.5) {
            var tail: f32 = abs(dx)+0.231*dy;
            var bunch: f32 = max(tail-0.001,abs(dy+0.027)-0.019);
            c = mix(c,black,stroke(bunch,0.0019,aa));
            c = mix(c,straw,stroke(bunch,0.0,aa));
            c = mix(c,umber,bar(vec2f(dx,dy+0.015),vec2f(0.0061,0.0027),aa));
        }
    }
    // Ribbed paper lanterns swing below the tie beam of the gate.
    // Use the same rotation for the knot, the shade and its silk tassel.
    if (x>0.031 && x<0.159 && p.y>0.099 && p.y<0.291) {
        var side: f32 = 2.0*step(0.0,p.x)-1.0;
        var turn: f32 = uniforms.breeze*(0.127*sin(3.0*phase+side)+0.044*cos(7.0*phase+side));
        var delta: vec2f = p-vec2f(side*0.097,0.259);
        var lamp: vec2f = vec2f(dot(delta,vec2f(cos(turn),sin(turn))),dot(delta,vec2f(-sin(turn),cos(turn))));
        lamp.y += 0.074;
        var hang: f32 = stroke(abs(lamp.x),0.0015,aa)*bar(lamp-vec2f(0.0,0.046),vec2f(0.003,0.029),aa);
        var y: f32 = lamp.y+0.038;
        var trail: f32 = lamp.x+0.006*uniforms.breeze*sin(phase*5.0+side+39.0*y)*smoothstep(0.0,0.016,-y);
        var braid: f32 = bar(vec2f(trail,y),vec2f(0.0031-0.055*y,0.012),aa);
        c = mix(c,red,braid);
        c = mix(c,black,hang);
        c = mix(c,gold,stroke(length(lamp-vec2f(0.0,0.064)),0.0037,aa));
        var shade: f32 = length(lamp*vec2f(1.0,0.69));
        c = mix(c,black,stroke(shade,0.0178,aa));
        var shine: f32 = stroke(length((lamp+vec2f(0.003,0.0))*vec2f(1.0,0.58)),0.006,0.009);
        var reeds: f32 = cos(lamp.y*1000.0+3.0*lamp.x*lamp.x*1530.0);
        var light: vec3f = mix(red,vec3f(1.0,0.79,0.337),shine)*(0.92+0.084*reeds);
        c = mix(c,light,stroke(shade,0.0158,aa));
        var cap: f32 = bar(vec2f(lamp.x,abs(lamp.y)-0.022),vec2f(0.0107,0.0034),aa);
        c = mix(c,black,cap);
        c = mix(c,gold,bar(vec2f(lamp.x,abs(lamp.y)-0.023),vec2f(0.009,0.00084),aa));
        c = mix(c,gold,stroke(length(lamp+vec2f(0.0,0.029)),0.0031,aa));
        c = mix(c,umber,0.69*bar(vec2f(trail+0.0016,y+0.003),vec2f(0.00071,0.009),aa));
    }
    return c;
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
        tree = max(tree,twig(q,rootJoint,elbow,w,0.62*w,aa));
        tree = max(tree,twig(q,elbow,tip,w*0.65,0.002,aa));
        tree = max(tree,twig(q,elbow,fork,w*0.48,0.0015,aa));
        tree = max(tree,pad(q-tip,0.073+0.16*len,aa));
        tree = max(tree,pad(q-fork,0.04+0.15*len,aa));
        tree = max(tree,pad(q-elbow,0.031+0.11*len,aa));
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
    var p: vec2f = printPoint(pixel,0.0);
    var c: vec3f = textureLoad(rangeTex,vec2i(pixel),0).rgb;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var aa: f32 = scaleFactor()/uniforms.resolution.y;
    // Pull the dolly back inside the paper when a portrait crop narrows it.
    var pan: f32 = (uniforms.travel-0.5)*0.349/scaleFactor();
    var zoom: f32 = 0.887+0.221*uniforms.approach;
    var world: vec2f = vec2f(p.x/zoom+pan+0.007/scaleFactor(),(p.y-river())/zoom);
    if (world.y<0.0 || world.y>0.747+aa) { return vec4f(c,0.0); }
    var isle: vec2f = vec2f(world.x-0.643-0.817*pan,world.y-0.114);
    // Beyond the upper ledge, only the lintel and pagoda can cover a pixel.
    if (world.y>0.467+aa && abs(world.x)>0.312 && abs(isle.x)>0.161) {
        return vec4f(c,0.0);
    }
    var dark: vec3f = vec3f(0.113,0.099,0.071);
    var q: vec2f = world;
    var rough: f32 = 0.0;
    var grit: f32 = 0.0;
    if (world.y<0.30+aa) {
        rough = strata(q*vec2f(10.0,19.0));
        grit = noise2(q*vec2f(180.0,96.0));
    }
    var distant: vec3f = c;

    var slate: vec3f = vec3f(0.207,0.249,0.217);
    var behind: vec3f = c;
    // A projecting headland reaches the far bank. Carry the same
    // foot and roof profile into its rippled image below the shore.
    var ripple: f32 = 0.0;
    var waveline: f32 = 0.0071*(noise2(isle*vec2f(71.0,11.17))-0.47);
    var reflection: f32 = max(0.0,waveline-isle.y);
    if (reflection>0.0) {
        ripple = strata(isle*vec2f(11.13,181.1)+vec2f(sin(phase),cos(phase)))-0.5;
        isle += vec2f(0.073*ripple,(3.273+1.211*ripple)*reflection);
    }
    if (abs(isle.x)<0.53) {
        var xx: f32 = isle.x+0.061*isle.y;
        var fog: f32 = strata(isle*vec2f(9.11,53.1));
        var gr: f32 = strata(isle*vec2f(17.3,21.1));
        var stepX: f32 = xx+0.043*(gr-0.53);
        var flank: f32 = smoothstep(0.021,0.291,abs(stepX-0.031));
        var cliff: f32 = 0.217-0.311*flank+0.19*max(stepX,0.0)-0.11*smoothstep(0.311,0.47,abs(stepX));
        cliff += (0.119*gr+0.057*fog-0.081)*smoothstep(0.041,0.11,abs(xx));
        var shadow: f32 = smoothstep(0.073,0.237,abs(xx));
        var wash: f32 = strata(isle*vec2f(61.3,23.1)+vec2f(0.67*gr));
        var slope: f32 = 0.41*gr+0.211*wash+0.317*fog;
        var verdure: vec3f = mix(slate,vec3f(0.713,0.679,0.441),smoothstep(0.231,0.671,slope));
        var terrace: f32 = smoothstep(0.31,0.69,gr+0.231*(wash-0.43));
        verdure = mix(verdure,vec3f(0.739,0.647,0.517),0.711*terrace*shadow);
        verdure *= 0.719+0.437*wash;
        var route: f32 = isle.x+0.019+0.043*sin(47.1*isle.y)+0.017*(gr-0.49);
        var path: f32 = stroke(abs(route),0.011+0.021*isle.y,0.007);
        var tread: f32 = abs(fract(isle.y*111.0+0.31*gr)-0.5);
        var trail: vec3f = vec3f(0.719,0.627,0.49)*(0.57+0.47*wash+0.17*smoothstep(0.21,0.31,tread));
        verdure = mix(verdure,trail,path*smoothstep(0.021,0.11,isle.y));
        var cover: f32 = stroke(isle.y,cliff,aa*1.7);
        c = mix(c,verdure,cover);
        if (isle.y<0.351) {
            for (var j: i32 = 0; j<9; j++) {
                var k: f32 = f32(j);
                var seed: f32 = hashCell(vec2i(vec2f(k,171.0)));
                var side: f32 = 2.0*step(0.5,fract(0.5*k))-1.0;
                var x: f32 = side*(0.069+0.021*k+0.017*seed);
                var y: f32 = 0.171-0.249*smoothstep(0.021,0.291,abs(x-0.031))+0.14*max(x,0.0);
                var root: vec2f = vec2f(x,max(0.013,y));
                var h: f32 = 0.073+0.089*seed;
                var b: vec2f = (isle-root)/h;
                var pineInk: f32 = pine(b,seed,phase,aa/h);
                c = mix(c,mix(vec3f(0.179,0.211,0.119),vec3f(0.349,0.357,0.217),wash),pineInk);
                c = boulder(c,isle,root,vec2f(0.081,0.067)*(0.33+0.819*seed),seed,aa);
            }
        }
    }
    if (abs(isle.x)<0.151 && isle.y>0.143 && isle.y<0.611) {
        var px: f32 = aa/zoom;
        var x: f32 = abs(isle.x);
        var copper: vec3f = vec3f(0.697,0.457,0.271);
        var shade: vec3f = vec3f(0.311,0.181,0.119);
        // Stacked discs gather around the bronze mast above the ridge.
        var z: f32 = isle.y-0.469;
        var spire: f32 = bar(vec2f(x,z-0.049),vec2f(0.0021,0.064),px);
        var bead: f32 = abs(fract(z*111.0)-0.5);
        var rings: f32 = stroke(x,0.011-0.083*z,px)*stroke(bead,0.201,px*89.0);
        rings *= smoothstep(0.011,0.017,z)*stroke(z,0.101,px);
        c = mix(c,shade,max(spire,rings));
        c = mix(c,copper,stroke(length(vec2f(x,z-0.114)),0.0041,px));
        for (var i: i32 = 0; i<5; i++) {
            var k: f32 = f32(i);
            var h: f32 = isle.y-0.237-0.047*k;
            if (h < -0.071 || h>0.061) { continue; }
            var w: f32 = 0.113-0.0097*k;
            var a: f32 = x/w;
            if (a>1.119) { continue; }
            var peak: f32 = (0.017+0.023*step(3.5,k))*exp(-a*2.31)+0.017*a*a*a*a;
            var rib: f32 = h-peak;
            var wall: f32 = bar(vec2f(x,h+0.021),vec2f(0.391*w,0.034),px);
            c = mix(c,shade,wall);
            var column: f32 = isle.x*3.47/w;
            var bay: f32 = abs(fract(column)-0.5);
            var lit: f32 = bar(vec2f(x,h+0.029),vec2f(0.337*w,0.013),px);
            lit *= stroke(bay,0.381,px*3.11/w);
            var cell: f32 = hashCell(vec2i(vec2f(floor(column)+24.0,k+7.0)));
            lit *= 0.613+0.297*cell+0.087*sin(phase*2.0+cell*31.0);
            c = mix(c,vec3f(1.0,0.801,0.511),lit);
            var beam: f32 = bar(vec2f(x,h+0.031),vec2f(0.471*w,0.0027),px);
            var rail: f32 = max(beam,bar(vec2f(x,h+0.026),vec2f(0.461*w,0.0097),px)*stroke(bay,0.109,px*3.37/w));
            c = mix(c,shade,rail);
            c = mix(c,copper,bar(vec2f(x,h+0.019),vec2f(0.487*w,0.0011),px));
            var thickness: f32 = 0.017-0.011*a;
            var eave: f32 = max(x-w,abs(rib)-thickness);
            var tiles: f32 = abs(fract(x*117.0)-0.5);
            c = mix(c,shade,stroke(eave,0.0021,px));
            var roof: vec3f = mix(slate,vec3f(0.431,0.471,0.411),0.39+tiles);
            c = mix(c,roof,stroke(eave,0.0,px));
            c = mix(c,copper,bar(vec2f(x,rib+thickness-0.001),vec2f(w,0.001),px));
            var bell: f32 = bar(vec2f(x-w*0.911,h-0.001),vec2f(0.001,0.011),px);
            c = mix(c,shade,bell);
            c = mix(c,copper,stroke(length(vec2f(x-w*0.911,h+0.011)),0.0031,px));
        }
    }
    var haze: f32 = 1.0-smoothstep(0.0,0.111,isle.y);
    c = mix(c,behind,0.417*haze);
    if (reflection>0.0) {
        var blend: f32 = mix(0.0,0.577+0.097*smoothstep(0.017,0.11,reflection),smoothstep(0.0,0.013,reflection));
        c = mix(c,behind,blend);
    }
    if (q.y<0.32 && abs(q.x)<0.54) {
        for (var i: i32 = 0;i<8;i++) {
            var k: f32 = f32(i);
            var seed: f32 = hashCell(vec2i(vec2f(k,42.0)));
            var tx: f32 = 0.241+0.033*k;
            if (i>3) { tx = -tx+0.127; }
            var b: vec2f = vec2f(tx,0.074-0.28*(abs(tx)-0.17));
            var ht: f32 = 0.097+0.101*seed;
            var branch: vec3f = mix(vec3f(0.131,0.151,0.077),vec3f(0.467,0.479,0.271),smoothstep(0.037,0.17,q.y)*(0.31+0.69*noise2(q*vec2f(177.13,291.11))));
            c = mix(c,branch,pine((q-b)/ht,seed,phase,aa/ht));
        }
    }

    var local: vec2f = vec2f(q.x,(q.y-0.093)*1.111);
    c = torii(c,local,aa/zoom,phase);
    var ax: f32 = abs(q.x);
    var px: f32 = aa/zoom;
    if (q.y<0.189 && ax<0.49) {
        var stairs: f32 = 0.153-0.39*q.y;
        var shelf: f32 = 0.097-0.497*max(0.0,ax-0.239);
        var weeds: f32 = 0.059*(rough-0.5)+0.029*(grit-0.41);
        var land: f32 = q.y-shelf-weeds;
        land = max(land,q.y-0.091-0.061*smoothstep(0.123,0.227,ax));
        land = max(land,ax-0.409+0.017*rough);
        var shade: f32 = smoothstep(0.21,0.691,rough+0.431*(grit-0.531));
        var island: vec3f = mix(vec3f(0.179,0.203,0.113),vec3f(0.563,0.571,0.316),shade);
        island *= 0.697+0.339*grit+0.129*smoothstep(0.031,0.097,q.y);
        c = mix(c,dark,stroke(land,0.0017,px));
        c = mix(c,island,stroke(land,0.0,px));
        var bank: vec2f = vec2f(ax,q.y);
        var signX: f32 = 2.0*step(0.0,q.x)-1.0;
        for (var j: i32 = 0; j<9; j++) {
            var id: f32 = f32(j);
            var seed: f32 = hashCell(vec2i(vec2f(id,signX+3.0)));
            var x: f32 = 0.181+0.097*f32(j%3)+0.079*(seed-0.5);
            var y: f32 = 0.079-0.031*floor(id/3.0)-0.31*(x-0.179);
            var extent: vec2f = vec2f(0.029+0.053*seed,0.017+0.043*seed*seed);
            var root: vec2f = vec2f(x,max(0.003,y));
            c = boulder(c,bank,root,extent,seed,px);
            c = blades(c,bank-root-vec2f(0.011,extent.y*0.49),id+3.0*signX,phase,px);
        }
        var paving: f32 = q.y+0.00073*(grit-0.5);
        var stepId: f32 = min(4.0,floor(max(0.0,paving)*61.1));
        var v: f32 = clamp(paving*61.1-stepId,0.0,1.0);
        var cut: f32 = ax-stairs;
        var gap: f32 = abs(fract((q.x+0.0023*(rough-0.5))*(8.131+stepId*0.57)+0.417*stepId)-0.5);
        var ashlar: f32 = 0.23*rough+0.131*grit+0.061*smoothstep(0.173,0.53,gap);
        var tread: vec3f = vec3f(0.537,0.468,0.357)+vec3f(ashlar);
        tread *= 0.637+0.299*smoothstep(0.231,0.473,v);
        tread *= 1.0-0.611*stroke(gap,0.007,9.0*px);
        tread *= 1.0-0.53*stroke(min(v,1.0-v),0.067,px*53.0);
        tread += vec3f(0.151*stroke(abs(v-0.47),0.037,51.0*px));
        var crossJoint: f32 = abs(fract(paving*147.0)-0.5);
        var tileTop: f32 = smoothstep(0.081,0.084,paving);
        tread *= 1.0-tileTop*0.341*stroke(crossJoint,0.041,px*111.0);
        var seam: f32 = max(cut,q.y-0.097);
        c = mix(c,tread,stroke(seam,0.0,px));
        var kerb: f32 = max(abs(cut-0.013)-0.013,q.y-0.089);
        c = mix(c,dark,stroke(kerb,0.0011,px));
        c = mix(c,vec3f(0.417,0.397,0.317)+vec3f(ashlar-0.091),stroke(kerb,-0.0017,px));
        c *= 1.0-0.411*bar(vec2f(cut-0.019,q.y-0.043),vec2f(0.004,0.043),px);
        c = mix(c,vec3f(0.907,0.813,0.641),bar(vec2f(cut-0.004,q.y-0.043),vec2f(0.002,0.041),px));
        var lip: f32 = 0.0017*sin(q.x*137.1)+0.0091*rough+0.0031*grit;
        c = mix(c,vec3f(0.471,0.439,0.311),stroke(q.y,lip,px)*stroke(ax,0.397,0.041));
    }
    // A jointed stone shaft, flared canopy and a pierced firebox.
    var lamp: vec2f = vec2f(abs(q.x)-0.229,q.y-0.169);
    if (abs(lamp.x)<0.071 && abs(lamp.y)<0.131) {
        var x: f32 = abs(lamp.x);
        var y: f32 = lamp.y;
        var b: f32 = 0.009+0.011*smoothstep(0.041,0.071,-y);
        var stem: f32 = max(x-b,abs(y+0.053)-0.033);
        var base: f32 = max(x-0.031,abs(y+0.089)-0.006);
        var sill: f32 = max(x-0.031,abs(y+0.023)-0.0049);
        var window: f32 = max(x-0.019,abs(y)-0.019);
        var flare: f32 = 0.019+0.027*exp(-59.11*x)+0.0047*smoothstep(0.031,0.043,x);
        var roof: f32 = max(x-0.041,abs(y-flare)-0.0059-0.151*(0.039-x));
        var ball: f32 = length(lamp-vec2f(0.0,0.057))-0.0091;
        var d: f32 = min(min(min(stem,base),sill),min(window,min(roof,ball)));
        var grainLine: f32 = noise2(lamp*211.0);
        var stone: vec3f = vec3f(0.321,0.301,0.243)+vec3f(0.23*grainLine+0.171*smoothstep(-0.009,0.003,lamp.x));
        c = mix(c,dark,stroke(d,0.0019,px));
        c = mix(c,stone,stroke(d,0.0,px));
        c = mix(c,dark,bar(lamp,vec2f(0.014,0.014),px));
        c = mix(c,dark,bar(vec2f(x,y+0.035),vec2f(0.017,0.002),px));
        var slit: f32 = bar(vec2f(x-0.0053,y),vec2f(0.0043,0.011),px);
        var warmth: vec3f = vec3f(1.0,0.71+0.09*cos(phase*7.0+13.0*q.x),0.209);
        c = mix(c,warmth,slit);
        c += vec3f(0.34,0.139,0.018)*exp(-2137.0*dot(lamp,lamp));
    }
    var mask: f32 = smoothstep(0.014,0.21,length(c-distant));
    return vec4f(c,mask);
}

// Expected signatures:
// fn printEye() -> vec3f
// fn printRay(pixel: vec2f) -> vec3f
// fn waterLevel() -> f32
// fn waterT(eye: vec3f, ray: vec3f) -> f32
// fn waterBounce(hit: vec3f, ray: vec3f) -> vec3f
// fn viewWeight() -> f32

// 3D woodblock shrine, granite island, stone lanterns, rocky headland and 5-tier pagoda.
const WORLD_SCALE: f32 = 5.773502691896258;

fn sdBox3(p: vec3f, b: vec3f) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sdCylY(p: vec3f, r: f32, h: f32) -> f32 {
    let d = vec2f(length(p.xz) - r, abs(p.y) - h);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2f(0.0)));
}

fn sdCap3(p: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

fn sdEllip(p: vec3f, r: vec3f) -> f32 {
    let k0 = length(p / r);
    let k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / max(k1, 1e-6);
}

fn smin3(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Angular woodblock-faceted granite rock SDF (replaces smooth ellipsoids).
fn sdRock3(p: vec3f, r: vec3f, tilt: f32) -> f32 {
    var q: vec3f = p;
    q.x += tilt * q.y;
    let v = abs(q) / r;
    let oct = (v.x + v.y + v.z) * 0.58;
    let box = max(max(v.x * 0.94 + 0.14 * v.y, v.y + 0.16 * max(v.x, v.z)), v.z * 0.94 + 0.14 * v.y);
    let d = max(box, oct) - 0.96;
    return d * min(r.x, min(r.y, r.z));
}

// Flat-bottomed, tufted Japanese woodblock pine needle cloud SDF.
fn sdPineCloud(p: vec3f, r: vec3f, seed: f32) -> f32 {
    let v = p / r;
    let len = length(vec3f(v.x, v.y - 0.12, v.z));
    let ang = v.x * 4.5 + v.z * 3.8 + seed * 9.0;
    let tufts = 0.16 * cos(ang * 2.0) * cos(v.z * 5.2 - seed * 7.0)
        + 0.12 * (noise2(v.xz * 7.5 + vec2f(seed * 13.0, v.y * 5.0)) - 0.5)
        + 0.08 * (noise2(v.xz * 21.0 + vec2f(v.y * 14.0, seed * 31.0)) - 0.5);
    let dome = len + tufts - 0.92;
    let under = (-v.y - 0.24) + 0.18 * (noise2(v.xz * 11.0 + vec2f(seed * 5.0)) - 0.5);
    return max(dome, under) * min(r.x, min(r.y, r.z)) * 0.72;
}

fn opU(a: vec2f, b: vec2f) -> vec2f {
    return select(b, a, a.x < b.x);
}

fn safeInv3(d: vec3f) -> vec3f {
    return vec3f(
        select(select(1e6, -1e6, d.x < 0.0), 1.0 / d.x, abs(d.x) > 1e-6),
        select(select(1e6, -1e6, d.y < 0.0), 1.0 / d.y, abs(d.y) > 1e-6),
        select(select(1e6, -1e6, d.z < 0.0), 1.0 / d.z, abs(d.z) > 1e-6)
    );
}

fn rayBox3(ro: vec3f, rd: vec3f, bmin: vec3f, bmax: vec3f) -> vec2f {
    let inv = safeInv3(rd);
    let t0 = (bmin - ro) * inv;
    let t1 = (bmax - ro) * inv;
    let tmin = min(t0, t1);
    let tmax = max(t0, t1);
    let enter = max(max(tmin.x, tmin.y), tmin.z);
    let leave = min(min(tmax.x, tmax.y), tmax.z);
    return vec2f(enter, leave);
}

// Shrine-local SDF in q units (q.y = 0 at waterLevel, q.z = 0 at torii plane).
// Materials: 1 island/boulders, 2 steps/kerbs, 3 stone lanterns, 4 torii, 5 rope/shide, 6 hanging lanterns, 7 island pines.
// Every culled sub-group contributes its conservative outer bounding-box distance to boundLim (matId = 0)
// so sphere tracing never oversteps a group and never treats a bound as a solid hit.
fn mapShrine(q: vec3f, phase: f32) -> vec2f {
    var res: vec2f = vec2f(10.0, 0.0);
    var boundLim: f32 = 10.0;
    let ax = abs(q.x);
    let az = abs(q.z);

    // 1. Granite island mound & chiseled coastal boulders
    let dBIsland = sdBox3(q - vec3f(0.0, 0.060, 0.0), vec3f(0.46, 0.115, 0.25));
    if (dBIsland > 0.025) {
        boundLim = min(boundLim, dBIsland);
    } else {
        let rPlan = length(vec2f(q.x / 0.408, q.z / 0.198));
        let rough = strata(q.xz * vec2f(11.0, 14.0) + vec2f(3.1, 1.7));
        let grit = noise2(q.xz * 48.0);
        let terrace = smoothstep(0.50, 0.96, rPlan);
        var shoreLift: f32 = 0.093 * (1.0 - terrace) - 0.028 * smoothstep(0.92, 1.09, rPlan);
        let padMask = smoothstep(0.42, 0.68, rPlan);
        shoreLift += padMask * (0.028 * (rough - 0.45) + 0.011 * (grit - 0.5));
        let inFlight = (1.0 - smoothstep(0.112, 0.156, ax)) * smoothstep(0.062, 0.088, az);
        let stairFloor = max(0.0, 0.091 * (1.0 - clamp((az - 0.068) / 0.130, 0.0, 1.0))) - 0.014;
        shoreLift = mix(shoreLift, min(shoreLift, stairFloor), inFlight);
        var dLand: f32 = (q.y - shoreLift) * 0.62;
        dLand = max(dLand, (rPlan - 1.035 + 0.040 * (rough - 0.5)) * 0.17);
        dLand = max(dLand, -0.028 - q.y);

        let sx = step(0.0, q.x);
        let sz = step(0.0, q.z);
        let qSeed = sx * 0.6 + sz * 0.4;
        let rNoise = 0.013 * (rough - 0.46) + 0.005 * (grit - 0.5);
        let bq = vec3f(ax, q.y, az);
        var rkC = array<vec3f, 4>(
            vec3f(0.205 + 0.016 * qSeed, 0.052 + 0.012 * sx, 0.114 - 0.012 * sz),
            vec3f(0.282 - 0.014 * sz, 0.040 + 0.010 * sz, 0.082 + 0.012 * sx),
            vec3f(0.354 + 0.010 * sx, 0.024 + 0.007 * qSeed, 0.044),
            vec3f(0.298, 0.058 + 0.010 * (1.0 - sx), 0.020 + 0.014 * qSeed)
        );
        var rkR = array<vec3f, 4>(
            vec3f(0.055, 0.044, 0.046), vec3f(0.062, 0.040, 0.052),
            vec3f(0.056, 0.032, 0.044), vec3f(0.056, 0.045, 0.048)
        );
        var rkT = array<f32, 4>(0.24 - 0.42 * sx, -0.22 + 0.38 * sz, 0.18 - 0.34 * qSeed, -0.19 + 0.35 * sx);
        var dRock: f32 = 1e6;
        for (var ri: i32 = 0; ri < 4; ri++) {
            dRock = min(dRock, sdRock3(bq - rkC[ri], rkR[ri], rkT[ri]));
        }
        dRock = dRock * 0.80 + rNoise;
        dLand = smin3(dLand, dRock, 0.008);
        res = opU(res, vec2f(dLand, 1.0));
    }

    // 2. Central stone landing, symmetric front & rear 5-step ashlar stairs, and sloped kerbs
    let dBSteps = sdBox3(q - vec3f(0.0, 0.055, 0.0), vec3f(0.205, 0.075, 0.220));
    if (dBSteps > 0.025) {
        boundLim = min(boundLim, dBSteps);
    } else {
        var dStep: f32 = sdBox3(vec3f(q.x, q.y - 0.0485, q.z), vec3f(0.118, 0.0485, 0.068));
        for (var i: i32 = 0; i < 5; i++) {
            let fi = f32(i);
            let zStart = 0.068 + 0.0256 * fi;
            let zEnd = zStart + 0.0265;
            let yTop = 0.097 - 0.0188 * fi;
            let halfW = 0.153 - 0.39 * max(0.0, yTop - 0.010);
            let di = sdBox3(
                vec3f(q.x, q.y - 0.5 * yTop, az - 0.5 * (zStart + zEnd)),
                vec3f(halfW, 0.5 * yTop, 0.5 * (zEnd - zStart))
            );
            dStep = min(dStep, di);
        }
        let flightT = clamp((az - 0.068) / 0.130, 0.0, 1.0);
        let kerbX = 0.118 + 0.035 * flightT + 0.013;
        let kerbTop = 0.104 - 0.095 * flightT;
        var dKerb: f32 = max(abs(ax - kerbX) - 0.013, max(q.y - kerbTop, max(az - 0.199, 0.061 - az)));
        dKerb = max(dKerb, -0.02 - q.y) * 0.72;
        res = opU(res, vec2f(min(dStep, dKerb), 2.0));
    }

    // 3. Twin 3D carved Toro stone lanterns flanking the front landing
    let lp = vec3f(ax - 0.229, q.y - 0.169, q.z - 0.068);
    let dBLamp = sdBox3(lp, vec3f(0.052, 0.102, 0.052));
    if (dBLamp > 0.025) {
        boundLim = min(boundLim, dBLamp);
    } else {
        let rMax = max(abs(lp.x), abs(lp.z));
        let rCyl = length(lp.xz);
        let dBase = sdBox3(lp - vec3f(0.0, -0.089, 0.0), vec3f(0.031, 0.008, 0.031));
        let bRad = 0.009 + 0.011 * smoothstep(0.041, 0.071, -lp.y);
        let dStem = max(rCyl - bRad, abs(lp.y + 0.053) - 0.034) * 0.88;
        let dSill = sdBox3(lp - vec3f(0.0, -0.023, 0.0), vec3f(0.031, 0.0052, 0.031));
        let dBox = sdBox3(lp, vec3f(0.019, 0.019, 0.019));
        let flare = 0.019 + 0.027 * exp(-59.11 * rMax) + 0.0047 * smoothstep(0.031, 0.043, rMax);
        let roofThick = 0.0059 + 0.151 * max(0.0, 0.039 - rMax);
        let dRoof = max(rMax - 0.041, abs(lp.y - flare) - roofThick) * 0.55;
        let dBall = length(lp - vec3f(0.0, 0.057, 0.0)) - 0.0091;
        let dLantern = min(min(min(dBase, dStem), dSill), min(dBox, min(dRoof, dBall)));
        res = opU(res, vec2f(dLantern, 3.0));
    }

    // 4, 5, 6. Hero 3D Ryobu vermilion torii, shimenawa rope/shide, hanging paper lanterns
    let tp = vec3f(q.x, (q.y - 0.093) * 1.111, q.z);
    let tax = abs(tp.x);
    let taz = abs(tp.z);
    let dBTorii = sdBox3(tp - vec3f(0.0, 0.225, 0.0), vec3f(0.310, 0.240, 0.090)) * 0.90;
    if (dBTorii > 0.025) {
        boundLim = min(boundLim, dBTorii);
    } else {
        let yCl = clamp(tp.y, 0.0, 0.37);
        let postX = 0.149 - 0.037 * yCl;
        let span = 0.0179 - 0.012 * yCl;
        let dPost = max(length(vec2f(tax - postX, tp.z)) - span, max(-tp.y, tp.y - 0.37)) * 0.90;
        var dFoot: f32 = sdBox3(vec3f(tax - postX, tp.y - 0.046, tp.z), vec3f(0.024, 0.037, 0.024));
        dFoot = min(dFoot, sdBox3(vec3f(tax - postX, tp.y - 0.009, tp.z), vec3f(0.032, 0.010, 0.032)));
        dFoot = min(dFoot, sdBox3(vec3f(tax - postX, tp.y - 0.083, tp.z), vec3f(0.027, 0.0035, 0.027)));
        var dNeck: f32 = sdCylY(vec3f(tax - postX, tp.y - 0.346, tp.z), 0.028, 0.009);
        dNeck = min(dNeck, sdBox3(vec3f(tax - postX, tp.y - 0.359, tp.z), vec3f(0.035, 0.006, 0.024)));
        var dTorii: f32 = min(dPost, min(dFoot, dNeck));

        let dBBrace = sdBox3(vec3f(tax - 0.162, tp.y - 0.105, tp.z), vec3f(0.062, 0.115, 0.082)) * 0.90;
        if (dBBrace > 0.025) {
            boundLim = min(boundLim, dBBrace);
        } else {
            let dForePost = sdCylY(vec3f(tax - 0.149, tp.y - 0.092, taz - 0.056), 0.0102, 0.094);
            let dForeCap = sdBox3(vec3f(tax - 0.149, tp.y - 0.189, taz - 0.056), vec3f(0.016, 0.007, 0.016));
            let dForeRail1 = sdBox3(vec3f(tax - 0.149, tp.y - 0.046, tp.z), vec3f(0.007, 0.0085, 0.064));
            let dForeRail2 = sdBox3(vec3f(tax - 0.149, tp.y - 0.131, tp.z), vec3f(0.007, 0.0085, 0.064));
            let dOutPost = sdCylY(vec3f(tax - 0.193, tp.y - 0.095, tp.z), 0.0105, 0.098);
            let dOutCap = sdBox3(vec3f(tax - 0.193, tp.y - 0.193, tp.z), vec3f(0.018, 0.0075, 0.016));
            let dInPost = sdCylY(vec3f(tax - 0.129, tp.y - 0.078, taz - 0.022), 0.0078, 0.080);
            let dInCap = sdBox3(vec3f(tax - 0.129, tp.y - 0.158, taz - 0.022), vec3f(0.013, 0.006, 0.013));
            let dSideRail1 = sdBox3(vec3f(tax - 0.163, tp.y - 0.046, tp.z), vec3f(0.047, 0.0085, 0.0085));
            let dSideRail2 = sdBox3(vec3f(tax - 0.163, tp.y - 0.131, tp.z), vec3f(0.047, 0.0085, 0.0085));
            var dBrace: f32 = min(min(dForePost, dForeCap), min(dForeRail1, dForeRail2));
            dBrace = min(dBrace, min(min(dOutPost, dOutCap), min(dInPost, dInCap)));
            dBrace = min(dBrace, min(dSideRail1, dSideRail2));
            dTorii = min(dTorii, dBrace);
        }

        let dNuki = sdBox3(vec3f(tax, tp.y - 0.290, tp.z), vec3f(0.205, 0.012, 0.0115));
        let dPlaque = sdBox3(vec3f(tax, tp.y - 0.331, tp.z), vec3f(0.026, 0.045, 0.015));
        let xCl = min(tax, 0.291);
        let curve = 0.033 * pow(max(0.0, xCl / 0.284), 3.0);
        let arch = tp.y - 0.374 - curve;
        let dShimaki = sdBox3(vec3f(tax, arch, tp.z), vec3f(0.250, 0.013, 0.0195)) * 0.85;
        let dCenter = sdBox3(vec3f(tax, arch - 0.017, tp.z), vec3f(0.053, 0.017, 0.023)) * 0.85;
        let zT = clamp(taz / 0.044, 0.0, 1.0);
        let roofH = (0.0095 + 0.0085 * xCl) * (1.0 - 0.44 * zT);
        let roofMid = 0.0185 - 0.0065 * zT;
        let dKasagi = max(tax - 0.289, max(taz - 0.044, abs(arch - roofMid) - roofH)) * 0.62;
        let roofRidge = arch - 0.029 - 0.017 * xCl;
        let dRidge = sdBox3(vec3f(tax, roofRidge, tp.z), vec3f(0.291, 0.0068, 0.013)) * 0.80;
        dTorii = min(dTorii, min(min(dNuki, dPlaque), min(min(dShimaki, dCenter), min(dKasagi, dRidge))));
        res = opU(res, vec2f(dTorii * 0.90, 4.0));

        // 5. Shimenawa rope, zigzag shide paper strips and braided straw tassels
        let dBRope = sdBox3(tp - vec3f(0.0, 0.222, 0.0), vec3f(0.148, 0.092, 0.022)) * 0.90;
        if (dBRope > 0.025) {
            boundLim = min(boundLim, dBRope);
        } else {
            let yRope = 0.222 + 2.811 * tax * tax;
            let dyRope = tp.y - yRope;
            let aRope = tp.x + 0.049 * (tp.x * 19.7) * tax * tax;
            let cord = fract(57.71 * (aRope + dyRope * 0.417));
            let wRope = 0.0085 + 0.0013 * cos(6.283185 * cord);
            let slopeInv = 1.0 / sqrt(1.0 + 31.6 * tax * tax);
            let dRope = max(tax - 0.143, length(vec2f(dyRope * slopeInv, tp.z)) - wRope) * 0.85;

            let knot = clamp(floor((tp.x + 0.019) / 0.038), -2.0, 2.0);
            let dy = tp.y - (0.222 + 2.811 * knot * knot * 0.038 * 0.038);
            let dx = tp.x - 0.038 * knot + dy * 0.23 * uniforms.breeze * sin(phase * 4.0 + knot);
            var dDrop: f32 = 10.0;
            if (abs(knot) > 0.5 && abs(knot) < 1.5) {
                let pleat = clamp(-dy * 63.0, 0.0, 4.0);
                let val = fract(pleat);
                let stripe = fract(floor(pleat) * 0.5);
                let zig = dx + (val - 0.5) * (0.011 - 0.047 * stripe);
                dDrop = sdBox3(vec3f(zig, dy + 0.031, tp.z), vec3f(0.0067, 0.026, 0.0026)) * 0.65;
            } else {
                let rTas = max(0.002, 0.002 - 0.231 * dy);
                dDrop = max(length(vec2f(dx, tp.z)) - rTas, abs(dy + 0.027) - 0.019) * 0.85;
            }
            res = opU(res, vec2f(min(dRope, dDrop) * 0.90, 5.0));
        }

        // 6. Twin swaying 3D ribbed paper lanterns (chochin) and silk tassels
        let dBChochin = sdBox3(vec3f(tax - 0.097, tp.y - 0.190, tp.z), vec3f(0.052, 0.090, 0.028)) * 0.90;
        if (dBChochin > 0.025) {
            boundLim = min(boundLim, dBChochin);
        } else {
            let side = 2.0 * step(0.0, tp.x) - 1.0;
            let turn = uniforms.breeze * (0.127 * sin(3.0 * phase + side) + 0.044 * cos(7.0 * phase + side));
            let ct = cos(turn);
            let st = sin(turn);
            let delta = vec2f(tp.x - side * 0.097, tp.y - 0.259);
            var lamp: vec2f = vec2f(delta.x * ct + delta.y * st, -delta.x * st + delta.y * ct);
            lamp.y += 0.074;
            let lp3 = vec3f(lamp.x, lamp.y, tp.z);
            let dCord = sdCylY(lp3 - vec3f(0.0, 0.046, 0.0), 0.0022, 0.029);
            let dShade = sdEllip(lp3, vec3f(0.0178, 0.0258, 0.0178));
            let dCaps = sdCylY(vec3f(lp3.x, abs(lp3.y) - 0.022, lp3.z), 0.0110, 0.0036);
            let ty = lamp.y + 0.038;
            let trail = lamp.x + 0.006 * uniforms.breeze * sin(phase * 5.0 + side + 39.0 * ty) * smoothstep(0.0, 0.016, -ty);
            let dTassel = max(length(vec2f(trail, tp.z)) - max(0.0022, 0.0034 - 0.055 * ty), abs(ty) - 0.0125) * 0.85;
            let dChochin = min(min(dCord, dShade), min(dCaps, dTassel));
            res = opU(res, vec2f(dChochin * 0.90, 6.0));
        }
    }

    // 7. Island Japanese bonsai pines flanking the torii and stone lanterns (tufted woodblock foliage)
    let dBPine = sdBox3(vec3f(ax - 0.315, q.y - 0.135, q.z + 0.020), vec3f(0.165, 0.120, 0.120));
    if (dBPine > 0.025) {
        boundLim = min(boundLim, dBPine);
    } else {
        let s = step(0.0, q.x);
        let sway = 0.0035 * uniforms.breeze * sin(3.0 * phase + 2.3 * s);
        let pq = vec3f(ax, q.y, q.z);
        var dTree: f32 = sdCap3(pq, vec3f(0.270, 0.068, -0.020), vec3f(0.315 + sway * 0.5, 0.135 - 0.010 * s, -0.014), 0.0075);
        dTree = min(dTree, sdCap3(pq, vec3f(0.315 + sway * 0.5, 0.135 - 0.010 * s, -0.014), vec3f(0.345 + sway, 0.188 - 0.014 * s, -0.016), 0.0055));
        dTree = min(dTree, sdCap3(pq, vec3f(0.315 + sway * 0.5, 0.135 - 0.010 * s, -0.014), vec3f(0.258 + sway, 0.152 - 0.008 * s, -0.028), 0.0045));
        dTree = min(dTree, sdCap3(pq, vec3f(0.335, 0.048, 0.025), vec3f(0.382 + sway, 0.122 + 0.008 * s, 0.016), 0.0065));
        var pcC = array<vec3f, 6>(
            vec3f(0.285 + sway, 0.156 - 0.010 * s, -0.022),
            vec3f(0.342 + sway, 0.194 - 0.014 * s, -0.015),
            vec3f(0.378 + sway, 0.128 + 0.008 * s, 0.015),
            vec3f(0.246 + sway, 0.124 + 0.006 * s, -0.046),
            vec3f(0.318 + sway, 0.106, -0.062),
            vec3f(0.398 + sway, 0.152 - 0.006 * s, -0.026)
        );
        var pcR = array<vec3f, 6>(
            vec3f(0.068, 0.021, 0.046), vec3f(0.062, 0.019, 0.042), vec3f(0.066, 0.020, 0.044),
            vec3f(0.056, 0.018, 0.040), vec3f(0.058, 0.018, 0.042), vec3f(0.050, 0.016, 0.036)
        );
        var pcS = array<f32, 6>(1.1 + s, 2.3 + s, 3.7 + s, 5.1 + s, 6.4 + s, 8.2 + s);
        var dPad: f32 = 1e6;
        for (var pi: i32 = 0; pi < 6; pi++) {
            dPad = min(dPad, sdPineCloud(pq - pcC[pi], pcR[pi], pcS[pi]));
        }
        dTree = min(dTree, dPad);
        res = opU(res, vec2f(dTree, 7.0));
    }

    if (boundLim < res.x) { return vec2f(boundLim, 0.0); }
    return res;
}

// Right headland + 5-tier pagoda SDF in h units (h.y = 0 at waterLevel, shifted by -0.047 so pagoda aligns with rest at Z=-6.2).
// Materials: 8 headland bluff/boulders, 9 headland pines, 10 5-tier pagoda & spire.
fn mapHeadland(h: vec3f, phase: f32) -> vec2f {
    var res: vec2f = vec2f(10.0, 0.0);
    var boundLim: f32 = 10.0;
    let ax = abs(h.x);
    let az = abs(h.z);

    // 8. Rocky headland bluff & folded granite shore boulders (compact footprint clears orbit135)
    let dBBluff = sdBox3(h - vec3f(0.0, 0.090, 0.0), vec3f(0.41, 0.135, 0.30));
    if (dBBluff > 0.025) {
        boundLim = min(boundLim, dBBluff);
    } else {
        let rxScale = select(0.375, 0.320, h.x < 0.0);
        let rH = length(vec2f(h.x / rxScale, h.z / 0.255));
        let fog = strata(h.xz * vec2f(8.5, 11.0) + vec2f(1.4, 2.7));
        let gr = strata(h.xz * vec2f(16.0, 18.0));
        let summit = smoothstep(0.32, 0.96, rH);
        var cliff: f32 = 0.162 * (1.0 - summit) - 0.032 * smoothstep(0.92, 1.12, rH);
        cliff += 0.052 * max(h.x, 0.0) * (1.0 - smoothstep(0.55, 1.02, rH));
        let ledgeMask = smoothstep(0.28, 0.56, rH);
        cliff += ledgeMask * (0.042 * (gr - 0.48) + 0.020 * (fog - 0.5));
        var dBluff: f32 = (h.y - cliff) * 0.58;
        dBluff = max(dBluff, (rH - 1.04 + 0.045 * (gr - 0.5)) * 0.20);
        dBluff = max(dBluff, -0.03 - h.y);

        let qSeed = step(0.0, h.x) * 0.5 + step(0.0, h.z) * 0.25;
        let xCap = select(0.96, 0.80, h.x < 0.0);
        let bh = vec3f(ax, h.y, az);
        var hkC = array<vec3f, 4>(
            vec3f(0.135 * xCap, 0.090 + 0.012 * qSeed, 0.115),
            vec3f(0.215 * xCap, 0.052 + 0.010 * qSeed, 0.088),
            vec3f(0.280 * xCap, 0.022, 0.045),
            vec3f(0.170 * xCap, 0.070, 0.024)
        );
        var hkR = array<vec3f, 4>(
            vec3f(0.074, 0.056, 0.064), vec3f(0.078, 0.050, 0.066),
            vec3f(0.070, 0.040, 0.058), vec3f(0.070, 0.052, 0.062)
        );
        var hkT = array<f32, 4>(0.20 - 0.35 * qSeed, -0.18 + 0.32 * qSeed, 0.15, -0.22);
        var dRock: f32 = 1e6;
        for (var ri: i32 = 0; ri < 4; ri++) {
            dRock = min(dRock, sdRock3(bh - hkC[ri], hkR[ri], hkT[ri]));
        }
        dRock = dRock * 0.78 + 0.012 * (gr - 0.48);
        dBluff = smin3(dBluff, dRock, 0.014);
        res = opU(res, vec2f(dBluff, 8.0));
    }

    // 9. Headland Japanese pines perched on the rocky shoulders (tufted woodblock foliage)
    let dBHPine = sdBox3(vec3f(ax - 0.205, h.y - 0.135, h.z), vec3f(0.180, 0.120, 0.190));
    if (dBHPine > 0.025) {
        boundLim = min(boundLim, dBHPine);
    } else {
        let s = step(0.0, h.x);
        let sway = 0.004 * uniforms.breeze * sin(3.0 * phase + 1.9 * s + 1.1);
        let xMul = select(0.96, 0.78, h.x < 0.0);
        let ph = vec3f(ax, h.y, h.z);
        var dPine: f32 = sdCap3(ph, vec3f(0.155 * xMul, 0.105, 0.095), vec3f(0.190 * xMul + sway, 0.175, 0.100), 0.008);
        dPine = min(dPine, sdCap3(ph, vec3f(0.235 * xMul, 0.060, 0.055), vec3f(0.270 * xMul + sway, 0.125, 0.050), 0.007));
        var hpC = array<vec3f, 4>(
            vec3f(0.180 * xMul + sway, 0.170 + 0.015 * s, 0.090),
            vec3f(0.255 * xMul + sway, 0.120 + 0.018 * s, 0.055),
            vec3f(0.155 * xMul + sway, 0.148 + 0.010 * s, -0.098),
            vec3f(0.225 * xMul + sway, 0.098 + 0.012 * s, -0.072)
        );
        var hpR = array<vec3f, 4>(
            vec3f(0.068, 0.022, 0.048), vec3f(0.072, 0.023, 0.050),
            vec3f(0.066, 0.021, 0.048), vec3f(0.068, 0.021, 0.046)
        );
        var hpS = array<f32, 4>(1.7 + s, 3.2 + s, 4.8 + s, 6.1 + s);
        var dPad: f32 = 1e6;
        for (var pi: i32 = 0; pi < 4; pi++) {
            dPad = min(dPad, sdPineCloud(ph - hpC[pi], hpR[pi], hpS[pi]));
        }
        dPine = min(dPine, dPad);
        res = opU(res, vec2f(dPine, 9.0));
    }

    // 10. True 3D 5-tier Gojunoto pagoda and ringed bronze sorin spire (y shifted by -0.047)
    let dBPag = sdBox3(h - vec3f(0.0, 0.345, 0.0), vec3f(0.135, 0.225, 0.135));
    if (dBPag > 0.025) {
        boundLim = min(boundLim, dBPag);
    } else {
        let py = h.y + 0.047;
        let rMax = max(ax, az);
        let rMin = min(ax, az);
        let rCyl = length(h.xz);
        var dPag: f32 = sdBox3(vec3f(h.x, py - 0.198, h.z), vec3f(0.056, 0.020, 0.056));

        for (var i: i32 = 0; i < 5; i++) {
            let k = f32(i);
            let dy = py - 0.237 - 0.047 * k;
            if (dy < -0.068 || dy > 0.058) {
                boundLim = min(boundLim, max(-0.068 - dy, dy - 0.058));
                continue;
            }
            let w = 0.113 - 0.0097 * k;
            let dWall = sdBox3(vec3f(h.x, dy + 0.021, h.z), vec3f(0.391 * w, 0.032, 0.391 * w));
            let dRail = sdBox3(vec3f(h.x, dy + 0.027, h.z), vec3f(0.478 * w, 0.0085, 0.478 * w));
            let a = clamp(rMax / w, 0.0, 1.25);
            let cLift = 0.0075 * (rMin / w) * (rMin / w) * a * a;
            let peak = (0.017 + 0.023 * step(3.5, k)) * exp(-a * 2.31) + 0.017 * a * a * a * a + cLift;
            let rib = dy - peak;
            let thick = max(0.0045, 0.0145 - 0.009 * a);
            let dEave = max(rMax - w, abs(rib) - thick) * 0.56;
            let bp = vec3f(ax - w * 0.911, dy + 0.006, az - w * 0.911);
            let dBell = min(sdCylY(bp - vec3f(0.0, 0.004, 0.0), 0.0022, 0.009), length(bp + vec3f(0.0, 0.006, 0.0)) - 0.0036);
            dPag = min(dPag, min(min(dWall, dRail), min(dEave, dBell)));
        }

        // Ringed bronze sorin spire & copper jewel finial guarded conservatively by dBSpire
        let dBSpire = sdBox3(vec3f(h.x, py - 0.525, h.z), vec3f(0.018, 0.068, 0.018));
        if (dBSpire > 0.025) {
            boundLim = min(boundLim, dBSpire);
        } else {
            let z = py - 0.469;
            let dMast = max(rCyl - 0.0028, abs(z - 0.052) - 0.062);
            let ringR = max(0.0030, 0.0115 - 0.083 * clamp(z, 0.0, 0.105));
            let ringMod = 0.0026 * cos(z * 697.43);
            let dRings = max(rCyl - (ringR + ringMod * 0.4), max(0.010 - z, z - 0.102)) * 0.72;
            let dFinial = length(vec3f(h.x, z - 0.114, h.z)) - 0.0048;
            dPag = min(dPag, min(dMast, min(dRings, dFinial)));
        }
        res = opU(res, vec2f(dPag, 10.0));
    }

    if (boundLim < res.x) { return vec2f(boundLim, 0.0); }
    return res;
}

fn normalShrine(q: vec3f, phase: f32, e: f32) -> vec3f {
    var offs = array<vec3f, 4>(
        vec3f(1.0, -1.0, -1.0),
        vec3f(-1.0, -1.0, 1.0),
        vec3f(-1.0, 1.0, -1.0),
        vec3f(1.0, 1.0, 1.0)
    );
    var acc: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 4; i++) {
        let o = offs[i];
        acc += o * mapShrine(q + o * e, phase).x;
    }
    return normalize(acc + vec3f(1e-6));
}

fn normalHeadland(h: vec3f, phase: f32, e: f32) -> vec3f {
    var offs = array<vec3f, 4>(
        vec3f(1.0, -1.0, -1.0),
        vec3f(-1.0, -1.0, 1.0),
        vec3f(-1.0, 1.0, -1.0),
        vec3f(1.0, 1.0, 1.0)
    );
    var acc: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 4; i++) {
        let o = offs[i];
        acc += o * mapHeadland(h + o * e, phase).x;
    }
    return normalize(acc + vec3f(1e-6));
}

fn marchShrine(roW: vec3f, rdW: vec3f, origin: vec3f, invScale: f32, tMin: f32, tMax: f32, phase: f32) -> vec2f {
    let ro = (roW - origin) * invScale;
    let rd = rdW * invScale;
    let box = rayBox3(ro, rd, vec3f(-0.50, -0.03, -0.30), vec3f(0.50, 0.54, 0.30));
    let t0 = max(tMin, box.x);
    let t1 = min(tMax, box.y);
    if (t0 >= t1) { return vec2f(-1.0, 0.0); }
    var t: f32 = t0;
    let scale = 1.0 / invScale;
    for (var i: i32 = 0; i < 96; i++) {
        let q = ro + rd * t;
        let h = mapShrine(q, phase);
        let dW = h.x * scale;
        let eps = max(0.0006, 0.00075 * t);
        if (h.y > 0.5 && dW < eps) { return vec2f(t, h.y); }
        let minStep = select(max(0.015, eps * 4.0), eps * 0.65, h.y > 0.5);
        t += max(dW, minStep);
        if (t > t1) { break; }
    }
    return vec2f(-1.0, 0.0);
}

// Face the pagoda across the lake. Compensate for the slant of the
// original sight line so the eaves keep their printed width.
fn pagodaFrame(p: vec3f, origin: vec3f) -> vec3f {
    let slope = origin.x/(5.0-origin.z);
    return vec3f(p.x+slope*p.z,p.y,p.z-slope*p.x);
}

fn marchHeadland(roW: vec3f, rdW: vec3f, origin: vec3f, invScale: f32, tMin: f32, tMax: f32, phase: f32) -> vec2f {
    let ro = pagodaFrame(roW - origin,origin) * invScale;
    let rd = pagodaFrame(rdW,origin) * invScale;
    let box = rayBox3(ro, rd, vec3f(-0.44, -0.03, -0.34), vec3f(0.44, 0.58, 0.34));
    let t0 = max(tMin, box.x);
    let t1 = min(tMax, box.y);
    if (t0 >= t1) { return vec2f(-1.0, 0.0); }
    var t: f32 = t0;
    let scale = 1.0 / (invScale*length(pagodaFrame(vec3f(1.0,0.0,0.0),origin)));
    for (var i: i32 = 0; i < 96; i++) {
        let h = ro + rd * t;
        let m = mapHeadland(h, phase);
        let dW = m.x * scale;
        let eps = max(0.0008, 0.00085 * t);
        if (m.y > 0.5 && dW < eps) { return vec2f(t, m.y); }
        let minStep = select(max(0.020, eps * 4.0), eps * 0.65, m.y > 0.5);
        t += max(dW, minStep);
        if (t > t1) { break; }
    }
    return vec2f(-1.0, 0.0);
}

fn shadeShrineHit(q: vec3f, ray: vec3f, tAA: f32, matId: f32, localScale: f32, phase: f32) -> vec3f {
    let px = max(0.0006, 0.0014 * tAA / localScale);
    let n = normalShrine(q, phase, max(0.0005, 0.0010 * tAA / localScale));
    let keyDir = normalize(vec3f(0.30, 0.75, 0.59));
    let sunBack = normalize(vec3f(0.02, 0.34, -0.94));
    let tone = 0.78 + 0.25 * smoothstep(-0.35, 0.65, dot(n, keyDir));
    let fresnel = abs(dot(n, -ray));
    let rim = pow(max(0.0, 1.0 - fresnel), 2.2) * max(0.0, dot(n, sunBack));
    let inkSil = (1.0 - smoothstep(0.10, 0.25, fresnel)) * smoothstep(0.12, 0.42, 1.0 - abs(n.y));
    let dark = vec3f(0.113, 0.099, 0.071);
    var col: vec3f = vec3f(0.5);

    if (matId < 1.5) {
        let rough = strata(q.xz * vec2f(11.0, 14.0) + vec2f(3.1, 1.7));
        let grit = noise2(q.xz * 72.0 + vec2f(q.y * 41.0, 0.0));
        let facet = smoothstep(-0.15, 0.52, n.y + 0.48 * (rough - 0.48));
        var granite: vec3f = mix(vec3f(0.229, 0.237, 0.199), vec3f(0.763, 0.671, 0.547), facet);
        granite *= 0.72 + 0.36 * rough + 0.16 * grit;
        let mossMask = smoothstep(0.32, 0.74, n.y) * smoothstep(0.38, 0.76, rough + 0.35 * (grit - 0.5));
        let moss = mix(vec3f(0.179, 0.203, 0.113), vec3f(0.563, 0.571, 0.316), smoothstep(0.20, 0.75, rough));
        col = mix(granite, moss, 0.76 * mossMask);
        let seam = abs(strata(q.xz * vec2f(15.0, 19.0) + vec2f(q.y * 13.0, 4.7)) - 0.51);
        col *= 1.0 - 0.56 * stroke(seam, 0.018, px * 16.0);
        col *= mix(0.65, 1.0, smoothstep(0.0, 0.018, q.y));
        col = mix(col * tone, dark, 0.76 * inkSil);
    } else if (matId < 2.5) {
        let ax = abs(q.x);
        let az = abs(q.z);
        let rough = strata(q.xz * vec2f(12.0, 16.0));
        let grit = noise2(q.xz * 120.0 + vec2f(q.y * 90.0, 0.0));
        let flightT = clamp((az - 0.068) / 0.130, 0.0, 1.0);
        let kerbX = 0.118 + 0.035 * flightT;
        let ashlar = 0.21 * rough + 0.12 * grit;
        if (ax > kerbX && az > 0.062) {
            col = (vec3f(0.417, 0.397, 0.317) + vec3f(ashlar - 0.08)) * tone;
            let innerEdge = stroke(abs(ax - kerbX - 0.004), 0.0025, px);
            col = mix(col, vec3f(0.907, 0.813, 0.641), 0.65 * innerEdge * smoothstep(0.4, 0.8, n.y));
            col = mix(col, dark, 0.55 * inkSil);
        } else {
            let stepId = clamp(floor((az - 0.068) / 0.0256), 0.0, 4.0);
            let gap = abs(fract((q.x + 0.002 * (rough - 0.5)) * (8.131 + stepId * 0.57) + 0.417 * stepId) - 0.5);
            let riserShade = mix(0.70, 1.0, smoothstep(0.25, 0.75, n.y));
            col = (vec3f(0.537, 0.468, 0.357) + vec3f(ashlar)) * riserShade * tone;
            col *= 1.0 - 0.58 * stroke(gap, 0.008, px * 9.0);
            let treadEdge = abs(fract(max(0.0, az - 0.068) / 0.0256) - 0.5);
            if (az > 0.068) {
                col *= 1.0 - 0.45 * stroke(0.5 - treadEdge, 0.045, px * 32.0);
                col += vec3f(0.11 * stroke(abs(treadEdge - 0.42), 0.035, px * 28.0) * smoothstep(0.5, 0.9, n.y));
            } else {
                let crossJ = abs(fract(az * 42.0) - 0.5);
                col *= 1.0 - 0.32 * stroke(crossJ, 0.035, px * 35.0);
            }
            col *= mix(0.72, 1.0, smoothstep(0.0, 0.015, q.y));
        }
    } else if (matId < 3.5) {
        let lp = vec3f(abs(q.x) - 0.229, q.y - 0.169, q.z - 0.068);
        let grainLine = noise2(vec2f(lp.x + lp.z, lp.y) * 195.0);
        col = (vec3f(0.321, 0.301, 0.243) + vec3f(0.23 * grainLine)) * tone;
        let rMax = max(abs(lp.x), abs(lp.z));
        if (abs(lp.y) < 0.0165 && rMax > 0.016 && abs(n.y) < 0.5) {
            let faceU = select(abs(lp.x), abs(lp.z), abs(lp.x) > abs(lp.z));
            let frame = bar(vec2f(faceU, lp.y), vec2f(0.014, 0.014), px);
            col = mix(col, dark, frame);
            let slit = bar(vec2f(faceU - 0.0053, lp.y), vec2f(0.0043, 0.011), px);
            let warmth = vec3f(1.0, 0.71 + 0.09 * cos(phase * 7.0 + 13.0 * q.x), 0.209);
            col = mix(col, warmth, slit);
        } else {
            let spill = exp(-620.0 * dot(lp, lp)) * (1.0 - smoothstep(0.0, 0.025, abs(lp.y) - 0.012));
            col += vec3f(0.45, 0.22, 0.05) * spill;
        }
        col = mix(col, dark, 0.72 * inkSil);
    } else if (matId < 4.5) {
        let tp = vec3f(q.x, (q.y - 0.093) * 1.111, q.z);
        let tax = abs(tp.x);
        let taz = abs(tp.z);
        let red = vec3f(0.779, 0.311, 0.197);
        let umber = vec3f(0.417, 0.131, 0.071);
        let black = vec3f(0.151, 0.141, 0.119);
        let gold = vec3f(0.96, 0.674, 0.295);
        let celadon = vec3f(0.239, 0.301, 0.267);
        let tileTint = vec3f(0.291, 0.331, 0.273);

        let xCl = min(tax, 0.291);
        let curve = 0.033 * pow(max(0.0, xCl / 0.284), 3.0);
        let arch = tp.y - 0.374 - curve;
        let postX = 0.149 - 0.037 * clamp(tp.y, 0.0, 0.37);
        let woodGrain = 0.86 + 0.22 * noise2(vec2f((tp.x + tp.z) * 420.0, tp.y * 13.0));
        col = mix(umber, red, smoothstep(-0.45, 0.55, dot(n, keyDir))) * woodGrain;

        if (arch > -0.016) {
            let roofRidge = arch - 0.029 - 0.017 * xCl;
            if (roofRidge > -0.004 && taz < 0.015) {
                col = celadon * tone;
                col = mix(col, black, stroke(abs(roofRidge - 0.0055), 0.0022, px));
                col = mix(col, gold, 0.62 * stroke(abs(roofRidge + 0.002), 0.0014, px));
            } else if (arch > 0.006 || taz > 0.0205 || tax > 0.252) {
                col = black * (0.9 + 0.2 * tone);
                let rib = sin(tax * 377.0);
                let tile = smoothstep(0.45, 0.85, rib) * smoothstep(0.0, 0.4, n.y + 0.5);
                col = mix(col, tileTint, tile * 0.85);
                if (tax < 0.054 && abs(arch - 0.016) < 0.016 && taz < 0.024) {
                    let inner = bar(vec2f(tax, arch - 0.016), vec2f(0.048, 0.010), px);
                    col = mix(black, red * tone, inner);
                }
                col = mix(col, gold, 0.85 * stroke(abs(tax - 0.268), 0.0025, px));
                col = mix(col, gold, 0.72 * stroke(abs(arch - 0.028 - 0.016 * xCl), 0.0015, px));
            } else {
                col = red * tone;
                let scallop = length(vec2f((fract(tax * 63.0) - 0.5) / 63.0, arch + 0.001));
                let lip = bar(vec2f(tax, arch + 0.006), vec2f(0.25, 0.006), px);
                col = mix(col, umber, 0.80 * lip);
                col = mix(col, gold, 0.42 * lip * stroke(abs(scallop - 0.0063), 0.0009, px));
            }
        } else if (tax < 0.028 && tp.y > 0.283 && tp.y < 0.378) {
            let inFrame = bar(vec2f(tax, tp.y - 0.331), vec2f(0.0255, 0.0445), px);
            let innerField = bar(vec2f(tax, tp.y - 0.331), vec2f(0.0215, 0.0405), px);
            col = mix(black, gold, max(0.0, inFrame - innerField));
            let seal = vec2f(tp.x, tp.y - 0.328);
            if (length(seal) < 0.023 && abs(n.z) > 0.5) {
                var blossom: f32 = abs(length(seal) - 0.017);
                if (tp.z > 0.0) {
                    for (var i: i32 = 0; i < 5; i++) {
                        let a = 1.25663706 * f32(i);
                        blossom = min(blossom, length(seal - 0.0072 * vec2f(sin(a), cos(a))) - 0.0030);
                    }
                }
                col = mix(col, gold, stroke(blossom, 0.0012, px));
            }
        } else if (abs(tp.y - 0.290) < 0.014 && tax < 0.208) {
            col = mix(umber, red, smoothstep(-0.3, 0.3, n.y + 0.4)) * tone;
            col = mix(col, black, stroke(abs(tax - 0.192), 0.0055, px));
            col = mix(col, gold, stroke(length(vec2f(tax - 0.146, tp.y - 0.292)), 0.0044, px));
        } else {
            if (abs(tax - postX) < 0.036 && taz < 0.035) {
                if (tp.y < 0.088) {
                    col = black * (0.9 + 0.2 * tone);
                    let metal = max(stroke(abs(tp.y - 0.077), 0.0038, px), stroke(abs(tp.y - 0.019), 0.0016, px));
                    col = mix(col, vec3f(0.74, 0.391, 0.134), metal);
                    let studU = select(tp.z, tax - postX, abs(n.z) > abs(n.x));
                    col = mix(col, gold, stroke(length(vec2f(studU, tp.y - 0.050)), 0.0038, px));
                } else if (abs(tp.y - 0.091) < 0.0025) {
                    col = gold;
                } else if (tp.y > 0.336 && tp.y < 0.355) {
                    col = black;
                } else if (tp.y >= 0.355) {
                    col = umber * tone;
                }
            } else {
                if (tp.y > 0.181 && (abs(tax - 0.193) < 0.022 || taz > 0.038)) {
                    col = black;
                    col = mix(col, gold, stroke(abs(tp.y - 0.186), 0.0014, px));
                } else if (tp.y > 0.151 && abs(tax - 0.129) < 0.016) {
                    col = black;
                }
            }
        }
        col += vec3f(0.28, 0.11, 0.05) * rim;
        col = mix(col, dark, 0.68 * inkSil);
    } else if (matId < 5.5) {
        let tp = vec3f(q.x, (q.y - 0.093) * 1.111, q.z);
        let tax = abs(tp.x);
        let yRope = 0.222 + 2.811 * tax * tax;
        let dyRope = tp.y - yRope;
        let aRope = tp.x + 0.049 * (tp.x * 19.7) * tax * tax;
        let cord = fract(57.71 * (aRope + dyRope * 0.417));
        let flax = 0.377 + 0.411 * cos(4.71 * (cord - 0.417)) + 0.13 * cos(dyRope * 411.0);
        let straw = mix(vec3f(0.417, 0.237, 0.107), vec3f(0.997, 0.871, 0.579), flax);
        if (dyRope > -0.012) {
            col = straw * tone;
        } else {
            let knot = clamp(floor((tp.x + 0.019) / 0.038), -2.0, 2.0);
            let dy = tp.y - (0.222 + 2.811 * knot * knot * 0.038 * 0.038);
            if (abs(knot) > 0.5 && abs(knot) < 1.5) {
                let pleat = clamp(-dy * 63.0, 0.0, 4.0);
                let val = fract(pleat);
                let stripe = fract(floor(pleat) * 0.5);
                col = mix(vec3f(0.997, 0.967, 0.871), vec3f(0.717, 0.691, 0.577), stripe + 0.331 * val) * (0.85 + 0.18 * tone);
            } else {
                col = straw * tone;
                col = mix(col, vec3f(0.417, 0.131, 0.071), stroke(abs(dy + 0.015), 0.0028, px));
            }
        }
        col = mix(col, dark, 0.72 * inkSil);
    } else if (matId < 6.5) {
        let tp = vec3f(q.x, (q.y - 0.093) * 1.111, q.z);
        let side = 2.0 * step(0.0, tp.x) - 1.0;
        let turn = uniforms.breeze * (0.127 * sin(3.0 * phase + side) + 0.044 * cos(7.0 * phase + side));
        let ct = cos(turn);
        let st = sin(turn);
        let delta = vec2f(tp.x - side * 0.097, tp.y - 0.259);
        var lamp: vec2f = vec2f(delta.x * ct + delta.y * st, -delta.x * st + delta.y * ct);
        lamp.y += 0.074;
        let red = vec3f(0.779, 0.311, 0.197);
        let black = vec3f(0.151, 0.141, 0.119);
        let gold = vec3f(0.96, 0.674, 0.295);
        if (lamp.y > 0.025) {
            col = black;
            col = mix(col, gold, stroke(abs(lamp.y - 0.064), 0.004, px));
        } else if (lamp.y < -0.026) {
            col = red * tone;
            col = mix(col, gold, stroke(abs(lamp.y + 0.029), 0.0032, px));
        } else if (abs(abs(lamp.y) - 0.022) < 0.0038) {
            col = black;
            col = mix(col, gold, stroke(abs(abs(lamp.y) - 0.023), 0.0012, px));
        } else {
            let shine = 1.0 - smoothstep(0.004, 0.018, length(vec2f(lamp.x, lamp.y * 0.62)));
            let reeds = cos(lamp.y * 1000.0 + 3.0 * (lamp.x * lamp.x + tp.z * tp.z) * 1530.0);
            col = mix(red, vec3f(1.0, 0.76, 0.31), 0.18 + 0.72 * shine) * (0.90 + 0.09 * reeds);
        }
        col = mix(col, dark, 0.78 * inkSil);
    } else {
        let clump = strata(q.xz * 48.0 + vec2f(q.y * 65.0, 2.3));
        let needle = noise2(q.xz * 210.0 + vec2f(q.y * 280.0, 0.0));
        let crownLift = smoothstep(0.06, 0.19, q.y) * smoothstep(-0.15, 0.65, n.y);
        let tuft = smoothstep(0.28, 0.72, clump * 0.65 + needle * 0.45);
        col = mix(vec3f(0.095, 0.118, 0.058), vec3f(0.455, 0.472, 0.255), crownLift * tuft);
        col *= 0.80 + 0.28 * needle;
        if (q.y < 0.12 && abs(n.y) < 0.55) {
            col = mix(col, vec3f(0.18, 0.13, 0.09), 0.72);
        }
        col = mix(col * tone, dark, 0.82 * inkSil);
    }

    let distMist = 0.32 * smoothstep(18.0, 62.0, tAA);
    col = mix(col, vec3f(0.89, 0.85, 0.74), distMist);
    return col;
}

fn shadeHeadlandHit(h: vec3f, ray: vec3f, tAA: f32, matId: f32, localScale: f32, phase: f32) -> vec3f {
    let px = max(0.0005, 0.0013 * tAA / localScale);
    let n = normalHeadland(h, phase, max(0.0006, 0.0011 * tAA / localScale));
    let keyDir = normalize(vec3f(0.30, 0.75, 0.59));
    let sunBack = normalize(vec3f(0.02, 0.34, -0.94));
    let tone = 0.77 + 0.26 * smoothstep(-0.35, 0.65, dot(n, keyDir));
    let fresnel = abs(dot(n, -ray));
    let rim = pow(max(0.0, 1.0 - fresnel), 2.2) * max(0.0, dot(n, sunBack));
    let inkSil = (1.0 - smoothstep(0.10, 0.25, fresnel)) * smoothstep(0.12, 0.42, 1.0 - abs(n.y));
    let dark = vec3f(0.113, 0.099, 0.071);
    let slate = vec3f(0.207, 0.249, 0.217);
    var col: vec3f = vec3f(0.5);

    if (matId < 8.5) {
        let fog = strata(h.xz * vec2f(9.11, 14.0));
        let gr = strata(h.xz * vec2f(17.3, 21.1));
        let wash = strata(h.xz * vec2f(48.0, 32.0) + vec2f(0.67 * gr, h.y * 19.0));
        let slope = 0.41 * gr + 0.22 * wash + 0.31 * fog;
        var verdure: vec3f = mix(slate, vec3f(0.713, 0.679, 0.441), smoothstep(0.23, 0.68, slope));
        let terrace = smoothstep(0.31, 0.69, gr + 0.23 * (wash - 0.43));
        verdure = mix(verdure, vec3f(0.739, 0.647, 0.517), 0.65 * terrace * smoothstep(0.06, 0.24, length(h.xz)));
        verdure *= 0.74 + 0.38 * wash;
        if (h.z > 0.04 && h.y > 0.012 && h.y < 0.165) {
            let route = h.x + 0.019 + 0.043 * sin(47.1 * h.y) + 0.017 * (gr - 0.49);
            let pathMask = stroke(abs(route), 0.014 + 0.022 * h.y, 0.008) * smoothstep(0.015, 0.07, h.y);
            let tread = abs(fract(h.y * 111.0 + 0.31 * gr) - 0.5);
            let trail = vec3f(0.719, 0.627, 0.49) * (0.59 + 0.45 * wash + 0.17 * smoothstep(0.21, 0.31, tread));
            verdure = mix(verdure, trail, pathMask);
        }
        col = verdure * tone;
        col *= mix(0.68, 1.0, smoothstep(0.0, 0.022, h.y));
        col = mix(col, dark, 0.62 * inkSil);
    } else if (matId < 9.5) {
        let clump = strata(h.xz * 42.0 + vec2f(h.y * 58.0, 1.9));
        let needle = noise2(h.xz * 180.0 + vec2f(h.y * 230.0, 0.0));
        let crownLift = smoothstep(0.06, 0.20, h.y) * smoothstep(-0.15, 0.65, n.y);
        let tuft = smoothstep(0.28, 0.72, clump * 0.65 + needle * 0.45);
        col = mix(vec3f(0.115, 0.145, 0.078), vec3f(0.395, 0.415, 0.235), crownLift * tuft);
        col *= 0.80 + 0.28 * needle;
        col = mix(col * tone, dark, 0.80 * inkSil);
    } else {
        let py = h.y + 0.047;
        let copper = vec3f(0.697, 0.457, 0.271);
        let shade = vec3f(0.311, 0.181, 0.119);
        let ax = abs(h.x);
        let az = abs(h.z);
        let rMax = max(ax, az);
        let rCyl = length(h.xz);
        if (py > 0.464 && rCyl < 0.016) {
            let z = py - 0.469;
            col = shade * tone;
            col = mix(col, copper, stroke(abs(z - 0.114), 0.006, px));
            col = mix(col, copper, 0.45 * smoothstep(0.3, 0.8, cos(z * 697.43)));
        } else if (py < 0.208) {
            col = vec3f(0.41, 0.38, 0.31) * tone;
        } else {
            let rMin = min(ax, az);
            var bestK: f32 = 0.0;
            var bestD: f32 = 10.0;
            for (var i: i32 = 0; i < 5; i++) {
                let fi = f32(i);
                let dyi = py - 0.237 - 0.047 * fi;
                if (dyi < -0.068 || dyi > 0.058) { continue; }
                let wi = 0.113 - 0.0097 * fi;
                let ai = clamp(rMax / wi, 0.0, 1.25);
                let cLifti = 0.0075 * (rMin / wi) * (rMin / wi) * ai * ai;
                let peaki = (0.017 + 0.023 * step(3.5, fi)) * exp(-ai * 2.31) + 0.017 * ai * ai * ai * ai + cLifti;
                let thicki = max(0.0045, 0.0145 - 0.009 * ai);
                var di: f32 = min(
                    sdBox3(vec3f(h.x, dyi + 0.021, h.z), vec3f(0.391 * wi, 0.032, 0.391 * wi)),
                    sdBox3(vec3f(h.x, dyi + 0.027, h.z), vec3f(0.478 * wi, 0.0085, 0.478 * wi))
                );
                di = min(di, max(rMax - wi, abs(dyi - peaki) - thicki) * 0.56);
                let bpi = vec3f(ax - wi * 0.911, dyi + 0.006, az - wi * 0.911);
                di = min(di, min(sdCylY(bpi - vec3f(0.0, 0.004, 0.0), 0.0022, 0.009), length(bpi + vec3f(0.0, 0.006, 0.0)) - 0.0036));
                if (di < bestD) {
                    bestD = di;
                    bestK = fi;
                }
            }
            let k = bestK;
            let dy = py - 0.237 - 0.047 * k;
            let w = 0.113 - 0.0097 * k;
            let a = clamp(rMax / w, 0.0, 1.2);
            let cLift = 0.0075 * (rMin / w) * (rMin / w) * a * a;
            let peak = (0.017 + 0.023 * step(3.5, k)) * exp(-a * 2.31) + 0.017 * a * a * a * a + cLift;
            let rib = dy - peak;
            let thick = max(0.0045, 0.0145 - 0.009 * a);
            if (rMax > w * 0.82 && dy < 0.014) {
                col = mix(shade, copper, smoothstep(-0.004, 0.004, -dy - 0.006)) * tone;
            } else if (abs(rib) < thick + 0.004 && rMax > 0.36 * w) {
                let faceU = select(h.x, h.z, ax > az);
                let tiles = abs(fract(faceU * 117.0) - 0.5);
                col = mix(slate, vec3f(0.431, 0.471, 0.411), 0.39 + tiles) * tone;
                col = mix(col, copper, 0.78 * stroke(abs(rib + thick - 0.001), 0.0016, px));
                col = mix(col, shade, 0.55 * stroke(abs(rMax - w), 0.003, px));
            } else {
                col = shade * tone;
                let faceCoord = select(h.x, h.z, ax > az);
                let faceId = select(select(3.0, 0.0, h.z > 0.0), select(2.0, 1.0, h.x > 0.0), ax > az);
                let column = faceCoord * 3.47 / w;
                let bay = abs(fract(column) - 0.5);
                var lit: f32 = bar(vec2f(abs(faceCoord), dy + 0.029), vec2f(0.337 * w, 0.0125), px);
                lit *= stroke(bay, 0.36, px * 3.2 / w) * smoothstep(0.35, 0.75, 1.0 - abs(n.y));
                let cell = hashCell(vec2i(vec2f(floor(column) + 24.0 + 7.0 * faceId, k + 7.0)));
                lit *= 0.613 + 0.297 * cell + 0.087 * sin(phase * 2.0 + cell * 31.0);
                if (rMax < 0.43 * w) {
                    col = mix(col, vec3f(1.0, 0.801, 0.511), lit);
                } else {
                    col = mix(col, copper, stroke(abs(dy + 0.019), 0.0016, px));
                }
            }
        }
        col += vec3f(0.22, 0.10, 0.05) * rim;
        col = mix(col, dark, 0.66 * inkSil);
    }

    let distMist = 0.35 * smoothstep(18.0, 62.0, tAA);
    col = mix(col, vec3f(0.89, 0.85, 0.74), distMist);
    return col;
}

// Trace both assemblies, returning vec3f(tHit, matId, assemblyId: 1=shrine 2=headland).
fn traceAssemblies(
    roW: vec3f, rdW: vec3f,
    shrineOrg: vec3f, invShrineS: f32,
    isleOrg: vec3f, invIsleS: f32,
    tMin: f32, tMax: f32, phase: f32
) -> vec3f {
    let hS = marchShrine(roW, rdW, shrineOrg, invShrineS, tMin, tMax, phase);
    let bestT = select(tMax, hS.x, hS.x > 0.0);
    let hH = marchHeadland(roW, rdW, isleOrg, invIsleS, tMin, bestT, phase);
    if (hH.x > 0.0 && (hS.x < 0.0 || hH.x < hS.x)) {
        return vec3f(hH.x, hH.y, 2.0);
    }
    if (hS.x > 0.0) {
        return vec3f(hS.x, hS.y, 1.0);
    }
    return vec3f(-1.0, 0.0, 0.0);
}

fn drawWorld(pixel: vec2f) -> vec4f {
    let ridges = textureLoad(rangeTex, vec2i(pixel), 0);
    let phase = 6.28318530718 * fract(uniforms.time);
    let sf = scaleFactor();
    let pan = (uniforms.travel - 0.5) * 0.349 / sf;
    let zoom = 0.887 + 0.221 * uniforms.approach;
    let u = WORLD_SCALE * zoom;
    let wY = waterLevel();

    // Exact rest-frame alignment with drawPrint for shrine (Z=0) and headland (Z=-6.25, clearing orbit135).
    let shrineOrg = vec3f(-(pan + 0.007 / sf) * u, wY, 0.0);
    let kRatio = clamp(0.73 * (1.0 + 0.114 * zoom / min(-0.15, river())), 0.36, 0.58);
    let isleDepth = 5.0 * (1.0 / kRatio - 1.0);
    let isleScale = u / kRatio;
    let isleCenterX = (0.643 - 0.183 * pan - 0.007 / sf) * isleScale;
    let isleOrg = vec3f(isleCenterX, wY, -isleDepth);

    let invShrineS = 1.0 / u;
    let invIsleS = 1.0 / isleScale;

    let eye = printEye();
    let ray = printRay(pixel);
    let wt = waterT(eye, ray);

    // 1. Direct trace up to the lake surface; 2. Reflected trace via waterBounce if no nearer hit
    for (var bounce: i32 = 0; bounce < 2; bounce++) {
        var ro: vec3f = eye;
        var rd: vec3f = ray;
        var tMax: f32 = min(wt, 96.0);
        var tBase: f32 = 0.0;
        if (bounce == 0) {
            if (ridges.a > 0.0) { tMax = min(tMax, ridges.a); }
        } else {
            if (ridges.a > 0.0 || wt >= 1e5) { break; }
            ro = eye + wt * ray;
            ro.y = waterLevel();
            rd = waterBounce(ro, ray);
            tMax = 96.0;
            tBase = wt;
        }
        let hit = traceAssemblies(ro, rd, shrineOrg, invShrineS, isleOrg, invIsleS, 0.02, tMax, phase);
        if (hit.x > 0.0) {
            let hitW = ro + hit.x * rd;
            let tAA = tBase + hit.x;
            var col: vec3f;
            if (hit.z < 1.5) {
                col = shadeShrineHit((hitW - shrineOrg) * invShrineS, rd, tAA, hit.y, u, phase);
            } else {
                col = shadeHeadlandHit(pagodaFrame(hitW - isleOrg,isleOrg) * invIsleS, normalize(pagodaFrame(rd,isleOrg)), tAA, hit.y, isleScale, phase);
            }
            let outA = clamp(hit.x, 0.001, 4096.0);
            return vec4f(col, select(-outA, outA, bounce == 0));
        }
    }

    return ridges;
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
