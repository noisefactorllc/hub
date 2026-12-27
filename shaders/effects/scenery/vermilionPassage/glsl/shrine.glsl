#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float solar;
uniform float mist;
uniform float torrent;
uniform float breeze;
uniform float flock;
uniform float petals;
uniform float focus;
uniform float ink;
uniform float grain;
uniform sampler2D rangeTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Keep the paper fibres and the silhouettes in register on both backends.
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float strata(vec2 origin) {
    vec2 p = origin;
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float scaleFactor() {
    return max(1.0,1.14*resolution.y/resolution.x);
}

vec2 sheet(vec2 pixel) {
    return (pixel-0.5*resolution)*(scaleFactor()/resolution.y);
}

float river() {
    return -0.291-0.073*(altitude-0.5);
}

float stroke(float d, float r, float aa) {
    return 1.0-smoothstep(r-aa,r+aa,d);
}

float bar(vec2 v, vec2 extent, float aa) {
    vec2 d = abs(v)-extent;
    return stroke(max(d.x,d.y),0.0,aa);
}

float twig(vec2 p, vec2 a, vec2 b, float ra, float rb, float aa) {
    vec2 ax = b-a;
    float t = clamp(dot(p-a,ax)/dot(ax,ax),0.0,1.0);
    return stroke(length(p-a-t*ax),mix(ra,rb,t),aa);
}

// Tapered posts, scarf joints, a rope with suspended paper offerings,
// and the swept silhouette of the black coping.
vec3 torii(vec3 bg, vec2 p, float aa, float phase) {
    if (abs(p.x)>0.31 || p.y<0.0 || p.y>0.46) { return bg; }
    vec3 red = vec3(0.779,0.311,0.197);
    vec3 umber = vec3(0.417,0.131,0.071);
    vec3 black = vec3(0.151,0.141,0.119);
    vec3 gold = vec3(0.96,0.674,0.295);
    vec3 c = bg;
    // Shorter posts stand behind the uprights in pairs.
    float x = abs(p.x);
    float brace = x-0.193;
    float postB = x-0.129;
    if (p.y<0.241) {
        float shaft = bar(vec2(brace,p.y-0.089),vec2(0.011,0.103),aa);
        float rear = bar(vec2(postB,p.y-0.079),vec2(0.008,0.083),aa);
        float rail = min(abs(p.y-0.046),abs(p.y-0.131));
        float tie = bar(vec2(x-0.163,rail),vec2(0.047,0.009),aa);
        c = mix(c,black,max(max(shaft,rear),tie));
        float paint = bar(vec2(brace,p.y-0.091),vec2(0.0087,0.098),aa);
        paint = max(paint,bar(vec2(postB,p.y-0.084),vec2(0.0057,0.073),aa));
        paint = max(paint,bar(vec2(x-0.163,rail),vec2(0.043,0.006),aa));
        c = mix(c,mix(umber,red,max(smoothstep(-0.013,0.004,brace),stroke(rail,0.005,aa))),paint);
        c = mix(c,black,bar(vec2(brace,p.y-0.193+0.21*abs(brace)),vec2(0.019,0.008),aa));
        c = mix(c,black,bar(vec2(postB,p.y-0.157),vec2(0.014,0.006),aa));
        c = mix(c,gold,bar(vec2(brace,p.y-0.191),vec2(0.013,0.001),aa));
    }
    float post = x-0.149+0.037*p.y;
    float span = 0.0179-0.012*p.y;
    float beam = stroke(abs(post),span,aa)*stroke(p.y,0.37,aa);
    vec3 lacquer = mix(umber,red,smoothstep(-0.62,-0.24,post/span));
    lacquer += vec3(0.134,0.092,0.044)*stroke(abs(post-0.71*span),0.0015,aa);
    float grainLine = noise2(vec2(616.0*post,p.y*13.0));
    lacquer *= 0.86+0.22*grainLine;
    c = mix(c,black,stroke(abs(post),span+0.002,aa)*stroke(p.y,0.37,aa));
    c = mix(c,lacquer,beam);
    float foot = bar(vec2(post,p.y-0.046),vec2(0.024,0.037),aa);
    foot = max(foot,bar(vec2(post,p.y-0.009),vec2(0.032,0.01),aa));
    foot = max(foot,bar(vec2(post,p.y-0.083),vec2(0.027,0.003),aa));
    c = mix(c,black,foot);
    c = mix(c,gold,beam*stroke(abs(p.y-0.091),0.0016,aa));
    c = mix(c,black,bar(vec2(post,p.y-0.346),vec2(0.029,0.009),aa));
    c = mix(c,umber,bar(vec2(post,p.y-0.359),vec2(0.036,0.006),aa));
    c = mix(c,umber,bar(vec2(x,p.y-0.288),vec2(0.204,0.013),aa));
    c = mix(c,red,bar(vec2(x,p.y-0.291),vec2(0.205,0.010),aa));
    c = mix(c,black,bar(vec2(x-0.192,p.y-0.289),vec2(0.005,0.013),aa));
    c = mix(c,gold,bar(vec2(x,p.y-0.331),vec2(0.026,0.045),aa));
    c = mix(c,black,bar(vec2(x,p.y-0.331),vec2(0.022,0.041),aa));

    // Highlights gather on the engraved caps of the posts.
    float metal = bar(vec2(post,p.y-0.077),vec2(0.022,0.0038),aa);
    metal = max(metal,bar(vec2(post,p.y-0.019),vec2(0.022,0.0014),aa));
    c = mix(c,vec3(0.74,0.391,0.134),metal);
    c = mix(c,gold,stroke(length(vec2(post,p.y-0.05)),0.0035,aa));
    float arch = p.y-0.374-0.033*pow(x/0.284,3.0);
    c = mix(c,red,bar(vec2(x,arch),vec2(0.25,0.013),aa));
    c = mix(c,black,bar(vec2(x,arch-0.017),vec2(0.286,0.011+0.016*x),aa));
    c = mix(c,gold,bar(vec2(x,arch-0.029-0.016*x),vec2(0.286,0.001),aa)*0.89);
    float rib = sin(x*377.0);
    float tile = bar(vec2(x,arch-0.018),vec2(0.263,0.009),aa)*smoothstep(0.51,0.87,rib);
    c = mix(c,vec3(0.291,0.331,0.273),tile);
    float roof = arch-0.028-0.017*x;
    c = mix(c,vec3(0.239,0.301,0.267),bar(vec2(x,roof),vec2(0.289,0.0061),aa));
    c = mix(c,black,bar(vec2(x,roof-0.007),vec2(0.291,0.0017),aa));
    c = mix(c,gold,bar(vec2(x,roof-0.004),vec2(0.29,0.00071),aa)*0.591);
    c = mix(c,black,bar(vec2(x,arch-0.018),vec2(0.053,0.017),aa));
    c = mix(c,red,bar(vec2(x,arch-0.016),vec2(0.049,0.011),aa));
    // A scalloped band carved into the underside of the lacquered roof.
    float scallop = length(vec2((fract(x*63.0)-0.5)/63.0,arch+0.001));
    float lip = bar(vec2(x,arch+0.006),vec2(0.25,0.006),aa);
    c = mix(c,umber,0.84*lip);
    c = mix(c,gold,0.371*lip*stroke(abs(scallop-0.0063),0.00084,aa));
    // Gilded plum blossom crest recessed in the lintel.
    vec2 seal = p-vec2(0.0,0.328);
    if (length(seal)<0.023) {
        float dist = length(seal);
        float blossom = abs(dist-0.017);
        for (int i = 0; i<5; i++) {
            float a = 1.25663706*float(i);
            blossom = min(blossom,length(seal-0.0072*vec2(sin(a),cos(a)))-0.0030);
        }
        c = mix(c,gold,stroke(blossom,0.00105,aa));
    }
    // Copper heads on the ends of the lintel and on the top rail.
    c = mix(c,gold,stroke(length(vec2(x-0.146,p.y-0.292)),0.004,aa));
    c = mix(c,gold,bar(vec2(x-0.268,arch-0.017),vec2(0.0022,0.014),aa));
    // Twist the strands along the catenary. A fold in each paper strip
    // reverses the direction of its edge and catches the pale sky.
    float line = p.y-0.222-2.811*x*x;
    if (x<0.143 && p.y>0.137 && p.y<0.314) {
        float a = p.x+0.049*(p.x*19.7)*x*x;
        float cord = fract(57.71*(a+line*0.417));
        float w = 0.0081+0.0013*cos(6.283185*cord);
        c = mix(c,black,stroke(abs(line),w+0.00171,aa));
        float flax = 0.377+0.411*cos(4.71*(cord-0.417))+0.13*cos(line*411.0);
        vec3 straw = mix(vec3(0.417,0.237,0.107),vec3(0.997,0.871,0.579),flax);
        c = mix(c,straw,stroke(abs(line),w,aa));
        float knot = floor((p.x+0.019)/0.038);
        float dy = p.y-0.222-2.811*knot*knot*0.038*0.038;
        float dx = p.x-0.038*knot+dy*0.23*breeze*sin(phase*4.0+knot);
        float pleat = -dy*63.0;
        float val = fract(pleat);
        float stripe = fract(floor(pleat)*0.5);
        if (abs(knot)==1.0) {
            float zig = dx+(val-0.5)*(0.011-0.047*stripe);
            vec2 strip = vec2(zig,dy+0.031);
            c = mix(c,black,bar(strip,vec2(0.0067,0.026),aa));
            vec3 ivory = mix(vec3(0.997,0.967,0.871),vec3(0.717,0.691,0.577),stripe+0.331*val);
            c = mix(c,ivory,bar(strip,vec2(0.0051,0.0247),aa));
        } else if (abs(knot)<2.5) {
            float tail = abs(dx)+0.231*dy;
            float bunch = max(tail-0.001,abs(dy+0.027)-0.019);
            c = mix(c,black,stroke(bunch,0.0019,aa));
            c = mix(c,straw,stroke(bunch,0.0,aa));
            c = mix(c,umber,bar(vec2(dx,dy+0.015),vec2(0.0061,0.0027),aa));
        }
    }
    // Ribbed paper lanterns swing below the tie beam of the gate.
    // Use the same rotation for the knot, the shade and its silk tassel.
    if (x>0.031 && x<0.159 && p.y>0.099 && p.y<0.291) {
        float side = 2.0*step(0.0,p.x)-1.0;
        float turn = breeze*(0.127*sin(3.0*phase+side)+0.044*cos(7.0*phase+side));
        vec2 delta = p-vec2(side*0.097,0.259);
        vec2 lamp = vec2(dot(delta,vec2(cos(turn),sin(turn))),dot(delta,vec2(-sin(turn),cos(turn))));
        lamp.y += 0.074;
        float hang = stroke(abs(lamp.x),0.0015,aa)*bar(lamp-vec2(0.0,0.046),vec2(0.003,0.029),aa);
        float y = lamp.y+0.038;
        float trail = lamp.x+0.006*breeze*sin(phase*5.0+side+39.0*y)*smoothstep(0.0,0.016,-y);
        float braid = bar(vec2(trail,y),vec2(0.0031-0.055*y,0.012),aa);
        c = mix(c,red,braid);
        c = mix(c,black,hang);
        c = mix(c,gold,stroke(length(lamp-vec2(0.0,0.064)),0.0037,aa));
        float shade = length(lamp*vec2(1.0,0.69));
        c = mix(c,black,stroke(shade,0.0178,aa));
        float shine = stroke(length((lamp+vec2(0.003,0.0))*vec2(1.0,0.58)),0.006,0.009);
        float reeds = cos(lamp.y*1000.0+3.0*lamp.x*lamp.x*1530.0);
        vec3 light = mix(red,vec3(1.0,0.79,0.337),shine)*(0.92+0.084*reeds);
        c = mix(c,light,stroke(shade,0.0158,aa));
        float cap = bar(vec2(lamp.x,abs(lamp.y)-0.022),vec2(0.0107,0.0034),aa);
        c = mix(c,black,cap);
        c = mix(c,gold,bar(vec2(lamp.x,abs(lamp.y)-0.023),vec2(0.009,0.00084),aa));
        c = mix(c,gold,stroke(length(lamp+vec2(0.0,0.029)),0.0031,aa));
        c = mix(c,umber,0.69*bar(vec2(trail+0.0016,y+0.003),vec2(0.00071,0.009),aa));
    }
    return c;
}

// Each broad bough forks into branchlets. A low, uneven crown of needles
// grows at the tips. The lighter marks follow the grain of the bent trunk.
float trunk(float y, float seed, float phase) {
    float bend = 0.24*sin(35.0*seed);
    float sway = 0.057*breeze*sin(phase*3.0+seed*6.0);
    return bend*y+0.055*sin(y*8.0+seed*7.0)+0.012*sin(y*27.0+seed*5.0)+sway*y*y;
}

float pad(vec2 q, float span, float aa) {
    vec2 v = q/vec2(span,span*0.52);
    if (abs(v.x)>1.41 || abs(v.y)>1.32) { return 0.0; }
    float front = 0.435+0.119*cos(9.0*v.x)+0.071*cos(20.0*v.x+1.4);
    float canopy = length(vec2(v.x,v.y-front*0.43));
    float dry = noise2(v*vec2(17.0,10.0));
    float fine = noise2(v*vec2(53.0,34.0));
    float edge = canopy+0.241*(dry-0.5)+0.105*(fine-0.5);
    float mass = min(front+0.49,0.91);
    float clipY = smoothstep(-0.46,-0.20,v.y+0.37*(fine-0.5));
    return stroke(edge,mass,aa/span)*clipY;
}

float pine(vec2 p, float seed, float phase, float aa) {
    if (p.y < -0.04 || p.y>1.19 || abs(p.x)>0.86) { return 0.0; }
    float x = trunk(p.y,seed,phase);
    float width = 0.037*(1.0-p.y)+0.004;
    float tree = stroke(abs(p.x-x),width,aa)*stroke(p.y,1.0,aa);
    if (tree>0.0) {
        float bark = noise2(vec2((p.x-x)*373.0,p.y*11.0));
        tree *= 1.0-0.22*smoothstep(0.64,0.91,bark);
    }
    for (int i = 0; i<8; i++) {
        float k = float(i);
        float rnd = hashCell(ivec2(vec2(k,seed*322.0)));
        float h = 0.24+0.098*k+0.055*(rnd-0.5);
        if (p.y<h-0.21 || p.y>h+0.27) { continue; }
        float d = 1.0-4.0*fract(0.5*k);
        if (seed<0.43) { d = -d; }
        float len = (0.081+0.48*(1.0-h))*(0.74+0.61*rnd);
        float lift = 0.03+0.069*sin(k*7.5+seed*24.0)+0.027*breeze*sin(phase*3.0+11.0*seed+h);
        vec2 q = vec2((p.x-trunk(h,seed,phase))*d,p.y-h);
        // Exclude points beyond the widest needle pad and the twig base.
        if (q.x < -0.104-aa || q.x>len+0.23*len+0.104+aa) { continue; }
        vec2 rootJoint = vec2(0.0);
        vec2 elbow = vec2(0.42*len,lift*0.74+0.026);
        vec2 tip = vec2(len,lift);
        vec2 fork = vec2(len*0.61,lift+0.071);
        float w = 0.0034+0.026*len;
        tree = max(tree,twig(q,rootJoint,elbow,w,0.62*w,aa));
        tree = max(tree,twig(q,elbow,tip,w*0.65,0.002,aa));
        tree = max(tree,twig(q,elbow,fork,w*0.48,0.0015,aa));
        tree = max(tree,pad(q-tip,0.073+0.16*len,aa));
        tree = max(tree,pad(q-fork,0.04+0.15*len,aa));
        tree = max(tree,pad(q-elbow,0.031+0.11*len,aa));
    }
    vec2 crown = vec2(trunk(1.0,seed,phase),1.0);
    tree = max(tree,pad(p-crown,0.121,aa));
    return tree;
}
// Layered planes of warm granite. A single broken outline encloses
// the lighter top facet, iron seams and dark contact wash.
vec3 boulder(vec3 paper, vec2 p, vec2 pos, vec2 scale, float seed, float aa) {
    vec2 q = (p-pos)/scale;
    if (abs(q.x)>1.331 || abs(q.y)>1.331) { return paper; }
    vec2 v = q;
    v.x += (0.211-0.431*seed)*q.y;
    float f = strata(v*3.13+vec2(13.7*seed));
    float n = noise2(v*17.71);
    float h = max(abs(v.x)*0.931+0.149*abs(v.y),abs(v.y)+0.171*abs(v.x));
    float d = max(h,0.771*abs(v.x-0.119)+0.73*abs(v.y));
    d += 0.231*(f-0.47)+0.037*(n-0.51)-0.947;
    float px = aa/scale.y;
    float crack = abs(v.x+0.317*v.y+0.379*seed+0.317*f-0.31);
    float ridge = q.y+0.217*q.x-0.119+0.541*(f-0.49);
    vec3 stone = mix(vec3(0.229,0.237,0.199),vec3(0.763,0.671,0.547),smoothstep(-0.611,0.371,ridge));
    stone *= 0.711+0.417*f+0.177*n;
    stone = mix(stone,vec3(0.231,0.307,0.133),smoothstep(0.73,1.11,n+0.71*ridge)*0.81);
    float shadow = stroke(crack,0.011,px)*smoothstep(-0.27,0.19,ridge);
    float joinLine = stroke(abs(ridge),0.023,px)*smoothstep(0.17,0.61,f);
    stone *= (1.0-0.591*shadow)*(1.0-0.311*joinLine);
    vec3 c = mix(paper,vec3(0.147,0.131,0.103),stroke(d,0.037,px));
    c = mix(c,stone,stroke(d,-0.031,px));
    return c;
}
vec3 blades(vec3 paper, vec2 p, float seed, float phase, float px) {
    if (abs(p.x)>0.047 || p.y<0.0 || p.y>0.069) { return paper; }
    float lean = 0.157*breeze*sin(phase*3.0+seed);
    float mass = 0.0;
    for (int i = 0; i<9; i++) {
        float id = float(i);
        float a = (id-4.0)/4.0;
        float rand = hashCell(ivec2(vec2(id,seed)));
        float lengthY = 0.017+0.037*(1.0-a*a)*(0.57+0.431*rand);
        float v = p.y/lengthY;
        if (v>=1.0) { continue; }
        float x = 0.043*lean*v*v+0.041*a*v*(0.411+0.41*v);
        float blade = stroke(abs(p.x-x),0.00161*(1.0-v),px);
        mass = max(mass,blade*(0.43+0.57*rand));
    }
    return mix(paper,vec3(0.117,0.181,0.063),mass);
}

// Rays point down -Z from the program camera. The waterline on the
// gate plane projects to the same height as in the original print.
vec3 printDirection(vec3 p) {
    return vec3(dot(viewMatrix[0].xyz,p),dot(viewMatrix[1].xyz,p),dot(viewMatrix[2].xyz,p));
}

vec3 printEye() {
    return printDirection(-viewMatrix[3].xyz);
}

vec3 printRay(vec2 pixel) {
    vec2 xy = (pixel*2.0-resolution)*(viewTanHalfFov*scaleFactor()/resolution.y);
    return normalize(printDirection(vec3(xy,-1.0)));
}

float viewWeight() {
    float turn = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    float shift = length(printEye()-vec3(0.0,0.0,5.0));
    return smoothstep(0.0,0.035,turn+0.2*shift+abs(viewTanHalfFov-0.5773502691896258));
}

float waterLevel() {
    return 5.77350269*(-0.291-0.073*(altitude-0.5));
}

float waterT(vec3 eye, vec3 ray) {
    if (ray.y>=-0.00001 || eye.y<=waterLevel()) { return 1e6; }
    return min(1e6,(waterLevel()-eye.y)/ray.y);
}

// Long strokes at the shore become finer towards the horizon. The
// same ripple field reflects the distant hills and the near branches.
vec2 waterInk(vec3 hit) {
    float cycle = 6.28318530718*fract(time);
    vec2 flow = vec2(0.52*sin(cycle),0.88*cos(cycle));
    vec2 lake = hit.xz*vec2(0.17320508,0.043);
    float ripple = noise2(lake*vec2(19.0,313.0)+flow);
    float drift = strata(lake*vec2(8.1,102.0)+flow);
    return vec2((ripple-0.5)*0.62+(drift-0.5)*0.96,drift);
}

vec3 waterBounce(vec3 hit, vec3 ray) {
    vec2 wave = waterInk(hit);
    float chop = (0.019+0.047*torrent)*smoothstep(0.0,0.28,-ray.y);
    vec3 normal = normalize(vec3(chop*(wave.y-0.5),1.0,chop*wave.x));
    vec3 bounced = reflect(ray,normal);
    return normalize(vec3(bounced.x,abs(bounced.y),bounced.z));
}

// Keep the painted outlines registered to their depth as a camera
// first leaves the authored view. The original shot keeps its exact UVs.
vec2 printPoint(vec2 pixel, float z) {
    if (viewWeight()==0.0) { return sheet(pixel); }
    vec3 eye = printEye();
    vec3 ray = printRay(pixel);
    vec3 hit = eye+ray*((eye.z-z)/max(0.001,-ray.z));
    return hit.xy/(1.15470054*(5.0-z));
}

vec4 drawPrint(vec2 pixel) {
    vec2 p = printPoint(pixel,0.0);
    vec3 c = texelFetch(rangeTex,ivec2(pixel),0).rgb;
    float phase = 6.28318530718*fract(time);
    float aa = scaleFactor()/resolution.y;
    // Pull the dolly back inside the paper when a portrait crop narrows it.
    float pan = (travel-0.5)*0.349/scaleFactor();
    float zoom = 0.887+0.221*approach;
    vec2 world = vec2(p.x/zoom+pan+0.007/scaleFactor(),(p.y-river())/zoom);
    if (world.y<0.0 || world.y>0.747+aa) { return vec4(c,0.0); }
    vec2 isle = vec2(world.x-0.643-0.817*pan,world.y-0.114);
    // Beyond the upper ledge, only the lintel and pagoda can cover a pixel.
    if (world.y>0.467+aa && abs(world.x)>0.312 && abs(isle.x)>0.161) {
        return vec4(c,0.0);
    }
    vec3 dark = vec3(0.113,0.099,0.071);
    vec2 q = world;
    float rough = 0.0;
    float grit = 0.0;
    if (world.y<0.30+aa) {
        rough = strata(q*vec2(10.0,19.0));
        grit = noise2(q*vec2(180.0,96.0));
    }
    vec3 distant = c;

    vec3 slate = vec3(0.207,0.249,0.217);
    vec3 behind = c;
    // A projecting headland reaches the far bank. Carry the same
    // foot and roof profile into its rippled image below the shore.
    float ripple = 0.0;
    float waveline = 0.0071*(noise2(isle*vec2(71.0,11.17))-0.47);
    float reflection = max(0.0,waveline-isle.y);
    if (reflection>0.0) {
        ripple = strata(isle*vec2(11.13,181.1)+vec2(sin(phase),cos(phase)))-0.5;
        isle += vec2(0.073*ripple,(3.273+1.211*ripple)*reflection);
    }
    if (abs(isle.x)<0.53) {
        float xx = isle.x+0.061*isle.y;
        float fog = strata(isle*vec2(9.11,53.1));
        float gr = strata(isle*vec2(17.3,21.1));
        float stepX = xx+0.043*(gr-0.53);
        float flank = smoothstep(0.021,0.291,abs(stepX-0.031));
        float cliff = 0.217-0.311*flank+0.19*max(stepX,0.0)-0.11*smoothstep(0.311,0.47,abs(stepX));
        cliff += (0.119*gr+0.057*fog-0.081)*smoothstep(0.041,0.11,abs(xx));
        float shadow = smoothstep(0.073,0.237,abs(xx));
        float wash = strata(isle*vec2(61.3,23.1)+vec2(0.67*gr));
        float slope = 0.41*gr+0.211*wash+0.317*fog;
        vec3 verdure = mix(slate,vec3(0.713,0.679,0.441),smoothstep(0.231,0.671,slope));
        float terrace = smoothstep(0.31,0.69,gr+0.231*(wash-0.43));
        verdure = mix(verdure,vec3(0.739,0.647,0.517),0.711*terrace*shadow);
        verdure *= 0.719+0.437*wash;
        float route = isle.x+0.019+0.043*sin(47.1*isle.y)+0.017*(gr-0.49);
        float path = stroke(abs(route),0.011+0.021*isle.y,0.007);
        float tread = abs(fract(isle.y*111.0+0.31*gr)-0.5);
        vec3 trail = vec3(0.719,0.627,0.49)*(0.57+0.47*wash+0.17*smoothstep(0.21,0.31,tread));
        verdure = mix(verdure,trail,path*smoothstep(0.021,0.11,isle.y));
        float cover = stroke(isle.y,cliff,aa*1.7);
        c = mix(c,verdure,cover);
        if (isle.y<0.351) {
            for (int j = 0; j<9; j++) {
                float k = float(j);
                float seed = hashCell(ivec2(vec2(k,171.0)));
                float side = 2.0*step(0.5,fract(0.5*k))-1.0;
                float x = side*(0.069+0.021*k+0.017*seed);
                float y = 0.171-0.249*smoothstep(0.021,0.291,abs(x-0.031))+0.14*max(x,0.0);
                vec2 root = vec2(x,max(0.013,y));
                float h = 0.073+0.089*seed;
                vec2 b = (isle-root)/h;
                float pineInk = pine(b,seed,phase,aa/h);
                c = mix(c,mix(vec3(0.179,0.211,0.119),vec3(0.349,0.357,0.217),wash),pineInk);
                c = boulder(c,isle,root,vec2(0.081,0.067)*(0.33+0.819*seed),seed,aa);
            }
        }
    }
    if (abs(isle.x)<0.151 && isle.y>0.143 && isle.y<0.611) {
        float px = aa/zoom;
        float x = abs(isle.x);
        vec3 copper = vec3(0.697,0.457,0.271);
        vec3 shade = vec3(0.311,0.181,0.119);
        // Stacked discs gather around the bronze mast above the ridge.
        float z = isle.y-0.469;
        float spire = bar(vec2(x,z-0.049),vec2(0.0021,0.064),px);
        float bead = abs(fract(z*111.0)-0.5);
        float rings = stroke(x,0.011-0.083*z,px)*stroke(bead,0.201,px*89.0);
        rings *= smoothstep(0.011,0.017,z)*stroke(z,0.101,px);
        c = mix(c,shade,max(spire,rings));
        c = mix(c,copper,stroke(length(vec2(x,z-0.114)),0.0041,px));
        for (int i = 0; i<5; i++) {
            float k = float(i);
            float h = isle.y-0.237-0.047*k;
            if (h < -0.071 || h>0.061) { continue; }
            float w = 0.113-0.0097*k;
            float a = x/w;
            if (a>1.119) { continue; }
            float peak = (0.017+0.023*step(3.5,k))*exp(-a*2.31)+0.017*a*a*a*a;
            float rib = h-peak;
            float wall = bar(vec2(x,h+0.021),vec2(0.391*w,0.034),px);
            c = mix(c,shade,wall);
            float column = isle.x*3.47/w;
            float bay = abs(fract(column)-0.5);
            float lit = bar(vec2(x,h+0.029),vec2(0.337*w,0.013),px);
            lit *= stroke(bay,0.381,px*3.11/w);
            float cell = hashCell(ivec2(vec2(floor(column)+24.0,k+7.0)));
            lit *= 0.613+0.297*cell+0.087*sin(phase*2.0+cell*31.0);
            c = mix(c,vec3(1.0,0.801,0.511),lit);
            float beam = bar(vec2(x,h+0.031),vec2(0.471*w,0.0027),px);
            float rail = max(beam,bar(vec2(x,h+0.026),vec2(0.461*w,0.0097),px)*stroke(bay,0.109,px*3.37/w));
            c = mix(c,shade,rail);
            c = mix(c,copper,bar(vec2(x,h+0.019),vec2(0.487*w,0.0011),px));
            float thickness = 0.017-0.011*a;
            float eave = max(x-w,abs(rib)-thickness);
            float tiles = abs(fract(x*117.0)-0.5);
            c = mix(c,shade,stroke(eave,0.0021,px));
            vec3 roof = mix(slate,vec3(0.431,0.471,0.411),0.39+tiles);
            c = mix(c,roof,stroke(eave,0.0,px));
            c = mix(c,copper,bar(vec2(x,rib+thickness-0.001),vec2(w,0.001),px));
            float bell = bar(vec2(x-w*0.911,h-0.001),vec2(0.001,0.011),px);
            c = mix(c,shade,bell);
            c = mix(c,copper,stroke(length(vec2(x-w*0.911,h+0.011)),0.0031,px));
        }
    }
    float haze = 1.0-smoothstep(0.0,0.111,isle.y);
    c = mix(c,behind,0.417*haze);
    if (reflection>0.0) {
        float blend = mix(0.0,0.577+0.097*smoothstep(0.017,0.11,reflection),smoothstep(0.0,0.013,reflection));
        c = mix(c,behind,blend);
    }
    if (q.y<0.32 && abs(q.x)<0.54) {
        for (int i = 0;i<8;i++) {
            float k = float(i);
            float seed = hashCell(ivec2(vec2(k,42.0)));
            float tx = 0.241+0.033*k;
            if (i>3) { tx = -tx+0.127; }
            vec2 b = vec2(tx,0.074-0.28*(abs(tx)-0.17));
            float ht = 0.097+0.101*seed;
            vec3 branch = mix(vec3(0.131,0.151,0.077),vec3(0.467,0.479,0.271),smoothstep(0.037,0.17,q.y)*(0.31+0.69*noise2(q*vec2(177.13,291.11))));
            c = mix(c,branch,pine((q-b)/ht,seed,phase,aa/ht));
        }
    }

    vec2 local = vec2(q.x,(q.y-0.093)*1.111);
    c = torii(c,local,aa/zoom,phase);
    float ax = abs(q.x);
    float px = aa/zoom;
    if (q.y<0.189 && ax<0.49) {
        float stairs = 0.153-0.39*q.y;
        float shelf = 0.097-0.497*max(0.0,ax-0.239);
        float weeds = 0.059*(rough-0.5)+0.029*(grit-0.41);
        float land = q.y-shelf-weeds;
        land = max(land,q.y-0.091-0.061*smoothstep(0.123,0.227,ax));
        land = max(land,ax-0.409+0.017*rough);
        float shade = smoothstep(0.21,0.691,rough+0.431*(grit-0.531));
        vec3 island = mix(vec3(0.179,0.203,0.113),vec3(0.563,0.571,0.316),shade);
        island *= 0.697+0.339*grit+0.129*smoothstep(0.031,0.097,q.y);
        c = mix(c,dark,stroke(land,0.0017,px));
        c = mix(c,island,stroke(land,0.0,px));
        vec2 bank = vec2(ax,q.y);
        float signX = 2.0*step(0.0,q.x)-1.0;
        for (int j = 0; j<9; j++) {
            float id = float(j);
            float seed = hashCell(ivec2(vec2(id,signX+3.0)));
            float x = 0.181+0.097*float(j%3)+0.079*(seed-0.5);
            float y = 0.079-0.031*floor(id/3.0)-0.31*(x-0.179);
            vec2 extent = vec2(0.029+0.053*seed,0.017+0.043*seed*seed);
            vec2 root = vec2(x,max(0.003,y));
            c = boulder(c,bank,root,extent,seed,px);
            c = blades(c,bank-root-vec2(0.011,extent.y*0.49),id+3.0*signX,phase,px);
        }
        float paving = q.y+0.00073*(grit-0.5);
        float stepId = min(4.0,floor(max(0.0,paving)*61.1));
        float v = clamp(paving*61.1-stepId,0.0,1.0);
        float cut = ax-stairs;
        float gap = abs(fract((q.x+0.0023*(rough-0.5))*(8.131+stepId*0.57)+0.417*stepId)-0.5);
        float ashlar = 0.23*rough+0.131*grit+0.061*smoothstep(0.173,0.53,gap);
        vec3 tread = vec3(0.537,0.468,0.357)+vec3(ashlar);
        tread *= 0.637+0.299*smoothstep(0.231,0.473,v);
        tread *= 1.0-0.611*stroke(gap,0.007,9.0*px);
        tread *= 1.0-0.53*stroke(min(v,1.0-v),0.067,px*53.0);
        tread += vec3(0.151*stroke(abs(v-0.47),0.037,51.0*px));
        float crossJoint = abs(fract(paving*147.0)-0.5);
        float tileTop = smoothstep(0.081,0.084,paving);
        tread *= 1.0-tileTop*0.341*stroke(crossJoint,0.041,px*111.0);
        float seam = max(cut,q.y-0.097);
        c = mix(c,tread,stroke(seam,0.0,px));
        float kerb = max(abs(cut-0.013)-0.013,q.y-0.089);
        c = mix(c,dark,stroke(kerb,0.0011,px));
        c = mix(c,vec3(0.417,0.397,0.317)+vec3(ashlar-0.091),stroke(kerb,-0.0017,px));
        c *= 1.0-0.411*bar(vec2(cut-0.019,q.y-0.043),vec2(0.004,0.043),px);
        c = mix(c,vec3(0.907,0.813,0.641),bar(vec2(cut-0.004,q.y-0.043),vec2(0.002,0.041),px));
        float lip = 0.0017*sin(q.x*137.1)+0.0091*rough+0.0031*grit;
        c = mix(c,vec3(0.471,0.439,0.311),stroke(q.y,lip,px)*stroke(ax,0.397,0.041));
    }
    // A jointed stone shaft, flared canopy and a pierced firebox.
    vec2 lamp = vec2(abs(q.x)-0.229,q.y-0.169);
    if (abs(lamp.x)<0.071 && abs(lamp.y)<0.131) {
        float x = abs(lamp.x);
        float y = lamp.y;
        float b = 0.009+0.011*smoothstep(0.041,0.071,-y);
        float stem = max(x-b,abs(y+0.053)-0.033);
        float base = max(x-0.031,abs(y+0.089)-0.006);
        float sill = max(x-0.031,abs(y+0.023)-0.0049);
        float window = max(x-0.019,abs(y)-0.019);
        float flare = 0.019+0.027*exp(-59.11*x)+0.0047*smoothstep(0.031,0.043,x);
        float roof = max(x-0.041,abs(y-flare)-0.0059-0.151*(0.039-x));
        float ball = length(lamp-vec2(0.0,0.057))-0.0091;
        float d = min(min(min(stem,base),sill),min(window,min(roof,ball)));
        float grainLine = noise2(lamp*211.0);
        vec3 stone = vec3(0.321,0.301,0.243)+vec3(0.23*grainLine+0.171*smoothstep(-0.009,0.003,lamp.x));
        c = mix(c,dark,stroke(d,0.0019,px));
        c = mix(c,stone,stroke(d,0.0,px));
        c = mix(c,dark,bar(lamp,vec2(0.014,0.014),px));
        c = mix(c,dark,bar(vec2(x,y+0.035),vec2(0.017,0.002),px));
        float slit = bar(vec2(x-0.0053,y),vec2(0.0043,0.011),px);
        vec3 warmth = vec3(1.0,0.71+0.09*cos(phase*7.0+13.0*q.x),0.209);
        c = mix(c,warmth,slit);
        c += vec3(0.34,0.139,0.018)*exp(-2137.0*dot(lamp,lamp));
    }
    float mask = smoothstep(0.014,0.21,length(c-distant));
    return vec4(c,mask);
}

// Expected signatures:
// vec3 printEye();
// vec3 printRay(vec2 pixel);
// float waterLevel();
// float waterT(vec3 eye, vec3 ray);
// vec3 waterBounce(vec3 hit, vec3 ray);
// float viewWeight();

// 3D woodblock shrine, granite island, stone lanterns, rocky headland and 5-tier pagoda.
const float WORLD_SCALE = 5.773502691896258;

float sdBox3(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sdCylY(vec3 p, float r, float h) {
    vec2 d = vec2(length(p.xz) - r, abs(p.y) - h);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0)));
}

float sdCap3(vec3 p, vec3 a, vec3 b, float r) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdEllip(vec3 p, vec3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / max(k1, 1e-6);
}

float smin3(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Angular woodblock-faceted granite rock SDF (replaces smooth ellipsoids).
float sdRock3(vec3 p, vec3 r, float tilt) {
    vec3 q = p;
    q.x += tilt * q.y;
    vec3 v = abs(q) / r;
    float oct = (v.x + v.y + v.z) * 0.58;
    float box = max(max(v.x * 0.94 + 0.14 * v.y, v.y + 0.16 * max(v.x, v.z)), v.z * 0.94 + 0.14 * v.y);
    float d = max(box, oct) - 0.96;
    return d * min(r.x, min(r.y, r.z));
}

// Flat-bottomed, tufted Japanese woodblock pine needle cloud SDF.
float sdPineCloud(vec3 p, vec3 r, float seed) {
    vec3 v = p / r;
    float len = length(vec3(v.x, v.y - 0.12, v.z));
    float ang = v.x * 4.5 + v.z * 3.8 + seed * 9.0;
    float tufts = 0.16 * cos(ang * 2.0) * cos(v.z * 5.2 - seed * 7.0)
        + 0.12 * (noise2(v.xz * 7.5 + vec2(seed * 13.0, v.y * 5.0)) - 0.5)
        + 0.08 * (noise2(v.xz * 21.0 + vec2(v.y * 14.0, seed * 31.0)) - 0.5);
    float dome = len + tufts - 0.92;
    // Flat-undercut underside typical of cloud-pruned Japanese black pines
    float under = (-v.y - 0.24) + 0.18 * (noise2(v.xz * 11.0 + vec2(seed * 5.0)) - 0.5);
    return max(dome, under) * min(r.x, min(r.y, r.z)) * 0.72;
}

vec2 opU(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

vec3 safeInv3(vec3 d) {
    return vec3(
        abs(d.x) > 1e-6 ? 1.0 / d.x : (d.x < 0.0 ? -1e6 : 1e6),
        abs(d.y) > 1e-6 ? 1.0 / d.y : (d.y < 0.0 ? -1e6 : 1e6),
        abs(d.z) > 1e-6 ? 1.0 / d.z : (d.z < 0.0 ? -1e6 : 1e6)
    );
}

vec2 rayBox3(vec3 ro, vec3 rd, vec3 bmin, vec3 bmax) {
    vec3 inv = safeInv3(rd);
    vec3 t0 = (bmin - ro) * inv;
    vec3 t1 = (bmax - ro) * inv;
    vec3 tmin = min(t0, t1);
    vec3 tmax = max(t0, t1);
    float enter = max(max(tmin.x, tmin.y), tmin.z);
    float leave = min(min(tmax.x, tmax.y), tmax.z);
    return vec2(enter, leave);
}

// Shrine-local SDF in q units (q.y = 0 at waterLevel, q.z = 0 at torii plane).
// Materials: 1 island/boulders, 2 steps/kerbs, 3 stone lanterns, 4 torii, 5 rope/shide, 6 hanging lanterns, 7 island pines.
// Every culled sub-group contributes its conservative outer bounding-box distance to boundLim (matId = 0)
// so sphere tracing never oversteps a group and never treats a bound as a solid hit.
vec2 mapShrine(vec3 q, float phase) {
    vec2 res = vec2(10.0, 0.0);
    float boundLim = 10.0;
    float ax = abs(q.x);
    float az = abs(q.z);

    // 1. Granite island mound & chiseled coastal boulders
    float dBIsland = sdBox3(q - vec3(0.0, 0.060, 0.0), vec3(0.46, 0.115, 0.25));
    if (dBIsland > 0.025) {
        boundLim = min(boundLim, dBIsland);
    } else {
        float rPlan = length(vec2(q.x / 0.408, q.z / 0.198));
        float rough = strata(q.xz * vec2(11.0, 14.0) + vec2(3.1, 1.7));
        float grit = noise2(q.xz * 48.0);
        float terrace = smoothstep(0.50, 0.96, rPlan);
        float shoreLift = 0.093 * (1.0 - terrace) - 0.028 * smoothstep(0.92, 1.09, rPlan);
        float padMask = smoothstep(0.42, 0.68, rPlan);
        shoreLift += padMask * (0.028 * (rough - 0.45) + 0.011 * (grit - 0.5));
        float inFlight = (1.0 - smoothstep(0.112, 0.156, ax)) * smoothstep(0.062, 0.088, az);
        float stairFloor = max(0.0, 0.091 * (1.0 - clamp((az - 0.068) / 0.130, 0.0, 1.0))) - 0.014;
        shoreLift = mix(shoreLift, min(shoreLift, stairFloor), inFlight);
        float dLand = (q.y - shoreLift) * 0.62;
        dLand = max(dLand, (rPlan - 1.035 + 0.040 * (rough - 0.5)) * 0.17);
        dLand = max(dLand, -0.028 - q.y);

        // Varied angular faceted granite boulders (4 per quadrant -> 16 asymmetric boulders)
        float sx = step(0.0, q.x);
        float sz = step(0.0, q.z);
        float qSeed = sx * 0.6 + sz * 0.4;
        float rNoise = 0.013 * (rough - 0.46) + 0.005 * (grit - 0.5);
        vec3 bq = vec3(ax, q.y, az);
        vec3 rkC[4] = vec3[4](
            vec3(0.205 + 0.016 * qSeed, 0.052 + 0.012 * sx, 0.114 - 0.012 * sz),
            vec3(0.282 - 0.014 * sz, 0.040 + 0.010 * sz, 0.082 + 0.012 * sx),
            vec3(0.354 + 0.010 * sx, 0.024 + 0.007 * qSeed, 0.044),
            vec3(0.298, 0.058 + 0.010 * (1.0 - sx), 0.020 + 0.014 * qSeed)
        );
        const vec3 rkR[4] = vec3[4](
            vec3(0.055, 0.044, 0.046), vec3(0.062, 0.040, 0.052),
            vec3(0.056, 0.032, 0.044), vec3(0.056, 0.045, 0.048)
        );
        float rkT[4] = float[4](0.24 - 0.42 * sx, -0.22 + 0.38 * sz, 0.18 - 0.34 * qSeed, -0.19 + 0.35 * sx);
        float dRock = 1e6;
        for (int ri = 0; ri < 4; ri++) {
            dRock = min(dRock, sdRock3(bq - rkC[ri], rkR[ri], rkT[ri]));
        }
        dRock = dRock * 0.80 + rNoise;
        dLand = smin3(dLand, dRock, 0.008);
        res = opU(res, vec2(dLand, 1.0));
    }

    // 2. Central stone landing, symmetric front & rear 5-step ashlar stairs, and sloped kerbs
    float dBSteps = sdBox3(q - vec3(0.0, 0.055, 0.0), vec3(0.205, 0.075, 0.220));
    if (dBSteps > 0.025) {
        boundLim = min(boundLim, dBSteps);
    } else {
        float dStep = sdBox3(vec3(q.x, q.y - 0.0485, q.z), vec3(0.118, 0.0485, 0.068));
        for (int i = 0; i < 5; i++) {
            float fi = float(i);
            float zStart = 0.068 + 0.0256 * fi;
            float zEnd = zStart + 0.0265;
            float yTop = 0.097 - 0.0188 * fi;
            float halfW = 0.153 - 0.39 * max(0.0, yTop - 0.010);
            float di = sdBox3(
                vec3(q.x, q.y - 0.5 * yTop, az - 0.5 * (zStart + zEnd)),
                vec3(halfW, 0.5 * yTop, 0.5 * (zEnd - zStart))
            );
            dStep = min(dStep, di);
        }
        float flightT = clamp((az - 0.068) / 0.130, 0.0, 1.0);
        float kerbX = 0.118 + 0.035 * flightT + 0.013;
        float kerbTop = 0.104 - 0.095 * flightT;
        float dKerb = max(abs(ax - kerbX) - 0.013, max(q.y - kerbTop, max(az - 0.199, 0.061 - az)));
        dKerb = max(dKerb, -0.02 - q.y) * 0.72;
        res = opU(res, vec2(min(dStep, dKerb), 2.0));
    }

    // 3. Twin 3D carved Toro stone lanterns flanking the front landing
    vec3 lp = vec3(ax - 0.229, q.y - 0.169, q.z - 0.068);
    float dBLamp = sdBox3(lp, vec3(0.052, 0.102, 0.052));
    if (dBLamp > 0.025) {
        boundLim = min(boundLim, dBLamp);
    } else {
        float rMax = max(abs(lp.x), abs(lp.z));
        float rCyl = length(lp.xz);
        float dBase = sdBox3(lp - vec3(0.0, -0.089, 0.0), vec3(0.031, 0.008, 0.031));
        float bRad = 0.009 + 0.011 * smoothstep(0.041, 0.071, -lp.y);
        float dStem = max(rCyl - bRad, abs(lp.y + 0.053) - 0.034) * 0.88;
        float dSill = sdBox3(lp - vec3(0.0, -0.023, 0.0), vec3(0.031, 0.0052, 0.031));
        float dBox = sdBox3(lp, vec3(0.019, 0.019, 0.019));
        float flare = 0.019 + 0.027 * exp(-59.11 * rMax) + 0.0047 * smoothstep(0.031, 0.043, rMax);
        float roofThick = 0.0059 + 0.151 * max(0.0, 0.039 - rMax);
        float dRoof = max(rMax - 0.041, abs(lp.y - flare) - roofThick) * 0.55;
        float dBall = length(lp - vec3(0.0, 0.057, 0.0)) - 0.0091;
        float dLantern = min(min(min(dBase, dStem), dSill), min(dBox, min(dRoof, dBall)));
        res = opU(res, vec2(dLantern, 3.0));
    }

    // 4, 5, 6. Hero 3D Ryobu vermilion torii, shimenawa rope/shide, hanging paper lanterns
    vec3 tp = vec3(q.x, (q.y - 0.093) * 1.111, q.z);
    float tax = abs(tp.x);
    float taz = abs(tp.z);
    float dBTorii = sdBox3(tp - vec3(0.0, 0.225, 0.0), vec3(0.310, 0.240, 0.090)) * 0.90;
    if (dBTorii > 0.025) {
        boundLim = min(boundLim, dBTorii);
    } else {
        float yCl = clamp(tp.y, 0.0, 0.37);
        float postX = 0.149 - 0.037 * yCl;
        float span = 0.0179 - 0.012 * yCl;
        float dPost = max(length(vec2(tax - postX, tp.z)) - span, max(-tp.y, tp.y - 0.37)) * 0.90;
        float dFoot = sdBox3(vec3(tax - postX, tp.y - 0.046, tp.z), vec3(0.024, 0.037, 0.024));
        dFoot = min(dFoot, sdBox3(vec3(tax - postX, tp.y - 0.009, tp.z), vec3(0.032, 0.010, 0.032)));
        dFoot = min(dFoot, sdBox3(vec3(tax - postX, tp.y - 0.083, tp.z), vec3(0.027, 0.0035, 0.027)));
        float dNeck = sdCylY(vec3(tax - postX, tp.y - 0.346, tp.z), 0.028, 0.009);
        dNeck = min(dNeck, sdBox3(vec3(tax - postX, tp.y - 0.359, tp.z), vec3(0.035, 0.006, 0.024)));
        float dTorii = min(dPost, min(dFoot, dNeck));

        // Paired chigo-bashira fore-and-aft + side brace posts and mortised tie rails
        float dBBrace = sdBox3(vec3(tax - 0.162, tp.y - 0.105, tp.z), vec3(0.062, 0.115, 0.082)) * 0.90;
        if (dBBrace > 0.025) {
            boundLim = min(boundLim, dBBrace);
        } else {
            float dForePost = sdCylY(vec3(tax - 0.149, tp.y - 0.092, taz - 0.056), 0.0102, 0.094);
            float dForeCap = sdBox3(vec3(tax - 0.149, tp.y - 0.189, taz - 0.056), vec3(0.016, 0.007, 0.016));
            float dForeRail1 = sdBox3(vec3(tax - 0.149, tp.y - 0.046, tp.z), vec3(0.007, 0.0085, 0.064));
            float dForeRail2 = sdBox3(vec3(tax - 0.149, tp.y - 0.131, tp.z), vec3(0.007, 0.0085, 0.064));
            float dOutPost = sdCylY(vec3(tax - 0.193, tp.y - 0.095, tp.z), 0.0105, 0.098);
            float dOutCap = sdBox3(vec3(tax - 0.193, tp.y - 0.193, tp.z), vec3(0.018, 0.0075, 0.016));
            float dInPost = sdCylY(vec3(tax - 0.129, tp.y - 0.078, taz - 0.022), 0.0078, 0.080);
            float dInCap = sdBox3(vec3(tax - 0.129, tp.y - 0.158, taz - 0.022), vec3(0.013, 0.006, 0.013));
            float dSideRail1 = sdBox3(vec3(tax - 0.163, tp.y - 0.046, tp.z), vec3(0.047, 0.0085, 0.0085));
            float dSideRail2 = sdBox3(vec3(tax - 0.163, tp.y - 0.131, tp.z), vec3(0.047, 0.0085, 0.0085));
            float dBrace = min(min(dForePost, dForeCap), min(dForeRail1, dForeRail2));
            dBrace = min(dBrace, min(min(dOutPost, dOutCap), min(dInPost, dInCap)));
            dBrace = min(dBrace, min(dSideRail1, dSideRail2));
            dTorii = min(dTorii, dBrace);
        }

        // Nuki tie beam, gakuzuka crest plaque, shimaki lintel, swept hipped kasagi roof
        float dNuki = sdBox3(vec3(tax, tp.y - 0.290, tp.z), vec3(0.205, 0.012, 0.0115));
        float dPlaque = sdBox3(vec3(tax, tp.y - 0.331, tp.z), vec3(0.026, 0.045, 0.015));
        float xCl = min(tax, 0.291);
        float curve = 0.033 * pow(max(0.0, xCl / 0.284), 3.0);
        float arch = tp.y - 0.374 - curve;
        float dShimaki = sdBox3(vec3(tax, arch, tp.z), vec3(0.250, 0.013, 0.0195)) * 0.85;
        float dCenter = sdBox3(vec3(tax, arch - 0.017, tp.z), vec3(0.053, 0.017, 0.023)) * 0.85;
        float zT = clamp(taz / 0.044, 0.0, 1.0);
        float roofH = (0.0095 + 0.0085 * xCl) * (1.0 - 0.44 * zT);
        float roofMid = 0.0185 - 0.0065 * zT;
        float dKasagi = max(tax - 0.289, max(taz - 0.044, abs(arch - roofMid) - roofH)) * 0.62;
        float roofRidge = arch - 0.029 - 0.017 * xCl;
        float dRidge = sdBox3(vec3(tax, roofRidge, tp.z), vec3(0.291, 0.0068, 0.013)) * 0.80;
        dTorii = min(dTorii, min(min(dNuki, dPlaque), min(min(dShimaki, dCenter), min(dKasagi, dRidge))));
        res = opU(res, vec2(dTorii * 0.90, 4.0));

        // 5. Shimenawa rope, zigzag shide paper strips and braided straw tassels
        float dBRope = sdBox3(tp - vec3(0.0, 0.222, 0.0), vec3(0.148, 0.092, 0.022)) * 0.90;
        if (dBRope > 0.025) {
            boundLim = min(boundLim, dBRope);
        } else {
            float yRope = 0.222 + 2.811 * tax * tax;
            float dyRope = tp.y - yRope;
            float aRope = tp.x + 0.049 * (tp.x * 19.7) * tax * tax;
            float cord = fract(57.71 * (aRope + dyRope * 0.417));
            float wRope = 0.0085 + 0.0013 * cos(6.283185 * cord);
            float slopeInv = 1.0 / sqrt(1.0 + 31.6 * tax * tax);
            float dRope = max(tax - 0.143, length(vec2(dyRope * slopeInv, tp.z)) - wRope) * 0.85;

            float knot = clamp(floor((tp.x + 0.019) / 0.038), -2.0, 2.0);
            float dy = tp.y - (0.222 + 2.811 * knot * knot * 0.038 * 0.038);
            float dx = tp.x - 0.038 * knot + dy * 0.23 * breeze * sin(phase * 4.0 + knot);
            float dDrop = 10.0;
            if (abs(knot) > 0.5 && abs(knot) < 1.5) {
                float pleat = clamp(-dy * 63.0, 0.0, 4.0);
                float val = fract(pleat);
                float stripe = fract(floor(pleat) * 0.5);
                float zig = dx + (val - 0.5) * (0.011 - 0.047 * stripe);
                dDrop = sdBox3(vec3(zig, dy + 0.031, tp.z), vec3(0.0067, 0.026, 0.0026)) * 0.65;
            } else {
                float rTas = max(0.002, 0.002 - 0.231 * dy);
                dDrop = max(length(vec2(dx, tp.z)) - rTas, abs(dy + 0.027) - 0.019) * 0.85;
            }
            res = opU(res, vec2(min(dRope, dDrop) * 0.90, 5.0));
        }

        // 6. Twin swaying 3D ribbed paper lanterns (chochin) and silk tassels
        float dBChochin = sdBox3(vec3(tax - 0.097, tp.y - 0.190, tp.z), vec3(0.052, 0.090, 0.028)) * 0.90;
        if (dBChochin > 0.025) {
            boundLim = min(boundLim, dBChochin);
        } else {
            float side = 2.0 * step(0.0, tp.x) - 1.0;
            float turn = breeze * (0.127 * sin(3.0 * phase + side) + 0.044 * cos(7.0 * phase + side));
            float ct = cos(turn);
            float st = sin(turn);
            vec2 delta = vec2(tp.x - side * 0.097, tp.y - 0.259);
            vec2 lamp = vec2(delta.x * ct + delta.y * st, -delta.x * st + delta.y * ct);
            lamp.y += 0.074;
            vec3 lp3 = vec3(lamp.x, lamp.y, tp.z);
            float dCord = sdCylY(lp3 - vec3(0.0, 0.046, 0.0), 0.0022, 0.029);
            float dShade = sdEllip(lp3, vec3(0.0178, 0.0258, 0.0178));
            float dCaps = sdCylY(vec3(lp3.x, abs(lp3.y) - 0.022, lp3.z), 0.0110, 0.0036);
            float ty = lamp.y + 0.038;
            float trail = lamp.x + 0.006 * breeze * sin(phase * 5.0 + side + 39.0 * ty) * smoothstep(0.0, 0.016, -ty);
            float dTassel = max(length(vec2(trail, tp.z)) - max(0.0022, 0.0034 - 0.055 * ty), abs(ty) - 0.0125) * 0.85;
            float dChochin = min(min(dCord, dShade), min(dCaps, dTassel));
            res = opU(res, vec2(dChochin * 0.90, 6.0));
        }
    }

    // 7. Island Japanese bonsai pines flanking the torii and stone lanterns (tufted woodblock foliage)
    float dBPine = sdBox3(vec3(ax - 0.315, q.y - 0.135, q.z + 0.020), vec3(0.165, 0.120, 0.120));
    if (dBPine > 0.025) {
        boundLim = min(boundLim, dBPine);
    } else {
        float s = step(0.0, q.x);
        float sway = 0.0035 * breeze * sin(3.0 * phase + 2.3 * s);
        vec3 pq = vec3(ax, q.y, q.z);
        float dTree = sdCap3(pq, vec3(0.270, 0.068, -0.020), vec3(0.315 + sway * 0.5, 0.135 - 0.010 * s, -0.014), 0.0075);
        dTree = min(dTree, sdCap3(pq, vec3(0.315 + sway * 0.5, 0.135 - 0.010 * s, -0.014), vec3(0.345 + sway, 0.188 - 0.014 * s, -0.016), 0.0055));
        dTree = min(dTree, sdCap3(pq, vec3(0.315 + sway * 0.5, 0.135 - 0.010 * s, -0.014), vec3(0.258 + sway, 0.152 - 0.008 * s, -0.028), 0.0045));
        dTree = min(dTree, sdCap3(pq, vec3(0.335, 0.048, 0.025), vec3(0.382 + sway, 0.122 + 0.008 * s, 0.016), 0.0065));
        vec3 pcC[6] = vec3[6](
            vec3(0.285 + sway, 0.156 - 0.010 * s, -0.022),
            vec3(0.342 + sway, 0.194 - 0.014 * s, -0.015),
            vec3(0.378 + sway, 0.128 + 0.008 * s, 0.015),
            vec3(0.246 + sway, 0.124 + 0.006 * s, -0.046),
            vec3(0.318 + sway, 0.106, -0.062),
            vec3(0.398 + sway, 0.152 - 0.006 * s, -0.026)
        );
        const vec3 pcR[6] = vec3[6](
            vec3(0.068, 0.021, 0.046), vec3(0.062, 0.019, 0.042), vec3(0.066, 0.020, 0.044),
            vec3(0.056, 0.018, 0.040), vec3(0.058, 0.018, 0.042), vec3(0.050, 0.016, 0.036)
        );
        float pcS[6] = float[6](1.1 + s, 2.3 + s, 3.7 + s, 5.1 + s, 6.4 + s, 8.2 + s);
        float dPad = 1e6;
        for (int pi = 0; pi < 6; pi++) {
            dPad = min(dPad, sdPineCloud(pq - pcC[pi], pcR[pi], pcS[pi]));
        }
        dTree = min(dTree, dPad);
        res = opU(res, vec2(dTree, 7.0));
    }

    if (boundLim < res.x) { return vec2(boundLim, 0.0); }
    return res;
}

// Right headland + 5-tier pagoda SDF in h units (h.y = 0 at waterLevel, shifted by -0.047 so pagoda aligns with rest at Z=-6.2).
// Materials: 8 headland bluff/boulders, 9 headland pines, 10 5-tier pagoda & spire.
vec2 mapHeadland(vec3 h, float phase) {
    vec2 res = vec2(10.0, 0.0);
    float boundLim = 10.0;
    float ax = abs(h.x);
    float az = abs(h.z);

    // 8. Rocky headland bluff & folded granite shore boulders (compact footprint clears orbit135)
    float dBBluff = sdBox3(h - vec3(0.0, 0.090, 0.0), vec3(0.41, 0.135, 0.30));
    if (dBBluff > 0.025) {
        boundLim = min(boundLim, dBBluff);
    } else {
        float rxScale = (h.x < 0.0) ? 0.320 : 0.375;
        float rH = length(vec2(h.x / rxScale, h.z / 0.255));
        float fog = strata(h.xz * vec2(8.5, 11.0) + vec2(1.4, 2.7));
        float gr = strata(h.xz * vec2(16.0, 18.0));
        float summit = smoothstep(0.32, 0.96, rH);
        float cliff = 0.162 * (1.0 - summit) - 0.032 * smoothstep(0.92, 1.12, rH);
        cliff += 0.052 * max(h.x, 0.0) * (1.0 - smoothstep(0.55, 1.02, rH));
        float ledgeMask = smoothstep(0.28, 0.56, rH);
        cliff += ledgeMask * (0.042 * (gr - 0.48) + 0.020 * (fog - 0.5));
        float dBluff = (h.y - cliff) * 0.58;
        dBluff = max(dBluff, (rH - 1.04 + 0.045 * (gr - 0.5)) * 0.20);
        dBluff = max(dBluff, -0.03 - h.y);

        float qSeed = step(0.0, h.x) * 0.5 + step(0.0, h.z) * 0.25;
        float xCap = (h.x < 0.0) ? 0.80 : 0.96;
        vec3 bh = vec3(ax, h.y, az);
        vec3 hkC[4] = vec3[4](
            vec3(0.135 * xCap, 0.090 + 0.012 * qSeed, 0.115),
            vec3(0.215 * xCap, 0.052 + 0.010 * qSeed, 0.088),
            vec3(0.280 * xCap, 0.022, 0.045),
            vec3(0.170 * xCap, 0.070, 0.024)
        );
        const vec3 hkR[4] = vec3[4](
            vec3(0.074, 0.056, 0.064), vec3(0.078, 0.050, 0.066),
            vec3(0.070, 0.040, 0.058), vec3(0.070, 0.052, 0.062)
        );
        float hkT[4] = float[4](0.20 - 0.35 * qSeed, -0.18 + 0.32 * qSeed, 0.15, -0.22);
        float dRock = 1e6;
        for (int ri = 0; ri < 4; ri++) {
            dRock = min(dRock, sdRock3(bh - hkC[ri], hkR[ri], hkT[ri]));
        }
        dRock = dRock * 0.78 + 0.012 * (gr - 0.48);
        dBluff = smin3(dBluff, dRock, 0.014);
        res = opU(res, vec2(dBluff, 8.0));
    }

    // 9. Headland Japanese pines perched on the rocky shoulders (tufted woodblock foliage)
    float dBHPine = sdBox3(vec3(ax - 0.205, h.y - 0.135, h.z), vec3(0.180, 0.120, 0.190));
    if (dBHPine > 0.025) {
        boundLim = min(boundLim, dBHPine);
    } else {
        float s = step(0.0, h.x);
        float sway = 0.004 * breeze * sin(3.0 * phase + 1.9 * s + 1.1);
        float xMul = (h.x < 0.0) ? 0.78 : 0.96;
        vec3 ph = vec3(ax, h.y, h.z);
        float dPine = sdCap3(ph, vec3(0.155 * xMul, 0.105, 0.095), vec3(0.190 * xMul + sway, 0.175, 0.100), 0.008);
        dPine = min(dPine, sdCap3(ph, vec3(0.235 * xMul, 0.060, 0.055), vec3(0.270 * xMul + sway, 0.125, 0.050), 0.007));
        vec3 hpC[4] = vec3[4](
            vec3(0.180 * xMul + sway, 0.170 + 0.015 * s, 0.090),
            vec3(0.255 * xMul + sway, 0.120 + 0.018 * s, 0.055),
            vec3(0.155 * xMul + sway, 0.148 + 0.010 * s, -0.098),
            vec3(0.225 * xMul + sway, 0.098 + 0.012 * s, -0.072)
        );
        const vec3 hpR[4] = vec3[4](
            vec3(0.068, 0.022, 0.048), vec3(0.072, 0.023, 0.050),
            vec3(0.066, 0.021, 0.048), vec3(0.068, 0.021, 0.046)
        );
        float hpS[4] = float[4](1.7 + s, 3.2 + s, 4.8 + s, 6.1 + s);
        float dPad = 1e6;
        for (int pi = 0; pi < 4; pi++) {
            dPad = min(dPad, sdPineCloud(ph - hpC[pi], hpR[pi], hpS[pi]));
        }
        dPine = min(dPine, dPad);
        res = opU(res, vec2(dPine, 9.0));
    }

    // 10. True 3D 5-tier Gojunoto pagoda and ringed bronze sorin spire (y shifted by -0.047)
    float dBPag = sdBox3(h - vec3(0.0, 0.345, 0.0), vec3(0.135, 0.225, 0.135));
    if (dBPag > 0.025) {
        boundLim = min(boundLim, dBPag);
    } else {
        float py = h.y + 0.047;
        float rMax = max(ax, az);
        float rMin = min(ax, az);
        float rCyl = length(h.xz);
        float dPag = sdBox3(vec3(h.x, py - 0.198, h.z), vec3(0.056, 0.020, 0.056));

        for (int i = 0; i < 5; i++) {
            float k = float(i);
            float dy = py - 0.237 - 0.047 * k;
            if (dy < -0.068 || dy > 0.058) {
                boundLim = min(boundLim, max(-0.068 - dy, dy - 0.058));
                continue;
            }
            float w = 0.113 - 0.0097 * k;
            float dWall = sdBox3(vec3(h.x, dy + 0.021, h.z), vec3(0.391 * w, 0.032, 0.391 * w));
            float dRail = sdBox3(vec3(h.x, dy + 0.027, h.z), vec3(0.478 * w, 0.0085, 0.478 * w));
            float a = clamp(rMax / w, 0.0, 1.25);
            float cLift = 0.0075 * (rMin / w) * (rMin / w) * a * a;
            float peak = (0.017 + 0.023 * step(3.5, k)) * exp(-a * 2.31) + 0.017 * a * a * a * a + cLift;
            float rib = dy - peak;
            float thick = max(0.0045, 0.0145 - 0.009 * a);
            float dEave = max(rMax - w, abs(rib) - thick) * 0.56;
            vec3 bp = vec3(ax - w * 0.911, dy + 0.006, az - w * 0.911);
            float dBell = min(sdCylY(bp - vec3(0.0, 0.004, 0.0), 0.0022, 0.009), length(bp + vec3(0.0, 0.006, 0.0)) - 0.0036);
            dPag = min(dPag, min(min(dWall, dRail), min(dEave, dBell)));
        }

        // Ringed bronze sorin spire & copper jewel finial guarded conservatively by dBSpire
        float dBSpire = sdBox3(vec3(h.x, py - 0.525, h.z), vec3(0.018, 0.068, 0.018));
        if (dBSpire > 0.025) {
            boundLim = min(boundLim, dBSpire);
        } else {
            float z = py - 0.469;
            float dMast = max(rCyl - 0.0028, abs(z - 0.052) - 0.062);
            float ringR = max(0.0030, 0.0115 - 0.083 * clamp(z, 0.0, 0.105));
            float ringMod = 0.0026 * cos(z * 697.43);
            float dRings = max(rCyl - (ringR + ringMod * 0.4), max(0.010 - z, z - 0.102)) * 0.72;
            float dFinial = length(vec3(h.x, z - 0.114, h.z)) - 0.0048;
            dPag = min(dPag, min(dMast, min(dRings, dFinial)));
        }
        res = opU(res, vec2(dPag, 10.0));
    }

    if (boundLim < res.x) { return vec2(boundLim, 0.0); }
    return res;
}

vec3 normalShrine(vec3 q, float phase, float e) {
    const vec3 offs[4] = vec3[4](
        vec3(1.0, -1.0, -1.0),
        vec3(-1.0, -1.0, 1.0),
        vec3(-1.0, 1.0, -1.0),
        vec3(1.0, 1.0, 1.0)
    );
    vec3 acc = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        vec3 o = offs[i];
        acc += o * mapShrine(q + o * e, phase).x;
    }
    return normalize(acc + vec3(1e-6));
}

vec3 normalHeadland(vec3 h, float phase, float e) {
    const vec3 offs[4] = vec3[4](
        vec3(1.0, -1.0, -1.0),
        vec3(-1.0, -1.0, 1.0),
        vec3(-1.0, 1.0, -1.0),
        vec3(1.0, 1.0, 1.0)
    );
    vec3 acc = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        vec3 o = offs[i];
        acc += o * mapHeadland(h + o * e, phase).x;
    }
    return normalize(acc + vec3(1e-6));
}

vec2 marchShrine(vec3 roW, vec3 rdW, vec3 origin, float invScale, float tMin, float tMax, float phase) {
    vec3 ro = (roW - origin) * invScale;
    vec3 rd = rdW * invScale;
    vec2 box = rayBox3(ro, rd, vec3(-0.50, -0.03, -0.30), vec3(0.50, 0.54, 0.30));
    float t0 = max(tMin, box.x);
    float t1 = min(tMax, box.y);
    if (t0 >= t1) { return vec2(-1.0, 0.0); }
    float t = t0;
    float scale = 1.0 / invScale;
    for (int i = 0; i < 96; i++) {
        vec3 q = ro + rd * t;
        vec2 h = mapShrine(q, phase);
        float dW = h.x * scale;
        float eps = max(0.0006, 0.00075 * t);
        if (h.y > 0.5 && dW < eps) { return vec2(t, h.y); }
        float minStep = (h.y > 0.5) ? (eps * 0.65) : max(0.015, eps * 4.0);
        t += max(dW, minStep);
        if (t > t1) { break; }
    }
    return vec2(-1.0, 0.0);
}

// Face the pagoda across the lake. Compensate for the slant of the
// original sight line so the eaves keep their printed width.
vec3 pagodaFrame(vec3 p, vec3 origin) {
    float slope = origin.x/(5.0-origin.z);
    return vec3(p.x+slope*p.z,p.y,p.z-slope*p.x);
}

vec2 marchHeadland(vec3 roW, vec3 rdW, vec3 origin, float invScale, float tMin, float tMax, float phase) {
    vec3 ro = pagodaFrame(roW - origin,origin) * invScale;
    vec3 rd = pagodaFrame(rdW,origin) * invScale;
    vec2 box = rayBox3(ro, rd, vec3(-0.44, -0.03, -0.34), vec3(0.44, 0.58, 0.34));
    float t0 = max(tMin, box.x);
    float t1 = min(tMax, box.y);
    if (t0 >= t1) { return vec2(-1.0, 0.0); }
    float t = t0;
    float scale = 1.0 / (invScale*length(pagodaFrame(vec3(1.0,0.0,0.0),origin)));
    for (int i = 0; i < 96; i++) {
        vec3 h = ro + rd * t;
        vec2 m = mapHeadland(h, phase);
        float dW = m.x * scale;
        float eps = max(0.0008, 0.00085 * t);
        if (m.y > 0.5 && dW < eps) { return vec2(t, m.y); }
        float minStep = (m.y > 0.5) ? (eps * 0.65) : max(0.020, eps * 4.0);
        t += max(dW, minStep);
        if (t > t1) { break; }
    }
    return vec2(-1.0, 0.0);
}

vec3 shadeShrineHit(vec3 q, vec3 ray, float tAA, float matId, float localScale, float phase) {
    float px = max(0.0006, 0.0014 * tAA / localScale);
    vec3 n = normalShrine(q, phase, max(0.0005, 0.0010 * tAA / localScale));
    vec3 keyDir = normalize(vec3(0.30, 0.75, 0.59));
    vec3 sunBack = normalize(vec3(0.02, 0.34, -0.94));
    float tone = 0.78 + 0.25 * smoothstep(-0.35, 0.65, dot(n, keyDir));
    float fresnel = abs(dot(n, -ray));
    float rim = pow(max(0.0, 1.0 - fresnel), 2.2) * max(0.0, dot(n, sunBack));
    float inkSil = (1.0 - smoothstep(0.10, 0.25, fresnel)) * smoothstep(0.12, 0.42, 1.0 - abs(n.y));
    vec3 dark = vec3(0.113, 0.099, 0.071);
    vec3 col = vec3(0.5);

    if (matId < 1.5) {
        // Granite island and chiseled coastal boulders
        float rough = strata(q.xz * vec2(11.0, 14.0) + vec2(3.1, 1.7));
        float grit = noise2(q.xz * 72.0 + vec2(q.y * 41.0, 0.0));
        float facet = smoothstep(-0.15, 0.52, n.y + 0.48 * (rough - 0.48));
        vec3 granite = mix(vec3(0.229, 0.237, 0.199), vec3(0.763, 0.671, 0.547), facet);
        granite *= 0.72 + 0.36 * rough + 0.16 * grit;
        float mossMask = smoothstep(0.32, 0.74, n.y) * smoothstep(0.38, 0.76, rough + 0.35 * (grit - 0.5));
        vec3 moss = mix(vec3(0.179, 0.203, 0.113), vec3(0.563, 0.571, 0.316), smoothstep(0.20, 0.75, rough));
        col = mix(granite, moss, 0.76 * mossMask);
        // Organic granite iron-seam fissures (warped strata, no periodic stripes)
        float seam = abs(strata(q.xz * vec2(15.0, 19.0) + vec2(q.y * 13.0, 4.7)) - 0.51);
        col *= 1.0 - 0.56 * stroke(seam, 0.018, px * 16.0);
        // Wet darkening right along the lake contact line
        col *= mix(0.65, 1.0, smoothstep(0.0, 0.018, q.y));
        col = mix(col * tone, dark, 0.76 * inkSil);
    } else if (matId < 2.5) {
        // Ashlar stone steps, landing and sloped granite kerbs
        float ax = abs(q.x);
        float az = abs(q.z);
        float rough = strata(q.xz * vec2(12.0, 16.0));
        float grit = noise2(q.xz * 120.0 + vec2(q.y * 90.0, 0.0));
        float flightT = clamp((az - 0.068) / 0.130, 0.0, 1.0);
        float kerbX = 0.118 + 0.035 * flightT;
        float ashlar = 0.21 * rough + 0.12 * grit;
        if (ax > kerbX && az > 0.062) {
            col = (vec3(0.417, 0.397, 0.317) + vec3(ashlar - 0.08)) * tone;
            float innerEdge = stroke(abs(ax - kerbX - 0.004), 0.0025, px);
            col = mix(col, vec3(0.907, 0.813, 0.641), 0.65 * innerEdge * smoothstep(0.4, 0.8, n.y));
            col = mix(col, dark, 0.55 * inkSil);
        } else {
            float stepId = clamp(floor((az - 0.068) / 0.0256), 0.0, 4.0);
            float gap = abs(fract((q.x + 0.002 * (rough - 0.5)) * (8.131 + stepId * 0.57) + 0.417 * stepId) - 0.5);
            float riserShade = mix(0.70, 1.0, smoothstep(0.25, 0.75, n.y));
            col = (vec3(0.537, 0.468, 0.357) + vec3(ashlar)) * riserShade * tone;
            col *= 1.0 - 0.58 * stroke(gap, 0.008, px * 9.0);
            float treadEdge = abs(fract(max(0.0, az - 0.068) / 0.0256) - 0.5);
            if (az > 0.068) {
                col *= 1.0 - 0.45 * stroke(0.5 - treadEdge, 0.045, px * 32.0);
                col += vec3(0.11 * stroke(abs(treadEdge - 0.42), 0.035, px * 28.0) * smoothstep(0.5, 0.9, n.y));
            } else {
                float crossJ = abs(fract(az * 42.0) - 0.5);
                col *= 1.0 - 0.32 * stroke(crossJ, 0.035, px * 35.0);
            }
            col *= mix(0.72, 1.0, smoothstep(0.0, 0.015, q.y));
        }
    } else if (matId < 3.5) {
        // Carved Toro stone lantern with 4-sided warm glowing pierced firebox
        vec3 lp = vec3(abs(q.x) - 0.229, q.y - 0.169, q.z - 0.068);
        float grainLine = noise2(vec2(lp.x + lp.z, lp.y) * 195.0);
        col = (vec3(0.321, 0.301, 0.243) + vec3(0.23 * grainLine)) * tone;
        float rMax = max(abs(lp.x), abs(lp.z));
        if (abs(lp.y) < 0.0165 && rMax > 0.016 && abs(n.y) < 0.5) {
            float faceU = (abs(lp.x) > abs(lp.z)) ? abs(lp.z) : abs(lp.x);
            float frame = bar(vec2(faceU, lp.y), vec2(0.014, 0.014), px);
            col = mix(col, dark, frame);
            float slit = bar(vec2(faceU - 0.0053, lp.y), vec2(0.0043, 0.011), px);
            vec3 warmth = vec3(1.0, 0.71 + 0.09 * cos(phase * 7.0 + 13.0 * q.x), 0.209);
            col = mix(col, warmth, slit);
        } else {
            // Subtle warm lantern glow spilled onto sill and roof soffit
            float spill = exp(-620.0 * dot(lp, lp)) * (1.0 - smoothstep(0.0, 0.025, abs(lp.y) - 0.012));
            col += vec3(0.45, 0.22, 0.05) * spill;
        }
        col = mix(col, dark, 0.72 * inkSil);
    } else if (matId < 4.5) {
        // Hero vermilion Ryobu torii
        vec3 tp = vec3(q.x, (q.y - 0.093) * 1.111, q.z);
        float tax = abs(tp.x);
        float taz = abs(tp.z);
        vec3 red = vec3(0.779, 0.311, 0.197);
        vec3 umber = vec3(0.417, 0.131, 0.071);
        vec3 black = vec3(0.151, 0.141, 0.119);
        vec3 gold = vec3(0.96, 0.674, 0.295);
        vec3 celadon = vec3(0.239, 0.301, 0.267);
        vec3 tileTint = vec3(0.291, 0.331, 0.273);

        float xCl = min(tax, 0.291);
        float curve = 0.033 * pow(max(0.0, xCl / 0.284), 3.0);
        float arch = tp.y - 0.374 - curve;
        float postX = 0.149 - 0.037 * clamp(tp.y, 0.0, 0.37);
        float woodGrain = 0.86 + 0.22 * noise2(vec2((tp.x + tp.z) * 420.0, tp.y * 13.0));
        col = mix(umber, red, smoothstep(-0.45, 0.55, dot(n, keyDir))) * woodGrain;

        if (arch > -0.016) {
            // Shimaki, kasagi hipped roof, ridge cap, scallop underside
            float roofRidge = arch - 0.029 - 0.017 * xCl;
            if (roofRidge > -0.004 && taz < 0.015) {
                col = celadon * tone;
                col = mix(col, black, stroke(abs(roofRidge - 0.0055), 0.0022, px));
                col = mix(col, gold, 0.62 * stroke(abs(roofRidge + 0.002), 0.0014, px));
            } else if (arch > 0.006 || taz > 0.0205 || tax > 0.252) {
                col = black * (0.9 + 0.2 * tone);
                float rib = sin(tax * 377.0);
                float tile = smoothstep(0.45, 0.85, rib) * smoothstep(0.0, 0.4, n.y + 0.5);
                col = mix(col, tileTint, tile * 0.85);
                if (tax < 0.054 && abs(arch - 0.016) < 0.016 && taz < 0.024) {
                    float inner = bar(vec2(tax, arch - 0.016), vec2(0.048, 0.010), px);
                    col = mix(black, red * tone, inner);
                }
                col = mix(col, gold, 0.85 * stroke(abs(tax - 0.268), 0.0025, px));
                col = mix(col, gold, 0.72 * stroke(abs(arch - 0.028 - 0.016 * xCl), 0.0015, px));
            } else {
                col = red * tone;
                float scallop = length(vec2((fract(tax * 63.0) - 0.5) / 63.0, arch + 0.001));
                float lip = bar(vec2(tax, arch + 0.006), vec2(0.25, 0.006), px);
                col = mix(col, umber, 0.80 * lip);
                col = mix(col, gold, 0.42 * lip * stroke(abs(scallop - 0.0063), 0.0009, px));
            }
        } else if (tax < 0.028 && tp.y > 0.283 && tp.y < 0.378) {
            // Central gakuzuka plaque with clean gold frame and gilded 5-petal plum blossom crest
            float inFrame = bar(vec2(tax, tp.y - 0.331), vec2(0.0255, 0.0445), px);
            float innerField = bar(vec2(tax, tp.y - 0.331), vec2(0.0215, 0.0405), px);
            col = mix(black, gold, max(0.0, inFrame - innerField));
            vec2 seal = vec2(tp.x, tp.y - 0.328);
            if (length(seal) < 0.023 && abs(n.z) > 0.5) {
                float blossom = abs(length(seal) - 0.017);
                if (tp.z > 0.0) {
                    for (int i = 0; i < 5; i++) {
                        float a = 1.25663706 * float(i);
                        blossom = min(blossom, length(seal - 0.0072 * vec2(sin(a), cos(a))) - 0.0030);
                    }
                }
                col = mix(col, gold, stroke(blossom, 0.0012, px));
            }
        } else if (abs(tp.y - 0.290) < 0.014 && tax < 0.208) {
            // Nuki tie beam with black end-bands and copper bosses
            col = mix(umber, red, smoothstep(-0.3, 0.3, n.y + 0.4)) * tone;
            col = mix(col, black, stroke(abs(tax - 0.192), 0.0055, px));
            col = mix(col, gold, stroke(length(vec2(tax - 0.146, tp.y - 0.292)), 0.0044, px));
        } else {
            // Main pillars, plinth feet, neck collars, and chigo-bashira braces
            if (abs(tax - postX) < 0.036 && taz < 0.035) {
                if (tp.y < 0.088) {
                    col = black * (0.9 + 0.2 * tone);
                    float metal = max(stroke(abs(tp.y - 0.077), 0.0038, px), stroke(abs(tp.y - 0.019), 0.0016, px));
                    col = mix(col, vec3(0.74, 0.391, 0.134), metal);
                    float studU = (abs(n.z) > abs(n.x)) ? (tax - postX) : tp.z;
                    col = mix(col, gold, stroke(length(vec2(studU, tp.y - 0.050)), 0.0038, px));
                } else if (abs(tp.y - 0.091) < 0.0025) {
                    col = gold;
                } else if (tp.y > 0.336 && tp.y < 0.355) {
                    col = black;
                } else if (tp.y >= 0.355) {
                    col = umber * tone;
                }
            } else {
                // Brace caps and trim
                if (tp.y > 0.181 && (abs(tax - 0.193) < 0.022 || taz > 0.038)) {
                    col = black;
                    col = mix(col, gold, stroke(abs(tp.y - 0.186), 0.0014, px));
                } else if (tp.y > 0.151 && abs(tax - 0.129) < 0.016) {
                    col = black;
                }
            }
        }
        col += vec3(0.28, 0.11, 0.05) * rim;
        col = mix(col, dark, 0.68 * inkSil);
    } else if (matId < 5.5) {
        // Shimenawa rope, shide paper strips and braided straw tassels
        vec3 tp = vec3(q.x, (q.y - 0.093) * 1.111, q.z);
        float tax = abs(tp.x);
        float yRope = 0.222 + 2.811 * tax * tax;
        float dyRope = tp.y - yRope;
        float aRope = tp.x + 0.049 * (tp.x * 19.7) * tax * tax;
        float cord = fract(57.71 * (aRope + dyRope * 0.417));
        float flax = 0.377 + 0.411 * cos(4.71 * (cord - 0.417)) + 0.13 * cos(dyRope * 411.0);
        vec3 straw = mix(vec3(0.417, 0.237, 0.107), vec3(0.997, 0.871, 0.579), flax);
        if (dyRope > -0.012) {
            col = straw * tone;
        } else {
            float knot = clamp(floor((tp.x + 0.019) / 0.038), -2.0, 2.0);
            float dy = tp.y - (0.222 + 2.811 * knot * knot * 0.038 * 0.038);
            if (abs(knot) > 0.5 && abs(knot) < 1.5) {
                float pleat = clamp(-dy * 63.0, 0.0, 4.0);
                float val = fract(pleat);
                float stripe = fract(floor(pleat) * 0.5);
                col = mix(vec3(0.997, 0.967, 0.871), vec3(0.717, 0.691, 0.577), stripe + 0.331 * val) * (0.85 + 0.18 * tone);
            } else {
                col = straw * tone;
                col = mix(col, vec3(0.417, 0.131, 0.071), stroke(abs(dy + 0.015), 0.0028, px));
            }
        }
        col = mix(col, dark, 0.72 * inkSil);
    } else if (matId < 6.5) {
        // Hanging ribbed paper lanterns (chochin) and silk tassels
        vec3 tp = vec3(q.x, (q.y - 0.093) * 1.111, q.z);
        float side = 2.0 * step(0.0, tp.x) - 1.0;
        float turn = breeze * (0.127 * sin(3.0 * phase + side) + 0.044 * cos(7.0 * phase + side));
        float ct = cos(turn);
        float st = sin(turn);
        vec2 delta = vec2(tp.x - side * 0.097, tp.y - 0.259);
        vec2 lamp = vec2(delta.x * ct + delta.y * st, -delta.x * st + delta.y * ct);
        lamp.y += 0.074;
        vec3 red = vec3(0.779, 0.311, 0.197);
        vec3 black = vec3(0.151, 0.141, 0.119);
        vec3 gold = vec3(0.96, 0.674, 0.295);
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
            float shine = 1.0 - smoothstep(0.004, 0.018, length(vec2(lamp.x, lamp.y * 0.62)));
            float reeds = cos(lamp.y * 1000.0 + 3.0 * (lamp.x * lamp.x + tp.z * tp.z) * 1530.0);
            col = mix(red, vec3(1.0, 0.76, 0.31), 0.18 + 0.72 * shine) * (0.90 + 0.09 * reeds);
        }
        col = mix(col, dark, 0.78 * inkSil);
    } else {
        // Island Japanese bonsai pines with high-contrast needle tuft ink shading
        float clump = strata(q.xz * 48.0 + vec2(q.y * 65.0, 2.3));
        float needle = noise2(q.xz * 210.0 + vec2(q.y * 280.0, 0.0));
        float crownLift = smoothstep(0.06, 0.19, q.y) * smoothstep(-0.15, 0.65, n.y);
        float tuft = smoothstep(0.28, 0.72, clump * 0.65 + needle * 0.45);
        col = mix(vec3(0.095, 0.118, 0.058), vec3(0.455, 0.472, 0.255), crownLift * tuft);
        col *= 0.80 + 0.28 * needle;
        if (q.y < 0.12 && abs(n.y) < 0.55) {
            col = mix(col, vec3(0.18, 0.13, 0.09), 0.72);
        }
        col = mix(col * tone, dark, 0.82 * inkSil);
    }

    // Gentle aerial mist on far shots (beyond) while keeping near views vivid
    float distMist = 0.32 * smoothstep(18.0, 62.0, tAA);
    col = mix(col, vec3(0.89, 0.85, 0.74), distMist);
    return col;
}

vec3 shadeHeadlandHit(vec3 h, vec3 ray, float tAA, float matId, float localScale, float phase) {
    float px = max(0.0005, 0.0013 * tAA / localScale);
    vec3 n = normalHeadland(h, phase, max(0.0006, 0.0011 * tAA / localScale));
    vec3 keyDir = normalize(vec3(0.30, 0.75, 0.59));
    vec3 sunBack = normalize(vec3(0.02, 0.34, -0.94));
    float tone = 0.77 + 0.26 * smoothstep(-0.35, 0.65, dot(n, keyDir));
    float fresnel = abs(dot(n, -ray));
    float rim = pow(max(0.0, 1.0 - fresnel), 2.2) * max(0.0, dot(n, sunBack));
    float inkSil = (1.0 - smoothstep(0.10, 0.25, fresnel)) * smoothstep(0.12, 0.42, 1.0 - abs(n.y));
    vec3 dark = vec3(0.113, 0.099, 0.071);
    vec3 slate = vec3(0.207, 0.249, 0.217);
    vec3 col = vec3(0.5);

    if (matId < 8.5) {
        // Rocky headland bluff, mossy boulders and winding stone trail on front face
        float fog = strata(h.xz * vec2(9.11, 14.0));
        float gr = strata(h.xz * vec2(17.3, 21.1));
        float wash = strata(h.xz * vec2(48.0, 32.0) + vec2(0.67 * gr, h.y * 19.0));
        float slope = 0.41 * gr + 0.22 * wash + 0.31 * fog;
        vec3 verdure = mix(slate, vec3(0.713, 0.679, 0.441), smoothstep(0.23, 0.68, slope));
        float terrace = smoothstep(0.31, 0.69, gr + 0.23 * (wash - 0.43));
        verdure = mix(verdure, vec3(0.739, 0.647, 0.517), 0.65 * terrace * smoothstep(0.06, 0.24, length(h.xz)));
        verdure *= 0.74 + 0.38 * wash;
        // Winding pale stone stair path climbing the +Z slope to the pagoda
        if (h.z > 0.04 && h.y > 0.012 && h.y < 0.165) {
            float route = h.x + 0.019 + 0.043 * sin(47.1 * h.y) + 0.017 * (gr - 0.49);
            float pathMask = stroke(abs(route), 0.014 + 0.022 * h.y, 0.008) * smoothstep(0.015, 0.07, h.y);
            float tread = abs(fract(h.y * 111.0 + 0.31 * gr) - 0.5);
            vec3 trail = vec3(0.719, 0.627, 0.49) * (0.59 + 0.45 * wash + 0.17 * smoothstep(0.21, 0.31, tread));
            verdure = mix(verdure, trail, pathMask);
        }
        col = verdure * tone;
        col *= mix(0.68, 1.0, smoothstep(0.0, 0.022, h.y));
        col = mix(col, dark, 0.62 * inkSil);
    } else if (matId < 9.5) {
        // Headland pines with woodblock needle-tuft ink shading
        float clump = strata(h.xz * 42.0 + vec2(h.y * 58.0, 1.9));
        float needle = noise2(h.xz * 180.0 + vec2(h.y * 230.0, 0.0));
        float crownLift = smoothstep(0.06, 0.20, h.y) * smoothstep(-0.15, 0.65, n.y);
        float tuft = smoothstep(0.28, 0.72, clump * 0.65 + needle * 0.45);
        col = mix(vec3(0.115, 0.145, 0.078), vec3(0.395, 0.415, 0.235), crownLift * tuft);
        col *= 0.80 + 0.28 * needle;
        col = mix(col * tone, dark, 0.80 * inkSil);
    } else {
        // True 3D 5-tier Gojunoto pagoda and bronze sorin spire (shifted by +0.047 into pagoda coords)
        float py = h.y + 0.047;
        vec3 copper = vec3(0.697, 0.457, 0.271);
        vec3 shade = vec3(0.311, 0.181, 0.119);
        float ax = abs(h.x);
        float az = abs(h.z);
        float rMax = max(ax, az);
        float rCyl = length(h.xz);
        if (py > 0.464 && rCyl < 0.016) {
            float z = py - 0.469;
            col = shade * tone;
            col = mix(col, copper, stroke(abs(z - 0.114), 0.006, px));
            col = mix(col, copper, 0.45 * smoothstep(0.3, 0.8, cos(z * 697.43)));
        } else if (py < 0.208) {
            col = vec3(0.41, 0.38, 0.31) * tone;
        } else {
            float rMin = min(ax, az);
            float bestK = 0.0;
            float bestD = 10.0;
            for (int i = 0; i < 5; i++) {
                float fi = float(i);
                float dyi = py - 0.237 - 0.047 * fi;
                if (dyi < -0.068 || dyi > 0.058) { continue; }
                float wi = 0.113 - 0.0097 * fi;
                float ai = clamp(rMax / wi, 0.0, 1.25);
                float cLifti = 0.0075 * (rMin / wi) * (rMin / wi) * ai * ai;
                float peaki = (0.017 + 0.023 * step(3.5, fi)) * exp(-ai * 2.31) + 0.017 * ai * ai * ai * ai + cLifti;
                float thicki = max(0.0045, 0.0145 - 0.009 * ai);
                float di = min(
                    sdBox3(vec3(h.x, dyi + 0.021, h.z), vec3(0.391 * wi, 0.032, 0.391 * wi)),
                    sdBox3(vec3(h.x, dyi + 0.027, h.z), vec3(0.478 * wi, 0.0085, 0.478 * wi))
                );
                di = min(di, max(rMax - wi, abs(dyi - peaki) - thicki) * 0.56);
                vec3 bpi = vec3(ax - wi * 0.911, dyi + 0.006, az - wi * 0.911);
                di = min(di, min(sdCylY(bpi - vec3(0.0, 0.004, 0.0), 0.0022, 0.009), length(bpi + vec3(0.0, 0.006, 0.0)) - 0.0036));
                if (di < bestD) {
                    bestD = di;
                    bestK = fi;
                }
            }
            float k = bestK;
            float dy = py - 0.237 - 0.047 * k;
            float w = 0.113 - 0.0097 * k;
            float a = clamp(rMax / w, 0.0, 1.2);
            float cLift = 0.0075 * (rMin / w) * (rMin / w) * a * a;
            float peak = (0.017 + 0.023 * step(3.5, k)) * exp(-a * 2.31) + 0.017 * a * a * a * a + cLift;
            float rib = dy - peak;
            float thick = max(0.0045, 0.0145 - 0.009 * a);
            if (rMax > w * 0.82 && dy < 0.014) {
                // Corner bronze wind-bells
                col = mix(shade, copper, smoothstep(-0.004, 0.004, -dy - 0.006)) * tone;
            } else if (abs(rib) < thick + 0.004 && rMax > 0.36 * w) {
                // Swept celadon-slate tiled eaves + copper trim
                float faceU = (ax > az) ? h.z : h.x;
                float tiles = abs(fract(faceU * 117.0) - 0.5);
                col = mix(slate, vec3(0.431, 0.471, 0.411), 0.39 + tiles) * tone;
                col = mix(col, copper, 0.78 * stroke(abs(rib + thick - 0.001), 0.0016, px));
                col = mix(col, shade, 0.55 * stroke(abs(rMax - w), 0.003, px));
            } else {
                // Cedar core walls with 4-sided warm twinkling lattice windows + balconies
                col = shade * tone;
                float faceCoord = (ax > az) ? h.z : h.x;
                float faceId = (ax > az) ? (h.x > 0.0 ? 1.0 : 2.0) : (h.z > 0.0 ? 0.0 : 3.0);
                float column = faceCoord * 3.47 / w;
                float bay = abs(fract(column) - 0.5);
                float lit = bar(vec2(abs(faceCoord), dy + 0.029), vec2(0.337 * w, 0.0125), px);
                lit *= stroke(bay, 0.36, px * 3.2 / w) * smoothstep(0.35, 0.75, 1.0 - abs(n.y));
                float cell = hashCell(ivec2(vec2(floor(column) + 24.0 + 7.0 * faceId, k + 7.0)));
                lit *= 0.613 + 0.297 * cell + 0.087 * sin(phase * 2.0 + cell * 31.0);
                if (rMax < 0.43 * w) {
                    col = mix(col, vec3(1.0, 0.801, 0.511), lit);
                } else {
                    // Balcony railing and copper edge
                    col = mix(col, copper, stroke(abs(dy + 0.019), 0.0016, px));
                }
            }
        }
        col += vec3(0.22, 0.10, 0.05) * rim;
        col = mix(col, dark, 0.66 * inkSil);
    }

    float distMist = 0.35 * smoothstep(18.0, 62.0, tAA);
    col = mix(col, vec3(0.89, 0.85, 0.74), distMist);
    return col;
}

// Trace both assemblies, returning vec3(tHit, matId, assemblyId: 1=shrine 2=headland).
vec3 traceAssemblies(
    vec3 roW, vec3 rdW,
    vec3 shrineOrg, float invShrineS,
    vec3 isleOrg, float invIsleS,
    float tMin, float tMax, float phase
) {
    vec2 hS = marchShrine(roW, rdW, shrineOrg, invShrineS, tMin, tMax, phase);
    float bestT = (hS.x > 0.0) ? hS.x : tMax;
    vec2 hH = marchHeadland(roW, rdW, isleOrg, invIsleS, tMin, bestT, phase);
    if (hH.x > 0.0 && (hS.x < 0.0 || hH.x < hS.x)) {
        return vec3(hH.x, hH.y, 2.0);
    }
    if (hS.x > 0.0) {
        return vec3(hS.x, hS.y, 1.0);
    }
    return vec3(-1.0, 0.0, 0.0);
}

vec4 drawWorld(vec2 pixel) {
    vec4 ridges = texelFetch(rangeTex, ivec2(pixel), 0);
    float phase = 6.28318530718 * fract(time);
    float sf = scaleFactor();
    float pan = (travel - 0.5) * 0.349 / sf;
    float zoom = 0.887 + 0.221 * approach;
    float u = WORLD_SCALE * zoom;
    float wY = waterLevel();

    // Exact rest-frame alignment with drawPrint for shrine (Z=0) and headland (Z=-6.25, clearing orbit135).
    vec3 shrineOrg = vec3(-(pan + 0.007 / sf) * u, wY, 0.0);
    float kRatio = clamp(0.73 * (1.0 + 0.114 * zoom / min(-0.15, river())), 0.36, 0.58);
    float isleDepth = 5.0 * (1.0 / kRatio - 1.0);
    float isleScale = u / kRatio;
    float isleCenterX = (0.643 - 0.183 * pan - 0.007 / sf) * isleScale;
    vec3 isleOrg = vec3(isleCenterX, wY, -isleDepth);

    float invShrineS = 1.0 / u;
    float invIsleS = 1.0 / isleScale;

    vec3 eye = printEye();
    vec3 ray = printRay(pixel);
    float wt = waterT(eye, ray);

    // 1. Direct trace up to the lake surface; 2. Reflected trace via waterBounce if no nearer hit
    for (int bounce = 0; bounce < 2; bounce++) {
        vec3 ro = eye;
        vec3 rd = ray;
        float tMax = min(wt, 96.0);
        float tBase = 0.0;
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
        vec3 hit = traceAssemblies(ro, rd, shrineOrg, invShrineS, isleOrg, invIsleS, 0.02, tMax, phase);
        if (hit.x > 0.0) {
            vec3 hitW = ro + hit.x * rd;
            float tAA = tBase + hit.x;
            vec3 col = (hit.z < 1.5)
                ? shadeShrineHit((hitW - shrineOrg) * invShrineS, rd, tAA, hit.y, u, phase)
                : shadeHeadlandHit(pagodaFrame(hitW - isleOrg,isleOrg) * invIsleS, normalize(pagodaFrame(rd,isleOrg)), tAA, hit.y, isleScale, phase);
            float outA = clamp(hit.x, 0.001, 4096.0);
            return vec4(col, (bounce == 0) ? outA : -outA);
        }
    }

    return ridges;
}

vec4 draw(vec2 pixel) {
    float weight = viewWeight();
    vec4 printed = vec4(0.0);
    if (weight<1.0) { printed = drawPrint(pixel); }
    if (weight==0.0) { return printed; }
    vec4 world = drawWorld(pixel);
    if (weight==1.0) { return world; }
    return vec4(mix(printed.rgb,world.rgb,weight),world.a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
